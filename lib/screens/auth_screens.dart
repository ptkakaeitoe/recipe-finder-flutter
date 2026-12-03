import 'package:flutter/material.dart';

import '../auth/auth_scope.dart';
import '../auth/auth_service.dart';
import '../theme/app_theme.dart';
import '../widgets/auth_widgets.dart';
import '../widgets/common.dart';

String _authError(Object e) =>
    e is AuthFailure ? e.message : 'Something went wrong. Please try again.';

/// A secondary line under a form: "New here? Create account".
class _SwitchLink extends StatelessWidget {
  const _SwitchLink({
    required this.prompt,
    required this.label,
    required this.onTap,
  });

  final String prompt;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: Space.lg),
      child: Wrap(
        alignment: WrapAlignment.center,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Text(prompt, style: context.type.meta),
          TextButton(
            onPressed: onTap,
            style: TextButton.styleFrom(
              foregroundColor: context.colors.accentText,
            ),
            child: Text(label),
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Sign in
// ---------------------------------------------------------------------------

class SignInScreen extends StatefulWidget {
  const SignInScreen({super.key});

  static Future<void> open(BuildContext context) =>
      Navigator.of(context)
          .push(MaterialPageRoute<void>(builder: (_) => const SignInScreen()));

  @override
  State<SignInScreen> createState() => _SignInScreenState();
}

class _SignInScreenState extends State<SignInScreen> {
  final _form = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _password = TextEditingController();
  bool _busy = false;
  String? _error;
  bool _submitted = false;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    setState(() {
      _submitted = true;
      _error = null;
    });
    if (!_form.currentState!.validate()) return;
    setState(() => _busy = true);
    try {
      // On success the app swaps to the account and closes this screen.
      await AuthScope.read(context)
          .signIn(email: _email.text, password: _password.text);
    } catch (e) {
      if (mounted) setState(() => _error = _authError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AuthFormPage(
      children: [
        const ScreenHeader(
          title: 'Sign in',
          summary: 'Your pantry and saved recipes, on any device.',
        ),
        Form(
          key: _form,
          autovalidateMode: _submitted
              ? AutovalidateMode.onUserInteraction
              : AutovalidateMode.disabled,
          child: AutofillGroup(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                EmailField(controller: _email, enabled: !_busy),
                const SizedBox(height: Space.lg),
                PasswordField(
                  controller: _password,
                  enabled: !_busy,
                  onSubmitted: _submit,
                ),
              ],
            ),
          ),
        ),
        Align(
          alignment: Alignment.centerRight,
          child: TextButton(
            key: const Key('forgot-password'),
            onPressed: _busy
                ? null
                : () => ResetPasswordScreen.open(context, email: _email.text),
            child: const Text('Forgot password?'),
          ),
        ),
        FormError(_error),
        const SizedBox(height: Space.lg),
        BusyButton(
          key: const Key('sign-in-submit'),
          label: 'Sign in',
          busy: _busy,
          onPressed: _submit,
        ),
        _SwitchLink(
          prompt: 'New here?',
          label: 'Create account',
          onTap: () => Navigator.of(context).pushReplacement(
            MaterialPageRoute<void>(builder: (_) => const SignUpScreen()),
          ),
        ),
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// Create account
// ---------------------------------------------------------------------------

class SignUpScreen extends StatefulWidget {
  const SignUpScreen({super.key});

  static Future<void> open(BuildContext context) =>
      Navigator.of(context)
          .push(MaterialPageRoute<void>(builder: (_) => const SignUpScreen()));

  @override
  State<SignUpScreen> createState() => _SignUpScreenState();
}

class _SignUpScreenState extends State<SignUpScreen> {
  final _form = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _password = TextEditingController();
  bool _busy = false;
  bool _submitted = false;
  String? _error;

  /// Set once a confirmation email was sent.
  String? _sentTo;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    setState(() {
      _submitted = true;
      _error = null;
    });
    if (!_form.currentState!.validate()) return;
    setState(() => _busy = true);
    try {
      final result = await AuthScope.read(context)
          .signUp(email: _email.text, password: _password.text);
      if (mounted && result == SignUpResult.confirmEmail) {
        setState(() => _sentTo = _email.text.trim());
      }
    } catch (e) {
      if (mounted) setState(() => _error = _authError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final sentTo = _sentTo;
    if (sentTo != null) {
      return AuthFormPage(
        children: [
          CheckEmailView(
            email: sentTo,
            message: 'Open it to confirm your account, then sign in.',
            actionLabel: 'Go to sign in',
            onAction: () => Navigator.of(context).pushReplacement(
              MaterialPageRoute<void>(builder: (_) => const SignInScreen()),
            ),
          ),
        ],
      );
    }

    return AuthFormPage(
      children: [
        const ScreenHeader(
          title: 'Create account',
          summary: 'Keep your pantry and saved recipes in sync.',
        ),
        Form(
          key: _form,
          autovalidateMode: _submitted
              ? AutovalidateMode.onUserInteraction
              : AutovalidateMode.disabled,
          child: AutofillGroup(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                EmailField(controller: _email, enabled: !_busy),
                const SizedBox(height: Space.lg),
                PasswordField(
                  controller: _password,
                  enabled: !_busy,
                  isNew: true,
                  onSubmitted: _submit,
                ),
              ],
            ),
          ),
        ),
        FormError(_error),
        const SizedBox(height: Space.xl),
        BusyButton(
          key: const Key('sign-up-submit'),
          label: 'Create account',
          busy: _busy,
          onPressed: _submit,
        ),
        _SwitchLink(
          prompt: 'Have an account?',
          label: 'Sign in',
          onTap: () => Navigator.of(context).pushReplacement(
            MaterialPageRoute<void>(builder: (_) => const SignInScreen()),
          ),
        ),
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// Forgot password
// ---------------------------------------------------------------------------

class ResetPasswordScreen extends StatefulWidget {
  const ResetPasswordScreen({super.key, this.email = ''});

  final String email;

  static Future<void> open(BuildContext context, {String email = ''}) =>
      Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => ResetPasswordScreen(email: email.trim()),
        ),
      );

  @override
  State<ResetPasswordScreen> createState() => _ResetPasswordScreenState();
}

class _ResetPasswordScreenState extends State<ResetPasswordScreen> {
  final _form = GlobalKey<FormState>();
  late final _email = TextEditingController(text: widget.email);
  bool _busy = false;
  bool _submitted = false;
  String? _error;
  String? _sentTo;

  @override
  void dispose() {
    _email.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    setState(() {
      _submitted = true;
      _error = null;
    });
    if (!_form.currentState!.validate()) return;
    setState(() => _busy = true);
    try {
      await AuthScope.read(context).resetPassword(_email.text);
      if (mounted) setState(() => _sentTo = _email.text.trim());
    } catch (e) {
      if (mounted) setState(() => _error = _authError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final sentTo = _sentTo;
    if (sentTo != null) {
      return AuthFormPage(
        children: [
          CheckEmailView(
            email: sentTo,
            message: 'Open it on this device to choose a new password.',
            actionLabel: 'Back to sign in',
            onAction: () => Navigator.of(context).pop(),
          ),
        ],
      );
    }
    return AuthFormPage(
      children: [
        const ScreenHeader(
          title: 'Reset password',
          summary: "We'll email you a link to choose a new one.",
        ),
        Form(
          key: _form,
          autovalidateMode: _submitted
              ? AutovalidateMode.onUserInteraction
              : AutovalidateMode.disabled,
          child: EmailField(
            controller: _email,
            enabled: !_busy,
            autofocus: widget.email.isEmpty,
            onSubmitted: _submit,
          ),
        ),
        FormError(_error),
        const SizedBox(height: Space.xl),
        BusyButton(
          key: const Key('reset-submit'),
          label: 'Send link',
          busy: _busy,
          onPressed: _submit,
        ),
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// New password (opened from a reset link)
// ---------------------------------------------------------------------------

class NewPasswordScreen extends StatefulWidget {
  const NewPasswordScreen({super.key});

  @override
  State<NewPasswordScreen> createState() => _NewPasswordScreenState();
}

class _NewPasswordScreenState extends State<NewPasswordScreen> {
  final _form = GlobalKey<FormState>();
  final _password = TextEditingController();
  bool _busy = false;
  bool _submitted = false;
  String? _error;

  @override
  void dispose() {
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    setState(() {
      _submitted = true;
      _error = null;
    });
    if (!_form.currentState!.validate()) return;
    setState(() => _busy = true);
    try {
      await AuthScope.read(context).updatePassword(_password.text);
      if (!mounted) return;
      showMessage(context, 'Password updated');
      Navigator.of(context).pop();
    } catch (e) {
      if (mounted) setState(() => _error = _authError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AuthFormPage(
      children: [
        const ScreenHeader(title: 'New password'),
        Form(
          key: _form,
          autovalidateMode: _submitted
              ? AutovalidateMode.onUserInteraction
              : AutovalidateMode.disabled,
          child: PasswordField(
            controller: _password,
            label: 'New password',
            isNew: true,
            autofocus: true,
            enabled: !_busy,
            onSubmitted: _submit,
          ),
        ),
        FormError(_error),
        const SizedBox(height: Space.xl),
        BusyButton(
          key: const Key('new-password-submit'),
          label: 'Save password',
          busy: _busy,
          onPressed: _submit,
        ),
      ],
    );
  }
}
