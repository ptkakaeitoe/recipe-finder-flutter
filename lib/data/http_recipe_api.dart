import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../models/models.dart';
import 'recipe_api.dart';

/// Talks to the Express backend at `$baseUrl/api`.
///
/// With a [tokens] provider every request carries
/// `Authorization: Bearer <token>`; a 401 refreshes the session once and
/// retries. Without one (guests) only the public catalogue works, and the
/// pantry is passed as `pantry=` query parameters ([CatalogApi]).
class HttpRecipeApi implements RecipeApi, CatalogApi {
  HttpRecipeApi({
    required String baseUrl,
    http.Client? client,
    this.tokens,
    this.timeout = const Duration(seconds: 15),
  }) : _base = Uri.parse(
         baseUrl.endsWith('/') ? '${baseUrl}api' : '$baseUrl/api',
       ),
       _client = client ?? http.Client();

  final Uri _base;
  final http.Client _client;
  final TokenProvider? tokens;
  final Duration timeout;

  static const signInAgain = 'Please sign in again.';

  /// Values may be strings or lists of strings (repeated parameters).
  Uri _uri(String path, [Map<String, Object>? query]) => _base.replace(
    path: '${_base.path}$path',
    queryParameters: (query == null || query.isEmpty) ? null : query,
  );

  Future<http.Response> _request(
    String method,
    Uri uri,
    Object? body,
    String? token,
  ) async {
    final request = http.Request(method, uri)
      ..headers.addAll({
        'Content-Type': 'application/json',
        'Accept': 'application/json',
        'Authorization': ?(token == null ? null : 'Bearer $token'),
      });
    if (body != null) request.body = jsonEncode(body);
    try {
      return await http.Response.fromStream(
        await _client.send(request).timeout(timeout),
      );
    } on TimeoutException {
      throw const ApiException('The server took too long to respond.');
    } catch (_) {
      throw const ApiException(
        "Can't reach the server. Check your connection.",
      );
    }
  }

  Future<Object?> _send(
    String method,
    String path, {
    Map<String, Object>? query,
    Object? body,
  }) async {
    final uri = _uri(path, query);
    final tokens = this.tokens;
    String? token;
    if (tokens != null) {
      token = await tokens.accessToken();
      if (token == null) throw const ApiException(signInAgain, statusCode: 401);
    }

    var response = await _request(method, uri, body, token);
    if (response.statusCode == 401 && tokens != null) {
      final fresh = await tokens.refreshAccessToken().catchError(
        (Object _) => null,
      );
      if (fresh == null) throw const ApiException(signInAgain, statusCode: 401);
      response = await _request(method, uri, body, fresh);
      if (response.statusCode == 401) {
        throw const ApiException(signInAgain, statusCode: 401);
      }
    }

    Object? decoded;
    if (response.body.isNotEmpty) {
      try {
        decoded = jsonDecode(utf8.decode(response.bodyBytes));
      } on FormatException {
        decoded = null;
      }
    }

    if (response.statusCode < 200 || response.statusCode >= 300) {
      final serverMessage = decoded is Map ? decoded['error'] : null;
      throw ApiException(
        serverMessage is String && serverMessage.trim().isNotEmpty
            ? serverMessage
            : _fallbackMessage(response.statusCode),
        statusCode: response.statusCode,
      );
    }
    return decoded;
  }

  static String _fallbackMessage(int status) => switch (status) {
    401 || 403 => 'Not authorised.',
    404 => 'Not found.',
    409 => 'Already exists.',
    >= 500 => 'The server had a problem. Please try again.',
    _ => 'Request failed ($status).',
  };

  static List<Map<String, dynamic>> _list(Object? json) => json is List
      ? [
          for (final e in json)
            if (e is Map<String, dynamic>) e,
        ]
      : const [];

  static Map<String, dynamic> _map(Object? json) =>
      json is Map<String, dynamic> ? json : const {};

  @override
  Future<List<Ingredient>> getIngredients() async =>
      _list(await _send('GET', '/ingredients'))
          .map(Ingredient.fromJson)
          .toList();

  @override
  Future<Ingredient> addIngredient(String name) async {
    final json = _map(
      await _send('POST', '/ingredients', body: {'name': name}),
    );
    return json.isEmpty
        ? Ingredient(id: 0, name: name)
        : Ingredient.fromJson(json);
  }

  @override
  Future<void> updateIngredient(int id, String name) =>
      _send('PUT', '/ingredients/$id', body: {'name': name});

  @override
  Future<void> deleteIngredient(int id) => _send('DELETE', '/ingredients/$id');

  @override
  Future<int> clearPantry() async {
    final deleted = _map(await _send('DELETE', '/ingredients'))['deleted'];
    return deleted is num ? deleted.round() : 0;
  }

  static Map<String, Object> _pantry(List<String> pantry) => {
    if (pantry.isNotEmpty) 'pantry': pantry,
  };

  @override
  Future<List<RecipeSummary>> getRecommendations({
    int limit = 50,
    List<String> pantry = const [],
  }) async => _list(
    await _send(
      'GET',
      '/recommendations',
      query: {'limit': '$limit', ..._pantry(pantry)},
    ),
  ).map(RecipeSummary.fromJson).toList();

  @override
  Future<RecipePage> getRecipes({
    String search = '',
    String? category,
    int limit = 30,
    int offset = 0,
    List<String> pantry = const [],
  }) async {
    final json = await _send(
      'GET',
      '/recipes',
      query: {
        if (search.trim().isNotEmpty) 'search': search.trim(),
        if (category != null && category.isNotEmpty) 'category': category,
        'limit': '$limit',
        'offset': '$offset',
        ..._pantry(pantry),
      },
    );
    return RecipePage.fromJson(_map(json));
  }

  @override
  Future<List<RecipeSummary>> getRecipesByIds(
    List<int> ids, {
    List<String> pantry = const [],
  }) async {
    if (ids.isEmpty) return const [];
    final json = await _send(
      'GET',
      '/recipes',
      query: {
        'ids': [for (final id in ids) '$id'],
        'limit': '${ids.length}',
        ..._pantry(pantry),
      },
    );
    return RecipePage.fromJson(_map(json)).items;
  }

  @override
  Future<List<String>> getCategories() async {
    final json = await _send('GET', '/categories');
    return json is List
        ? [
            for (final e in json)
              if (e is String && e.isNotEmpty) e,
          ]
        : const [];
  }

  @override
  Future<RecipeDetail> getRecipe(
    int id, {
    List<String> pantry = const [],
  }) async => RecipeDetail.fromJson(
    _map(await _send('GET', '/recipes/$id', query: _pantry(pantry))),
  );

  @override
  Future<List<RecipeSummary>> getSaved() async =>
      _list(await _send('GET', '/saved')).map(RecipeSummary.fromJson).toList();

  @override
  Future<bool> setSaved(int recipeId, bool saved) async {
    final json = _map(
      await _send(saved ? 'PUT' : 'DELETE', '/saved/$recipeId'),
    );
    final value = json['saved'];
    return value is bool ? value : saved;
  }

  @override
  Future<ImportResult> importGuestData({
    required List<String> pantry,
    required List<int> saved,
  }) async {
    final json = _map(
      await _send('POST', '/import', body: {'pantry': pantry, 'saved': saved}),
    );
    int count(Object? v) => v is num ? v.round() : 0;
    return ImportResult(
      pantryAdded: count(json['pantry_added']),
      savedAdded: count(json['saved_added']),
    );
  }

  @override
  Future<void> deleteAccount() => _send('DELETE', '/account');
}
