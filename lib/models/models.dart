// Data models matching the backend API contract. Parsing is lenient: any
// field may be missing or null.

int _int(Object? v, [int fallback = 0]) {
  if (v is int) return v;
  if (v is num) return v.round();
  if (v is String) return num.tryParse(v)?.round() ?? fallback;
  return fallback;
}

String? _str(Object? v) {
  if (v == null) return null;
  final s = v.toString().trim();
  return s.isEmpty ? null : s;
}

List<String> _strings(Object? v) {
  if (v is! List) return const [];
  return [for (final e in v) ?_str(e)];
}

bool _bool(Object? v) => v == true || v == 1 || v == 'true';

class Ingredient {
  const Ingredient({required this.id, required this.name});

  final int id;
  final String name;

  factory Ingredient.fromJson(Map<String, dynamic> json) =>
      Ingredient(id: _int(json['id']), name: _str(json['name']) ?? '');

  Map<String, Object?> toJson() => {'id': id, 'name': name};
}

/// Fields shared by list items and the full recipe.
mixin RecipeMatch {
  int get totalIngredients;
  int get availableCount;
  List<String> get missingIngredients;
  int get matchPercentage;

  bool get hasEverything => totalIngredients > 0 && missingIngredients.isEmpty;
}

class RecipeSummary with RecipeMatch {
  const RecipeSummary({
    required this.id,
    required this.name,
    this.category,
    this.area,
    this.imageUrl,
    this.totalIngredients = 0,
    this.availableCount = 0,
    this.missingIngredients = const [],
    this.matchPercentage = 0,
    this.isSaved = false,
  });

  final int id;
  final String name;
  final String? category;
  final String? area;
  final String? imageUrl;
  @override
  final int totalIngredients;
  @override
  final int availableCount;
  @override
  final List<String> missingIngredients;
  @override
  final int matchPercentage;
  final bool isSaved;

  factory RecipeSummary.fromJson(Map<String, dynamic> json) => RecipeSummary(
    id: _int(json['id']),
    name: _str(json['name']) ?? 'Untitled recipe',
    category: _str(json['category']),
    area: _str(json['area']),
    imageUrl: _str(json['image_url']),
    totalIngredients: _int(json['total_ingredients']),
    availableCount: _int(json['available_count']),
    missingIngredients: _strings(json['missing_ingredients']),
    matchPercentage: _int(json['match_percentage']),
    isSaved: _bool(json['is_saved']),
  );

  RecipeSummary withSaved(bool saved) => saved == isSaved
      ? this
      : RecipeSummary.fromJson({...toJson(), 'is_saved': saved});

  Map<String, Object?> toJson() => {
    'id': id,
    'name': name,
    'category': category,
    'area': area,
    'image_url': imageUrl,
    'total_ingredients': totalIngredients,
    'available_count': availableCount,
    'missing_ingredients': missingIngredients,
    'match_percentage': matchPercentage,
    'is_saved': isSaved,
  };
}

class RecipePage {
  const RecipePage({required this.items, required this.total});

  final List<RecipeSummary> items;
  final int total;

  RecipePage mapItems(RecipeSummary Function(RecipeSummary) f) =>
      RecipePage(items: items.map(f).toList(), total: total);

  factory RecipePage.fromJson(Map<String, dynamic> json) {
    final raw = json['items'];
    final items = raw is List
        ? [
            for (final e in raw)
              if (e is Map<String, dynamic>) RecipeSummary.fromJson(e),
          ]
        : <RecipeSummary>[];
    return RecipePage(items: items, total: _int(json['total'], items.length));
  }

  Map<String, Object?> toJson() => {
    'items': [for (final r in items) r.toJson()],
    'total': total,
  };
}

class RecipeIngredient {
  const RecipeIngredient({
    required this.name,
    this.measure,
    this.inPantry = false,
    this.staple = false,
  });

  final String name;
  final String? measure;
  final bool inPantry;

  /// Salt, water, pepper and similar: shown, but not counted in the match.
  final bool staple;

  factory RecipeIngredient.fromJson(Map<String, dynamic> json) =>
      RecipeIngredient(
        name: _str(json['name']) ?? '',
        measure: _str(json['measure']),
        inPantry: _bool(json['in_pantry']),
        staple: _bool(json['staple']),
      );

  Map<String, Object?> toJson() => {
    'name': name,
    'measure': measure,
    'in_pantry': inPantry,
    'staple': staple,
  };
}

class RecipeDetail with RecipeMatch {
  const RecipeDetail({
    required this.id,
    required this.name,
    this.category,
    this.area,
    this.tags = const [],
    this.imageUrl,
    this.youtubeUrl,
    this.sourceUrl,
    this.steps = const [],
    this.ingredients = const [],
    this.totalIngredients = 0,
    this.availableCount = 0,
    this.missingIngredients = const [],
    this.matchPercentage = 0,
    this.isSaved = false,
  });

  final int id;
  final String name;
  final String? category;
  final String? area;
  final List<String> tags;
  final String? imageUrl;
  final String? youtubeUrl;
  final String? sourceUrl;
  final List<String> steps;
  final List<RecipeIngredient> ingredients;

  RecipeDetail withSaved(bool saved) => saved == isSaved
      ? this
      : RecipeDetail(
          id: id,
          name: name,
          category: category,
          area: area,
          tags: tags,
          imageUrl: imageUrl,
          youtubeUrl: youtubeUrl,
          sourceUrl: sourceUrl,
          steps: steps,
          ingredients: ingredients,
          totalIngredients: totalIngredients,
          availableCount: availableCount,
          missingIngredients: missingIngredients,
          matchPercentage: matchPercentage,
          isSaved: saved,
        );

  @override
  final int totalIngredients;
  @override
  final int availableCount;
  @override
  final List<String> missingIngredients;
  @override
  final int matchPercentage;
  final bool isSaved;

  Map<String, Object?> toJson() => {
    'id': id,
    'name': name,
    'category': category,
    'area': area,
    'tags': tags,
    'image_url': imageUrl,
    'youtube_url': youtubeUrl,
    'source_url': sourceUrl,
    'steps': steps,
    'ingredients': [for (final i in ingredients) i.toJson()],
    'total_ingredients': totalIngredients,
    'available_count': availableCount,
    'missing_ingredients': missingIngredients,
    'match_percentage': matchPercentage,
    'is_saved': isSaved,
  };

  factory RecipeDetail.fromJson(Map<String, dynamic> json) {
    final rawIngredients = json['ingredients'];
    return RecipeDetail(
      id: _int(json['id']),
      name: _str(json['name']) ?? 'Untitled recipe',
      category: _str(json['category']),
      area: _str(json['area']),
      tags: _strings(json['tags']),
      imageUrl: _str(json['image_url']),
      youtubeUrl: _str(json['youtube_url']),
      sourceUrl: _str(json['source_url']),
      steps: _strings(json['steps']),
      ingredients: rawIngredients is List
          ? [
              for (final e in rawIngredients)
                if (e is Map<String, dynamic>) RecipeIngredient.fromJson(e),
            ].where((i) => i.name.isNotEmpty).toList()
          : const [],
      totalIngredients: _int(json['total_ingredients']),
      availableCount: _int(json['available_count']),
      missingIngredients: _strings(json['missing_ingredients']),
      matchPercentage: _int(json['match_percentage']),
      isSaved: _bool(json['is_saved']),
    );
  }
}

/// "Japanese · Chicken", or null when both are missing.
String? recipeMeta(String? area, String? category) {
  final parts = [?area, ?category];
  return parts.isEmpty ? null : parts.join(' · ');
}
