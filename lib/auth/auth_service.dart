import 'package:flutter/foundation.dart';

import '../data/recipe_api.dart';

/// A signed-in account. Guests have no account ([AuthService.user] is null).
@immutable
class AuthUser {
  const AuthUser({required this.id, required this.email});

  final String id;
  final String email;
}

/// An auth error with a message that is safe to show in the UI.
class AuthFailure implements Exception {
  const AuthFailure(this.message);

  final String message;

  @override
  String toString() => message;
}

enum SignUpResult {
  /// The account exists and the user is signed in.
  signedIn,

  /// A confirmation email was sent; the user signs in after confirming.
  confirmEmail,
}

/// Email + password accounts. Implemented by [SupabaseAuthService] and
/// [FakeAuthService]. Notifies listeners when [user] or
/// [recoveringPassword] changes.
abstract class AuthService extends ChangeNotifier implements TokenProvider {
  AuthUser? get user;

  /// True after the user opened a password-reset link; the app then asks
  /// for a new password ([updatePassword]).
  bool get recoveringPassword;

  Future<void> signIn({required String email, required String password});
  Future<SignUpResult> signUp({
    required String email,
    required String password,
  });

  /// Sends a password-reset email.
  Future<void> resetPassword(String email);

  /// Sets a new password for the signed-in user (after a reset link).
  Future<void> updatePassword(String password);

  Future<void> signOut();
}

/// In-memory accounts for tests and the offline demo.
class FakeAuthService extends AuthService {
  FakeAuthService({
    Map<String, String> accounts = const {},
    this.requireConfirmation = false,
    AuthUser? signedIn,
    this.latency = Duration.zero,
  }) : _accounts = {...accounts},
       _user = signedIn;

  final Map<String, String> _accounts;
  final bool requireConfirmation;
  final Duration latency;
  final Set<String> _unconfirmed = {};
  AuthUser? _user;
  bool _recovering = false;

  /// Set to make every call fail with this message.
  String? failWith;

  int refreshCount = 0;

  @override
  AuthUser? get user => _user;

  @override
  bool get recoveringPassword => _recovering;

  Future<void> _wait() async {
    if (latency != Duration.zero) await Future<void>.delayed(latency);
    if (failWith != null) throw AuthFailure(failWith!);
  }

  static String _norm(String email) => email.trim().toLowerCase();

  void _setUser(AuthUser? user) {
    _user = user;
    notifyListeners();
  }

  /// Simulates clicking the link in the confirmation email.
  void confirm(String email) => _unconfirmed.remove(_norm(email));

  /// Simulates opening a password-reset link.
  void openRecoveryLink(String email) {
    _user = AuthUser(id: 'user-${_norm(email)}', email: _norm(email));
    _recovering = true;
    notifyListeners();
  }

  @override
  Future<void> signIn({required String email, required String password}) async {
    await _wait();
    final key = _norm(email);
    if (_accounts[key] != password) {
      throw const AuthFailure('Wrong email or password.');
    }
    if (_unconfirmed.contains(key)) {
      throw const AuthFailure('Confirm your email first, then sign in.');
    }
    _setUser(AuthUser(id: 'user-$key', email: key));
  }

  @override
  Future<SignUpResult> signUp({
    required String email,
    required String password,
  }) async {
    await _wait();
    final key = _norm(email);
    if (_accounts.containsKey(key)) {
      throw const AuthFailure('An account with this email already exists.');
    }
    _accounts[key] = password;
    if (requireConfirmation) {
      _unconfirmed.add(key);
      return SignUpResult.confirmEmail;
    }
    _setUser(AuthUser(id: 'user-$key', email: key));
    return SignUpResult.signedIn;
  }

  @override
  Future<void> resetPassword(String email) => _wait();

  @override
  Future<void> updatePassword(String password) async {
    await _wait();
    final user = _user;
    if (user != null) _accounts[user.email] = password;
    _recovering = false;
    notifyListeners();
  }

  @override
  Future<void> signOut() async {
    await _wait();
    _recovering = false;
    _setUser(null);
  }

  @override
  Future<String?> accessToken() async =>
      _user == null ? null : 'fake-token-${_user!.id}';

  @override
  Future<String?> refreshAccessToken() async {
    refreshCount++;
    return accessToken();
  }
}
