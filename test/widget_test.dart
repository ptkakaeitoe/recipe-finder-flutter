import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:project/data/fake_recipe_api.dart';
import 'package:project/data/recipe_api.dart';
import 'package:project/main.dart';
import 'package:project/widgets/sketch_nav.dart';
import 'package:project/models/models.dart';
import 'package:project/screens/browse_screen.dart';
import 'package:project/state/app_state.dart';
import 'package:project/theme/app_theme.dart';
import 'package:project/widgets/common.dart';

/// Fails recommendations until [failures] runs out.
class FlakyApi extends FakeRecipeApi {
  FlakyApi({this.failures = 1});
  int failures;

  @override
  Future<List<RecipeSummary>> getRecommendations({int limit = 50}) {
    if (failures > 0) {
      failures--;
      throw const ApiException('The server had a problem.', statusCode: 500);
    }
    return super.getRecommendations(limit: limit);
  }
}

/// Records the offsets Browse asks for.
class CountingApi extends FakeRecipeApi {
  final offsets = <int>[];

  @override
  Future<RecipePage> getRecipes({
    String search = '',
    String? category,
    int limit = 30,
    int offset = 0,
  }) {
    offsets.add(offset);
    return super.getRecipes(
      search: search,
      category: category,
      limit: limit,
      offset: offset,
    );
  }
}

Future<void> pumpApp(WidgetTester tester, RecipeApi api) async {
  await tester.pumpWidget(RecipeFinderApp(api: api));
  await tester.pumpAndSettle();
}

Future<void> goToTab(WidgetTester tester, String label) async {
  await tester.tap(find.text(label).last);
  await tester.pumpAndSettle();
}

/// The recipe featured at the top of Home.
Future<RecipeSummary> heroRecipe(WidgetTester tester, RecipeApi api) async {
  final name = tester
      .widget<Text>(find.byKey(const Key('home-hero-name')))
      .data!;
  return (await api.getRecommendations()).firstWhere((r) => r.name == name);
}

void useSize(WidgetTester tester, Size size) {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

void main() {
  testWidgets('pantry: adds several comma-separated ingredients', (
    tester,
  ) async {
    await pumpApp(tester, FakeRecipeApi(pantry: const []));

    // Empty pantry: Home points to the pantry.
    expect(find.text('Start with your pantry'), findsOneWidget);
    await tester.tap(find.text('Add ingredients'));
    await tester.pumpAndSettle();

    expect(find.text('Pantry'), findsWidgets);
    await tester.enterText(find.byKey(const Key('pantry-input')), 'Eggs, Rice');
    await tester.tap(find.byKey(const Key('pantry-add')));
    await tester.pumpAndSettle();

    expect(find.text('Eggs'), findsOneWidget);
    expect(find.text('Rice'), findsOneWidget);
    expect(find.text('2 ingredients'), findsOneWidget);
    expect(find.text('Added 2 ingredients'), findsOneWidget);
  });

  testWidgets('pantry: rename and remove with undo', (tester) async {
    await pumpApp(tester, FakeRecipeApi(pantry: const ['Garlic']));
    await goToTab(tester, 'Pantry');

    await tester.tap(find.byTooltip('Rename Garlic'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, 'Garlic cloves');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(find.text('Garlic cloves'), findsOneWidget);

    await tester.tap(find.byTooltip('Remove Garlic cloves'));
    await tester.pumpAndSettle();
    expect(find.text('Your pantry is empty'), findsWidgets);
    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();
    expect(find.text('Garlic cloves'), findsOneWidget);
  });

  testWidgets('home: featured pick and sections', (tester) async {
    final api = FakeRecipeApi();
    await pumpApp(tester, api);

    expect(find.text('Home'), findsWidgets);
    expect(find.text("What's cooking today?"), findsOneWidget);
    expect(find.text("tonight's pick"), findsOneWidget);
    expect(find.byKey(const Key('home-hero-name')), findsOneWidget);
    expect(find.text('View recipe'), findsOneWidget);

    await tester.scrollUntilVisible(
      find.text('Explore'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Beef'), findsOneWidget);
  });

  testWidgets('home: category tile opens Browse filtered', (tester) async {
    await pumpApp(tester, FakeRecipeApi());
    await tester.scrollUntilVisible(
      find.text('Beef'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.text('Beef'));
    await tester.pumpAndSettle();

    expect(find.text('Search recipes or ingredients'), findsOneWidget);
    final chip = tester.widget<ChoiceChip>(
      find.widgetWithText(ChoiceChip, 'Beef'),
    );
    expect(chip.selected, isTrue);
  });

  testWidgets('home: error state retries', (tester) async {
    await pumpApp(tester, FlakyApi());

    expect(find.text("Couldn't load recipes"), findsOneWidget);
    expect(find.text('The server had a problem.'), findsOneWidget);

    await tester.ensureVisible(find.text('Try again'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Try again'));
    await tester.pumpAndSettle();
    expect(find.text("Couldn't load recipes"), findsNothing);
    expect(find.text("tonight's pick"), findsOneWidget);
  });

  testWidgets('detail: ingredients, steps, add missing to pantry', (
    tester,
  ) async {
    final api = FakeRecipeApi();
    await pumpApp(tester, api);
    final first = await heroRecipe(tester, api);
    final detail = await api.getRecipe(first.id);

    await tester.tap(find.text(first.name).first);
    await tester.pumpAndSettle();

    expect(find.text(detail.name), findsOneWidget);
    expect(find.text('Ingredients'), findsOneWidget);
    expect(
      find.text(
        'You have ${detail.availableCount} of '
        '${detail.totalIngredients} ingredients',
      ),
      findsOneWidget,
    );

    // Tick off the first step.
    final firstStep = find.text(detail.steps.first);
    await tester.ensureVisible(firstStep);
    await tester.tap(firstStep);
    await tester.pumpAndSettle();
    expect(find.text('1 of ${detail.steps.length} done'), findsOneWidget);

    // Check missing: the sheet lists them; nothing is added until chosen.
    final check = find.byKey(const Key('check-missing'));
    await tester.ensureVisible(check);
    await tester.tap(check);
    await tester.pumpAndSettle();
    expect(
      find.text('${detail.missingIngredients.length} missing'),
      findsOneWidget,
    );
    final n = detail.missingIngredients.length;
    expect(find.text('Add all $n to pantry'), findsOneWidget);

    // Ticking one switches the action to just that item, unticking restores it.
    final firstMissing = detail.missingIngredients.first;
    await tester.tap(find.byKey(Key('missing-$firstMissing')));
    await tester.pumpAndSettle();
    expect(find.text('Add 1 to pantry'), findsOneWidget);
    await tester.tap(find.byKey(Key('missing-$firstMissing')));
    await tester.pumpAndSettle();

    // One tap adds everything.
    await tester.tap(find.byKey(const Key('missing-add')));
    await tester.pumpAndSettle();
    expect(find.text('You have everything'), findsOneWidget);
    expect(find.byKey(const Key('check-missing')), findsNothing);

    // Step progress survives the refresh.
    expect(find.text('1 of ${detail.steps.length} done'), findsOneWidget);

    // Going back, the featured recipe is now ready to cook.
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.textContaining('Ready to cook'), findsWidgets);
  });

  testWidgets('save: toggled on detail shows in Saved, unsave updates', (
    tester,
  ) async {
    final api = FakeRecipeApi();
    await pumpApp(tester, api);
    final first = await heroRecipe(tester, api);

    await goToTab(tester, 'Saved');
    expect(find.text('Nothing saved yet'), findsOneWidget);

    await goToTab(tester, 'Home');
    await tester.tap(find.text(first.name).first);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('detail-save')));
    await tester.pumpAndSettle();
    expect(
      find.descendant(
        of: find.byKey(const Key('detail-save')),
        matching: find.text('Saved'),
      ),
      findsOneWidget,
    );
    expect(await api.getSaved(), hasLength(1));

    await tester.pageBack();
    await tester.pumpAndSettle();
    await goToTab(tester, 'Saved');
    expect(find.text(first.name), findsOneWidget);

    // Unsave from the card's bookmark.
    await tester.tap(find.byTooltip('Remove from saved').first);
    await tester.pumpAndSettle();
    expect(find.text('Nothing saved yet'), findsOneWidget);
    expect(await api.getSaved(), isEmpty);
  });

  testWidgets('browse: search and load more', (tester) async {
    final api = CountingApi();
    await tester.pumpWidget(
      AppScope(
        state: AppState(api),
        child: MaterialApp(
          theme: buildAppTheme(),
          home: const AppPage(body: BrowseScreen(pageSize: 4)),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('10 recipes'), findsOneWidget);
    expect(find.text('Beef'), findsOneWidget); // Category filter chip.

    // Scrolling near the end loads the next pages.
    for (var i = 0; i < 4; i++) {
      await tester.drag(find.byType(CustomScrollView), const Offset(0, -3000));
      await tester.pumpAndSettle();
    }
    expect(api.offsets, containsAllInOrder([0, 4, 8]));
    expect(find.text('Load more'), findsNothing);

    await tester.drag(find.byType(CustomScrollView), const Offset(0, 10000));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'pancakes');
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();
    expect(find.text('1 recipe'), findsOneWidget);
    expect(find.text('Pancakes'), findsOneWidget);
  });

  testWidgets('wide layout: side rail and two-column detail', (tester) async {
    useSize(tester, const Size(1400, 1000));
    final api = FakeRecipeApi();
    await pumpApp(tester, api);
    final first = await heroRecipe(tester, api);

    expect(find.byType(SketchNavRail), findsOneWidget);
    expect(find.byType(SketchNavBar), findsNothing);

    await tester.tap(find.text(first.name).first);
    await tester.pumpAndSettle();

    final ingredients = tester.getTopLeft(find.text('Ingredients'));
    final steps = tester.getTopLeft(find.text('Steps'));
    expect(steps.dx, greaterThan(ingredients.dx + 300));
    expect((steps.dy - ingredients.dy).abs(), lessThan(4));
  });

  testWidgets('narrow layout: bottom navigation bar', (tester) async {
    useSize(tester, const Size(390, 844));
    await pumpApp(tester, FakeRecipeApi());
    expect(find.byType(SketchNavBar), findsOneWidget);
    expect(find.byType(SketchNavRail), findsNothing);
  });

  testWidgets('pantry: quick-add chip adds a common ingredient', (
    tester,
  ) async {
    final api = FakeRecipeApi(pantry: const ['Garlic']);
    await pumpApp(tester, api);
    await goToTab(tester, 'Pantry');

    await tester.tap(find.byKey(const Key('quick-add-Onion')));
    await tester.pumpAndSettle();

    expect(find.text('Added Onion'), findsOneWidget);
    expect(find.byKey(const Key('quick-add-Onion')), findsNothing);
    expect((await api.getIngredients()).map((i) => i.name), contains('Onion'));
  });

  testWidgets('pantry: clear all with confirmation and undo', (tester) async {
    final api = FakeRecipeApi(pantry: const ['Garlic', 'Rice', 'Egg']);
    await pumpApp(tester, api);
    await goToTab(tester, 'Pantry');

    // Cancel keeps everything.
    await tester.tap(find.byKey(const Key('pantry-clear')));
    await tester.pumpAndSettle();
    expect(find.text('Clear pantry?'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(await api.getIngredients(), hasLength(3));

    await tester.tap(find.byKey(const Key('pantry-clear')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('pantry-clear-confirm')));
    await tester.pumpAndSettle();
    expect(find.text('Cleared 3 ingredients'), findsOneWidget);
    expect(find.text('Your pantry is empty'), findsOneWidget);
    expect(await api.getIngredients(), isEmpty);
    expect(find.byKey(const Key('pantry-clear')), findsNothing);

    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();
    expect(await api.getIngredients(), hasLength(3));
    expect(find.text('Garlic'), findsOneWidget);
  });
}
