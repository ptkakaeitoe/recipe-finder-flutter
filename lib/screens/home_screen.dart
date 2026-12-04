import 'dart:math' as math;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import '../data/recipe_api.dart';
import '../models/models.dart';
import '../state/app_state.dart';
import '../state/revision_watcher.dart';
import '../theme/app_theme.dart';
import '../widgets/account_button.dart';
import '../widgets/common.dart';
import '../widgets/recipe_widgets.dart';
import '../widgets/sketch.dart';
import 'recipe_detail_screen.dart';

/// Home: a featured pick, what you can cook now, categories, a daily
/// discovery row and your saved recipes.
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key, this.now});

  /// Overrides the clock (tests).
  final DateTime Function()? now;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeData {
  const _HomeData({
    required this.recommendations,
    required this.pantryCount,
    required this.saved,
    required this.categories,
    required this.discover,
  });

  final List<RecipeSummary> recommendations;
  final int pantryCount;
  final List<RecipeSummary> saved;
  final List<String> categories;
  final List<RecipeSummary> discover;
}

class _HomeScreenState extends State<HomeScreen>
    with RevisionWatcher<HomeScreen> {
  final _scroll = ScrollController();
  _HomeData? _data;
  Object? _error;
  bool _loading = true;

  /// Ignores responses from superseded loads.
  int _request = 0;

  @override
  AppTab get watchedTab => AppTab.home;

  @override
  void onTabReselected() => scrollToTop(_scroll);

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  DateTime get _now => (widget.now ?? DateTime.now)();

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void onPantryChanged() => _load(quiet: true);

  @override
  void onSavedChanged() => _load(quiet: true);

  /// Optional sections fall back to empty instead of failing the screen.
  Future<T> _optional<T>(Future<T> future, T fallback) =>
      future.catchError((Object _) => fallback);

  Future<List<RecipeSummary>> _discover(RecipeApi api) async {
    // A different slice of the catalogue each day.
    final first = await api.getRecipes(limit: 1);
    if (first.total <= 1) return first.items;
    const count = 10;
    final day = _now.difference(DateTime(2024)).inDays;
    final offset = (day * 37) % math.max<int>(first.total - count, 1);
    final page = await api.getRecipes(limit: count, offset: offset);
    return page.items;
  }

  Future<void> _load({bool quiet = false}) async {
    final api = AppScope.read(context).api;
    final request = ++_request;
    setState(() {
      _loading = !quiet || _data == null;
      _error = null;
    });
    try {
      final results = await Future.wait<Object>([
        api.getRecommendations(limit: 50),
        api.getIngredients(),
        _optional(api.getSaved(), const <RecipeSummary>[]),
        _optional(api.getCategories(), const <String>[]),
        _optional(_discover(api), const <RecipeSummary>[]),
      ]);
      if (!mounted || request != _request) return;
      setState(() {
        _data = _HomeData(
          recommendations: results[0] as List<RecipeSummary>,
          pantryCount: (results[1] as List).length,
          saved: results[2] as List<RecipeSummary>,
          categories: results[3] as List<String>,
          discover: results[4] as List<RecipeSummary>,
        );
        _loading = false;
      });
    } catch (e) {
      if (!mounted || request != _request) return;
      setState(() {
        _error = e;
        _loading = false;
      });
    }
  }

  String _greeting() {
    final now = _now;
    const days = [
      'Monday',
      'Tuesday',
      'Wednesday',
      'Thursday',
      'Friday',
      'Saturday',
      'Sunday',
    ];
    final h = now.hour;
    final part = h < 5
        ? 'night'
        : h < 12
        ? 'morning'
        : h < 17
        ? 'afternoon'
        : 'evening';
    return '${days[now.weekday - 1]} $part';
  }

  void _open(RecipeSummary r, String heroTag) =>
      RecipeDetailScreen.open(context, r, heroTag: heroTag);

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final data = _data;

    final slivers = <Widget>[
      SliverContentWidth(
        sliver: SliverToBoxAdapter(
          child: _Header(
            greeting: _greeting(),
            onSearch: () => state.openBrowse(focusSearch: true),
          ),
        ),
      ),
    ];

    if (_loading && data == null) {
      slivers.add(
        const SliverContentWidth(
          sliver: SliverToBoxAdapter(child: _HomeSkeleton()),
        ),
      );
    } else if (_error != null && data == null) {
      slivers.add(
        // A plain box: the tall handwritten header leaves too little room
        // on short screens for a fill-remaining sliver.
        SliverToBoxAdapter(
          child: ErrorState(
            title: "Couldn't load recipes",
            message: errorMessage(_error!),
            onRetry: _load,
          ),
        ),
      );
    } else if (data != null) {
      slivers.add(
        SliverFadeIn(
          key: const ValueKey('home-content'),
          sliver: SliverMainAxisGroup(slivers: _sections(data, state)),
        ),
      );
    }

    slivers.add(const SliverToBoxAdapter(child: SizedBox(height: Space.xl)));

    return RefreshIndicator(
      onRefresh: () => _load(quiet: true),
      child: CustomScrollView(
        controller: _scroll,
        scrollCacheExtent: kPreloadExtent,
        physics: const AlwaysScrollableScrollPhysics(),
        slivers: slivers,
      ),
    );
  }

  List<Widget> _sections(_HomeData data, AppState state) {
    final recs = [...data.recommendations]
      ..sort((a, b) => pickScore(b).compareTo(pickScore(a)));
    final fromPantry = recs.isNotEmpty;
    final hero = fromPantry
        ? recs.first
        : (data.discover.isNotEmpty ? data.discover.first : null);

    final rest = recs.where((r) => r.id != hero?.id).toList();
    var cookNow = rest.where((r) => r.hasEverything).toList();
    var cookNowTitle = 'Ready to cook';
    if (cookNow.length < 2) {
      cookNow = rest.where((r) => r.missingIngredients.length <= 2).toList();
      cookNowTitle = 'Almost there';
    }
    final discover = data.discover.where((r) => r.id != hero?.id).toList();

    Widget gap(double h) => SliverToBoxAdapter(child: SizedBox(height: h));

    return [
      if (data.pantryCount == 0)
        SliverContentWidth(
          sliver: SliverToBoxAdapter(
            child: _PantryPrompt(onAdd: () => state.goTo(AppTab.pantry)),
          ),
        ),
      if (hero != null)
        SliverContentWidth(
          sliver: SliverToBoxAdapter(
            child: _Hero(
              recipe: hero,
              label: fromPantry ? "tonight's pick" : "today's discovery",
              heroTag: recipeHeroTag('home-hero', hero.id),
              // With an empty pantry "Add ingredients" is the main action.
              primary: data.pantryCount > 0,
              onOpen: (tag) => _open(hero, tag),
            ),
          ),
        ),
      if (cookNow.isNotEmpty) ...[
        gap(Space.xxl),
        SliverToBoxAdapter(
          child: _Carousel(
            title: cookNowTitle,
            heroSource: 'home-cook-now',
            recipes: cookNow.take(12).toList(),
            onOpen: _open,
          ),
        ),
      ],
      if (data.categories.isNotEmpty) ...[
        gap(Space.xxl),
        SliverToBoxAdapter(
          child: _Categories(
            categories: data.categories,
            onSelect: (c) => state.openBrowse(category: c),
          ),
        ),
      ],
      if (discover.isNotEmpty) ...[
        gap(Space.xxl),
        SliverToBoxAdapter(
          child: _Carousel(
            title: 'Something new',
            heroSource: 'home-discover',
            recipes: discover,
            onOpen: _open,
            action: NoteLink(
              label: 'browse all',
              onPressed: () => state.openBrowse(),
            ),
          ),
        ),
      ],
      if (data.saved.isNotEmpty) ...[
        gap(Space.xxl),
        SliverToBoxAdapter(
          child: _Carousel(
            title: 'Saved',
            heroSource: 'home-saved',
            recipes: data.saved.take(12).toList(),
            onOpen: _open,
            action: NoteLink(
              label: 'see all',
              onPressed: () => state.goTo(AppTab.saved),
            ),
          ),
        ),
      ],
    ];
  }
}

// ---------------------------------------------------------------------------
// Sections
// ---------------------------------------------------------------------------

class _Header extends StatelessWidget {
  const _Header({required this.greeting, required this.onSearch});

  final String greeting;
  final VoidCallback onSearch;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: Space.lg, bottom: Space.xxl),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(child: Text(greeting, style: context.type.note)),
              const SizedBox(width: Space.lg),
              const AccountButton(key: Key('account-button')),
            ],
          ),
          Semantics(
            header: true,
            child: SquiggleText(
              "What's cooking today?",
              underline: 'cooking',
              style: context.type.title.copyWith(fontSize: 44),
            ),
          ),
          const SizedBox(height: Space.xl),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: Sizes.readingMax),
            child: _SearchEntry(onTap: onSearch),
          ),
        ],
      ),
    );
  }
}

/// Looks like a search field; opens Browse with the real field focused.
class _SearchEntry extends StatelessWidget {
  const _SearchEntry({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Semantics(
      button: true,
      label: 'Search recipes or ingredients',
      excludeSemantics: true,
      child: Pressable(
        onTap: onTap,
        builder: (context, hovered, focused) => AnimatedContainer(
          duration: Motion.of(context, Motion.fast),
          height: 50,
          padding: const EdgeInsets.symmetric(horizontal: Space.lg),
          decoration: ShapeDecoration(
            color: hovered ? c.placeholder : c.background,
            shape: SketchBorder.control(
              seed: 2,
              side: BorderSide(
                color: focused ? c.accent : c.ink,
                width: focused ? Strokes.focus : Strokes.control,
              ),
            ),
          ),
          child: Row(
            children: [
              SketchIcon(SketchGlyph.search, size: 20, color: c.muted),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Search recipes or ingredients',
                  style: context.type.body.copyWith(color: c.muted),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// "3 of 4 — just missing feta", or what you have when nothing is missing.
String _haveLine(RecipeSummary r) {
  final have = '${r.availableCount} of ${r.totalIngredients}';
  final missing = r.missingIngredients;
  if (missing.isEmpty) return 'Ready to cook — you have all $have';
  if (missing.length == 1) {
    return '$have — just missing ${missing.first.toLowerCase()}';
  }
  final shown = missing.take(2).map((s) => s.toLowerCase()).join(', ');
  final rest = missing.length - 2;
  return '$have — missing $shown${rest > 0 ? ' and $rest more' : ''}';
}

/// The featured recipe: a framed photo with a handwritten note, the name,
/// the circled match and one primary action.
class _Hero extends StatelessWidget {
  const _Hero({
    required this.recipe,
    required this.label,
    required this.heroTag,
    required this.onOpen,
    this.primary = true,
  });

  final RecipeSummary recipe;
  final String label;
  final String heroTag;
  final bool primary;
  final ValueChanged<String> onOpen;

  @override
  Widget build(BuildContext context) {
    final meta = recipeMeta(recipe.area, recipe.category);
    final wide = MediaQuery.sizeOf(context).width >= Breakpoints.medium;
    final hasMatch = recipe.availableCount > 0 && recipe.totalIngredients > 0;

    Widget photo(bool hovered) => Padding(
      // Room for the note above the photo.
      padding: const EdgeInsets.only(top: Space.xxl),
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          RecipeImage(
            url: recipe.imageUrl,
            aspectRatio: wide ? 3 / 2 : 16 / 9,
            semanticLabel: recipe.name,
            dimmed: hovered,
            heroTag: heroTag,
          ),
          Positioned(
            top: Space.sm,
            left: Space.sm,
            child: SaveButton(
              recipeId: recipe.id,
              initiallySaved: recipe.isSaved,
              onPhoto: true,
            ),
          ),
          Positioned(
            right: Space.sm,
            top: -Space.xxl - 2,
            child: SketchNote(label),
          ),
        ],
      ),
    );

    final text = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          recipe.name,
          key: const Key('home-hero-name'),
          style: context.type.name,
          maxLines: 3,
          overflow: TextOverflow.ellipsis,
        ),
        if (meta != null) ...[
          const SizedBox(height: Space.xs),
          Text(meta, style: context.type.meta),
        ],
        const SizedBox(height: Space.md),
        if (hasMatch)
          Row(
            children: [
              CircledMatch(percent: recipe.matchPercentage),
              const SizedBox(width: Space.md),
              Expanded(
                child: Text(
                  _haveLine(recipe),
                  style: context.type.body.copyWith(fontSize: 15),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          )
        else
          MatchLine(match: recipe),
        const SizedBox(height: Space.lg),
        if (primary)
          FilledButton.icon(
            onPressed: () => onOpen(heroTag),
            icon: const SketchIcon(
              SketchGlyph.arrowRight,
              size: 18,
              strokeWidth: 2.4,
            ),
            iconAlignment: IconAlignment.end,
            label: const Text('View recipe'),
          )
        else
          OutlinedButton.icon(
            onPressed: () => onOpen(heroTag),
            icon: const SketchIcon(
              SketchGlyph.arrowRight,
              size: 18,
              strokeWidth: 2.4,
            ),
            iconAlignment: IconAlignment.end,
            label: const Text('View recipe'),
          ),
      ],
    );

    return Pressable(
      onTap: () => onOpen(heroTag),
      semanticLabel: recipe.name,
      builder: (context, hovered, focused) => FocusRing(
        visible: focused,
        child: wide
            ? Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Expanded(flex: 3, child: photo(hovered)),
                  const SizedBox(width: Space.xxl),
                  Expanded(flex: 2, child: text),
                ],
              )
            : Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  photo(hovered),
                  const SizedBox(height: Space.md + 2),
                  text,
                ],
              ),
      ),
    );
  }
}

/// Horizontal list of recipe cards, aligned with the page content.
class _Carousel extends StatelessWidget {
  const _Carousel({
    required this.title,
    required this.heroSource,
    required this.recipes,
    required this.onOpen,
    this.action,
  });

  final String title;
  final String heroSource;
  final List<RecipeSummary> recipes;
  final void Function(RecipeSummary recipe, String heroTag) onOpen;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, c) {
        final side = _contentSide(c.maxWidth);
        final cardWidth = c.maxWidth >= Breakpoints.medium ? 260.0 : 176.0;
        final scale = MediaQuery.textScalerOf(context).scale(1);
        final height = cardWidth * 3 / 4 + (RecipeCard.textExtent - 20) * scale;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: EdgeInsets.symmetric(horizontal: side),
              child: SectionLabel(title, trailing: action),
            ),
            const SizedBox(height: Space.xs),
            SizedBox(
              height: height,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                scrollCacheExtent: kPreloadExtent,
                padding: EdgeInsets.symmetric(horizontal: side),
                itemCount: recipes.length,
                separatorBuilder: (_, _) => const SizedBox(width: Space.lg),
                itemBuilder: (context, i) {
                  final tag = recipeHeroTag(heroSource, recipes[i].id, i);
                  return SizedBox(
                    width: cardWidth,
                    child: RecipeCard(
                      recipe: recipes[i],
                      showMissing: false,
                      heroTag: tag,
                      onTap: () => onOpen(recipes[i], tag),
                    ),
                  );
                },
              ),
            ),
          ],
        );
      },
    );
  }
}

/// Category tiles with TheMealDB's illustrations.
class _Categories extends StatelessWidget {
  const _Categories({required this.categories, required this.onSelect});

  final List<String> categories;
  final ValueChanged<String> onSelect;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, c) {
        final side = _contentSide(c.maxWidth);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: EdgeInsets.symmetric(horizontal: side),
              child: const SectionLabel('Explore'),
            ),
            const SizedBox(height: Space.sm),
            SizedBox(
              height: 112,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                scrollCacheExtent: kPreloadExtent,
                padding: EdgeInsets.symmetric(horizontal: side),
                itemCount: categories.length,
                separatorBuilder: (_, _) => const SizedBox(width: Space.sm),
                itemBuilder: (context, i) => _CategoryTile(
                  name: categories[i],
                  onTap: () => onSelect(categories[i]),
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

class _CategoryTile extends StatelessWidget {
  const _CategoryTile({required this.name, required this.onTap});

  final String name;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final url =
        'https://www.themealdb.com/images/category/${name.toLowerCase()}.png';
    return Pressable(
      onTap: onTap,
      semanticLabel: name,
      builder: (context, hovered, focused) => FocusRing(
        visible: focused,
        child: SizedBox(
          width: 88,
          child: Column(
            children: [
              AnimatedContainer(
                duration: const Duration(milliseconds: 150),
                width: 72,
                height: 72,
                padding: const EdgeInsets.all(Space.sm),
                decoration: ShapeDecoration(
                  color: hovered
                      ? context.colors.placeholder
                      : Colors.transparent,
                  shape: SketchBorder.image(seed: name.length),
                ),
                child: Image(
                  image: ResizeImage(
                    CachedNetworkImageProvider(url),
                    width: 160,
                  ),
                  fit: BoxFit.contain,
                  excludeFromSemantics: true,
                  errorBuilder: (_, _, _) => Icon(
                    Icons.restaurant_outlined,
                    color: context.colors.muted,
                  ),
                ),
              ),
              const SizedBox(height: Space.sm),
              Text(
                name,
                style: context.type.label.copyWith(fontSize: 14),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PantryPrompt extends StatelessWidget {
  const _PantryPrompt({required this.onAdd});

  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: Space.section),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Start with your pantry', style: context.type.heading),
          const SizedBox(height: Space.xs),
          Text(
            'Add what you have and we’ll suggest what to cook.',
            style: context.type.meta,
          ),
          const SizedBox(height: Space.lg),
          FilledButton(onPressed: onAdd, child: const Text('Add ingredients')),
        ],
      ),
    );
  }
}

class _HomeSkeleton extends StatelessWidget {
  const _HomeSkeleton();

  @override
  Widget build(BuildContext context) {
    return const Padding(
      padding: EdgeInsets.only(top: Space.xxl),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AspectRatio(
            aspectRatio: 16 / 9,
            child: SkeletonBox(height: double.infinity, seed: 1),
          ),
          SizedBox(height: Space.lg),
          SkeletonBox(width: 220, height: 32, seed: 2),
          SizedBox(height: Space.md),
          SkeletonBox(width: 140, height: 14, seed: 3),
          SizedBox(height: Space.lg),
          SkeletonBox(width: 240, height: 40, seed: 4),
          SizedBox(height: Space.lg),
          SkeletonBox(width: 150, height: Sizes.control, seed: 5),
        ],
      ),
    );
  }
}

/// How good a recipe is as the featured pick: how close it is to cookable.
/// The match leads; using more of the pantry and being a full dish help (so
/// a two-item recipe at 50% doesn't beat a real meal at 50%), and every
/// ingredient still to buy counts against it (so a 14-ingredient recipe you
/// have four things for doesn't beat one you are two items short of).
@visibleForTesting
int pickScore(RecipeSummary r) =>
    r.matchPercentage +
    10 * math.min<int>(r.availableCount, 5) +
    (r.totalIngredients >= 5 ? 20 : 0) -
    6 * r.missingIngredients.length;

/// Left/right inset that lines full-bleed rows up with [SliverContentWidth].
double _contentSide(double width) {
  final gutter = Breakpoints.gutter(width);
  return ((width - Sizes.contentMax) / 2).clamp(gutter, double.infinity);
}
