import 'dart:math' as math;

/// The 10-second shuffle routine as a pure function of time. Every phone works
/// out the same picture from the server's clock, so the whole table watches one
/// shuffle. ios_web/src/effects/shuffle_motion.ts is the same routine; both are
/// tested against test/fixtures/shuffle_poses.json to keep them equal.
///
/// Units: a card is 62 x 88, and (0, 0) is where the squared deck rests.
const double shuffleSeconds = 10;
const int shuffleCards = 28;

class CardPose {
  const CardPose({
    required this.x,
    required this.y,
    this.angle = 0,
    this.scale = 1,
    this.depth = 0,
  });

  final double x;
  final double y;

  /// Degrees clockwise.
  final double angle;
  final double scale;

  /// Higher cards are drawn on top.
  final double depth;
}

enum BeatKind { riffle, slap, whoosh, thud }

/// A moment worth a sound and a few particles.
class ShuffleBeat {
  const ShuffleBeat(this.at, this.kind, this.x, this.y);

  final double at;
  final BeatKind kind;
  final double x;
  final double y;
}

/// One named part of the shuffle, for showing how far it has got.
class ShuffleMove {
  const ShuffleMove(this.label, this.start, this.seconds);

  final String label;
  final double start;
  final double seconds;
}

typedef _PoseAt = CardPose Function(int card, double progress, _Stage stage);

class _Stage {
  const _Stage(
    this.label,
    this.start,
    this.seconds,
    this.pose,
    this.from,
    this.to,
  );

  final String label;
  final double start;
  final double seconds;
  final _PoseAt pose;

  /// Where each card sits in the deck before and after the stage.
  final List<int> from;
  final List<int> to;
}

const double _cardThickness = 0.8;
const int _half = shuffleCards ~/ 2;
const double _tau = math.pi * 2;

double _clamp(double value) => value.clamp(0.0, 1.0);
double _between(double value, double start, double end) =>
    _clamp((value - start) / (end - start));
double _mix(double from, double to, double amount) =>
    from + (to - from) * amount;
double _smooth(double value) => value * value * (3 - 2 * value);
double _easeOut(double value) => 1 - math.pow(1 - value, 3).toDouble();

/// Rises from 0 to 1 and back to 0.
double _hump(double value) => math.sin(math.pi * _clamp(value));

/// A steady pseudo-random number from 0 to 1 for each card.
double _scatter(int card, int salt) {
  final value = math.sin(card * 127.1 + salt * 311.7) * 43758.5453;
  return value - value.floorToDouble();
}

CardPose _resting(double slot, {double? depth}) =>
    CardPose(x: 0, y: -slot * _cardThickness, depth: depth ?? slot);

int _interleaved(int slot) => slot < _half ? slot * 2 : (slot - _half) * 2 + 1;

/// Splits the deck, flicks the halves together, then arches them into a bridge.
CardPose _riffle(int card, double progress, _Stage stage) {
  final before = stage.from[card];
  final after = stage.to[card];
  final side = before < _half ? -1 : 1;
  final split = _smooth(_between(progress, 0, 0.17));
  final dropStart = 0.19 + (after / shuffleCards) * 0.4;
  final drop = _smooth(_between(progress, dropStart, dropStart + 0.12));
  final square = _smooth(_between(progress, 0.72, 0.8));
  final arch = _hump(_between(progress, 0.8, 1));
  final height = after / (shuffleCards - 1) - 0.5;
  final heightInHalf = before < _half ? before : before - _half;
  // Dropped cards stay offset like meshed teeth until the deck is squared.
  final meshed = side * 9 * (1 - square);
  final packetHeight = _mix(before.toDouble(), heightInHalf.toDouble(), split);
  return CardPose(
    x: _mix(side * 68 * split, meshed, drop) + arch * height * 84,
    y:
        _mix(
          -packetHeight * _cardThickness - split * 4,
          -after * _cardThickness,
          drop,
        ) -
        _hump(drop) * 30 -
        arch * (24 - height.abs() * 34),
    angle:
        _mix(side * 17 * split, side * 5 * (1 - square), drop) +
        arch * height * 46,
    scale: 1 + _hump(drop) * 0.07,
    depth: (drop > 0 ? after + shuffleCards : before).toDouble(),
  );
}

const _chops = [8, 6, 9, 5];

int _chopped(int slot, int size) =>
    slot < size ? slot + shuffleCards - size : slot - size;

/// Lifts packets from under the deck and slaps them on top, left and right.
CardPose _overhand(int card, double progress, _Stage stage) {
  final chop = math.min(_chops.length - 1, (progress * _chops.length).floor());
  final local = progress * _chops.length - chop;
  var slot = stage.from[card];
  for (var done = 0; done < chop; done++) {
    slot = _chopped(slot, _chops[done]);
  }
  final size = _chops[chop];
  final next = _chopped(slot, size);
  final side = chop.isEven ? 1 : -1;
  if (slot >= size) {
    final fall = _smooth(_between(local, 0.2, 0.6));
    return _resting(
      _mix(slot.toDouble(), next.toDouble(), fall),
      depth: slot.toDouble(),
    );
  }
  final travel = _smooth(_between(local, 0, 0.94));
  final swing = _hump(travel);
  return CardPose(
    x: side * 86 * swing,
    y:
        -_mix(slot.toDouble(), next.toDouble(), travel) * _cardThickness -
        swing * 40,
    angle: side * 20 * swing,
    scale: 1 + swing * 0.08,
    // Behind the deck on the way out, in front of it on the way back.
    depth: (travel < 0.5 ? slot - shuffleCards : slot + shuffleCards)
        .toDouble(),
  );
}

/// Throws the cards into two rings that whirl in opposite directions, then
/// gathers them.
CardPose _wash(int card, double progress, _Stage stage) {
  final outer = card.isEven;
  final spread =
      _easeOut(_between(progress, 0, 0.24)) *
      (1 - _smooth(_between(progress, 0.78, 0.99)));
  final whirl = _smooth(_clamp(progress));
  final turn =
      (card / shuffleCards) * _tau +
      (outer ? 1 : -1) * whirl * _tau * (outer ? 1.35 : 1.1);
  final slot = progress < 0.5 ? stage.from[card] : stage.to[card];
  final y =
      math.sin(turn) * (outer ? 74 : 34) * spread -
      slot * _cardThickness * (1 - spread);
  return CardPose(
    x: math.cos(turn) * (outer ? 104 : 54) * spread,
    y: y,
    // The back looks the same upside down, so half turns settle without a jump.
    angle:
        whirl * 180 * (2 + (_scatter(card, 1) * 3).round()) * (outer ? 1 : -1),
    scale: 1 - spread * 0.12,
    depth: _mix(slot.toDouble(), 40 + y, _clamp(spread * 4)),
  );
}

/// Draws the deck into an arc and sends one wave along it.
CardPose _ribbon(int card, double progress, _Stage stage) {
  final slot = stage.from[card];
  final along = slot / (shuffleCards - 1) - 0.5;
  final delay = (along + 0.5) * 0.1;
  final spread =
      _smooth(_between(progress, delay, 0.28 + delay)) *
      (1 -
          _smooth(
            _between(progress, 0.7 + (0.1 - delay), 0.88 + (0.1 - delay)),
          ));
  final wavePosition = _mix(-0.8, 0.8, _between(progress, 0.3, 0.74));
  final fromWave = (along - wavePosition) / 0.13;
  final wave = math.exp(-(fromWave * fromWave)) * spread;
  return CardPose(
    x: along * 218 * spread,
    y:
        _mix(-slot * _cardThickness, along * along * 104 - 20, spread) -
        wave * 38,
    angle: along * 44 * spread + wave * 10,
    scale: 1 - spread * 0.1 + wave * 0.12,
    depth: slot.toDouble(),
  );
}

/// Knocks the edges square on the table, twice.
CardPose _square(int card, double progress, _Stage stage) {
  final slot = stage.from[card];
  final knock = math.sin(progress * _tau).abs();
  final loose =
      (1 - _smooth(_clamp(progress * 1.3))) * _smooth(_clamp(progress * 12));
  return CardPose(
    x: (_scatter(card, 2) - 0.5) * 14 * loose,
    y: -slot * _cardThickness - knock * 20 * (progress < 0.5 ? 1 : 0.6),
    angle:
        (_scatter(card, 3) - 0.5) * 16 * loose +
        knock * (progress < 0.5 ? -4 : 3),
    depth: slot.toDouble(),
  );
}

final List<_Stage> _stages = () {
  final stages = <_Stage>[];
  var start = 0.0;
  var slots = List.generate(shuffleCards, (card) => card);
  void add(
    String label,
    double seconds,
    _PoseAt pose, [
    int Function(int)? to,
  ]) {
    final from = slots;
    if (to != null) slots = [for (final slot in from) to(slot)];
    stages.add(_Stage(label, start, seconds, pose, from, slots));
    start += seconds;
  }

  add('Riffle', 2.5, _riffle, _interleaved);
  // The four chops add up to the whole deck, so an overhand ends as it began.
  add('Overhand', 2.3, _overhand);
  add('Table wash', 2.6, _wash, (slot) => (slot * 11 + 5) % shuffleCards);
  add('Ribbon', 1.7, _ribbon);
  add('Square up', 0.9, _square);
  return stages;
}();

final List<ShuffleMove> shuffleMoves = [
  for (final stage in _stages)
    ShuffleMove(stage.label, stage.start, stage.seconds),
];

_Stage _stageAt(double seconds) => _stages.lastWhere(
  (stage) => seconds >= stage.start,
  orElse: () => _stages.first,
);

/// Where one card is after [seconds] of shuffling.
CardPose shufflePose(int card, double seconds) {
  final time = seconds.clamp(0.0, shuffleSeconds);
  final stage = _stageAt(time);
  return stage.pose(card, _clamp((time - stage.start) / stage.seconds), stage);
}

/// Every sound and particle cue in the routine, in order.
final List<ShuffleBeat> shuffleBeats = () {
  final beats = <ShuffleBeat>[];
  void add(
    int stage,
    double progress,
    BeatKind kind, [
    double x = 0,
    double y = 0,
  ]) {
    final _Stage(:start, :seconds) = _stages[stage];
    beats.add(ShuffleBeat(start + progress * seconds, kind, x, y));
  }

  for (var drop = 0; drop < shuffleCards; drop += 2) {
    add(
      0,
      0.27 + (drop / shuffleCards) * 0.4,
      BeatKind.riffle,
      drop % 4 == 0 ? -12 : 12,
      -30,
    );
  }
  add(0, 0.8, BeatKind.slap, 0, 44);
  add(0, 0.86, BeatKind.whoosh);
  for (var chop = 0; chop < _chops.length; chop++) {
    add(1, (chop + 0.93) / _chops.length, BeatKind.slap, 0, 44);
  }
  add(2, 0.02, BeatKind.whoosh);
  add(2, 0.46, BeatKind.whoosh);
  add(2, 0.97, BeatKind.slap, 0, 44);
  for (var card = 0; card < 7; card++) {
    add(3, 0.06 + card * 0.04, BeatKind.riffle, -96.0 + card * 32);
  }
  add(3, 0.72, BeatKind.whoosh);
  add(3, 0.96, BeatKind.slap, 0, 44);
  add(4, 0.5, BeatKind.thud, 0, 44);
  add(4, 0.99, BeatKind.thud, 0, 44);
  return beats..sort((a, b) => a.at.compareTo(b.at));
}();
