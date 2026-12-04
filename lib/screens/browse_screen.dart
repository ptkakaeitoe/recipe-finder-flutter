import 'dart:async';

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

/// Search and filter the full catalogue, loading more as you scroll.
class BrowseScreen extends StatefulWidget {
  const BrowseScreen({super.key, this.pageSize = 30});

  final int pageSize;

  @override
  State<BrowseScreen> createState() => _BrowseScreenState();
}

class _BrowseScreenState extends State<BrowseScreen>
    with RevisionWatcher<BrowseScreen> {
  final _search = TextEditingController();
  final _scroll = ScrollController();
  final _searchFocus = FocusNode();
  Timer? _debounce;

  List<String> _categories = const [];
  String? _category;

  final List<RecipeSummary> _items = [];
  int _total = 0;
  bool _loading = true;
  bool _loadingMore = false;
  Object? _error;
  Object? _moreError;

  /// Ignores responses from superseded requests.
  int _request = 0;

  bool get _hasMore => _items.length < _total;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_onScroll);
    _loadCategories();
    _reload();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _search.dispose();
    _searchFocus.dispose();
    _scroll.dispose();
    super.dispose();
  }

  @override
  AppTab get watchedTab => AppTab.browse;

  @override
  void onTabReselected() => scrollToTop(_scroll);

  @override
  void onPantryChanged() => _reload(quiet: true);

  @override
  void onBrowseRequested() {
    final state = AppScope.read(context);
    _debounce?.cancel();
    _search.clear();
    setState(() => _category = state.browseCategory);
    _reload();
    if (_scroll.hasClients) _scroll.jumpTo(0);
    if (state.browseFocusSearch) {
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => _searchFocus.requestFocus(),
      );
    }
  }

  Future<void> _loadCategories() async {
    try {
      final categories = await AppScope.read(context).api.getCategories();
      if (mounted) setState(() => _categories = categories);
    } catch (_) {
      // Filters are optional; search still works without them.
    }
  }

  Future<void> _reload({bool quiet = false}) async {
    final api = AppScope.read(context).api;
    final request = ++_request;
    setState(() {
      _loading = !quiet || _items.isEmpty;
      _error = null;
      _moreError = null;
    });
    try {
      final page = await api.getRecipes(
        search: _search.text,
        category: _category,
        limit: quiet
            ? _items.length.clamp(widget.pageSize, 200)
            : widget.pageSize,
      );
      if (!mounted || request != _request) return;
      setState(() {
        _items
          ..clear()
          ..addAll(page.items);
        _total = page.total;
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

  Future<void> _loadMore() async {
    if (_loadingMore || _loading || !_hasMore) return;
    final api = AppScope.read(context).api;
    final request = _request;
    setState(() {
      _loadingMore = true;
      _moreError = null;
    });
    try {
      final page = await api.getRecipes(
        search: _search.text,
        category: _category,
        limit: widget.pageSize,
        offset: _items.length,
      );
      if (!mounted || request != _request) return;
      setState(() {
        _items.addAll(page.items);
        _total = page.items.isEmpty ? _items.length : page.total;
        _loadingMore = false;
      });
    } catch (e) {
      if (!mounted || request != _request) return;
      setState(() {
        _moreError = e;
        _loadingMore = false;
      });
    }
  }

  void _onScroll() {
    if (_moreError != null) return;
    final p = _scroll.position;
    if (p.pixels >= p.maxScrollExtent - 600) _loadMore();
  }

  void _onSearchChanged(String _) {
    setState(() {}); // Updates the clear button.
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 350), _reload);
  }

  void _clearSearch() {
    _debounce?.cancel();
    _search.clear();
    _reload();
  }

  void _selectCategory(String? category) {
    if (category == _category) return;
    setState(() => _category = category);
    _reload();
  }

  Widget _filters() {
    final wide = Breakpoints.isExpanded(context);
    final chips = [
      ChoiceChip(
        label: const Text('All'),
        selected: _category == null,
        onSelected: (_) => _selectCategory(null),
      ),
      for (final c in _categories)
        ChoiceChip(
          label: Text(c),
          selected: _category == c,
          onSelected: (_) => _selectCategory(c),
        ),
    ];
    if (wide) {
      return Wrap(spacing: Space.sm, runSpacing: Space.sm, children: chips);
    }
    return SizedBox(
      height: Sizes.control,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: chips.length,
        separatorBuilder: (_, _) => const SizedBox(width: Space.sm),
        itemBuilder: (_, i) => Center(child: chips[i]),
      ),
    );
  }

  Widget _searchField() {
    return TextField(
      controller: _search,
      focusNode: _searchFocus,
      onChanged: _onSearchChanged,
      onSubmitted: (_) {
        _debounce?.cancel();
        _reload();
      },
      textInputAction: TextInputAction.search,
      style: context.type.body,
      decoration: InputDecoration(
        hintText: 'Search recipes or ingredients',
        prefixIcon: const Padding(
          padding: EdgeInsets.only(left: Space.lg, right: 10),
          child: SketchIcon(SketchGlyph.search, size: Sizes.icon),
        ),
        prefixIconConstraints: const BoxConstraints(minWidth: 46),
        suffixIcon: _search.text.isEmpty
            ? null
            : IconButton(
                tooltip: 'Clear search',
                icon: const Icon(Icons.close, size: Sizes.icon),
                onPressed: _clearSearch,
              ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final wide = Breakpoints.isExpanded(context);
    final count = !_loading && _error == null
        ? '$_total ${_total == 1 ? 'recipe' : 'recipes'}'
        : null;

    final slivers = <Widget>[
      SliverContentWidth(
        sliver: SliverToBoxAdapter(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ScreenHeader(
                title: 'Browse',
                trailing: wide
                    ? SizedBox(width: 360, child: _searchField())
                    : null,
              ),
              if (!wide) ...[_searchField(), const SizedBox(height: Space.md)],
              _filters(),
              const SizedBox(height: Space.lg),
              SizedBox(
                height: 20,
                child: count == null
                    ? null
                    : Text(count, style: context.type.meta),
              ),
              const SizedBox(height: Space.sm),
            ],
          ),
        ),
      ),
    ];

    if (_loading) {
      slivers.add(const SliverContentWidth(sliver: RecipeGridSkeleton()));
    } else if (_error != null) {
      slivers.add(
        SliverFillRemaining(
          hasScrollBody: false,
          child: ErrorState(
            title: "Couldn't load recipes",
            message: errorMessage(_error!),
            onRetry: _reload,
          ),
        ),
      );
    } else if (_items.isEmpty) {
      final query = _search.text.trim();
      slivers.add(
        SliverFillRemaining(
          hasScrollBody: false,
          child: EmptyState(
            icon: SketchGlyph.search,
            title: query.isEmpty
                ? 'No recipes here yet'
                : 'No results for “$query”',
            action: query.isEmpty && _category == null
                ? null
                : OutlinedButton(
                    onPressed: () {
                      _debounce?.cancel();
                      _search.clear();
                      setState(() => _category = null);
                      _reload();
                    },
                    child: const Text('Clear filters'),
                  ),
          ),
        ),
      );
    } else {
      slivers
        ..add(
          SliverFadeIn(
            key: const ValueKey('browse-results'),
            sliver: SliverContentWidth(
              sliver: RecipeGrid(
                recipes: _items,
                showMissing: false,
                heroSource: 'browse',
                onOpen: (r, tag) =>
                    RecipeDetailScreen.open(context, r, heroTag: tag),
              ),
            ),
          ),
        )
        ..add(SliverToBoxAdapter(child: _footer()));
    }

    return RefreshIndicator(
      onRefresh: () => _reload(quiet: true),
      child: Scrollbar(
        controller: _scroll,
        child: CustomScrollView(
          scrollCacheExtent: kPreloadExtent,
          controller: _scroll,
          physics: const AlwaysScrollableScrollPhysics(),
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          slivers: slivers,
        ),
      ),
    );
  }

  Widget _footer() {
    Widget? child;
    if (_loadingMore) {
      child = const InlineSpinner();
    } else if (_moreError != null) {
      child = Column(
        children: [
          Text("Couldn't load more recipes", style: context.type.meta),
          const SizedBox(height: Space.sm),
          OutlinedButton(onPressed: _loadMore, child: const Text('Try again')),
        ],
      );
    } else if (_hasMore) {
      child = OutlinedButton(
        onPressed: _loadMore,
        child: const Text('Load more'),
      );
    }
    return Padding(
      padding: const EdgeInsets.only(top: Space.section, bottom: Space.page),
      child: Center(child: child),
    );
  }
}
