import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../effects/card_art.dart';
import '../effects/card_motion.dart';
import '../effects/deck_scene.dart';
import '../effects/feedback.dart';
import '../effects/shuffle_motion.dart';
import '../game/game_clock.dart';
import '../game/room.dart';
import '../game/table_view.dart';
import '../services/game_session.dart';
import '../theme/spa_theme.dart';
import 'card_table.dart' show paintTrail;
import 'pieces.dart';
import 'play_area.dart' show HandRow;

const _dealStaggerMs = 90;
const _largestPacket = 3;

const _preparing = {
  RoomPhase.shuffling,
  RoomPhase.cutDeck,
  RoomPhase.cuttingDeck,
  RoomPhase.reassembleDeck,
  RoomPhase.reassemblingDeck,
  RoomPhase.dealing,
};
bool isPreparing(RoomPhase phase) => _preparing.contains(phase);

/// Everything between two rounds: the shuffle, the cut, joining the packets, and
/// the deal.
class Preparation extends StatefulWidget {
  const Preparation({
    required this.room,
    required this.session,
    required this.isBusy,
    required this.act,
    super.key,
  });

  final Room room;
  final GameSession session;
  final bool isBusy;
  final Act act;

  @override
  State<Preparation> createState() => _PreparationState();
}

class _PreparationState extends State<Preparation> {
  late int _cutChoice = widget.room.deckSize ~/ 2;

  Room get _room => widget.room;
  bool get _isMyCut =>
      _room.phase == RoomPhase.cutDeck && _room.cutterId == _room.myPlayerId;
  bool get _isMyJoin =>
      _room.phase == RoomPhase.reassembleDeck &&
      _room.shufflerId == _room.myPlayerId;

  /// "You are shuffling", or "Ama is shuffling".
  String _says(String? playerId, String mine, String theirs) =>
      playerId == _room.myPlayerId
      ? 'You $mine'
      : '${_room.nameOf(playerId)} $theirs';

  (String title, String detail) get _caption {
    final cards = _room.deckSize;
    final cutCount = _room.cutCount;
    return switch (_room.phase) {
      RoomPhase.shuffling => (
        _says(_room.shufflerId, 'are shuffling', 'is shuffling'),
        MediaQuery.disableAnimationsOf(context)
            ? 'The next player cuts it when this is done.'
            : 'Tap the deck to make it jump.',
      ),
      RoomPhase.cutDeck when _isMyCut => (
        'Your cut',
        'Lift a packet off the top, or tap to leave the deck as it is.',
      ),
      RoomPhase.cutDeck => (
        '${_room.nameOf(_room.cutterId)} is choosing the cut',
        'The next player cuts before the deal.',
      ),
      RoomPhase.cuttingDeck when cutCount == null => (
        '${_says(_room.cutterId, 'tap', 'taps')} the deck. No cut.',
        'The deck stays as it was shuffled.',
      ),
      RoomPhase.cuttingDeck => (
        '${_says(_room.cutterId, 'lift', 'lifts')} $cutCount cards',
        '${cards - cutCount!} cards stay behind.',
      ),
      RoomPhase.reassembleDeck => (
        _isMyJoin
            ? 'Put the packets together'
            : 'Waiting for ${_room.nameOf(_room.shufflerId)}',
        'The remaining cards go on top of the lifted packet.',
      ),
      _ => ('Back together', 'The deck is ready to deal.'),
    };
  }

  DeckState get _deck {
    final lifted = (_room.cutCount ?? 0) / _room.deckSize;
    return switch (_room.phase) {
      RoomPhase.shuffling => DeckState.shuffling(
        endsAt: _room.shuffleEndsAt ?? 0,
      ),
      RoomPhase.cutDeck => DeckState.choosing(
        _isMyCut ? _cutChoice / _room.deckSize : 0,
      ),
      RoomPhase.reassemblingDeck => DeckState.joined(lifted),
      _ => DeckState.parted(lifted),
    };
  }

  @override
  Widget build(BuildContext context) {
    if (_room.phase == RoomPhase.dealing) return _DealTable(room: _room);
    final (title, detail) = _caption;
    return Column(
      children: [
        Expanded(
          child: WoodTable(
            child: Column(
              children: [
                Row(
                  children: [
                    _RoundName(_room),
                    if (_room.redealCount > 0)
                      const Expanded(
                        child: Text(
                          'One hand broke the deal rules, so everyone gets new cards',
                          textAlign: TextAlign.right,
                          style: TextStyle(
                            color: Color(0xFFF3DFB8),
                            fontSize: 11,
                          ),
                        ),
                      ),
                  ],
                ),
                Expanded(
                  child: SizedBox(
                    width: double.infinity,
                    child: DeckScene(state: _deck, label: title),
                  ),
                ),
                Semantics(
                  liveRegion: true,
                  child: Text(
                    title,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 20,
                      fontWeight: FontWeight.w800,
                      shadows: [
                        Shadow(
                          color: Color(0x99000000),
                          blurRadius: 6,
                          offset: Offset(0, 2),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  detail,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: Color(0xFFF0DCB9),
                    fontSize: 12,
                  ),
                ),
                const SizedBox(height: 6),
              ],
            ),
          ),
        ),
        ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 128),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            mainAxisSize: MainAxisSize.min,
            children: [
              if (_room.phase == RoomPhase.shuffling)
                _ShuffleMoves(endsAt: _room.shuffleEndsAt ?? 0),
              if (_isMyCut) _cutControls(),
              if (_isMyJoin)
                FilledButton(
                  onPressed: widget.isBusy
                      ? null
                      : () => widget.act(widget.session.reassembleDeck),
                  style: matchButtonStyle(context),
                  child: const Text('Place remaining packet on top'),
                ),
              Countdown(
                endsAt: _room.actionEndsAt,
                builder: (context, seconds) => seconds == null
                    ? const SizedBox.shrink()
                    : QuietNote(
                        _isMyCut || _isMyJoin
                            ? 'Done for you in ${seconds}s'
                            : 'Moves on by itself in ${seconds}s',
                      ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _cutControls() {
    final cards = _room.deckSize;
    Widget count(int number, String what) => Text.rich(
      TextSpan(
        text: '$number',
        style: TextStyle(
          color: context.spa.accent,
          fontSize: 18,
          fontWeight: FontWeight.w800,
          fontFeatures: const [FontFeature.tabularFigures()],
        ),
        children: [
          TextSpan(
            text: ' $what',
            style: TextStyle(
              color: context.spa.muted,
              fontSize: 12,
              fontWeight: FontWeight.w400,
            ),
          ),
        ],
      ),
    );
    void cut(int? cutCount) =>
        widget.act(() => widget.session.cutDeck(cutCount));
    return Column(
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            count(_cutChoice, 'lifted'),
            count(cards - _cutChoice, 'stay'),
          ],
        ),
        Slider(
          value: _cutChoice.toDouble(),
          min: 1,
          max: cards - 1,
          divisions: cards - 2,
          activeColor: context.spa.accent,
          inactiveColor: context.spa.line,
          semanticFormatterCallback: (value) =>
              '${value.round()} cards to lift from the top',
          onChanged: (value) => setState(() => _cutChoice = value.round()),
        ),
        Row(
          children: [
            Expanded(
              child: FilledButton(
                onPressed: widget.isBusy ? null : () => cut(null),
                style: matchButtonStyle(context, isPrimary: false),
                child: const Text('Tap · no cut'),
              ),
            ),
            const SizedBox(width: 9),
            Expanded(
              child: FilledButton(
                onPressed: widget.isBusy ? null : () => cut(_cutChoice),
                style: matchButtonStyle(context),
                child: Text('Lift $_cutChoice cards'),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _RoundName extends StatelessWidget {
  const _RoundName(this.room);

  final Room room;

  @override
  Widget build(BuildContext context) => SizedBox(
    height: 26,
    child: Text(
      'Round ${room.roundNumber + 1}  ',
      style: const TextStyle(
        color: Color(0xFFFFDC7C),
        fontSize: 11,
        fontWeight: FontWeight.w800,
      ),
    ),
  );
}

class QuietNote extends StatelessWidget {
  const QuietNote(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 9),
    child: Text(
      text,
      textAlign: TextAlign.center,
      style: TextStyle(
        color: context.spa.muted,
        fontSize: 12,
        fontFeatures: const [FontFeature.tabularFigures()],
      ),
    ),
  );
}

/// The five moves of the shuffle, filling up as they are performed.
class _ShuffleMoves extends StatefulWidget {
  const _ShuffleMoves({required this.endsAt});

  final int endsAt;

  @override
  State<_ShuffleMoves> createState() => _ShuffleMovesState();
}

class _ShuffleMovesState extends State<_ShuffleMoves> {
  late final Timer _timer = Timer.periodic(
    const Duration(milliseconds: 100),
    (_) => setState(() {}),
  );

  @override
  void initState() {
    super.initState();
    _timer;
  }

  @override
  void dispose() {
    _timer.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final left = math.max(0.0, GameClock.secondsUntil(widget.endsAt));
    final done = shuffleSeconds - left;
    return Column(
      children: [
        Row(
          children: [
            for (final move in shuffleMoves)
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 2),
                  child: Column(
                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(4),
                        child: LinearProgressIndicator(
                          value: ((done - move.start) / move.seconds).clamp(
                            0.0,
                            1.0,
                          ),
                          minHeight: 4,
                          color: context.spa.accent,
                          backgroundColor: context.spa.line,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        move.label,
                        maxLines: 1,
                        style: TextStyle(
                          color: done >= move.start + move.seconds
                              ? context.spa.text
                              : done >= move.start
                              ? context.spa.accent
                              : context.spa.muted,
                          fontSize: 10.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
        QuietNote(left > 0 ? 'Cut in ${left.ceil()}s' : 'Ready to cut'),
      ],
    );
  }
}

/// Three cards each, then two, flying from the deck into every hand.
class _DealTable extends StatefulWidget {
  const _DealTable({required this.room});

  final Room room;

  @override
  State<_DealTable> createState() => _DealTableState();
}

class _DealTableState extends State<_DealTable>
    with SingleTickerProviderStateMixin {
  final _deckKey = GlobalKey();
  final Map<String, GlobalKey> _hands = {};
  final List<Timer> _sounds = [];
  late final AnimationController _flight = AnimationController(
    vsync: this,
    duration: Duration(
      milliseconds: dealMs.round() + _dealStaggerMs * (_largestPacket - 1),
    ),
  );
  CardSprites? _sprites;
  Offset _way = Offset.zero;
  int _cards = 0;

  Room get _room => widget.room;

  @override
  void initState() {
    super.initState();
    if (_room.dealSequenceNumber > 0) _throwAfterLayout();
  }

  @override
  void didUpdateWidget(_DealTable oldWidget) {
    super.didUpdateWidget(oldWidget);
    // A packet flies once, however often the room updates while it is in the air.
    if (_room.dealSequenceNumber != oldWidget.room.dealSequenceNumber) {
      _throwAfterLayout();
    }
  }

  @override
  void dispose() {
    for (final sound in _sounds) {
      sound.cancel();
    }
    _flight.dispose();
    _sprites?.dispose();
    super.dispose();
  }

  void _throwAfterLayout() => WidgetsBinding.instance.addPostFrameCallback((_) {
    if (mounted) _throwPacket();
  });

  void _throwPacket() {
    for (final sound in _sounds) {
      sound.cancel();
    }
    _sounds
      ..clear()
      ..addAll([
        for (var card = 0; card < _room.lastDealtBatchSize; card++)
          Timer(
            Duration(milliseconds: card * _dealStaggerMs),
            () => SpaFeedback.play(SpaSound.deal),
          ),
      ]);
    Offset? middleOf(GlobalKey? key) {
      final box = key?.currentContext?.findRenderObject();
      return box is RenderBox
          ? box.localToGlobal(box.size.center(Offset.zero))
          : null;
    }

    final from = middleOf(_deckKey);
    final to = middleOf(_hands[_room.lastDealtPlayerId]);
    if (from == null || to == null) return;
    if (MediaQuery.disableAnimationsOf(context)) return;
    _way = to - from;
    _cards = _room.lastDealtBatchSize;
    _flight.forward(from: 0);
  }

  String get _title {
    if (_room.dealFinalizing) return 'Everyone has five cards';
    final receiver = _room.playerWith(_room.lastDealtPlayerId);
    if (receiver == null) return 'Three cards each, then two';
    final who = receiver.id == _room.myPlayerId
        ? 'You get'
        : '${receiver.name} gets';
    return '$who ${_room.lastDealtBatchSize} cards';
  }

  @override
  Widget build(BuildContext context) {
    final me = _room.me;
    // The player's own strip comes first so flying cards are painted above it.
    return Column(
      verticalDirection: VerticalDirection.up,
      children: [
        LayoutBuilder(
          builder: (context, constraints) {
            final (:card, :height) = HandRow.measure(constraints.maxWidth);
            return SizedBox(
              height: height + 44,
              child: Center(
                key: _hands.putIfAbsent(_room.myPlayerId, GlobalKey.new),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    for (var index = 0; index < (me?.cardCount ?? 0); index++)
                      Padding(
                        padding: EdgeInsets.symmetric(
                          horizontal: math.min(constraints.maxWidth * 0.008, 5),
                        ),
                        child: _Arriving(
                          key: ValueKey(index),
                          child: CardBack(width: card),
                        ),
                      ),
                  ],
                ),
              ),
            );
          },
        ),
        Expanded(
          child: WoodTable(
            child: Column(
              children: [
                Row(
                  children: [
                    _RoundName(_room),
                    Expanded(
                      child: Text(
                        _title,
                        textAlign: TextAlign.right,
                        style: const TextStyle(
                          color: Color(0xFFF3DFB8),
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
                Expanded(child: LayoutBuilder(builder: _table)),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _table(BuildContext context, BoxConstraints constraints) {
    final Size(:width, :height) = constraints.biggest;
    final deckWidth = math.min(80.0, math.min(width * 0.16, height * 0.19));
    if (_sprites?.cardWidth != deckWidth) {
      _sprites?.dispose();
      _sprites = CardSprites(deckWidth, MediaQuery.devicePixelRatioOf(context));
    }
    final share = _room.dealTotal == 0 ? 0 : _room.dealIndex / _room.dealTotal;
    final layers = (12 - share * 6).round();
    return Stack(
      clipBehavior: Clip.none,
      fit: StackFit.expand,
      children: [
        for (final player in _room.players) _seat(player, constraints.biggest),
        Center(
          child: CustomPaint(
            key: _deckKey,
            foregroundPainter: _PacketPainter(this, _sprites!),
            child: SizedBox(
              width: deckWidth,
              height: deckWidth * cardAspect,
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  for (var layer = 0; layer < layers; layer++)
                    Transform.translate(
                      offset: Offset(layer * 0.6, -layer * 1.2),
                      child: CardBack(width: deckWidth),
                    ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _seat(TablePlayer player, Size table) {
    final isMe = player.id == _room.myPlayerId;
    final side = sideOfSeat(
      _room.players,
      playerId: player.id,
      anchorId: _room.myPlayerId,
    );
    final width = math.min(
      54.0,
      math.min(table.width * 0.096, table.height * 0.11),
    );
    return Align(
      alignment: switch (side) {
        TableSide.north => Alignment.topCenter,
        TableSide.south => Alignment.bottomCenter,
        TableSide.west => Alignment.centerLeft,
        TableSide.east => Alignment.centerRight,
      },
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ConstrainedBox(
            constraints: BoxConstraints(
              maxWidth: math.max(88, table.width * 0.34),
            ),
            child: SeatLabel(
              player: player,
              room: _room,
              isActive:
                  player.id == _room.lastDealtPlayerId && !_room.dealFinalizing,
            ),
          ),
          if (!isMe) ...[
            const SizedBox(height: 6),
            SizedBox(
              key: _hands.putIfAbsent(player.id, GlobalKey.new),
              width: width * 3.1,
              height: width * cardAspect + 6,
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  for (var index = 0; index < player.cardCount; index++)
                    Positioned(
                      left: index * width * 0.52,
                      child: _Arriving(
                        key: ValueKey(index),
                        child: Transform.rotate(
                          angle: (index - 2) * 5 * math.pi / 180,
                          child: CardBack(width: width),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Shows a dealt card only once its flight has ended.
class _Arriving extends StatelessWidget {
  const _Arriving({required this.child, super.key});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.disableAnimationsOf(context)) return child;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: const Duration(milliseconds: 540),
      curve: const Interval(0.66, 1, curve: Curves.easeOut),
      builder: (context, shown, child) => Opacity(
        opacity: shown,
        child: Transform.scale(scale: 0.7 + 0.3 * shown, child: child),
      ),
      child: child,
    );
  }
}

/// The cards of one packet on their way, each with its blur.
class _PacketPainter extends CustomPainter {
  _PacketPainter(this.state, this.sprites) : super(repaint: state._flight);

  final _DealTableState state;
  final CardSprites sprites;

  @override
  void paint(Canvas canvas, Size size) {
    if (!state._flight.isAnimating) return;
    final now = state._flight.value * state._flight.duration!.inMilliseconds;
    canvas.translate(size.width / 2, size.height / 2);
    for (var card = 0; card < state._cards; card++) {
      final since = now - card * _dealStaggerMs;
      final spread = Offset((card - (state._cards - 1) / 2) * 14, 0);
      Pose? poseAt(double lag) {
        final time = since - lag;
        return time < 0 || time > dealMs
            ? null
            : dealPose(state._way + spread, card.isEven ? 180 : -180, time);
      }

      paintTrail(canvas, sprites, null, copies: dealBlurCopies, poseAt: poseAt);
      final pose = poseAt(0);
      if (pose == null) continue;
      canvas
        ..save()
        ..translate(pose.x, pose.y)
        ..rotate(pose.angle * math.pi / 180)
        ..scale(pose.scale);
      sprites.paint(canvas, null, opacity: pose.opacity);
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(_PacketPainter oldDelegate) =>
      oldDelegate.sprites != sprites;
}
