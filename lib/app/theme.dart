import 'package:material_ui/material_ui.dart';

/// Design tokens for the "Tactile ScratchPaper" light and dark palettes.
@immutable
class ScratchPaperColors extends ThemeExtension<ScratchPaperColors> {
  const ScratchPaperColors({
    required this.paperBackground,
    required this.headerSurface,
    required this.ruleLine,
    required this.marginAccent,
    required this.inkPrimary,
    required this.inkSecondary,
    required this.brandPrimary,
    required this.leaderGold,
    required this.keypadSurface,
    required this.keySurface,
    required this.operatorSurface,
    required this.destructive,
  });

  final Color paperBackground;
  final Color headerSurface;
  final Color ruleLine;
  final Color marginAccent;
  final Color inkPrimary;
  final Color inkSecondary;
  final Color brandPrimary;
  final Color leaderGold;
  final Color keypadSurface;
  final Color keySurface;
  final Color operatorSurface;
  final Color destructive;

  static const ScratchPaperColors light = ScratchPaperColors(
    paperBackground: Color(0xFFFAF8F3),
    headerSurface: Color(0xFFF2EFE7),
    ruleLine: Color(0xFFE3DDD1),
    marginAccent: Color(0x4DD97C73), // #D97C73 @ 30% alpha
    inkPrimary: Color(0xFF1C1F24),
    inkSecondary: Color(0xFF636973),
    brandPrimary: Color(0xFF2B6CB0),
    leaderGold: Color(0xFFC78D1E),
    keypadSurface: Color(0xFFEFECE4),
    keySurface: Color(0xFFFFFFFF),
    operatorSurface: Color(0xFFE4DFD3),
    destructive: Color(0xFFC53030),
  );

  static const ScratchPaperColors dark = ScratchPaperColors(
    paperBackground: Color(0xFF16181B),
    headerSurface: Color(0xFF1E2126),
    ruleLine: Color(0xFF2B3038),
    marginAccent: Color(0x667D4440), // #7D4440 @ 40% alpha
    inkPrimary: Color(0xFFF2EFE9),
    inkSecondary: Color(0xFF9BA1AB),
    brandPrimary: Color(0xFF63A4FF),
    leaderGold: Color(0xFFE5B54A),
    keypadSurface: Color(0xFF1B1E23),
    keySurface: Color(0xFF282C34),
    operatorSurface: Color(0xFF343A46),
    destructive: Color(0xFFF56565),
  );

  static ScratchPaperColors of(BuildContext context) {
    return Theme.of(context).extension<ScratchPaperColors>() ?? light;
  }

  @override
  ScratchPaperColors copyWith({
    Color? paperBackground,
    Color? headerSurface,
    Color? ruleLine,
    Color? marginAccent,
    Color? inkPrimary,
    Color? inkSecondary,
    Color? brandPrimary,
    Color? leaderGold,
    Color? keypadSurface,
    Color? keySurface,
    Color? operatorSurface,
    Color? destructive,
  }) {
    return ScratchPaperColors(
      paperBackground: paperBackground ?? this.paperBackground,
      headerSurface: headerSurface ?? this.headerSurface,
      ruleLine: ruleLine ?? this.ruleLine,
      marginAccent: marginAccent ?? this.marginAccent,
      inkPrimary: inkPrimary ?? this.inkPrimary,
      inkSecondary: inkSecondary ?? this.inkSecondary,
      brandPrimary: brandPrimary ?? this.brandPrimary,
      leaderGold: leaderGold ?? this.leaderGold,
      keypadSurface: keypadSurface ?? this.keypadSurface,
      keySurface: keySurface ?? this.keySurface,
      operatorSurface: operatorSurface ?? this.operatorSurface,
      destructive: destructive ?? this.destructive,
    );
  }

  @override
  ScratchPaperColors lerp(ThemeExtension<ScratchPaperColors>? other, double t) {
    if (other is! ScratchPaperColors) return this;
    return ScratchPaperColors(
      paperBackground: Color.lerp(paperBackground, other.paperBackground, t)!,
      headerSurface: Color.lerp(headerSurface, other.headerSurface, t)!,
      ruleLine: Color.lerp(ruleLine, other.ruleLine, t)!,
      marginAccent: Color.lerp(marginAccent, other.marginAccent, t)!,
      inkPrimary: Color.lerp(inkPrimary, other.inkPrimary, t)!,
      inkSecondary: Color.lerp(inkSecondary, other.inkSecondary, t)!,
      brandPrimary: Color.lerp(brandPrimary, other.brandPrimary, t)!,
      leaderGold: Color.lerp(leaderGold, other.leaderGold, t)!,
      keypadSurface: Color.lerp(keypadSurface, other.keypadSurface, t)!,
      keySurface: Color.lerp(keySurface, other.keySurface, t)!,
      operatorSurface: Color.lerp(operatorSurface, other.operatorSurface, t)!,
      destructive: Color.lerp(destructive, other.destructive, t)!,
    );
  }
}

/// Tabular numeral styles shared across the scorepad and keypad.
class ScratchPaperTextStyles {
  const ScratchPaperTextStyles._();

  static const List<FontFeature> tabular = [FontFeature.tabularFigures()];

  static TextStyle runningTotal(ScratchPaperColors c) => TextStyle(
        fontSize: 28,
        fontWeight: FontWeight.w700,
        color: c.inkPrimary,
        fontFeatures: tabular,
        height: 1.1,
      );

  static TextStyle playerName(ScratchPaperColors c) => TextStyle(
        fontSize: 14,
        fontWeight: FontWeight.w600,
        color: c.inkPrimary,
        height: 1.2,
      );

  static TextStyle cellScore(ScratchPaperColors c) => TextStyle(
        fontSize: 19,
        fontWeight: FontWeight.w500,
        color: c.inkPrimary,
        fontFeatures: tabular,
        height: 1.15,
      );

  static TextStyle cellSubtext(ScratchPaperColors c) => TextStyle(
        fontSize: 11,
        fontWeight: FontWeight.w400,
        color: c.inkSecondary,
        fontFeatures: tabular,
        height: 1.15,
      );

  static TextStyle roundNumber(ScratchPaperColors c) => TextStyle(
        fontSize: 12,
        fontWeight: FontWeight.w500,
        color: c.inkSecondary,
        fontFeatures: tabular,
      );

  static TextStyle keypadReadout(ScratchPaperColors c) => TextStyle(
        fontSize: 32,
        fontWeight: FontWeight.w700,
        color: c.inkPrimary,
        fontFeatures: tabular,
        height: 1.1,
      );
}

ThemeData buildScratchPaperTheme({required Brightness brightness}) {
  final isDark = brightness == Brightness.dark;
  final palette = isDark ? ScratchPaperColors.dark : ScratchPaperColors.light;

  final colorScheme = ColorScheme(
    brightness: brightness,
    primary: palette.brandPrimary,
    onPrimary: isDark ? const Color(0xFF0E1B2E) : Colors.white,
    secondary: palette.leaderGold,
    onSecondary: isDark ? const Color(0xFF1F1605) : Colors.white,
    error: palette.destructive,
    onError: Colors.white,
    surface: palette.paperBackground,
    onSurface: palette.inkPrimary,
    onSurfaceVariant: palette.inkSecondary,
    outline: palette.ruleLine,
    outlineVariant: palette.ruleLine,
    surfaceContainerHighest: palette.headerSurface,
  );

  return ThemeData(
    useMaterial3: true,
    brightness: brightness,
    colorScheme: colorScheme,
    scaffoldBackgroundColor: palette.paperBackground,
    dividerColor: palette.ruleLine,
    dividerTheme: DividerThemeData(
      color: palette.ruleLine,
      thickness: 1,
      space: 1,
    ),
    appBarTheme: AppBarTheme(
      backgroundColor: palette.paperBackground,
      foregroundColor: palette.inkPrimary,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: false,
      titleTextStyle: TextStyle(
        fontSize: 20,
        fontWeight: FontWeight.w700,
        color: palette.inkPrimary,
        letterSpacing: -0.2,
      ),
    ),
    floatingActionButtonTheme: FloatingActionButtonThemeData(
      backgroundColor: palette.brandPrimary,
      foregroundColor: isDark ? const Color(0xFF0E1B2E) : Colors.white,
      elevation: 3,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
      ),
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: palette.paperBackground,
      surfaceTintColor: Colors.transparent,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: isDark ? const Color(0xFF2E333D) : const Color(0xFF1C1F24),
      contentTextStyle: const TextStyle(color: Color(0xFFF2EFE9)),
      actionTextColor: palette.brandPrimary,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
    ),
    popupMenuTheme: PopupMenuThemeData(
      color: isDark ? const Color(0xFF252930) : Colors.white,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: palette.ruleLine),
      ),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: isDark ? const Color(0xFF252930) : palette.paperBackground,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
    ),
    extensions: [palette],
  );
}
