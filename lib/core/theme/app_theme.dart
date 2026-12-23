import 'package:cupertino_ui/cupertino_ui.dart'
    show CupertinoPageTransitionsBuilder;
import 'package:material_ui/material_ui.dart';

import 'package:lifeos/core/widgets/glass.dart';

/// The LifeOS palette: monochrome glass with a few quiet semantic tints.
class LifeOSColors {
  const LifeOSColors._();

  static const ink = Color(0xFF0B0B0D);
  static const graphite = Color(0xFF3A3A3F);
  static const mist = Color(0xFF8E8E93);
  static const paper = Color(0xFFF4F4F7);
  static const darkPaper = Color(0xFF000000);

  /// Primary accents follow the monochrome theme.
  static const indigo = ink;
  static const indigoDark = Color(0xFFF5F5F7);

  /// Semantic tints, muted so they sit calmly on glass.
  static const mint = Color(0xFF2F9E6E);
  static const coral = Color(0xFFE0483D);
  static const amber = Color(0xFFD38B22);
  static const sky = Color(0xFF3F7FD9);
}

class AppTheme {
  const AppTheme._();

  static const fontFamily = 'Inter';

  static ThemeData light() => _build(Brightness.light);

  static ThemeData dark() => _build(Brightness.dark);

  static ThemeData _build(Brightness brightness) {
    final isDark = brightness == Brightness.dark;
    final ink = isDark ? const Color(0xFFF5F5F7) : LifeOSColors.ink;
    final secondaryInk = isDark
        ? const Color(0xFF98989F)
        : const Color(0xFF6E6E73);
    final hairline = isDark
        ? Colors.white.withValues(alpha: 0.12)
        : Colors.black.withValues(alpha: 0.08);
    final scheme =
        ColorScheme.fromSeed(
          seedColor: const Color(0xFF808080),
          brightness: brightness,
          dynamicSchemeVariant: DynamicSchemeVariant.monochrome,
        ).copyWith(
          primary: ink,
          onPrimary: isDark ? Colors.black : Colors.white,
          primaryContainer: isDark
              ? Colors.white.withValues(alpha: 0.10)
              : Colors.black.withValues(alpha: 0.055),
          onPrimaryContainer: ink,
          secondary: isDark ? const Color(0xFFD1D1D6) : LifeOSColors.graphite,
          onSecondary: isDark ? Colors.black : Colors.white,
          secondaryContainer: isDark
              ? Colors.white.withValues(alpha: 0.14)
              : Colors.black.withValues(alpha: 0.07),
          onSecondaryContainer: ink,
          tertiary: LifeOSColors.sky,
          surface: isDark ? const Color(0xFF0E0E10) : Colors.white,
          onSurface: ink,
          onSurfaceVariant: secondaryInk,
          surfaceContainerLowest: isDark
              ? const Color(0xFF050506)
              : Colors.white,
          surfaceContainerLow: isDark
              ? const Color(0xFF141416)
              : const Color(0xFFF9F9FB),
          surfaceContainer: isDark
              ? const Color(0xFF1A1A1D)
              : const Color(0xFFF2F2F5),
          surfaceContainerHigh: isDark
              ? const Color(0xFF222225)
              : const Color(0xFFECECF0),
          surfaceContainerHighest: isDark
              ? const Color(0xFF2A2A2E)
              : const Color(0xFFE5E5EA),
          outline: isDark ? const Color(0xFF48484A) : const Color(0xFFC7C7CC),
          outlineVariant: hairline,
          error: LifeOSColors.coral,
          onError: Colors.white,
          inverseSurface: isDark ? Colors.white : LifeOSColors.ink,
          onInverseSurface: isDark ? Colors.black : Colors.white,
          surfaceTint: Colors.transparent,
          shadow: Colors.black,
        );

    final base = ThemeData(
      useMaterial3: true,
      brightness: brightness,
      colorScheme: scheme,
      fontFamily: fontFamily,
      // Every page paints the ambient glass background itself (see
      // GlassPageTransitionsBuilder), so scaffolds stay transparent.
      scaffoldBackgroundColor: Colors.transparent,
      canvasColor: scheme.surface,
      splashFactory: InkSparkle.splashFactory,
      visualDensity: VisualDensity.standard,
      materialTapTargetSize: MaterialTapTargetSize.padded,
      pageTransitionsTheme: const PageTransitionsTheme(
        builders: {
          TargetPlatform.android: GlassPageTransitionsBuilder(),
          TargetPlatform.iOS: GlassPageTransitionsBuilder(),
          TargetPlatform.windows: GlassPageTransitionsBuilder(),
          TargetPlatform.macOS: GlassPageTransitionsBuilder(),
          TargetPlatform.linux: GlassPageTransitionsBuilder(),
          TargetPlatform.fuchsia: GlassPageTransitionsBuilder(),
        },
      ),
    );
    final text = base.textTheme.apply(
      fontFamily: fontFamily,
      bodyColor: ink,
      displayColor: ink,
    );

    final pill = WidgetStateProperty.all<OutlinedBorder>(const StadiumBorder());

    return base.copyWith(
      textTheme: text.copyWith(
        displaySmall: text.displaySmall?.copyWith(
          fontSize: 34,
          fontWeight: FontWeight.w800,
          letterSpacing: -1.3,
          height: 1.08,
        ),
        headlineLarge: text.headlineLarge?.copyWith(
          fontWeight: FontWeight.w800,
          letterSpacing: -1.1,
        ),
        headlineMedium: text.headlineMedium?.copyWith(
          fontSize: 32,
          fontWeight: FontWeight.w800,
          letterSpacing: -1.1,
          height: 1.1,
        ),
        headlineSmall: text.headlineSmall?.copyWith(
          fontWeight: FontWeight.w700,
          letterSpacing: -0.7,
        ),
        titleLarge: text.titleLarge?.copyWith(
          fontSize: 20,
          fontWeight: FontWeight.w700,
          letterSpacing: -0.45,
        ),
        titleMedium: text.titleMedium?.copyWith(
          fontSize: 16,
          fontWeight: FontWeight.w600,
          letterSpacing: -0.2,
        ),
        titleSmall: text.titleSmall?.copyWith(
          fontWeight: FontWeight.w600,
          letterSpacing: -0.1,
        ),
        bodyLarge: text.bodyLarge?.copyWith(letterSpacing: -0.2),
        bodyMedium: text.bodyMedium?.copyWith(
          fontSize: 14.5,
          letterSpacing: -0.1,
          height: 1.38,
        ),
        bodySmall: text.bodySmall?.copyWith(color: secondaryInk),
        labelLarge: text.labelLarge?.copyWith(
          fontWeight: FontWeight.w600,
          letterSpacing: -0.1,
        ),
        labelMedium: text.labelMedium?.copyWith(fontWeight: FontWeight.w600),
        labelSmall: text.labelSmall?.copyWith(
          fontWeight: FontWeight.w600,
          letterSpacing: 0.2,
        ),
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: true,
        foregroundColor: ink,
        titleTextStyle: TextStyle(
          fontFamily: fontFamily,
          fontSize: 17,
          fontWeight: FontWeight.w600,
          letterSpacing: -0.3,
          color: ink,
        ),
      ),
      cardTheme: CardThemeData(
        margin: EdgeInsets.zero,
        color: isDark
            ? Colors.white.withValues(alpha: 0.07)
            : Colors.white.withValues(alpha: 0.82),
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(22),
          side: BorderSide(color: hairline),
        ),
      ),
      listTileTheme: ListTileThemeData(
        iconColor: ink,
        contentPadding: const EdgeInsets.symmetric(horizontal: 16),
        titleTextStyle: TextStyle(
          fontFamily: fontFamily,
          fontSize: 15.5,
          fontWeight: FontWeight.w600,
          letterSpacing: -0.2,
          color: ink,
        ),
        subtitleTextStyle: TextStyle(
          fontFamily: fontFamily,
          fontSize: 13,
          letterSpacing: -0.05,
          color: secondaryInk,
          height: 1.3,
        ),
        leadingAndTrailingTextStyle: TextStyle(
          fontFamily: fontFamily,
          fontSize: 14,
          fontWeight: FontWeight.w600,
          color: ink,
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: isDark
            ? Colors.white.withValues(alpha: 0.07)
            : Colors.white.withValues(alpha: 0.85),
        hintStyle: TextStyle(color: secondaryInk.withValues(alpha: 0.8)),
        labelStyle: TextStyle(color: secondaryInk),
        floatingLabelStyle: TextStyle(color: ink, fontWeight: FontWeight.w600),
        prefixIconColor: secondaryInk,
        suffixIconColor: secondaryInk,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: BorderSide(color: hairline),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: BorderSide(color: hairline),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: BorderSide(color: ink, width: 1.3),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(color: LifeOSColors.coral),
        ),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 16,
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: ButtonStyle(
          minimumSize: WidgetStateProperty.all(const Size(64, 54)),
          shape: pill,
          elevation: WidgetStateProperty.all(0),
          textStyle: WidgetStateProperty.all(
            const TextStyle(
              fontFamily: fontFamily,
              fontSize: 15.5,
              fontWeight: FontWeight.w600,
              letterSpacing: -0.2,
            ),
          ),
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          minimumSize: const Size(64, 54),
          shape: const StadiumBorder(),
          elevation: 0,
          backgroundColor: scheme.surface,
          foregroundColor: ink,
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(64, 50),
          shape: const StadiumBorder(),
          foregroundColor: ink,
          side: BorderSide(color: hairline),
          backgroundColor: isDark
              ? Colors.white.withValues(alpha: 0.04)
              : Colors.white.withValues(alpha: 0.6),
          textStyle: const TextStyle(
            fontFamily: fontFamily,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: ink,
          shape: const StadiumBorder(),
          textStyle: const TextStyle(
            fontFamily: fontFamily,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
      iconButtonTheme: IconButtonThemeData(
        style: IconButton.styleFrom(foregroundColor: ink),
      ),
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        backgroundColor: ink,
        foregroundColor: isDark ? Colors.black : Colors.white,
        elevation: 0,
        focusElevation: 0,
        hoverElevation: 0,
        highlightElevation: 0,
        shape: const StadiumBorder(),
        extendedTextStyle: const TextStyle(
          fontFamily: fontFamily,
          fontWeight: FontWeight.w600,
        ),
      ),
      chipTheme: ChipThemeData(
        shape: const StadiumBorder(),
        side: BorderSide(color: hairline),
        showCheckmark: false,
        backgroundColor: isDark
            ? Colors.white.withValues(alpha: 0.06)
            : Colors.white.withValues(alpha: 0.75),
        selectedColor: ink,
        labelStyle: TextStyle(
          fontFamily: fontFamily,
          fontWeight: FontWeight.w600,
          fontSize: 13.5,
          color: ink,
        ),
        secondaryLabelStyle: TextStyle(
          fontFamily: fontFamily,
          fontWeight: FontWeight.w600,
          fontSize: 13.5,
          color: isDark ? Colors.black : Colors.white,
        ),
        color: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected)
              ? ink
              : (isDark
                    ? Colors.white.withValues(alpha: 0.06)
                    : Colors.white.withValues(alpha: 0.75)),
        ),
        iconTheme: IconThemeData(color: ink, size: 17),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      ),
      segmentedButtonTheme: SegmentedButtonThemeData(
        style: ButtonStyle(
          shape: pill,
          side: WidgetStateProperty.all(BorderSide(color: hairline)),
          backgroundColor: WidgetStateProperty.resolveWith(
            (states) => states.contains(WidgetState.selected)
                ? ink
                : (isDark
                      ? Colors.white.withValues(alpha: 0.05)
                      : Colors.white.withValues(alpha: 0.7)),
          ),
          foregroundColor: WidgetStateProperty.resolveWith(
            (states) => states.contains(WidgetState.selected)
                ? (isDark ? Colors.black : Colors.white)
                : ink,
          ),
          iconColor: WidgetStateProperty.resolveWith(
            (states) => states.contains(WidgetState.selected)
                ? (isDark ? Colors.black : Colors.white)
                : ink,
          ),
          textStyle: WidgetStateProperty.all(
            const TextStyle(
              fontFamily: fontFamily,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected)
              ? (isDark ? Colors.black : Colors.white)
              : Colors.white,
        ),
        trackColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected)
              ? ink
              : (isDark ? const Color(0xFF39393D) : const Color(0xFFE3E3E8)),
        ),
        trackOutlineColor: WidgetStateProperty.all(Colors.transparent),
      ),
      checkboxTheme: CheckboxThemeData(
        shape: const CircleBorder(),
        side: BorderSide(color: scheme.outline, width: 1.6),
        fillColor: WidgetStateProperty.resolveWith(
          (states) =>
              states.contains(WidgetState.selected) ? ink : Colors.transparent,
        ),
        checkColor: WidgetStateProperty.all(
          isDark ? Colors.black : Colors.white,
        ),
      ),
      radioTheme: RadioThemeData(fillColor: WidgetStateProperty.all(ink)),
      progressIndicatorTheme: ProgressIndicatorThemeData(
        color: ink,
        linearTrackColor: isDark
            ? Colors.white.withValues(alpha: 0.10)
            : Colors.black.withValues(alpha: 0.07),
        circularTrackColor: isDark
            ? Colors.white.withValues(alpha: 0.10)
            : Colors.black.withValues(alpha: 0.07),
      ),
      sliderTheme: SliderThemeData(
        activeTrackColor: ink,
        thumbColor: ink,
        inactiveTrackColor: hairline,
      ),
      tabBarTheme: TabBarThemeData(
        labelColor: isDark ? Colors.black : Colors.white,
        unselectedLabelColor: secondaryInk,
        dividerColor: Colors.transparent,
        indicatorSize: TabBarIndicatorSize.tab,
        splashBorderRadius: BorderRadius.circular(99),
        indicator: BoxDecoration(
          color: ink,
          borderRadius: BorderRadius.circular(99),
        ),
        labelStyle: const TextStyle(
          fontFamily: fontFamily,
          fontWeight: FontWeight.w600,
          fontSize: 14,
        ),
        unselectedLabelStyle: const TextStyle(
          fontFamily: fontFamily,
          fontWeight: FontWeight.w600,
          fontSize: 14,
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: isDark
            ? const Color(0xFF1C1C1F)
            : Colors.white.withValues(alpha: 0.97),
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
        titleTextStyle: TextStyle(
          fontFamily: fontFamily,
          fontSize: 19,
          fontWeight: FontWeight.w700,
          letterSpacing: -0.4,
          color: ink,
        ),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: isDark ? const Color(0xFF151517) : Colors.white,
        surfaceTintColor: Colors.transparent,
        showDragHandle: true,
        dragHandleColor: scheme.outline,
        elevation: 0,
        modalBarrierColor: Colors.black.withValues(alpha: isDark ? 0.6 : 0.25),
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(30)),
        ),
      ),
      popupMenuTheme: PopupMenuThemeData(
        color: isDark ? const Color(0xFF1C1C1F) : Colors.white,
        surfaceTintColor: Colors.transparent,
        elevation: 8,
        shadowColor: Colors.black.withValues(alpha: 0.2),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        textStyle: TextStyle(
          fontFamily: fontFamily,
          fontWeight: FontWeight.w500,
          color: ink,
        ),
      ),
      menuTheme: MenuThemeData(
        style: MenuStyle(
          backgroundColor: WidgetStateProperty.all(
            isDark ? const Color(0xFF1C1C1F) : Colors.white,
          ),
          shape: WidgetStateProperty.all(
            RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
          ),
        ),
      ),
      datePickerTheme: DatePickerThemeData(
        backgroundColor: isDark ? const Color(0xFF1C1C1F) : Colors.white,
        surfaceTintColor: Colors.transparent,
        headerBackgroundColor: ink,
        headerForegroundColor: isDark ? Colors.black : Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
      ),
      timePickerTheme: TimePickerThemeData(
        backgroundColor: isDark ? const Color(0xFF1C1C1F) : Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
      ),
      dividerTheme: DividerThemeData(color: hairline, space: 1, thickness: 0.8),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: isDark ? const Color(0xFFF5F5F7) : LifeOSColors.ink,
        contentTextStyle: TextStyle(
          fontFamily: fontFamily,
          fontWeight: FontWeight.w500,
          color: isDark ? Colors.black : Colors.white,
        ),
        actionTextColor: isDark ? Colors.black : Colors.white,
        elevation: 0,
        insetPadding: const EdgeInsets.fromLTRB(16, 0, 16, 104),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      ),
      tooltipTheme: TooltipThemeData(
        decoration: BoxDecoration(
          color: isDark ? const Color(0xFFF5F5F7) : LifeOSColors.ink,
          borderRadius: BorderRadius.circular(10),
        ),
        textStyle: TextStyle(
          fontFamily: fontFamily,
          color: isDark ? Colors.black : Colors.white,
          fontSize: 12,
        ),
      ),
      expansionTileTheme: const ExpansionTileThemeData(
        shape: Border(),
        collapsedShape: Border(),
      ),
    );
  }
}

/// iOS-like scrolling everywhere: bouncing edges, no Android glow.
class LifeOSScrollBehavior extends MaterialScrollBehavior {
  const LifeOSScrollBehavior();

  @override
  ScrollPhysics getScrollPhysics(BuildContext context) =>
      const BouncingScrollPhysics(parent: AlwaysScrollableScrollPhysics());

  @override
  Widget buildOverscrollIndicator(
    BuildContext context,
    Widget child,
    ScrollableDetails details,
  ) => child;
}

/// Cupertino slide transitions (with the edge swipe-back gesture), where every
/// page carries its own opaque ambient background so pages never show through
/// one another mid-transition.
class GlassPageTransitionsBuilder extends PageTransitionsBuilder {
  const GlassPageTransitionsBuilder();

  static const _cupertino = CupertinoPageTransitionsBuilder();

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    return _cupertino.buildTransitions(
      route,
      context,
      animation,
      secondaryAnimation,
      AmbientBackground(child: child),
    );
  }
}
