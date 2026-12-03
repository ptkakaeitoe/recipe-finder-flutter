import 'package:flutter/widgets.dart';

import 'auth_service.dart';

class AuthScope extends InheritedNotifier<AuthService> {
  const AuthScope({super.key, required AuthService auth, required super.child})
    : super(notifier: auth);

  /// Reads the auth service and rebuilds the caller when the user changes.
  static AuthService of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<AuthScope>()!.notifier!;

  /// Reads the auth service without subscribing.
  static AuthService read(BuildContext context) =>
      context.getInheritedWidgetOfExactType<AuthScope>()!.notifier!;
}
