import 'package:flutter/material.dart';

import '../data/recipe_api.dart';
import '../models/models.dart';
import '../state/app_state.dart';
import '../state/revision_watcher.dart';
import '../theme/app_theme.dart';
import '../widgets/common.dart';
import '../widgets/haptics.dart';
import '../widgets/sketch.dart';

/// Add, rename and remove the ingredients you have at home.
class PantryScreen extends StatefulWidget {
  const PantryScreen({super.key});

  @override
  State<PantryScreen> createState() => _PantryScreenState();
}

class _PantryScreenState extends State<PantryScreen>
    with RevisionWatcher<PantryScreen> {
  final _input = TextEditingController();
  final _inputFocus = FocusNode();
  final _scroll = ScrollController();

  /// Ignores responses from superseded loads.
  int _request = 0;

  @override
  AppTab get watchedTab => AppTab.pantry;

  @override
  void onTabReselected() => scrollToTop(_scroll);

  List<Ingredient>? _items;
  Object? _error;
  bool _loading = true;
  bool _adding = false;
  final Set<int> _busy = {};

  /// Set while this screen is the one changing the pantry, so its own
  /// change notification doesn't trigger a second reload.
  bool _selfChange = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _input.dispose();
    _inputFocus.dispose();
    _scroll.dispose();
    super.dispose();
  }

  @override
  void onPantryChanged() {
    if (_selfChange) {
      _selfChange = false;
      return;
    }
    _load(quiet: true);
  }

  RecipeApi get _api => AppScope.read(context).api;

  void _notifyChanged() {
    _selfChange = true;
    AppScope.read(context).pantryChanged();
  }

  Future<void> _load({bool quiet = false}) async {
    final request = ++_request;
    setState(() {
      _loading = !quiet || _items == null;
      _error = null;
    });
    try {
      final items = await _api.getIngredients();
      if (!mounted || request != _request) return;
      setState(() {
        _items = _sorted(items);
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

  static List<Ingredient> _sorted(Iterable<Ingredient> items) =>
      items.toList()
        ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));

  /// Common ingredients offered as one-tap chips.
  static const _suggestions = [
    'Onion',
    'Tomato',
    'Potato',
    'Carrot',
    'Butter',
    'Milk',
    'Cheese',
    'Flour',
    'Olive Oil',
    'Lemon',
    'Ginger',
    'Soy Sauce',
    'Pasta',
    'Sugar',
    'Bread',
    'Beef',
    'Spinach',
    'Mushrooms',
  ];

  /// "rice" is listed as "Rice", like the suggestions.
  static String _capitalized(String s) =>
      s[0].toUpperCase() + s.substring(1);

  static String _key(String s) {
    final k = s.trim().toLowerCase();
    return k.endsWith('s') ? k.substring(0, k.length - 1) : k;
  }

  List<String> _quickAdd() {
    final have = {for (final i in _items ?? const <Ingredient>[]) _key(i.name)};
    return _suggestions.where((s) => !have.contains(_key(s))).take(10).toList();
  }

  /// Adds one or more comma-separated ingredients from the input.
  Future<void> _add() {
    // "Eggs, eggs" is one ingredient: the first spelling wins.
    final seen = <String>{};
    final names = [
      for (final part in _input.text.split(','))
        if (part.trim().isNotEmpty && seen.add(part.trim().toLowerCase()))
          _capitalized(part.trim()),
    ];
    // Nothing typed: point at the field instead of doing nothing.
    if (names.isEmpty) _inputFocus.requestFocus();
    return _addNames(names);
  }

  Future<void> _addNames(List<String> names, {bool fromInput = true}) async {
    if (names.isEmpty || _adding) return;

    Haptics.selection();
    setState(() => _adding = true);
    final added = <Ingredient>[];
    final failed = <String>[];
    String? firstError;
    for (final name in names) {
      try {
        added.add(await _api.addIngredient(name));
      } catch (e) {
        failed.add(name);
        firstError ??= errorMessage(e);
      }
    }
    if (!mounted) return;

    setState(() {
      _adding = false;
      _items = _sorted([...?_items, ...added]);
    });
    if (fromInput) {
      _input.text = failed.join(', ');
      _inputFocus.requestFocus();
    }
    if (added.isNotEmpty) _notifyChanged();

    if (failed.isNotEmpty) {
      // Say what did go in, so a partial success doesn't read as a failure.
      showMessage(
        context,
        added.isEmpty
            ? firstError!
            : 'Added ${added.length}, ${failed.length} not added. $firstError',
        isError: true,
      );
    } else {
      showMessage(
        context,
        added.length == 1
            ? 'Added ${added.first.name}'
            : 'Added ${added.length} ingredients',
      );
    }
  }

  Future<void> _rename(Ingredient item) async {
    final name = await showDialog<String>(
      context: context,
      builder: (_) => _RenameDialog(initial: item.name),
    );
    if (!mounted || name == null || name == item.name) return;

    setState(() => _busy.add(item.id));
    try {
      await _api.updateIngredient(item.id, name);
      if (!mounted) return;
      setState(() {
        _items = _sorted([
          for (final i in _items ?? const <Ingredient>[])
            i.id == item.id ? Ingredient(id: i.id, name: name) : i,
        ]);
      });
      _notifyChanged();
      showMessage(context, 'Renamed to $name');
    } catch (e) {
      if (mounted) showMessage(context, errorMessage(e), isError: true);
    } finally {
      if (mounted) setState(() => _busy.remove(item.id));
    }
  }

  Future<void> _delete(Ingredient item) async {
    setState(() => _busy.add(item.id));
    try {
      await _api.deleteIngredient(item.id);
      if (!mounted) return;
      setState(() {
        _items = _items?.where((i) => i.id != item.id).toList();
      });
      _notifyChanged();
      showMessage(
        context,
        'Removed ${item.name}',
        actionLabel: 'Undo',
        onAction: () => _restore(item.name),
      );
    } catch (e) {
      if (mounted) showMessage(context, errorMessage(e), isError: true);
    } finally {
      if (mounted) setState(() => _busy.remove(item.id));
    }
  }

  bool _clearing = false;

  /// Removes every pantry item after a confirmation, with Undo.
  Future<void> _clearAll() async {
    final items = _items ?? const <Ingredient>[];
    if (items.isEmpty || _clearing) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Clear pantry?'),
        content: Text(
          'This removes all ${items.length} '
          '${items.length == 1 ? 'ingredient' : 'ingredients'}.',
          style: context.type.body,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            key: const Key('pantry-clear-confirm'),
            style: FilledButton.styleFrom(
              backgroundColor: context.colors.error,
              foregroundColor: context.colors.onError,
            ),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Clear all'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    Haptics.destructive();

    setState(() {
      _clearing = true;
      _busy.addAll(items.map((i) => i.id));
    });
    try {
      await _api.clearPantry();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _clearing = false;
        _busy.removeAll(items.map((i) => i.id));
      });
      showMessage(context, errorMessage(e), isError: true);
      return;
    }
    if (!mounted) return;
    setState(() {
      _clearing = false;
      _busy.removeAll(items.map((i) => i.id));
      _items = const [];
    });
    _notifyChanged();
    showMessage(
      context,
      'Cleared ${items.length} '
      '${items.length == 1 ? 'ingredient' : 'ingredients'}',
      actionLabel: 'Undo',
      onAction: () => _restoreAll(items.map((i) => i.name).toList()),
    );
  }

  Future<void> _restoreAll(List<String> names) async {
    final restored = <Ingredient>[];
    for (final name in names) {
      try {
        restored.add(await _api.addIngredient(name));
      } catch (_) {}
    }
    if (!mounted || restored.isEmpty) return;
    setState(() => _items = _sorted([...?_items, ...restored]));
    _notifyChanged();
  }

  Future<void> _restore(String name) async {
    try {
      final item = await _api.addIngredient(name);
      if (!mounted) return;
      setState(() => _items = _sorted([...?_items, item]));
      _notifyChanged();
    } catch (e) {
      if (mounted) showMessage(context, errorMessage(e), isError: true);
    }
  }

  Widget _addRow() {
    return Row(
      children: [
        Expanded(
          child: TextField(
            key: const Key('pantry-input'),
            controller: _input,
            focusNode: _inputFocus,
            enabled: !_adding,
            style: context.type.body,
            textCapitalization: TextCapitalization.sentences,
            textInputAction: TextInputAction.done,
            maxLength: 200,
            buildCounter: (
              _, {
              required currentLength,
              required isFocused,
              maxLength,
            }) => null,
            onSubmitted: (_) => _add(),
            decoration: const InputDecoration(
              hintText: 'Add eggs, rice…',
              prefixIcon: Padding(
                padding: EdgeInsets.only(left: Space.lg, right: 10),
                child: SketchIcon(SketchGlyph.plus, size: Sizes.icon),
              ),
              prefixIconConstraints: BoxConstraints(minWidth: 46),
            ),
          ),
        ),
        const SizedBox(width: Space.sm),
        FilledButton(
          key: const Key('pantry-add'),
          onPressed: _adding ? null : _add,
          child: _adding
              ? InlineSpinner(color: context.colors.muted)
              : const Text('Add'),
        ),
      ],
    );
  }

  /// One row that scrolls sideways, so the pantry list stays near the top
  /// and doesn't jump as suggestions are used up.
  Widget _quickAddChips() {
    final names = _quickAdd();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Quick add', style: context.type.small),
        const SizedBox(height: Space.xs),
        SizedBox(
          height: Sizes.control,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            // Lets the row run to the screen edge, past the page gutter.
            clipBehavior: Clip.none,
            itemCount: names.length,
            separatorBuilder: (_, _) => const SizedBox(width: Space.sm),
            itemBuilder: (context, i) {
              final name = names[i];
              return Center(
                child: ActionChip(
                  key: Key('quick-add-$name'),
                  avatar: SketchIcon(
                    SketchGlyph.plus,
                    size: 16,
                    strokeWidth: 2.4,
                    color: context.colors.muted,
                  ),
                  label: Text(name),
                  tooltip: 'Add $name',
                  onPressed: _adding
                      ? null
                      : () => _addNames([name], fromInput: false),
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _row(Ingredient item) {
    final busy = _busy.contains(item.id);
    return SizedBox(
      height: 56,
      child: Row(
        children: [
          Expanded(
            child: Text(
              item.name,
              style: context.type.body,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          if (busy)
            const SizedBox(
              width: Sizes.control * 2,
              child: Center(child: InlineSpinner()),
            )
          else ...[
            IconButton(
              tooltip: 'Rename ${item.name}',
              icon: Icon(Icons.edit_outlined, color: context.colors.muted),
              onPressed: () => _rename(item),
            ),
            IconButton(
              tooltip: 'Remove ${item.name}',
              icon: Icon(Icons.delete_outline, color: context.colors.muted),
              onPressed: () => _delete(item),
            ),
          ],
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final items = _items;
    // Always one line, so the field and chips don't jump on the first add.
    final summary = items == null
        ? ' '
        : items.isEmpty
        ? 'Nothing in it yet'
        : '${items.length} ${items.length == 1 ? 'ingredient' : 'ingredients'}';

    final slivers = <Widget>[
      SliverContentWidth(
        maxWidth: Sizes.contentMax,
        sliver: SliverToBoxAdapter(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ScreenHeader(
                title: 'Pantry',
                summary: summary,
                trailing: items == null || items.isEmpty
                    ? null
                    : TextButton.icon(
                        key: const Key('pantry-clear'),
                        onPressed: _clearing ? null : _clearAll,
                        style: TextButton.styleFrom(
                          foregroundColor: context.colors.muted,
                        ),
                        icon: _clearing
                            ? InlineSpinner(color: context.colors.muted)
                            : const Icon(
                                Icons.delete_outline,
                                size: Sizes.icon,
                              ),
                        label: const Text('Clear all'),
                      ),
              ),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: Sizes.readingMax),
                child: _addRow(),
              ),
              if (items != null && _quickAdd().isNotEmpty) ...[
                const SizedBox(height: Space.md),
                _quickAddChips(),
              ],
              const SizedBox(height: Space.xl),
            ],
          ),
        ),
      ),
    ];

    if (_loading && items == null) {
      slivers.add(
        SliverContentWidth(
          sliver: SliverList.list(
            children: [
              for (final (i, w) in [140.0, 100.0, 170.0, 120.0].indexed)
                SizedBox(
                  height: 56,
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: SkeletonBox(width: w, height: 16, seed: i),
                  ),
                ),
            ],
          ),
        ),
      );
    } else if (_error != null && items == null) {
      slivers.add(
        SliverFillRemaining(
          hasScrollBody: false,
          child: ErrorState(
            title: "Couldn't load your pantry",
            message: errorMessage(_error!),
            onRetry: _load,
          ),
        ),
      );
    } else if (items == null || items.isEmpty) {
      slivers.add(
        const SliverToBoxAdapter(
          child: EmptyState(
            icon: SketchGlyph.pantry,
            title: 'Your pantry is empty',
            message: 'Type what you have, or tap a suggestion above.',
          ),
        ),
      );
    } else {
      slivers.add(
        SliverContentWidth(
          bottom: Space.page,
          sliver: SliverLayoutBuilder(
            builder: (context, c) {
              // Two columns of rows on wide screens instead of one long list.
              final columns = c.crossAxisExtent >= 760 ? 2 : 1;
              return SliverGrid.builder(
                gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: columns,
                  crossAxisSpacing: Space.section,
                  mainAxisExtent: 60,
                ),
                itemCount: items.length,
                itemBuilder: (context, i) => Column(
                  children: [
                    SketchDivider(seed: i, extent: 4),
                    _row(items[i]),
                  ],
                ),
              );
            },
          ),
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: () => _load(quiet: true),
      child: CustomScrollView(
        controller: _scroll,
        physics: const AlwaysScrollableScrollPhysics(),
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        slivers: slivers,
      ),
    );
  }
}

class _RenameDialog extends StatefulWidget {
  const _RenameDialog({required this.initial});

  final String initial;

  @override
  State<_RenameDialog> createState() => _RenameDialogState();
}

class _RenameDialogState extends State<_RenameDialog> {
  late final _controller = TextEditingController(text: widget.initial);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    final name = _controller.text.trim();
    if (name.isNotEmpty) Navigator.pop(context, name);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Rename ingredient'),
      content: SizedBox(
        width: 360,
        child: TextField(
          controller: _controller,
          autofocus: true,
          maxLength: 100,
          style: context.type.body,
          onSubmitted: (_) => _submit(),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(onPressed: _submit, child: const Text('Save')),
      ],
    );
  }
}
