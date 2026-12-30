import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:ghanaian_spa/effects/shuffle_motion.dart';

void main() {
  test('the shuffle is the same one the iPhone version shows', () {
    final routine =
        jsonDecode(File('test/fixtures/shuffle_poses.json').readAsStringSync())
            as Map<String, dynamic>;

    for (final row in routine['poses'] as List) {
      final [time, card, ...expected] = (row as List).cast<num>();
      final pose = shufflePose(card.toInt(), time.toDouble());
      final actual = [pose.x, pose.y, pose.angle, pose.scale, pose.depth];
      for (var value = 0; value < expected.length; value++) {
        expect(
          actual[value],
          closeTo(expected[value], 0.002),
          reason: 'card $card at ${time}s, value $value',
        );
      }
    }

    final beats = routine['beats'] as List;
    expect(shuffleBeats, hasLength(beats.length));
    for (var index = 0; index < beats.length; index++) {
      final [at, kind, x, y] = beats[index] as List;
      final beat = shuffleBeats[index];
      expect(beat.at, closeTo(at as num, 0.002));
      expect([beat.kind.name, beat.x, beat.y], [kind, x, y]);
    }
  });

  test('no card ever jumps between two frames', () {
    const frame = 1 / 60;
    for (var card = 0; card < shuffleCards; card++) {
      var previous = shufflePose(card, 0);
      for (var time = frame; time <= shuffleSeconds; time += frame) {
        final pose = shufflePose(card, time);
        final moved = math.sqrt(
          math.pow(pose.x - previous.x, 2) + math.pow(pose.y - previous.y, 2),
        );
        expect(moved, lessThan(26), reason: 'card $card at ${time}s');
        previous = pose;
      }
    }
  });

  test('the named moves fill the ten seconds', () {
    final total = shuffleMoves.fold(0.0, (sum, move) => sum + move.seconds);
    expect(total, closeTo(shuffleSeconds, 0.001));
  });
}
