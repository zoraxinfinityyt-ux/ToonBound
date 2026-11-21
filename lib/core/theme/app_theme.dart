import 'package:flutter/cupertino.dart' show CupertinoPageTransitionsBuilder;
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import 'tokens.dart';

/// Typography roles:
///  * Anton — condensed poster display (hero titles, big numbers)
///  * Manrope — UI & body text
///  * Noto Sans JP — kicker labels and native titles
class MvType {
  const MvType._();

  static TextStyle display(Color c, {double size = 40}) =>
      GoogleFonts.anton(fontSize: size, height: 0.98, color: c, letterSpacing: 0.4);

  static TextStyle kicker(Color c) => GoogleFonts.notoSansJp(
        fontSize: 11,
        fontWeight: FontWeight.w700,
        letterSpacing: 2.2,
        color: c,
      );

  static TextStyle native(Color c, {double size = 13}) =>
      GoogleFonts.notoSansJp(fontSize: size, fontWeight: FontWeight.w500, color: c);
}

class AppTheme {
  const AppTheme._();

  /// Downloads (or reads from cache) every font weight the theme uses and
  /// waits for them, so the first frame is laid out with the real metrics.
  /// Without this, widgets measured with a fallback font (e.g. chips) can stay
  /// too narrow once the wider brand font arrives, clipping their labels.
  static Future<void> preloadFonts({Duration timeout = const Duration(seconds: 4)}) async {
    for (final w in const [FontWeight.w400, FontWeight.w500, FontWeight.w600, FontWeight.w700, FontWeight.w800]) {
      GoogleFonts.manrope(fontWeight: w);
    }
    GoogleFonts.anton();
    for (final w in const [FontWeight.w500, FontWeight.w700, FontWeight.w900]) {
      GoogleFonts.notoSansJp(fontWeight: w);
    }
    try {
      await GoogleFonts.pendingFonts().timeout(timeout);
    } catch (_) {
      // Offline or slow network: start anyway with fallback fonts.
    }
  }

  static ThemeData dark() => _build(MvColors.sumi, Brightness.dark);
  static ThemeData light() => _build(MvColors.washi, Brightness.light);

  static ThemeData _build(MvColors c, Brightness b) {
    final base = ThemeData(brightness: b, useMaterial3: true);
    final body = GoogleFonts.manropeTextTheme(base.textTheme).apply(
      bodyColor: c.ink,
      displayColor: c.ink,
    );
    final text = body.copyWith(
      headlineLarge: body.headlineLarge?.copyWith(fontWeight: FontWeight.w800, fontSize: 30, letterSpacing: -0.6),
      headlineMedium: body.headlineMedium?.copyWith(fontWeight: FontWeight.w800, fontSize: 24, letterSpacing: -0.4),
      headlineSmall: body.headlineSmall?.copyWith(fontWeight: FontWeight.w800, fontSize: 20, letterSpacing: -0.3),
      titleLarge: body.titleLarge?.copyWith(fontWeight: FontWeight.w800, fontSize: 18, letterSpacing: -0.2),
      titleMedium: body.titleMedium?.copyWith(fontWeight: FontWeight.w700, fontSize: 15),
      titleSmall: body.titleSmall?.copyWith(fontWeight: FontWeight.w700, fontSize: 13),
      bodyLarge: body.bodyLarge?.copyWith(fontSize: 15, height: 1.55),
      bodyMedium: body.bodyMedium?.copyWith(fontSize: 14, height: 1.5, color: c.ink),
      bodySmall: body.bodySmall?.copyWith(fontSize: 12, height: 1.4, color: c.inkMuted),
      labelLarge: body.labelLarge?.copyWith(fontWeight: FontWeight.w800, fontSize: 14, letterSpacing: 0.2),
      labelMedium: body.labelMedium?.copyWith(fontWeight: FontWeight.w700, fontSize: 12, color: c.inkMuted),
      labelSmall: body.labelSmall?.copyWith(fontWeight: FontWeight.w700, fontSize: 11, letterSpacing: 0.4, color: c.inkMuted),
    );

    final scheme = ColorScheme(
      brightness: b,
      primary: c.accent,
      onPrimary: c.onAccent,
      secondary: c.gold,
      onSecondary: c.bg,
      error: c.danger,
      onError: Colors.white,
      surface: c.surface,
      onSurface: c.ink,
      surfaceContainerHighest: c.surfaceHigh,
      surfaceContainerHigh: c.surfaceHigh,
      surfaceContainer: c.surface,
      surfaceContainerLow: c.surface,
      outline: c.line,
      outlineVariant: c.line,
    );

    OutlineInputBorder border(Color color, [double w = 1]) => OutlineInputBorder(
          borderRadius: Radii.r6,
          borderSide: BorderSide(color: color, width: w),
        );

    return base.copyWith(
      colorScheme: scheme,
      scaffoldBackgroundColor: c.bg,
      canvasColor: c.bg,
      textTheme: text,
      extensions: [c],
      splashFactory: InkSparkle.splashFactory,
      dividerTheme: DividerThemeData(color: c.line, thickness: 1, space: 1),
      appBarTheme: AppBarTheme(
        backgroundColor: c.bg,
        surfaceTintColor: Colors.transparent,
        foregroundColor: c.ink,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleTextStyle: text.titleLarge,
      ),
      iconTheme: IconThemeData(color: c.ink, size: 22),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: c.surface,
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
        hintStyle: text.bodyMedium?.copyWith(color: c.inkFaint),
        labelStyle: text.bodyMedium?.copyWith(color: c.inkMuted),
        floatingLabelStyle: text.bodyMedium?.copyWith(color: c.accent, fontWeight: FontWeight.w700),
        prefixIconColor: c.inkMuted,
        suffixIconColor: c.inkMuted,
        border: border(c.line),
        enabledBorder: border(c.line),
        focusedBorder: border(c.accent, 1.4),
        errorBorder: border(c.danger),
        focusedErrorBorder: border(c.danger, 1.4),
        errorStyle: text.bodySmall?.copyWith(color: c.danger),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: c.accent,
          foregroundColor: c.onAccent,
          disabledBackgroundColor: c.surfaceHigh,
          disabledForegroundColor: c.inkFaint,
          minimumSize: const Size(0, 48),
          padding: const EdgeInsets.symmetric(horizontal: 20),
          shape: const RoundedRectangleBorder(borderRadius: Radii.r6),
          textStyle: text.labelLarge,
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: c.ink,
          minimumSize: const Size(0, 48),
          padding: const EdgeInsets.symmetric(horizontal: 18),
          side: BorderSide(color: c.line),
          shape: const RoundedRectangleBorder(borderRadius: Radii.r6),
          textStyle: text.labelLarge,
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: c.accent,
          textStyle: text.labelLarge,
          shape: const RoundedRectangleBorder(borderRadius: Radii.r6),
        ),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: c.surface,
        selectedColor: c.accentSoft,
        side: BorderSide(color: c.line),
        labelStyle: text.labelMedium?.copyWith(color: c.ink),
        secondaryLabelStyle: text.labelMedium?.copyWith(color: c.accent),
        shape: const RoundedRectangleBorder(borderRadius: Radii.r4),
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
        checkmarkColor: c.accent,
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: c.surface,
        surfaceTintColor: Colors.transparent,
        showDragHandle: true,
        dragHandleColor: c.inkFaint,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(14)),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: c.surface,
        surfaceTintColor: Colors.transparent,
        shape: const RoundedRectangleBorder(borderRadius: Radii.r10),
        titleTextStyle: text.titleLarge,
        contentTextStyle: text.bodyMedium?.copyWith(color: c.inkMuted),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: c.ink,
        contentTextStyle: text.bodyMedium?.copyWith(color: c.bg, fontWeight: FontWeight.w600),
        actionTextColor: c.accent,
        shape: const RoundedRectangleBorder(borderRadius: Radii.r6),
      ),
      tabBarTheme: TabBarThemeData(
        labelColor: c.ink,
        unselectedLabelColor: c.inkFaint,
        labelStyle: text.titleSmall,
        unselectedLabelStyle: text.titleSmall,
        indicatorColor: c.accent,
        indicatorSize: TabBarIndicatorSize.label,
        dividerColor: c.line,
        tabAlignment: TabAlignment.start,
        overlayColor: WidgetStatePropertyAll(c.accentSoft),
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(color: c.accent, linearTrackColor: c.surfaceHigh),
      sliderTheme: SliderThemeData(
        activeTrackColor: c.accent,
        inactiveTrackColor: c.surfaceHigh,
        thumbColor: c.accent,
        overlayColor: c.accentSoft,
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? c.onAccent : c.inkMuted),
        trackColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? c.accent : c.surfaceHigh),
        trackOutlineColor: WidgetStatePropertyAll(c.line),
      ),
      segmentedButtonTheme: SegmentedButtonThemeData(
        style: ButtonStyle(
          backgroundColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? c.accentSoft : Colors.transparent),
          foregroundColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? c.accent : c.inkMuted),
          side: WidgetStatePropertyAll(BorderSide(color: c.line)),
          shape: const WidgetStatePropertyAll(RoundedRectangleBorder(borderRadius: Radii.r6)),
          textStyle: WidgetStatePropertyAll(text.labelLarge),
        ),
      ),
      popupMenuTheme: PopupMenuThemeData(
        color: c.surfaceHigh,
        surfaceTintColor: Colors.transparent,
        shape: const RoundedRectangleBorder(borderRadius: Radii.r6),
        textStyle: text.bodyMedium,
      ),
      pageTransitionsTheme: const PageTransitionsTheme(builders: {
        TargetPlatform.android: FadeForwardsPageTransitionsBuilder(),
        TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
        TargetPlatform.windows: FadeForwardsPageTransitionsBuilder(),
        TargetPlatform.macOS: CupertinoPageTransitionsBuilder(),
        TargetPlatform.linux: FadeForwardsPageTransitionsBuilder(),
      }),
    );
  }
}
