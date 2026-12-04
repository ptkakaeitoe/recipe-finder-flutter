import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:project/models/models.dart';
import 'package:project/screens/home_screen.dart';
import 'package:project/theme/app_theme.dart';
import 'package:project/widgets/recipe_widgets.dart';

RecipeSummary recipe(
  String name, {
  required int have,
  required int total,
  int? missing,
}) => RecipeSummary(
  id: name.hashCode,
  name: name,
  totalIngredients: total,
  availableCount: have,
  matchPercentage: (have * 100 / total).round(),
  missingIngredients: [
    for (var i = 0; i < (missing ?? total - have); i++) 'item $i',
  ],
);

Future<void> pumpLine(WidgetTester tester, RecipeSummary r) =>
    tester.pumpWidget(
      MaterialApp(
        theme: buildAppTheme(),
        home: Scaffold(body: MatchLine(match: r, fallback: 'Polish · Dessert')),
      ),
    );

void main() {
  group('match line', () {
    testWidgets('a weak match shows the cuisine instead of a percentage', (
      tester,
    ) async {
      await pumpLine(tester, recipe('Bundt cakes', have: 1, total: 8));
      expect(find.text('Polish · Dessert'), findsOneWidget);
      expect(find.textContaining('match', findRichText: true), findsNothing);
    });

    testWidgets('a useful match shows the percentage', (tester) async {
      await pumpLine(tester, recipe('Gohan rice', have: 2, total: 4));
      expect(
        find.textContaining('50% match', findRichText: true),
        findsOneWidget,
      );
    });

    testWidgets('nothing missing reads as ready to cook', (tester) async {
      await pumpLine(tester, recipe('Omelette', have: 2, total: 2));
      expect(
        find.textContaining('Ready to cook', findRichText: true),
        findsOneWidget,
      );
    });
  });

  group("tonight's pick", () {
    test('a near-complete dish beats a long recipe you barely cover', () {
      final empanadas = recipe('Beef Empanadas', have: 4, total: 14);
      final congee = recipe('Chicken Congee', have: 3, total: 6);
      final gohan = recipe('Gohan rice', have: 2, total: 4);
      expect(pickScore(congee), greaterThan(pickScore(empanadas)));
      expect(pickScore(gohan), greaterThan(pickScore(empanadas)));
    });

    test('a full meal still beats a two-item recipe at the same match', () {
      final meal = recipe('Stir fry', have: 4, total: 8);
      final snack = recipe('Toast', have: 1, total: 2);
      expect(pickScore(meal), greaterThan(pickScore(snack)));
    });

    test('a better match wins between similar dishes', () {
      final close = recipe('Curry', have: 5, total: 6);
      final far = recipe('Stew', have: 3, total: 6);
      expect(pickScore(close), greaterThan(pickScore(far)));
    });
  });
}
