import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

/// One cached response: the JSON value and when it was fetched.
class CacheEntry {
  const CacheEntry(this.value, this.savedAt, this.raw);

  final Object? value;
  final DateTime savedAt;

  /// [value] encoded, for cheap "did it change" checks.
  final String raw;
}

/// Small persistent JSON cache for catalogue responses, stored in
/// [SharedPreferences] (or memory only). Entries are namespaced by a scope
/// (`guest` or `user:<id>`) so accounts on one device never share data.
/// Keeps at most [maxEntries]; the oldest go first.
class CatalogCache {
  CatalogCache(SharedPreferences prefs, {this.maxEntries = 100})
    : _prefs = prefs {
    for (final key in prefs.getKeys()) {
      if (!key.startsWith(_prefix)) continue;
      final entry = _decode(prefs.getString(key));
      if (entry == null) {
        prefs.remove(key);
      } else {
        _index[key] = entry.savedAt.millisecondsSinceEpoch;
      }
    }
  }

  /// Memory only (tests, demo).
  CatalogCache.memory({this.maxEntries = 100}) : _prefs = null;

  static const _prefix = 'rf_cache|';

  final SharedPreferences? _prefs;
  final int maxEntries;
  final Map<String, String> _memory = {};

  /// Key → saved-at millis, for eviction.
  final Map<String, int> _index = {};

  static String _key(String scope, String request) =>
      '$_prefix${Uri.encodeComponent(scope)}|$request';

  static CacheEntry? _decode(String? stored) {
    if (stored == null) return null;
    try {
      final json = jsonDecode(stored);
      if (json is! Map<String, dynamic>) return null;
      final t = json['t'];
      if (t is! int) return null;
      final value = json['v'];
      return CacheEntry(
        value,
        DateTime.fromMillisecondsSinceEpoch(t),
        jsonEncode(value),
      );
    } on FormatException {
      return null;
    }
  }

  CacheEntry? read(String scope, String request) {
    final key = _key(scope, request);
    final prefs = _prefs;
    return _decode(prefs == null ? _memory[key] : prefs.getString(key));
  }

  Future<void> write(
    String scope,
    String request,
    Object? value,
    DateTime savedAt,
  ) async {
    final key = _key(scope, request);
    final stored = jsonEncode({
      't': savedAt.millisecondsSinceEpoch,
      'v': value,
    });
    _index[key] = savedAt.millisecondsSinceEpoch;
    if (_prefs == null) {
      _memory[key] = stored;
    } else {
      await _prefs.setString(key, stored);
    }
    await _evict();
  }

  /// Removes one scope's entries, or everything.
  Future<void> clear({String? scope}) async {
    final prefix = scope == null
        ? _prefix
        : '$_prefix${Uri.encodeComponent(scope)}|';
    final keys = _index.keys.where((k) => k.startsWith(prefix)).toList();
    for (final key in keys) {
      await _remove(key);
    }
  }

  Future<void> _remove(String key) async {
    _index.remove(key);
    _memory.remove(key);
    await _prefs?.remove(key);
  }

  Future<void> _evict() async {
    if (_index.length <= maxEntries) return;
    final oldest = _index.entries.toList()
      ..sort((a, b) => a.value.compareTo(b.value));
    for (final e in oldest.take(_index.length - maxEntries)) {
      await _remove(e.key);
    }
  }
}
