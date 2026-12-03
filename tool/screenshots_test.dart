// Renders key screens at 390px and 1440px in both themes, with the real
// fonts, into $SCREENSHOT_DIR (default build/screenshots).
//
//   flutter test tool/screenshots_test.dart
//
// Photos can't load inside tests, so they show as placeholders.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:project/data/fake_recipe_api.dart';
import 'package:project/main.dart';
import 'package:project/screens/recipe_detail_screen.dart';

final _out = Platform.environment['SCREENSHOT_DIR'] ?? 'build/screenshots';
final _frame = GlobalKey();

Future<void> _loadFonts() async {
  Future<ByteData> file(String path) async =>
      ByteData.sublistView(await File(path).readAsBytes());
  final hand = FontLoader('Caveat')
    ..addFont(rootBundle.load('assets/fonts/caveat-500.ttf'))
    ..addFont(rootBundle.load('assets/fonts/caveat-700.ttf'));
  final sans = FontLoader('Nunito')
    ..addFont(rootBundle.load('assets/fonts/nunito-400.ttf'))
    ..addFont(rootBundle.load('assets/fonts/nunito-600.ttf'))
    ..addFont(rootBundle.load('assets/fonts/nunito-700.ttf'));
  final root = Platform.environment['FLUTTER_ROOT'] ?? '/Users/ptk/flutter';
  final icons = FontLoader('MaterialIcons')
    ..addFont(
      file(
        '$root/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
      ),
    );
  await Future.wait([hand.load(), sans.load(), icons.load()]);
}

Future<void> _shot(WidgetTester tester, String name) async {
  await tester.pumpAndSettle();
  await tester.runAsync(() async {
    final boundary =
        _frame.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    final image = await boundary.toImage(
      pixelRatio: tester.view.devicePixelRatio,
    );
    final png = await image.toByteData(format: ui.ImageByteFormat.png);
    File('$_out/$name.png')
      ..createSync(recursive: true)
      ..writeAsBytesSync(png!.buffer.asUint8List());
  });
}

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    // The photo cache asks for a temp dir; photos still fail to load (no
    // network in tests) and show their placeholder.
    final tmp = Directory.systemTemp.createTempSync('shots').path;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('plugins.flutter.io/path_provider'),
          (_) async => tmp,
        );
    await _loadFonts();
  });

  for (final dark in [false, true]) {
    for (final width in [390.0, 1440.0]) {
      final mode = dark ? 'dark' : 'light';
      final tag = '${width.round()}-$mode';
      testWidgets('screens $tag', (tester) async {
        tester.view.devicePixelRatio = 2;
        tester.view.physicalSize = Size(
          width * 2,
          (width < 600 ? 844 : 900) * 2,
        );
        tester.platformDispatcher.platformBrightnessTestValue = dark
            ? Brightness.dark
            : Brightness.light;
        addTearDown(tester.view.reset);
        addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);

        await tester.pumpWidget(
          RepaintBoundary(
            key: _frame,
            child: RecipeFinderApp(
              api: FakeRecipeApi(saved: const {52772, 52795, 52844}),
            ),
          ),
        );
        await _shot(tester, '$tag-home');

        for (final tab in ['Browse', 'Saved', 'Pantry']) {
          await tester.tap(find.text(tab).last);
          await _shot(tester, '$tag-${tab.toLowerCase()}');
        }

        await tester.tap(find.text('Home').last);
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('home-hero-name')));
        await _shot(tester, '$tag-detail');

        final missing = find.byKey(const Key('check-missing'));
        if (missing.evaluate().isNotEmpty) {
          await tester.ensureVisible(missing);
          await tester.pumpAndSettle();
          await tester.tap(missing);
          await tester.pumpAndSettle();
          await tester.tap(
            find
                .descendant(
                  of: find.byType(MissingSheet),
                  matching: find.byType(ListTile),
                )
                .first,
          );
          await _shot(tester, '$tag-missing-sheet');
          await tester.tapAt(const Offset(4, 4));
          await tester.pumpAndSettle();
        }
        await tester.tap(find.byType(BackButton));
        await tester.pumpAndSettle();

        await tester.tap(find.byKey(const Key('account-button')));
        await _shot(tester, '$tag-account');
        await tester.tap(find.byType(BackButton));
        await tester.pumpAndSettle();

        await tester.tap(find.text('Pantry').last);
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('pantry-clear')));
        await _shot(tester, '$tag-dialog');
        await tester.tap(find.byKey(const Key('pantry-clear-confirm')));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));
        await tester.runAsync(() async {});
        await _shot(tester, '$tag-snackbar');
      });
    }
  }
}
