import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import '../data/recipe_api.dart';
import '../models/models.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import 'common.dart';
import 'haptics.dart';
import 'sketch.dart';

/// Network photo with placeholder while loading and a quiet fallback on error.
/// With [heroTag], the photo flies to (and from) the detail screen.
class RecipeImage extends StatelessWidget {
  const RecipeImage({
    super.key,
    required this.url,
    this.aspectRatio = 4 / 3,
    this.semanticLabel,
    this.dimmed = false,
    this.heroTag,
  });

  final String? url;
  final double aspectRatio;
  final String? semanticLabel;

  /// Slight darkening used as the hover state on cards.
  final bool dimmed;

  /// Unique per screen position, e.g. `browse-3-52`.
  final Object? heroTag;

  @override
  Widget build(BuildContext context) {
    Widget photo = LayoutBuilder(
      builder: (context, constraints) {
        // Decode at the displayed size instead of the full-resolution JPEG,
        // which keeps scrolling smooth on phones.
        final dpr = MediaQuery.devicePixelRatioOf(context);
        return _Photo(
          url: url,
          decodeWidth: constraints.maxWidth.isFinite
              ? (constraints.maxWidth * dpr).round()
              : null,
          semanticLabel: semanticLabel,
          dimmed: dimmed,
        );
      },
    );
    final tag = heroTag;
    if (tag != null && !Motion.reduced(context)) {
      photo = Hero(
        tag: tag,
        flightShuttleBuilder: _shuttle,
        transitionOnUserGestures: true,
        child: photo,
      );
    }
    return AspectRatio(aspectRatio: aspectRatio, child: photo);
  }

  /// During the flight the photo keeps the decode size of the screen it
  /// leaves (already in memory), instead of re-decoding every frame.
  Widget _shuttle(
    BuildContext flightContext,
    Animation<double> animation,
    HeroFlightDirection direction,
    BuildContext fromContext,
    BuildContext toContext,
  ) {
    final box = fromContext.findRenderObject() as RenderBox?;
    final dpr = MediaQuery.devicePixelRatioOf(fromContext);
    final width = box != null && box.hasSize ? box.size.width : null;
    return _Photo(
      url: url,
      decodeWidth: width == null ? null : (width * dpr).round(),
      flying: true,
    );
  }
}

class _Photo extends StatelessWidget {
  const _Photo({
    required this.url,
    required this.decodeWidth,
    this.semanticLabel,
    this.dimmed = false,
    this.flying = false,
  });

  final String? url;
  final int? decodeWidth;
  final String? semanticLabel;
  final bool dimmed;
  final bool flying;

  static Widget _placeholder(BuildContext context, {bool failed = false}) =>
      ColoredBox(
        color: context.colors.placeholder,
        child: failed
            ? Center(
                child: Icon(
                  Icons.restaurant_outlined,
                  color: context.colors.muted,
                  size: 28,
                ),
              )
            : null,
      );

  @override
  Widget build(BuildContext context) {
    final url = this.url;
    // Seeded by the photo, so the same recipe keeps the same hand-drawn
    // frame on every screen and the hero flight morphs smoothly.
    final shape = SketchBorder.image(seed: sketchSeed(url ?? ''));
    return RepaintBoundary(
      child: CustomPaint(
        foregroundPainter: _FramePainter(
          shape.copyWith(
            side: BorderSide(color: context.colors.ink, width: Strokes.control),
          ),
        ),
        child: SketchClip(
          border: shape,
          child: Stack(
            fit: StackFit.expand,
            children: [
              if (url == null)
                _placeholder(context, failed: true)
              else
                Image(
                  // Disk-cached, so each photo downloads once.
                  image: ResizeImage.resizeIfNeeded(
                    decodeWidth,
                    null,
                    CachedNetworkImageProvider(url),
                  ),
                  fit: BoxFit.cover,
                  filterQuality: FilterQuality.medium,
                  semanticLabel: semanticLabel,
                  excludeFromSemantics: flying,
                  gaplessPlayback: true,
                  frameBuilder: (context, child, frame, sync) {
                    if (sync) return child;
                    return Stack(
                      fit: StackFit.expand,
                      children: [
                        _placeholder(context),
                        AnimatedOpacity(
                          opacity: frame == null ? 0 : 1,
                          duration: Motion.of(context, Motion.fast),
                          curve: Curves.easeOut,
                          child: child,
                        ),
                      ],
                    );
                  },
                  errorBuilder: (context, error, stack) =>
                      _placeholder(context, failed: true),
                ),
              if (!flying)
                AnimatedContainer(
                  duration: Motion.of(context, Motion.fast),
                  color: dimmed
                      ? Colors.black.withValues(alpha: 0.08)
                      : Colors.transparent,
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The ink outline drawn over a photo.
class _FramePainter extends CustomPainter {
  const _FramePainter(this.border);

  final SketchBorder border;

  @override
  void paint(Canvas canvas, Size size) =>
      border.paint(canvas, Offset.zero & size);

  @override
  bool shouldRepaint(_FramePainter old) => old.border != border;
}

/// Hero tag for a recipe photo shown at [index] in [source] (e.g. `browse`,
/// `home-saved`). Unique per position, so a recipe listed twice on one
/// screen never clashes.
String recipeHeroTag(String source, int id, [int index = 0]) =>
    'recipe-photo/$source/$index/$id';

/// Bookmark toggle. Reads and writes the shared saved state so every screen
/// stays in sync.
class SaveButton extends StatelessWidget {
  const SaveButton({
    super.key,
    required this.recipeId,
    required this.initiallySaved,
    this.onPhoto = false,
    this.recipeName,
  });

  final int recipeId;
  final bool initiallySaved;
  final String? recipeName;

  /// Drawn over a photo: solid white circle for contrast.
  final bool onPhoto;

  static Future<void> toggle(
    BuildContext context,
    int recipeId,
    bool saved,
  ) async {
    final state = AppScope.read(context);
    Haptics.selection();
    try {
      final now = await state.setSaved(recipeId, !saved);
      if (!context.mounted) return;
      showMessage(
        context,
        now ? 'Saved' : 'Removed from saved',
        actionLabel: 'Undo',
        onAction: () => state.setSaved(recipeId, !now).ignore(),
      );
    } catch (e) {
      if (!context.mounted) return;
      showMessage(context, errorMessage(e), isError: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final saved = AppScope.of(context)
        .isSaved(recipeId, fallback: initiallySaved);
    final icon = SwapIcon(
      child: SketchIcon(
        SketchGlyph.bookmark,
        key: ValueKey(saved),
        color: saved ? context.colors.accent : context.colors.ink,
        fill: saved ? context.colors.accent : null,
        size: Sizes.icon,
        strokeWidth: 2,
      ),
    );
    final tooltip = saved ? 'Remove from saved' : 'Save';
    void onPressed() => toggle(context, recipeId, saved);

    if (!onPhoto) {
      return IconButton(
        tooltip: tooltip,
        onPressed: onPressed,
        icon: icon,
        isSelected: saved,
      );
    }
    return IconButton(
      tooltip: tooltip,
      onPressed: onPressed,
      isSelected: saved,
      style: IconButton.styleFrom(
        backgroundColor: context.colors.background,
        hoverColor: context.colors.placeholder,
        minimumSize: const Size(40, 40),
        fixedSize: const Size(40, 40),
        shape: const SketchBorder(long: 18, short: 8),
        tapTargetSize: MaterialTapTargetSize.padded,
      ),
      icon: icon,
    );
  }
}

/// "78% match · 3 of 4", or "Ready to cook" when nothing is missing.
/// Without pantry data, or when the match is too weak to be useful
/// (below [minPercent]): the cuisine, or the ingredient count.
class MatchLine extends StatelessWidget {
  const MatchLine({super.key, required this.match, this.fallback});

  final RecipeMatch match;

  /// A match below this is noise ("13% match"), so it isn't shown.
  static const minPercent = 25;

  /// Whether [match] is strong enough to show as a percentage.
  static bool worthShowing(RecipeMatch match) =>
      match.totalIngredients > 0 &&
      match.availableCount > 0 &&
      (match.hasEverything || match.matchPercentage >= minPercent);

  /// Shown instead of the ingredient count when nothing matches.
  final String? fallback;

  @override
  Widget build(BuildContext context) {
    if (!worthShowing(match)) {
      return Text(
        fallback ?? '${match.totalIngredients} ingredients',
        style: context.type.meta,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      );
    }
    final accent = context.type.meta.copyWith(
      color: context.colors.accentText,
      fontWeight: FontWeight.w700,
    );
    return Text.rich(
      TextSpan(
        children: [
          TextSpan(
            text: match.hasEverything
                ? 'Ready to cook'
                : '${match.matchPercentage}% match',
            style: accent,
          ),
          TextSpan(
            text: ' · ${match.availableCount} of ${match.totalIngredients}',
            style: context.type.meta,
          ),
        ],
      ),
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
    );
  }
}

/// A big handwritten percentage circled in pencil: the match on the
/// featured pick and the detail screen.
class CircledMatch extends StatelessWidget {
  const CircledMatch({super.key, required this.percent});

  final int percent;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: '$percent% match',
      excludeSemantics: true,
      child: ScribbleCircle(
        child: Text(
          '$percent%',
          style: AppType.heading.copyWith(
            fontSize: 26,
            height: 1.1,
            color: context.colors.accentText,
          ),
        ),
      ),
    );
  }
}

String missingText(List<String> missing, {int show = 2}) {
  if (missing.isEmpty) return '';
  final shown = missing.take(show).map((s) => s.toLowerCase()).join(', ');
  final rest = missing.length - show;
  return rest > 0 ? 'Missing $shown +$rest' : 'Missing $shown';
}

/// Grid tile: photo, cuisine, name, match and what's missing.
class RecipeCard extends StatelessWidget {
  const RecipeCard({
    super.key,
    required this.recipe,
    required this.onTap,
    this.showMissing = true,
    this.compact = false,
    this.heroTag,
  });

  final RecipeSummary recipe;
  final VoidCallback onTap;
  final bool showMissing;
  final Object? heroTag;

  /// Two-up phone grid: square photo, smaller name, no missing line.
  final bool compact;

  /// Height of everything below the photo, at text scale 1.
  static const double textExtent = 112;
  static const double compactTextExtent = 84;

  @override
  Widget build(BuildContext context) {
    final meta = recipeMeta(recipe.area, recipe.category);
    return Pressable(
      onTap: onTap,
      semanticLabel: recipe.name,
      builder: (context, hovered, focused) => FocusRing(
        visible: focused,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Stack(
              children: [
                RecipeImage(
                  url: recipe.imageUrl,
                  dimmed: hovered,
                  aspectRatio: compact ? 1 : 4 / 3,
                  heroTag: heroTag,
                ),
                Positioned(
                  top: 4,
                  right: 4,
                  child: SaveButton(
                    recipeId: recipe.id,
                    initiallySaved: recipe.isSaved,
                    onPhoto: true,
                  ),
                ),
              ],
            ),
            const SizedBox(height: Space.sm + 2),
            Text(
              recipe.name,
              style: context.type.cardName.copyWith(
                fontSize: compact ? 20 : null,
                decoration: hovered ? TextDecoration.underline : null,
                decorationColor: context.colors.accent,
              ),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
            const SizedBox(height: Space.xs),
            MatchLine(match: recipe, fallback: meta),
            if (showMissing &&
                !compact &&
                recipe.missingIngredients.isNotEmpty &&
                MatchLine.worthShowing(recipe)) ...[
              const SizedBox(height: 2),
              Text(
                missingText(recipe.missingIngredients),
                style: context.type.meta,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Number of grid columns for a content width.
int gridColumns(double width) {
  if (width >= 1100) return 4;
  if (width >= 820) return 3;
  return 2;
}

/// Phones get a compact two-up grid.
bool _isCompact(double width) => width < 520;

SliverGridDelegate _gridDelegate(
  BuildContext context,
  double width, {
  bool showMissing = true,
}) {
  final columns = gridColumns(width);
  final compact = _isCompact(width);
  final gap = compact ? Space.lg : Space.xl;
  final tile = (width - gap * (columns - 1)) / columns;
  final scale = MediaQuery.textScalerOf(context).scale(1);
  final text = compact
      ? RecipeCard.compactTextExtent
      : RecipeCard.textExtent - (showMissing ? 0 : 22);
  return SliverGridDelegateWithFixedCrossAxisCount(
    crossAxisCount: columns,
    crossAxisSpacing: gap,
    mainAxisSpacing: compact ? Space.xl : Space.xxl,
    mainAxisExtent: tile * (compact ? 1 : 3 / 4) + text * scale,
  );
}

/// Responsive grid of [RecipeCard]s.
class RecipeGrid extends StatelessWidget {
  const RecipeGrid({
    super.key,
    required this.recipes,
    required this.onOpen,
    required this.heroSource,
    this.showMissing = true,
  });

  final List<RecipeSummary> recipes;

  /// Called with the recipe and the hero tag of its photo.
  final void Function(RecipeSummary recipe, String heroTag) onOpen;

  /// Names this grid in hero tags (`browse`, `saved`).
  final String heroSource;
  final bool showMissing;

  @override
  Widget build(BuildContext context) {
    return SliverLayoutBuilder(
      builder: (context, c) => SliverGrid.builder(
        gridDelegate: _gridDelegate(
          context,
          c.crossAxisExtent,
          showMissing: showMissing,
        ),
        itemCount: recipes.length,
        itemBuilder: (context, i) {
          final tag = recipeHeroTag(heroSource, recipes[i].id, i);
          return RecipeCard(
            recipe: recipes[i],
            showMissing: showMissing,
            compact: _isCompact(c.crossAxisExtent),
            heroTag: tag,
            onTap: () => onOpen(recipes[i], tag),
          );
        },
      ),
    );
  }
}

/// Skeleton version of [RecipeGrid].
class RecipeGridSkeleton extends StatelessWidget {
  const RecipeGridSkeleton({super.key, this.count = 6});

  final int count;

  @override
  Widget build(BuildContext context) {
    return SliverLayoutBuilder(
      builder: (context, c) => SliverGrid.builder(
        gridDelegate: _gridDelegate(context, c.crossAxisExtent),
        itemCount: count,
        itemBuilder: (context, i) => Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            AspectRatio(
              aspectRatio: _isCompact(c.crossAxisExtent) ? 1 : 4 / 3,
              child: SkeletonBox(height: double.infinity, seed: i),
            ),
            const SizedBox(height: Space.md),
            FractionallySizedBox(
              widthFactor: 0.8,
              child: SkeletonBox(height: 20, seed: i + 1),
            ),
            const SizedBox(height: Space.sm),
            FractionallySizedBox(
              widthFactor: 0.5,
              child: SkeletonBox(height: 14, seed: i + 2),
            ),
          ],
        ),
      ),
    );
  }
}
