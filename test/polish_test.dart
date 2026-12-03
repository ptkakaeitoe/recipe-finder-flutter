import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:project/data/cached_recipe_api.dart';
import 'package:project/data/catalog_cache.dart';
import 'package:project/data/fake_recipe_api.dart';
import 'package:project/data/local_store.dart';
import 'package:project/data/recipe_api.dart';
import 'package:project/main.dart';
import 'package:project/models/models.dart';
import 'package:project/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// A fake backend that can be switched offline.
class SwitchableApi extends FakeRecipeApi {
  SwitchableApi({super.pantry, super.saved});

  bool offline = false;
  int calls = 0;

  static const _down = ApiException(
    "Can't reach the server. Check your connection.",
  );

  Future<T> _guard<T>(Future<T> Function() f) {
    calls++;
    if (offline) return Future.error(_down);
    return f();
  }

  @override
  Future<List<Ingredient>> getIngredients() => _guard(super.getIngredients);

  @override
  Future<List<RecipeSummary>> getRecommendations({int limit = 50}) =>
      _guard(() => super.getRecommendations(limit: limit));

  @override
  Future<RecipePage> getRecipes({
    String search = '',
    String? category,
    int limit = 30,
    int offset = 0,
  }) => _guard(
    () => super.getRecipes(
      search: search,
      category: category,
      limit: limit,
      offset: offset,
    ),
  );

  @override
  Future<List<String>> getCategories() => _guard(super.getCategories);

  @override
  Future<RecipeDetail> getRecipe(int id) => _guard(() => super.getRecipe(id));

  @override
  Future<List<RecipeSummary>> getSaved() => _guard(super.getSaved);
}

void useSize(WidgetTester tester, Size size) {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

Color pageColor(WidgetTester tester) =>
    AppColors.of(tester.element(find.byType(Scaffold).first)).background;

void main() {
  group('theme', () {
    testWidgets('Light / Dark / System choice applies and persists', (
      tester,
    ) async {
      SharedPreferences.setMockInitialValues({'welcome_seen': true});
      final store = await LocalStore.load();
      await tester.pumpWidget(
        RecipeFinderApp(api: FakeRecipeApi(), store: store),
      );
      await tester.pumpAndSettle();
      expect(pageColor(tester), AppColors.light.background);

      await tester.tap(find.byKey(const Key('account-button')));
      await tester.pumpAndSettle();
      expect(find.text('Appearance'), findsOneWidget);
      await tester.tap(find.text('Dark'));
      await tester.pumpAndSettle();

      expect(pageColor(tester), AppColors.dark.background);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString('theme_mode'), 'dark');

      // A relaunch reads the choice back.
      final relaunched = await LocalStore.load();
      expect(relaunched.themeMode, ThemeMode.dark);
      await tester.pumpWidget(const SizedBox());
      await tester.pumpWidget(
        RecipeFinderApp(api: FakeRecipeApi(), store: relaunched),
      );
      await tester.pumpAndSettle();
      expect(pageColor(tester), AppColors.dark.background);

      // System follows the platform.
      await tester.tap(find.byKey(const Key('account-button')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('System'));
      await tester.pumpAndSettle();
      expect(pageColor(tester), AppColors.light.background);
      tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
      addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
      await tester.pumpAndSettle();
      expect(pageColor(tester), AppColors.dark.background);
      expect(prefs.getString('theme_mode'), 'system');
    });

    for (final size in const [Size(390, 844), Size(1440, 900)]) {
      testWidgets('dark theme renders every screen at ${size.width}px', (
        tester,
      ) async {
        useSize(tester, size);
        tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
        addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
        final api = FakeRecipeApi(saved: const {52772, 52795});
        await tester.pumpWidget(RecipeFinderApp(api: api));
        await tester.pumpAndSettle();
        expect(pageColor(tester), AppColors.dark.background);

        for (final tab in ['Browse', 'Saved', 'Pantry', 'Home']) {
          await tester.tap(find.text(tab).last);
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
        }

        // Detail and the check-missing sheet.
        await tester.tap(find.byKey(const Key('home-hero-name')));
        await tester.pumpAndSettle();
        expect(find.byType(BackButton), findsOneWidget);
        final missing = find.byKey(const Key('check-missing'));
        if (missing.evaluate().isNotEmpty) {
          await tester.ensureVisible(missing);
          await tester.tap(missing);
          await tester.pumpAndSettle();
          expect(find.byKey(const Key('missing-add')), findsOneWidget);
          await tester.tapAt(const Offset(10, 10));
          await tester.pumpAndSettle();
        }
        await tester.tap(find.byType(BackButton));
        await tester.pumpAndSettle();

        // Pantry clear dialog and a snackbar.
        await tester.tap(find.text('Pantry').last);
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('pantry-clear')));
        await tester.pumpAndSettle();
        expect(find.text('Clear pantry?'), findsOneWidget);
        await tester.tap(find.byKey(const Key('pantry-clear-confirm')));
        await tester.pumpAndSettle();
        expect(find.textContaining('Cleared'), findsOneWidget);

        // Account screen.
        await tester.tap(find.text('Home').last);
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('account-button')));
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('theme-mode')), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    }

    test('both palettes keep text readable (WCAG AA)', () {
      double lum(Color c) => c.computeLuminance();
      double ratio(Color a, Color b) {
        final x = lum(a), y = lum(b);
        return (x > y ? x + 0.05 : y + 0.05) / (x > y ? y + 0.05 : x + 0.05);
      }

      for (final c in [AppColors.light, AppColors.dark]) {
        expect(ratio(c.ink, c.background), greaterThan(12));
        expect(ratio(c.muted, c.background), greaterThanOrEqualTo(4.5));
        expect(ratio(c.accent, c.background), greaterThanOrEqualTo(4.5));
        expect(ratio(c.onAccent, c.accent), greaterThanOrEqualTo(4.5));
        expect(ratio(c.accentText, c.background), greaterThanOrEqualTo(4.5));
        expect(ratio(c.accentText, c.accentSoft), greaterThanOrEqualTo(4.5));
        expect(ratio(c.accentText, c.placeholder), greaterThanOrEqualTo(4.5));
        expect(ratio(c.muted, c.placeholder), greaterThanOrEqualTo(4.5));
        // Hand-drawn outlines (ink) and the accent strokes read as UI.
        expect(ratio(c.accent, c.background), greaterThanOrEqualTo(3));
        expect(ratio(c.error, c.background), greaterThanOrEqualTo(4.5));
        expect(ratio(c.inverseAccent, c.ink), greaterThanOrEqualTo(4.5));
      }
      expect(AppColors.dark.background, isNot(const Color(0xFF000000)));
    });
  });

  group('motion', () {
    testWidgets('hero tags are unique and the photo flies to the detail', (
      tester,
    ) async {
      useSize(tester, const Size(1440, 1600));
      final api = FakeRecipeApi(
        saved: const {52772, 52795, 52844, 52854, 52874},
      );
      await tester.pumpWidget(RecipeFinderApp(api: api));
      await tester.pumpAndSettle();

      final tags = tester
          .widgetList<Hero>(find.byType(Hero, skipOffstage: false))
          .map((h) => h.tag)
          .toList();
      expect(tags.length, greaterThan(3));
      expect(tags.toSet().length, tags.length);

      // A recipe can sit in the hero and in the Saved row at once.
      final heroTag = tester.widgetList<Hero>(find.byType(Hero)).first.tag;
      await tester.tap(find.byKey(const Key('home-hero-name')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(tester.takeException(), isNull);
      await tester.pumpAndSettle();
      expect(find.byType(BackButton), findsOneWidget);
      expect(
        tester.widgetList<Hero>(find.byType(Hero)).map((h) => h.tag),
        contains(heroTag),
      );
      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });

    testWidgets('reduced motion: no hero flights', (tester) async {
      await tester.pumpWidget(
        MediaQuery(
          data: const MediaQueryData(disableAnimations: true),
          child: RecipeFinderApp(api: FakeRecipeApi()),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(Hero), findsNothing);
    });
  });

  group('offline cache', () {
    test('serves cached data when the API throws', () async {
      final inner = SwitchableApi();
      final api = CachedRecipeApi(
        inner,
        cache: CatalogCache.memory(),
        scope: 'guest',
        freshFor: Duration.zero,
      );

      final online = await api.getRecipes(limit: 5);
      final detail = await api.getRecipe(online.items.first.id);
      expect(api.offline.value, isFalse);

      inner.offline = true;
      // Stale entries come back at once; the background refresh fails.
      final cached = await api.getRecipes(limit: 5);
      expect(cached.items.map((r) => r.id), online.items.map((r) => r.id));
      expect(cached.total, online.total);
      await pumpEventQueue();
      expect(api.offline.value, isTrue);
      final cachedDetail = await api.getRecipe(detail.id);
      expect(cachedDetail.steps, detail.steps);
      expect(cachedDetail.ingredients.length, detail.ingredients.length);

      // Nothing cached for this request: the error comes through.
      await expectLater(api.getRecipes(search: 'pancakes'), throwsA(anything));

      // Back online: fresh data and the note clears.
      inner.offline = false;
      await api.getRecipes(search: 'pancakes');
      expect(api.offline.value, isFalse);
    });

    test('after a change, reads go to the network first', () async {
      final inner = SwitchableApi(pantry: const ['Eggs']);
      final api = CachedRecipeApi(
        inner,
        cache: CatalogCache.memory(),
        scope: 'user:a',
      );
      final before = await api.getRecommendations();
      final calls = inner.calls;
      // Fresh: served from the cache without a request.
      await api.getRecommendations();
      expect(inner.calls, calls);

      await api.addIngredient('Rice');
      final after = await api.getRecommendations();
      expect(inner.calls, calls + 1);
      expect(after, isNot(same(before)));

      // Offline after a change: cached copy, flagged.
      await api.addIngredient('Milk');
      inner.offline = true;
      final cached = await api.getRecommendations();
      expect(cached.length, after.length);
      expect(api.offline.value, isTrue);
    });

    test('a background refresh with new data notifies listeners', () async {
      final inner = SwitchableApi();
      final api = CachedRecipeApi(
        inner,
        cache: CatalogCache.memory(),
        scope: 'guest',
        freshFor: Duration.zero,
      );
      var updates = 0;
      api.updates.addListener(() => updates++);
      await api.getSaved();
      await inner.setSaved(52772, true); // Changed elsewhere.
      expect(await api.getSaved(), isEmpty); // Stale copy first...
      await pumpEventQueue();
      expect(updates, 1); // ...then a reload signal.
      expect((await api.getSaved()).map((r) => r.id), [52772]);
    });

    test('users never see each other\'s cached data', () async {
      final cache = CatalogCache.memory();
      final a = SwitchableApi(saved: const {52772});
      final b = SwitchableApi();
      final apiA = CachedRecipeApi(a, cache: cache, scope: 'user:a');
      final apiB = CachedRecipeApi(b, cache: cache, scope: 'user:b');
      final guest = CachedRecipeApi(b, cache: cache, scope: 'guest');

      expect((await apiA.getSaved()).map((r) => r.id), [52772]);
      b.offline = true;
      await expectLater(apiB.getSaved(), throwsA(isA<ApiException>()));
      await expectLater(guest.getSaved(), throwsA(isA<ApiException>()));

      b.offline = false;
      expect(await apiB.getSaved(), isEmpty);
      expect((await apiA.getSaved()).map((r) => r.id), [52772]);
    });

    test('persists across launches; guest data and deleted accounts are '
        'cleared', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final store = await LocalStore.load();
      final cache = CatalogCache(prefs);
      store.onGuestDataCleared = () => cache.clear(scope: 'guest');

      final inner = SwitchableApi(saved: const {52795});
      await CachedRecipeApi(inner, cache: cache, scope: 'guest').getSaved();
      await CachedRecipeApi(inner, cache: cache, scope: 'user:a').getSaved();

      // Relaunch offline: both copies are still there.
      inner.offline = true;
      final relaunched = CatalogCache(prefs);
      final guest = CachedRecipeApi(inner, cache: relaunched, scope: 'guest');
      expect((await guest.getSaved()).map((r) => r.id), [52795]);

      // Signing out of an account forgets guest data, cache included.
      store.onGuestDataCleared = () => relaunched.clear(scope: 'guest');
      await store.clearGuestData();
      await expectLater(guest.getSaved(), throwsA(isA<ApiException>()));
      final user = CachedRecipeApi(inner, cache: relaunched, scope: 'user:a');
      expect((await user.getSaved()).map((r) => r.id), [52795]);

      inner.offline = false;
      await user.deleteAccount();
      expect(relaunched.read('user:a', 'saved'), isNull);
      expect(prefs.getKeys().where((k) => k.startsWith('rf_cache')), isEmpty);
    });

    testWidgets('Home shows cached recipes and a quiet offline line', (
      tester,
    ) async {
      final cache = CatalogCache.memory();
      final inner = SwitchableApi();
      RecipeApi wrap() => CachedRecipeApi(
        inner,
        cache: cache,
        scope: 'guest',
        freshFor: Duration.zero,
      );

      await tester.pumpWidget(RecipeFinderApp(api: wrap()));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('home-hero-name')), findsOneWidget);
      expect(find.byKey(const Key('offline-note')), findsNothing);

      inner.offline = true;
      await tester.pumpWidget(const SizedBox());
      await tester.pumpWidget(RecipeFinderApp(api: wrap()));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('home-hero-name')), findsOneWidget);
      expect(find.text('Offline — showing saved results'), findsOneWidget);
      expect(find.text("Couldn't load recipes"), findsNothing);

      // Nothing cached at all: the error state, as before.
      await tester.pumpWidget(const SizedBox());
      await tester.pumpWidget(
        RecipeFinderApp(
          api: CachedRecipeApi(
            inner,
            cache: CatalogCache.memory(),
            scope: 'guest',
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text("Couldn't load recipes"), findsOneWidget);
    });
  });
}
