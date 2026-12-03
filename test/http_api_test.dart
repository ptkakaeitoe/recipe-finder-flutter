import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:project/data/guest_recipe_api.dart';
import 'package:project/data/http_recipe_api.dart';
import 'package:project/data/local_store.dart';
import 'package:project/data/recipe_api.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  authTests();

  test('builds recipe queries and parses recipe pages', () async {
    late http.Request seen;
    final api = HttpRecipeApi(
      baseUrl: 'https://example.test',
      client: MockClient((request) async {
        seen = request;
        return http.Response(
          jsonEncode({
            'items': [
              {
                'id': 1,
                'name': 'Shakshuka',
                'area': null,
                'image_url': '',
                'missing_ingredients': null,
                'match_percentage': 66.6,
              },
            ],
            'total': 41,
          }),
          200,
        );
      }),
    );

    final page = await api.getRecipes(search: ' egg ', category: 'Vegetarian');

    expect(seen.headers.containsKey('x-api-key'), isFalse);
    expect(seen.url.path, '/api/recipes');
    expect(seen.url.queryParameters, {
      'search': 'egg',
      'category': 'Vegetarian',
      'limit': '30',
      'offset': '0',
    });
    expect(page.total, 41);
    final item = page.items.single;
    expect(item.name, 'Shakshuka');
    expect(item.area, isNull);
    expect(item.imageUrl, isNull);
    expect(item.missingIngredients, isEmpty);
    expect(item.matchPercentage, 67);
  });

  test('surfaces the server error message', () async {
    final api = HttpRecipeApi(
      baseUrl: 'https://example.test/',
      client: MockClient(
        (_) async => http.Response(
          jsonEncode({'error': 'Ingredient already exists'}),
          409,
        ),
      ),
    );

    await expectLater(
      api.addIngredient('Eggs'),
      throwsA(
        isA<ApiException>()
            .having((e) => e.message, 'message', 'Ingredient already exists')
            .having((e) => e.isConflict, 'isConflict', true),
      ),
    );
  });

  test('save and unsave use PUT and DELETE', () async {
    final calls = <String>[];
    final api = HttpRecipeApi(
      baseUrl: 'https://example.test',
      client: MockClient((r) async {
        calls.add('${r.method} ${r.url.path}');
        return http.Response(jsonEncode({'saved': r.method == 'PUT'}), 200);
      }),
    );

    expect(await api.setSaved(52772, true), isTrue);
    expect(await api.setSaved(52772, false), isFalse);
    expect(calls, ['PUT /api/saved/52772', 'DELETE /api/saved/52772']);
  });

  test('parses recipe detail with nulls', () async {
    final api = HttpRecipeApi(
      baseUrl: 'https://example.test',
      client: MockClient(
        (_) async => http.Response(
          jsonEncode({
            'id': '7',
            'name': 'Corba',
            'tags': null,
            'youtube_url': null,
            'source_url': '',
            'steps': ['Fry onion', '', 'Add lentils'],
            'ingredients': [
              {
                'name': 'Salt',
                'measure': null,
                'in_pantry': false,
                'staple': true,
              },
              {'name': 'Lentils', 'measure': '1 cup', 'in_pantry': true},
            ],
          }),
          200,
        ),
      ),
    );

    final r = await api.getRecipe(7);
    expect(r.id, 7);
    expect(r.tags, isEmpty);
    expect(r.youtubeUrl, isNull);
    expect(r.sourceUrl, isNull);
    expect(r.steps, ['Fry onion', 'Add lentils']);
    expect(r.ingredients.first.staple, isTrue);
    expect(r.ingredients.last.inPantry, isTrue);
  });
}

class FakeTokens implements TokenProvider {
  FakeTokens(this.tokens);

  /// Token returned now; refresh pops the next one.
  final List<String?> tokens;
  int refreshes = 0;

  @override
  Future<String?> accessToken() async => tokens.first;

  @override
  Future<String?> refreshAccessToken() async {
    refreshes++;
    tokens.removeAt(0);
    return tokens.isEmpty ? null : tokens.first;
  }
}

void authTests() {
  test('sends the bearer token', () async {
    final seen = <String?>[];
    final api = HttpRecipeApi(
      baseUrl: 'https://example.test',
      tokens: FakeTokens(['abc']),
      client: MockClient((r) async {
        seen.add(r.headers['Authorization']);
        return http.Response('[]', 200);
      }),
    );
    await api.getIngredients();
    expect(seen, ['Bearer abc']);
  });

  test('on 401 refreshes once and retries with the new token', () async {
    final seen = <String?>[];
    final tokens = FakeTokens(['old', 'new']);
    final api = HttpRecipeApi(
      baseUrl: 'https://example.test',
      tokens: tokens,
      client: MockClient((r) async {
        seen.add(r.headers['Authorization']);
        return r.headers['Authorization'] == 'Bearer new'
            ? http.Response(
                jsonEncode([
                  {'id': 1, 'name': 'Eggs'},
                ]),
                200,
              )
            : http.Response(jsonEncode({'error': 'Invalid token'}), 401);
      }),
    );
    final items = await api.getIngredients();
    expect(items.single.name, 'Eggs');
    expect(seen, ['Bearer old', 'Bearer new']);
    expect(tokens.refreshes, 1);
  });

  test('a second 401 asks the user to sign in again', () async {
    var calls = 0;
    final tokens = FakeTokens(['old', 'new']);
    final api = HttpRecipeApi(
      baseUrl: 'https://example.test',
      tokens: tokens,
      client: MockClient((r) async {
        calls++;
        return http.Response(jsonEncode({'error': 'Invalid token'}), 401);
      }),
    );
    await expectLater(
      api.getSaved(),
      throwsA(
        isA<ApiException>()
            .having((e) => e.message, 'message', 'Please sign in again.')
            .having((e) => e.isUnauthorized, '401', true),
      ),
    );
    expect(calls, 2);
    expect(tokens.refreshes, 1);
  });

  test('no session: fails without calling the server', () async {
    var calls = 0;
    final api = HttpRecipeApi(
      baseUrl: 'https://example.test',
      tokens: FakeTokens([null]),
      client: MockClient((_) async {
        calls++;
        return http.Response('[]', 200);
      }),
    );
    await expectLater(api.getIngredients(), throwsA(isA<ApiException>()));
    expect(calls, 0);
  });

  test('clearPantry, import and delete account', () async {
    final calls = <String>[];
    final bodies = <Object?>[];
    final api = HttpRecipeApi(
      baseUrl: 'https://example.test',
      tokens: FakeTokens(['t']),
      client: MockClient((r) async {
        calls.add('${r.method} ${r.url.path}');
        bodies.add(r.body.isEmpty ? null : jsonDecode(r.body));
        return switch (r.url.path) {
          '/api/ingredients' => http.Response(jsonEncode({'deleted': 4}), 200),
          '/api/import' => http.Response(
            jsonEncode({'pantry_added': 2, 'saved_added': 1}),
            200,
          ),
          _ => http.Response('', 204),
        };
      }),
    );
    expect(await api.clearPantry(), 4);
    final result = await api.importGuestData(
      pantry: ['Eggs', 'Rice'],
      saved: [7],
    );
    expect(result.pantryAdded, 2);
    expect(result.savedAdded, 1);
    await api.deleteAccount();
    expect(calls, [
      'DELETE /api/ingredients',
      'POST /api/import',
      'DELETE /api/account',
    ]);
    expect(bodies[1], {
      'pantry': ['Eggs', 'Rice'],
      'saved': [7],
    });
  });

  test('guest catalogue: no token, pantry as repeated params', () async {
    final seen = <http.Request>[];
    final api = HttpRecipeApi(
      baseUrl: 'https://example.test',
      client: MockClient((r) async {
        seen.add(r);
        return r.url.path == '/api/recommendations'
            ? http.Response('[]', 200)
            : http.Response(jsonEncode({'items': [], 'total': 0}), 200);
      }),
    );
    await api.getRecommendations(limit: 5, pantry: ['Chicken', 'Rice']);
    await api.getRecipes(search: 'soup', pantry: ['Chicken']);
    expect(seen.every((r) => !r.headers.containsKey('Authorization')), isTrue);
    expect(seen[0].url.queryParametersAll['pantry'], ['Chicken', 'Rice']);
    expect(seen[0].url.queryParameters['limit'], '5');
    expect(seen[1].url.queryParametersAll['pantry'], ['Chicken']);
    expect(seen[1].url.queryParameters['search'], 'soup');
  });

  test('guest saved: fetched by ids, most recently saved first', () async {
    SharedPreferences.setMockInitialValues({});
    final store = await LocalStore.load();
    late Uri seen;
    final catalog = HttpRecipeApi(
      baseUrl: 'https://example.test',
      client: MockClient((r) async {
        seen = r.url;
        // Deliberately out of order: the client sorts.
        return http.Response(
          jsonEncode({
            'items': [
              {'id': 3, 'name': 'Three', 'is_saved': false},
              {'id': 17, 'name': 'Seventeen', 'is_saved': false},
            ],
            'total': 2,
          }),
          200,
        );
      }),
    );
    final api = GuestRecipeApi(store: store, catalog: catalog);
    await api.addIngredient('Rice');
    await api.setSaved(3, true);
    await api.setSaved(17, true);

    final saved = await api.getSaved();
    expect(seen.path, '/api/recipes');
    expect(seen.queryParametersAll['ids'], ['17', '3']);
    expect(seen.queryParametersAll['pantry'], ['Rice']);
    expect(saved.map((r) => r.id), [17, 3]);
    expect(saved.every((r) => r.isSaved), isTrue);
  });
}
