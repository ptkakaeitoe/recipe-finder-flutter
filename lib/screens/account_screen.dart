import 'package:flutter/material.dart';

import '../auth/auth_scope.dart';
import '../auth/auth_service.dart';
import '../data/recipe_api.dart';
import '../state/app_state.dart';
import '../state/theme_controller.dart';
import '../theme/app_theme.dart';
import '../widgets/common.dart';
import '../widgets/haptics.dart';
import 'auth_screens.dart';

/// Guest: what guest mode means, and a way to an account.
/// Signed in: email, sign out, delete account.
class AccountScreen extends StatelessWidget {
  const AccountScreen({super.key});

  static Future<void> open(BuildContext context) =>
      Navigator.of(context)
          .push(MaterialPageRoute<void>(builder: (_) => const AccountScreen()));

  @override
  Widget build(BuildContext context) {
    final user = AuthScope.of(context).user;
    return AppPage(
      appBar: AppBar(),
      body: SingleChildScrollView(
        padding: const EdgeInsets.only(bottom: Space.page),
        child: ContentWidth(
          maxWidth: Sizes.readingMax,
          child: user == null ? const _GuestView() : _SignedInView(user: user),
        ),
      ),
    );
  }
}

/// Buttons side by side on wide screens, stacked full width on phones.
class _Actions extends StatelessWidget {
  const _Actions({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, c) {
        if (c.maxWidth >= Breakpoints.medium - Space.xxl * 2) {
          return Wrap(
            spacing: Space.md,
            runSpacing: Space.md,
            children: children,
          );
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (var i = 0; i < children.length; i++) ...[
              if (i > 0) const SizedBox(height: Space.sm),
              children[i],
            ],
          ],
        );
      },
    );
  }
}

class _GuestView extends StatelessWidget {
  const _GuestView();

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const ScreenHeader(title: 'Account', summary: 'Guest'),
        Text(
          "You're using the app as a guest. Your pantry and saved recipes "
          'are stored on this device.',
          style: context.type.body,
        ),
        const SizedBox(height: Space.xl),
        _Actions(
          children: [
            FilledButton(
              key: const Key('account-create'),
              onPressed: () => SignUpScreen.open(context),
              child: const Text('Create account'),
            ),
            OutlinedButton(
              key: const Key('account-sign-in'),
              onPressed: () => SignInScreen.open(context),
              child: const Text('Sign in'),
            ),
          ],
        ),
        const SizedBox(height: Space.section),
        const _Appearance(),
      ],
    );
  }
}

class _SignedInView extends StatefulWidget {
  const _SignedInView({required this.user});

  final AuthUser user;

  @override
  State<_SignedInView> createState() => _SignedInViewState();
}

class _SignedInViewState extends State<_SignedInView> {
  bool _signingOut = false;
  bool _deleting = false;

  bool get _busy => _signingOut || _deleting;

  Future<bool> _confirm({
    required String title,
    required String message,
    required String action,
    required Key confirmKey,
    bool destructive = false,
  }) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: Text(message, style: context.type.body),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            key: confirmKey,
            style: destructive
                ? FilledButton.styleFrom(
                    backgroundColor: context.colors.error,
                    foregroundColor: context.colors.onError,
                  )
                : null,
            onPressed: () => Navigator.pop(context, true),
            child: Text(action),
          ),
        ],
      ),
    );
    if (ok == true && destructive) Haptics.destructive();
    return ok == true;
  }

  Future<void> _signOut() async {
    final ok = await _confirm(
      title: 'Sign out?',
      message: 'Your pantry and saved recipes stay in your account.',
      action: 'Sign out',
      confirmKey: const Key('sign-out-confirm'),
    );
    if (!ok || !mounted) return;
    // The navigator outlives this screen, which closes on sign out.
    final root = Navigator.of(context, rootNavigator: true).context;
    setState(() => _signingOut = true);
    await AuthScope.read(context).signOut();
    if (root.mounted) showMessage(root, 'Signed out');
  }

  Future<void> _delete() async {
    final ok = await _confirm(
      title: 'Delete account?',
      message:
          'This permanently deletes your account, pantry and saved recipes.',
      action: 'Delete',
      confirmKey: const Key('delete-account-confirm'),
      destructive: true,
    );
    if (!ok || !mounted) return;
    final root = Navigator.of(context, rootNavigator: true).context;
    final auth = AuthScope.read(context);
    final api = AppScope.read(context).api;
    setState(() => _deleting = true);
    try {
      await api.deleteAccount();
    } catch (e) {
      if (!mounted) return;
      setState(() => _deleting = false);
      showMessage(context, errorMessage(e), isError: true);
      return;
    }
    await auth.signOut();
    if (root.mounted) showMessage(root, 'Account deleted');
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ScreenHeader(title: 'Account', summary: widget.user.email),
        _Actions(
          children: [
            OutlinedButton.icon(
              key: const Key('account-sign-out'),
              onPressed: _busy ? null : _signOut,
              icon: _signingOut
                  ? InlineSpinner(color: context.colors.muted)
                  : const Icon(Icons.logout, size: Sizes.icon),
              label: const Text('Sign out'),
            ),
          ],
        ),
        const SizedBox(height: Space.section),
        const _Appearance(),
        const SizedBox(height: Space.section),
        const SectionLabel('Delete account'),
        Text(
          'Removes your account, pantry and saved recipes for good.',
          style: context.type.meta,
        ),
        const SizedBox(height: Space.md),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            key: const Key('account-delete'),
            onPressed: _busy ? null : _delete,
            style: TextButton.styleFrom(
              foregroundColor: context.colors.error,
              padding: const EdgeInsets.symmetric(horizontal: Space.sm),
            ),
            icon: _deleting
                ? InlineSpinner(color: context.colors.error)
                : const Icon(Icons.delete_outline, size: Sizes.icon),
            label: const Text('Delete account'),
          ),
        ),
      ],
    );
  }
}

/// Light / Dark / System. Applies at once and is remembered on the device.
class _Appearance extends StatelessWidget {
  const _Appearance();

  @override
  Widget build(BuildContext context) {
    final theme = ThemeScope.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SectionLabel('Appearance'),
        SegmentedButton<ThemeMode>(
          key: const Key('theme-mode'),
          showSelectedIcon: false,
          // Full width on phones, like the buttons above.
          expandedInsets: MediaQuery.sizeOf(context).width < Breakpoints.medium
              ? EdgeInsets.zero
              : null,
          segments: const [
            ButtonSegment(
              value: ThemeMode.light,
              icon: Icon(Icons.light_mode_outlined, size: Sizes.icon),
              label: Text('Light'),
            ),
            ButtonSegment(
              value: ThemeMode.dark,
              icon: Icon(Icons.dark_mode_outlined, size: Sizes.icon),
              label: Text('Dark'),
            ),
            ButtonSegment(
              value: ThemeMode.system,
              icon: Icon(Icons.brightness_auto_outlined, size: Sizes.icon),
              label: Text('System'),
            ),
          ],
          selected: {theme.value},
          onSelectionChanged: (s) {
            Haptics.selection();
            theme.select(s.first);
          },
        ),
      ],
    );
  }
}
