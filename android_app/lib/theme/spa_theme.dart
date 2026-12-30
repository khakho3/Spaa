import 'package:flutter/material.dart';

abstract final class SpaColors {
  static const forest = Color(0xFF123F32);
  static const deepForest = Color(0xFF0A2C24);
  static const leaf = Color(0xFF43A87B);
  static const gold = Color(0xFFE7B85A);
  static const background = Color(0xFF0B0C10);
  static const surface = Color(0xFF17191E);
  static const raisedSurface = Color(0xFF202329);
  static const ink = Color(0xFFF3F3F0);
  static const muted = Color(0xFFA5A7AF);
  static const line = Color(0xFF34363E);
}

/// The green and gold of the lobby, the table screens, and the match.
abstract final class TableColors {
  static const green = Color(0xFF063D31);
  static const gold = Color(0xFFFFC21C);
  static const muted = Color(0xFFA9C9BC);
  static const panel = Color(0xFF073426);
  static const input = Color(0xFF05271F);
  static const line = Color(0xFF1E624A);
  static const danger = Color(0xFFB8353B);
}

abstract final class SpaTheme {
  static ThemeData get dark {
    final scheme =
        ColorScheme.fromSeed(
          seedColor: SpaColors.leaf,
          brightness: Brightness.dark,
        ).copyWith(
          primary: SpaColors.gold,
          onPrimary: SpaColors.deepForest,
          secondary: SpaColors.leaf,
          onSecondary: SpaColors.deepForest,
          surface: SpaColors.surface,
          onSurface: SpaColors.ink,
          error: const Color(0xFFFF827A),
          outline: SpaColors.line,
        );

    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      colorScheme: scheme,
      scaffoldBackgroundColor: SpaColors.background,
      fontFamily: 'Roboto',
      appBarTheme: const AppBarTheme(
        backgroundColor: SpaColors.background,
        foregroundColor: SpaColors.ink,
        elevation: 0,
        centerTitle: false,
      ),
      textTheme: const TextTheme(
        headlineMedium: TextStyle(
          color: SpaColors.ink,
          fontSize: 30,
          fontWeight: FontWeight.w800,
          height: 1.12,
          letterSpacing: -0.7,
        ),
        titleLarge: TextStyle(
          color: SpaColors.ink,
          fontSize: 20,
          fontWeight: FontWeight.w700,
          letterSpacing: -0.3,
        ),
        titleMedium: TextStyle(
          color: SpaColors.ink,
          fontSize: 16,
          fontWeight: FontWeight.w700,
        ),
        bodyLarge: TextStyle(color: SpaColors.ink, fontSize: 16, height: 1.45),
        bodyMedium: TextStyle(
          color: SpaColors.muted,
          fontSize: 14,
          height: 1.4,
        ),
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
          foregroundColor: SpaColors.gold,
          minimumSize: const Size(0, 54),
          side: const BorderSide(color: SpaColors.line),
          textStyle: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
        ),
      ),
      segmentedButtonTheme: SegmentedButtonThemeData(
        style: SegmentedButton.styleFrom(
          selectedBackgroundColor: TableColors.gold,
          selectedForegroundColor: TableColors.input,
          foregroundColor: SpaColors.ink,
          side: const BorderSide(color: TableColors.line),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: SpaColors.surface,
        hintStyle: const TextStyle(color: SpaColors.muted),
        labelStyle: const TextStyle(color: SpaColors.muted),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 18,
          vertical: 18,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(color: SpaColors.line),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(color: SpaColors.line),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(color: SpaColors.gold, width: 1.5),
        ),
      ),
      dividerTheme: const DividerThemeData(color: SpaColors.line),
      snackBarTheme: const SnackBarThemeData(
        backgroundColor: SpaColors.raisedSurface,
        contentTextStyle: TextStyle(color: SpaColors.ink),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }
}
