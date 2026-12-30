import 'package:flutter/services.dart';

/// The few things only the phone itself can do. MainActivity.kt answers these.
abstract final class PhoneBridge {
  static const _channel = MethodChannel('ghanaian_spa/phone');

  static Future<void> playSound(String name) => _call('playSound', name);

  /// Stops the screen from dimming while cards are on the table.
  static Future<void> keepAwake(bool awake) => _call('keepAwake', awake);

  /// Opens Android's share sheet. Returns false where there is none.
  static Future<bool> share(String text) => _call('share', text);

  static Future<bool> _call(String method, Object argument) async {
    try {
      await _channel.invokeMethod<void>(method, argument);
      return true;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }
}
