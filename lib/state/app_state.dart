import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import '../data/cached_recipe_api.dart';
import '../data/recipe_api.dart';

enum AppTab { home, browse, saved, pantry }

/// Small shared state: the API, the selected tab, saved flags that must stay
/// in sync across screens, and revision counters screens watch to reload.
class AppState extends ChangeNotifier {
  AppState(this.api) {
    if (api case final OfflineAware aware) {
      _offlineAware = aware;
      aware.updates.addListener(dataChanged);
    }
  }

  final RecipeApi api;
  OfflineAware? _offlineAware;

  static final _online = ValueNotifier(false);

  /// True while screens show cached data because the network failed.
  ValueListenable<bool> get offline => _offlineAware?.offline ?? _online;

  @override
  void dispose() {
    _offlineAware?.updates.removeListener(dataChanged);
    super.dispose();
  }

  AppTab _tab = AppTab.home;
  AppTab get tab => _tab;

  void goTo(AppTab tab) {
    if (tab == _tab) return;
    _tab = tab;
    notifyListeners();
  }

  /// Bumped when the already-selected tab is tapped again; the visible
  /// screen scrolls back to the top.
  int _reselectRevision = 0;
  int get reselectRevision => _reselectRevision;

  void reselect() {
    _reselectRevision++;
    notifyListeners();
  }

  /// A request from another screen to open Browse with a category or with
  /// the search field focused. Browse applies it when [browseRevision] bumps.
  int _browseRevision = 0;
  int get browseRevision => _browseRevision;
  String? _browseCategory;
  String? get browseCategory => _browseCategory;
  bool _browseFocusSearch = false;
  bool get browseFocusSearch => _browseFocusSearch;

  void openBrowse({String? category, bool focusSearch = false}) {
    _browseCategory = category;
    _browseFocusSearch = focusSearch;
    _browseRevision++;
    _tab = AppTab.browse;
    notifyListeners();
  }

  /// Bumped after every pantry change; screens showing match data reload.
  int _pantryRevision = 0;
  int get pantryRevision => _pantryRevision;

  void pantryChanged() {
    _pantryRevision++;
    notifyListeners();
  }

  /// Pantry and saved recipes both changed (guest data moved to the
  /// account, or a background refresh brought newer data).
  void dataChanged() {
    _pantryRevision++;
    _savedRevision++;
    notifyListeners();
  }

  /// Bumped after every save/unsave; the Saved screen reloads.
  int _savedRevision = 0;
  int get savedRevision => _savedRevision;

  /// Saved flags changed locally, overriding what a screen loaded earlier.
  final Map<int, bool> _saved = {};

  bool isSaved(int recipeId, {required bool fallback}) =>
      _saved[recipeId] ?? fallback;

  /// Optimistically flips the saved flag; reverts and rethrows on failure.
  Future<bool> setSaved(int recipeId, bool saved) async {
    final previous = _saved[recipeId];
    _saved[recipeId] = saved;
    notifyListeners();
    try {
      final result = await api.setSaved(recipeId, saved);
      _saved[recipeId] = result;
      _savedRevision++;
      notifyListeners();
      return result;
    } catch (_) {
      if (previous == null) {
        _saved.remove(recipeId);
      } else {
        _saved[recipeId] = previous;
      }
      notifyListeners();
      rethrow;
    }
  }
}

class AppScope extends InheritedNotifier<AppState> {
  const AppScope({super.key, required AppState state, required super.child})
    : super(notifier: state);

  /// Reads the state and rebuilds the caller when it changes.
  static AppState of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<AppScope>()!.notifier!;

  /// Reads the state without subscribing (for callbacks and initState).
  static AppState read(BuildContext context) =>
      context.getInheritedWidgetOfExactType<AppScope>()!.notifier!;
}
