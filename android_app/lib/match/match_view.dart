import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../effects/card_art.dart';
import '../game/progress.dart';
import '../game/room.dart';
import '../game/table_view.dart';
import '../services/game_session.dart';
import '../theme/spa_theme.dart';
import 'pieces.dart';
import 'play_area.dart';
import 'preparation.dart';
import 'summary.dart';

/// Below this height the match scrolls instead of squeezing the cards.
const double _smallestHeight = 560;

/// A started match, from the first shuffle to the final score.
class MatchView extends StatelessWidget {
  const MatchView({
    required this.room,
    required this.session,
    required this.isConnected,
    required this.progress,
    required this.isBusy,
    required this.act,
    required this.onLeave,
    super.key,
  });

  final Room room;
  final GameSession session;
  final bool isConnected;
  final MatchProgress? progress;
  final bool isBusy;
  final Act act;
  final VoidCallback onLeave;

  @override
  Widget build(BuildContext context) {
    final hasEnded =
        room.phase == RoomPhase.roundOver || room.phase == RoomPhase.matchOver;
    final Widget stage;
    if (isPreparing(room.phase)) {
      stage = Preparation(
        key: ValueKey(('preparation', room.roundNumber)),
        room: room,
        session: session,
        isBusy: isBusy,
        act: act,
      );
    } else if (hasEnded) {
      stage = Summary(
        key: ValueKey((room.phase, room.roundNumber)),
        room: room,
        session: session,
        progress: progress,
        isBusy: isBusy,
        act: act,
        onLeave: onLeave,
      );
    } else {
      stage = PlayArea(room: room, session: session, isBusy: isBusy, act: act);
    }
    return MediaQuery.withClampedTextScaling(
      // The table has a fixed amount of room; very large text would push cards off.
      maxScaleFactor: 1.15,
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: RadialGradient(
            center: const Alignment(0, -0.4),
            radius: 0.95,
            colors: [context.spa.pageGlow, context.spa.page],
          ),
        ),
        child: SafeArea(
          child: LayoutBuilder(
            builder: (context, constraints) => SingleChildScrollView(
              clipBehavior: Clip.none,
              physics: constraints.maxHeight >= _smallestHeight
                  ? const NeverScrollableScrollPhysics()
                  : null,
              child: Center(
                child: SizedBox(
                  width: math.min(constraints.maxWidth, 760),
                  height: math.max(constraints.maxHeight, _smallestHeight),
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(10, 4, 10, 8),
                    child: Column(
                      children: [
                        _MatchBar(room: room, onLeave: onLeave),
                        const SizedBox(height: 4),
                        _Scores(room),
                        const SizedBox(height: 8),
                        if (!isConnected) ...[
                          const MatchNote('Connection lost. Reconnecting…'),
                          const SizedBox(height: 8),
                        ],
                        // Last, so that thrown cards pass over the scores.
                        Expanded(child: stage),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _MatchBar extends StatelessWidget {
  const _MatchBar({required this.room, required this.onLeave});

  final Room room;
  final VoidCallback onLeave;

  @override
  Widget build(BuildContext context) => SizedBox(
    height: 38,
    child: Row(
      children: [
        SuitText(
          '♠ SPA',
          style: TextStyle(
            color: context.spa.accent,
            fontSize: 16,
            fontWeight: FontWeight.w900,
            letterSpacing: 1.4,
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            '${room.isLocal ? 'OFFLINE' : room.tournament?.roundName.toUpperCase() ?? 'ROOM ${room.roomCode}'}'
            ' · FIRST TO ${room.targetScore}',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: context.spa.muted,
              fontSize: 9.5,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.6,
            ),
          ),
        ),
        const SoundButton(),
        TextButton(
          onPressed: onLeave,
          style: TextButton.styleFrom(
            foregroundColor: context.spa.accent,
            minimumSize: const Size(0, 34),
            padding: const EdgeInsets.symmetric(horizontal: 8),
            textStyle: const TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w700,
            ),
          ),
          child: const Text('Leave'),
        ),
      ],
    ),
  );
}

class _Scores extends StatelessWidget {
  const _Scores(this.room);

  final Room room;

  @override
  Widget build(BuildContext context) {
    // The points count as soon as the last card is played. Keep them quiet until it
    // has landed.
    final deciding = room.phase == RoomPhase.trickResolving
        ? room.trickResults.lastOrNull
        : null;
    String describe(TablePlayer player) {
      final status = seatStatus(room, player);
      final name = player.id == room.myPlayerId ? 'You' : player.name;
      return status == null ? name : '$name ($status)';
    }

    return Row(
      children: [
        if (room.isTeamGame)
          for (final team in const [0, 1])
            Expanded(
              child: _ScoreTile(
                name: teamName(team),
                detail: [
                  for (final player in room.players)
                    if (player.teamId == team) describe(player),
                ].join(' & '),
                score: room.teamScores[team],
                target: room.targetScore,
                isMine: room.me?.teamId == team,
              ),
            )
        else
          for (final player in room.players)
            Expanded(
              child: _ScoreTile(
                name: player.id == room.myPlayerId ? 'You' : player.name,
                detail: seatStatus(room, player),
                score:
                    player.score -
                    (deciding?.winnerId == player.id ? deciding!.points : 0),
                target: room.targetScore,
                isMine: player.id == room.myPlayerId,
              ),
            ),
      ],
    );
  }
}

/// Too narrow for a name and a two-digit score side by side.
const double _narrowTile = 100;

class _ScoreTile extends StatelessWidget {
  const _ScoreTile({
    required this.name,
    required this.detail,
    required this.score,
    required this.target,
    required this.isMine,
  });

  final String name;
  final String? detail;
  final int score;
  final int target;
  final bool isMine;

  @override
  Widget build(BuildContext context) {
    final nameLine = Text(
      name,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: TextStyle(
        color: context.spa.accent,
        fontSize: 11,
        fontWeight: FontWeight.w800,
        height: 1.2,
      ),
    );
    final detailLine = Text(
      detail ?? '',
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: TextStyle(color: context.spa.muted, fontSize: 9, height: 1.2),
    );
    final points = TweenAnimationBuilder<double>(
      key: ValueKey(score),
      tween: Tween(begin: 0.5, end: 1),
      duration: const Duration(milliseconds: 500),
      curve: popCurve,
      builder: (context, scale, child) =>
          Transform.scale(scale: scale, child: child),
      child: Text(
        '$score',
        style: TextStyle(
          color: context.spa.text,
          fontSize: 20,
          fontWeight: FontWeight.w800,
          height: 1,
          fontFeatures: const [FontFeature.tabularFigures()],
        ),
      ),
    );
    return Container(
      height: 42,
      margin: const EdgeInsets.symmetric(horizontal: 3),
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: context.spa.panel,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: isMine ? context.spa.accent : context.spa.line,
        ),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) => Stack(
          children: [
            if (constraints.maxWidth < _narrowTile)
              Padding(
                padding: const EdgeInsets.fromLTRB(8, 2, 6, 4),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    nameLine,
                    Row(
                      children: [
                        points,
                        const SizedBox(width: 5),
                        Expanded(child: detailLine),
                      ],
                    ),
                  ],
                ),
              )
            else
              Padding(
                padding: const EdgeInsets.fromLTRB(10, 2, 10, 4),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [nameLine, if (detail != null) detailLine],
                      ),
                    ),
                    const SizedBox(width: 6),
                    points,
                  ],
                ),
              ),
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              height: 3,
              child: AnimatedFractionallySizedBox(
                duration: const Duration(milliseconds: 900),
                curve: Curves.easeOutCubic,
                alignment: Alignment.centerLeft,
                widthFactor: (score / target).clamp(0.0, 1.0),
                child: ColoredBox(color: context.spa.accent),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
