// Renders the app icon and splash source PNGs into assets/brand/.
//
//   flutter test tool/brand_assets_test.dart
//   dart run flutter_launcher_icons && dart run flutter_native_splash:create
//
// The mark: a bowl with a single leaf above it, in the paprika accent.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:project/theme/app_theme.dart';

/// Draws the mark in a 1024-unit box centred in [size], [scale] of the box.
void paintMark(Canvas canvas, double size, Color color, {double scale = 1}) {
  canvas.save();
  canvas.translate(size / 2, size / 2);
  canvas.scale(size / 1024 * scale);
  canvas.translate(-512, -512);
  // Optical centre: the mark spans y 266..784.
  canvas.translate(0, -13);
  final paint = Paint()
    ..color = color
    ..isAntiAlias = true;

  // Rim.
  canvas.drawRRect(
    RRect.fromLTRBR(232, 494, 792, 546, const Radius.circular(26)),
    paint,
  );
  // Bowl: a half disc under the rim.
  canvas.drawPath(
    Path()
      // Starts inside the rim so no seam shows between the two.
      ..moveTo(272, 520)
      ..lineTo(272, 546)
      ..arcToPoint(
        const Offset(752, 546),
        radius: const Radius.circular(240),
        clockwise: false,
      )
      ..lineTo(752, 520)
      ..close(),
    paint,
  );
  // Leaf.
  canvas.drawPath(
    Path()
      ..moveTo(516, 462)
      ..quadraticBezierTo(492, 318, 656, 266)
      ..quadraticBezierTo(664, 420, 516, 462)
      ..close(),
    paint,
  );
  canvas.restore();
}

Future<void> render(
  String name,
  double size, {
  Color? background,
  required Color color,
  double scale = 1,
}) async {
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder);
  if (background != null) {
    canvas.drawRect(
      Rect.fromLTWH(0, 0, size, size),
      Paint()..color = background,
    );
  }
  paintMark(canvas, size, color, scale: scale);
  final image = await recorder.endRecording().toImage(
    size.round(),
    size.round(),
  );
  final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
  File('assets/brand/$name').writeAsBytesSync(bytes!.buffer.asUint8List());
}

void main() {
  testWidgets('render brand assets', (tester) async {
    await tester.runAsync(() async {
      final light = AppColors.light;
      final dark = AppColors.dark;
      // iOS and legacy Android icon: full bleed white square.
      await render(
        'icon.png',
        1024,
        background: light.background,
        color: light.accent,
        scale: 1.0,
      );
      // Android adaptive layers (the generator insets them 16%, which keeps
      // the mark inside the 66dp safe zone).
      await render(
        'icon_foreground.png',
        1024,
        color: light.accent,
        scale: 1.0,
      );
      await render(
        'icon_monochrome.png',
        1024,
        color: Colors.white,
        scale: 1.0,
      );
      // Splash: drawn as xxxhdpi (4x), so 384px is a 96dp mark.
      await render('splash.png', 384, color: light.accent, scale: 0.9);
      await render('splash_dark.png', 384, color: dark.accent, scale: 0.9);
      // Android 12+: 1152px icon shown inside a 768px circle.
      await render(
        'splash_android12.png',
        1152,
        color: light.accent,
        scale: 0.5,
      );
      await render(
        'splash_android12_dark.png',
        1152,
        color: dark.accent,
        scale: 0.5,
      );
    });
  });
}
