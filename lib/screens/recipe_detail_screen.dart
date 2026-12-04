import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../data/recipe_api.dart';
import '../models/models.dart';
import '../state/app_state.dart';
import '../state/revision_watcher.dart';
import '../theme/app_theme.dart';
import '../widgets/common.dart';
import '../widgets/recipe_widgets.dart';
import '../widgets/haptics.dart';
import '../widgets/sketch.dart';

/// Full recipe: photo, have-vs-missing, ingredients, steps to tick off.
class RecipeDetailScreen extends StatefulWidget {
  const RecipeDetailScreen({
    super.key,
    required this.recipeId,
    this.preview,
    this.heroTag,
  });

  final int recipeId;

  /// Shown while the full recipe loads.
  final RecipeSummary? preview;

  /// Tag of the photo the user tapped; the photo flies into place.
  final Object? heroTag;

  static Future<void> open(
    BuildContext context,
    RecipeSummary recipe, {
    Object? heroTag,
  }) {
    return Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => RecipeDetailScreen(
          recipeId: recipe.id,
          preview: recipe,
          heroTag: heroTag,
        ),
      ),
    );
  }

  @override
  State<RecipeDetailScreen> createState() => _RecipeDetailScreenState();
}

class _RecipeDetailScreenState extends State<RecipeDetailScreen>
    with RevisionWatcher<RecipeDetailScreen> {
  RecipeDetail? _recipe;
  Object? _error;
  bool _refreshing = false;

  final Set<String> _adding = {};
  bool _addingAll = false;
  final Set<int> _doneSteps = {};

  /// True once the page has scrolled under the app bar; draws a line there.
  final _scrolled = ValueNotifier(false);

  /// Ignores responses from superseded loads.
  int _request = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _scrolled.dispose();
    super.dispose();
  }

  @override
  void onPantryChanged() => _load(quiet: true);

  Future<void> _load({bool quiet = false}) async {
    final request = ++_request;
    setState(() {
      _refreshing = quiet && _recipe != null;
      _error = null;
    });
    try {
      final recipe = await AppScope.read(context).api
          .getRecipe(widget.recipeId);
      if (!mounted || request != _request) return;
      setState(() {
        _recipe = recipe;
        _refreshing = false;
        _adding.clear();
      });
    } catch (e) {
      if (!mounted || request != _request) return;
      setState(() {
        _error = e;
        _refreshing = false;
        _adding.clear();
      });
      if (_recipe != null) {
        showMessage(
          context,
          "Couldn't refresh: ${errorMessage(e)}",
          isError: true,
        );
      }
    }
  }

  /// Adds names to the pantry; already-present ones count as success.
  Future<int> _addToPantry(Iterable<String> names) async {
    final api = AppScope.read(context).api;
    var added = 0;
    Object? failure;
    for (final name in names) {
      try {
        await api.addIngredient(name);
        added++;
      } on ApiException catch (e) {
        if (e.isConflict) {
          added++;
        } else {
          failure ??= e;
        }
      } catch (e) {
        failure ??= e;
      }
    }
    if (!mounted) return added;
    if (added > 0) AppScope.read(context).pantryChanged();
    if (failure != null) {
      showMessage(context, errorMessage(failure), isError: true);
    }
    return added;
  }

  Future<void> _addOne(String name) async {
    Haptics.selection();
    setState(() => _adding.add(name));
    final added = await _addToPantry([name]);
    if (!mounted) return;
    if (added == 0) setState(() => _adding.remove(name));
    if (added > 0) {
      showMessage(context, 'Added ${_capitalize(name)} to your pantry');
    }
  }

  /// Opens the missing-ingredients sheet and adds what the user ticks.
  Future<void> _checkMissing() async {
    final recipe = _recipe;
    if (recipe == null || recipe.missingIngredients.isEmpty) return;
    final selected = await MissingSheet.show(context, recipe);
    if (selected == null || selected.isEmpty || !mounted) return;
    setState(() => _addingAll = true);
    final added = await _addToPantry(selected);
    if (!mounted) return;
    setState(() => _addingAll = false);
    if (added > 0) {
      showMessage(
        context,
        'Added $added ${added == 1 ? 'ingredient' : 'ingredients'} to your pantry',
      );
    }
  }

  Future<void> _openLink(String url) async {
    final uri = Uri.tryParse(url);
    var ok = false;
    if (uri != null) {
      try {
        ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
      } catch (_) {
        ok = false;
      }
    }
    if (!ok && mounted) {
      showMessage(context, "Couldn't open the link", isError: true);
    }
  }

  void _toggleStep(int index) {
    Haptics.selection();
    setState(() {
      if (!_doneSteps.remove(index)) _doneSteps.add(index);
    });
  }

  @override
  Widget build(BuildContext context) {
    final recipe = _recipe;
    final preview = widget.preview;
    final saved = AppScope.of(context).isSaved(
      widget.recipeId,
      fallback: recipe?.isSaved ?? preview?.isSaved ?? false,
    );

    return AppPage(
      appBar: AppBar(
        leading: const BackButton(),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(2),
          child: _refreshing
              ? const LinearProgressIndicator(minHeight: 2)
              : ValueListenableBuilder(
                  valueListenable: _scrolled,
                  builder: (context, scrolled, _) => AnimatedOpacity(
                    opacity: scrolled ? 1 : 0,
                    duration: Motion.of(context, Motion.fast),
                    child: SketchDivider(
                      seed: 23,
                      extent: 2,
                      color: context.colors.ink,
                      thickness: 1.4,
                    ),
                  ),
                ),
        ),
        actions: [
          if (recipe != null || preview != null)
            Padding(
              padding: const EdgeInsets.only(right: Space.sm),
              child: TextButton.icon(
                key: const Key('detail-save'),
                onPressed: () =>
                    SaveButton.toggle(context, widget.recipeId, saved),
                icon: SwapIcon(
                  child: SketchIcon(
                    SketchGlyph.bookmark,
                    key: ValueKey(saved),
                    size: Sizes.icon,
                    strokeWidth: 2,
                    color: saved ? context.colors.accent : context.colors.ink,
                    fill: saved ? context.colors.accent : null,
                  ),
                ),
                label: Text(saved ? 'Saved' : 'Save'),
              ),
            ),
        ],
      ),
      body: _body(recipe, preview),
    );
  }

  Widget _body(RecipeDetail? recipe, RecipeSummary? preview) {
    if (recipe == null && _error != null) {
      return ErrorState(
        title: "Couldn't load this recipe",
        message: errorMessage(_error!),
        onRetry: _load,
      );
    }

    return LayoutBuilder(
      builder: (context, c) {
        final wide = c.maxWidth >= Breakpoints.expanded;

        final image = RecipeImage(
          // The preview's URL first, so the photo that flew in stays put.
          url: preview?.imageUrl ?? recipe?.imageUrl,
          semanticLabel: recipe?.name ?? preview?.name,
          heroTag: widget.heroTag,
        );
        final title = _TitleBlock(
          name: recipe?.name ?? preview?.name ?? '',
          meta: recipeMeta(
            recipe?.area ?? preview?.area,
            recipe?.category ?? preview?.category,
          ),
          tags: recipe?.tags ?? const [],
        );
        final summary = recipe == null
            ? const _SummarySkeleton()
            : FadeIn(
                child: _HaveSummary(
                  recipe: recipe,
                  adding: _addingAll,
                  onCheckMissing: _checkMissing,
                ),
              );
        final links = recipe == null ? null : _links(recipe);
        final ingredients = recipe == null
            ? const _ListSkeleton(rows: 6)
            : FadeIn(
                child: _Ingredients(
                  recipe: recipe,
                  adding: _addingAll
                      ? recipe.missingIngredients.toSet()
                      : _adding,
                  onAdd: _addOne,
                ),
              );
        final steps = recipe == null
            ? const _ListSkeleton(rows: 4, tall: true)
            : FadeIn(
                child: _Steps(
                  steps: recipe.steps,
                  done: _doneSteps,
                  onToggle: _toggleStep,
                  onReset: () => setState(_doneSteps.clear),
                  sourceUrl: recipe.sourceUrl,
                  onOpenSource: _openLink,
                ),
              );

        final Widget content;
        if (wide) {
          content = Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(flex: 6, child: image),
                  const SizedBox(width: Space.section),
                  Expanded(
                    flex: 5,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const SizedBox(height: Space.sm),
                        title,
                        const SizedBox(height: Space.xxl),
                        summary,
                        if (links != null) ...[
                          const SizedBox(height: Space.xl),
                          links,
                        ],
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: Space.page),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(width: 360, child: ingredients),
                  const SizedBox(width: Space.page),
                  Expanded(
                    child: Align(
                      alignment: Alignment.topLeft,
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(
                          maxWidth: Sizes.readingMax,
                        ),
                        child: steps,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          );
        } else {
          content = Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              image,
              const SizedBox(height: Space.xl),
              title,
              const SizedBox(height: Space.xl),
              summary,
              if (links != null) ...[const SizedBox(height: Space.lg), links],
              const SizedBox(height: Space.section),
              ingredients,
              const SizedBox(height: Space.section),
              steps,
            ],
          );
        }

        return NotificationListener<ScrollNotification>(
          onNotification: (n) {
            if (n.depth == 0 && n.metrics.axis == Axis.vertical) {
              _scrolled.value = n.metrics.pixels > 4;
            }
            return false;
          },
          child: SingleChildScrollView(
            padding: const EdgeInsets.only(top: Space.sm, bottom: Space.page),
            child: ContentWidth(
              maxWidth: wide ? Sizes.contentMax : Sizes.readingMax,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  OfflineNote(offline: AppScope.of(context).offline),
                  content,
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget? _links(RecipeDetail recipe) {
    final video = recipe.youtubeUrl;
    final source = recipe.sourceUrl;
    if (video == null && source == null) return null;
    return Wrap(
      spacing: Space.sm,
      runSpacing: Space.sm,
      children: [
        if (video != null)
          OutlinedButton.icon(
            onPressed: () => _openLink(video),
            icon: const Icon(Icons.play_circle_outline, size: Sizes.icon),
            label: const Text('Watch video'),
          ),
        if (source != null)
          OutlinedButton.icon(
            onPressed: () => _openLink(source),
            icon: const Icon(Icons.open_in_new, size: Sizes.icon),
            label: const Text('Original recipe'),
          ),
      ],
    );
  }
}

String _capitalize(String s) =>
    s.isEmpty ? s : s[0].toUpperCase() + s.substring(1);

class _TitleBlock extends StatelessWidget {
  const _TitleBlock({required this.name, this.meta, this.tags = const []});

  final String name;
  final String? meta;
  final List<String> tags;

  @override
  Widget build(BuildContext context) {
    final line = [?meta, ...tags].join('  ·  ');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Semantics(header: true, child: Text(name, style: context.type.name)),
        if (line.isNotEmpty) ...[
          const SizedBox(height: Space.xs),
          Text(line, style: context.type.meta),
        ],
      ],
    );
  }
}

/// "You have 7 of 9 ingredients" with a slim bar and the add-missing action.
class _HaveSummary extends StatelessWidget {
  const _HaveSummary({
    required this.recipe,
    required this.adding,
    required this.onCheckMissing,
  });

  final RecipeDetail recipe;
  final bool adding;
  final VoidCallback onCheckMissing;

  @override
  Widget build(BuildContext context) {
    final total = recipe.totalIngredients;
    if (total == 0) return const SizedBox.shrink();
    final missing = recipe.missingIngredients;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Semantics(
              label: 'Pantry match',
              value: '${recipe.matchPercentage}%',
              excludeSemantics: true,
              child: CircledMatch(percent: recipe.matchPercentage),
            ),
            const SizedBox(width: Space.md),
            Expanded(
              child: Text(
                recipe.hasEverything
                    ? 'You have everything'
                    : 'You have ${recipe.availableCount} of $total ingredients',
                style: context.type.body.copyWith(fontWeight: FontWeight.w600),
              ),
            ),
          ],
        ),
        if (missing.isNotEmpty) ...[
          const SizedBox(height: Space.sm),
          Text(
            missingText(missing, show: 3),
            style: context.type.meta,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
          const SizedBox(height: Space.lg),
          FilledButton.icon(
            key: const Key('check-missing'),
            onPressed: adding ? null : onCheckMissing,
            icon: adding
                ? InlineSpinner(color: context.colors.muted)
                : const Icon(Icons.checklist, size: Sizes.icon),
            label: Text('Check missing (${missing.length})'),
          ),
        ],
      ],
    );
  }
}

class _Ingredients extends StatelessWidget {
  const _Ingredients({
    required this.recipe,
    required this.adding,
    required this.onAdd,
  });

  final RecipeDetail recipe;
  final Set<String> adding;
  final ValueChanged<String> onAdd;

  @override
  Widget build(BuildContext context) {
    final items = recipe.ingredients;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SectionLabel(
          'Ingredients',
          trailing: Text('${items.length}', style: context.type.meta),
        ),
        if (items.isEmpty)
          Padding(
            padding: EdgeInsets.symmetric(vertical: Space.md),
            child: Text('No ingredients listed.', style: context.type.meta),
          ),
        for (final item in items)
          _IngredientRow(
            item: item,
            adding: adding.contains(item.name),
            onAdd: () => onAdd(item.name),
          ),
      ],
    );
  }
}

class _IngredientRow extends StatelessWidget {
  const _IngredientRow({
    required this.item,
    required this.adding,
    required this.onAdd,
  });

  final RecipeIngredient item;
  final bool adding;
  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) {
    final name = _capitalize(item.name);
    final state = item.inPantry
        ? 'In pantry'
        : item.staple
        ? 'Staple'
        : 'Missing';

    Widget trailing;
    if (item.inPantry) {
      trailing = const SizedBox(width: Sizes.control);
    } else if (item.staple) {
      trailing = ConstrainedBox(
        constraints: const BoxConstraints(minWidth: Sizes.control),
        child: Text(
          'staple',
          style: context.type.small,
          textAlign: TextAlign.center,
        ),
      );
    } else if (adding) {
      trailing = const SizedBox(
        width: Sizes.control,
        child: Center(child: InlineSpinner()),
      );
    } else {
      trailing = IconButton(
        tooltip: 'Add $name to pantry',
        onPressed: onAdd,
        icon: const SketchIcon(SketchGlyph.plus),
      );
    }

    return MergeSemantics(
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 52),
        child: Row(
          children: [
            Semantics(
              label: state,
              child: Opacity(
                opacity: item.staple && !item.inPantry ? 0.55 : 1,
                child: SketchCheckbox(
                  checked: item.inPantry,
                  size: 22,
                  seed: name.length,
                ),
              ),
            ),
            const SizedBox(width: Space.md),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: Space.sm),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(name, style: context.type.body.copyWith(height: 1.35)),
                    if (item.measure != null)
                      Text(item.measure!, style: context.type.meta),
                  ],
                ),
              ),
            ),
            trailing,
          ],
        ),
      ),
    );
  }
}

class _Steps extends StatelessWidget {
  const _Steps({
    required this.steps,
    required this.done,
    required this.onToggle,
    required this.onReset,
    required this.onOpenSource,
    this.sourceUrl,
  });

  final List<String> steps;
  final Set<int> done;
  final ValueChanged<int> onToggle;
  final VoidCallback onReset;
  final String? sourceUrl;
  final ValueChanged<String> onOpenSource;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SectionLabel(
          'Steps',
          trailing: done.isEmpty
              ? Text('${steps.length}', style: context.type.meta)
              : Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      '${done.length} of ${steps.length} done',
                      style: context.type.meta,
                    ),
                    const SizedBox(width: Space.xs),
                    TextButton(onPressed: onReset, child: const Text('Reset')),
                  ],
                ),
        ),
        if (steps.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: Space.md),
            child: Row(
              children: [
                Text('No steps listed.', style: context.type.meta),
                if (sourceUrl != null)
                  TextButton(
                    onPressed: () => onOpenSource(sourceUrl!),
                    child: const Text('See original recipe'),
                  ),
              ],
            ),
          ),
        for (var i = 0; i < steps.length; i++)
          _StepRow(
            index: i,
            text: steps[i],
            done: done.contains(i),
            onTap: () => onToggle(i),
          ),
      ],
    );
  }
}

class _StepRow extends StatelessWidget {
  const _StepRow({
    required this.index,
    required this.text,
    required this.done,
    required this.onTap,
  });

  final int index;
  final String text;
  final bool done;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      checked: done,
      child: Pressable(
        onTap: onTap,
        semanticLabel: 'Step ${index + 1}',
        builder: (context, hovered, focused) => FocusRing(
          visible: focused,
          seed: index,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: Space.md),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SketchCheckbox(
                  checked: done,
                  size: 30,
                  seed: index,
                  highlighted: hovered,
                  child: Text(
                    '${index + 1}',
                    style: AppType.note.copyWith(
                      fontWeight: FontWeight.w700,
                      color: context.colors.ink,
                      height: 1,
                    ),
                  ),
                ),
                const SizedBox(width: Space.lg),
                Expanded(
                  child: AnimatedDefaultTextStyle(
                    duration: const Duration(milliseconds: 150),
                    style: context.type.body.copyWith(
                      color: done ? context.colors.muted : context.colors.ink,
                    ),
                    child: Text(text),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _SummarySkeleton extends StatelessWidget {
  const _SummarySkeleton();

  @override
  Widget build(BuildContext context) {
    return const Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SkeletonBox(width: 260, height: 40, seed: 1),
        SizedBox(height: Space.md),
        SkeletonBox(width: 180, height: 14, seed: 2),
        SizedBox(height: Space.lg),
        SkeletonBox(width: 200, height: Sizes.control, seed: 3),
      ],
    );
  }
}

class _ListSkeleton extends StatelessWidget {
  const _ListSkeleton({required this.rows, this.tall = false});

  final int rows;
  final bool tall;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SkeletonBox(width: 120, height: 24),
        const SizedBox(height: Space.lg),
        for (var i = 0; i < rows; i++)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: Space.sm),
            child: SkeletonBox(
              height: tall ? 48 : 20,
              seed: i + (tall ? 9 : 0),
            ),
          ),
      ],
    );
  }
}

/// Bottom sheet listing what's missing. The user ticks what they already
/// have (or just bought) and adds it to the pantry in one go.
class MissingSheet extends StatefulWidget {
  const MissingSheet({super.key, required this.recipe});

  final RecipeDetail recipe;

  /// Returns the ingredient names to add, or null if dismissed.
  static Future<List<String>?> show(BuildContext context, RecipeDetail recipe) {
    return showModalBottomSheet<List<String>>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      backgroundColor: context.colors.background,
      elevation: 0,
      constraints: const BoxConstraints(maxWidth: 560),
      builder: (_) => MissingSheet(recipe: recipe),
    );
  }

  @override
  State<MissingSheet> createState() => _MissingSheetState();
}

class _MissingSheetState extends State<MissingSheet> {
  final Set<String> _selected = {};

  List<String> get _missing => widget.recipe.missingIngredients;

  String? _measure(String name) {
    for (final i in widget.recipe.ingredients) {
      if (i.name.toLowerCase() == name.toLowerCase()) {
        final m = i.measure?.trim();
        return m == null || m.isEmpty ? null : m;
      }
    }
    return null;
  }

  void _toggle(String name) {
    Haptics.selection();
    setState(() {
      if (!_selected.remove(name)) _selected.add(name);
    });
  }

  @override
  Widget build(BuildContext context) {
    final allSelected = _selected.length == _missing.length;
    final count = _selected.length;
    final maxHeight = MediaQuery.sizeOf(context).height * 0.8;

    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: maxHeight),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(Space.xl, 0, Space.md, Space.xs),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Semantics(
                        header: true,
                        child: Text(
                          '${_missing.length} missing',
                          style: context.type.heading,
                        ),
                      ),
                      const SizedBox(height: Space.xs),
                      Text(
                        'Add them all, or tick just the ones you have.',
                        style: context.type.meta,
                      ),
                    ],
                  ),
                ),
                TextButton(
                  key: const Key('missing-select-all'),
                  onPressed: () => setState(() {
                    Haptics.selection();
                    allSelected
                        ? _selected.clear()
                        : _selected.addAll(_missing);
                  }),
                  child: Text(allSelected ? 'Clear' : 'Select all'),
                ),
              ],
            ),
          ),
          const SizedBox(height: Space.sm),
          Flexible(
            child: ListView.builder(
              shrinkWrap: true,
              padding: const EdgeInsets.symmetric(horizontal: Space.sm),
              itemCount: _missing.length,
              itemBuilder: (context, i) {
                final name = _missing[i];
                final measure = _measure(name);
                final checked = _selected.contains(name);
                return Semantics(
                  checked: checked,
                  child: ListTile(
                    key: Key('missing-$name'),
                    onTap: () => _toggle(name),
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: Space.md,
                    ),
                    shape: SketchBorder.control(seed: i),
                    leading: SketchCheckbox(checked: checked, seed: i),
                    minLeadingWidth: 24,
                    title: Text(_capitalize(name), style: context.type.body),
                    subtitle: measure == null
                        ? null
                        : Text(measure, style: context.type.meta),
                  ),
                );
              },
            ),
          ),
          const SketchDivider(seed: 31),
          Padding(
            padding: const EdgeInsets.fromLTRB(
              Space.xl,
              Space.md,
              Space.xl,
              Space.lg,
            ),
            child: FilledButton(
              key: const Key('missing-add'),
              // Nothing ticked: add everything. Otherwise: add the ticked ones.
              onPressed: () => Navigator.pop(
                context,
                count == 0 ? List<String>.of(_missing) : _selected.toList(),
              ),
              child: Text(
                count == 0
                    ? 'Add all ${_missing.length} to pantry'
                    : 'Add $count to pantry',
              ),
            ),
          ),
        ],
      ),
    );
  }
}
