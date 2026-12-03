import '../models/models.dart';
import 'local_store.dart';
import 'recipe_api.dart';

/// The API for guests: pantry and saved recipes live on the device
/// ([LocalStore]); recipes come from the public catalogue, matched against
/// the local pantry. The server knows nothing about guests, so saved flags
/// are overlaid from the local list.
class GuestRecipeApi implements RecipeApi {
  GuestRecipeApi({required this.store, required this.catalog});

  final LocalStore store;
  final CatalogApi catalog;

  static String _norm(String s) => s.trim().toLowerCase();

  List<String> get _pantry => [for (final i in store.pantry) i.name];

  RecipeSummary _overlay(RecipeSummary r) =>
      r.withSaved(store.saved.contains(r.id));

  // Pantry ------------------------------------------------------------------

  @override
  Future<List<Ingredient>> getIngredients() async => store.pantry;

  @override
  Future<Ingredient> addIngredient(String name) async {
    final trimmed = name.trim();
    if (trimmed.isEmpty) {
      throw const ApiException('Name is required', statusCode: 400);
    }
    if (store.pantry.any((i) => _norm(i.name) == _norm(trimmed))) {
      throw ApiException('$trimmed is already in your pantry', statusCode: 409);
    }
    return store.addIngredient(trimmed);
  }

  @override
  Future<void> updateIngredient(int id, String name) async {
    final trimmed = name.trim();
    if (trimmed.isEmpty) {
      throw const ApiException('Name is required', statusCode: 400);
    }
    if (store.pantry.any(
      (i) => i.id != id && _norm(i.name) == _norm(trimmed),
    )) {
      throw ApiException('$trimmed is already in your pantry', statusCode: 409);
    }
    await store.renameIngredient(id, trimmed);
  }

  @override
  Future<void> deleteIngredient(int id) => store.removeIngredient(id);

  @override
  Future<int> clearPantry() => store.clearPantry();

  // Catalogue ---------------------------------------------------------------

  @override
  Future<List<RecipeSummary>> getRecommendations({int limit = 50}) async {
    final pantry = _pantry;
    if (pantry.isEmpty) return const [];
    final list = await catalog.getRecommendations(limit: limit, pantry: pantry);
    return list.map(_overlay).toList();
  }

  @override
  Future<RecipePage> getRecipes({
    String search = '',
    String? category,
    int limit = 30,
    int offset = 0,
  }) async {
    final page = await catalog.getRecipes(
      search: search,
      category: category,
      limit: limit,
      offset: offset,
      pantry: _pantry,
    );
    return page.mapItems(_overlay);
  }

  @override
  Future<List<String>> getCategories() => catalog.getCategories();

  @override
  Future<RecipeDetail> getRecipe(int id) async {
    final recipe = await catalog.getRecipe(id, pantry: _pantry);
    return recipe.withSaved(store.saved.contains(id));
  }

  // Saved -------------------------------------------------------------------

  @override
  Future<List<RecipeSummary>> getSaved() async {
    final ids = store.saved;
    if (ids.isEmpty) return const [];
    final items = await catalog.getRecipesByIds(ids, pantry: _pantry);
    final order = {for (var i = 0; i < ids.length; i++) ids[i]: i};
    return [
      for (final r in items)
        if (order.containsKey(r.id)) r.withSaved(true),
    ]..sort((a, b) => order[a.id]!.compareTo(order[b.id]!));
  }

  @override
  Future<bool> setSaved(int recipeId, bool saved) async {
    await store.setSaved(recipeId, saved);
    return saved;
  }

  // Account -----------------------------------------------------------------

  static const _signInFirst = ApiException('Sign in first.', statusCode: 401);

  @override
  Future<ImportResult> importGuestData({
    required List<String> pantry,
    required List<int> saved,
  }) => Future.error(_signInFirst);

  @override
  Future<void> deleteAccount() => Future.error(_signInFirst);
}
