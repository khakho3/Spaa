import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../services/phone_bridge.dart';

/// Named after the files in android/app/src/main/res/raw.
enum SpaSound {
  riffle,
  slap,
  whoosh,
  thud,
  deal,
  turn,
  tick,
  trick,
  dry,
  match,
  lost,
}

/// Sound and vibration, switched on and off together.
abstract final class SpaFeedback {
  static const _key = 'spa_sound';

  static final ValueNotifier<bool> isOn = ValueNotifier(true);

  static Future<void> load() async {
    final preferences = await SharedPreferences.getInstance();
    isOn.value = preferences.getBool(_key) ?? true;
  }

  static Future<void> toggle() async {
    isOn.value = !isOn.value;
    final preferences = await SharedPreferences.getInstance();
    await preferences.setBool(_key, isOn.value);
  }

  static bool get _isInBackground =>
      switch (WidgetsBinding.instance.lifecycleState) {
        AppLifecycleState.hidden ||
        AppLifecycleState.paused ||
        AppLifecycleState.detached => true,
        _ => false,
      };

  static void play(SpaSound sound) {
    if (!isOn.value || _isInBackground) return;
    PhoneBridge.playSound(sound.name);
    switch (sound) {
      case SpaSound.slap || SpaSound.thud:
        HapticFeedback.lightImpact();
      case SpaSound.turn || SpaSound.tick:
        HapticFeedback.selectionClick();
      case SpaSound.dry || SpaSound.match:
        HapticFeedback.heavyImpact();
      default:
        break;
    }
  }
}
