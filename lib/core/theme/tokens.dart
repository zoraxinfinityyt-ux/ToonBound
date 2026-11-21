import 'package:flutter/material.dart';

/// Spacing scale (4pt grid). Use these instead of magic numbers.
class Space {
  const Space._();
  static const xxs = 2.0;
  static const xs = 4.0;
  static const sm = 8.0;
  static const md = 12.0;
  static const lg = 16.0;
  static const xl = 24.0;
  static const xxl = 32.0;
  static const xxxl = 48.0;

  /// Horizontal page gutter.
  static const gutter = 20.0;
}

/// Corner radii — MangaVerse uses tight, panel-like corners, not pills.
class Radii {
  const Radii._();
  static const sm = 4.0;
  static const md = 6.0;
  static const lg = 10.0;
  static const r4 = BorderRadius.all(Radius.circular(sm));
  static const r6 = BorderRadius.all(Radius.circular(md));
  static const r10 = BorderRadius.all(Radius.circular(lg));
}

class Motion {
  const Motion._();
  static const fast = Duration(milliseconds: 140);
  static const base = Duration(milliseconds: 220);
  static const slow = Duration(milliseconds: 380);
  static const curve = Curves.easeOutCubic;
}

/// Semantic color tokens. Two palettes: "Sumi" (ink, dark) and "Washi" (paper, light).
@immutable
class MvColors extends ThemeExtension<MvColors> {
  const MvColors({
    required this.bg,
    required this.surface,
    required this.surfaceHigh,
    required this.line,
    required this.ink,
    required this.inkMuted,
    required this.inkFaint,
    required this.accent,
    required this.onAccent,
    required this.accentSoft,
    required this.gold,
    required this.success,
    required this.danger,
    required this.reading,
    required this.wantToRead,
    required this.completed,
    required this.dropped,
    required this.scrim,
  });

  final Color bg;
  final Color surface;
  final Color surfaceHigh;
  final Color line;
  final Color ink;
  final Color inkMuted;
  final Color inkFaint;

  /// Vermilion — the hanko seal red. Used sparingly for primary actions & highlights.
  final Color accent;
  final Color onAccent;
  final Color accentSoft;

  /// Ratings.
  final Color gold;
  final Color success;
  final Color danger;

  // Library status colors.
  final Color reading;
  final Color wantToRead;
  final Color completed;
  final Color dropped;

  final Color scrim;

  static const sumi = MvColors(
    bg: Color(0xFF0C0C10),
    surface: Color(0xFF15151B),
    surfaceHigh: Color(0xFF1F1F27),
    line: Color(0xFF2B2B35),
    ink: Color(0xFFF3EFE6),
    inkMuted: Color(0xFFA6A3AF),
    inkFaint: Color(0xFF6B6975),
    accent: Color(0xFFFF4B36),
    onAccent: Color(0xFF140504),
    accentSoft: Color(0x33FF4B36),
    gold: Color(0xFFF6C453),
    success: Color(0xFF4ED6A0),
    danger: Color(0xFFFF6B6B),
    reading: Color(0xFF5AB2FF),
    wantToRead: Color(0xFFF6C453),
    completed: Color(0xFF4ED6A0),
    dropped: Color(0xFF8A8794),
    scrim: Color(0xCC0C0C10),
  );

  static const washi = MvColors(
    bg: Color(0xFFF6F2EA),
    surface: Color(0xFFFFFCF6),
    surfaceHigh: Color(0xFFEDE7DC),
    line: Color(0xFFDCD4C6),
    ink: Color(0xFF16151A),
    inkMuted: Color(0xFF5D5A64),
    inkFaint: Color(0xFF99949F),
    accent: Color(0xFFD9301E),
    onAccent: Color(0xFFFFFFFF),
    accentSoft: Color(0x22D9301E),
    gold: Color(0xFFB7820F),
    success: Color(0xFF13885A),
    danger: Color(0xFFC62828),
    reading: Color(0xFF1F6FC2),
    wantToRead: Color(0xFFAE7A06),
    completed: Color(0xFF13885A),
    dropped: Color(0xFF7A7682),
    scrim: Color(0xCCF6F2EA),
  );

  @override
  MvColors copyWith() => this;

  @override
  MvColors lerp(MvColors? other, double t) {
    if (other == null) return this;
    Color l(Color a, Color b) => Color.lerp(a, b, t)!;
    return MvColors(
      bg: l(bg, other.bg),
      surface: l(surface, other.surface),
      surfaceHigh: l(surfaceHigh, other.surfaceHigh),
      line: l(line, other.line),
      ink: l(ink, other.ink),
      inkMuted: l(inkMuted, other.inkMuted),
      inkFaint: l(inkFaint, other.inkFaint),
      accent: l(accent, other.accent),
      onAccent: l(onAccent, other.onAccent),
      accentSoft: l(accentSoft, other.accentSoft),
      gold: l(gold, other.gold),
      success: l(success, other.success),
      danger: l(danger, other.danger),
      reading: l(reading, other.reading),
      wantToRead: l(wantToRead, other.wantToRead),
      completed: l(completed, other.completed),
      dropped: l(dropped, other.dropped),
      scrim: l(scrim, other.scrim),
    );
  }
}

extension MvThemeX on BuildContext {
  MvColors get mv => Theme.of(this).extension<MvColors>()!;
  TextTheme get text => Theme.of(this).textTheme;
}
