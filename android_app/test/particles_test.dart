import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:ghanaian_spa/effects/particles.dart';

void main() {
  const frame = 1 / 60;
  List<Particle> burst(BurstKind kind) =>
      createBurst(kind, Offset.zero, math.Random(7));

  test('every burst ends by itself', () {
    for (final kind in BurstKind.values) {
      final alive = burst(kind);
      expect(alive, isNotEmpty, reason: kind.name);
      for (var time = 0.0; time < 4; time += frame) {
        alive.removeWhere((particle) => !particle.advance(frame));
        expect(alive.every((particle) => particle.position.isFinite), isTrue);
      }
      expect(alive, isEmpty, reason: kind.name);
    }
  });

  test('a rarer win makes a bigger burst', () {
    final sizes = [
      for (final kind in [
        BurstKind.landing,
        BurstKind.trickWon,
        BurstKind.dryWin,
      ])
        burst(kind).length,
    ];
    expect(sizes, [...sizes]..sort());
  });

  test('confetti goes up before gravity brings it down', () {
    final pieces = burst(BurstKind.confetti);
    void run(double seconds) {
      for (var time = 0.0; time < seconds; time += frame) {
        for (final piece in pieces) {
          piece.advance(frame);
        }
      }
    }

    run(0.2);
    expect(pieces.every((piece) => piece.position.dy < 0), isTrue);
    run(1.8);
    expect(pieces.every((piece) => piece.velocity.dy > 0), isTrue);
  });

  testWidgets('the field sleeps once the last particle is gone', (
    tester,
  ) async {
    final field = ParticleField(tester);
    field.burst(BurstKind.dryWin, const Offset(50, 50));
    await tester.pump();
    expect(tester.binding.hasScheduledFrame, isTrue);
    for (var time = 0.0; time < 3; time += frame) {
      await tester.pump(const Duration(milliseconds: 16));
    }
    expect(field.particles, isEmpty);
    expect(tester.binding.hasScheduledFrame, isFalse);
    field.dispose();
  });

  testWidgets('a storm of bursts never passes the limit', (tester) async {
    final field = ParticleField(tester);
    for (var count = 0; count < 30; count++) {
      field.burst(BurstKind.confetti, Offset.zero);
    }
    expect(field.particles.length, maxParticles);
    field.dispose();
  });
}
