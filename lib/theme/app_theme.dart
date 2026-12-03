import 'package:flutter/cupertino.dart' show CupertinoPageTransitionsBuilder;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show SystemUiOverlayStyle;
import 'package:flutter/rendering.dart' show ScrollCacheExtent;

import '../widgets/sketch.dart';

/// Every visual token the app uses lives in this file: colours, type,
/// spacing, sizes and breakpoints. The hand-drawn shapes themselves
/// (SketchBorder and friends) live in `widgets/sketch.dart`.

// ---------------------------------------------------------------------------
// Colour: paper, ink, one muted grey, pencil dots and one accent (paprika).
// Two palettes; widgets read the active one with `context.colors`.
// ---------------------------------------------------------------------------
@immutable
class AppColors extends ThemeExtension<AppColors> {
  const AppColors({
    required this.brightness,
    required this.background,
    required this.dot,
    required this.ink,
    required this.muted,
    required this.hairline,
    required this.placeholder,
    required this.accent,
    required this.accentText,
    required this.accentSoft,
    required this.onAccent,
    required this.error,
    required this.onError,
    required this.inverseAccent,
  });

  final Brightness brightness;

  /// The one page background (paper).
  final Color background;

  /// Pencil dots of the background pattern.
  final Color dot;

  /// Primary text, icons and the hand-drawn outlines of controls.
  final Color ink;

  /// Secondary text.
  final Color muted;

  /// Soft lines: list separators, idle chip outlines.
  final Color hairline;

  /// Image placeholders and skeletons.
  final Color placeholder;

  /// The single accent for fills and strokes: primary button, squiggles,
  /// scribbles, ticks, focus ring.
  final Color accent;

  /// The accent for text (darker in light mode so small text passes 4.5:1).
  final Color accentText;

  /// Tinted fill behind a selected chip or segment.
  final Color accentSoft;

  /// Text and icons on a filled accent button.
  final Color onAccent;

  final Color error;
  final Color onError;

  /// Accent used on inverted surfaces (snackbar actions).
  final Color inverseAccent;

  bool get isDark => brightness == Brightness.dark;

  /// White paper, warm ink, paprika. Contrast on the background: ink 16.8:1,
  /// muted 5.8:1, accent text 5.5:1, accent 4.7:1 (white on accent 4.7:1),
  /// error 6.5:1.
  static const light = AppColors(
    brightness: Brightness.light,
    background: Color(0xFFFFFFFF),
    dot: Color(0xFFDDD7CE),
    ink: Color(0xFF1F1D1A),
    muted: Color(0xFF6A645D),
    hairline: Color(0xFFDDD7CE),
    placeholder: Color(0xFFF4F1EC),
    accent: Color(0xFFC2502A),
    accentText: Color(0xFFB4461F),
    accentSoft: Color(0xFFFBEDE7),
    onAccent: Color(0xFFFFFFFF),
    error: Color(0xFFB3261E),
    onError: Color(0xFFFFFFFF),
    inverseAccent: Color(0xFFF2B8A2),
  );

  /// Warm near-black paper, chalky ink, paprika lifted for contrast.
  /// On the background: ink 15.2:1, muted 7.1:1, accent 5.9:1, accent text
  /// 7.0:1, error 7.4:1; paper-coloured text on the accent 5.9:1.
  static const dark = AppColors(
    brightness: Brightness.dark,
    background: Color(0xFF171513),
    dot: Color(0xFF38332D),
    ink: Color(0xFFEFEAE2),
    muted: Color(0xFFA8A097),
    hairline: Color(0xFF3A352F),
    placeholder: Color(0xFF25221E),
    accent: Color(0xFFE0754F),
    accentText: Color(0xFFEB8862),
    accentSoft: Color(0xFF3A231A),
    onAccent: Color(0xFF171513),
    error: Color(0xFFF2877D),
    onError: Color(0xFF171513),
    inverseAccent: Color(0xFFB4461F),
  );

  static AppColors of(BuildContext context) =>
      Theme.of(context).extension<AppColors>() ?? light;

  @override
  AppColors copyWith({
    Color? background,
    Color? dot,
    Color? ink,
    Color? muted,
    Color? hairline,
    Color? placeholder,
    Color? accent,
    Color? accentText,
    Color? accentSoft,
    Color? onAccent,
    Color? error,
    Color? onError,
    Color? inverseAccent,
  }) => AppColors(
    brightness: brightness,
    background: background ?? this.background,
    dot: dot ?? this.dot,
    ink: ink ?? this.ink,
    muted: muted ?? this.muted,
    hairline: hairline ?? this.hairline,
    placeholder: placeholder ?? this.placeholder,
    accent: accent ?? this.accent,
    accentText: accentText ?? this.accentText,
    accentSoft: accentSoft ?? this.accentSoft,
    onAccent: onAccent ?? this.onAccent,
    error: error ?? this.error,
    onError: onError ?? this.onError,
    inverseAccent: inverseAccent ?? this.inverseAccent,
  );

  @override
  AppColors lerp(AppColors? other, double t) {
    if (other == null) return this;
    Color l(Color a, Color b) => Color.lerp(a, b, t)!;
    return AppColors(
      brightness: t < 0.5 ? brightness : other.brightness,
      background: l(background, other.background),
      dot: l(dot, other.dot),
      ink: l(ink, other.ink),
      muted: l(muted, other.muted),
      hairline: l(hairline, other.hairline),
      placeholder: l(placeholder, other.placeholder),
      accent: l(accent, other.accent),
      accentText: l(accentText, other.accentText),
      accentSoft: l(accentSoft, other.accentSoft),
      onAccent: l(onAccent, other.onAccent),
      error: l(error, other.error),
      onError: l(onError, other.onError),
      inverseAccent: l(inverseAccent, other.inverseAccent),
    );
  }
}

// ---------------------------------------------------------------------------
// Spacing (4/8 grid), strokes, sizes, breakpoints.
// ---------------------------------------------------------------------------
abstract final class Space {
  static const double xs = 4;
  static const double sm = 8;
  static const double md = 12;
  static const double lg = 16;
  static const double xl = 24;
  static const double xxl = 32;
  static const double section = 48;
  static const double page = 64;
}

/// Pen widths of the hand-drawn outlines.
abstract final class Strokes {
  /// Buttons, fields, the account button, photos.
  static const double control = 2;

  /// Focus rings and the focused field.
  static const double focus = 2.5;

  /// Idle chips and segments.
  static const double light = 1.5;
}

abstract final class Sizes {
  /// Height of buttons and text fields; also the minimum touch target.
  static const double control = 48;
  static const double icon = 20;
  static const double contentMax = 1200;
  static const double readingMax = 720;
  static const double railWidth = 96;
  static const double railExtendedWidth = 232;
}

abstract final class Breakpoints {
  /// At and above this width: side navigation, multi-column layouts.
  static const double expanded = 840;
  static const double medium = 600;
  static const double large = 1200;

  static bool isExpanded(BuildContext context) =>
      MediaQuery.sizeOf(context).width >= expanded;

  /// Horizontal page padding for a given viewport width.
  static double gutter(double width) {
    if (width >= large) return Space.section;
    if (width >= medium) return Space.xxl;
    return Space.xl;
  }
}

// ---------------------------------------------------------------------------
// Type: Caveat (handwriting) for titles, recipe names, section headings and
// notes; Nunito for everything you read or tap. Caveat runs small, so its
// sizes sit higher: 22 / 28 / 36 / 42. Nunito: 13 / 14 / 16.
// ---------------------------------------------------------------------------
abstract final class AppType {
  static const hand = 'Caveat';
  static const sans = 'Nunito';

  /// Screen titles.
  static const title = TextStyle(
    fontFamily: hand,
    fontSize: 42,
    height: 1.05,
    fontWeight: FontWeight.w700,
    letterSpacing: -0.5,
  );

  /// The recipe name on the detail screen and the featured pick.
  static const name = TextStyle(
    fontFamily: hand,
    fontSize: 36,
    height: 1.05,
    fontWeight: FontWeight.w700,
    letterSpacing: -0.3,
  );

  /// Section headings, dialog and sheet titles, empty-state lines.
  static const heading = TextStyle(
    fontFamily: hand,
    fontSize: 28,
    height: 1.1,
    fontWeight: FontWeight.w700,
  );

  /// Recipe names on cards.
  static const cardName = TextStyle(
    fontFamily: hand,
    fontSize: 22,
    height: 1.1,
    fontWeight: FontWeight.w700,
  );

  /// Handwritten annotations: the greeting, "see all", arrow notes.
  static const note = TextStyle(
    fontFamily: hand,
    fontSize: 22,
    height: 1.15,
    fontWeight: FontWeight.w500,
  );

  /// Reading text: steps, ingredient names, list rows.
  static const body = TextStyle(
    fontFamily: sans,
    fontSize: 16,
    height: 1.5,
    fontWeight: FontWeight.w400,
  );

  /// UI text: buttons, chips, field labels.
  static const label = TextStyle(
    fontFamily: sans,
    fontSize: 16,
    height: 1.35,
    fontWeight: FontWeight.w600,
  );

  /// Secondary info: cuisine, counts, helper lines.
  static const meta = TextStyle(
    fontFamily: sans,
    fontSize: 14,
    height: 1.4,
    fontWeight: FontWeight.w400,
  );

  /// Navigation labels and tiny tags.
  static const small = TextStyle(
    fontFamily: sans,
    fontSize: 13,
    height: 1.3,
    fontWeight: FontWeight.w600,
  );
}

/// [AppType] coloured for the active palette: ink for titles, body and
/// labels; muted for notes, meta and small.
@immutable
class AppTextStyles {
  AppTextStyles(AppColors c)
    : title = AppType.title.copyWith(color: c.ink),
      name = AppType.name.copyWith(color: c.ink),
      heading = AppType.heading.copyWith(color: c.ink),
      cardName = AppType.cardName.copyWith(color: c.ink),
      note = AppType.note.copyWith(color: c.muted),
      body = AppType.body.copyWith(color: c.ink),
      label = AppType.label.copyWith(color: c.ink),
      meta = AppType.meta.copyWith(color: c.muted),
      small = AppType.small.copyWith(color: c.muted);

  final TextStyle title;
  final TextStyle name;
  final TextStyle heading;
  final TextStyle cardName;
  final TextStyle note;
  final TextStyle body;
  final TextStyle label;
  final TextStyle meta;
  final TextStyle small;

  static final light = AppTextStyles(AppColors.light);
  static final dark = AppTextStyles(AppColors.dark);

  static AppTextStyles of(BuildContext context) {
    final colors = AppColors.of(context);
    if (identical(colors, AppColors.light)) return light;
    if (identical(colors, AppColors.dark)) return dark;
    return AppTextStyles(colors);
  }
}

extension AppThemeContext on BuildContext {
  AppColors get colors => AppColors.of(this);
  AppTextStyles get type => AppTextStyles.of(this);
}

/// Status and navigation bar icons that read on [colors.background].
SystemUiOverlayStyle systemOverlayFor(AppColors colors) {
  final iconBrightness = colors.isDark ? Brightness.light : Brightness.dark;
  return SystemUiOverlayStyle(
    statusBarColor: Colors.transparent,
    statusBarIconBrightness: iconBrightness,
    statusBarBrightness: colors.brightness, // iOS: the bar's background.
    systemNavigationBarColor: colors.background,
    systemNavigationBarDividerColor: colors.background,
    systemNavigationBarIconBrightness: iconBrightness,
    systemNavigationBarContrastEnforced: false,
  );
}

ThemeData buildAppTheme([Brightness brightness = Brightness.light]) {
  final c = brightness == Brightness.dark ? AppColors.dark : AppColors.light;
  final type = AppTextStyles(c);

  final scheme = ColorScheme(
    brightness: brightness,
    primary: c.accent,
    onPrimary: c.onAccent,
    primaryContainer: c.accentSoft,
    onPrimaryContainer: c.accentText,
    secondary: c.ink,
    onSecondary: c.background,
    secondaryContainer: c.accentSoft,
    onSecondaryContainer: c.accentText,
    surface: c.background,
    onSurface: c.ink,
    onSurfaceVariant: c.muted,
    surfaceContainerLowest: c.background,
    surfaceContainerLow: c.background,
    surfaceContainer: c.background,
    surfaceContainerHigh: c.background,
    surfaceContainerHighest: c.placeholder,
    surfaceTint: Colors.transparent,
    inverseSurface: c.ink,
    onInverseSurface: c.background,
    inversePrimary: c.inverseAccent,
    outline: c.hairline,
    outlineVariant: c.hairline,
    error: c.error,
    onError: c.onError,
    shadow: Colors.black,
    scrim: Colors.black,
  );

  final textTheme = TextTheme(
    headlineMedium: type.title,
    headlineSmall: type.name,
    titleLarge: type.heading,
    titleMedium: type.label,
    bodyLarge: type.body,
    bodyMedium: type.body.copyWith(fontSize: 14),
    bodySmall: type.meta,
    labelLarge: type.label,
    labelMedium: type.label.copyWith(fontSize: 14),
    labelSmall: type.small,
  );

  final overlay = WidgetStateProperty.resolveWith<Color?>((states) {
    if (states.contains(WidgetState.pressed)) {
      return c.ink.withValues(alpha: 0.10);
    }
    if (states.contains(WidgetState.focused)) {
      return c.accent.withValues(alpha: 0.12);
    }
    if (states.contains(WidgetState.hovered)) {
      return c.ink.withValues(alpha: 0.05);
    }
    return null;
  });

  // Every control is outlined in ink with a hand-drawn shape; focus swaps
  // the pen for the accent, disabled for the soft line colour.
  BorderSide pen(Set<WidgetState> s, {double idle = Strokes.control}) {
    if (s.contains(WidgetState.disabled)) {
      return BorderSide(color: c.hairline, width: idle);
    }
    if (s.contains(WidgetState.focused)) {
      return BorderSide(color: c.accent, width: Strokes.focus);
    }
    return BorderSide(color: c.ink, width: idle);
  }

  const buttonShape = SketchBorder.control();
  const buttonSize = Size(Sizes.control, Sizes.control);
  const buttonPadding = EdgeInsets.symmetric(horizontal: 22);
  final buttonText = type.label.copyWith(fontWeight: FontWeight.w700);
  SketchInputBorder inputBorder(
    Color color, [
    double width = Strokes.control,
  ]) => SketchInputBorder(
    borderSide: BorderSide(color: color, width: width),
  );

  return ThemeData(
    useMaterial3: true,
    brightness: brightness,
    colorScheme: scheme,
    extensions: [c],
    fontFamily: AppType.sans,
    textTheme: textTheme,
    scaffoldBackgroundColor: c.background,
    canvasColor: c.background,
    splashFactory: InkRipple.splashFactory,
    visualDensity: VisualDensity.standard,
    materialTapTargetSize: MaterialTapTargetSize.padded,
    pageTransitionsTheme: const PageTransitionsTheme(
      builders: {
        TargetPlatform.android: CalmPageTransitionsBuilder(),
        TargetPlatform.fuchsia: CalmPageTransitionsBuilder(),
        TargetPlatform.windows: CalmPageTransitionsBuilder(),
        TargetPlatform.linux: CalmPageTransitionsBuilder(),
        // Native push with the edge swipe back.
        TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
        TargetPlatform.macOS: CupertinoPageTransitionsBuilder(),
      },
    ),
    dividerTheme: DividerThemeData(color: c.hairline, thickness: 1, space: 1),
    iconTheme: IconThemeData(color: c.ink, size: Sizes.icon),
    appBarTheme: AppBarTheme(
      backgroundColor: Colors.transparent,
      surfaceTintColor: Colors.transparent,
      foregroundColor: c.ink,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: false,
      systemOverlayStyle: systemOverlayFor(c),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: ButtonStyle(
        minimumSize: const WidgetStatePropertyAll(buttonSize),
        padding: const WidgetStatePropertyAll(buttonPadding),
        shape: const WidgetStatePropertyAll(buttonShape),
        side: WidgetStateProperty.resolveWith(pen),
        textStyle: WidgetStatePropertyAll(buttonText),
        elevation: const WidgetStatePropertyAll(0),
        backgroundColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.disabled) ? c.placeholder : c.accent,
        ),
        foregroundColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.disabled) ? c.muted : c.onAccent,
        ),
        overlayColor: WidgetStateProperty.resolveWith((s) {
          // Darken on the light theme, lighten on the dark one.
          final tint = c.isDark ? Colors.white : Colors.black;
          if (s.contains(WidgetState.pressed)) {
            return tint.withValues(alpha: 0.16);
          }
          if (s.contains(WidgetState.hovered) ||
              s.contains(WidgetState.focused)) {
            return tint.withValues(alpha: 0.10);
          }
          return null;
        }),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: ButtonStyle(
        minimumSize: const WidgetStatePropertyAll(buttonSize),
        padding: const WidgetStatePropertyAll(buttonPadding),
        shape: const WidgetStatePropertyAll(buttonShape),
        textStyle: WidgetStatePropertyAll(buttonText),
        foregroundColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.disabled) ? c.muted : c.ink,
        ),
        side: WidgetStateProperty.resolveWith(pen),
        overlayColor: overlay,
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: ButtonStyle(
        minimumSize: const WidgetStatePropertyAll(buttonSize),
        padding: const WidgetStatePropertyAll(
          EdgeInsets.symmetric(horizontal: Space.md),
        ),
        shape: const WidgetStatePropertyAll(buttonShape),
        // Ghost: no outline until keyboard focus.
        side: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.focused)
              ? BorderSide(color: c.accent, width: Strokes.focus)
              : BorderSide.none,
        ),
        textStyle: WidgetStatePropertyAll(buttonText),
        foregroundColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.disabled) ? c.muted : c.ink,
        ),
        overlayColor: overlay,
      ),
    ),
    iconButtonTheme: IconButtonThemeData(
      style: ButtonStyle(
        minimumSize: const WidgetStatePropertyAll(buttonSize),
        iconSize: const WidgetStatePropertyAll(Sizes.icon),
        shape: const WidgetStatePropertyAll(buttonShape),
        side: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.focused)
              ? BorderSide(color: c.accent, width: Strokes.focus)
              : BorderSide.none,
        ),
        foregroundColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.disabled) ? c.hairline : c.ink,
        ),
        overlayColor: overlay,
      ),
    ),
    segmentedButtonTheme: SegmentedButtonThemeData(
      style: ButtonStyle(
        minimumSize: const WidgetStatePropertyAll(Size(0, Sizes.control)),
        textStyle: WidgetStatePropertyAll(type.label),
        elevation: const WidgetStatePropertyAll(0),
        shape: const WidgetStatePropertyAll(buttonShape),
        side: WidgetStateProperty.resolveWith(pen),
        backgroundColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.selected)
              ? c.accentSoft
              : Colors.transparent,
        ),
        foregroundColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.selected) ? c.accentText : c.ink,
        ),
        iconColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.selected) ? c.accentText : c.muted,
        ),
        overlayColor: overlay,
      ),
    ),
    checkboxTheme: CheckboxThemeData(
      fillColor: WidgetStateProperty.resolveWith(
        (s) => s.contains(WidgetState.selected) ? c.accent : null,
      ),
      checkColor: WidgetStatePropertyAll(c.onAccent),
      side: BorderSide(color: c.muted, width: 1.5),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: c.background,
      isDense: false,
      constraints: const BoxConstraints(minHeight: 50),
      contentPadding: const EdgeInsets.symmetric(
        horizontal: Space.lg,
        vertical: 13,
      ),
      hintStyle: type.body.copyWith(color: c.muted),
      helperStyle: type.meta,
      errorStyle: type.meta.copyWith(color: c.error),
      prefixIconColor: c.muted,
      suffixIconColor: c.muted,
      border: inputBorder(c.ink),
      enabledBorder: inputBorder(c.ink),
      disabledBorder: inputBorder(c.hairline),
      hoverColor: Colors.transparent,
      focusedBorder: inputBorder(c.accent, Strokes.focus),
      errorBorder: inputBorder(c.error),
      focusedErrorBorder: inputBorder(c.error, Strokes.focus),
    ),
    textSelectionTheme: TextSelectionThemeData(
      cursorColor: c.accent,
      selectionColor: c.accent.withValues(alpha: 0.25),
      selectionHandleColor: c.accent,
    ),
    chipTheme: ChipThemeData(
      backgroundColor: c.background,
      selectedColor: c.accentSoft,
      disabledColor: c.placeholder,
      side: WidgetStateBorderSide.resolveWith(
        (s) => s.contains(WidgetState.focused)
            ? BorderSide(color: c.accent, width: Strokes.focus)
            : s.contains(WidgetState.selected)
            ? BorderSide(color: c.accent, width: Strokes.control)
            : s.contains(WidgetState.hovered)
            ? BorderSide(color: c.ink, width: Strokes.light)
            : BorderSide(color: c.muted, width: Strokes.light),
      ),
      shape: const SketchBorder.control(),
      labelStyle: type.label.copyWith(fontSize: 15),
      secondaryLabelStyle: type.label.copyWith(
        fontSize: 15,
        color: c.accentText,
      ),
      iconTheme: IconThemeData(color: c.muted, size: 16),
      padding: const EdgeInsets.symmetric(horizontal: Space.sm, vertical: 6),
      showCheckmark: false,
      elevation: 0,
      pressElevation: 0,
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: c.background,
      modalBackgroundColor: c.background,
      surfaceTintColor: Colors.transparent,
      dragHandleColor: c.hairline,
      elevation: 0,
      modalElevation: 0,
      shape: SketchBorder.surface(
        side: BorderSide(color: c.ink, width: Strokes.control),
      ),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: c.ink,
      contentTextStyle: type.label.copyWith(color: c.background, fontSize: 15),
      actionTextColor: c.inverseAccent,
      closeIconColor: c.background,
      elevation: 0,
      shape: const SketchBorder.control(seed: 3),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: c.background,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      shape: SketchBorder.surface(
        side: BorderSide(color: c.ink, width: Strokes.control),
      ),
      titleTextStyle: type.heading,
      contentTextStyle: type.body,
    ),
    tooltipTheme: TooltipThemeData(
      decoration: ShapeDecoration(
        color: c.ink,
        shape: const SketchBorder.control(seed: 5),
      ),
      textStyle: type.small.copyWith(color: c.background),
      waitDuration: const Duration(milliseconds: 400),
    ),
    progressIndicatorTheme: ProgressIndicatorThemeData(
      color: c.accent,
      linearTrackColor: c.hairline,
      circularTrackColor: Colors.transparent,
      refreshBackgroundColor: c.background,
    ),
    scrollbarTheme: ScrollbarThemeData(
      thickness: const WidgetStatePropertyAll(4),
      radius: const Radius.circular(2),
      thumbColor: WidgetStatePropertyAll(c.muted.withValues(alpha: 0.5)),
    ),
  );
}

/// Page transition for Android, web and desktop: a short fade with a small
/// rise, instead of the zoom. Instant when the OS asks for reduced motion.
class CalmPageTransitionsBuilder extends PageTransitionsBuilder {
  const CalmPageTransitionsBuilder();

  @override
  Duration get transitionDuration => Motion.page;

  @override
  Duration get reverseTransitionDuration => Motion.page;

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    if (Motion.reduced(context)) return child;
    final curved = CurvedAnimation(
      parent: animation,
      curve: Curves.easeOutCubic,
      reverseCurve: Curves.easeInCubic,
    );
    return FadeTransition(
      opacity: curved,
      child: SlideTransition(
        position: Tween(
          begin: const Offset(0, 0.02),
          end: Offset.zero,
        ).animate(curved),
        child: child,
      ),
    );
  }
}

/// Durations and the reduced-motion switch.
abstract final class Motion {
  /// State changes: fades, small scales.
  static const fast = Duration(milliseconds: 150);
  static const medium = Duration(milliseconds: 220);
  static const page = Duration(milliseconds: 280);

  /// True when the platform asks for reduced motion.
  static bool reduced(BuildContext context) =>
      MediaQuery.maybeDisableAnimationsOf(context) ?? false;

  /// [d], or zero under reduced motion.
  static Duration of(BuildContext context, Duration d) =>
      reduced(context) ? Duration.zero : d;
}

/// Native Android/iOS scroll physics, without Android's stretch effect
/// (it distorts photos and reads as shaking).
class AppScrollBehavior extends MaterialScrollBehavior {
  const AppScrollBehavior();

  @override
  Widget buildOverscrollIndicator(
    BuildContext context,
    Widget child,
    ScrollableDetails details,
  ) => child;
}

/// How far beyond the screen lists build and start loading photos, so they
/// are ready before they scroll into view.
const kPreloadExtent = ScrollCacheExtent.viewport(2);
