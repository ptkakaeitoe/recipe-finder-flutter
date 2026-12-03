import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Haptic feedback on phones only; a no-op on web and desktop.
abstract final class Haptics {
  static bool get _mobile =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.iOS ||
          defaultTargetPlatform == TargetPlatform.android);

  /// Light tick: toggles, selections, small additions.
  static void selection() {
    if (_mobile) HapticFeedback.selectionClick();
  }

  /// Firmer bump: confirming a destructive action.
  static void destructive() {
    if (_mobile) HapticFeedback.mediumImpact();
  }
}
