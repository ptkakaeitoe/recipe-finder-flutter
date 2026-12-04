import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:project/data/fake_recipe_api.dart';
import 'package:project/main.dart';
import 'package:project/screens/home_screen.dart';
import 'package:project/screens/shell.dart';
import 'package:project/state/app_state.dart';

Future<void> pumpApp(WidgetTester tester, FakeRecipeApi api) async {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(RecipeFinderApp(api: api));
  await tester.pumpAndSettle();
}

AppState stateOf(WidgetTester tester) =>
    AppScope.read(tester.element(find.byType(AppShell)));

void main() {
  testWidgets('system back returns to Home before leaving the app', (
    tester,
  ) async {
    await pumpApp(tester, FakeRecipeApi());
    await tester.tap(find.text('Browse').last);
    await tester.pumpAndSettle();
    expect(stateOf(tester).tab, AppTab.browse);

    // Handled by the app: it goes Home instead of closing.
    expect(await tester.binding.handlePopRoute(), isTrue);
    await tester.pumpAndSettle();
    expect(stateOf(tester).tab, AppTab.home);
  });

  testWidgets('tapping the current tab scrolls it back to the top', (
    tester,
  ) async {
    await pumpApp(tester, FakeRecipeApi());
    final scrollable = find
        .descendant(
          of: find.byType(HomeScreen),
          matching: find.byType(Scrollable),
        )
        .first;
    double offset() => tester.state<ScrollableState>(scrollable).position.pixels;

    await tester.drag(scrollable, const Offset(0, -400));
    await tester.pumpAndSettle();
    expect(offset(), greaterThan(0));

    await tester.tap(find.text('Home').last);
    await tester.pumpAndSettle();
    expect(offset(), 0);
    expect(stateOf(tester).tab, AppTab.home);
  });

  testWidgets('a message with an Undo action still goes away by itself', (
    tester,
  ) async {
    await pumpApp(tester, FakeRecipeApi(pantry: const ['Garlic']));
    await tester.tap(find.text('Pantry').last);
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Remove Garlic'));
    await tester.pumpAndSettle();
    expect(find.text('Undo'), findsOneWidget);

    await tester.pump(const Duration(seconds: 6));
    await tester.pumpAndSettle();
    expect(find.text('Undo'), findsNothing);
  });

  testWidgets('pantry: typed names are listed capitalised', (tester) async {
    await pumpApp(tester, FakeRecipeApi(pantry: const []));
    await tester.tap(find.text('Pantry').last);
    await tester.pumpAndSettle();

    await tester.enterText(find.byKey(const Key('pantry-input')), 'rice');
    await tester.tap(find.byKey(const Key('pantry-add')));
    await tester.pumpAndSettle();
    expect(find.text('Rice'), findsOneWidget);
  });

  testWidgets('pantry: the same ingredient typed twice is added once', (
    tester,
  ) async {
    await pumpApp(tester, FakeRecipeApi(pantry: const []));
    await tester.tap(find.text('Pantry').last);
    await tester.pumpAndSettle();

    await tester.enterText(
      find.byKey(const Key('pantry-input')),
      'Eggs, eggs,  EGGS ',
    );
    await tester.tap(find.byKey(const Key('pantry-add')));
    await tester.pumpAndSettle();

    expect(find.text('Eggs'), findsOneWidget);
    expect(find.text('1 ingredient'), findsOneWidget);
    expect(find.text('Added Eggs'), findsOneWidget);
  });
}
