import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../theme/app_theme.dart';
import 'sketch.dart';

/// One continuous paper background with hand-drawn pencil dots, painted
/// once per route. Content above it stays transparent. Also sets the status
/// and navigation bar icons to match the palette.
class DotBackground extends StatelessWidget {
  const DotBackground({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: systemOverlayFor(colors),
      child: CustomPaint(
        painter: _DotPainter(colors.background, colors.dot),
        isComplex: true,
        willChange: false,
        // Keeps scrolling content on its own layer so the dots aren't
        // repainted on every scroll frame.
        child: RepaintBoundary(child: child),
      ),
    );
  }
}

/// Paints a 120px tile of jittered pencil dots (the mockup's
/// `dots-pencil.svg`: a 24px grid, each dot nudged, sized and turned a
/// little) recorded once per colour and stamped across the page.
class _DotPainter extends CustomPainter {
  const _DotPainter(this.background, this.dot);

  final Color background;
  final Color dot;

  static const double tile = 120;

  // cx, cy, rx, ry, rotation (degrees).
  static const List<List<double>> _dots = [
    [12.4, 11.2, 1.5, 1.2, 20],
    [36.9, 12.6, 1.2, 1.4, 0],
    [59.6, 10.4, 1.7, 1.1, -30],
    [85.1, 13.3, 1.3, 1.3, 0],
    [107.8, 11.7, 1.1, 1.6, 10],
    [11.1, 36.4, 1.4, 1.0, 0],
    [35.2, 34.8, 1.6, 1.3, 45],
    [61.3, 37.9, 1.1, 1.1, 0],
    [83.6, 35.5, 1.5, 1.2, -15],
    [109.2, 37.1, 1.3, 1.5, 0],
    [13.7, 60.8, 1.2, 1.5, 30],
    [37.4, 58.6, 1.4, 1.1, 0],
    [58.9, 61.7, 1.6, 1.4, -40],
    [84.8, 59.3, 1.1, 1.3, 0],
    [108.1, 62.2, 1.5, 1.1, 25],
    [10.6, 84.9, 1.3, 1.3, 0],
    [36.1, 86.4, 1.1, 1.6, -20],
    [62.2, 83.7, 1.5, 1.2, 0],
    [86.3, 85.8, 1.3, 1.0, 0],
    [106.9, 84.1, 1.6, 1.3, 35],
    [12.9, 108.7, 1.1, 1.4, 0],
    [34.6, 110.2, 1.5, 1.2, -25],
    [60.7, 107.4, 1.3, 1.5, 0],
    [83.2, 109.9, 1.6, 1.1, 15],
    [109.6, 108.3, 1.2, 1.2, 0],
  ];

  static final _tiles = <Color, ui.Picture>{};

  static ui.Picture _tileFor(Color color) => _tiles.putIfAbsent(color, () {
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    final paint = Paint()
      ..color = color
      ..isAntiAlias = true;
    for (final d in _dots) {
      canvas
        ..save()
        ..translate(d[0], d[1])
        ..rotate(d[4] * math.pi / 180)
        ..drawOval(
          Rect.fromCenter(
            center: Offset.zero,
            width: d[2] * 2,
            height: d[3] * 2,
          ),
          paint,
        )
        ..restore();
    }
    return recorder.endRecording();
  });

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = background);
    final picture = _tileFor(dot);
    canvas.save();
    canvas.clipRect(Offset.zero & size);
    for (var y = 0.0; y < size.height; y += tile) {
      for (var x = 0.0; x < size.width; x += tile) {
        canvas
          ..save()
          ..translate(x, y)
          ..drawPicture(picture)
          ..restore();
      }
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _DotPainter old) =>
      old.background != background || old.dot != dot;
}

/// Page scaffold used by every route: dot background, transparent scaffold.
class AppPage extends StatelessWidget {
  const AppPage({
    super.key,
    required this.body,
    this.appBar,
    this.bottomNavigationBar,
  });

  final Widget body;
  final PreferredSizeWidget? appBar;
  final Widget? bottomNavigationBar;

  @override
  Widget build(BuildContext context) {
    return DotBackground(
      child: Scaffold(
        backgroundColor: Colors.transparent,
        appBar: appBar,
        body: body,
        bottomNavigationBar: bottomNavigationBar,
      ),
    );
  }
}

/// Centers content at [maxWidth] with the responsive page gutter.
class ContentWidth extends StatelessWidget {
  const ContentWidth({
    super.key,
    required this.child,
    this.maxWidth = Sizes.contentMax,
  });

  final Widget child;
  final double maxWidth;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, c) {
        final gutter = Breakpoints.gutter(c.maxWidth);
        return Center(
          child: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: maxWidth + gutter * 2),
            child: Padding(
              padding: EdgeInsets.symmetric(horizontal: gutter),
              child: child,
            ),
          ),
        );
      },
    );
  }
}

/// Sliver version of [ContentWidth].
class SliverContentWidth extends StatelessWidget {
  const SliverContentWidth({
    super.key,
    required this.sliver,
    this.maxWidth = Sizes.contentMax,
    this.top = 0,
    this.bottom = 0,
  });

  final Widget sliver;
  final double maxWidth;
  final double top;
  final double bottom;

  @override
  Widget build(BuildContext context) {
    return SliverLayoutBuilder(
      builder: (context, c) {
        final width = c.crossAxisExtent;
        final gutter = Breakpoints.gutter(width);
        final side = ((width - maxWidth) / 2).clamp(gutter, double.infinity);
        return SliverPadding(
          padding: EdgeInsets.fromLTRB(side, top, side, bottom),
          sliver: sliver,
        );
      },
    );
  }
}

/// Screen title with an optional one-line summary and trailing action.
class ScreenHeader extends StatelessWidget {
  const ScreenHeader({
    super.key,
    required this.title,
    this.summary,
    this.trailing,
  });

  final String title;
  final String? summary;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: Space.xl, bottom: Space.xl),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Semantics(
                  header: true,
                  child: Text(title, style: context.type.title),
                ),
                if (summary != null) ...[
                  const SizedBox(height: Space.xs),
                  Text(summary!, style: context.type.meta),
                ],
              ],
            ),
          ),
          if (trailing != null) ...[const SizedBox(width: Space.lg), trailing!],
        ],
      ),
    );
  }
}

/// Handwritten heading above a group, with an optional trailing action.
class SectionLabel extends StatelessWidget {
  const SectionLabel(this.text, {super.key, this.trailing});

  final String text;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    // Fixed height so headings line up whether or not they carry a button.
    return SizedBox(
      height: Sizes.control,
      child: Row(
        children: [
          Expanded(
            child: Semantics(
              header: true,
              child: Text(
                text,
                style: context.type.heading,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ),
          ?trailing,
        ],
      ),
    );
  }
}

/// A handwritten text link ("see all"), quiet but clearly tappable.
class NoteLink extends StatelessWidget {
  const NoteLink({super.key, required this.label, required this.onPressed});

  final String label;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return TextButton(
      onPressed: onPressed,
      style: TextButton.styleFrom(
        foregroundColor: context.colors.accentText,
        textStyle: AppType.note.copyWith(fontWeight: FontWeight.w700),
        padding: const EdgeInsets.symmetric(horizontal: Space.sm),
      ),
      child: Text(label),
    );
  }
}

/// Soft block with a hand-drawn outline shape, used for skeleton loading.
class SkeletonBox extends StatelessWidget {
  const SkeletonBox({super.key, this.width, this.height = 14, this.seed = 0});

  final double? width;
  final double height;
  final int seed;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: width,
      height: height,
      decoration: ShapeDecoration(
        color: context.colors.placeholder,
        shape: height > 40
            ? SketchBorder.image(seed: seed)
            : SketchBorder(seed: seed, long: 40, short: 5),
      ),
    );
  }
}

/// Empty state: one line, an optional explanation, an optional action.
class EmptyState extends StatelessWidget {
  const EmptyState({
    super.key,
    required this.icon,
    required this.title,
    this.message,
    this.action,
  });

  final Object icon;
  final String title;
  final String? message;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final icon = this.icon;
    return FadeIn(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 360),
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: Space.lg,
              vertical: Space.xxl,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (icon is SketchGlyph)
                  SketchIcon(icon, size: 32, color: context.colors.muted)
                else if (icon is IconData)
                  Icon(icon, size: 28, color: context.colors.muted),
                const SizedBox(height: Space.lg),
                Text(
                  title,
                  style: context.type.heading,
                  textAlign: TextAlign.center,
                ),
                if (message != null) ...[
                  const SizedBox(height: Space.sm),
                  Text(
                    message!,
                    style: context.type.meta,
                    textAlign: TextAlign.center,
                  ),
                ],
                if (action != null) ...[
                  const SizedBox(height: Space.xl),
                  action!,
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Error state with a retry button.
class ErrorState extends StatelessWidget {
  const ErrorState({
    super.key,
    required this.title,
    required this.message,
    required this.onRetry,
  });

  final String title;
  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return EmptyState(
      icon: Icons.cloud_off_outlined,
      title: title,
      message: message,
      action: FilledButton.icon(
        onPressed: onRetry,
        icon: const Icon(Icons.refresh, size: Sizes.icon),
        label: const Text('Try again'),
      ),
    );
  }
}

/// Small inline spinner for buttons and rows.
class InlineSpinner extends StatelessWidget {
  const InlineSpinner({super.key, this.color});

  /// Defaults to the accent.
  final Color? color;

  @override
  Widget build(BuildContext context) {
    return SizedBox.square(
      dimension: 16,
      child: CircularProgressIndicator(
        strokeWidth: 2,
        color: color ?? context.colors.accent,
      ),
    );
  }
}

/// Shows a quiet snackbar; narrower on wide screens.
void showMessage(
  BuildContext context,
  String text, {
  String? actionLabel,
  VoidCallback? onAction,
  bool isError = false,
}) {
  final messenger = ScaffoldMessenger.maybeOf(context);
  if (messenger == null) return;
  final wide = MediaQuery.sizeOf(context).width >= Breakpoints.expanded;
  messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        content: Row(
          children: [
            if (isError) ...[
              Icon(
                Icons.error_outline,
                size: Sizes.icon,
                color: context.colors.background,
              ),
              const SizedBox(width: Space.md),
            ],
            Expanded(child: Text(text)),
          ],
        ),
        width: wide ? 420 : null,
        duration: Duration(seconds: actionLabel != null ? 5 : 3),
        // Snackbars with an action otherwise stay until dismissed, and
        // would follow the user from screen to screen.
        persist: false,
        action: actionLabel != null && onAction != null
            ? SnackBarAction(label: actionLabel, onPressed: onAction)
            : null,
      ),
    );
}

/// Hover / keyboard-focus / press handling for custom tappable areas.
/// The builder receives whether the area is hovered and focus-highlighted.
class Pressable extends StatefulWidget {
  const Pressable({
    super.key,
    required this.onTap,
    required this.builder,
    this.semanticLabel,
    this.selected,
  });

  final VoidCallback onTap;

  /// For navigation items: announced as selected.
  final bool? selected;
  final Widget Function(BuildContext context, bool hovered, bool focused)
  builder;
  final String? semanticLabel;

  @override
  State<Pressable> createState() => _PressableState();
}

class _PressableState extends State<Pressable> {
  bool _hovered = false;
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: widget.selected,
      label: widget.semanticLabel,
      child: FocusableActionDetector(
        mouseCursor: SystemMouseCursors.click,
        onShowHoverHighlight: (v) => setState(() => _hovered = v),
        onShowFocusHighlight: (v) => setState(() => _focused = v),
        actions: {
          ActivateIntent: CallbackAction<ActivateIntent>(
            onInvoke: (_) {
              widget.onTap();
              return null;
            },
          ),
        },
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.onTap,
          child: widget.builder(context, _hovered, _focused),
        ),
      ),
    );
  }
}

/// A hand-drawn accent focus ring just outside [child].
class FocusRing extends StatelessWidget {
  const FocusRing({
    super.key,
    required this.visible,
    required this.child,
    this.seed = 11,
  });

  final bool visible;
  final Widget child;
  final int seed;

  @override
  Widget build(BuildContext context) {
    return Stack(
      clipBehavior: Clip.none,
      fit: StackFit.passthrough,
      children: [
        child,
        if (visible)
          Positioned(
            left: -5,
            top: -5,
            right: -5,
            bottom: -5,
            child: IgnorePointer(
              child: DecoratedBox(
                decoration: ShapeDecoration(
                  shape: SketchBorder(
                    seed: seed,
                    long: 40,
                    short: 12,
                    varyBySize: false,
                    side: BorderSide(
                      color: context.colors.accent,
                      width: Strokes.focus,
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

/// Fades (and very slightly scales) [child] in when it first appears.
/// Give it a new key to play again for a new state.
class FadeIn extends StatefulWidget {
  const FadeIn({super.key, required this.child});

  final Widget child;

  @override
  State<FadeIn> createState() => _FadeInState();
}

class _FadeInState extends State<FadeIn> with SingleTickerProviderStateMixin {
  late final _controller = AnimationController(
    vsync: this,
    duration: Motion.medium,
  );
  late final _curve = CurvedAnimation(
    parent: _controller,
    curve: Curves.easeOut,
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (Motion.reduced(context)) {
      _controller.value = 1;
    } else if (_controller.isDismissed) {
      _controller.forward();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return FadeTransition(
      opacity: _curve,
      child: ScaleTransition(
        scale: Tween(begin: 0.98, end: 1.0).animate(_curve),
        child: widget.child,
      ),
    );
  }
}

/// Sliver version of [FadeIn] (opacity only).
class SliverFadeIn extends StatefulWidget {
  const SliverFadeIn({super.key, required this.sliver});

  final Widget sliver;

  @override
  State<SliverFadeIn> createState() => _SliverFadeInState();
}

class _SliverFadeInState extends State<SliverFadeIn>
    with SingleTickerProviderStateMixin {
  late final _controller = AnimationController(
    vsync: this,
    duration: Motion.medium,
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (Motion.reduced(context)) {
      _controller.value = 1;
    } else if (_controller.isDismissed) {
      _controller.forward();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SliverFadeTransition(
      opacity: CurvedAnimation(parent: _controller, curve: Curves.easeOut),
      sliver: widget.sliver,
    );
  }
}

/// Swaps an icon with a short fade and scale (saved, step done).
class SwapIcon extends StatelessWidget {
  const SwapIcon({super.key, required this.child});

  /// Give each state's icon its own key.
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return AnimatedSwitcher(
      duration: Motion.of(context, Motion.fast),
      switchInCurve: Curves.easeOut,
      switchOutCurve: Curves.easeIn,
      transitionBuilder: (child, animation) => FadeTransition(
        opacity: animation,
        child: ScaleTransition(
          scale: Tween(begin: 0.8, end: 1.0).animate(animation),
          child: child,
        ),
      ),
      child: child,
    );
  }
}

/// One quiet line shown while cached data stands in for the network.
class OfflineNote extends StatelessWidget {
  const OfflineNote({super.key, required this.offline});

  final ValueListenable<bool> offline;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder(
      valueListenable: offline,
      builder: (context, isOffline, _) => AnimatedSize(
        duration: Motion.of(context, Motion.medium),
        curve: Curves.easeOut,
        alignment: Alignment.topCenter,
        child: !isOffline
            ? const SizedBox(width: double.infinity)
            : FadeIn(
                child: Semantics(
                  liveRegion: true,
                  child: Padding(
                    key: const Key('offline-note'),
                    padding: const EdgeInsets.symmetric(vertical: Space.sm),
                    child: Row(
                      children: [
                        Icon(
                          Icons.cloud_off_outlined,
                          size: 16,
                          color: context.colors.muted,
                        ),
                        const SizedBox(width: Space.sm),
                        Expanded(
                          child: Text(
                            'Offline — showing saved results',
                            style: context.type.meta,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
      ),
    );
  }
}
