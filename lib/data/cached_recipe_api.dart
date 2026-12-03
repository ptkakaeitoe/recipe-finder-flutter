import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../models/models.dart';
import 'catalog_cache.dart';
import 'recipe_api.dart';

/// An API that can serve cached data while offline.
abstract interface class OfflineAware {
  /// True while the last network attempt failed and cached data is shown.
  ValueListenable<bool> get offline;

  /// Notifies when a background refresh brought newer data.
  Listenable get updates;
}

/// Stale-while-revalidate cache around a [RecipeApi] for the read-only
/// calls (recommendations, recipe list and detail, categories, saved list
/// and the pantry list):
///
/// * fresh entry (younger than [freshFor]): served, no request;
/// * stale entry: served at once and refreshed in the background; if the
///   refresh differs, [updates] fires so screens reload;
/// * no entry, or the data was changed by this user since it was cached:
///   network first, falling back to the cached copy when offline.
///
/// Writes pass straight through and mark every earlier entry as outdated.
/// Entries are stored under [scope] (`guest` or `user:<id>`).
class CachedRecipeApi implements RecipeApi, OfflineAware {
  CachedRecipeApi(
    this.inner, {
    required this.cache,
    required this.scope,
    this.freshFor = const Duration(seconds: 30),
    DateTime Function()? now,
  }) : _now = now ?? DateTime.now;

  final RecipeApi inner;
  final CatalogCache cache;
  final String scope;
  final Duration freshFor;
  final DateTime Function() _now;

  final _offline = ValueNotifier(false);
  final _updates = _Updates();

  @override
  ValueListenable<bool> get offline => _offline;

  @override
  Listenable get updates => _updates;

  /// Entries saved at or before this time are not trusted for
  /// stale-while-revalidate (the user changed something since).
  DateTime? _changedAt;
  final Set<String> _refreshing = {};

  /// Network failures and server errors fall back to the cache; client
  /// errors (404, 401...) are real answers and are passed on.
  static bool isOfflineError(Object error) => error is ApiException
      ? error.statusCode == null || error.statusCode! >= 500
      : true;

  Future<T> _read<T>(
    String request,
    Future<T> Function() fetch,
    Object? Function(T value) encode,
    T Function(Object? json) decode,
  ) async {
    final entry = cache.read(scope, request);
    T? cached;
    if (entry != null) {
      try {
        cached = decode(entry.value);
      } catch (_) {
        cached = null; // Unreadable (older format): treat as missing.
      }
    }
    final changedAt = _changedAt;
    final trusted =
        cached != null &&
        (changedAt == null || entry!.savedAt.isAfter(changedAt));

    if (trusted) {
      if (_now().difference(entry!.savedAt) >= freshFor) {
        _refresh(request, fetch, encode, entry.raw);
      }
      return cached as T;
    }

    try {
      final value = await fetch();
      _offline.value = false;
      await cache.write(scope, request, encode(value), _now());
      return value;
    } catch (e) {
      if (cached != null && isOfflineError(e)) {
        _offline.value = true;
        return cached as T;
      }
      rethrow;
    }
  }

  void _refresh<T>(
    String request,
    Future<T> Function() fetch,
    Object? Function(T value) encode,
    String raw,
  ) {
    if (!_refreshing.add(request)) return;
    fetch()
        .then((value) async {
          _offline.value = false;
          final json = encode(value);
          final changed = jsonEncode(json) != raw;
          await cache.write(scope, request, json, _now());
          if (changed) _updates.ping();
        })
        .catchError((Object e) {
          if (isOfflineError(e)) _offline.value = true;
        })
        .whenComplete(() => _refreshing.remove(request));
  }

  Future<T> _write<T>(Future<T> future) async {
    final value = await future;
    _changedAt = _now();
    _offline.value = false;
    return value;
  }

  // Reads -------------------------------------------------------------------

  static List<RecipeSummary> _summaries(Object? json) => [
    for (final e in json as List)
      RecipeSummary.fromJson(e as Map<String, dynamic>),
  ];

  static List<Map<String, Object?>> _encodeSummaries(List<RecipeSummary> l) => [
    for (final r in l) r.toJson(),
  ];

  @override
  Future<List<Ingredient>> getIngredients() => _read(
    'pantry',
    inner.getIngredients,
    (l) => [for (final i in l) i.toJson()],
    (json) => [
      for (final e in json as List)
        Ingredient.fromJson(e as Map<String, dynamic>),
    ],
  );

  @override
  Future<List<RecipeSummary>> getRecommendations({int limit = 50}) => _read(
    'recommendations?limit=$limit',
    () => inner.getRecommendations(limit: limit),
    _encodeSummaries,
    _summaries,
  );

  @override
  Future<RecipePage> getRecipes({
    String search = '',
    String? category,
    int limit = 30,
    int offset = 0,
  }) {
    final query = Uri(
      queryParameters: {
        'search': search.trim(),
        'category': category ?? '',
        'limit': '$limit',
        'offset': '$offset',
      },
    ).query;
    return _read(
      'recipes?$query',
      () => inner.getRecipes(
        search: search,
        category: category,
        limit: limit,
        offset: offset,
      ),
      (page) => page.toJson(),
      (json) => RecipePage.fromJson(json as Map<String, dynamic>),
    );
  }

  @override
  Future<List<String>> getCategories() => _read(
    'categories',
    inner.getCategories,
    (l) => l,
    (json) => [for (final e in json as List) e as String],
  );

  @override
  Future<RecipeDetail> getRecipe(int id) => _read(
    'recipe/$id',
    () => inner.getRecipe(id),
    (r) => r.toJson(),
    (json) => RecipeDetail.fromJson(json as Map<String, dynamic>),
  );

  @override
  Future<List<RecipeSummary>> getSaved() =>
      _read('saved', inner.getSaved, _encodeSummaries, _summaries);

  // Writes ------------------------------------------------------------------

  @override
  Future<Ingredient> addIngredient(String name) =>
      _write(inner.addIngredient(name));

  @override
  Future<void> updateIngredient(int id, String name) =>
      _write(inner.updateIngredient(id, name));

  @override
  Future<void> deleteIngredient(int id) => _write(inner.deleteIngredient(id));

  @override
  Future<int> clearPantry() => _write(inner.clearPantry());

  @override
  Future<bool> setSaved(int recipeId, bool saved) =>
      _write(inner.setSaved(recipeId, saved));

  @override
  Future<ImportResult> importGuestData({
    required List<String> pantry,
    required List<int> saved,
  }) => _write(inner.importGuestData(pantry: pantry, saved: saved));

  @override
  Future<void> deleteAccount() async {
    await inner.deleteAccount();
    await cache.clear(scope: scope);
  }
}

/// Coalesces several refreshes finishing together into one notification.
class _Updates extends ChangeNotifier {
  bool _scheduled = false;

  void ping() {
    if (_scheduled) return;
    _scheduled = true;
    scheduleMicrotask(() {
      _scheduled = false;
      notifyListeners();
    });
  }
}
