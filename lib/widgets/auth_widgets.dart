import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../theme/app_theme.dart';
import 'common.dart';

/// Narrow, scrollable column used by the sign-in, sign-up and reset screens.
class AuthFormPage extends StatelessWidget {
  const AuthFormPage({super.key, required this.children});

  final List<Widget> children;

  static const maxWidth = 400.0;

  @override
  Widget build(BuildContext context) {
    return AppPage(
      appBar: AppBar(),
      body: SingleChildScrollView(
        padding: const EdgeInsets.only(bottom: Space.page),
        child: ContentWidth(
          maxWidth: maxWidth,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: children,
          ),
        ),
      ),
    );
  }
}

final _emailPattern = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');

String? validateEmail(String? value) {
  final v = value?.trim() ?? '';
  if (v.isEmpty) return 'Enter your email';
  if (!_emailPattern.hasMatch(v)) return 'Enter a valid email address';
  return null;
}

const minPasswordLength = 8;

String? validateNewPassword(String? value) {
  if ((value ?? '').length < minPasswordLength) {
    return 'Use at least $minPasswordLength characters';
  }
  return null;
}

String? validatePassword(String? value) =>
    (value ?? '').isEmpty ? 'Enter your password' : null;

/// Label above a field, like the rest of the app's forms.
class _FieldLabel extends StatelessWidget {
  const _FieldLabel(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: Space.sm),
    child: Text(text, style: context.type.label),
  );
}

class EmailField extends StatelessWidget {
  const EmailField({
    super.key,
    required this.controller,
    this.enabled = true,
    this.autofocus = false,
    this.onSubmitted,
  });

  final TextEditingController controller;
  final bool enabled;
  final bool autofocus;
  final VoidCallback? onSubmitted;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const _FieldLabel('Email'),
        TextFormField(
          key: const Key('auth-email'),
          controller: controller,
          enabled: enabled,
          autofocus: autofocus,
          keyboardType: TextInputType.emailAddress,
          autocorrect: false,
          textInputAction: onSubmitted == null
              ? TextInputAction.next
              : TextInputAction.done,
          autofillHints: const [AutofillHints.email],
          inputFormatters: [FilteringTextInputFormatter.deny(RegExp(r'\s'))],
          style: context.type.body,
          decoration: const InputDecoration(hintText: 'you@example.com'),
          validator: validateEmail,
          onFieldSubmitted: (_) => onSubmitted?.call(),
        ),
      ],
    );
  }
}

/// Password field with a show/hide toggle.
class PasswordField extends StatefulWidget {
  const PasswordField({
    super.key,
    required this.controller,
    required this.onSubmitted,
    this.label = 'Password',
    this.isNew = false,
    this.enabled = true,
    this.autofocus = false,
  });

  final TextEditingController controller;
  final VoidCallback onSubmitted;
  final String label;

  /// New passwords get a length rule and the new-password autofill hint.
  final bool isNew;
  final bool enabled;
  final bool autofocus;

  @override
  State<PasswordField> createState() => _PasswordFieldState();
}

class _PasswordFieldState extends State<PasswordField> {
  bool _visible = false;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _FieldLabel(widget.label),
        TextFormField(
          key: const Key('auth-password'),
          controller: widget.controller,
          enabled: widget.enabled,
          autofocus: widget.autofocus,
          obscureText: !_visible,
          enableSuggestions: false,
          autocorrect: false,
          textInputAction: TextInputAction.done,
          autofillHints: [
            widget.isNew ? AutofillHints.newPassword : AutofillHints.password,
          ],
          style: context.type.body,
          decoration: InputDecoration(
            helperText: widget.isNew
                ? 'At least $minPasswordLength characters'
                : null,
            helperStyle: context.type.meta,
            suffixIcon: IconButton(
              key: const Key('auth-password-toggle'),
              tooltip: _visible ? 'Hide password' : 'Show password',
              onPressed: () => setState(() => _visible = !_visible),
              icon: Icon(
                _visible
                    ? Icons.visibility_off_outlined
                    : Icons.visibility_outlined,
              ),
            ),
          ),
          validator: widget.isNew ? validateNewPassword : validatePassword,
          onFieldSubmitted: (_) => widget.onSubmitted(),
        ),
      ],
    );
  }
}

/// Inline error under a form, announced to screen readers.
class FormError extends StatelessWidget {
  const FormError(this.message, {super.key});

  final String? message;

  @override
  Widget build(BuildContext context) {
    final message = this.message;
    if (message == null) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: Space.lg),
      child: Semantics(
        liveRegion: true,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: EdgeInsets.only(top: 1),
              child: Icon(
                Icons.error_outline,
                size: 18,
                color: context.colors.error,
              ),
            ),
            const SizedBox(width: Space.sm),
            Expanded(
              child: Text(
                message,
                key: const Key('auth-error'),
                style: context.type.label.copyWith(color: context.colors.error),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The screen's primary button; shows a spinner and disables while busy.
class BusyButton extends StatelessWidget {
  const BusyButton({
    super.key,
    required this.label,
    required this.busy,
    required this.onPressed,
  });

  final String label;
  final bool busy;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return FilledButton(
      onPressed: busy ? null : onPressed,
      child: busy ? InlineSpinner(color: context.colors.muted) : Text(label),
    );
  }
}

/// "Check your email" confirmation shown after sending a link.
class CheckEmailView extends StatelessWidget {
  const CheckEmailView({
    super.key,
    required this.email,
    required this.message,
    required this.actionLabel,
    required this.onAction,
  });

  final String email;
  final String message;
  final String actionLabel;
  final VoidCallback onAction;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: Space.xxl),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            Icons.mark_email_read_outlined,
            size: 28,
            color: context.colors.accent,
          ),
          const SizedBox(height: Space.lg),
          Semantics(
            header: true,
            child: Text('Check your email', style: context.type.title),
          ),
          const SizedBox(height: Space.sm),
          Text.rich(
            TextSpan(
              children: [
                const TextSpan(text: 'We sent a link to '),
                TextSpan(
                  text: email,
                  style: context.type.body.copyWith(
                    fontWeight: FontWeight.w500,
                  ),
                ),
                TextSpan(text: '. $message'),
              ],
            ),
            style: context.type.body,
          ),
          const SizedBox(height: Space.xl),
          SizedBox(
            width: double.infinity,
            child: FilledButton(onPressed: onAction, child: Text(actionLabel)),
          ),
        ],
      ),
    );
  }
}
