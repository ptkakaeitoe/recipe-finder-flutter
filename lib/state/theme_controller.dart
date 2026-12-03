import 'package:flutter/material.dart';

import '../data/local_store.dart';

/// The Light / Dark / System choice, persisted in [LocalStore].
class ThemeController extends ValueNotifier<ThemeMode> {
  ThemeController(this._store) : super(_store.themeMode);

  final LocalStore _store;

  Future<void> select(ThemeMode mode) async {
    if (mode == value) return;
    value = mode;
    await _store.setThemeMode(mode);
  }
}

class ThemeScope extends InheritedNotifier<ThemeController> {
  const ThemeScope({
    super.key,
    required ThemeController controller,
    required super.child,
  }) : super(notifier: controller);

  /// Reads the controller and rebuilds the caller when the choice changes.
  static ThemeController of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<ThemeScope>()!.notifier!;
}
