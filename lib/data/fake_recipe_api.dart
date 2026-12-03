import 'dart:async';

import '../models/models.dart';
import 'recipe_api.dart';
import 'sample_recipes.dart';

/// In-memory backend with real TheMealDB sample data. Mirrors the server's
/// matching rules: case-insensitive name match, staples shown but excluded
/// from counts. Run the app with `--dart-define=USE_FAKE_API=true` to use it.
///
/// [asCatalog] serves the same recipes as a guest catalogue, matched against
/// a pantry passed by the caller.
class FakeRecipeApi implements RecipeApi {
  FakeRecipeApi({
    this.latency = Duration.zero,
    List<String> pantry = defaultPantry,
    Set<int> saved = const {},
    this.recipes = sampleRecipes,
    this.categories = sampleCategories,
  }) : _saved = {...saved} {
    for (final name in pantry) {
      _pantry.add(Ingredient(id: _nextId++, name: name));
    }
  }

  static const defaultPantry = [
    'Chicken breasts',
    'Eggs',
    'Garlic',
    'Onion',
    'Spaghetti',
    'Parmesan',
    'Butter',
    'Tomatoes',
  ];

  static const staples = {
    'salt',
    'sea salt',
    'water',
    'pepper',
    'black pepper',
  };

  final Duration latency;
  final List<Map<String, Object?>> recipes;
  final List<String> categories;
  final List<Ingredient> _pantry = [];
  final Set<int> _saved;
  int _nextId = 1;

  Future<void> _wait() =>
      latency == Duration.zero ? Future.value() : Future.delayed(latency);

  static String _norm(String s) => s.trim().toLowerCase();

  Set<String> get _pantryNames => {for (final i in _pantry) _norm(i.name)};

  List<Map<String, Object?>> _ingredientsOf(Map<String, Object?> r) =>
      (r['ingredients'] as List).cast<Map<String, Object?>>();

  Set<String> _pantryFor(List<String>? names) =>
      names == null ? _pantryNames : {for (final n in names) _norm(n)};

  Map<String, Object?> _match(Map<String, Object?> r, Set<String> pantry) {
    var total = 0;
    var available = 0;
    final missing = <String>[];
    for (final i in _ingredientsOf(r)) {
      final name = i['name'] as String;
      if (staples.contains(_norm(name))) continue;
      total++;
      if (pantry.contains(_norm(name))) {
        available++;
      } else {
        missing.add(name);
      }
    }
    return {
      'total_ingredients': total,
      'available_count': available,
      'missing_ingredients': missing,
      'match_percentage': total == 0 ? 0 : (available * 100 / total).round(),
      'is_saved': _saved.contains(r['id']),
    };
  }

  RecipeSummary _summary(Map<String, Object?> r, [Set<String>? pantry]) =>
      RecipeSummary.fromJson({
        'id': r['id'],
        'name': r['name'],
        'category': r['category'],
        'area': r['area'],
        'image_url': r['image_url'],
        ..._match(r, pantry ?? _pantryNames),
      });

  // Ingredients -------------------------------------------------------------

  @override
  Future<List<Ingredient>> getIngredients() async {
    await _wait();
    return List.of(_pantry);
  }

  @override
  Future<Ingredient> addIngredient(String name) async {
    await _wait();
    final trimmed = name.trim();
    if (trimmed.isEmpty) {
      throw const ApiException('Name is required', statusCode: 400);
    }
    if (_pantryNames.contains(_norm(trimmed))) {
      throw ApiException('$trimmed is already in your pantry', statusCode: 409);
    }
    final ingredient = Ingredient(id: _nextId++, name: trimmed);
    _pantry.add(ingredient);
    return ingredient;
  }

  @override
  Future<void> updateIngredient(int id, String name) async {
    await _wait();
    final index = _pantry.indexWhere((i) => i.id == id);
    if (index < 0) {
      throw const ApiException('Ingredient not found', statusCode: 404);
    }
    _pantry[index] = Ingredient(id: id, name: name.trim());
  }

  @override
  Future<void> deleteIngredient(int id) async {
    await _wait();
    _pantry.removeWhere((i) => i.id == id);
  }

  @override
  Future<int> clearPantry() async {
    await _wait();
    final count = _pantry.length;
    _pantry.clear();
    return count;
  }

  // Recipes -----------------------------------------------------------------

  @override
  Future<List<RecipeSummary>> getRecommendations({int limit = 50}) =>
      _recommendations(limit, null);

  Future<List<RecipeSummary>> _recommendations(
    int limit,
    List<String>? pantry,
  ) async {
    await _wait();
    final names = _pantryFor(pantry);
    final list =
        recipes
            .map((r) => _summary(r, names))
            .where((r) => r.matchPercentage > 0)
            .toList()
          ..sort((a, b) {
            final byMatch = b.matchPercentage.compareTo(a.matchPercentage);
            return byMatch != 0
                ? byMatch
                : a.missingIngredients.length.compareTo(
                    b.missingIngredients.length,
                  );
          });
    return list.take(limit).toList();
  }

  @override
  Future<RecipePage> getRecipes({
    String search = '',
    String? category,
    int limit = 30,
    int offset = 0,
  }) => _recipes(search, category, limit, offset, null);

  Future<RecipePage> _recipes(
    String search,
    String? category,
    int limit,
    int offset,
    List<String>? pantry,
  ) async {
    await _wait();
    final names = _pantryFor(pantry);
    final q = _norm(search);
    final matches = recipes.where((r) {
      if (category != null && r['category'] != category) return false;
      if (q.isEmpty) return true;
      if (_norm(r['name'] as String).contains(q)) return true;
      return _ingredientsOf(r)
          .any((i) => _norm(i['name'] as String).contains(q));
    }).toList();
    return RecipePage(
      items: matches
          .skip(offset)
          .take(limit)
          .map((r) => _summary(r, names))
          .toList(),
      total: matches.length,
    );
  }

  @override
  Future<List<String>> getCategories() async {
    await _wait();
    return List.of(categories);
  }

  Future<List<RecipeSummary>> _byIds(
    List<int> ids,
    List<String>? pantry,
  ) async {
    await _wait();
    final names = _pantryFor(pantry);
    return [
      for (final id in ids)
        ?recipes
            .where((r) => r['id'] == id)
            .map((r) => _summary(r, names))
            .firstOrNull,
    ];
  }

  @override
  Future<RecipeDetail> getRecipe(int id) => _recipe(id, null);

  Future<RecipeDetail> _recipe(int id, List<String>? pantry) async {
    await _wait();
    final r = recipes.where((r) => r['id'] == id).firstOrNull;
    if (r == null) {
      throw const ApiException('Recipe not found', statusCode: 404);
    }
    final names = _pantryFor(pantry);
    return RecipeDetail.fromJson({
      ...r,
      'ingredients': [
        for (final i in _ingredientsOf(r))
          {
            ...i,
            'in_pantry': names.contains(_norm(i['name'] as String)),
            'staple': staples.contains(_norm(i['name'] as String)),
          },
      ],
      ..._match(r, names),
    });
  }

  // Saved -------------------------------------------------------------------

  @override
  Future<List<RecipeSummary>> getSaved() async {
    await _wait();
    return recipes
        .where((r) => _saved.contains(r['id']))
        .map(_summary)
        .toList();
  }

  @override
  Future<bool> setSaved(int recipeId, bool saved) async {
    await _wait();
    saved ? _saved.add(recipeId) : _saved.remove(recipeId);
    return saved;
  }

  // Account -----------------------------------------------------------------

  @override
  Future<ImportResult> importGuestData({
    required List<String> pantry,
    required List<int> saved,
  }) async {
    await _wait();
    var pantryAdded = 0;
    for (final name in pantry) {
      final trimmed = name.trim();
      if (trimmed.isEmpty || _pantryNames.contains(_norm(trimmed))) continue;
      _pantry.add(Ingredient(id: _nextId++, name: trimmed));
      pantryAdded++;
    }
    var savedAdded = 0;
    for (final id in saved) {
      if (_saved.add(id)) savedAdded++;
    }
    return ImportResult(pantryAdded: pantryAdded, savedAdded: savedAdded);
  }

  @override
  Future<void> deleteAccount() async {
    await _wait();
    _pantry.clear();
    _saved.clear();
  }

  /// This fake as a guest catalogue: every call is matched against the
  /// pantry passed in, not the fake's own.
  late final CatalogApi asCatalog = _FakeCatalog(this);
}

class _FakeCatalog implements CatalogApi {
  _FakeCatalog(this._fake);
  final FakeRecipeApi _fake;

  @override
  Future<List<RecipeSummary>> getRecommendations({
    int limit = 50,
    List<String> pantry = const [],
  }) => _fake._recommendations(limit, pantry);

  @override
  Future<RecipePage> getRecipes({
    String search = '',
    String? category,
    int limit = 30,
    int offset = 0,
    List<String> pantry = const [],
  }) => _fake._recipes(search, category, limit, offset, pantry);

  @override
  Future<List<RecipeSummary>> getRecipesByIds(
    List<int> ids, {
    List<String> pantry = const [],
  }) => _fake._byIds(ids, pantry);

  @override
  Future<List<String>> getCategories() => _fake.getCategories();

  @override
  Future<RecipeDetail> getRecipe(int id, {List<String> pantry = const []}) =>
      _fake._recipe(id, pantry);
}
