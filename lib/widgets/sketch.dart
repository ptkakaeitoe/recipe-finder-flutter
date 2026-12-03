import 'dart:math' as math;
import 'dart:ui' show lerpDouble;

import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

/// The hand-drawn ("Sketchbook") visual system in one place: the irregular
/// [SketchBorder] used by every control, image and surface, and the small
/// painters (squiggle, scribble circle, arrow, wobbly divider, check box,
/// stroke icons) that carry meaning on top of it.
///
/// Everything is deterministic: shapes are derived from a seed (and, for
/// theme-wide control shapes, from the control's size), so they vary from
/// element to element but never flicker when a widget rebuilds.

// ---------------------------------------------------------------------------
// Deterministic noise
// ---------------------------------------------------------------------------

/// Stable value in [0, 1) for ([seed], [i]). Same inputs, same output, on
/// every run and platform.
double sketchNoise(int seed, int i) {
  var x = (seed * 0x27d4eb2d + i * 0x165667b1 + 0x3c6ef372) & 0x7fffffff;
  x = ((x ^ (x >> 15)) * 0x2c1b3c6d) & 0x7fffffff;
  x = ((x ^ (x >> 12)) * 0x297a2d39) & 0x7fffffff;
  x ^= x >> 15;
  return (x & 0xffffff) / 0x1000000;
}

/// A stable seed for a string (FNV-1a), e.g. a hero tag or recipe name.
/// `String.hashCode` is not guaranteed to be stable between runs.
int sketchSeed(String key) {
  var h = 0x811c9dc5;
  for (final unit in key.codeUnits) {
    h ^= unit;
    h = (h * 0x01000193) & 0xffffffff;
  }
  return h & 0x7fffffff;
}

// ---------------------------------------------------------------------------
// SketchBorder
// ---------------------------------------------------------------------------

/// A slightly irregular rounded rectangle, the Flutter take on the CSS
/// `border-radius: 255px 15px 225px 15px / 15px 225px 15px 255px` trick:
/// every corner is an ellipse with one long and one short radius, scaled
/// down to fit the box the way CSS does, and the edges bow very slightly.
///
/// The shape comes from [seed]; with [varyBySize] (the default, for
/// theme-wide button and field shapes) the box size is mixed in too, so two
/// buttons of different widths are drawn differently while each stays
/// stable across rebuilds. Images and anything that animates its size
/// (hero flights) pass `varyBySize: false` and their own seed.
class SketchBorder extends OutlinedBorder {
  const SketchBorder({
    super.side,
    this.seed = 0,
    this.long = 255,
    this.short = 15,
    this.relative = false,
    this.varyBySize = true,
  });

  /// Controls: buttons, fields, chips (the CSS 255 / 15 values).
  const SketchBorder.control({super.side, this.seed = 0})
    : long = 255,
      short = 15,
      relative = false,
      varyBySize = true;

  /// Photos and skeleton blocks: moderate corners that grow with the box
  /// (about 22 / 8 on a full-width photo, 16 / 6 on a card).
  const SketchBorder.image({super.side, this.seed = 0})
    : long = 0.11,
      short = 0.04,
      relative = true,
      varyBySize = false;

  /// Surfaces: dialogs, sheets, snackbars, tooltips.
  const SketchBorder.surface({super.side, this.seed = 7})
    : long = 28,
      short = 10,
      relative = false,
      varyBySize = false;

  final int seed;

  /// The long and short corner radii. With [relative], fractions of the
  /// box's shorter side (clamped to sensible pixel sizes).
  final double long;
  final double short;
  final bool relative;
  final bool varyBySize;

  int _seedFor(Rect rect) => varyBySize
      ? seed ^ (rect.width.round() * 73856093 ^ rect.height.round() * 19349663)
      : seed;

  /// The outline for [rect], without the stroke inset.
  Path pathFor(Rect rect) {
    if (rect.isEmpty) return Path()..addRect(rect);
    final s = _seedFor(rect);
    double n(int i) => sketchNoise(s, i);

    var big = long;
    var small = short;
    if (relative) {
      final side = rect.shortestSide;
      big = (side * long).clamp(8.0, 30.0);
      small = (side * short).clamp(3.0, 12.0);
    }
    // Per-corner jitter of ±20%.
    double j(int i, double base) => base * (0.8 + 0.4 * n(i));
    // CSS pattern: horizontal radii long/short/long/short, vertical
    // short/long/short/long, starting top-left. Odd seeds mirror it.
    final mirror = s.isOdd;
    var tl = Offset(j(0, mirror ? small : big), j(1, mirror ? big : small));
    var tr = Offset(j(2, mirror ? big : small), j(3, mirror ? small : big));
    var br = Offset(j(4, mirror ? small : big), j(5, mirror ? big : small));
    var bl = Offset(j(6, mirror ? big : small), j(7, mirror ? small : big));

    // Scale all radii down together so opposite corners never overlap.
    final w = rect.width;
    final h = rect.height;
    final f = [
      1.0,
      w / (tl.dx + tr.dx),
      w / (bl.dx + br.dx),
      h / (tl.dy + bl.dy),
      h / (tr.dy + br.dy),
    ].reduce(math.min);
    tl *= f;
    tr *= f;
    br *= f;
    bl *= f;

    // Edges bow in or out by up to ~1px (less on small boxes).
    final bowMax = math.min(1.2, rect.shortestSide * 0.03);
    double bow(int i) => (n(10 + i) * 2 - 1) * bowMax;

    final l = rect.left, t = rect.top, r = rect.right, b = rect.bottom;
    return Path()
      ..moveTo(l + tl.dx, t)
      ..quadraticBezierTo((l + tl.dx + r - tr.dx) / 2, t + bow(0), r - tr.dx, t)
      ..arcToPoint(
        Offset(r, t + tr.dy),
        radius: Radius.elliptical(tr.dx, tr.dy),
      )
      ..quadraticBezierTo(r + bow(1), (t + tr.dy + b - br.dy) / 2, r, b - br.dy)
      ..arcToPoint(
        Offset(r - br.dx, b),
        radius: Radius.elliptical(br.dx, br.dy),
      )
      ..quadraticBezierTo((r - br.dx + l + bl.dx) / 2, b + bow(2), l + bl.dx, b)
      ..arcToPoint(
        Offset(l, b - bl.dy),
        radius: Radius.elliptical(bl.dx, bl.dy),
      )
      ..quadraticBezierTo(l + bow(3), (b - bl.dy + t + tl.dy) / 2, l, t + tl.dy)
      ..arcToPoint(
        Offset(l + tl.dx, t),
        radius: Radius.elliptical(tl.dx, tl.dy),
      )
      ..close();
  }

  @override
  EdgeInsetsGeometry get dimensions => EdgeInsets.all(side.strokeInset);

  @override
  Path getInnerPath(Rect rect, {TextDirection? textDirection}) =>
      pathFor(rect.deflate(side.strokeInset));

  @override
  Path getOuterPath(Rect rect, {TextDirection? textDirection}) => pathFor(rect);

  @override
  bool get preferPaintInterior => true;

  @override
  void paintInterior(
    Canvas canvas,
    Rect rect,
    Paint paint, {
    TextDirection? textDirection,
  }) {
    canvas.drawPath(pathFor(rect), paint);
  }

  @override
  void paint(Canvas canvas, Rect rect, {TextDirection? textDirection}) {
    if (side.style == BorderStyle.none || side.width == 0) return;
    final paint = side.toPaint()
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    canvas.drawPath(pathFor(rect.deflate(side.width / 2)), paint);
  }

  @override
  SketchBorder copyWith({BorderSide? side}) => SketchBorder(
    side: side ?? this.side,
    seed: seed,
    long: long,
    short: short,
    relative: relative,
    varyBySize: varyBySize,
  );

  @override
  ShapeBorder scale(double t) => SketchBorder(
    side: side.scale(t),
    seed: seed,
    long: relative ? long : long * t,
    short: relative ? short : short * t,
    relative: relative,
    varyBySize: varyBySize,
  );

  @override
  ShapeBorder? lerpFrom(ShapeBorder? a, double t) {
    if (a is SketchBorder) return _lerp(a, this, t);
    return super.lerpFrom(a, t);
  }

  @override
  ShapeBorder? lerpTo(ShapeBorder? b, double t) {
    if (b is SketchBorder) return _lerp(this, b, t);
    return super.lerpTo(b, t);
  }

  static SketchBorder _lerp(SketchBorder a, SketchBorder b, double t) {
    final near = t < 0.5 ? a : b;
    return SketchBorder(
      side: BorderSide.lerp(a.side, b.side, t),
      seed: near.seed,
      long: a.relative == b.relative
          ? lerpDouble(a.long, b.long, t)!
          : near.long,
      short: a.relative == b.relative
          ? lerpDouble(a.short, b.short, t)!
          : near.short,
      relative: near.relative,
      varyBySize: near.varyBySize,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is SketchBorder &&
      other.side == side &&
      other.seed == seed &&
      other.long == long &&
      other.short == short &&
      other.relative == relative &&
      other.varyBySize == varyBySize;

  @override
  int get hashCode =>
      Object.hash(side, seed, long, short, relative, varyBySize);

  @override
  String toString() => 'SketchBorder($side, seed: $seed)';
}

/// [SketchBorder] for text fields. Labels sit above the fields in this app,
/// so there is no floating-label gap to cut out.
class SketchInputBorder extends InputBorder {
  const SketchInputBorder({
    super.borderSide = const BorderSide(),
    this.seed = 0,
  });

  final int seed;

  SketchBorder get _shape => SketchBorder.control(side: borderSide, seed: seed);

  @override
  bool get isOutline => true;

  @override
  SketchInputBorder copyWith({BorderSide? borderSide}) =>
      SketchInputBorder(borderSide: borderSide ?? this.borderSide, seed: seed);

  @override
  EdgeInsetsGeometry get dimensions => EdgeInsets.all(borderSide.width);

  @override
  Path getInnerPath(Rect rect, {TextDirection? textDirection}) =>
      _shape.getInnerPath(rect);

  @override
  Path getOuterPath(Rect rect, {TextDirection? textDirection}) =>
      _shape.getOuterPath(rect);

  @override
  bool get preferPaintInterior => true;

  @override
  void paintInterior(
    Canvas canvas,
    Rect rect,
    Paint paint, {
    TextDirection? textDirection,
  }) => _shape.paintInterior(canvas, rect, paint);

  @override
  void paint(
    Canvas canvas,
    Rect rect, {
    double? gapStart,
    double gapExtent = 0.0,
    double gapPercentage = 0.0,
    TextDirection? textDirection,
  }) => _shape.paint(canvas, rect);

  @override
  ShapeBorder scale(double t) =>
      SketchInputBorder(borderSide: borderSide.scale(t), seed: seed);

  @override
  ShapeBorder? lerpFrom(ShapeBorder? a, double t) {
    if (a is SketchInputBorder) {
      return SketchInputBorder(
        borderSide: BorderSide.lerp(a.borderSide, borderSide, t),
        seed: seed,
      );
    }
    return super.lerpFrom(a, t);
  }

  @override
  ShapeBorder? lerpTo(ShapeBorder? b, double t) {
    if (b is SketchInputBorder) {
      return SketchInputBorder(
        borderSide: BorderSide.lerp(borderSide, b.borderSide, t),
        seed: seed,
      );
    }
    return super.lerpTo(b, t);
  }

  @override
  bool operator ==(Object other) =>
      other is SketchInputBorder &&
      other.borderSide == borderSide &&
      other.seed == seed;

  @override
  int get hashCode => Object.hash(borderSide, seed);
}

/// Clips [child] to a [SketchBorder] (default: the photo shape).
class SketchClip extends StatelessWidget {
  const SketchClip({super.key, required this.child, this.border});

  final Widget child;
  final SketchBorder? border;

  @override
  Widget build(BuildContext context) => ClipPath(
    clipper: ShapeBorderClipper(shape: border ?? const SketchBorder.image()),
    child: child,
  );
}

// ---------------------------------------------------------------------------
// SVG path data (the mockup's hand-drawn strokes)
// ---------------------------------------------------------------------------

final _pathCache = <String, Path>{};
final _token = RegExp(r'[MmLlHhVvCcSsQqZz]|-?(?:\d+\.?\d*|\.\d+)(?:e-?\d+)?');

/// Parses SVG path data (M L H V C S Q Z, absolute and relative). Results
/// are cached; the returned path must not be mutated.
Path svgPath(String data) => _pathCache.putIfAbsent(data, () {
  final tokens = _token.allMatches(data).map((m) => m.group(0)!).toList();
  final path = Path();
  var i = 0;
  var cmd = 'M';
  var cur = Offset.zero;
  var start = Offset.zero;
  Offset? lastCtrl;
  bool isCmd(String t) => RegExp(r'^[A-Za-z]$').hasMatch(t);
  double num() => double.parse(tokens[i++]);
  Offset pt(bool rel) {
    final p = Offset(num(), num());
    return rel ? cur + p : p;
  }

  while (i < tokens.length) {
    if (isCmd(tokens[i])) cmd = tokens[i++];
    final rel = cmd == cmd.toLowerCase();
    switch (cmd.toUpperCase()) {
      case 'M':
        cur = pt(rel);
        start = cur;
        path.moveTo(cur.dx, cur.dy);
        cmd = rel ? 'l' : 'L'; // Further pairs are line-tos.
        lastCtrl = null;
      case 'L':
        cur = pt(rel);
        path.lineTo(cur.dx, cur.dy);
        lastCtrl = null;
      case 'H':
        final x = num();
        cur = Offset(rel ? cur.dx + x : x, cur.dy);
        path.lineTo(cur.dx, cur.dy);
        lastCtrl = null;
      case 'V':
        final y = num();
        cur = Offset(cur.dx, rel ? cur.dy + y : y);
        path.lineTo(cur.dx, cur.dy);
        lastCtrl = null;
      case 'C':
        final c1 = pt(rel), c2 = pt(rel), p = pt(rel);
        path.cubicTo(c1.dx, c1.dy, c2.dx, c2.dy, p.dx, p.dy);
        lastCtrl = c2;
        cur = p;
      case 'S':
        final c1 = lastCtrl == null ? cur : cur * 2 - lastCtrl;
        final c2 = pt(rel), p = pt(rel);
        path.cubicTo(c1.dx, c1.dy, c2.dx, c2.dy, p.dx, p.dy);
        lastCtrl = c2;
        cur = p;
      case 'Q':
        final c = pt(rel), p = pt(rel);
        path.quadraticBezierTo(c.dx, c.dy, p.dx, p.dy);
        lastCtrl = null;
        cur = p;
      case 'Z':
        path.close();
        cur = start;
        lastCtrl = null;
      default:
        i++;
    }
  }
  return path;
});

/// Draws [data] (in a [viewBox]-sized coordinate space) into [rect].
void _strokeSvg(
  Canvas canvas,
  Rect rect,
  Size viewBox,
  List<String> data,
  Paint paint,
) {
  final sx = rect.width / viewBox.width;
  final sy = rect.height / viewBox.height;
  canvas.save();
  canvas.translate(rect.left, rect.top);
  canvas.scale(sx, sy);
  for (final d in data) {
    canvas.drawPath(svgPath(d), paint);
  }
  canvas.restore();
}

Paint _stroke(Color color, double width) => Paint()
  ..color = color
  ..style = PaintingStyle.stroke
  ..strokeWidth = width
  ..strokeCap = StrokeCap.round
  ..strokeJoin = StrokeJoin.round;

// ---------------------------------------------------------------------------
// Hand-drawn stroke icons
// ---------------------------------------------------------------------------

/// Stroke icons drawn on a 24×24 grid, ported from the mockup.
enum SketchGlyph {
  home([
    'M3.8 11.2C6.4 8.6 9.2 6 12.1 3.6c2.9 2.4 5.6 5 8.2 7.7',
    'M6 10v9.6c4 .3 8 .2 12-.1V10',
    'M10 19.4v-5.2c1.4-.2 2.7-.1 4 .1v5',
  ]),
  search([
    'M10.6 17.4c3.7.1 6.6-2.8 6.5-6.5C17 7.4 14.2 4.7 10.7 4.6 7 4.5 4.3 7.3 4.4 10.9c.1 3.6 2.7 6.4 6.2 6.5z',
    'M15.6 15.8l4.3 4.1',
  ]),
  bookmark([
    'M6.4 3.9c3.8-.3 7.6-.3 11.3.1.2 5.6.1 11.1-.1 16.4-1.9-1.5-3.8-3-5.7-4.3-1.9 1.4-3.7 2.8-5.6 4.1-.2-5.5-.2-10.9.1-16.3z',
  ]),
  pantry([
    'M8 3.8c2.7-.2 5.4-.2 8.1.1',
    'M7.2 6.6c3.2-.4 6.4-.4 9.7 0 .9 1.2 1.3 2.5 1.2 4l-.3 8.9c-4 .5-7.9.5-11.7.1L5.9 10.6c-.1-1.5.3-2.8 1.3-4z',
    'M9 12.6c2-.2 4-.2 6 .1',
  ]),
  person([
    'M12 12.5c2.4 0 4.1-1.9 4-4.3-.1-2.2-1.8-3.8-4-3.7-2.3 0-4 1.8-3.9 4.1.1 2.2 1.7 3.9 3.9 3.9z',
    'M4.6 20.2c.9-3.4 3.9-5.4 7.6-5.3 3.5.1 6.3 2.1 7.2 5.2',
  ]),
  arrowRight([
    'M4 12.4c5.3-.5 10.6-.4 15.6.1',
    'M13.6 6.3c2.2 2 4.2 3.9 6.1 6-1.9 2-3.9 3.9-6 5.7',
  ]),
  plus(['M12.2 5.2c-.2 4.6-.1 9.1.1 13.6', 'M5.3 12.1c4.5-.3 9-.2 13.5.1']);

  const SketchGlyph(this.paths);
  final List<String> paths;
}

/// A [SketchGlyph] that sizes and colours itself like an [Icon] (from the
/// ambient [IconTheme] unless given). With [fill], closed shapes are filled
/// too (the saved bookmark).
class SketchIcon extends StatelessWidget {
  const SketchIcon(
    this.glyph, {
    super.key,
    this.size,
    this.color,
    this.fill,
    this.strokeWidth = 2.2,
    this.semanticLabel,
  });

  final SketchGlyph glyph;
  final double? size;
  final Color? color;
  final Color? fill;
  final double strokeWidth;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final theme = IconTheme.of(context);
    final size = this.size ?? theme.size ?? 24;
    final color = this.color ?? theme.color ?? context.colors.ink;
    Widget icon = SizedBox.square(
      dimension: size,
      child: CustomPaint(
        painter: _GlyphPainter(glyph, color, fill, strokeWidth),
      ),
    );
    if (semanticLabel != null) {
      icon = Semantics(label: semanticLabel, child: icon);
    }
    return ExcludeSemantics(excluding: semanticLabel == null, child: icon);
  }
}

class _GlyphPainter extends CustomPainter {
  const _GlyphPainter(this.glyph, this.color, this.fill, this.strokeWidth);

  final SketchGlyph glyph;
  final Color color;
  final Color? fill;
  final double strokeWidth;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final fill = this.fill;
    if (fill != null) {
      _strokeSvg(
        canvas,
        rect,
        const Size(24, 24),
        glyph.paths,
        Paint()..color = fill,
      );
    }
    _strokeSvg(
      canvas,
      rect,
      const Size(24, 24),
      glyph.paths,
      _stroke(color, strokeWidth),
    );
  }

  @override
  bool shouldRepaint(_GlyphPainter old) =>
      old.glyph != glyph ||
      old.color != color ||
      old.fill != fill ||
      old.strokeWidth != strokeWidth;
}

// ---------------------------------------------------------------------------
// Squiggle underline
// ---------------------------------------------------------------------------

const _squiggle = 'M2 9C24 4 46 11 68 6S108 3 130 8';
const _navSquiggle = 'M2 3.5c5-2 10 1.5 15 0s10-2 15 .5';

/// [text] with a hand-drawn accent squiggle under [underline] (a substring),
/// wherever it falls after wrapping. Reads as plain text to finders and
/// screen readers.
class SquiggleText extends StatelessWidget {
  const SquiggleText(
    this.text, {
    super.key,
    required this.underline,
    required this.style,
    this.color,
  });

  final String text;
  final String underline;
  final TextStyle style;

  /// Defaults to the accent.
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final start = text.indexOf(underline);
    final scaler = MediaQuery.textScalerOf(context);
    final direction = Directionality.of(context);
    final color = this.color ?? context.colors.accent;
    return LayoutBuilder(
      builder: (context, c) {
        var boxes = const <TextBox>[];
        if (start >= 0) {
          final painter = TextPainter(
            text: TextSpan(text: text, style: style),
            textDirection: direction,
            textScaler: scaler,
          )..layout(maxWidth: c.maxWidth);
          boxes = painter.getBoxesForSelection(
            TextSelection(
              baseOffset: start,
              extentOffset: start + underline.length,
            ),
          );
          painter.dispose();
        }
        return CustomPaint(
          foregroundPainter: _SquigglePainter(boxes, color),
          child: Text(text, style: style),
        );
      },
    );
  }
}

class _SquigglePainter extends CustomPainter {
  const _SquigglePainter(this.boxes, this.color);

  final List<TextBox> boxes;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    for (final box in boxes) {
      final h = (box.bottom - box.top);
      final weight = (h / 46 * 3.2).clamp(2.0, 3.6);
      final rect = Rect.fromLTRB(
        box.left - 2,
        box.bottom - h * 0.2,
        box.right + 2,
        box.bottom + h * 0.1,
      );
      _strokeSvg(canvas, rect, const Size(132, 14), const [
        _squiggle,
      ], _stroke(color, weight));
    }
  }

  @override
  bool shouldRepaint(_SquigglePainter old) =>
      old.color != color ||
      old.boxes.length != boxes.length ||
      !_sameBoxes(old.boxes, boxes);

  static bool _sameBoxes(List<TextBox> a, List<TextBox> b) {
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }
}

/// The short squiggle under the active navigation item (34×6).
class NavSquiggle extends StatelessWidget {
  const NavSquiggle({super.key, this.color, this.width = 34});

  final Color? color;
  final double width;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: width,
    height: 6,
    child: CustomPaint(
      painter: _SvgPainter(
        const [_navSquiggle],
        const Size(34, 6),
        color ?? context.colors.accent,
        2,
      ),
    ),
  );
}

class _SvgPainter extends CustomPainter {
  const _SvgPainter(this.data, this.viewBox, this.color, this.width);

  final List<String> data;
  final Size viewBox;
  final Color color;
  final double width;

  @override
  void paint(Canvas canvas, Size size) => _strokeSvg(
    canvas,
    Offset.zero & size,
    viewBox,
    data,
    _stroke(color, width),
  );

  @override
  bool shouldRepaint(_SvgPainter old) =>
      old.color != color || old.width != width || old.data != data;
}

// ---------------------------------------------------------------------------
// Scribble circle (around the match percentage)
// ---------------------------------------------------------------------------

const _scribble =
    'M9 25C5 11 45 3 60 12c11 7 3 22-20 25C20 39 6 33 8 21 10 11 25 6 37 6';

/// A loose hand-drawn loop around [child], like circling a number in pencil.
class ScribbleCircle extends StatelessWidget {
  const ScribbleCircle({super.key, required this.child, this.color});

  final Widget child;

  /// Defaults to the accent.
  final Color? color;

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      foregroundPainter: _ScribblePainter(color ?? context.colors.accent),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
        child: child,
      ),
    );
  }
}

class _ScribblePainter extends CustomPainter {
  const _ScribblePainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    // The mockup's 70×44 loop sits at (-3, -2) around a 64×40 box.
    final sx = size.width / 64;
    final sy = size.height / 40;
    final rect = Rect.fromLTWH(-3 * sx, -2 * sy, 70 * sx, 44 * sy);
    final weight = (2.4 * math.sqrt(sx * sy)).clamp(1.8, 2.8);
    _strokeSvg(canvas, rect, const Size(70, 44), const [
      _scribble,
    ], _stroke(color, weight));
  }

  @override
  bool shouldRepaint(_ScribblePainter old) => old.color != color;
}

// ---------------------------------------------------------------------------
// Arrow note ("tonight's pick" ↘)
// ---------------------------------------------------------------------------

/// The curved hand-drawn arrow from the mockup (34×30), pointing down-right.
class SketchArrow extends StatelessWidget {
  const SketchArrow({super.key, this.color, this.size = const Size(34, 30)});

  final Color? color;
  final Size size;

  @override
  Widget build(BuildContext context) => SizedBox.fromSize(
    size: size,
    child: CustomPaint(
      painter: _SvgPainter(
        const ['M4 4c10 2 18 9 22 21', 'M19 20l7 6 3-9'],
        const Size(34, 30),
        color ?? context.colors.accentText,
        2.4,
      ),
    ),
  );
}

/// A handwritten note with an arrow, tilted slightly, e.g. "tonight's pick".
class SketchNote extends StatelessWidget {
  const SketchNote(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Transform.rotate(
      angle: -4 * math.pi / 180,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Text(
            text,
            style: context.type.note.copyWith(
              color: context.colors.accentText,
              fontWeight: FontWeight.w700,
              fontSize: 24,
            ),
          ),
          const SizedBox(width: 2),
          const Padding(
            padding: EdgeInsets.only(bottom: 0),
            child: SketchArrow(),
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Wobbly divider
// ---------------------------------------------------------------------------

/// A hand-drawn hairline that wavers slightly, in place of [Divider].
/// Horizontal by default; [axis] vertical for the side rail.
class SketchDivider extends StatelessWidget {
  const SketchDivider({
    super.key,
    this.seed = 0,
    this.color,
    this.thickness = 1.2,
    this.extent = 8,
    this.axis = Axis.horizontal,
  });

  final int seed;

  /// Defaults to the soft line colour.
  final Color? color;
  final double thickness;

  /// Height (or width, when vertical) of the box the line is centred in.
  final double extent;
  final Axis axis;

  @override
  Widget build(BuildContext context) {
    final painter = _WobblePainter(
      seed,
      color ?? context.colors.hairline,
      thickness,
      axis,
    );
    return axis == Axis.horizontal
        ? SizedBox(
            height: extent,
            width: double.infinity,
            child: CustomPaint(painter: painter),
          )
        : SizedBox(
            width: extent,
            height: double.infinity,
            child: CustomPaint(painter: painter),
          );
  }
}

class _WobblePainter extends CustomPainter {
  const _WobblePainter(this.seed, this.color, this.thickness, this.axis);

  final int seed;
  final Color color;
  final double thickness;
  final Axis axis;

  @override
  void paint(Canvas canvas, Size size) {
    final horizontal = axis == Axis.horizontal;
    final length = horizontal ? size.width : size.height;
    final mid = (horizontal ? size.height : size.width) / 2;
    if (length <= 0) return;
    // A knot every ~90px, each nudged up to ±1.2px, joined smoothly.
    final steps = math.max(2, (length / 90).round());
    final pts = [
      for (var i = 0; i <= steps; i++)
        Offset(length * i / steps, mid + (sketchNoise(seed, i) * 2 - 1) * 1.2),
    ];
    Offset at(Offset p) => horizontal ? p : Offset(p.dy, p.dx);
    final first = at(pts.first);
    final path = Path()..moveTo(first.dx, first.dy);
    for (var i = 0; i < pts.length - 1; i++) {
      final a = pts[i], b = pts[i + 1];
      final mx = (a.dx + b.dx) / 2;
      final c1 = at(Offset(mx, a.dy)), c2 = at(Offset(mx, b.dy)), e = at(b);
      path.cubicTo(c1.dx, c1.dy, c2.dx, c2.dy, e.dx, e.dy);
    }
    canvas.drawPath(path, _stroke(color, thickness));
  }

  @override
  bool shouldRepaint(_WobblePainter old) =>
      old.seed != seed ||
      old.color != color ||
      old.thickness != thickness ||
      old.axis != axis;
}

// ---------------------------------------------------------------------------
// Hand-drawn check box
// ---------------------------------------------------------------------------

const _tick = 'M5 12.8c2.1 1.5 3.7 3.4 5.1 5.6 2.6-4.9 5.5-8.9 9.1-12.1';

/// A sketchy square with a hand-drawn tick that draws itself in when
/// [checked] turns on (instantly under reduced motion). [child] (e.g. a
/// step number) shows inside while unchecked. Purely visual: wrap it in
/// something tappable with `Semantics(checked: …)`.
class SketchCheckbox extends StatelessWidget {
  const SketchCheckbox({
    super.key,
    required this.checked,
    this.size = 24,
    this.seed = 0,
    this.highlighted = false,
    this.child,
  });

  final bool checked;
  final double size;
  final int seed;

  /// Hover: the box is drawn in ink instead of muted.
  final bool highlighted;
  final Widget? child;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return TweenAnimationBuilder<double>(
      tween: Tween(end: checked ? 1 : 0),
      duration: Motion.of(context, Motion.medium),
      curve: Curves.easeOut,
      builder: (context, t, _) => SizedBox.square(
        dimension: size,
        child: CustomPaint(
          painter: _CheckPainter(
            progress: t,
            box: checked || highlighted ? c.ink : c.muted,
            tick: c.accent,
            seed: seed,
          ),
          child: child == null
              ? null
              : Center(
                  child: Opacity(
                    opacity: (1 - t * 1.6).clamp(0, 1),
                    child: child,
                  ),
                ),
        ),
      ),
    );
  }
}

class _CheckPainter extends CustomPainter {
  const _CheckPainter({
    required this.progress,
    required this.box,
    required this.tick,
    required this.seed,
  });

  final double progress;
  final Color box;
  final Color tick;
  final int seed;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = (Offset.zero & size).deflate(1.5);
    final shape = SketchBorder(
      seed: seed,
      long: size.width * 0.5,
      short: 4,
      varyBySize: false,
    );
    canvas.drawPath(shape.pathFor(rect), _stroke(box, 1.8));
    if (progress <= 0) return;
    // The tick overshoots the box a little, like a quick pen mark.
    final s = size.width / 24;
    canvas.save();
    canvas.translate(-0.5 * s, -1.5 * s);
    canvas.scale(s * 1.08);
    final full = svgPath(_tick);
    var drawn = Path();
    for (final metric in full.computeMetrics()) {
      drawn = metric.extractPath(0, metric.length * progress);
    }
    canvas.drawPath(drawn, _stroke(tick, 2.8));
    canvas.restore();
  }

  @override
  bool shouldRepaint(_CheckPainter old) =>
      old.progress != progress ||
      old.box != box ||
      old.tick != tick ||
      old.seed != seed;
}
