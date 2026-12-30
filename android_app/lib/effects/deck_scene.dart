import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import '../game/game_clock.dart';
import 'card_art.dart';
import 'effects_layer.dart';
import 'feedback.dart';
import 'particles.dart';
import 'shuffle_motion.dart';

enum DeckStep { shuffling, choosing, parted, joined }

class DeckState {
  const DeckState.shuffling({required this.endsAt})
    : step = DeckStep.shuffling,
      lifted = 0;
  const DeckState.choosing(this.lifted) : step = DeckStep.choosing, endsAt = 0;
  const DeckState.parted(this.lifted) : step = DeckStep.parted, endsAt = 0;
  const DeckState.joined(this.lifted) : step = DeckStep.joined, endsAt = 0;

  final DeckStep step;

  /// When the shuffle ends, on the server's clock.
  final int endsAt;

  /// The share of the deck in the packet taken off the top, from 0 to 1.
  final double lifted;
}

const double _cardWidth = 62;
const double _cardThickness = 0.8;

/// Room for every pose in the routine, in the routine's own units.
const Size _sceneSize = Size(310, 280);

/// Each card is smeared over the path it covered in this much time.
const double _shutterSeconds = 0.03;
const int _maxSmears = 7;
const double _stepSeconds = 0.62;
const double _hypeSeconds = 0.6;

double _mix(double from, double to, double amount) =>
    from + (to - from) * amount;
double _smooth(double value) => value * value * (3 - 2 * value);
double _scatter(int card, int salt) {
  final value = math.sin(card * 91.7 + salt * 47.3) * 43758.5453;
  return value - value.floorToDouble();
}

/// The deck during the shuffle, the cut, and the joining of the two packets.
class DeckScene extends StatefulWidget {
  const DeckScene({required this.state, required this.label, super.key});

  final DeckState state;
  final String label;

  @override
  State<DeckScene> createState() => _DeckSceneState();
}

class _DeckSceneState extends State<DeckScene>
    with SingleTickerProviderStateMixin {
  late final Ticker _ticker = createTicker(_tick);
  late final _DeckMotion _motion = _DeckMotion(_cue);
  CardSprites? _sprites;
  bool _still = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _still = MediaQuery.disableAnimationsOf(context);
    _motion.show(widget.state, still: _still);
    if (_still) {
      _ticker.stop();
    } else if (!_ticker.isActive) {
      _ticker.start();
    }
  }

  @override
  void didUpdateWidget(DeckScene oldWidget) {
    super.didUpdateWidget(oldWidget);
    _motion.show(widget.state, still: _still);
  }

  @override
  void dispose() {
    _ticker.dispose();
    _motion.dispose();
    _sprites?.dispose();
    super.dispose();
  }

  void _tick(Duration elapsed) =>
      _motion.advance(elapsed.inMicroseconds / Duration.microsecondsPerSecond);

  /// Plays a beat of the routine where it happens in the scene.
  void _cue(BeatKind kind, double x, double y) {
    SpaFeedback.play(switch (kind) {
      BeatKind.riffle => SpaSound.riffle,
      BeatKind.slap => SpaSound.slap,
      BeatKind.whoosh => SpaSound.whoosh,
      BeatKind.thud => SpaSound.thud,
    });
    _burst(switch (kind) {
      BeatKind.riffle => BurstKind.riffle,
      BeatKind.whoosh => BurstKind.glint,
      BeatKind.slap || BeatKind.thud => BurstKind.thud,
    }, Offset(x, y));
  }

  void _burst(BurstKind kind, Offset at) {
    final box = context.findRenderObject();
    if (box is! RenderBox || !box.hasSize) return;
    final (:middle, :unit) = _layout(box.size);
    context.burst(kind, box.localToGlobal(middle + at * unit));
  }

  /// A tap makes the cards jump, on this phone only.
  void _hype() {
    if (!_motion.hype()) return;
    for (final x in const [-40.0, 0.0, 40.0]) {
      _burst(BurstKind.riffle, Offset(x, 0));
    }
    SpaFeedback.play(SpaSound.slap);
  }

  @override
  Widget build(BuildContext context) => Semantics(
    image: true,
    label: widget.label,
    child: GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: (_) => _hype(),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final size = constraints.biggest;
          final width = _cardWidth * _layout(size).unit;
          if (_sprites?.cardWidth != width) {
            _sprites?.dispose();
            _sprites = CardSprites(
              width,
              MediaQuery.devicePixelRatioOf(context),
            );
          }
          return RepaintBoundary(
            child: CustomPaint(
              size: size,
              painter: _DeckPainter(_motion, _sprites!),
            ),
          );
        },
      ),
    ),
  );
}

({Offset middle, double unit}) _layout(Size size) => (
  middle: Offset(size.width / 2, size.height * 0.53),
  unit: math.max(
    0.1,
    math.min(
      1.7,
      math.min(size.width / _sceneSize.width, size.height / _sceneSize.height),
    ),
  ),
);

/// Works out where every card is, frame by frame.
class _DeckMotion extends ChangeNotifier {
  _DeckMotion(this._cue);

  final void Function(BeatKind kind, double x, double y) _cue;
  DeckState? _state;
  bool _still = false;
  double _now = 0;
  double _stepStarted = 0;

  /// False from the start of a cut or join until its packet touches the table.
  bool _packetDown = true;
  double? _lastBeat;
  double _hypedAt = double.negativeInfinity;
  double _shake = 0;

  /// How far each card has risen with the lifted packet, so a moving cut ripples.
  final List<double> _held = List.filled(shuffleCards, 0);

  List<CardPose> poses = [for (var c = 0; c < shuffleCards; c++) _stacked(c)];

  /// Where each card was when the shutter opened.
  List<CardPose> blurFrom = const [];
  double get jolt => math.sin(_now * 91) * _shake * 4;

  void show(DeckState state, {required bool still}) {
    if (state.step != _state?.step) {
      _stepStarted = _now;
      _packetDown =
          state.step != DeckStep.parted && state.step != DeckStep.joined;
    }
    _state = state;
    _still = still;
    if (still) _update(0);
  }

  void advance(double now) {
    final elapsed = (now - _now).clamp(0.0, 0.05);
    _now = now;
    _shake *= math.exp(-14 * elapsed);
    _update(elapsed);
    notifyListeners();
  }

  bool hype() {
    if (_still ||
        _state?.step != DeckStep.shuffling ||
        _now - _hypedAt < 0.35) {
      return false;
    }
    _hypedAt = _now;
    return true;
  }

  void _update(double elapsed) {
    final state = _state!;
    if (state.step == DeckStep.shuffling) {
      final time = _still
          ? shuffleSeconds
          : shuffleSeconds - GameClock.secondsUntil(state.endsAt);
      _playBeats(time);
      poses = [
        for (var card = 0; card < shuffleCards; card++)
          _hyped(shufflePose(card, time), card, _now),
      ];
      blurFrom = _still
          ? const []
          : [
              for (var card = 0; card < shuffleCards; card++)
                _hyped(
                  shufflePose(card, time - _shutterSeconds),
                  card,
                  _now - _shutterSeconds,
                ),
            ];
      return;
    }
    final progress = _still
        ? 1.0
        : ((_now - _stepStarted) / _stepSeconds).clamp(0.0, 1.0);
    if (progress == 1 && !_packetDown) {
      _packetDown = true;
      _beat(
        BeatKind.slap,
        state.step == DeckStep.parted && state.lifted > 0 ? 58 : 0,
        44,
      );
    }
    blurFrom = _still ? const [] : poses;
    poses = [
      for (var card = 0; card < shuffleCards; card++)
        _cutPose(card, state, _smooth(progress), elapsed),
    ];
  }

  /// The two packets of a cut: rising together, laid side by side, then stacked.
  CardPose _cutPose(
    int slot,
    DeckState state,
    double progress,
    double elapsed,
  ) {
    final top = state.lifted > 0
        ? (state.lifted * shuffleCards).round().clamp(1, shuffleCards - 1)
        : 0;
    final remaining = shuffleCards - top;
    final isLifted = slot >= remaining;
    final goal = state.step == DeckStep.choosing && isLifted ? 1.0 : 0.0;
    final held = _still
        ? goal
        : _mix(goal, _held[slot], math.exp(-12 * elapsed));
    _held[slot] = held;
    final bob = _still ? 0.0 : math.sin(_now * 2.4) * 2.5 * held;
    final whole = CardPose(
      x: held * 14,
      y: -slot * _cardThickness - held * 34 + bob,
      angle: held * 7,
      scale: 1 + held * 0.05,
      depth: slot.toDouble(),
    );
    if (state.step == DeckStep.choosing || top == 0) return whole;

    final inPacket = isLifted ? slot - remaining : slot;
    final parted = CardPose(
      x: isLifted ? 58 : -58,
      y: -inPacket * _cardThickness,
      angle: isLifted ? 6 : -5,
      depth: slot.toDouble(),
    );
    final arc = math.sin(math.pi * progress);
    if (state.step == DeckStep.parted) {
      return _between(whole, parted, progress, isLifted ? arc * 26 : 0);
    }
    final joined = CardPose(
      x: 0,
      y: -(isLifted ? inPacket : top + slot) * _cardThickness,
      depth: (isLifted ? slot : slot + shuffleCards).toDouble(),
    );
    return _between(parted, joined, progress, isLifted ? 0 : arc * 44);
  }

  CardPose _hyped(CardPose pose, int card, double now) {
    final since = now - _hypedAt;
    if (since < 0 || since > _hypeSeconds) return pose;
    final jump = math.sin(math.pi * since / _hypeSeconds);
    return CardPose(
      x: pose.x + (_scatter(card, 1) - 0.5) * 70 * jump,
      y: pose.y - (0.35 + _scatter(card, 2)) * 46 * jump,
      angle: pose.angle + (_scatter(card, 3) - 0.5) * 60 * jump,
      scale: pose.scale,
      depth: pose.depth,
    );
  }

  void _playBeats(double time) {
    final last = _lastBeat;
    _lastBeat = time;
    // Joining late, or coming back to the app, should not fire everything missed.
    if (last == null || time - last > 0.3) return;
    for (final beat in shuffleBeats) {
      if (beat.at > last && beat.at <= time) _beat(beat.kind, beat.x, beat.y);
    }
  }

  void _beat(BeatKind kind, double x, double y) {
    if (kind == BeatKind.slap) _shake = 0.6;
    if (kind == BeatKind.thud) _shake = 1;
    _cue(kind, x, y);
  }
}

CardPose _stacked(int slot) =>
    CardPose(x: 0, y: -slot * _cardThickness, depth: slot.toDouble());

CardPose _between(CardPose from, CardPose to, double amount, double lift) =>
    CardPose(
      x: _mix(from.x, to.x, amount),
      y: _mix(from.y, to.y, amount) - lift,
      angle: _mix(from.angle, to.angle, amount),
      scale: _mix(from.scale, to.scale, amount) + lift * 0.002,
      depth: to.depth,
    );

class _DeckPainter extends CustomPainter {
  _DeckPainter(this.motion, this.sprites) : super(repaint: motion);

  final _DeckMotion motion;
  final CardSprites sprites;

  @override
  void paint(Canvas canvas, Size size) {
    final (:middle, :unit) = _layout(size);
    final poses = motion.poses;
    _paintShadow(canvas, poses, middle, unit);

    final sprite = sprites.of(null);
    final source =
        Offset.zero & Size(sprite.width.toDouble(), sprite.height.toDouble());
    final transforms = <RSTransform>[];
    final sources = <Rect>[];
    final colors = <Color>[];
    void place(double x, double y, double angle, double scale, double alpha) {
      transforms.add(
        RSTransform.fromComponents(
          rotation: angle * math.pi / 180,
          scale: scale / sprites.pixelRatio,
          anchorX: sprite.width / 2,
          anchorY: sprite.height / 2,
          translateX: middle.dx + x * unit,
          translateY: middle.dy + y * unit + motion.jolt,
        ),
      );
      sources.add(source);
      colors.add(Color.fromRGBO(255, 255, 255, alpha));
    }

    final order = List.generate(poses.length, (card) => card)
      ..sort((a, b) {
        final byDepth = poses[a].depth.compareTo(poses[b].depth);
        return byDepth != 0 ? byDepth : a - b;
      });
    for (final card in order) {
      final pose = poses[card];
      final start = card < motion.blurFrom.length
          ? motion.blurFrom[card]
          : pose;
      final distance =
          Offset(pose.x - start.x, pose.y - start.y).distance * unit;
      final smears = math.min(_maxSmears, (distance / 4).round());
      for (var step = 0; step < smears; step++) {
        final amount = step / smears;
        place(
          _mix(start.x, pose.x, amount),
          _mix(start.y, pose.y, amount),
          _mix(start.angle, pose.angle, amount),
          _mix(start.scale, pose.scale, amount),
          0.08 + 0.26 * amount,
        );
      }
      // A fast card is slightly see-through, the way a camera would catch it.
      final alpha = smears == 0 ? 1.0 : 1.0 - math.min(0.3, distance / 180);
      place(pose.x, pose.y, pose.angle, pose.scale, alpha);
    }
    // One call for the whole deck, smears included.
    canvas.drawAtlas(
      sprite,
      transforms,
      sources,
      colors,
      BlendMode.modulate,
      null,
      Paint()..filterQuality = FilterQuality.medium,
    );
  }

  /// One soft shadow under everything: wide when the cards are spread, tight
  /// when they are stacked.
  void _paintShadow(
    Canvas canvas,
    List<CardPose> poses,
    Offset middle,
    double unit,
  ) {
    final reach = poses.fold(0.0, (most, pose) => math.max(most, pose.x.abs()));
    final radius = (reach + 52) * unit;
    canvas
      ..save()
      ..translate(middle.dx, middle.dy + 14 * unit)
      ..scale(1, 62 * unit / radius)
      ..drawCircle(
        Offset.zero,
        radius,
        Paint()
          ..shader = ui.Gradient.radial(
            Offset.zero,
            radius,
            const [Color(0x800E0703), Color(0x800E0703), Color(0x000E0703)],
            const [0, 0.25, 1],
          ),
      )
      ..restore();
  }

  @override
  bool shouldRepaint(_DeckPainter oldDelegate) =>
      oldDelegate.motion != motion || oldDelegate.sprites != sprites;
}
