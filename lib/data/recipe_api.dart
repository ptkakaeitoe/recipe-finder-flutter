import '../models/models.dart';

/// Everything the app needs from the backend. Implemented by
/// [HttpRecipeApi] (signed in, real backend), [GuestRecipeApi] (guest:
/// pantry and saved on the device) and [FakeRecipeApi] (in-memory).
abstract interface class RecipeApi {
  Future<List<Ingredient>> getIngredients();
  Future<Ingredient> addIngredient(String name);
  Future<void> updateIngredient(int id, String name);
  Future<void> deleteIngredient(int id);

  /// Empties the pantry; returns how many items were removed.
  Future<int> clearPantry();

  /// Recipes with at least one pantry match, best match first.
  Future<List<RecipeSummary>> getRecommendations({int limit = 50});

  Future<RecipePage> getRecipes({
    String search = '',
    String? category,
    int limit = 30,
    int offset = 0,
  });

  Future<List<String>> getCategories();
  Future<RecipeDetail> getRecipe(int id);

  Future<List<RecipeSummary>> getSaved();

  /// Saves or unsaves a recipe; returns the new saved state.
  Future<bool> setSaved(int recipeId, bool saved);

  /// Copies a guest's pantry and saved recipes into the signed-in account.
  Future<ImportResult> importGuestData({
    required List<String> pantry,
    required List<int> saved,
  });

  /// Deletes the signed-in account and all its data.
  Future<void> deleteAccount();
}

/// The public catalogue, matched against a pantry passed by the caller.
/// Used for guests, whose pantry lives on the device.
abstract interface class CatalogApi {
  Future<List<RecipeSummary>> getRecommendations({
    int limit = 50,
    List<String> pantry = const [],
  });

  Future<RecipePage> getRecipes({
    String search = '',
    String? category,
    int limit = 30,
    int offset = 0,
    List<String> pantry = const [],
  });

  /// The given recipes, in the given order.
  Future<List<RecipeSummary>> getRecipesByIds(
    List<int> ids, {
    List<String> pantry = const [],
  });

  Future<List<String>> getCategories();
  Future<RecipeDetail> getRecipe(int id, {List<String> pantry = const []});
}

/// Supplies the bearer token for signed-in requests.
abstract interface class TokenProvider {
  /// The current access token, refreshed first if it has expired.
  Future<String?> accessToken();

  /// Forces a refresh (after a 401); null when the session is gone.
  Future<String?> refreshAccessToken();
}

class ImportResult {
  const ImportResult({required this.pantryAdded, required this.savedAdded});

  final int pantryAdded;
  final int savedAdded;
}

class ApiException implements Exception {
  const ApiException(this.message, {this.statusCode});

  /// Human-readable; safe to show in the UI.
  final String message;
  final int? statusCode;

  bool get isConflict => statusCode == 409;
  bool get isUnauthorized => statusCode == 401;

  @override
  String toString() => message;
}

/// Turns any error into a short message for the UI.
String errorMessage(Object error) => error is ApiException
    ? error.message
    : 'Something went wrong. Please try again.';
