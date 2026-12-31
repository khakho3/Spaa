import 'dart:async';

import 'package:flutter/material.dart';

import '../effects/effects_layer.dart';
import '../effects/feedback.dart';
import '../effects/particles.dart';
import '../game/room.dart' show AceRule;
import '../game/social.dart';
import '../match/code_card.dart';
import '../match/pieces.dart';
import '../match/preparation.dart' show QuietNote;
import '../services/game_server_service.dart';
import '../theme/spa_theme.dart';
import '../widgets/add_tablemates.dart';
import '../widgets/room_close_confirmation.dart';
import '../widgets/spa_setup_widgets.dart' show SpaRoundButton;

/// A 2v2 tournament, from choosing partners to the champions. The matches open on
/// top of it.
class TournamentScreen extends StatefulWidget {
  const TournamentScreen({required this.server, super.key});

  /// Must already be in a tournament.
  final GameServerService server;

  @override
  State<TournamentScreen> createState() => _TournamentScreenState();
}

class _TournamentScreenState extends State<TournamentScreen> {
  /// The last known state. It stays on show while the screen slides away.
  late Tournament _tournament = widget.server.tournament.value!;
  late final StreamSubscription<String> _closures;
  late final Listenable _changes = Listenable.merge([
    widget.server.tournament,
    widget.server.isConnected,
  ]);
  bool _isBusy = false;

  @override
  void initState() {
    super.initState();
    _changes.addListener(_follow);
    _closures = widget.server.closures.listen((reason) {
      if (widget.server.tournament.value == null) _exit(reason);
    });
  }

  @override
  void dispose() {
    _changes.removeListener(_follow);
    unawaited(_closures.cancel());
    super.dispose();
  }

  void _follow() => setState(
    () => _tournament = widget.server.tournament.value ?? _tournament,
  );

  Future<void> _act(Future<void> Function() request) async {
    if (_isBusy) return;
    setState(() => _isBusy = true);
    try {
      await request();
    } on GameServerException catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(SnackBar(content: Text(error.message)));
      }
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

  void _exit([String? reason]) {
    if (!mounted || !(ModalRoute.of(context)?.isActive ?? false)) return;
    final messenger = ScaffoldMessenger.of(context);
    final here = ModalRoute.of(context);
    // An open dialog sits on top and has to go first.
    Navigator.of(context)
      ..popUntil((route) => route == here)
      ..pop();
    if (reason != null) {
      messenger.showSnackBar(SnackBar(content: Text(reason)));
    }
  }

  Future<void> _leave() async {
    final (title, message) = switch (_tournament.standing) {
      Standing.lobby when _tournament.isHost => (
        'Close tournament?',
        'Closing it clears this code and sends everyone back.',
      ),
      Standing.lobby => (
        'Leave tournament?',
        'You give up your place, and your partner has to choose someone else.',
      ),
      Standing.playing || Standing.waiting => (
        'Leave the tournament?',
        'The AI plays for you from now on. You can come back with the '
            'tournament code.',
      ),
      Standing.out || Standing.champion => (null, ''),
    };
    if (title != null) {
      final isSure = await showRoomCloseConfirmation(
        context,
        title: title,
        message: message,
      );
      if (isSure != true || !mounted) return;
    }
    _exit();
    unawaited(widget.server.leaveTournament());
  }

  @override
  Widget build(BuildContext context) => PopScope<void>(
    canPop: false,
    onPopInvokedWithResult: (didPop, _) {
      if (!didPop) unawaited(_leave());
    },
    child: EffectsLayer(
      child: Scaffold(
        backgroundColor: context.spa.page,
        body: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 560),
              child: Column(
                children: [
                  _header(),
                  if (!widget.server.isConnected.value)
                    const Padding(
                      padding: EdgeInsets.fromLTRB(14, 0, 14, 6),
                      child: MatchNote('Connection lost. Reconnecting…'),
                    ),
                  Expanded(
                    child: ListView(
                      padding: const EdgeInsets.fromLTRB(14, 6, 14, 14),
                      children: _tournament.phase == TournamentPhase.lobby
                          ? _lobby()
                          : _bracket(),
                    ),
                  ),
                  if (_tournament.phase == TournamentPhase.lobby) _start(),
                  if (_tournament.phase == TournamentPhase.finished)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(14, 4, 14, 10),
                      child: FilledButton(
                        onPressed: _leave,
                        style: matchButtonStyle(context),
                        child: const Text('Back to lobby'),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    ),
  );

  Widget _header() => Padding(
    padding: const EdgeInsets.fromLTRB(12, 5, 12, 7),
    child: Row(
      children: [
        SpaRoundButton(
          icon: Icons.arrow_back_rounded,
          label: 'Back',
          onTap: _leave,
        ),
        Expanded(
          child: Text(
            '2v2 Tournament',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: context.spa.text,
              fontSize: 17,
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
        const SizedBox(width: 34),
      ],
    ),
  );

  Widget _friendRow() => Padding(
    padding: const EdgeInsets.only(top: 14),
    child: AddTablemates(
      session: widget.server,
      people: [for (final p in _tournament.players) (p.id, p.name)],
      myId: _tournament.myPlayerId,
      isBusy: _isBusy,
      act: _act,
    ),
  );

  List<Widget> _lobby() => [
    CodeCard(
      what: 'tournament',
      code: _tournament.code,
      details:
          '${_tournament.aces.deckSize} Cards · '
          '${_tournament.aces == AceRule.none ? 'No aces · ' : ''}'
          'Knockout · ${_tournament.targetScore} Pts a match',
      scale: 1,
    ),
    const SizedBox(height: 18),
    Text(
      '${_tournament.players.length} of ${_tournament.maxPlayers} players',
      textAlign: TextAlign.center,
      style: TextStyle(
        color: context.spa.text,
        fontSize: 17,
        fontWeight: FontWeight.w800,
      ),
    ),
    const SizedBox(height: 4),
    Text(
      'Tap a player to choose them as your partner.',
      textAlign: TextAlign.center,
      style: TextStyle(color: context.spa.muted, fontSize: 12.5),
    ),
    const SizedBox(height: 11),
    for (var team = 0; team * 2 < _tournament.players.length; team += 1)
      _TeamRow(
        tournament: _tournament,
        team: team,
        onPartner: _isBusy
            ? null
            : (id) => _act(() => widget.server.chooseTournamentPartner(id)),
      ),
    _friendRow(),
  ];

  Widget _start() {
    final problem = _tournament.startProblem;
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 4, 14, 10),
      child: Column(
        children: [
          if (_tournament.isHost)
            FilledButton(
              onPressed: problem == null && !_isBusy
                  ? () => _act(widget.server.startTournament)
                  : null,
              style: matchButtonStyle(context),
              child: const Text('Start Tournament'),
            ),
          QuietNote(
            problem ??
                (_tournament.isHost
                    ? 'The first matches are drawn at random.'
                    : 'Waiting for the host to start.'),
          ),
        ],
      ),
    );
  }

  List<Widget> _bracket() => [
    _Progress(
      key: ValueKey(_tournament.standing),
      tournament: _tournament,
      onTable: _isBusy ? null : () => _act(widget.server.goToMyTable),
    ),
    for (final round in _tournament.rounds.reversed)
      _RoundCard(tournament: _tournament, round: round),
    _friendRow(),
  ];
}

class _TeamRow extends StatelessWidget {
  const _TeamRow({
    required this.tournament,
    required this.team,
    required this.onPartner,
  });

  final Tournament tournament;
  final int team;
  final ValueChanged<String>? onPartner;

  @override
  Widget build(BuildContext context) {
    final isMine = team == tournament.myTeam;
    final pair = [
      for (final player in tournament.players)
        if (player.teamId == team) player,
    ];
    return Container(
      margin: const EdgeInsets.only(bottom: 7),
      padding: const EdgeInsets.fromLTRB(11, 6, 7, 6),
      decoration: BoxDecoration(
        color: context.spa.card,
        borderRadius: BorderRadius.circular(13),
        border: Border.all(
          color: isMine ? context.spa.accent : context.spa.line,
        ),
      ),
      child: Row(
        children: [
          SizedBox(
            width: 52,
            child: Text(
              'Team ${team + 1}',
              style: TextStyle(
                color: context.spa.muted,
                fontSize: 11.5,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          for (final place in const [0, 1]) ...[
            if (place == 1) const SizedBox(width: 6),
            Expanded(
              child: place < pair.length
                  ? _place(context, pair[place], isMine)
                  : const _Place(name: 'Open place', status: 'Needs a partner'),
            ),
          ],
        ],
      ),
    );
  }

  Widget _place(BuildContext context, TournamentPlayer player, bool isMine) {
    final isMe = player.id == tournament.myPlayerId;
    final status = !player.connected
        ? 'Disconnected'
        : player.id == tournament.hostId
        ? 'Host'
        : isMe
        ? 'Ready'
        : isMine
        ? 'Your partner'
        : 'Tap to pair';
    return _Place(
      name: isMe ? 'You' : player.name,
      status: status,
      onTap: isMine || onPartner == null ? null : () => onPartner!(player.id),
      canPair: !isMine,
    );
  }
}

class _Place extends StatelessWidget {
  const _Place({
    required this.name,
    required this.status,
    this.onTap,
    this.canPair = false,
  });

  final String name;
  final String status;
  final VoidCallback? onTap;
  final bool canPair;

  @override
  Widget build(BuildContext context) => Material(
    color: context.spa.row,
    borderRadius: BorderRadius.circular(10),
    child: InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: Container(
        constraints: const BoxConstraints(minHeight: 48),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: canPair ? context.spa.accentLine : context.spa.line,
          ),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: context.spa.text,
                fontSize: 13,
                fontWeight: FontWeight.w800,
              ),
            ),
            Text(
              status,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: canPair ? context.spa.accent : context.spa.muted,
                fontSize: 11,
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

/// What this player should know or do now.
class _Progress extends StatefulWidget {
  const _Progress({required this.tournament, required this.onTable, super.key});

  final Tournament tournament;
  final VoidCallback? onTable;

  @override
  State<_Progress> createState() => _ProgressState();
}

class _ProgressState extends State<_Progress> {
  Timer? _confetti;

  bool get _isChampion => widget.tournament.standing == Standing.champion;

  @override
  void initState() {
    super.initState();
    if (!_isChampion) return;
    SpaFeedback.play(SpaSound.match);
    _confetti = Timer(const Duration(milliseconds: 100), () {
      final screen = MediaQuery.sizeOf(context);
      for (final share in const [0.15, 0.5, 0.85]) {
        context.burst(
          BurstKind.confetti,
          Offset(screen.width * share, screen.height * 0.9),
        );
      }
    });
  }

  @override
  void dispose() {
    _confetti?.cancel();
    super.dispose();
  }

  (String, String) get _words {
    final tournament = widget.tournament;
    final champion = tournament.championTeamId;
    if (champion != null) {
      return (
        _isChampion
            ? 'You are the champions!'
            : '${tournament.teamLabel(champion)} win the tournament',
        '${tournament.players.length} players, one winning pair',
      );
    }
    return switch (tournament.standing) {
      Standing.playing => (
        'Your match is on',
        'Your table is waiting for you.',
      ),
      Standing.out => (
        'You are out',
        'Follow the rest of the tournament here.',
      ),
      _ when tournament.nextRoundAt != null => (
        'You are through!',
        'Your next match opens by itself.',
      ),
      _ when tournament.rounds.lastOrNull?.byeTeamId == tournament.myTeam => (
        'You rest this round',
        'The number of teams is odd, so you go straight to the next one.',
      ),
      _ => ('You are through!', 'Waiting for the other matches to finish.'),
    };
  }

  @override
  Widget build(BuildContext context) {
    final (title, detail) = _words;
    return Semantics(
      liveRegion: true,
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: _isChampion ? context.spa.highlight : context.spa.panel,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: context.spa.accentLine),
        ),
        child: Column(
          children: [
            if (widget.tournament.championTeamId != null)
              Icon(
                Icons.emoji_events_rounded,
                size: 34,
                color: context.spa.accent,
              ),
            Text(
              title,
              textAlign: TextAlign.center,
              style: TextStyle(
                color: _isChampion ? context.spa.accent : context.spa.text,
                fontSize: _isChampion ? 22 : 18,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              detail,
              textAlign: TextAlign.center,
              style: TextStyle(color: context.spa.muted, fontSize: 13),
            ),
            if (widget.tournament.standing == Standing.playing) ...[
              const SizedBox(height: 12),
              FilledButton(
                onPressed: widget.onTable,
                style: matchButtonStyle(context),
                child: const Text('Go to your table'),
              ),
            ],
            Countdown(
              endsAt: widget.tournament.nextRoundAt,
              builder: (context, seconds) => seconds == null
                  ? const SizedBox.shrink()
                  : QuietNote('Next round in ${seconds}s'),
            ),
          ],
        ),
      ),
    );
  }
}

class _RoundCard extends StatelessWidget {
  const _RoundCard({required this.tournament, required this.round});

  final Tournament tournament;
  final TournamentRound round;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(2, 16, 2, 7),
        child: Text(
          round.name.toUpperCase(),
          style: TextStyle(
            color: context.spa.muted,
            fontSize: 11,
            fontWeight: FontWeight.w800,
            letterSpacing: 0.7,
          ),
        ),
      ),
      for (final match in round.matches)
        Container(
          margin: const EdgeInsets.only(bottom: 8),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 5),
          decoration: BoxDecoration(
            color: context.spa.card,
            borderRadius: BorderRadius.circular(13),
            border: Border.all(
              color: match.teamIds.contains(tournament.myTeam)
                  ? context.spa.accent
                  : context.spa.line,
            ),
          ),
          child: Column(
            children: [
              for (final (side, team) in match.teamIds.indexed)
                _side(context, match, team, match.scores[side]),
            ],
          ),
        ),
      if (round.byeTeamId case final team?)
        Padding(
          padding: const EdgeInsets.fromLTRB(2, 0, 2, 4),
          child: Text(
            '${tournament.teamLabel(team)} rest this round',
            style: TextStyle(color: context.spa.muted, fontSize: 12.5),
          ),
        ),
    ],
  );

  Widget _side(
    BuildContext context,
    TournamentMatch match,
    int team,
    int score,
  ) {
    final hasWon = match.winnerTeamId == team;
    final style = TextStyle(
      color: hasWon
          ? context.spa.accent
          : match.wasLostBy(team)
          ? context.spa.muted
          : context.spa.text,
      fontSize: 14,
      fontWeight: hasWon ? FontWeight.w800 : FontWeight.w500,
    );
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          Expanded(
            child: Text(
              tournament.teamLabel(team),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: style,
            ),
          ),
          Text('$score', style: style),
        ],
      ),
    );
  }
}
