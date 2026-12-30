import 'dart:math' as math;
import 'dart:ui' show Offset;

/// How cards move across the table, and the motion blur that follows them.
/// ios_web/src/effects/card_motion.ts uses the same curves.
class Pose {
  const Pose({
    this.x = 0,
    this.y = 0,
    this.angle = 0,
    this.scale = 1,
    this.opacity = 1,
  });

  /// Pixels from the card's resting place.
  final double x;
  final double y;

  /// Degrees clockwise.
  final double angle;
  final double scale;
  final double opacity;
}

/// When a thrown card hits the table, and when it has stopped moving.
const double landingMs = 760;
const double throwMs = 1300;
const double dealMs = 480;

/// Motion blur is drawn with fading copies of the card, each a few milliseconds
/// behind the last. The trail is therefore long while the card is fast, short as
/// it slows, and hidden exactly underneath once the card is still.
const int throwBlurCopies = 7;

/// Fewer for the deal, where three cards are in the air at once.
const int dealBlurCopies = 4;
const double blurLagMs = 11;

/// How strongly the copy [behind] places back in the trail shows.
double blurStrength(int behind, int copies) =>
    0.42 * (1 - behind / (copies + 1));

double _clamp(double value) => value.clamp(0.0, 1.0);
double _mix(double from, double to, double amount) =>
    from + (to - from) * amount;
double _easeOut(double value) => 1 - math.pow(1 - value, 3).toDouble();
double _easeInOut(double value) => value < 0.5
    ? 4 * value * value * value
    : 1 - math.pow(2 - 2 * value, 3).toDouble() / 2;

/// A short wind-up, a fast flight, and a slap on the table.
Pose throwPose(Pose from, double restAngle, double ms) {
  final flight = _clamp(ms / landingMs);
  final windUp = math.sin(math.pi * _clamp(ms / 200)) * 0.05;
  final travel = _easeInOut(_clamp((ms - 60) / (landingMs - 60))) - windUp;
  final curve = math.sin(math.pi * flight) * 0.12;
  // Rises slowly and drops quickly, so the card lands with a slap.
  final height = math.sin(math.pi * math.pow(flight, 1.6));
  final landed = math.max(0, ms - landingMs) / 1000;
  final wobble = math.exp(-8 * landed) * math.sin(30 * landed);
  return Pose(
    x: from.x * (1 - travel) - from.y * curve,
    y: from.y * (1 - travel) + from.x * curve,
    angle: _mix(from.angle, restAngle, _easeOut(flight)) + wobble * 6,
    scale: _mix(from.scale, 1, flight) + height * 0.3 - wobble * 0.08,
  );
}

/// A card flicked from the deck to a player, vanishing into their hand.
Pose dealPose(Offset to, double turn, double ms) {
  final flight = _clamp(ms / dealMs);
  final travel = _easeOut(flight);
  return Pose(
    x: to.dx * travel,
    y: to.dy * travel,
    angle: turn * travel,
    scale: 1 + math.sin(math.pi * flight) * 0.2,
    opacity: _clamp((1 - flight) / 0.15),
  );
}
