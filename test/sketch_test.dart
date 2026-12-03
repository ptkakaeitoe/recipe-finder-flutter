import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:project/theme/app_theme.dart';
import 'package:project/widgets/sketch.dart';

/// A path's shape as numbers: total length plus points sampled along it.
List<double> signature(Path path) {
  final out = <double>[];
  for (final m in path.computeMetrics()) {
    out.add(m.length);
    for (var i = 0; i <= 16; i++) {
      final t = m.getTangentForOffset(m.length * i / 16)!;
      out
        ..add(t.position.dx)
        ..add(t.position.dy);
    }
  }
  return out;
}

void main() {
  group('SketchBorder', () {
    const rect = Rect.fromLTWH(0, 0, 160, 48);

    test('same seed and size give the same path', () {
      final a = const SketchBorder.control(seed: 3).getOuterPath(rect);
      final b = const SketchBorder.control(seed: 3).getOuterPath(rect);
      expect(signature(a), signature(b));
    });

    test('different seeds and sizes vary the shape', () {
      final a = signature(
        const SketchBorder.control(seed: 3).getOuterPath(rect),
      );
      final b = signature(
        const SketchBorder.control(seed: 4).getOuterPath(rect),
      );
      final c = signature(
        const SketchBorder.control(seed: 3)
            .getOuterPath(const Rect.fromLTWH(0, 0, 220, 48)),
      );
      expect(a, isNot(b));
      expect(a.first, isNot(c.first));
    });

    test('stays inside its box and is closed', () {
      for (var seed = 0; seed < 20; seed++) {
        for (final border in [
          SketchBorder.control(seed: seed),
          SketchBorder.image(seed: seed),
          SketchBorder.surface(seed: seed),
        ]) {
          final bounds = border.getOuterPath(rect).getBounds();
          expect(bounds.left, greaterThanOrEqualTo(rect.left - 1.3));
          expect(bounds.right, lessThanOrEqualTo(rect.right + 1.3));
          expect(bounds.top, greaterThanOrEqualTo(rect.top - 1.3));
          expect(bounds.bottom, lessThanOrEqualTo(rect.bottom + 1.3));
          expect(border.getOuterPath(rect).contains(rect.center), isTrue);
        }
      }
    });

    test('image shapes ignore size changes in seed (smooth hero flights)', () {
      const border = SketchBorder.image(seed: 9);
      final small = signature(
        border.getOuterPath(const Rect.fromLTWH(0, 0, 200, 150)),
      );
      final grown = signature(
        border.getOuterPath(const Rect.fromLTWH(0, 0, 201, 150.75)),
      );
      // A one-pixel change in size moves the outline by about a pixel,
      // never a jump to a different shape.
      // (Index 0 is the perimeter, which grows with the box.)
      for (var i = 1; i < small.length; i++) {
        expect((small[i] - grown[i]).abs(), lessThan(3));
      }
    });

    test('lerps between sketch borders', () {
      const a = SketchBorder.control(seed: 1);
      final b = SketchBorder.control(seed: 1, side: const BorderSide(width: 2));
      final mid = ShapeBorder.lerp(a, b, 0.5);
      expect(mid, isA<SketchBorder>());
      expect((mid! as SketchBorder).side.width, closeTo(1, 0.01));
    });

    testWidgets('a themed button keeps its shape across rebuilds', (
      tester,
    ) async {
      late StateSetter rebuild;
      var count = 0;
      await tester.pumpWidget(
        MaterialApp(
          theme: buildAppTheme(),
          home: Scaffold(
            body: Center(
              child: StatefulBuilder(
                builder: (context, setState) {
                  rebuild = setState;
                  return FilledButton(
                    onPressed: () {},
                    child: Text('Go $count'),
                  );
                },
              ),
            ),
          ),
        ),
      );

      List<double> shapeNow() {
        final material = tester.widget<Material>(
          find.descendant(
            of: find.byType(FilledButton),
            matching: find.byType(Material),
          ),
        );
        final box = tester.getRect(find.byType(FilledButton));
        expect(material.shape, isA<SketchBorder>());
        return signature(material.shape!.getOuterPath(Offset.zero & box.size));
      }

      final first = shapeNow();
      for (var i = 0; i < 3; i++) {
        rebuild(() => count++);
        await tester.pump();
        expect(shapeNow(), first);
      }
    });
  });

  group('sketch widgets', () {
    testWidgets('SquiggleText reads as its plain text', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: buildAppTheme(),
          home: const Scaffold(
            body: SquiggleText(
              "What's cooking today?",
              underline: 'cooking',
              style: AppType.title,
            ),
          ),
        ),
      );
      expect(find.text("What's cooking today?"), findsOneWidget);
    });

    test('svg paths parse relative and smooth commands', () {
      final p = svgPath('M2 9C24 4 46 11 68 6S108 3 130 8');
      final b = p.getBounds();
      expect(b.left, closeTo(2, 0.01));
      expect(b.right, closeTo(130, 0.01));
      final home = svgPath('M6 10v9.6c4 .3 8 .2 12-.1V10');
      expect(home.getBounds().bottom, closeTo(19.9, 0.05));
    });

    test('noise is deterministic and in range', () {
      for (var i = 0; i < 100; i++) {
        final v = sketchNoise(42, i);
        expect(v, inInclusiveRange(0, 1));
        expect(sketchNoise(42, i), v);
      }
      expect(sketchSeed('recipe-photo'), sketchSeed('recipe-photo'));
    });
  });
}
