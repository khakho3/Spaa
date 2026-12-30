import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';

/// A small particle system drawn on one canvas above the match. Nothing runs
/// while the screen is quiet: the ticker starts with a burst and stops with the
/// last particle. ios_web/src/effects/particles.ts uses the same recipes.
enum BurstKind {
  landing,
  trickWon,
  dryWin,
  confetti,
  riffle,
  thud,
  glint,
  ember,
}

enum ParticleShape { spark, dust, flake, star, ring }

typedef _Range = (double low, double high);

class _Emitter {
  const _Emitter(
    this.shape,
    this.count, {
    required this.speed,
    required this.direction,
    required this.life,
    required this.size,
    required this.colors,
    this.gravity = 0,
    this.drag = 0,
    this.flatten = 1,
    this.spread = 0,
  });

  final ParticleShape shape;
  final int count;

  /// Pixels per second.
  final _Range speed;

  /// Degrees, with 0 pointing right and 90 pointing down.
  final _Range direction;

  /// Seconds.
  final _Range life;
  final _Range size;
  final List<Color> colors;
  final double gravity;

  /// How quickly the air slows it: 0 never, 5 almost at once.
  final double drag;

  /// Squashes vertical movement so bursts lie flat on the table.
  final double flatten;

  /// Starts particles on the rim of a circle this wide, clear of the card in
  /// the middle.
  final double spread;
}

class Particle {
  Particle({
    required this.shape,
    required this.position,
    required this.velocity,
    required this.gravity,
    required this.drag,
    required this.life,
    required this.size,
    required this.angle,
    required this.spin,
    required this.color,
  });

  final ParticleShape shape;
  Offset position;
  Offset velocity;
  final double gravity;
  final double drag;
  final double life;
  final double size;
  double angle;
  final double spin;
  final Color color;
  double age = 0;

  /// Moves forward and reports whether it is still alive.
  bool advance(double seconds) {
    age += seconds;
    if (age >= life) return false;
    velocity =
        velocity * math.exp(-drag * seconds) + Offset(0, gravity * seconds);
    position += velocity * seconds;
    angle += spin * seconds;
    return true;
  }
}

/// Everything drawn in a frame is smeared over this many seconds of travel.
const double _shutterSeconds = 0.028;
const int maxParticles = 360;
const double _maxFrameSeconds = 0.05;

const _gold = [Color(0xFFFFE9A8), Color(0xFFFFC21C), Color(0xFFF0A500)];
const _dust = [Color(0xFFE6CAA0), Color(0xFFC49A68)];
const _ember = [
  Color(0xFFFFF1C4),
  Color(0xFFFFB020),
  Color(0xFFFF6A1F),
  Color(0xFFE2321C),
];

/// Red, gold, and green, with the black star.
const _ghana = [Color(0xFFCE1126), Color(0xFFFCD116), Color(0xFF19A05C)];

const Map<BurstKind, List<_Emitter>> _recipes = {
  BurstKind.landing: [
    _Emitter(
      ParticleShape.dust,
      11,
      speed: (60, 170),
      direction: (0, 360),
      life: (0.35, 0.8),
      size: (9, 20),
      colors: _dust,
      drag: 3.4,
      spread: 36,
    ),
    _Emitter(
      ParticleShape.spark,
      12,
      speed: (170, 380),
      direction: (0, 360),
      life: (0.2, 0.48),
      size: (1.4, 2.6),
      colors: _gold,
      drag: 3.6,
      spread: 34,
    ),
  ],
  BurstKind.trickWon: [
    _Emitter(
      ParticleShape.ring,
      1,
      speed: (0, 0),
      direction: (0, 0),
      life: (0.5, 0.5),
      size: (64, 64),
      colors: [Color(0xFFFFC21C)],
    ),
    _Emitter(
      ParticleShape.spark,
      26,
      speed: (120, 380),
      direction: (0, 360),
      life: (0.35, 0.85),
      size: (1.4, 2.8),
      colors: _gold,
      gravity: 260,
      drag: 2.2,
      spread: 20,
    ),
    _Emitter(
      ParticleShape.star,
      6,
      speed: (40, 150),
      direction: (200, 340),
      life: (0.6, 1.1),
      size: (5, 9),
      colors: _gold,
      gravity: 60,
      drag: 1.6,
      spread: 24,
    ),
  ],
  BurstKind.dryWin: [
    _Emitter(
      ParticleShape.ring,
      2,
      speed: (0, 0),
      direction: (0, 0),
      life: (0.5, 0.8),
      size: (80, 130),
      colors: [Color(0xFFFF8A1F), Color(0xFFFFD35C)],
    ),
    _Emitter(
      ParticleShape.spark,
      64,
      speed: (160, 620),
      direction: (0, 360),
      life: (0.4, 1.1),
      size: (1.6, 3.4),
      colors: _ember,
      gravity: 220,
      drag: 2,
      spread: 16,
    ),
    _Emitter(
      ParticleShape.dust,
      14,
      speed: (30, 120),
      direction: (220, 320),
      life: (0.6, 1.2),
      size: (14, 30),
      colors: [Color(0xFFFF9D3C), Color(0xFFFFCF6B)],
      gravity: -120,
      drag: 1.4,
      spread: 26,
    ),
    _Emitter(
      ParticleShape.star,
      12,
      speed: (80, 240),
      direction: (200, 340),
      life: (0.8, 1.5),
      size: (6, 12),
      colors: _gold,
      gravity: 90,
      drag: 1.4,
      spread: 20,
    ),
  ],
  BurstKind.confetti: [
    _Emitter(
      ParticleShape.flake,
      46,
      speed: (320, 900),
      direction: (248, 292),
      life: (2.2, 3.6),
      size: (6, 11),
      colors: _ghana,
      gravity: 420,
      drag: 1.5,
      spread: 30,
    ),
    _Emitter(
      ParticleShape.star,
      7,
      speed: (300, 760),
      direction: (250, 290),
      life: (2, 3.2),
      size: (8, 13),
      colors: [Color(0xFF111111), Color(0xFFFCD116)],
      gravity: 420,
      drag: 1.5,
      spread: 30,
    ),
  ],
  BurstKind.riffle: [
    _Emitter(
      ParticleShape.spark,
      5,
      speed: (110, 320),
      direction: (200, 340),
      life: (0.25, 0.6),
      size: (1.2, 2.4),
      colors: _gold,
      gravity: 420,
      drag: 1.6,
      spread: 14,
    ),
  ],
  BurstKind.thud: [
    _Emitter(
      ParticleShape.dust,
      14,
      speed: (80, 230),
      direction: (0, 360),
      life: (0.4, 0.85),
      size: (9, 22),
      colors: _dust,
      drag: 3,
      flatten: 0.25,
      spread: 46,
    ),
    _Emitter(
      ParticleShape.spark,
      10,
      speed: (150, 340),
      direction: (190, 350),
      life: (0.25, 0.6),
      size: (1.3, 2.5),
      colors: _gold,
      gravity: 460,
      drag: 1.4,
      flatten: 0.8,
      spread: 42,
    ),
  ],
  BurstKind.glint: [
    _Emitter(
      ParticleShape.spark,
      14,
      speed: (120, 300),
      direction: (0, 360),
      life: (0.3, 0.7),
      size: (1.1, 2.2),
      colors: _gold,
      drag: 2.6,
      flatten: 0.7,
      spread: 60,
    ),
  ],
  BurstKind.ember: [
    _Emitter(
      ParticleShape.spark,
      2,
      speed: (20, 70),
      direction: (250, 290),
      life: (1.1, 2.2),
      size: (1.4, 2.8),
      colors: _ember,
      gravity: -34,
      drag: 0.4,
      spread: 6,
    ),
  ],
};

List<Particle> createBurst(BurstKind kind, Offset at, math.Random random) {
  double pick(_Range range) =>
      range.$1 + (range.$2 - range.$1) * random.nextDouble();
  return [
    for (final emitter in _recipes[kind]!)
      for (var index = 0; index < emitter.count; index++)
        () {
          final direction = pick(emitter.direction) * math.pi / 180;
          final heading = Offset(
            math.cos(direction),
            math.sin(direction) * emitter.flatten,
          );
          final start = emitter.spread * (0.7 + 0.3 * random.nextDouble());
          return Particle(
            shape: emitter.shape,
            position: at + heading * start,
            velocity: heading * pick(emitter.speed),
            gravity: emitter.gravity,
            drag: emitter.drag,
            life: pick(emitter.life),
            size: pick(emitter.size),
            angle: random.nextDouble() * math.pi * 2,
            spin: (random.nextDouble() - 0.5) * 14,
            color: emitter.colors[random.nextInt(emitter.colors.length)],
          );
        }(),
  ];
}

class ParticleField extends ChangeNotifier {
  ParticleField(TickerProvider vsync, {math.Random? random})
    : _random = random ?? math.Random() {
    _ticker = vsync.createTicker(_tick);
  }

  final math.Random _random;
  late final Ticker _ticker;
  Duration _previous = Duration.zero;
  List<Particle> _particles = [];

  List<Particle> get particles => _particles;

  void burst(BurstKind kind, Offset at) {
    _particles = [..._particles, ...createBurst(kind, at, _random)];
    // Past the limit the oldest particles go first; they are nearly invisible.
    if (_particles.length > maxParticles) {
      _particles = _particles.sublist(_particles.length - maxParticles);
    }
    if (!_ticker.isActive) {
      _previous = Duration.zero;
      _ticker.start();
    }
  }

  void _tick(Duration elapsed) {
    final seconds = ((elapsed - _previous).inMicroseconds / 1e6).clamp(
      0.0,
      _maxFrameSeconds,
    );
    _previous = elapsed;
    _particles.removeWhere((particle) => !particle.advance(seconds));
    if (_particles.isEmpty) _ticker.stop();
    notifyListeners();
  }

  @override
  void dispose() {
    _ticker.dispose();
    super.dispose();
  }
}

class ParticlePainter extends CustomPainter {
  ParticlePainter(this.field) : super(repaint: field);

  final ParticleField field;

  @override
  void paint(Canvas canvas, Size size) {
    for (final particle in field.particles) {
      _draw(canvas, particle);
    }
  }

  void _draw(Canvas canvas, Particle particle) {
    final Particle(:position, :velocity, :size, :color, :angle) = particle;
    final progress = particle.age / particle.life;
    final fade = 1 - progress;
    Paint fill(double alpha) =>
        Paint()..color = color.withValues(alpha: alpha.clamp(0.0, 1.0));
    switch (particle.shape) {
      case ParticleShape.spark:
        // Motion blur: a streak from where it was when the shutter opened.
        canvas.drawLine(
          position - velocity * _shutterSeconds,
          position + const Offset(0.01, 0),
          fill(fade * 1.6)
            ..strokeWidth = size * (0.5 + fade * 0.5)
            ..strokeCap = StrokeCap.round,
        );
      case ParticleShape.dust:
        final radius = size * (0.6 + progress);
        canvas.drawCircle(
          position,
          radius,
          Paint()
            ..shader = ui.Gradient.radial(position, radius, [
              color.withValues(alpha: 0.53 * fade * 0.8),
              color.withValues(alpha: 0),
            ]),
        );
      case ParticleShape.ring:
        canvas.drawCircle(
          position,
          size * (0.35 + (1 - fade * fade * fade) * 0.75),
          fill(fade * fade)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1 + fade * 4,
        );
      case ParticleShape.flake:
        // Paper turns over as it falls, and smears while it is still quick.
        final turning = math.cos(particle.age * 9 + angle).abs();
        for (final (lag, alpha) in const [(_shutterSeconds, 0.3), (0.0, 1.0)]) {
          final at = position - velocity * lag;
          canvas
            ..save()
            ..translate(at.dx, at.dy)
            ..rotate(angle)
            ..drawRect(
              Rect.fromCenter(
                center: Offset.zero,
                width: size,
                height: size / 1.5 * turning,
              ),
              fill(math.min(1, fade * 3) * alpha),
            )
            ..restore();
        }
      case ParticleShape.star:
        canvas
          ..save()
          ..translate(position.dx, position.dy)
          ..rotate(angle)
          ..drawPath(starPath(size), fill(fade * 2.4))
          ..restore();
    }
  }

  @override
  bool shouldRepaint(ParticlePainter oldDelegate) => oldDelegate.field != field;
}

/// A five-pointed star around (0, 0).
Path starPath(double radius, {double inner = 0.42}) {
  final path = Path();
  for (var point = 0; point < 10; point++) {
    final reach = point.isEven ? radius : radius * inner;
    final turn = point / 10 * math.pi * 2;
    final (x, y) = (math.sin(turn) * reach, -math.cos(turn) * reach);
    point == 0 ? path.moveTo(x, y) : path.lineTo(x, y);
  }
  return path..close();
}
