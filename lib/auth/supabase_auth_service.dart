import 'dart:async';

import 'package:supabase_flutter/supabase_flutter.dart' as sb;

import 'auth_service.dart';

/// Where confirmation and password-reset emails send the user back to.
/// Registered as a deep link on Android and iOS; must also be listed under
/// Authentication > URL Configuration > Redirect URLs in Supabase.
const authRedirectUrl = 'com.example.project://auth-callback';

/// [AuthService] backed by Supabase Auth (email + password).
class SupabaseAuthService extends AuthService {
  SupabaseAuthService(this._auth) {
    _user = _map(_auth.currentUser);
    _subscription = _auth.onAuthStateChange.listen(
      _onChange,
      // A bad deep link (expired code etc.) must not crash the app.
      onError: (Object _) {},
    );
  }

  final sb.GoTrueClient _auth;
  late final StreamSubscription<sb.AuthState> _subscription;
  AuthUser? _user;
  bool _recovering = false;

  @override
  AuthUser? get user => _user;

  @override
  bool get recoveringPassword => _recovering;

  static AuthUser? _map(sb.User? u) =>
      u == null ? null : AuthUser(id: u.id, email: u.email ?? '');

  void _onChange(sb.AuthState state) {
    final next = _map(state.session?.user);
    final recovering = state.event == sb.AuthChangeEvent.passwordRecovery
        ? true
        : (next == null ? false : _recovering);
    if (next?.id == _user?.id &&
        next?.email == _user?.email &&
        recovering == _recovering) {
      return;
    }
    _user = next;
    _recovering = recovering;
    notifyListeners();
  }

  /// Supabase errors in plain words.
  static AuthFailure _failure(Object e) {
    if (e is sb.AuthRetryableFetchException) {
      return const AuthFailure(
        "Can't reach the server. Check your connection.",
      );
    }
    if (e is sb.AuthWeakPasswordException) {
      return const AuthFailure(
        'Choose a stronger password: at least 8 characters.',
      );
    }
    if (e is sb.AuthException) {
      final code = e.code ?? '';
      final message = e.message.toLowerCase();
      if (code == 'invalid_credentials' ||
          message.contains('invalid login credentials')) {
        return const AuthFailure('Wrong email or password.');
      }
      if (code == 'email_not_confirmed' ||
          message.contains('email not confirmed')) {
        return const AuthFailure('Confirm your email first, then sign in.');
      }
      if (code == 'user_already_exists' ||
          code == 'email_exists' ||
          message.contains('already registered')) {
        return const AuthFailure('An account with this email already exists.');
      }
      if (code.startsWith('over_') || e.statusCode == '429') {
        return const AuthFailure(
          'Too many attempts. Wait a minute and try again.',
        );
      }
      if (code == 'same_password') {
        return const AuthFailure('Choose a different password.');
      }
      if (code == 'email_address_invalid') {
        return const AuthFailure('Enter a valid email address.');
      }
      if (e.message.trim().isNotEmpty) return AuthFailure(e.message);
    }
    return const AuthFailure('Something went wrong. Please try again.');
  }

  Future<T> _guard<T>(Future<T> Function() run) async {
    try {
      return await run();
    } catch (e) {
      throw _failure(e);
    }
  }

  @override
  Future<void> signIn({required String email, required String password}) =>
      _guard(
        () => _auth.signInWithPassword(email: email.trim(), password: password),
      );

  @override
  Future<SignUpResult> signUp({
    required String email,
    required String password,
  }) => _guard(() async {
    final res = await _auth.signUp(
      email: email.trim(),
      password: password,
      emailRedirectTo: authRedirectUrl,
    );
    return res.session == null
        ? SignUpResult.confirmEmail
        : SignUpResult.signedIn;
  });

  @override
  Future<void> resetPassword(String email) => _guard(
    () =>
        _auth.resetPasswordForEmail(email.trim(), redirectTo: authRedirectUrl),
  );

  @override
  Future<void> updatePassword(String password) => _guard(() async {
    await _auth.updateUser(sb.UserAttributes(password: password));
    _recovering = false;
    notifyListeners();
  });

  @override
  Future<void> signOut() async {
    try {
      await _auth.signOut();
    } catch (_) {
      // The local session is removed even if the server call fails.
    }
    if (_user != null || _recovering) {
      _user = null;
      _recovering = false;
      notifyListeners();
    }
  }

  @override
  Future<String?> accessToken() async {
    final session = _auth.currentSession;
    if (session == null) return null;
    if (!session.isExpired) return session.accessToken;
    return refreshAccessToken();
  }

  @override
  Future<String?> refreshAccessToken() async {
    if (_auth.currentSession == null) return null;
    try {
      final res = await _auth.refreshSession();
      return res.session?.accessToken;
    } on sb.AuthRetryableFetchException {
      // Offline: keep the old token; the request fails with a network error.
      return _auth.currentSession?.accessToken;
    } catch (_) {
      return null;
    }
  }

  @override
  void dispose() {
    _subscription.cancel();
    super.dispose();
  }
}
