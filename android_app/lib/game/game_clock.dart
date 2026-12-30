import 'dart:math' as math;

import 'package:flutter/foundation.dart';

/// The time on the server's clock, so a phone with the wrong time still counts
/// down and shuffles in step with everyone else.
abstract final class GameClock {
  /// This phone's own clock. Tests replace it.
  @visibleForTesting
  static int Function() deviceTime = () =>
      DateTime.now().millisecondsSinceEpoch;

  /// How far the server is ahead of this phone, in milliseconds.
  static int? _offset;

  /// A message can arrive late but never early, so the largest gap is the truest.
  static void sync(int? serverTime) {
    if (serverTime == null) return;
    final sample = serverTime - deviceTime();
    _offset = math.max(_offset ?? sample, sample);
  }

  /// Call on every new connection, in case the phone's clock was changed.
  static void reset() => _offset = null;

  /// Older servers do not send their time, so assume there is no difference.
  static int now() => deviceTime() + (_offset ?? 0);

  static double secondsUntil(int time) => (time - now()) / 1000;
}
