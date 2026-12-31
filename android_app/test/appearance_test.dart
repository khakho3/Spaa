import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ghanaian_spa/screens/profile_screen.dart';
import 'package:ghanaian_spa/theme/appearance.dart';
import 'package:ghanaian_spa/theme/spa_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

double contrast(Color a, Color b) {
  final (first, second) = (a.computeLuminance(), b.computeLuminance());
  return (math.max(first, second) + 0.05) / (math.min(first, second) + 0.05);
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    SpaAppearance.mode.value = ThemeMode.system;
  });

  for (final (name, theme) in [
    ('light', SpaTheme.light),
    ('dark', SpaTheme.dark),
  ]) {
    test('text can be read on every surface of the $name mode', () {
      final spa = theme.extension<SpaPalette>()!;
      final surfaces = {
        'page': spa.page,
        'pageGlow': spa.pageGlow,
        'panel': spa.panel,
        'card': spa.card,
        'option': spa.option,
        'optionSelected': spa.optionSelected,
        'row': spa.row,
        'well': spa.well,
        'highlight': spa.highlight,
      };
      final inks = {
        'text': spa.text,
        'muted': spa.muted,
        'accent': spa.accent,
        'positive': spa.positive,
      };
      for (final MapEntry(key: surface, value: background)
          in surfaces.entries) {
        for (final MapEntry(key: ink, value: color) in inks.entries) {
          expect(
            contrast(color, background),
            greaterThanOrEqualTo(4.5),
            reason: '$ink on $surface',
          );
        }
      }
      expect(contrast(spa.negative, spa.page), greaterThanOrEqualTo(4.5));
      expect(contrast(spa.negative, spa.row), greaterThanOrEqualTo(4.5));

      final scheme = theme.colorScheme;
      for (final ink in [
        scheme.primary,
        scheme.onSurface,
        scheme.onSurfaceVariant,
      ]) {
        expect(
          contrast(ink, theme.scaffoldBackgroundColor),
          greaterThanOrEqualTo(4.5),
        );
        expect(contrast(ink, scheme.surface), greaterThanOrEqualTo(4.5));
      }
      expect(contrast(scheme.onError, scheme.error), greaterThanOrEqualTo(4.5));
    });
  }

  testWidgets('the choice applies at once and is remembered', (tester) async {
    await tester.pumpWidget(
      ValueListenableBuilder(
        valueListenable: SpaAppearance.mode,
        builder: (context, mode, _) => MaterialApp(
          theme: SpaTheme.light,
          darkTheme: SpaTheme.dark,
          themeMode: mode,
          home: const ProfileScreen(server: null),
        ),
      ),
    );
    Color? page() =>
        tester.widget<Scaffold>(find.byType(Scaffold)).backgroundColor;

    // The test phone uses the light mode.
    expect(page(), SpaPalette.light.page);
    await tester.tap(find.text('Dark'));
    await tester.pumpAndSettle();
    expect(page(), SpaPalette.dark.page);

    SpaAppearance.mode.value = ThemeMode.system;
    await SpaAppearance.load();
    expect(SpaAppearance.mode.value, ThemeMode.dark);
  });

  test('an unknown saved choice falls back to the phone', () async {
    SharedPreferences.setMockInitialValues({'spa_appearance': 'sepia'});
    await SpaAppearance.load();
    expect(SpaAppearance.mode.value, ThemeMode.system);
  });
}
