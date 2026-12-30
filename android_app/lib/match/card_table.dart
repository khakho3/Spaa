import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../effects/card_art.dart';
import '../effects/card_motion.dart';
import '../effects/effects_layer.dart';
import '../effects/feedback.dart';
import '../effects/particles.dart';
import '../game/cards.dart';
import '../game/room.dart';
import '../game/table_view.dart';
import '../theme/spa_theme.dart';
import 'pieces.dart';

/// The winner lights up just after the last card has landed.
const _revealDelay = Duration(milliseconds: 940);

/// Cards rest at slightly different angles, as if thrown by hand.
const _tilts = [-7.0, 4.0, -3.0, 7.0, -5.0];

/// The server gives an absent player this long when the table has no turn timer.
const _awayTurnSeconds = 20;

/// The table during a round: everybody's cards, whose turn it is, and what the
/// trick is worth. Give it a new key for every round and every 2v2 table.
class CardTable extends StatefulWidget {
  const CardTable({
    required this.room,
    required this.view,
    required this.launchOf,
    super.key,
  });

  final Room room;
  final TableView view;

  /// Where on the screen a card was when this player tapped it, or null.
  final Rect? Function(String cardId) launchOf;

  @override
  State<CardTable> createState() => _CardTableState();
}

class _CardTableState extends State<CardTable>
    with SingleTickerProviderStateMixin {
  final _surface = GlobalKey();
  final _random = math.Random();
  late final AnimationController _shake = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 240),
  );
  double _shakePixels = 0;

  /// Cards that were down before this table appeared are simply there; later ones
  /// are thrown.
  late final Set<String> _alreadyDown = {
    for (final trick in widget.view.earlier)
      for (final play in trick.plays) play.card.id,
    for (final play in widget.view.plays)
      if (play != widget.view.inAir) play.card.id,
  };
  CardSprites? _sprites;
  int? _revealedTrick;
  int? _pendingTrick;
  Timer? _reveal;
  Timer? _embers;

  @override
  void initState() {
    super.initState();
    _followTable();
  }

  @override
  void didUpdateWidget(CardTable oldWidget) {
    super.didUpdateWidget(oldWidget);
    _followTable();
  }

  @override
  void dispose() {
    _reveal?.cancel();
    _embers?.cancel();
    _shake.dispose();
    _sprites?.dispose();
    super.dispose();
  }

  void _followTable() {
    final settled = widget.view.settled;
    // One celebration for each trick, however often the server repeats itself.
    if (settled != null && settled.trickNumber != _pendingTrick) {
      _pendingTrick = settled.trickNumber;
      final wasThrown = settled.plays.any(
        (play) => !_alreadyDown.contains(play.card.id),
      );
      _reveal?.cancel();
      _reveal = Timer(wasThrown ? _revealDelay : Duration.zero, () {
        setState(() => _revealedTrick = settled.trickNumber);
        final isDry = trickHeadline(settled, widget.room.myPlayerId).dry;
        if (isDry) _shakeBy(7);
        SpaFeedback.play(isDry ? SpaSound.dry : SpaSound.trick);
      });
    }

    // Embers rise for as long as the scoring trick is being played.
    if (!stakesFor(widget.room, widget.view).scoring) {
      _embers?.cancel();
      _embers = null;
    } else {
      _embers ??= Timer.periodic(const Duration(milliseconds: 160), (_) {
        _surface.currentContext?.burstHere(
          BurstKind.ember,
          Alignment(_random.nextDouble() * 2 - 1, 1),
        );
      });
    }
  }

  void _shakeBy(double pixels) {
    if (MediaQuery.disableAnimationsOf(context)) return;
    _shakePixels = pixels;
    _shake.forward(from: 0);
  }

  void _land() {
    SpaFeedback.play(SpaSound.slap);
    _shakeBy(3);
  }

  /// The point just past the edge of the table where a player sits.
  Offset _besideTable(TableSide side) {
    final box = _surface.currentContext!.findRenderObject()! as RenderBox;
    final Size(:width, :height) = box.size;
    return box.localToGlobal(switch (side) {
      TableSide.north => Offset(width / 2, -30),
      TableSide.south => Offset(width / 2, height + 40),
      TableSide.west => Offset(-30, height / 2),
      TableSide.east => Offset(width + 30, height / 2),
    });
  }

  CardSprites _spritesFor(double width) {
    if (_sprites?.cardWidth != width) {
      _sprites?.dispose();
      _sprites = CardSprites(width, MediaQuery.devicePixelRatioOf(context));
    }
    return _sprites!;
  }

  @override
  Widget build(BuildContext context) {
    final CardTable(:room, :view) = widget;
    final settled = view.settled;
    final winner = settled?.trickNumber == _revealedTrick ? settled : null;
    final stakes = stakesFor(room, view);
    final headline = winner == null
        ? null
        : trickHeadline(winner, room.myPlayerId);
    return WoodTable(
      isHot: stakes.scoring,
      child: Column(
        children: [
          _TableHead(
            room: room,
            view: view,
            finished: [...view.earlier, ?winner],
          ),
          const SizedBox(height: 5),
          _StakesLine(stakes),
          const SizedBox(height: 6),
          Expanded(
            child: AnimatedBuilder(
              animation: _shake,
              builder: (context, child) {
                final time = _shake.value;
                final offset =
                    math.sin(time * math.pi * 4) * (1 - time) * _shakePixels;
                return Transform.translate(
                  offset: Offset(0, _shake.isAnimating ? offset : 0),
                  child: child,
                );
              },
              child: LayoutBuilder(
                key: _surface,
                builder: (context, constraints) => Stack(
                  clipBehavior: Clip.none,
                  fit: StackFit.expand,
                  children: [
                    for (final player in _latestLast(view))
                      _seat(player, constraints.biggest, winner),
                    if (headline != null) Center(child: _TrickBanner(headline)),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// The player whose card is in the air is drawn above the others.
  List<TablePlayer> _latestLast(TableView view) {
    final latest = view.plays.lastOrNull?.playerId;
    return [
      for (final player in view.players)
        if (player.id != latest) player,
      for (final player in view.players)
        if (player.id == latest) player,
    ];
  }

  Widget _seat(TablePlayer player, Size table, Trick? winner) {
    final CardTable(:room, :view) = widget;
    final side = view.sideOf(player.id);
    final isAcross = side == TableSide.west || side == TableSide.east;
    final isDuel = view.players.length == 2;
    final width = math.min(
      isDuel ? 104.0 : 92.0,
      math.min(
        table.width * (isDuel ? 0.21 : 0.18),
        table.height * (isDuel ? 0.24 : 0.19),
      ),
    );
    final height = width * cardAspect;
    final gap = width * 0.34;
    final length = width + gap * (tricksPerRound - 1);
    final area = isAcross ? Size(height, length) : Size(length, height);

    final past = [
      for (final trick in view.earlier)
        for (final play in trick.plays)
          if (play.playerId == player.id) play,
    ];
    final plays = [
      ...past,
      for (final play in view.plays)
        if (play.playerId == player.id) play,
    ];
    final leader = view.settled == null && view.plays.length > 1
        ? leadingPlay(view.plays)
        : null;
    final latest = view.plays.lastOrNull;
    // Players at the sides see their own cards upright, so those lie across.
    final turned = switch (side) {
      TableSide.west => 90.0,
      TableSide.east => -90.0,
      _ => 0.0,
    };

    final isActive = view.turnPlayerId == player.id;
    final label = ConstrainedBox(
      constraints: BoxConstraints(maxWidth: math.max(88, table.width * 0.34)),
      child: SeatLabel(
        player: player,
        room: room,
        isActive: isActive,
        turnBar: isActive && view.turnEndsAt != null
            ? TurnBar(
                key: ValueKey(view.turnEndsAt),
                endsAt: view.turnEndsAt!,
                seconds: room.turnTimerSeconds == 0
                    ? _awayTurnSeconds
                    : room.turnTimerSeconds,
              )
            : null,
      ),
    );
    final stack = SizedBox.fromSize(
      size: area,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          if (plays.isEmpty)
            Center(
              child: _EmptySlot(width: width, turned: isAcross),
            ),
          for (final (index, play) in plays.indexed)
            AnimatedPositioned(
              key: ValueKey(play.card.id),
              duration: const Duration(milliseconds: 350),
              curve: Curves.easeOutCubic,
              left:
                  (area.width - width) / 2 +
                  (isAcross ? 0 : gap * (index - (plays.length - 1) / 2)),
              top:
                  (area.height - height) / 2 +
                  (isAcross ? gap * (index - (plays.length - 1) / 2) : 0),
              width: width,
              height: height,
              child: _PlayedCard(
                play: play,
                width: width,
                angle: turned + _tilts[index % _tilts.length],
                sprites: _spritesFor(width),
                tone: index < past.length
                    ? _Tone.past
                    : winner != null
                    ? winner.bestCard == play.card
                          ? _Tone.winner
                          : _Tone.beaten
                    : leader?.card == play.card
                    ? _Tone.leading
                    : _Tone.plain,
                isThrown:
                    play.card == latest?.card &&
                    !_alreadyDown.contains(play.card.id),
                launch: widget.launchOf(play.card.id),
                besideTable: () => _besideTable(side),
                onLand: _land,
              ),
            ),
        ],
      ),
    );
    return Align(
      key: ValueKey(player.id),
      alignment: switch (side) {
        TableSide.north => Alignment.topCenter,
        TableSide.south => Alignment.bottomCenter,
        TableSide.west => Alignment.centerLeft,
        TableSide.east => Alignment.centerRight,
      },
      child: Column(
        mainAxisSize: MainAxisSize.min,
        verticalDirection: side == TableSide.south
            ? VerticalDirection.up
            : VerticalDirection.down,
        children: [label, const SizedBox(height: 6), stack],
      ),
    );
  }
}

class _TableHead extends StatelessWidget {
  const _TableHead({
    required this.room,
    required this.view,
    required this.finished,
  });

  final Room room;
  final TableView view;
  final List<Trick> finished;

  @override
  Widget build(BuildContext context) => SizedBox(
    height: 28,
    child: Row(
      children: [
        Expanded(
          child: Text(
            view.board?.title ?? 'Round ${room.roundNumber}',
            style: const TextStyle(
              color: Color(0xFFFFDC7C),
              fontSize: 11,
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
        _RoundTrack(
          me: room.myPlayerId,
          trickNumber: view.trickNumber,
          finished: finished,
        ),
        Expanded(
          child: Align(
            alignment: Alignment.centerRight,
            child: OutlinedButton(
              onPressed: () => showPlayedCards(context, view.earlier),
              style: OutlinedButton.styleFrom(
                foregroundColor: TableColors.gold,
                backgroundColor: const Color(0xFF25180F),
                side: const BorderSide(color: Color(0xFF85631C)),
                minimumSize: Size.zero,
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                textStyle: const TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.w800,
                ),
              ),
              child: const FittedBox(
                fit: BoxFit.scaleDown,
                child: Text('Played cards'),
              ),
            ),
          ),
        ),
      ],
    ),
  );
}

/// Five steps to the only trick that scores.
class _RoundTrack extends StatelessWidget {
  const _RoundTrack({
    required this.me,
    required this.trickNumber,
    required this.finished,
  });

  final String me;
  final int trickNumber;
  final List<Trick> finished;

  @override
  Widget build(BuildContext context) => Semantics(
    label: 'Trick $trickNumber of $tricksPerRound',
    excludeSemantics: true,
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var number = 1; number <= tricksPerRound; number++)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 2),
            child: _step(number),
          ),
      ],
    ),
  );

  Widget _step(int number) {
    final trick = finished
        .where((trick) => trick.trickNumber == number)
        .firstOrNull;
    final isNow = trick == null && number == trickNumber;
    final (Color border, Color ink, Color fill) = trick != null
        ? trick.winnerId == me
              ? (const Color(0xFF5FD39D), Colors.white, const Color(0xFF1C7D54))
              : (
                  const Color(0xFF6B4A2C),
                  const Color(0xFFC7A77B),
                  const Color(0xFF3D2415),
                )
        : isNow
        ? (const Color(0xFFFFF0C0), const Color(0xFF2A190F), TableColors.gold)
        : (
            const Color(0xFF96713B),
            const Color(0xFFE8CFA0),
            const Color(0xD02A190F),
          );
    final size = number == tricksPerRound ? 26.0 : 21.0;
    final step = AnimatedContainer(
      duration: const Duration(milliseconds: 250),
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: fill,
        shape: BoxShape.circle,
        border: Border.all(color: border),
      ),
      child: Text(
        trick != null
            ? trick.winnerName.characters.firstOrNull?.toUpperCase() ?? '?'
            : number == tricksPerRound
            ? '★'
            : '$number',
        style: TextStyle(
          color: ink,
          fontSize: number == tricksPerRound ? 12 : 10,
          fontWeight: FontWeight.w800,
          height: 1,
        ),
      ),
    );
    return isNow ? Breathing(child: step) : step;
  }
}

/// Swells and shrinks gently to say "this one, now".
class Breathing extends StatefulWidget {
  const Breathing({
    required this.child,
    this.period = const Duration(milliseconds: 1100),
    super.key,
  });

  final Widget child;
  final Duration period;

  @override
  State<Breathing> createState() => _BreathingState();
}

class _BreathingState extends State<Breathing>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: widget.period,
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _controller.stop();
    } else if (!_controller.isAnimating) {
      _controller.repeat(reverse: true);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ScaleTransition(
    scale: _controller.drive(
      Tween(begin: 1.0, end: 1.06).chain(CurveTween(curve: Curves.easeInOut)),
    ),
    child: widget.child,
  );
}

class _StakesLine extends StatelessWidget {
  const _StakesLine(this.stakes);

  final Stakes stakes;

  @override
  Widget build(BuildContext context) => Column(
    children: [
      Text(
        stakes.title,
        textAlign: TextAlign.center,
        style: TextStyle(
          color: stakes.scoring ? Colors.white : const Color(0xFFFFE3A1),
          fontSize: stakes.scoring ? 14 : 12,
          fontWeight: FontWeight.w800,
          shadows: [
            if (stakes.scoring)
              const Shadow(color: Color(0xFFFF9D2E), blurRadius: 14),
          ],
        ),
      ),
      const SizedBox(height: 1),
      Text(
        stakes.detail,
        textAlign: TextAlign.center,
        style: const TextStyle(color: Color(0xFFECD9B8), fontSize: 10.5),
      ),
    ],
  );
}

class _EmptySlot extends StatelessWidget {
  const _EmptySlot({required this.width, required this.turned});

  final double width;
  final bool turned;

  @override
  Widget build(BuildContext context) {
    final height = width * cardAspect;
    return Container(
      width: turned ? height : width,
      height: turned ? width : height,
      decoration: BoxDecoration(
        color: const Color(0x6627180F),
        borderRadius: BorderRadius.circular(width * 0.12),
        border: Border.all(color: const Color(0x4DFFD36E)),
      ),
    );
  }
}

class _TrickBanner extends StatelessWidget {
  const _TrickBanner(this.headline);

  final TrickHeadline headline;

  @override
  Widget build(BuildContext context) {
    final (:title, :points, :dry) = headline;
    return Semantics(
      liveRegion: true,
      child: TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: 1),
        duration: const Duration(milliseconds: 450),
        builder: (context, time, child) => Opacity(
          opacity: math.min(1, time * 3),
          child: Transform.scale(
            scale: 0.5 + 0.5 * popCurve.transform(time),
            child: child,
          ),
        ),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(99),
            color: const Color(0xEC1C1009),
            gradient: dry
                ? const LinearGradient(
                    colors: [Color(0xFF8E2A12), Color(0xFFD9601A)],
                  )
                : null,
            border: Border.all(
              color: dry ? const Color(0xFFFFE39A) : TableColors.gold,
            ),
            boxShadow: [
              BoxShadow(
                color: dry ? const Color(0xB0FF8A1F) : const Color(0xAA000000),
                blurRadius: dry ? 34 : 26,
              ),
            ],
          ),
          child: Text.rich(
            TextSpan(
              text: title,
              children: [
                if (points > 0)
                  TextSpan(
                    text: '  +$points',
                    style: TextStyle(
                      color: dry ? const Color(0xFFFFF3C9) : TableColors.gold,
                      fontSize: dry ? 20 : 16,
                    ),
                  ),
              ],
            ),
            maxLines: 1,
            style: TextStyle(
              color: Colors.white,
              fontSize: dry ? 16 : 13,
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
      ),
    );
  }
}

enum _Tone {
  plain,

  /// Ahead in the trick being played.
  leading,
  winner,
  beaten,

  /// From an earlier trick.
  past;

  double get shade => switch (this) {
    past => 0.42,
    beaten => 0.46,
    _ => 0,
  };

  List<BoxShadow> get glow => switch (this) {
    leading => const [
      BoxShadow(color: Color(0xCCFFC21C), spreadRadius: 2),
      BoxShadow(color: Color(0x80000000), blurRadius: 10, offset: Offset(0, 3)),
    ],
    winner => const [
      BoxShadow(color: TableColors.gold, spreadRadius: 3),
      BoxShadow(color: Color(0xCCFFC21C), blurRadius: 30),
    ],
    _ => const [
      BoxShadow(color: Color(0x00FFC21C)),
      BoxShadow(color: Color(0x73000000), blurRadius: 5, offset: Offset(0, 2)),
    ],
  };
}

/// One card on the table. If it has just been played it flies in, trailing its
/// motion blur, and lands with a slap.
class _PlayedCard extends StatefulWidget {
  const _PlayedCard({
    required this.play,
    required this.width,
    required this.angle,
    required this.sprites,
    required this.tone,
    required this.isThrown,
    required this.launch,
    required this.besideTable,
    required this.onLand,
  });

  final Play play;
  final double width;

  /// Degrees it lies turned on the table.
  final double angle;
  final CardSprites sprites;
  final _Tone tone;
  final bool isThrown;
  final Rect? launch;
  final Offset Function() besideTable;
  final VoidCallback onLand;

  @override
  State<_PlayedCard> createState() => _PlayedCardState();
}

class _PlayedCardState extends State<_PlayedCard>
    with SingleTickerProviderStateMixin {
  late final AnimationController _flight;

  /// Null until the first layout has shown where the card will come to rest.
  Pose? _from;
  late bool _isFlying = widget.isThrown;
  bool _hasLanded = false;

  @override
  void initState() {
    super.initState();
    // Not made on first use: a card that never flies would then make it while it
    // is being disposed of.
    _flight = AnimationController(
      vsync: this,
      // The blur trail needs a moment longer than the card to come to rest.
      duration: const Duration(milliseconds: 1400),
    )..addListener(_checkLanding);
    if (!_isFlying) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _takeOff();
    });
  }

  @override
  void didUpdateWidget(_PlayedCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.tone != _Tone.winner || oldWidget.tone == _Tone.winner) return;
    final isDry = widget.play.card.rank <= 7;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        context.burstHere(isDry ? BurstKind.dryWin : BurstKind.trickWon);
      }
    });
  }

  @override
  void dispose() {
    _flight.dispose();
    super.dispose();
  }

  void _takeOff() {
    if (MediaQuery.disableAnimationsOf(context)) {
      setState(() => _isFlying = false);
      _land();
      return;
    }
    final box = context.findRenderObject()! as RenderBox;
    final launch = widget.launch;
    final way =
        (launch?.center ?? widget.besideTable()) -
        box.localToGlobal(box.size.center(Offset.zero));
    setState(
      () => _from = Pose(
        x: way.dx,
        y: way.dy,
        angle: launch == null ? widget.angle + 70 : 0,
        scale: launch == null ? 0.8 : launch.height / box.size.height,
      ),
    );
    _flight.forward().then((_) {
      if (mounted) setState(() => _isFlying = false);
    });
  }

  void _checkLanding() {
    if (!_hasLanded && _elapsed >= landingMs) _land();
  }

  void _land() {
    _hasLanded = true;
    context.burstHere(BurstKind.landing);
    widget.onLand();
  }

  double get _elapsed => _flight.value * _flight.duration!.inMilliseconds;

  Pose _poseAt(double ms) =>
      throwPose(_from!, widget.angle, ms.clamp(0, throwMs));

  @override
  Widget build(BuildContext context) {
    final _PlayedCard(:play, :width, :angle, :sprites, :tone) = widget;
    final radius = BorderRadius.circular(width * 0.12);
    final card = RepaintBoundary(
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 300),
        decoration: BoxDecoration(borderRadius: radius, boxShadow: tone.glow),
        foregroundDecoration: BoxDecoration(
          borderRadius: radius,
          color: Color.fromRGBO(12, 6, 3, tone.shade),
        ),
        child: CardFace(play.card, width: width),
      ),
    );
    return Semantics(
      image: true,
      label: '${play.playerName}: ${play.card.label}',
      child: AnimatedScale(
        scale: tone == _Tone.winner ? 1.16 : 1,
        duration: const Duration(milliseconds: 300),
        curve: popCurve,
        child: !_isFlying
            ? Transform.rotate(angle: angle * math.pi / 180, child: card)
            : _from == null
            ? null
            : CustomPaint(
                painter: _TrailPainter(this, sprites, play.card),
                child: AnimatedBuilder(
                  animation: _flight,
                  builder: (context, child) {
                    final pose = _poseAt(_elapsed);
                    return Transform(
                      alignment: Alignment.center,
                      transform: Matrix4.identity()
                        ..translateByDouble(pose.x, pose.y, 0, 1)
                        ..rotateZ(pose.angle * math.pi / 180)
                        ..scaleByDouble(pose.scale, pose.scale, 1, 1),
                      child: child,
                    );
                  },
                  child: card,
                ),
              ),
      ),
    );
  }
}

/// Fading copies of a flying card, each a few milliseconds behind the last.
class _TrailPainter extends CustomPainter {
  _TrailPainter(this.state, this.sprites, this.card)
    : super(repaint: state._flight);

  final _PlayedCardState state;
  final CardSprites sprites;
  final SpaCard card;

  @override
  void paint(Canvas canvas, Size size) {
    final now = state._elapsed;
    canvas.translate(size.width / 2, size.height / 2);
    paintTrail(
      canvas,
      sprites,
      card,
      copies: throwBlurCopies,
      poseAt: (lag) => now < lag ? null : state._poseAt(now - lag),
    );
  }

  @override
  bool shouldRepaint(_TrailPainter oldDelegate) => oldDelegate.card != card;
}

/// Draws the blur behind a card. [poseAt] says where the card was that many
/// milliseconds ago, or null when it had not left yet.
void paintTrail(
  Canvas canvas,
  CardSprites sprites,
  SpaCard? card, {
  required int copies,
  required Pose? Function(double lag) poseAt,
}) {
  for (var behind = copies; behind >= 1; behind--) {
    final pose = poseAt(behind * blurLagMs);
    if (pose == null) continue;
    canvas
      ..save()
      ..translate(pose.x, pose.y)
      ..rotate(pose.angle * math.pi / 180)
      ..scale(pose.scale);
    sprites.paint(
      canvas,
      card,
      opacity: pose.opacity * blurStrength(behind, copies),
    );
    canvas.restore();
  }
}
