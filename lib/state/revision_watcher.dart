import 'package:flutter/widgets.dart';

import '../theme/app_theme.dart';
import 'app_state.dart';

/// Calls [onPantryChanged] / [onSavedChanged] when another screen changes
/// the pantry or saved recipes, and [onTabReselected] when the screen's own
/// tab ([watchedTab]) is tapped while it is already showing.
mixin RevisionWatcher<T extends StatefulWidget> on State<T> {
  int? _pantryRevision;
  int? _savedRevision;
  int? _browseRevision;
  int? _reselectRevision;

  /// The tab this screen lives in, if it is a top-level tab.
  AppTab? get watchedTab => null;

  void onPantryChanged() {}
  void onSavedChanged() {}
  void onBrowseRequested() {}
  void onTabReselected() {}

  /// Scrolls [controller] back to the top (the usual "tap the tab again").
  void scrollToTop(ScrollController controller) {
    if (!controller.hasClients || controller.offset <= 0) return;
    final duration = Motion.of(context, Motion.page);
    if (duration == Duration.zero) {
      controller.jumpTo(0);
    } else {
      controller.animateTo(0, duration: duration, curve: Curves.easeOutCubic);
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final state = AppScope.of(context);
    final pantryChanged =
        _pantryRevision != null && _pantryRevision != state.pantryRevision;
    final savedChanged =
        _savedRevision != null && _savedRevision != state.savedRevision;
    final browseRequested =
        _browseRevision != null && _browseRevision != state.browseRevision;
    final reselected =
        _reselectRevision != null &&
        _reselectRevision != state.reselectRevision &&
        state.tab == watchedTab;
    _browseRevision = state.browseRevision;
    _pantryRevision = state.pantryRevision;
    _savedRevision = state.savedRevision;
    _reselectRevision = state.reselectRevision;
    if (pantryChanged) onPantryChanged();
    if (savedChanged) onSavedChanged();
    if (browseRequested) onBrowseRequested();
    if (reselected) onTabReselected();
  }
}
