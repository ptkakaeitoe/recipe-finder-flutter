import 'package:flutter/material.dart';

import '../data/recipe_api.dart';
import '../models/models.dart';
import '../state/app_state.dart';
import '../state/revision_watcher.dart';
import '../theme/app_theme.dart';
import '../widgets/common.dart';
import '../widgets/recipe_widgets.dart';
import '../widgets/sketch.dart';
import 'recipe_detail_screen.dart';

class SavedScreen extends StatefulWidget {
  const SavedScreen({super.key});

  @override
  State<SavedScreen> createState() => _SavedScreenState();
}

class _SavedScreenState extends State<SavedScreen>
    with RevisionWatcher<SavedScreen> {
  List<RecipeSummary>? _recipes;
  Object? _error;
  bool _loading = true;
  final _scroll = ScrollController();

  /// Ignores responses from superseded loads.
  int _request = 0;

  @override
  AppTab get watchedTab => AppTab.saved;

  @override
  void onTabReselected() => scrollToTop(_scroll);

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void onSavedChanged() => _load(quiet: true);

  @override
  void onPantryChanged() => _load(quiet: true);

  Future<void> _load({bool quiet = false}) async {
    final request = ++_request;
    setState(() {
      _loading = !quiet || _recipes == null;
      _error = null;
    });
    try {
      final recipes = await AppScope.read(context).api.getSaved();
      if (!mounted || request != _request) return;
      setState(() {
        _recipes = recipes;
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

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    // Hide recipes unsaved elsewhere straight away, before the reload lands.
    final recipes = _recipes
        ?.where((r) => state.isSaved(r.id, fallback: true))
        .toList();

    final slivers = <Widget>[
      SliverContentWidth(
        sliver: SliverToBoxAdapter(
          child: ScreenHeader(
            title: 'Saved',
            summary: recipes != null && recipes.isNotEmpty
                ? '${recipes.length} ${recipes.length == 1 ? 'recipe' : 'recipes'}'
                : null,
          ),
        ),
      ),
    ];

    if (_loading && recipes == null) {
      slivers.add(
        const SliverContentWidth(sliver: RecipeGridSkeleton(count: 3)),
      );
    } else if (_error != null && recipes == null) {
      slivers.add(
        SliverFillRemaining(
          hasScrollBody: false,
          child: ErrorState(
            title: "Couldn't load saved recipes",
            message: errorMessage(_error!),
            onRetry: _load,
          ),
        ),
      );
    } else if (recipes == null || recipes.isEmpty) {
      slivers.add(
        SliverFillRemaining(
          hasScrollBody: false,
          child: EmptyState(
            icon: SketchGlyph.bookmark,
            title: 'Nothing saved yet',
            message: 'Tap the bookmark on a recipe to keep it here.',
            action: FilledButton(
              onPressed: () => state.goTo(AppTab.browse),
              child: const Text('Browse recipes'),
            ),
          ),
        ),
      );
    } else {
      slivers
        ..add(
          SliverFadeIn(
            key: const ValueKey('saved-results'),
            sliver: SliverContentWidth(
              sliver: RecipeGrid(
                recipes: recipes,
                heroSource: 'saved',
                onOpen: (r, tag) =>
                    RecipeDetailScreen.open(context, r, heroTag: tag),
              ),
            ),
          ),
        )
        ..add(const SliverToBoxAdapter(child: SizedBox(height: Space.page)));
    }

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
}
