import 'package:flutter/material.dart';

/// Brand colours that look the same in the light and the dark mode.
abstract final class SpaColors {
  static const forest = Color(0xFF123F32);
  static const deepForest = Color(0xFF0A2C24);
  static const leaf = Color(0xFF43A87B);
  static const gold = Color(0xFFE7B85A);
}

/// The colours of the wooden table, and of everything gold with green on it. They
/// look the same in both modes. For what changes, see [SpaPalette].
abstract final class TableColors {
  static const green = Color(0xFF063D31);
  static const gold = Color(0xFFFFC21C);
  static const input = Color(0xFF05271F);
  static const danger = Color(0xFFB8353B);
  static const dangerLine = Color(0xFFC34D50);
}

/// The colours that differ between the light and the dark mode. Read them with
/// `context.spa`.
@immutable
class SpaPalette extends ThemeExtension<SpaPalette> {
  const SpaPalette({
    required this.page,
    required this.pageGlow,
    required this.panel,
    required this.card,
    required this.option,
    required this.optionSelected,
    required this.row,
    required this.well,
    required this.highlight,
    required this.line,
    required this.ring,
    required this.accentLine,
    required this.text,
    required this.muted,
    required this.accent,
    required this.positive,
    required this.negative,
    required this.meterStart,
    required this.meterEnd,
  });

  static const dark = SpaPalette(
    page: Color(0xFF063D31),
    pageGlow: Color(0xFF0B5643),
    panel: Color(0xFF073426),
    card: Color(0xFF123F32),
    option: Color(0xFF0A382D),
    optionSelected: Color(0xFF0D4F3E),
    row: Color(0xFF052F27),
    well: Color(0xFF05271F),
    highlight: Color(0xFF173B2B),
    line: Color(0xFF1E624A),
    ring: Color(0xFF3C705B),
    accentLine: Color(0xFF8A6517),
    text: Color(0xFFFFFFFF),
    muted: Color(0xFFA9C9BC),
    accent: Color(0xFFFFC21C),
    positive: Color(0xFF6FDCA9),
    negative: Color(0xFFFF8D8F),
    meterStart: Color(0xFFD99B16),
    meterEnd: Color(0xFFFFC21C),
  );

  static const light = SpaPalette(
    page: Color(0xFFF4EEDF),
    pageGlow: Color(0xFFFFFBF0),
    panel: Color(0xFFFFFCF5),
    card: Color(0xFFFFFCF5),
    option: Color(0xFFFFFCF5),
    optionSelected: Color(0xFFFFF1C9),
    row: Color(0xFFF3ECDC),
    well: Color(0xFFEBE2CE),
    highlight: Color(0xFFFFF3D3),
    line: Color(0xFFD8CCB0),
    ring: Color(0xFFB4A787),
    accentLine: Color(0xFFC79A33),
    text: Color(0xFF15332A),
    muted: Color(0xFF4A6458),
    accent: Color(0xFF805200),
    positive: Color(0xFF12704A),
    negative: Color(0xFFB3262E),
    meterStart: Color(0xFF9C6700),
    meterEnd: Color(0xFFC98A0C),
  );

  /// Behind everything, and brighter in the middle of a match.
  final Color page;
  final Color pageGlow;

  /// Surfaces that hold content.
  final Color panel;
  final Color card;

  /// Something to choose, and the one that is chosen.
  final Color option;
  final Color optionSelected;

  /// A line in a list, or a bar.
  final Color row;

  /// Sunk into a panel: a meter's track, or the box around a code.
  final Color well;

  /// Good news, or something that needs attention.
  final Color highlight;

  final Color line;
  final Color ring;
  final Color accentLine;

  final Color text;
  final Color muted;

  /// Gold that can be read on every surface above. To fill a button with gold, use
  /// [TableColors.gold] with [TableColors.green] on it.
  final Color accent;
  final Color positive;
  final Color negative;

  final Color meterStart;
  final Color meterEnd;

  /// The two palettes above are the only ones, so there is nothing to vary.
  @override
  SpaPalette copyWith() => this;

  @override
  SpaPalette lerp(SpaPalette? other, double t) {
    if (other == null) return this;
    Color mix(Color a, Color b) => Color.lerp(a, b, t)!;
    return SpaPalette(
      page: mix(page, other.page),
      pageGlow: mix(pageGlow, other.pageGlow),
      panel: mix(panel, other.panel),
      card: mix(card, other.card),
      option: mix(option, other.option),
      optionSelected: mix(optionSelected, other.optionSelected),
      row: mix(row, other.row),
      well: mix(well, other.well),
      highlight: mix(highlight, other.highlight),
      line: mix(line, other.line),
      ring: mix(ring, other.ring),
      accentLine: mix(accentLine, other.accentLine),
      text: mix(text, other.text),
      muted: mix(muted, other.muted),
      accent: mix(accent, other.accent),
      positive: mix(positive, other.positive),
      negative: mix(negative, other.negative),
      meterStart: mix(meterStart, other.meterStart),
      meterEnd: mix(meterEnd, other.meterEnd),
    );
  }
}

extension SpaPaletteContext on BuildContext {
  SpaPalette get spa =>
      Theme.of(this).extension<SpaPalette>() ?? SpaPalette.dark;
}

abstract final class SpaTheme {
  static final ThemeData dark = _build(
    brightness: Brightness.dark,
    palette: SpaPalette.dark,
    background: const Color(0xFF0B0C10),
    surface: const Color(0xFF17191E),
    raisedSurface: const Color(0xFF202329),
    ink: const Color(0xFFF3F3F0),
    muted: const Color(0xFFA5A7AF),
    line: const Color(0xFF34363E),
    accent: SpaColors.gold,
    onAccent: SpaColors.deepForest,
    error: const Color(0xFFFF827A),
    onError: SpaColors.deepForest,
  );

  static final ThemeData light = _build(
    brightness: Brightness.light,
    palette: SpaPalette.light,
    background: SpaPalette.light.page,
    surface: SpaPalette.light.panel,
    raisedSurface: SpaPalette.light.panel,
    ink: SpaPalette.light.text,
    muted: SpaPalette.light.muted,
    line: SpaPalette.light.line,
    accent: SpaPalette.light.accent,
    onAccent: Colors.white,
    error: SpaPalette.light.negative,
    onError: Colors.white,
  );

  static ThemeData _build({
    required Brightness brightness,
    required SpaPalette palette,
    required Color background,
    required Color surface,
    required Color raisedSurface,
    required Color ink,
    required Color muted,
    required Color line,
    required Color accent,
    required Color onAccent,
    required Color error,
    required Color onError,
  }) {
    final scheme =
        ColorScheme.fromSeed(
          seedColor: SpaColors.leaf,
          brightness: brightness,
        ).copyWith(
          primary: accent,
          onPrimary: onAccent,
          secondary: SpaColors.leaf,
          onSecondary: SpaColors.deepForest,
          surface: surface,
          onSurface: ink,
          onSurfaceVariant: muted,
          surfaceContainerHigh: raisedSurface,
          error: error,
          onError: onError,
          outline: line,
        );
    OutlineInputBorder inputBorder(Color color, [double width = 1]) =>
        OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: BorderSide(color: color, width: width),
        );

    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      colorScheme: scheme,
      extensions: [palette],
      scaffoldBackgroundColor: background,
      fontFamily: 'Roboto',
      appBarTheme: AppBarTheme(
        backgroundColor: background,
        foregroundColor: ink,
        elevation: 0,
        centerTitle: false,
      ),
      textTheme: TextTheme(
        headlineMedium: TextStyle(
          color: ink,
          fontSize: 30,
          fontWeight: FontWeight.w800,
          height: 1.12,
          letterSpacing: -0.7,
        ),
        titleLarge: TextStyle(
          color: ink,
          fontSize: 20,
          fontWeight: FontWeight.w700,
          letterSpacing: -0.3,
        ),
        titleMedium: TextStyle(
          color: ink,
          fontSize: 16,
          fontWeight: FontWeight.w700,
        ),
        bodyLarge: TextStyle(color: ink, fontSize: 16, height: 1.45),
        bodyMedium: TextStyle(color: muted, fontSize: 14, height: 1.4),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: SpaColors.gold,
          foregroundColor: SpaColors.deepForest,
          minimumSize: const Size(0, 54),
          textStyle: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: accent,
          minimumSize: const Size(0, 54),
          side: BorderSide(color: line),
          textStyle: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
        ),
      ),
      segmentedButtonTheme: SegmentedButtonThemeData(
        style: SegmentedButton.styleFrom(side: BorderSide(color: palette.line))
            .copyWith(
              // A guest cannot change the table's mode, but must see which one it is.
              backgroundColor: WidgetStateProperty.resolveWith(
                (states) => !states.contains(WidgetState.selected)
                    ? null
                    : states.contains(WidgetState.disabled)
                    ? TableColors.gold.withValues(alpha: 0.7)
                    : TableColors.gold,
              ),
              foregroundColor: WidgetStateProperty.resolveWith(
                (states) => states.contains(WidgetState.selected)
                    ? TableColors.input
                    : states.contains(WidgetState.disabled)
                    ? palette.muted
                    : ink,
              ),
            ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: surface,
        hintStyle: TextStyle(color: muted),
        labelStyle: TextStyle(color: muted),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 18,
          vertical: 18,
        ),
        border: inputBorder(line),
        enabledBorder: inputBorder(line),
        focusedBorder: inputBorder(accent, 1.5),
      ),
      dividerTheme: DividerThemeData(color: line),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: raisedSurface,
        contentTextStyle: TextStyle(color: ink),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }
}
