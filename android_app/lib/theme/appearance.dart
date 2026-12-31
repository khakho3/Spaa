import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Light, dark, or whatever the phone uses. Remembered on this phone.
abstract final class SpaAppearance {
  static const _key = 'spa_appearance';

  static final ValueNotifier<ThemeMode> mode = ValueNotifier(ThemeMode.system);

  static Future<void> load() async {
    try {
      final preferences = await SharedPreferences.getInstance();
      final saved = preferences.getString(_key);
      mode.value = ThemeMode.values.asNameMap()[saved] ?? ThemeMode.system;
    } catch (_) {
      // The app must open even if the preference store is unavailable.
    }
  }

  static Future<void> choose(ThemeMode choice) async {
    mode.value = choice;
    final preferences = await SharedPreferences.getInstance();
    await preferences.setString(_key, choice.name);
  }

  /// Swaps what is on the screen now for the other one.
  static Future<void> toggle(BuildContext context) => choose(
    Theme.of(context).brightness == Brightness.dark
        ? ThemeMode.light
        : ThemeMode.dark,
  );
}

/// Keeps the phone's own clock, battery, and navigation buttons readable.
class SystemBars extends StatelessWidget {
  const SystemBars({required this.child, super.key});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final icons = isDark ? Brightness.light : Brightness.dark;
    return AnnotatedRegion(
      value: SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: icons,
        statusBarBrightness: theme.brightness,
        systemNavigationBarColor: theme.scaffoldBackgroundColor,
        systemNavigationBarIconBrightness: icons,
      ),
      child: child,
    );
  }
}
