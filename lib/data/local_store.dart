import 'dart:convert';

import 'package:flutter/material.dart' show ThemeMode, VoidCallback;
import 'package:shared_preferences/shared_preferences.dart';

import '../models/models.dart';

/// What the app keeps on the device: whether the welcome screen was seen,
/// the theme choice, and a guest's pantry and saved recipes. Reads come from memory; every
/// change is written through to [SharedPreferences] when one is attached.
class LocalStore {
  LocalStore._(this._prefs);

  /// In-memory only (tests, demo).
  LocalStore.memory({
    bool welcomeSeen = false,
    ThemeMode themeMode = ThemeMode.system,
  }) : _prefs = null {
    _welcomeSeen = welcomeSeen;
    _themeMode = themeMode;
  }

  static const _kWelcome = 'welcome_seen';
  static const _kPantry = 'guest_pantry';
  static const _kSaved = 'guest_saved';
  static const _kNextId = 'guest_next_id';
  static const _kTheme = 'theme_mode';

  static Future<LocalStore> load() async =>
      _read(await SharedPreferences.getInstance());

  static LocalStore _read(SharedPreferences prefs) {
    final store = LocalStore._(prefs);
    store._welcomeSeen = prefs.getBool(_kWelcome) ?? false;
    store._themeMode = ThemeMode.values.firstWhere(
      (m) => m.name == prefs.getString(_kTheme),
      orElse: () => ThemeMode.system,
    );
    store._nextId = prefs.getInt(_kNextId) ?? 1;
    try {
      final raw = jsonDecode(prefs.getString(_kPantry) ?? '[]');
      if (raw is List) {
        store._pantry.addAll([
          for (final e in raw)
            if (e is Map<String, dynamic>) Ingredient.fromJson(e),
        ]);
      }
    } on FormatException {
      // Corrupt entry: start with an empty pantry.
    }
    store._saved.addAll(
      (prefs.getStringList(_kSaved) ?? const []).map(int.tryParse).nonNulls,
    );
    return store;
  }

  final SharedPreferences? _prefs;

  bool _welcomeSeen = false;
  ThemeMode _themeMode = ThemeMode.system;
  int _nextId = 1;
  final List<Ingredient> _pantry = [];

  /// Most recently saved first.
  final List<int> _saved = [];

  bool get welcomeSeen => _welcomeSeen;

  Future<void> markWelcomeSeen() async {
    _welcomeSeen = true;
    await _prefs?.setBool(_kWelcome, true);
  }

  /// Light, dark, or follow the system (the default).
  ThemeMode get themeMode => _themeMode;

  Future<void> setThemeMode(ThemeMode mode) async {
    _themeMode = mode;
    await _prefs?.setString(_kTheme, mode.name);
  }

  /// Called after [clearGuestData], so caches of guest data can be dropped.
  VoidCallback? onGuestDataCleared;

  List<Ingredient> get pantry => List.unmodifiable(_pantry);
  List<int> get saved => List.unmodifiable(_saved);
  bool get hasGuestData => _pantry.isNotEmpty || _saved.isNotEmpty;

  Future<Ingredient> addIngredient(String name) async {
    final item = Ingredient(id: _nextId++, name: name);
    _pantry.add(item);
    await _savePantry();
    return item;
  }

  Future<void> renameIngredient(int id, String name) async {
    final i = _pantry.indexWhere((e) => e.id == id);
    if (i < 0) return;
    _pantry[i] = Ingredient(id: id, name: name);
    await _savePantry();
  }

  Future<void> removeIngredient(int id) async {
    _pantry.removeWhere((e) => e.id == id);
    await _savePantry();
  }

  Future<int> clearPantry() async {
    final count = _pantry.length;
    _pantry.clear();
    await _savePantry();
    return count;
  }

  Future<void> setSaved(int recipeId, bool saved) async {
    _saved.remove(recipeId);
    if (saved) _saved.insert(0, recipeId);
    await _prefs?.setStringList(_kSaved, [for (final id in _saved) '$id']);
  }

  /// Forgets the guest's pantry and saved recipes (keeps the welcome flag).
  Future<void> clearGuestData() async {
    _pantry.clear();
    _saved.clear();
    _nextId = 1;
    await _prefs?.remove(_kPantry);
    await _prefs?.remove(_kSaved);
    await _prefs?.remove(_kNextId);
    onGuestDataCleared?.call();
  }

  Future<void> _savePantry() async {
    final prefs = _prefs;
    if (prefs == null) return;
    await prefs.setString(
      _kPantry,
      jsonEncode([
        for (final i in _pantry) {'id': i.id, 'name': i.name},
      ]),
    );
    await prefs.setInt(_kNextId, _nextId);
  }
}
