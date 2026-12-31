import 'dart:async';

import 'package:flutter/material.dart';

import '../effects/card_art.dart';
import '../effects/effects_layer.dart';
import '../effects/feedback.dart';
import '../effects/particles.dart';
import '../game/progress.dart';
import '../game/room.dart';
import '../game/table_view.dart';
import '../services/game_session.dart';
import '../theme/spa_theme.dart';
import '../widgets/add_tablemates.dart';
import '../widgets/progress_pieces.dart';
import 'pieces.dart';
import 'preparation.dart' show QuietNote;

/// The end of a round, and of the match: who scored, how, and what comes next.
class Summary extends StatefulWidget {
  const Summary({
    required this.room,
    required this.session,
    required this.progress,
    required this.isBusy,
    required this.act,
    required this.onLeave,
    super.key,
  });

  final Room room;
  final GameSession session;
  final MatchProgress? progress;
  final bool isBusy;
  final Act act;
  final VoidCallback onLeave;

  @override
  State<Summary> createState() => _SummaryState();
}

class _SummaryState extends State<Summary> {
  final List<Timer> _confetti = [];

  Room get _room => widget.room;
  bool get _isMatchOver => _room.phase == RoomPhase.matchOver;
  bool get _iWon =>
      _isMatchOver &&
      (_room.isTeamGame
          ? _room.me?.teamId == _room.matchWinnerTeam
          : _room.matchWinnerId == _room.myPlayerId);

  @override
  void initState() {
    super.initState();
    if (!_isMatchOver) return;
    SpaFeedback.play(_iWon ? SpaSound.match : SpaSound.lost);
    if (!_iWon) return;
    for (final delay in const [0, 800]) {
      _confetti.add(Timer(Duration(milliseconds: delay), _throwConfetti));
    }
  }

  @override
  void dispose() {
    for (final timer in _confetti) {
      timer.cancel();
    }
    super.dispose();
  }

  void _throwConfetti() {
    final screen = MediaQuery.sizeOf(context);
    for (final share in const [0.12, 0.5, 0.88]) {
      context.burst(
        BurstKind.confetti,
        Offset(screen.width * share, screen.height * 0.92),
      );
    }
  }

  String get _title {
    if (!_isMatchOver) return 'Round over';
    if (_iWon) {
      return _room.isTeamGame
          ? 'Your team wins the match!'
          : 'You win the match!';
    }
    final winner = _room.isTeamGame
        ? teamName(_room.matchWinnerTeam)
        : _room.nameOf(_room.matchWinnerId);
    return '$winner wins the match';
  }

  @override
  Widget build(BuildContext context) {
    final report = _room.matchReport;
    final progress = widget.progress;
    final parts = [
      if (_room.suddenDeath && !_isMatchOver)
        const MatchNote('Tied at the target. The next round decides it.'),
      if (_room.boards.isEmpty)
        _RoundResult(tricks: _room.trickResults, me: _room.myPlayerId)
      else
        for (final board in _room.boards)
          _RoundResult(
            tableName: board.title,
            tricks: board.roundTricks,
            me: _room.myPlayerId,
          ),
      _Standings(_room),
      if (_isMatchOver && progress != null) _Rewards(progress),
      if (_isMatchOver && report != null)
        _Report(report: report, me: _room.myPlayerId),
      if (_isMatchOver)
        AddTablemates(
          session: widget.session,
          people: [for (final p in _room.players) (p.id, p.name)],
          myId: _room.myPlayerId,
          isBusy: widget.isBusy,
          act: widget.act,
        ),
      if (_isMatchOver) _afterMatch() else _nextRound(),
    ];
    return Center(
      child: SingleChildScrollView(
        child: Container(
          constraints: const BoxConstraints(maxWidth: 560),
          padding: const EdgeInsets.fromLTRB(14, 16, 14, 16),
          decoration: BoxDecoration(
            color: context.spa.panel,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: context.spa.line),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                _title,
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: _isMatchOver ? context.spa.accent : context.spa.text,
                  fontSize: _isMatchOver ? 26 : 22,
                  fontWeight: FontWeight.w900,
                  height: 1.15,
                ),
              ),
              for (final part in parts) ...[const SizedBox(height: 12), part],
            ],
          ),
        ),
      ),
    );
  }

  Widget _nextRound() => Column(
    children: [
      if (canDealNextRound(_room))
        FilledButton(
          onPressed: widget.isBusy
              ? null
              : () => widget.act(widget.session.startNextRound),
          style: matchButtonStyle(context),
          child: const Text('Shuffle and deal next round'),
        )
      else
        Text(
          '${_room.nameOf(_room.roundWinnerId)} won the round and deals next.',
          textAlign: TextAlign.center,
          style: TextStyle(color: context.spa.muted, fontSize: 13),
        ),
      Countdown(
        endsAt: _room.actionEndsAt,
        builder: (context, seconds) => seconds == null
            ? const SizedBox.shrink()
            : QuietNote('Next round starts by itself in ${seconds}s'),
      ),
    ],
  );

  Widget _afterMatch() {
    final rematch = _room.rematch;
    final hasVoted = rematch?.votes.contains(_room.myPlayerId) ?? false;
    return Column(
      children: [
        if (rematch != null) ...[
          FilledButton(
            onPressed: widget.isBusy || hasVoted
                ? null
                : () => widget.act(widget.session.rematch),
            style: matchButtonStyle(context),
            child: Text(hasVoted ? 'Waiting for the others…' : 'Play again'),
          ),
          if (rematch.needed.length > 1)
            QuietNote(
              '${rematch.votes.length} of ${rematch.needed.length} '
              'want a rematch',
            ),
          const SizedBox(height: 9),
        ],
        FilledButton(
          onPressed: widget.onLeave,
          style: matchButtonStyle(context, isPrimary: rematch == null),
          child: Text(
            _room.tournament == null
                ? 'Back to lobby'
                : 'Back to the tournament',
          ),
        ),
        if (_room.isLocal)
          const QuietNote(
            'This match stayed on your phone. Sign in and connect to earn XP.',
          ),
      ],
    );
  }
}

/// The card that scored, and where every point came from.
class _RoundResult extends StatelessWidget {
  const _RoundResult({required this.tricks, required this.me, this.tableName});

  final String? tableName;
  final List<Trick> tricks;
  final String me;

  @override
  Widget build(BuildContext context) {
    final last = tricks.lastOrNull;
    final card = last?.bestCard;
    if (last == null || card == null) return const SizedBox.shrink();
    final chain = last.chainBonus;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: context.spa.highlight,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: context.spa.accentLine),
      ),
      child: Row(
        children: [
          Transform.rotate(angle: -0.087, child: CardFace(card, width: 54)),
          const SizedBox(width: 13),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (tableName != null)
                  Text(
                    tableName!,
                    style: TextStyle(
                      color: context.spa.muted,
                      fontSize: 10,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                Text(
                  trickHeadline(last, me).title,
                  style: TextStyle(
                    color: context.spa.text,
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  'Last trick +${last.points - chain}'
                  '${chain > 0 ? ' · chain from trick 4 +$chain' : ''}',
                  style: TextStyle(color: context.spa.muted, fontSize: 11.5),
                ),
                TextButton(
                  onPressed: () => showPlayedCards(context, tricks),
                  style: TextButton.styleFrom(
                    foregroundColor: context.spa.accent,
                    minimumSize: const Size(0, 30),
                    padding: EdgeInsets.zero,
                    textStyle: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  child: const Text('Played cards'),
                ),
              ],
            ),
          ),
          Text(
            '+${last.points}',
            style: TextStyle(
              color: context.spa.accent,
              fontSize: 27,
              fontWeight: FontWeight.w900,
            ),
          ),
        ],
      ),
    );
  }
}

class _Standings extends StatelessWidget {
  const _Standings(this.room);

  final Room room;

  @override
  Widget build(BuildContext context) {
    final sides = [
      if (room.isTeamGame)
        for (final team in const [0, 1])
          (
            name: teamName(team),
            isMine: room.me?.teamId == team,
            score: room.teamScores[team],
            gained: room.roundTeamPoints[team],
          )
      else
        for (final player in room.players)
          (
            name: player.id == room.myPlayerId ? 'You' : player.name,
            isMine: player.id == room.myPlayerId,
            score: player.score,
            gained: player.id == room.roundWinnerId ? room.lastRoundPoints : 0,
          ),
    ]..sort((a, b) => b.score.compareTo(a.score));
    return Column(
      children: [
        for (final (:name, :isMine, :score, :gained) in sides)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Row(
              children: [
                SizedBox(
                  width: 74,
                  child: Text(
                    name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: isMine ? context.spa.accent : context.spa.text,
                      fontSize: 12.5,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                const SizedBox(width: 9),
                Expanded(
                  child: Meter(
                    share: score / room.targetScore,
                    from: (score - gained) / room.targetScore,
                  ),
                ),
                const SizedBox(width: 9),
                SizedBox(
                  width: 56,
                  child: Text.rich(
                    TextSpan(
                      text: '$score',
                      children: [
                        if (gained > 0)
                          TextSpan(
                            text: '  +$gained',
                            style: TextStyle(color: context.spa.positive),
                          ),
                      ],
                    ),
                    style: TextStyle(
                      color: context.spa.text,
                      fontSize: 13,
                      fontWeight: FontWeight.w800,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

/// What the match was worth to this player beyond the score.
class _Rewards extends StatefulWidget {
  const _Rewards(this.progress);

  final MatchProgress progress;

  @override
  State<_Rewards> createState() => _RewardsState();
}

class _RewardsState extends State<_Rewards> {
  @override
  void initState() {
    super.initState();
    final MatchProgress(:rankUp, :newAchievements) = widget.progress;
    if (rankUp == null && newAchievements.isEmpty) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) context.burstHere(BurstKind.trickWon);
    });
  }

  @override
  Widget build(BuildContext context) {
    final MatchProgress(:profile, :xpEarned, :rankUp, :newAchievements) =
        widget.progress;
    return Container(
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(
        color: context.spa.highlight,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: context.spa.accentLine),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  rankUp == null ? profile.rank : 'New rank: $rankUp',
                  style: TextStyle(
                    color: context.spa.text,
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              Text(
                xpEarned > 0 ? '+$xpEarned XP' : 'No XP this time',
                style: TextStyle(
                  color: context.spa.accent,
                  fontSize: 14,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ],
          ),
          const SizedBox(height: 9),
          RankMeter(profile),
          if (profile.streak > 1)
            Padding(
              padding: const EdgeInsets.only(top: 9),
              child: Text(
                '${profile.streak} wins in a row',
                style: TextStyle(color: context.spa.text, fontSize: 12),
              ),
            ),
          for (final achievement in newAchievements)
            Padding(
              padding: const EdgeInsets.only(top: 9),
              child: AchievementRow(achievement),
            ),
        ],
      ),
    );
  }
}

class _Report extends StatelessWidget {
  const _Report({required this.report, required this.me});

  final MatchReport report;
  final String me;

  @override
  Widget build(BuildContext context) {
    final minutes = (report.durationSeconds / 60).round().clamp(1, 9999);
    Widget cell(String text, {Color? color, bool isName = false}) {
      final label = Text(
        text,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          color: color ?? context.spa.text,
          fontSize: 12,
          fontWeight: isName ? FontWeight.w700 : FontWeight.w400,
          fontFeatures: const [FontFeature.tabularFigures()],
        ),
      );
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 2),
        child: isName ? label : FittedBox(fit: BoxFit.scaleDown, child: label),
      );
    }

    return Column(
      children: [
        Text(
          '${report.rounds} ${report.rounds == 1 ? 'round' : 'rounds'} '
          'in $minutes min',
          style: TextStyle(color: context.spa.muted, fontSize: 11),
        ),
        const SizedBox(height: 4),
        Table(
          defaultVerticalAlignment: TableCellVerticalAlignment.middle,
          columnWidths: const {0: FlexColumnWidth(1.7)},
          border: TableBorder(
            horizontalInside: BorderSide(color: context.spa.line),
          ),
          children: [
            TableRow(
              children: [
                cell('Player', color: context.spa.muted, isName: true),
                for (final title in const [
                  'Rounds',
                  'Dry 6',
                  'Dry 7',
                  'Chains',
                  'Best',
                ])
                  cell(title, color: context.spa.muted),
              ],
            ),
            for (final player in report.players)
              TableRow(
                children: [
                  for (final (index, text) in [
                    player.playerId == me ? 'You' : player.name,
                    '${player.roundsWon}',
                    '${player.dry6}',
                    '${player.dry7}',
                    '${player.chains}',
                    '${player.bestRound}',
                  ].indexed)
                    cell(
                      text,
                      isName: index == 0,
                      color: player.playerId == me ? context.spa.accent : null,
                    ),
                ],
              ),
          ],
        ),
      ],
    );
  }
}
