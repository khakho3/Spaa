import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../effects/card_art.dart';
import '../effects/feedback.dart';
import '../game/cards.dart';
import '../game/room.dart';
import '../game/table_view.dart';
import '../services/game_session.dart';
import '../theme/spa_theme.dart';
import 'card_table.dart';
import 'pieces.dart';

/// A round in play: the table, what is happening, and this player's cards.
class PlayArea extends StatefulWidget {
  const PlayArea({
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
  State<PlayArea> createState() => _PlayAreaState();
}

class _PlayAreaState extends State<PlayArea> {
  /// Where the last card was on screen when it was tapped, so it can fly from there.
  String? _launchedCard;
  Rect? _launchBox;
  bool _wasMyTurn = false;

  @override
  void initState() {
    super.initState();
    _announceTurn();
  }

  @override
  void didUpdateWidget(PlayArea oldWidget) {
    super.didUpdateWidget(oldWidget);
    _announceTurn();
  }

  void _announceTurn() {
    final isMyTurn = TableView.of(widget.room).myTurn;
    if (isMyTurn && !_wasMyTurn) SpaFeedback.play(SpaSound.turn);
    _wasMyTurn = isMyTurn;
  }

  Future<void> _play(SpaCard card, Rect box, String? boardId) {
    _launchedCard = card.id;
    _launchBox = box;
    return widget.act(() => widget.session.playCard(card.id, boardId: boardId));
  }

  @override
  Widget build(BuildContext context) {
    final room = widget.room;
    final view = TableView.of(room);
    final hand = room.me?.hand ?? const <SpaCard>[];
    final partnerTable = view.spectating
        ? null
        : room.boards
              .where((board) => board.boardId != view.board?.boardId)
              .firstOrNull;
    // Built from the bottom up, because cards leaving the hand fly over it: what is
    // painted last is on top.
    return Column(
      verticalDirection: VerticalDirection.up,
      children: [
        if (!view.spectating)
          HandRow(
            key: ValueKey(room.roundNumber),
            hand: hand,
            view: view,
            isBusy: widget.isBusy,
            onPlay: (card, box) => _play(card, box, view.board?.boardId),
          ),
        const SizedBox(height: 8),
        _Prompt(room: room, view: view, hand: hand),
        const SizedBox(height: 8),
        Expanded(
          child: CardTable(
            key: ValueKey((room.roundNumber, view.board?.boardId)),
            room: room,
            view: view,
            launchOf: (cardId) => cardId == _launchedCard ? _launchBox : null,
          ),
        ),
        if (partnerTable != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Text(
              partnerTable.isDone
                  ? 'Your partner’s table is done'
                  : 'Your partner’s table is on trick '
                        '${partnerTable.trickNumber} of $tricksPerRound',
              style: const TextStyle(
                color: TableColors.muted,
                fontSize: 11,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        if (view.spectating)
          const Padding(
            padding: EdgeInsets.only(bottom: 8),
            child: MatchNote(
              'Your table is done. Now watching the other one.',
              isCalm: true,
            ),
          ),
      ],
    );
  }
}

/// One line above the hand that always says what is happening.
class _Prompt extends StatelessWidget {
  const _Prompt({required this.room, required this.view, required this.hand});

  final Room room;
  final TableView view;
  final List<SpaCard> hand;

  String get _text {
    if (view.myTurn) return handHint(view, hand);
    if (view.turnPlayerId != null) {
      return '${room.nameOf(view.turnPlayerId)} is choosing a card';
    }
    final latest = view.plays.lastOrNull;
    if (latest == null) return 'Get ready';
    final who = latest.playerId == room.myPlayerId ? 'You' : latest.playerName;
    return '$who played ${latest.card.label}';
  }

  @override
  Widget build(BuildContext context) => Countdown(
    endsAt: view.turnEndsAt,
    onSecond: (seconds) {
      if (view.myTurn && seconds > 0 && seconds <= 3) {
        SpaFeedback.play(SpaSound.tick);
      }
    },
    builder: (context, seconds) {
      final isUrgent = view.myTurn && seconds != null && seconds <= 3;
      final ink = isUrgent
          ? Colors.white
          : view.myTurn
          ? TableColors.input
          : const Color(0xFFD3E6DC);
      final line = AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        constraints: const BoxConstraints(minHeight: 36),
        padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 6),
        decoration: BoxDecoration(
          color: isUrgent
              ? TableColors.danger
              : view.myTurn
              ? TableColors.gold
              : const Color(0xAA05271F),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Row(
          children: [
            Expanded(
              child: Semantics(
                liveRegion: true,
                child: SuitText(
                  _text,
                  lead: view.myTurn ? 'Your turn  ' : '',
                  style: TextStyle(
                    color: ink,
                    fontSize: 12.5,
                    fontWeight: view.myTurn ? FontWeight.w600 : FontWeight.w400,
                    height: 1.25,
                  ),
                ),
              ),
            ),
            if (seconds != null)
              Padding(
                padding: const EdgeInsets.only(left: 8),
                child: Text(
                  '${seconds}s',
                  style: TextStyle(
                    color: ink,
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ),
          ],
        ),
      );
      return isUrgent
          ? Breathing(period: const Duration(milliseconds: 400), child: line)
          : line;
    },
  );
}

/// This player's cards, fanned out. Cards that may not be played are dimmed and
/// say why when tapped.
class HandRow extends StatefulWidget {
  const HandRow({
    required this.hand,
    required this.view,
    required this.isBusy,
    required this.onPlay,
    super.key,
  });

  final List<SpaCard> hand;
  final TableView view;
  final bool isBusy;
  final Future<void> Function(SpaCard card, Rect box) onPlay;

  /// Card width and strip height for a given row width, shared with the deal.
  static ({double card, double height}) measure(double rowWidth) {
    final card = math.min(rowWidth * 0.184, 92.0);
    return (card: card, height: card * cardAspect + 24);
  }

  @override
  State<HandRow> createState() => _HandRowState();
}

class _HandRowState extends State<HandRow> {
  SpaCard? _leaving;
  String? _refusal;

  @override
  void didUpdateWidget(HandRow oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!widget.view.myTurn) _refusal = null;
  }

  /// Returns false when the card may not be played.
  bool _choose(SpaCard card, Rect box) {
    final HandRow(:hand, :view, :isBusy, :onPlay) = widget;
    if (!view.myTurn || isBusy || _leaving != null) return true;
    if (!legalCards(hand, view.plays).contains(card)) {
      final led = view.plays.first.card.suit;
      setState(() => _refusal = 'Play a ${led.symbol} ${led.localName} first.');
      return false;
    }
    setState(() {
      _refusal = null;
      _leaving = card;
    });
    onPlay(card, box).whenComplete(() {
      if (mounted) setState(() => _leaving = null);
    });
    return true;
  }

  @override
  Widget build(BuildContext context) {
    final HandRow(:hand, :view) = widget;
    final legal = view.myTurn ? legalCards(hand, view.plays) : hand;
    return LayoutBuilder(
      builder: (context, constraints) {
        final (card: cardWidth, :height) = HandRow.measure(
          constraints.maxWidth,
        );
        return SizedBox(
          height: height,
          child: Stack(
            clipBehavior: Clip.none,
            alignment: Alignment.topCenter,
            children: [
              Padding(
                padding: const EdgeInsets.only(top: 14),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    for (final (index, card) in hand.indexed)
                      Padding(
                        padding: EdgeInsets.symmetric(
                          horizontal: math.min(constraints.maxWidth * 0.008, 5),
                        ),
                        child: _HandCard(
                          key: ValueKey(card.id),
                          card: card,
                          width: cardWidth,
                          index: index,
                          lean: index - (hand.length - 1) / 2,
                          isBlocked: !legal.contains(card),
                          isReady: view.myTurn && legal.contains(card),
                          isLeaving: card == _leaving,
                          onTap: (box) => _choose(card, box),
                        ),
                      ),
                  ],
                ),
              ),
              if (_refusal != null && view.myTurn)
                Positioned(
                  bottom: 4,
                  child: Semantics(
                    liveRegion: true,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 13,
                        vertical: 7,
                      ),
                      decoration: BoxDecoration(
                        color: TableColors.danger,
                        borderRadius: BorderRadius.circular(99),
                      ),
                      child: SuitText(
                        _refusal!,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}

class _HandCard extends StatefulWidget {
  const _HandCard({
    required this.card,
    required this.width,
    required this.index,
    required this.lean,
    required this.isBlocked,
    required this.isReady,
    required this.isLeaving,
    required this.onTap,
    super.key,
  });

  final SpaCard card;
  final double width;
  final int index;

  /// Places from the middle of the fan, negative on the left.
  final double lean;
  final bool isBlocked;
  final bool isReady;
  final bool isLeaving;

  /// Gets the card's place on the screen, and returns false to refuse it.
  final bool Function(Rect box) onTap;

  @override
  State<_HandCard> createState() => _HandCardState();
}

class _HandCardState extends State<_HandCard> with TickerProviderStateMixin {
  /// Turns the card face up when the hand has just been dealt.
  late final AnimationController _turnOver = AnimationController(
    vsync: this,
    duration: Duration(milliseconds: 500 + widget.index * 70),
  );
  late final AnimationController _refuse = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 260),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _turnOver.value = 1;
    } else if (_turnOver.isDismissed) {
      _turnOver.forward();
    }
  }

  @override
  void dispose() {
    _turnOver.dispose();
    _refuse.dispose();
    super.dispose();
  }

  void _tap() {
    final box = context.findRenderObject()! as RenderBox;
    final wasAllowed = widget.onTap(box.localToGlobal(Offset.zero) & box.size);
    if (!wasAllowed && !MediaQuery.disableAnimationsOf(context)) {
      _refuse.forward(from: 0);
    }
  }

  double get _turn {
    final delay = widget.index * 70 / _turnOver.duration!.inMilliseconds;
    final time = Interval(delay, 1, curve: Curves.easeOutCubic);
    return (1 - time.transform(_turnOver.value)) * 88 * math.pi / 180;
  }

  @override
  Widget build(BuildContext context) {
    final _HandCard(:card, :width, :lean, :isBlocked, :isReady, :isLeaving) =
        widget;
    final radius = BorderRadius.circular(width * 0.12);
    final lift = isLeaving ? -28.0 : lean * lean * 1.8 - (isReady ? 8 : 0);
    return Semantics(
      button: true,
      enabled: isReady,
      label: card.label,
      onTap: _tap,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: _tap,
        excludeFromSemantics: true,
        child: AnimatedBuilder(
          animation: Listenable.merge([_turnOver, _refuse]),
          builder: (context, child) => Transform(
            alignment: Alignment.center,
            transform: Matrix4.identity()
              ..setEntry(3, 2, 0.0012)
              ..translateByDouble(
                math.sin(_refuse.value * math.pi * 4) * (1 - _refuse.value) * 6,
                0,
                0,
                1,
              )
              ..rotateY(_turn),
            child: child,
          ),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOutCubic,
            width: width,
            height: width * cardAspect,
            transformAlignment: Alignment.center,
            transform: Matrix4.translationValues(0, lift, 0)
              ..rotateZ(isLeaving ? 0 : lean * 2.2 * math.pi / 180),
            decoration: BoxDecoration(
              borderRadius: radius,
              boxShadow: isReady
                  ? const [
                      BoxShadow(color: TableColors.gold, spreadRadius: 2),
                      BoxShadow(
                        color: Color(0x80000000),
                        blurRadius: 16,
                        offset: Offset(0, 6),
                      ),
                    ]
                  : const [
                      BoxShadow(color: Color(0x00FFC21C)),
                      BoxShadow(
                        color: Color(0x73000000),
                        blurRadius: 5,
                        offset: Offset(0, 2),
                      ),
                    ],
            ),
            foregroundDecoration: BoxDecoration(
              borderRadius: radius,
              color: Color.fromRGBO(5, 12, 10, isBlocked ? 0.5 : 0),
            ),
            child: CardFace(card, width: width),
          ),
        ),
      ),
    );
  }
}
