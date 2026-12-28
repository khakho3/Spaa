import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../services/game_session.dart';
import '../theme/spa_theme.dart';
import '../widgets/room_close_confirmation.dart';

const _lobbyGreen = Color(0xFF063D31);
const _lobbyGold = Color(0xFFFFC21C);
const _lobbyMuted = Color(0xFFA9C9BC);
const _lobbyPanel = Color(0xFF073426);
const _lobbyInput = Color(0xFF05271F);
const _lobbyBorder = Color(0xFF1E624A);

class MatchRoomScreen extends StatefulWidget {
  const MatchRoomScreen({
    required this.gameServer,
    required this.initialState,
    super.key,
  });

  final GameSession gameServer;
  final Map<String, dynamic> initialState;

  @override
  State<MatchRoomScreen> createState() => _MatchRoomScreenState();
}

class _MatchRoomScreenState extends State<MatchRoomScreen> {
  late Map<String, dynamic> _state;
  late final StreamSubscription<Map<String, dynamic>> _subscription;
  late final StreamSubscription<String> _roomClosedSubscription;
  bool _sendingAction = false;
  bool _allowLobbyPop = false;
  double _cutCount = 17;
  List<Map<String, dynamic>> _sweepingTrick = const [];
  Timer? _sweepTimer;
  Timer? _shuffleTimer;
  Timer? _boardTicker;

  @override
  void initState() {
    super.initState();
    _state = widget.initialState;
    if (_state['phase'] == 'SHUFFLING') {
      _startShuffleTicker();
    }
    if (_state['scoringMode'] == 'TEAM_2V2') {
      _boardTicker = Timer.periodic(const Duration(seconds: 1), (_) {
        if (mounted) setState(() {});
      });
    }
    _subscription = widget.gameServer.states.listen((state) {
      if (!mounted) return;
      if (state['scoringMode'] == 'TEAM_2V2' && _boardTicker == null) {
        _boardTicker = Timer.periodic(const Duration(seconds: 1), (_) {
          if (mounted) setState(() {});
        });
      }
      if (_state['phase'] == 'TRICK_RESOLVING' &&
          state['phase'] != 'TRICK_RESOLVING') {
        final plays = (_state['currentTrick'] as List? ?? const [])
            .whereType<Map>()
            .map(Map<String, dynamic>.from)
            .toList();
        _sweepingTrick = plays;
        _sweepTimer?.cancel();
        _sweepTimer = Timer(const Duration(milliseconds: 360), () {
          if (mounted) setState(() => _sweepingTrick = const []);
        });
      }
      if (state['phase'] == 'SHUFFLING') {
        _startShuffleTicker();
      } else {
        _shuffleTimer?.cancel();
        _shuffleTimer = null;
      }
      setState(() => _state = state);
    });
    _roomClosedSubscription = widget.gameServer.roomClosures.listen((roomCode) {
      if (!mounted ||
          roomCode != _roomCode ||
          _phase != 'WAITING_FOR_PLAYERS') {
        return;
      }
      final navigator = Navigator.of(context);
      final messenger = ScaffoldMessenger.of(context);
      navigator.maybePop().then((_) {
        messenger.showSnackBar(
          const SnackBar(content: Text('The host closed this table.')),
        );
      });
    });
  }

  void _startShuffleTicker() {
    if (_shuffleTimer != null) return;
    _shuffleTimer = Timer.periodic(const Duration(milliseconds: 160), (_) {
      if (!mounted || _phase != 'SHUFFLING') {
        _shuffleTimer?.cancel();
        _shuffleTimer = null;
        return;
      }
      setState(() {});
    });
  }

  @override
  void dispose() {
    unawaited(_subscription.cancel());
    unawaited(_roomClosedSubscription.cancel());
    _sweepTimer?.cancel();
    _shuffleTimer?.cancel();
    _boardTicker?.cancel();
    unawaited(widget.gameServer.dispose());
    super.dispose();
  }

  String get _roomCode => _state['roomCode'] as String? ?? '';
  String get _phase => _state['phase'] as String? ?? 'WAITING_FOR_PLAYERS';
  String get _myPlayerId => _state['myPlayerId'] as String? ?? '';

  List<Map<String, dynamic>> get _players {
    final source = _state['players'];
    if (source is! List) return const [];
    return source.whereType<Map>().map(Map<String, dynamic>.from).toList();
  }

  Map<String, dynamic>? _asMap(dynamic value) =>
      value is Map ? Map<String, dynamic>.from(value) : null;

  List<Map<String, dynamic>> _asMapList(dynamic value) => value is List
      ? value.whereType<Map>().map(Map<String, dynamic>.from).toList()
      : const <Map<String, dynamic>>[];

  List<String> _asStringList(dynamic value) =>
      value is List ? value.whereType<String>().toList() : const <String>[];

  String _playerName(dynamic playerId) {
    for (final player in _players) {
      if (player['id'] == playerId) {
        return player['name'] as String? ?? 'Player';
      }
    }
    return 'Player';
  }

  int _secondsLeft(dynamic turnEndsAt) {
    final end = turnEndsAt is num ? turnEndsAt.toInt() : null;
    if (end == null) return 0;
    return ((end - DateTime.now().millisecondsSinceEpoch) / 1000)
        .ceil()
        .clamp(0, 15)
        .toInt();
  }

  Map<String, dynamic>? get _me {
    for (final player in _players) {
      if (player['id'] == _myPlayerId) return player;
    }
    return null;
  }

  bool get _isMyTurn =>
      _state['turnPlayerId'] == _myPlayerId && _state['turnReadyAt'] == null;
  bool get _isHost => _state['hostId'] == _myPlayerId;
  bool get _isMyCut => _state['cutterId'] == _myPlayerId;
  bool get _isMyShuffle => _state['shufflerId'] == _myPlayerId;
  bool get _canDealNextRound =>
      _state['roundWinnerId'] == _myPlayerId ||
      (_state['gameMode'] == 'AI' && _isHost);

  Future<void> _runAction(Future<void> Function() action) async {
    if (_sendingAction) return;
    setState(() => _sendingAction = true);
    try {
      await action();
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(error.toString())));
      }
    } finally {
      if (mounted) setState(() => _sendingAction = false);
    }
  }

  Future<void> _copyRoomCode() async {
    await Clipboard.setData(ClipboardData(text: _roomCode));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Room code copied. Send it to your friend.'),
      ),
    );
  }

  Future<void> _confirmLeaveRoom() async {
    if (_sendingAction) return;
    final isHost = _isHost;
    final shouldExit = await showRoomCloseConfirmation(
      context,
      title: isHost ? 'Close room?' : 'Leave table?',
      message: isHost
          ? 'Closing the room clears this table code and returns you to setup.'
          : 'Leaving removes you from this seat and returns you to the join page.',
    );
    if (shouldExit != true || !mounted) return;

    setState(() => _sendingAction = true);
    try {
      if (isHost) {
        await widget.gameServer.closeRoom();
      } else {
        await widget.gameServer.leaveRoom();
      }
      if (mounted) {
        setState(() => _allowLobbyPop = true);
        Navigator.of(context).pop();
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(error.toString())));
      }
    } finally {
      if (mounted) setState(() => _sendingAction = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return PopScope<void>(
      canPop: _phase != 'WAITING_FOR_PLAYERS' || _allowLobbyPop,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && _phase == 'WAITING_FOR_PLAYERS') {
          unawaited(_confirmLeaveRoom());
        }
      },
      child: Scaffold(
        backgroundColor: _phase == 'WAITING_FOR_PLAYERS'
            ? _lobbyGreen
            : _state['localGame'] == true
            ? SpaColors.deepForest
            : null,
        appBar: _state['localGame'] == true
            ? null
            : AppBar(
                backgroundColor: _phase == 'WAITING_FOR_PLAYERS'
                    ? _lobbyGreen
                    : null,
                toolbarHeight: 44,
                automaticallyImplyLeading: _phase != 'WAITING_FOR_PLAYERS',
                leading: _phase == 'WAITING_FOR_PLAYERS'
                    ? IconButton(
                        padding: EdgeInsets.zero,
                        onPressed: _confirmLeaveRoom,
                        icon: Container(
                          width: 34,
                          height: 34,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            border: Border.all(color: const Color(0xFF3C705B)),
                          ),
                          child: const Icon(
                            Icons.arrow_back_rounded,
                            color: _lobbyGold,
                            size: 18,
                          ),
                        ),
                      )
                    : null,
                centerTitle: _phase == 'WAITING_FOR_PLAYERS',
                title: Text(
                  _phase == 'WAITING_FOR_PLAYERS'
                      ? 'Table Lobby'
                      : 'Spa · $_roomCode',
                  style: _phase == 'WAITING_FOR_PLAYERS'
                      ? const TextStyle(
                          color: Colors.white,
                          fontSize: 17,
                          fontWeight: FontWeight.w800,
                          letterSpacing: -0.25,
                        )
                      : null,
                ),
                actions: _phase == 'WAITING_FOR_PLAYERS'
                    ? const []
                    : [
                        IconButton(
                          onPressed: _copyRoomCode,
                          tooltip: 'Copy room code',
                          icon: const Icon(Icons.copy_rounded),
                        ),
                      ],
              ),
        body: SafeArea(
          child: _phase == 'WAITING_FOR_PLAYERS'
              ? _buildLobby()
              : _phase == 'SHUFFLING'
              ? _buildShuffling()
              : _phase == 'CUT_DECK'
              ? _buildDeckCut()
              : _phase == 'CUTTING_DECK'
              ? _buildCuttingDeck()
              : _phase == 'REASSEMBLE_DECK'
              ? _buildDeckReassembly()
              : _phase == 'REASSEMBLING_DECK'
              ? _buildReassemblingDeck()
              : _phase == 'DEALING_CARDS'
              ? _buildDealingCards()
              : _state['scoringMode'] == 'TEAM_2V2' && _state['boards'] is Map
              ? _buildDualBoardGame()
              : _buildGame(),
        ),
      ),
    );
  }

  Widget _buildLobby() {
    final players = _players;
    final maxPlayers = _state['maxPlayers'] as int? ?? 2;
    final scoringMode = _state['scoringMode'] as String? ?? 'INDIVIDUAL';
    final connectedCount = players
        .where((player) => player['connected'] == true)
        .length;
    final allConnected =
        players.length == maxPlayers && connectedCount == maxPlayers;
    final isHost = _isHost;
    final includeAce = _state['includeAceOfSpades'] == true;
    final targetScore = _state['targetScore'] as int? ?? 10;
    final timerSeconds = _state['turnTimerSeconds'] as int? ?? 12;
    final format = maxPlayers == 2
        ? '1v1'
        : maxPlayers == 3
        ? '1v2'
        : scoringMode == 'TEAM_2V2'
        ? '2v2'
        : '1v3';
    final canStart = isHost && allConnected && !_sendingAction;

    return LayoutBuilder(
      builder: (context, viewport) {
        final scale = (viewport.maxWidth / 390).clamp(0.88, 1.15).toDouble();
        return Column(
          children: [
            Expanded(
              child: SingleChildScrollView(
                padding: EdgeInsets.fromLTRB(
                  14 * scale,
                  8 * scale,
                  14 * scale,
                  14 * scale,
                ),
                child: Column(
                  children: [
                    InkWell(
                      onTap: _copyRoomCode,
                      borderRadius: BorderRadius.circular(18 * scale),
                      child: Container(
                        width: double.infinity,
                        padding: EdgeInsets.fromLTRB(
                          13 * scale,
                          12 * scale,
                          13 * scale,
                          11 * scale,
                        ),
                        decoration: BoxDecoration(
                          color: _lobbyPanel.withValues(alpha: 0.88),
                          borderRadius: BorderRadius.circular(18 * scale),
                          border: Border.all(
                            color: _lobbyGold.withValues(alpha: 0.46),
                          ),
                        ),
                        child: Column(
                          children: [
                            Text(
                              'TABLE CODE',
                              style: TextStyle(
                                color: _lobbyGold,
                                fontSize: 9.5 * scale,
                                fontWeight: FontWeight.w900,
                                letterSpacing: 1.1,
                              ),
                            ),
                            SizedBox(height: 7 * scale),
                            Container(
                              width: double.infinity,
                              padding: EdgeInsets.symmetric(
                                horizontal: 8 * scale,
                                vertical: 7 * scale,
                              ),
                              decoration: BoxDecoration(
                                color: _lobbyInput,
                                borderRadius: BorderRadius.circular(11 * scale),
                                border: Border.all(
                                  color: _lobbyBorder.withValues(alpha: 0.45),
                                ),
                              ),
                              child: Text(
                                _roomCode.split('').join(' '),
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  color: _lobbyGold,
                                  fontSize: 31 * scale,
                                  fontWeight: FontWeight.w900,
                                  letterSpacing: 5 * scale,
                                ),
                              ),
                            ),
                            SizedBox(height: 7 * scale),
                            SizedBox(
                              width: double.infinity,
                              height: 38 * scale,
                              child: FilledButton(
                                onPressed: _copyRoomCode,
                                style: FilledButton.styleFrom(
                                  backgroundColor: _lobbyGold,
                                  foregroundColor: _lobbyInput,
                                  padding: EdgeInsets.zero,
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(
                                      10 * scale,
                                    ),
                                  ),
                                ),
                                child: Text(
                                  'Copy code',
                                  style: TextStyle(
                                    fontSize: 12 * scale,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ),
                            ),
                            SizedBox(height: 7 * scale),
                            Text(
                              '${includeAce ? 36 : 35} Cards · $format · $targetScore Pts',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                color: _lobbyMuted,
                                fontSize: 9.5 * scale,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    if (maxPlayers == 4) ...[
                      SizedBox(height: 12 * scale),
                      SegmentedButton<String>(
                        showSelectedIcon: false,
                        segments: const [
                          ButtonSegment(
                            value: 'INDIVIDUAL',
                            label: Text('1v3 Solo'),
                          ),
                          ButtonSegment(
                            value: 'TEAM_2V2',
                            label: Text('2v2 Teams'),
                          ),
                        ],
                        selected: {scoringMode},
                        onSelectionChanged: !isHost || _sendingAction
                            ? null
                            : (selection) => _runAction(
                                () => widget.gameServer.setScoringMode(
                                  selection.first,
                                ),
                              ),
                      ),
                    ],
                    SizedBox(height: maxPlayers == 4 ? 30 * scale : 96 * scale),
                    Text(
                      allConnected
                          ? 'Everyone is connected'
                          : 'Waiting for participants',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 14 * scale,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    SizedBox(height: 4 * scale),
                    Text(
                      '$connectedCount/$maxPlayers connected',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: _lobbyMuted,
                        fontSize: 9.5 * scale,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    SizedBox(height: 12 * scale),
                    for (
                      var firstSeat = 0;
                      firstSeat < maxPlayers;
                      firstSeat += 2
                    ) ...[
                      Row(
                        children: [
                          Expanded(child: _lobbySeat(firstSeat)),
                          if (firstSeat + 1 < maxPlayers) ...[
                            SizedBox(width: 7 * scale),
                            Expanded(child: _lobbySeat(firstSeat + 1)),
                          ] else
                            const Spacer(),
                        ],
                      ),
                      if (firstSeat + 2 < maxPlayers)
                        SizedBox(height: 7 * scale),
                    ],
                  ],
                ),
              ),
            ),
            Padding(
              padding: EdgeInsets.fromLTRB(
                14 * scale,
                5 * scale,
                14 * scale,
                5 * scale,
              ),
              child: SizedBox(
                width: double.infinity,
                height: 48 * scale,
                child: FilledButton.icon(
                  onPressed: canStart
                      ? () => _runAction(widget.gameServer.startRoom)
                      : null,
                  style: FilledButton.styleFrom(
                    backgroundColor: _lobbyGold,
                    foregroundColor: _lobbyGreen,
                    disabledBackgroundColor: _lobbyGold.withValues(alpha: 0.45),
                    disabledForegroundColor: _lobbyGreen.withValues(
                      alpha: 0.72,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(13 * scale),
                    ),
                  ),
                  icon: _sendingAction
                      ? SizedBox(
                          width: 16 * scale,
                          height: 16 * scale,
                          child: const CircularProgressIndicator(
                            strokeWidth: 2,
                            color: _lobbyGreen,
                          ),
                        )
                      : Icon(Icons.play_arrow_rounded, size: 19 * scale),
                  label: Text(
                    _sendingAction ? 'Starting match...' : 'Start Match',
                    style: TextStyle(
                      fontSize: 12 * scale,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                ),
              ),
            ),
            Padding(
              padding: EdgeInsets.fromLTRB(
                16 * scale,
                2 * scale,
                16 * scale,
                9 * scale,
              ),
              child: Text(
                isHost
                    ? allConnected
                          ? 'All seats are ready. You can start the match.'
                          : 'Share the code above. Waiting for more players.'
                    : 'Waiting for the host to start the match.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: _lobbyMuted,
                  fontSize: 9.5 * scale,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _lobbySeat(int seatIndex) {
    Map<String, dynamic>? player;
    for (final candidate in _players) {
      if (candidate['seatIndex'] == seatIndex) {
        player = candidate;
        break;
      }
    }
    if (player != null) {
      if ((_state['maxPlayers'] as int? ?? 2) == 4) {
        return _TableLobbySeat(
          player: player,
          isMe: player['id'] == _myPlayerId,
          isHost: player['id'] == _state['hostId'],
        );
      }
      return _PlayerSeat(player: player, isMe: player['id'] == _myPlayerId);
    }
    return _WaitingSeat(
      onTap: _sendingAction
          ? null
          : () => _runAction(() => widget.gameServer.chooseSeat(seatIndex)),
    );
  }

  Widget _buildShuffling() {
    final secondsLeft = _shuffleSecondsLeft;
    final progress = (10 - secondsLeft).clamp(0, 10) / 10;
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 24, 24, 30),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Shuffling the deck',
            style: Theme.of(context).textTheme.headlineMedium,
          ),
          const SizedBox(height: 8),
          Text(
            '${_playerNameFor(_state['shufflerId'])} is shuffling. The next player will cut or tap the deck.',
            style: Theme.of(context).textTheme.bodyMedium,
          ),
          const SizedBox(height: 12),
          Text('10-second shuffle', style: _eyebrow),
          Expanded(child: Center(child: _ShuffleDeckAnimation())),
          Center(
            child: Text(
              '${secondsLeft}s',
              style: const TextStyle(
                color: SpaColors.gold,
                fontSize: 34,
                fontWeight: FontWeight.w900,
              ),
            ),
          ),
          const SizedBox(height: 12),
          ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: LinearProgressIndicator(
              value: progress,
              minHeight: 6,
              backgroundColor: SpaColors.raisedSurface,
              color: SpaColors.gold,
            ),
          ),
          const SizedBox(height: 10),
          Text(
            'The shuffle is visible to everyone at the table. Cutting opens when the timer ends.',
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodyMedium,
          ),
        ],
      ),
    );
  }

  int get _shuffleSecondsLeft {
    final endsAt = _state['shuffleEndsAt'];
    if (endsAt is! int) return 10;
    final remaining = endsAt - DateTime.now().millisecondsSinceEpoch;
    if (remaining <= 0) return 0;
    return ((remaining + 999) ~/ 1000).clamp(0, 10);
  }

  String _playerNameFor(Object? playerId) {
    for (final player in _players) {
      if (player['id'] == playerId) {
        return player['name'] as String? ?? 'Player';
      }
    }
    return 'Player';
  }

  Widget _buildCuttingDeck() {
    final cutCount = _state['cutCount'] as int?;
    final cutterName = _playerNameFor(_state['cutterId']);
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 24, 24, 30),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            cutCount == null ? 'Tap on top' : 'Lifting the top packet',
            style: Theme.of(context).textTheme.headlineMedium,
          ),
          const SizedBox(height: 8),
          Text(
            cutCount == null
                ? '$cutterName tapped the deck. The dealer will begin the deal.'
                : '$cutterName lifted $cutCount cards from the top. Watch the packet separate.',
            style: Theme.of(context).textTheme.bodyMedium,
          ),
          Expanded(
            child: Center(child: _DeckCutAnimation(cutCount: cutCount)),
          ),
          const Text('DECK CUT', textAlign: TextAlign.center, style: _eyebrow),
        ],
      ),
    );
  }

  Widget _buildReassemblingDeck() {
    final cutCount = _state['cutCount'] as int? ?? 1;
    final shufflerName = _playerNameFor(_state['shufflerId']);
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 24, 24, 30),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Putting the packets together',
            style: Theme.of(context).textTheme.headlineMedium,
          ),
          const SizedBox(height: 8),
          Text(
            '$shufflerName placed the remaining packet on top of the lifted $cutCount-card packet.',
            style: Theme.of(context).textTheme.bodyMedium,
          ),
          Expanded(
            child: Center(child: _DeckReassemblyAnimation(cutCount: cutCount)),
          ),
          const Text(
            'REMAINING PACKET ON TOP · NOW DEALING',
            textAlign: TextAlign.center,
            style: _eyebrow,
          ),
        ],
      ),
    );
  }

  Widget _buildDealingCards() {
    final dealIndex = _state['dealIndex'] as int? ?? 0;
    final dealTotal = _state['dealTotal'] as int? ?? 0;
    final sequence = _state['dealSequenceNumber'] as int? ?? 0;
    final batchSize = _state['lastDealtBatchSize'] as int? ?? 0;
    final recipientId = _state['lastDealtPlayerId'] as String?;
    final progress = dealTotal == 0
        ? 0.0
        : (dealIndex / dealTotal).clamp(0.0, 1.0);
    final hand =
        (_me?['hand'] as List?)
            ?.whereType<Map>()
            .map(Map<String, dynamic>.from)
            .toList() ??
        const <Map<String, dynamic>>[];
    final playerCount = _players.length;
    final mySeat = _me?['seatIndex'] as int? ?? 0;
    final cardsDealt = _players.fold<int>(
      0,
      (total, player) => total + (player['cardCount'] as int? ?? 0),
    );
    final deckRemaining = (35 - cardsDealt).clamp(0, 35).toInt();
    final recipients = _players.where((player) => player['id'] == recipientId);
    final recipientSeat = recipients.isEmpty
        ? mySeat
        : recipients.first['seatIndex'] as int? ?? mySeat;
    final recipientRelative = playerCount == 0
        ? 0
        : (recipientSeat - mySeat + playerCount) % playerCount;
    final passLabel = batchSize == 3
        ? 'FIRST PASS · 3 CARDS TO EACH PLAYER'
        : batchSize == 2
        ? 'SECOND PASS · 2 CARDS TO EACH PLAYER'
        : 'DEAL STARTING';

    return Padding(
      padding: const EdgeInsets.fromLTRB(18, 14, 18, 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Dealing the cards',
            style: Theme.of(context).textTheme.headlineMedium,
          ),
          const SizedBox(height: 5),
          Text(passLabel, style: _eyebrow),
          const SizedBox(height: 9),
          ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: LinearProgressIndicator(
              value: progress,
              minHeight: 5,
              backgroundColor: SpaColors.raisedSurface,
              color: SpaColors.gold,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            '$dealIndex of $dealTotal packets dealt',
            style: Theme.of(context).textTheme.bodySmall,
          ),
          Expanded(
            child: Container(
              margin: const EdgeInsets.only(top: 10, bottom: 4),
              clipBehavior: Clip.hardEdge,
              decoration: BoxDecoration(
                color: SpaColors.forest.withValues(alpha: 0.42),
                borderRadius: BorderRadius.circular(26),
                border: Border.all(
                  color: SpaColors.leaf.withValues(alpha: 0.2),
                ),
              ),
              child: Stack(
                fit: StackFit.expand,
                clipBehavior: Clip.hardEdge,
                children: [
                  if (playerCount > 0)
                    for (final player in _players)
                      Align(
                        alignment: _seatAlignment(
                          playerCount,
                          ((player['seatIndex'] as int? ?? 0) -
                                  mySeat +
                                  playerCount) %
                              playerCount,
                        ),
                        child: _DealTableSeat(
                          player: player,
                          compass: _compassForSeat(
                            ((player['seatIndex'] as int? ?? 0) -
                                    mySeat +
                                    playerCount) %
                                playerCount,
                            playerCount,
                          ),
                          isYou: player['id'] == _myPlayerId,
                          isRecipient: player['id'] == recipientId,
                          hand: player['id'] == _myPlayerId ? hand : const [],
                        ),
                      ),
                  Align(
                    alignment: Alignment.center,
                    child: _DeckPacket(
                      label: 'DECK',
                      count: deckRemaining,
                      highlighted: true,
                    ),
                  ),
                  if (sequence > 0 && recipientId != null)
                    _DealFlight(
                      key: ValueKey(sequence),
                      recipientAlignment: _seatAlignment(
                        playerCount,
                        recipientRelative,
                      ),
                      batchSize: batchSize,
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 5),
          Text(
            'Cards travel from the center deck to each player around the same table.',
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ],
      ),
    );
  }

  String _compassForSeat(int relativeSeat, int playerCount) {
    if (relativeSeat == 0) return 'SOUTH';
    if (playerCount == 2) return 'NORTH';
    if (playerCount == 3) return relativeSeat == 1 ? 'WEST' : 'EAST';
    return switch (relativeSeat) {
      1 => 'EAST',
      2 => 'NORTH',
      _ => 'WEST',
    };
  }

  Widget _buildDeckCut() {
    final shuffler = _players.where(
      (player) => player['id'] == _state['shufflerId'],
    );
    final cutter = _players.where(
      (player) => player['id'] == _state['cutterId'],
    );
    final shufflerName = shuffler.isEmpty
        ? 'The shuffler'
        : shuffler.first['name'] as String? ?? 'The shuffler';
    final cutterName = cutter.isEmpty
        ? 'the next player'
        : cutter.first['name'] as String? ?? 'the next player';

    return ListView(
      padding: const EdgeInsets.fromLTRB(22, 16, 22, 28),
      children: [
        Text('Cut the deck', style: Theme.of(context).textTheme.headlineMedium),
        const SizedBox(height: 8),
        Text(
          _isMyCut
              ? '$shufflerName shuffled. Tap the deck to leave it as it is, or lift a packet from the top to cut it.'
              : 'Waiting for $cutterName to tap or cut the deck.',
          style: Theme.of(context).textTheme.bodyMedium,
        ),
        if ((_state['redealCount'] as int? ?? 0) > 0) ...[
          const SizedBox(height: 10),
          const Text(
            'An invalid hand was dealt. The whole table is being redealt.',
            style: TextStyle(color: SpaColors.gold, fontSize: 12),
          ),
        ],
        const SizedBox(height: 24),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 24),
          decoration: BoxDecoration(
            color: SpaColors.forest.withValues(alpha: 0.44),
            borderRadius: BorderRadius.circular(23),
            border: Border.all(color: SpaColors.leaf.withValues(alpha: 0.18)),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              _DeckPacket(label: 'SHUFFLED DECK', count: 35, highlighted: true),
              if (_isMyCut) ...[
                const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 15),
                  child: Icon(
                    Icons.arrow_forward_rounded,
                    color: SpaColors.gold,
                  ),
                ),
                _DeckPacket(
                  label: _cutCount.round() == 0 ? 'NO CUT' : 'TOP PACKET',
                  count: _cutCount.round(),
                  highlighted: false,
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 24),
        if (_isMyCut) ...[
          Text(
            'CARDS TO LIFT FROM THE TOP  ·  ${_cutCount.round()}',
            style: _eyebrow,
          ),
          Slider(
            min: 1,
            max: 34,
            divisions: 33,
            value: _cutCount,
            label: '${_cutCount.round()} cards',
            onChanged: _sendingAction
                ? null
                : (value) => setState(() => _cutCount = value),
          ),
          Text(
            'After you lift this packet to the side, the shuffler will place the remaining cards on top of it.',
            style: Theme.of(context).textTheme.bodyMedium,
          ),
          const SizedBox(height: 22),
          OutlinedButton.icon(
            onPressed: _sendingAction
                ? null
                : () => _runAction(() => widget.gameServer.cutDeck(null)),
            icon: const Icon(Icons.pan_tool_alt_rounded),
            label: const Text('Tap deck · no cut'),
          ),
          const SizedBox(height: 10),
          FilledButton.icon(
            onPressed: _sendingAction
                ? null
                : () => _runAction(
                    () => widget.gameServer.cutDeck(_cutCount.round()),
                  ),
            icon: const Icon(Icons.content_cut_rounded),
            label: Text('Lift ${_cutCount.round()} cards from the top'),
          ),
        ] else ...[
          const SizedBox(height: 14),
          const Center(
            child: SizedBox(
              width: 26,
              height: 26,
              child: CircularProgressIndicator(strokeWidth: 2.5),
            ),
          ),
          const SizedBox(height: 10),
          Center(
            child: Text(
              'The next player can tap or cut the deck.',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodyMedium,
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildDeckReassembly() {
    final cutCount = _state['cutCount'] as int? ?? 1;
    final remainingCount = 35 - cutCount;
    final shuffler = _players.where(
      (player) => player['id'] == _state['shufflerId'],
    );
    final shufflerName = shuffler.isEmpty
        ? 'The shuffler'
        : shuffler.first['name'] as String? ?? 'The shuffler';

    return ListView(
      padding: const EdgeInsets.fromLTRB(22, 16, 22, 28),
      children: [
        Text(
          'Put the deck back together',
          style: Theme.of(context).textTheme.headlineMedium,
        ),
        const SizedBox(height: 8),
        Text(
          _isMyShuffle
              ? 'The next player lifted $cutCount cards from the top. Place the remaining packet on top of those cards, then deal.'
              : 'Waiting for $shufflerName to place the remaining packet on top.',
          style: Theme.of(context).textTheme.bodyMedium,
        ),
        const SizedBox(height: 28),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
          decoration: BoxDecoration(
            color: SpaColors.forest.withValues(alpha: 0.44),
            borderRadius: BorderRadius.circular(23),
            border: Border.all(color: SpaColors.leaf.withValues(alpha: 0.18)),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (_isMyShuffle)
                Draggable<bool>(
                  data: true,
                  feedback: Material(
                    color: Colors.transparent,
                    child: _DeckPacket(
                      label: 'REMAINING PACKET',
                      count: remainingCount,
                      highlighted: true,
                    ),
                  ),
                  childWhenDragging: Opacity(
                    opacity: 0.28,
                    child: _DeckPacket(
                      label: 'REMAINING PACKET',
                      count: remainingCount,
                      highlighted: true,
                    ),
                  ),
                  child: _DeckPacket(
                    label: 'DRAG THIS PACKET',
                    count: remainingCount,
                    highlighted: true,
                  ),
                )
              else
                _DeckPacket(
                  label: 'REMAINING PACKET',
                  count: remainingCount,
                  highlighted: true,
                ),
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: 12),
                child: Icon(Icons.arrow_forward_rounded, color: SpaColors.gold),
              ),
              _isMyShuffle
                  ? DragTarget<bool>(
                      onWillAcceptWithDetails: (_) => !_sendingAction,
                      onAcceptWithDetails: (_) =>
                          _runAction(widget.gameServer.reassembleDeck),
                      builder: (context, candidates, rejected) => Container(
                        padding: const EdgeInsets.all(4),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(13),
                          border: Border.all(
                            color: candidates.isNotEmpty
                                ? SpaColors.gold
                                : Colors.transparent,
                            width: 2,
                          ),
                        ),
                        child: _DeckPacket(
                          label: 'DROP ON THIS PACKET',
                          count: cutCount,
                          highlighted: false,
                        ),
                      ),
                    )
                  : _DeckPacket(
                      label: 'LIFTED PACKET',
                      count: cutCount,
                      highlighted: false,
                    ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        const Center(
          child: Icon(Icons.layers_rounded, color: SpaColors.gold, size: 25),
        ),
        Center(
          child: Text(
            _isMyShuffle
                ? 'DRAG THE REMAINING PACKET ON TOP'
                : 'REMAINING PACKET GOES ON TOP',
            style: TextStyle(
              color: SpaColors.muted,
              fontSize: 10,
              fontWeight: FontWeight.w800,
              letterSpacing: 0.8,
            ),
          ),
        ),
        const SizedBox(height: 28),
        if (_isMyShuffle)
          FilledButton.icon(
            onPressed: _sendingAction
                ? null
                : () => _runAction(widget.gameServer.reassembleDeck),
            icon: const Icon(Icons.layers_rounded),
            label: const Text('Place remaining packet on top'),
          )
        else
          Center(
            child: Text(
              'The shuffler will deal 3 cards to each player, then 2 more.',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodyMedium,
            ),
          ),
      ],
    );
  }

  Widget _buildDualBoardGame() {
    final screenWidth = MediaQuery.sizeOf(context).width;
    final widthScale = (screenWidth / 360).clamp(0.9, 1.18).toDouble();
    final handCardWidth = (screenWidth * 0.2).clamp(64.0, 76.0).toDouble();
    final playedCardWidth = (screenWidth * 0.18).clamp(58.0, 70.0).toDouble();
    final rawBoards = _state['boards'];
    if (rawBoards is! Map) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const CircularProgressIndicator(color: SpaColors.gold),
              const SizedBox(height: 16),
              Text(
                'Setting up both tables…',
                style: Theme.of(context).textTheme.bodyMedium,
              ),
            ],
          ),
        ),
      );
    }
    final boards = Map<String, dynamic>.from(rawBoards);
    final board1 = _asMap(boards['BOARD_1']);
    final board2 = _asMap(boards['BOARD_2']);
    if (board1 == null || board2 == null) {
      return const Center(child: Text('The tables are not ready yet.'));
    }
    if (_phase == 'ROUND_OVER' || _phase == 'MATCH_OVER') {
      return _buildDualBoardSummary(board1, board2);
    }

    final myBoard = [board1, board2].firstWhere(
      (board) => _asStringList(board['playerIds']).contains(_myPlayerId),
      orElse: () => board1,
    );
    final otherBoard = identical(myBoard, board1) ? board2 : board1;
    final localWaiting = myBoard['phase'] == 'WAITING_FOR_OTHER_BOARD';
    final spectating =
        localWaiting && otherBoard['phase'] != 'WAITING_FOR_OTHER_BOARD';
    final displayedBoard = spectating ? otherBoard : myBoard;
    final displayedPlayers = _asStringList(displayedBoard['playerIds']);
    final bottomPlayerId = spectating
        ? (displayedPlayers.isEmpty ? '' : displayedPlayers.first)
        : _myPlayerId;
    final topPlayerId = displayedPlayers.firstWhere(
      (playerId) => playerId != bottomPlayerId,
      orElse: () => '',
    );
    final trick = _asMapList(displayedBoard['currentTrick']);
    final results = _asMapList(displayedBoard['roundTricks']);
    final latestResult = results.isEmpty ? null : results.last;
    final resolving = displayedBoard['phase'] == 'TRICK_RESOLVING';
    final myTurn =
        !spectating &&
        myBoard['phase'] == 'TRICK_PLAY' &&
        myBoard['currentTurnPlayerId'] == _myPlayerId &&
        myBoard['turnReadyAt'] == null;
    final hand = _asMapList(_me?['hand']);
    final secondsLeft = _secondsLeft(displayedBoard['turnEndsAt']);
    final trickNumber = displayedBoard['trickNumber'] as int? ?? 1;
    final partnerTrick = otherBoard['trickNumber'] as int? ?? 1;
    final partnerDone = otherBoard['phase'] == 'WAITING_FOR_OTHER_BOARD';
    final roundNumber = _state['roundNumber'] ?? 1;

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 22),
      children: [
        Row(
          children: [
            Expanded(
              child: Text('ROUND $roundNumber · TEAM 2v2', style: _eyebrow),
            ),
            _TargetBadge(score: _state['targetScore'] ?? 10),
          ],
        ),
        const SizedBox(height: 12),
        _buildScoreBoard(),
        const SizedBox(height: 10),
        _DualBoardStatusPill(
          title: localWaiting
              ? partnerDone
                    ? 'Both tables finished'
                    : 'Your table finished · Watching partner’s table'
              : 'Partner’s table',
          detail: partnerDone
              ? 'Complete'
              : 'Trick $partnerTrick/5 · ${otherBoard['phase'] == 'TRICK_RESOLVING' ? 'Showing result' : 'In progress'}',
          complete: partnerDone,
        ),
        const SizedBox(height: 12),
        if (spectating)
          Container(
            margin: const EdgeInsets.only(bottom: 10),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
            decoration: BoxDecoration(
              color: SpaColors.gold.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: SpaColors.gold.withValues(alpha: 0.4)),
            ),
            child: const Text(
              'Your table finished! Watching the other table. Your unplayed cards are hidden.',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: SpaColors.gold,
                fontSize: 12,
                fontWeight: FontWeight.w700,
              ),
            ),
          )
        else if (localWaiting)
          Container(
            margin: const EdgeInsets.only(bottom: 10),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
            decoration: BoxDecoration(
              color: SpaColors.surface,
              borderRadius: BorderRadius.circular(14),
            ),
            child: const Text(
              'Waiting for the other table to finish…',
              textAlign: TextAlign.center,
              style: TextStyle(color: SpaColors.muted, fontSize: 12),
            ),
          ),
        _buildDualTable(
          board: displayedBoard,
          topPlayerId: topPlayerId,
          bottomPlayerId: bottomPlayerId,
          trick: trick,
          latestResult: latestResult,
          resolving: resolving,
          trickNumber: trickNumber,
          secondsLeft: spectating || localWaiting ? null : secondsLeft,
          results: results,
          cardWidth: playedCardWidth,
        ),
        const SizedBox(height: 16),
        if (!spectating && !localWaiting) ...[
          Text(
            'YOUR HAND',
            style: _eyebrow.copyWith(fontSize: 11 * widthScale),
          ),
          const SizedBox(height: 8),
          SizedBox(
            height: handCardWidth * 1.48 + 8,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: hand.length,
              separatorBuilder: (_, _) => SizedBox(width: 8 * widthScale),
              itemBuilder: (context, index) {
                final card = hand[index];
                return _CardFace(
                  card: card,
                  width: handCardWidth,
                  enabled: myTurn && !_sendingAction,
                  onTap: () => _runAction(
                    () => widget.gameServer.playCard(
                      card['id'] as String,
                      boardId: myBoard['boardId'] as String,
                    ),
                  ),
                );
              },
            ),
          ),
          const SizedBox(height: 8),
          Text(
            myBoard['phase'] == 'TRICK_RESOLVING'
                ? 'Trick $trickNumber is being shown…'
                : myBoard['turnReadyAt'] != null
                ? 'Card flying to the middle · next play in 2 seconds'
                : myTurn
                ? 'Your turn · $secondsLeft seconds left'
                : '${_playerName(myBoard['currentTurnPlayerId'])} is choosing a card',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: SpaColors.muted,
              fontSize: 12 * widthScale,
              fontWeight: FontWeight.w600,
            ),
          ),
        ] else if (spectating) ...[
          const SizedBox(height: 10),
          const Center(
            child: Text(
              'Live spectator view · hands stay private',
              style: TextStyle(color: SpaColors.muted, fontSize: 11),
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildDualTable({
    required Map<String, dynamic> board,
    required String topPlayerId,
    required String bottomPlayerId,
    required List<Map<String, dynamic>> trick,
    required Map<String, dynamic>? latestResult,
    required bool resolving,
    required int trickNumber,
    required int? secondsLeft,
    required List<Map<String, dynamic>> results,
    required double cardWidth,
  }) {
    final topName = _playerName(topPlayerId);
    final bottomName = _playerName(bottomPlayerId);
    final winnerId = latestResult?['winnerId'];
    return Container(
      height: 352,
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 14),
      decoration: BoxDecoration(
        color: SpaColors.forest.withValues(alpha: 0.55),
        borderRadius: BorderRadius.circular(25),
        border: Border.all(color: SpaColors.leaf.withValues(alpha: 0.2)),
      ),
      child: Column(
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  '${board['boardId'] == 'BOARD_1' ? 'TABLE 1' : 'TABLE 2'}  ·  TRICK $trickNumber/5',
                  style: _eyebrow,
                ),
              ),
              if (secondsLeft != null && board['phase'] == 'TRICK_PLAY')
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 9,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: SpaColors.raisedSurface,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    '${secondsLeft}s',
                    style: const TextStyle(
                      color: SpaColors.gold,
                      fontSize: 11,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              TextButton.icon(
                onPressed: () => _showPlayedHistory(results),
                style: TextButton.styleFrom(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 7,
                    vertical: 4,
                  ),
                  minimumSize: Size.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                icon: const Icon(Icons.history_rounded, size: 15),
                label: Text(
                  'CARDS ${results.length}/5',
                  style: const TextStyle(
                    fontSize: 9,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ],
          ),
          if (results.isNotEmpty)
            SizedBox(height: 43, child: _buildCompletedTrickPiles(results)),
          Expanded(
            child: Stack(
              children: [
                Align(
                  alignment: Alignment.topCenter,
                  child: _BoardPlayerLabel(
                    name: topName,
                    active:
                        board['currentTurnPlayerId'] == topPlayerId &&
                        board['phase'] == 'TRICK_PLAY' &&
                        board['turnReadyAt'] == null,
                  ),
                ),
                Align(
                  alignment: Alignment.bottomCenter,
                  child: _BoardPlayerLabel(
                    name: bottomName,
                    active:
                        board['currentTurnPlayerId'] == bottomPlayerId &&
                        board['phase'] == 'TRICK_PLAY' &&
                        board['turnReadyAt'] == null,
                    isLocal: bottomPlayerId == _myPlayerId,
                  ),
                ),
                for (final play in trick)
                  Builder(
                    builder: (context) {
                      final card = Map<String, dynamic>.from(
                        play['card'] as Map,
                      );
                      final playIndex = trick.indexOf(play);
                      final destination = Alignment(
                        (playIndex - 0.5) * 0.25,
                        0,
                      );
                      return Positioned.fill(
                        child: TweenAnimationBuilder<Alignment>(
                          key: ValueKey('${play['playerId']}_${card['id']}'),
                          tween: Tween<Alignment>(
                            begin: play['playerId'] == bottomPlayerId
                                ? const Alignment(0, 0.62)
                                : const Alignment(0, -0.62),
                            end: destination,
                          ),
                          duration: const Duration(seconds: 2),
                          curve: Curves.easeOutCubic,
                          builder: (context, alignment, child) =>
                              Align(alignment: alignment, child: child),
                          child: _PlayedCard(
                            playerName:
                                play['playerName'] as String? ?? 'Player',
                            card: card,
                            cardWidth: cardWidth,
                            isWinner: resolving && play['playerId'] == winnerId,
                            dimmed: resolving && play['playerId'] != winnerId,
                          ),
                        ),
                      );
                    },
                  ),
                if (trick.isEmpty && board['phase'] == 'TRICK_PLAY')
                  const Center(
                    child: Icon(
                      Icons.style_rounded,
                      color: SpaColors.gold,
                      size: 30,
                    ),
                  ),
                if (resolving)
                  Align(
                    alignment: const Alignment(0, 0.03),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: SpaColors.deepForest.withValues(alpha: 0.9),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(
                        '${latestResult?['winnerName'] ?? 'Player'} wins',
                        style: const TextStyle(
                          color: SpaColors.gold,
                          fontSize: 10,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDualBoardSummary(
    Map<String, dynamic> board1,
    Map<String, dynamic> board2,
  ) {
    final result1 = _asMap(board1['roundResult']);
    final result2 = _asMap(board2['roundResult']);
    final roundPoints = _state['roundTeamPoints'] as List? ?? const [0, 0];
    final teamA = roundPoints.isNotEmpty ? roundPoints[0] : 0;
    final teamB = roundPoints.length > 1 ? roundPoints[1] : 0;
    final matchOver = _phase == 'MATCH_OVER';
    final myBoard = boardForPlayer(board1, board2)!;
    final partnerBoard = boardForPartner(board1, board2)!;
    final myResult = myBoard['boardId'] == 'BOARD_1' ? result1 : result2;
    final partnerResult = partnerBoard['boardId'] == 'BOARD_1'
        ? result1
        : result2;
    return ListView(
      padding: const EdgeInsets.fromLTRB(18, 16, 18, 28),
      children: [
        Text(
          matchOver
              ? '${_winnerName()} wins the match!'
              : 'Both tables are complete',
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.headlineSmall,
        ),
        const SizedBox(height: 7),
        Text(
          _state['suddenDeath'] == true && !matchOver
              ? 'The teams are tied at the target. One sudden-death round will decide the match.'
              : 'The two board results are added to the shared team scores.',
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.bodyMedium,
        ),
        const SizedBox(height: 18),
        _buildScoreBoard(),
        const SizedBox(height: 14),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: _BoardResultCard(
                title: 'YOUR TABLE',
                board: myBoard,
                result: myResult,
                playerNames: _asStringList(
                  myBoard['playerIds'],
                ).map(_playerName).toList(),
              ),
            ),
            const SizedBox(width: 9),
            Expanded(
              child: _BoardResultCard(
                title: 'PARTNER’S TABLE',
                board: partnerBoard,
                result: partnerResult,
                playerNames: _asStringList(
                  partnerBoard['playerIds'],
                ).map(_playerName).toList(),
              ),
            ),
          ],
        ),
        const SizedBox(height: 15),
        Container(
          padding: const EdgeInsets.all(15),
          decoration: BoxDecoration(
            color: SpaColors.forest,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: SpaColors.gold.withValues(alpha: 0.35)),
          ),
          child: Column(
            children: [
              const Text('TOTAL TEAM POINTS ADDED', style: _eyebrow),
              const SizedBox(height: 8),
              Text(
                'TEAM A  +$teamA     ·     TEAM B  +$teamB',
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: SpaColors.gold,
                  fontSize: 15,
                  fontWeight: FontWeight.w900,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 18),
        if (matchOver)
          FilledButton.icon(
            onPressed: () =>
                Navigator.of(context).popUntil((route) => route.isFirst),
            icon: const Icon(Icons.home_rounded),
            label: const Text('Back to home'),
          )
        else
          _buildRoundButton(),
      ],
    );
  }

  Map<String, dynamic>? boardForPlayer(
    Map<String, dynamic> first,
    Map<String, dynamic> second,
  ) => _asStringList(first['playerIds']).contains(_myPlayerId) ? first : second;

  Map<String, dynamic>? boardForPartner(
    Map<String, dynamic> first,
    Map<String, dynamic> second,
  ) => _asStringList(first['playerIds']).contains(_myPlayerId) ? second : first;

  Widget _buildGame() {
    final width = MediaQuery.sizeOf(context).width;
    final scale = (width / 360).clamp(0.88, 1.18).toDouble();
    final cardWidth = (width * 0.205).clamp(66.0, 78.0).toDouble();
    final hand =
        (_me?['hand'] as List?)
            ?.whereType<Map>()
            .map(Map<String, dynamic>.from)
            .toList() ??
        const <Map<String, dynamic>>[];
    final trick =
        (_state['currentTrick'] as List?)
            ?.whereType<Map>()
            .map(Map<String, dynamic>.from)
            .toList() ??
        const <Map<String, dynamic>>[];
    final sweeping = trick.isEmpty && _sweepingTrick.isNotEmpty;
    final visibleTrick = trick.isNotEmpty ? trick : _sweepingTrick;
    final results =
        (_state['trickResults'] as List?)
            ?.whereType<Map>()
            .map(Map<String, dynamic>.from)
            .toList() ??
        const <Map<String, dynamic>>[];
    final latest = results.isEmpty ? null : results.last;
    final resolving = _phase == 'TRICK_RESOLVING';
    final roundOver = _phase == 'ROUND_OVER';
    final matchOver = _phase == 'MATCH_OVER';
    final oldResults = (resolving || sweeping) && results.isNotEmpty
        ? results.sublist(0, results.length - 1)
        : results;
    final tablePlays = <Map<String, dynamic>>[
      for (final result in oldResults) ..._asMapList(result['plays']),
      ...visibleTrick,
    ];
    final playsByPlayer = <String, List<Map<String, dynamic>>>{};
    for (final play in tablePlays) {
      final playerId = play['playerId'] as String?;
      if (playerId != null) {
        (playsByPlayer[playerId] ??= <Map<String, dynamic>>[]).add(play);
      }
    }
    Map<String, dynamic>? active;
    if (visibleTrick.isNotEmpty) {
      active = visibleTrick.last;
      if (resolving && latest != null) {
        for (final play in visibleTrick) {
          if (_asMap(play['card'])?['id'] ==
              _asMap(latest['winningCard'])?['id']) {
            active = play;
            break;
          }
        }
      }
    } else if (latest != null) {
      active = <String, dynamic>{
        'playerName': latest['winnerName'],
        'card': latest['winningCard'],
      };
    }
    final activeCard = _asMap(active?['card']);
    final opponents = _players.where((p) => p['id'] != _myPlayerId).toList();
    final opponent = opponents.isEmpty ? null : opponents.first;
    final teamMode = _state['scoringMode'] == 'TEAM_2V2';
    final mine = _me?['score'] ?? 0;
    final theirs = opponent?['score'] ?? 0;
    final teams = _state['teamScores'] as List? ?? const [0, 0];
    final myTeam = _me?['teamId'] == 1 ? 1 : 0;
    final score = teamMode
        ? 'TEAM ' +
              teams[myTeam].toString() +
              ' | OPP ' +
              teams[1 - myTeam].toString()
        : 'YOU ' + mine.toString() + ' | BOT ' + theirs.toString();
    final ledSuit = tablePlays.isEmpty
        ? null
        : _asMap(tablePlays.first['card'])?['suit'];
    final trickNo = _state['trickNumber'] ?? 1;
    final roundNo = _state['roundNumber'] ?? 1;
    final difficulty = switch (_state['aiDifficulty']) {
      'CASUAL' => 'CASUAL',
      'DRY_6_MASTER' => 'DRY 6 MASTER',
      _ => 'STREET PRO',
    };
    final cardsLeft = opponent?['cardCount'] as int? ?? 0;
    final deckSize = _state['includeAceOfSpades'] == true ? 36 : 35;

    return Padding(
      padding: EdgeInsets.fromLTRB(10 * scale, 7, 10 * scale, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            height: 39,
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  _GameHudChip(
                    icon: Icons.arrow_back_rounded,
                    label: 'EXIT',
                    onTap: () => Navigator.of(context).maybePop(),
                  ),
                  const SizedBox(width: 5),
                  _GameHudChip(label: score, emphasized: true),
                  const SizedBox(width: 5),
                  _GameHudChip(
                    icon: Icons.visibility_rounded,
                    label: 'PLAYED',
                    onTap: () => _showPlayedHistory(results),
                  ),
                  const SizedBox(width: 5),
                  _GameHudChip(
                    label:
                        (deckSize - tablePlays.length)
                            .clamp(0, deckSize)
                            .toString() +
                        (deckSize == 36 ? ' (A+)' : ' (NO A+)'),
                  ),
                  const SizedBox(width: 5),
                  _GameHudChip(
                    label: (_state['targetScore'] ?? 10).toString() + ' PTS',
                  ),
                ],
              ),
            ),
          ),
          SizedBox(
            height: (width * 0.285).clamp(82.0, 104.0),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                SizedBox(
                  width: 98,
                  height: 51,
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      for (var i = 0; i < 3; i++)
                        if (i < cardsLeft)
                          Transform.translate(
                            offset: Offset((i - 1) * 21.0, 0),
                            child: Transform.rotate(
                              angle: (i - 1) * 0.12,
                              child: const _DeckBack(width: 35, height: 48),
                            ),
                          ),
                      Container(
                        width: 48,
                        height: 48,
                        decoration: BoxDecoration(
                          color: SpaColors.deepForest,
                          shape: BoxShape.circle,
                          border: Border.all(color: SpaColors.gold, width: 2),
                        ),
                        child: Icon(
                          teamMode
                              ? Icons.groups_rounded
                              : Icons.smart_toy_rounded,
                          color: SpaColors.gold,
                          size: 25,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  (opponent?['name'] ?? 'Opponent').toString() +
                      ' (' +
                      difficulty +
                      ')',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: SpaColors.ink,
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                Text(
                  'ROUND ' +
                      roundNo.toString() +
                      ' | TRICK ' +
                      trickNo.toString() +
                      ' OF 5',
                  style: const TextStyle(
                    color: SpaColors.gold,
                    fontSize: 9,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(18),
              child: CustomPaint(
                painter: const _WoodTablePainter(),
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    final playerCount =
                        (_state['maxPlayers'] as int? ?? _players.length)
                            .clamp(2, 4)
                            .toInt();
                    final mySeat = _me?['seatIndex'] as int? ?? 0;
                    final playedCardWidth = (constraints.maxWidth * 0.15)
                        .clamp(48.0, 56.0)
                        .toDouble();
                    return Stack(
                      clipBehavior: Clip.hardEdge,
                      children: [
                        Positioned(
                          top: 10,
                          left: 12,
                          right: 12,
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 9,
                              vertical: 6,
                            ),
                            decoration: BoxDecoration(
                              color: const Color(0xE523150D),
                              borderRadius: BorderRadius.circular(18),
                              border: Border.all(
                                color: SpaColors.gold.withValues(alpha: 0.42),
                              ),
                            ),
                            child: Text(
                              'TRICK ' +
                                  trickNo.toString() +
                                  ' OF 5 | LED SUIT: ' +
                                  (ledSuit == null
                                      ? 'NONE'
                                      : _suitGlyph(ledSuit) +
                                            ' ' +
                                            _localSuitName(
                                              ledSuit,
                                            ).toUpperCase()),
                              textAlign: TextAlign.center,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: SpaColors.ink,
                                fontSize: 9,
                                fontWeight: FontWeight.w900,
                              ),
                            ),
                          ),
                        ),
                        for (final player in _players)
                          Builder(
                            builder: (context) {
                              final seat = player['seatIndex'] as int? ?? 0;
                              final relative =
                                  (seat - mySeat + playerCount) % playerCount;
                              final vertical =
                                  playerCount == 3 ||
                                  (playerCount == 4 &&
                                      (relative == 1 || relative == 3));
                              final origin = relative == 0
                                  ? const Offset(0, 92)
                                  : playerCount == 2 ||
                                        (playerCount == 4 && relative == 2)
                                  ? const Offset(0, -92)
                                  : relative == 1
                                  ? const Offset(-92, 0)
                                  : const Offset(92, 0);
                              final id = player['id'] as String? ?? '';
                              final playerPlays =
                                  playsByPlayer[id] ??
                                  const <Map<String, dynamic>>[];
                              return Align(
                                alignment: _tablePlayerAlignment(
                                  playerCount,
                                  relative,
                                ),
                                child: _PlayerPlayedStack(
                                  playerName:
                                      player['name'] as String? ?? 'Player',
                                  isMe: id == _myPlayerId,
                                  vertical: vertical,
                                  plays: playerPlays,
                                  activeCardId: activeCard?['id'] as String?,
                                  cardWidth: playedCardWidth,
                                  origin: origin,
                                ),
                              );
                            },
                          ),
                        Positioned(
                          left: constraints.maxWidth * 0.2,
                          right: constraints.maxWidth * 0.2,
                          bottom: constraints.maxHeight * 0.4,
                          child: Text(
                            matchOver
                                ? _winnerName() + ' wins the match!'
                                : roundOver
                                ? _roundOverMessage(latest)
                                : resolving
                                ? (latest?['winnerName'] ?? 'A player')
                                          .toString() +
                                      ' wins trick ' +
                                      trickNo.toString()
                                : _state['turnReadyAt'] != null
                                ? 'Card flying to the middle...'
                                : _isMyTurn
                                ? 'Your turn - choose a card'
                                : _currentTurnName() + ' is playing...',
                            textAlign: TextAlign.center,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: SpaColors.ink,
                              fontSize: 11,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                        for (final alignment in const [
                          Alignment.topLeft,
                          Alignment.topRight,
                          Alignment.bottomLeft,
                          Alignment.bottomRight,
                        ])
                          Align(
                            alignment: alignment,
                            child: Padding(
                              padding: const EdgeInsets.all(8),
                              child: Container(
                                width: 7,
                                height: 7,
                                decoration: BoxDecoration(
                                  color: const Color(0xFFC89A57),
                                  shape: BoxShape.circle,
                                  border: Border.all(
                                    color: const Color(0xFF4A2B18),
                                  ),
                                ),
                              ),
                            ),
                          ),
                      ],
                    );
                  },
                ),
              ),
            ),
          ),
          if (roundOver && latest?['comboName'] is String)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                latest!['comboName'].toString() +
                    ' CHAIN BONUS | +' +
                    (_state['lastRoundPoints'] ?? 0).toString() +
                    ' POINTS',
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: SpaColors.gold,
                  fontSize: 10,
                  fontWeight: FontWeight.w900,
                ),
              ),
            ),
          SizedBox(height: 6 * scale),
          if (matchOver)
            FilledButton.icon(
              onPressed: () =>
                  Navigator.of(context).popUntil((route) => route.isFirst),
              icon: const Icon(Icons.home_rounded),
              label: const Text('Back to home'),
            )
          else if (roundOver)
            _buildRoundButton()
          else ...[
            Row(
              children: [
                Container(
                  width: 25,
                  height: 25,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(color: SpaColors.gold),
                  ),
                  child: const Icon(
                    Icons.person_rounded,
                    size: 16,
                    color: SpaColors.gold,
                  ),
                ),
                const SizedBox(width: 7),
                Text(
                  (_me?['name'] ?? 'You').toString() +
                      ' | ' +
                      (teamMode ? 'TEAM' : 'YOU'),
                  style: const TextStyle(
                    color: SpaColors.ink,
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(width: 7),
                _GameHudChip(label: mine.toString() + ' PTS'),
              ],
            ),
            SizedBox(
              height: cardWidth * 1.48 + 5,
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final fanCardsWidth = hand.isEmpty
                      ? 0.0
                      : cardWidth + (hand.length - 1) * cardWidth * 0.64;
                  final fanWidth = fanCardsWidth > constraints.maxWidth
                      ? fanCardsWidth
                      : constraints.maxWidth;
                  return SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: SizedBox(
                      width: fanWidth,
                      height: constraints.maxHeight,
                      child: Stack(
                        alignment: Alignment.bottomCenter,
                        clipBehavior: Clip.none,
                        children: [
                          for (var i = 0; i < hand.length; i++)
                            Positioned(
                              bottom: i == hand.length ~/ 2 ? 4 : 0,
                              left:
                                  (fanWidth - fanCardsWidth) / 2 +
                                  i * cardWidth * 0.64,
                              child: Transform.rotate(
                                angle: (i - (hand.length - 1) / 2) * 0.075,
                                alignment: Alignment.bottomCenter,
                                child: _CardFace(
                                  card: hand[i],
                                  width: cardWidth,
                                  enabled: _isMyTurn && !_sendingAction,
                                  onTap: () => _runAction(
                                    () => widget.gameServer.playCard(
                                      hand[i]['id'] as String,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildScoreBoard() {
    if (_state['scoringMode'] == 'TEAM_2V2') {
      final scores = _state['teamScores'] as List? ?? const [0, 0];
      return Row(
        children: [
          for (var teamId = 0; teamId < 2; teamId++) ...[
            if (teamId > 0) const SizedBox(width: 10),
            Expanded(
              child: _TeamScoreTile(
                teamId: teamId,
                players: _players
                    .where((player) => player['teamId'] == teamId)
                    .toList(),
                score: scores[teamId],
                isMyTeam: _me?['teamId'] == teamId,
              ),
            ),
          ],
        ],
      );
    }
    return LayoutBuilder(
      builder: (context, constraints) {
        final itemWidth = (constraints.maxWidth - 10) / 2;
        return Wrap(
          spacing: 10,
          runSpacing: 8,
          children: [
            for (final player in _players)
              SizedBox(
                width: itemWidth,
                child: _ScoreTile(
                  player: player,
                  isMe: player['id'] == _myPlayerId,
                ),
              ),
          ],
        );
      },
    );
  }

  Widget _buildCompletedTrickPiles(List<Map<String, dynamic>> results) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          for (final result in results) _MiniTrickPile(result: result),
        ],
      ),
    );
  }

  Widget _buildDirectionalCards(
    List<Map<String, dynamic>> trick,
    bool resolving,
    bool sweeping,
    Map<String, dynamic>? latestResult,
    double cardWidth,
  ) {
    final mySeat =
        _me?['seatIndex'] as int? ??
        _players.indexWhere((player) => player['id'] == _myPlayerId);
    final winnerId = latestResult?['winnerId'];
    final winningPlayer = _players.where((player) => player['id'] == winnerId);
    final winnerSeat = winningPlayer.isEmpty
        ? -1
        : winningPlayer.first['seatIndex'] as int? ?? -1;
    final seatCount = _state['maxPlayers'] as int? ?? _players.length;
    final winnerRelative = winnerSeat < 0 || mySeat < 0
        ? 0
        : (winnerSeat - mySeat + seatCount) % seatCount;
    final winnerAlignment = _seatAlignment(seatCount, winnerRelative);
    return Stack(
      clipBehavior: Clip.none,
      children: [
        for (final play in trick)
          Builder(
            builder: (context) {
              final seatedPlayer = _players.where(
                (player) => player['id'] == play['playerId'],
              );
              final seat = seatedPlayer.isEmpty
                  ? -1
                  : seatedPlayer.first['seatIndex'] as int? ?? -1;
              final relative = seat < 0 || mySeat < 0
                  ? 0
                  : (seat - mySeat + seatCount) % seatCount;
              final card = Map<String, dynamic>.from(play['card'] as Map);
              final playIndex = trick.indexOf(play);
              final destination = Alignment(
                (playIndex - (seatCount - 1) / 2) * 0.25,
                0,
              );
              return Positioned.fill(
                child: TweenAnimationBuilder<Alignment>(
                  key: ValueKey('${play['playerId']}_${card['id']}'),
                  tween: Tween<Alignment>(
                    begin: _seatAlignment(seatCount, relative),
                    end: sweeping ? winnerAlignment : destination,
                  ),
                  duration: Duration(milliseconds: sweeping ? 360 : 2000),
                  curve: sweeping ? Curves.easeInOutCubic : Curves.easeOutCubic,
                  builder: (context, alignment, child) =>
                      Align(alignment: alignment, child: child),
                  child: AnimatedOpacity(
                    duration: const Duration(milliseconds: 360),
                    opacity: sweeping ? 0 : 1,
                    child: _PlayedCard(
                      playerName: play['playerName'] as String? ?? 'Player',
                      card: card,
                      cardWidth: cardWidth,
                      isWinner: play['playerId'] == winnerId,
                      dimmed: resolving && play['playerId'] != winnerId,
                    ),
                  ),
                ),
              );
            },
          ),
      ],
    );
  }

  Alignment _seatAlignment(int playerCount, int relative) =>
      switch ((playerCount, relative)) {
        (2, 1) => const Alignment(0, -0.32),
        (3, 1) => const Alignment(-0.48, -0.28),
        (3, 2) => const Alignment(0.48, -0.28),
        (4, 1) => const Alignment(-0.76, 0),
        (4, 2) => const Alignment(0, -0.28),
        (4, 3) => const Alignment(0.76, 0),
        _ => const Alignment(0, 0.38),
      };

  Alignment _tablePlayerAlignment(int playerCount, int relative) =>
      switch ((playerCount, relative)) {
        (2, 1) => const Alignment(0, -0.64),
        (3, 1) => const Alignment(-0.73, -0.02),
        (3, 2) => const Alignment(0.73, -0.02),
        (4, 1) => const Alignment(-0.82, 0),
        (4, 2) => const Alignment(0, -0.62),
        (4, 3) => const Alignment(0.82, 0),
        _ => const Alignment(0, 0.62),
      };

  void _showPlayedHistory(List<Map<String, dynamic>> results) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: SpaColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (context) => SafeArea(
        child: DraggableScrollableSheet(
          expand: false,
          initialChildSize: 0.72,
          minChildSize: 0.4,
          maxChildSize: 0.92,
          builder: (context, controller) => ListView(
            controller: controller,
            padding: const EdgeInsets.fromLTRB(20, 14, 20, 28),
            children: [
              Center(
                child: Container(
                  width: 38,
                  height: 4,
                  decoration: BoxDecoration(
                    color: SpaColors.line,
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
              ),
              const SizedBox(height: 18),
              Text(
                'Played cards',
                style: Theme.of(context).textTheme.headlineSmall,
              ),
              const SizedBox(height: 4),
              Text(
                'Every card from completed tricks this round.',
                style: Theme.of(context).textTheme.bodyMedium,
              ),
              const SizedBox(height: 16),
              if (results.isEmpty)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 28),
                  child: Center(
                    child: Text(
                      'No completed tricks yet.',
                      style: TextStyle(color: SpaColors.muted),
                    ),
                  ),
                ),
              for (final result in results) ...[
                Container(
                  margin: const EdgeInsets.only(bottom: 12),
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: SpaColors.raisedSurface,
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'TRICK ${result['trickNumber']}  ·  ${result['winnerName']} won',
                        style: const TextStyle(
                          color: SpaColors.gold,
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 0.6,
                        ),
                      ),
                      if ((result['points'] as int? ?? 0) > 0) ...[
                        const SizedBox(height: 4),
                        Text(
                          result['comboName'] is String
                              ? '${result['comboName']} · +${result['points']} points'
                              : '+${result['points']} point${result['points'] == 1 ? '' : 's'}',
                          style: const TextStyle(
                            color: SpaColors.gold,
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                      const SizedBox(height: 9),
                      for (final play
                          in (result['plays'] as List? ?? const [])
                              .whereType<Map>())
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 5),
                          child: Row(
                            children: [
                              Icon(
                                play['playerId'] == result['winnerId']
                                    ? Icons.workspace_premium_rounded
                                    : Icons.circle_outlined,
                                size: 18,
                                color: play['playerId'] == result['winnerId']
                                    ? SpaColors.gold
                                    : SpaColors.muted,
                              ),
                              const SizedBox(width: 9),
                              Expanded(
                                child: Text(
                                  play['playerName'] as String? ?? 'Player',
                                ),
                              ),
                              Text(
                                _cardDescription(
                                  Map<String, dynamic>.from(
                                    play['card'] as Map,
                                  ),
                                ),
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildRoundButton() {
    if (!_canDealNextRound) {
      return Container(
        padding: const EdgeInsets.symmetric(vertical: 15),
        decoration: BoxDecoration(
          color: SpaColors.surface,
          borderRadius: BorderRadius.circular(16),
        ),
        child: Text(
          'Waiting for ${_winnerName()} to shuffle and deal the next hand…',
          textAlign: TextAlign.center,
          style: TextStyle(color: SpaColors.muted),
        ),
      );
    }
    return FilledButton.icon(
      onPressed: _sendingAction
          ? null
          : () => _runAction(widget.gameServer.startNextRound),
      icon: const Icon(Icons.replay_rounded),
      label: const Text('Shuffle and deal next round'),
    );
  }

  String _roundOverMessage(Map<String, dynamic>? latestResult) {
    final points = _state['lastRoundPoints'] as int? ?? 0;
    final combo = latestResult?['comboName'] as String?;
    if (combo != null) return '${_winnerName()} wins $combo · $points points';
    return '${_winnerName()} won the round · $points point${points == 1 ? '' : 's'} scored';
  }

  String _winnerName() {
    if (_state['scoringMode'] == 'TEAM_2V2') {
      int? playerTeam;
      final winnerId = _phase == 'ROUND_OVER'
          ? _state['roundWinnerId']
          : _state['matchWinnerId'];
      for (final player in _players) {
        if (player['id'] == winnerId) playerTeam = player['teamId'] as int?;
      }
      final matchTeam = _state['matchWinnerTeam'];
      final team = matchTeam is int ? matchTeam : playerTeam;
      if (team != null) return 'Team ${String.fromCharCode(65 + team)}';
    }
    final winnerId = _phase == 'ROUND_OVER'
        ? _state['roundWinnerId']
        : _state['matchWinnerId'];
    for (final player in _players) {
      if (player['id'] == winnerId) {
        return player['name'] as String? ?? 'A player';
      }
    }
    return 'A player';
  }

  String _currentTurnName() {
    final turnPlayerId = _state['turnPlayerId'];
    for (final player in _players) {
      if (player['id'] == turnPlayerId) {
        return player['name'] as String? ?? 'The next player';
      }
    }
    return 'The next player';
  }
}

const _eyebrow = TextStyle(
  color: SpaColors.muted,
  fontSize: 11,
  fontWeight: FontWeight.w800,
  letterSpacing: 1.1,
);

class _PlayerSeat extends StatelessWidget {
  const _PlayerSeat({required this.player, required this.isMe});

  final Map<String, dynamic> player;
  final bool isMe;

  @override
  Widget build(BuildContext context) {
    final connected = player['connected'] == true;
    final name = isMe ? 'You' : (player['name'] as String? ?? 'Player');
    return _LiveLobbySeat(
      name: name,
      status: isMe
          ? 'Host · ${connected ? 'Connected' : 'Disconnected'}'
          : (connected ? 'Connected' : 'Disconnected'),
      isMe: isMe,
    );
  }
}

class _WaitingSeat extends StatelessWidget {
  const _WaitingSeat({this.onTap});

  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => _LiveLobbySeat(
    name: 'Open seat',
    status: 'Available to join',
    isOpen: true,
    onTap: onTap,
  );
}

class _TableLobbySeat extends StatelessWidget {
  const _TableLobbySeat({
    required this.player,
    required this.isMe,
    required this.isHost,
  });

  final Map<String, dynamic> player;
  final bool isMe;
  final bool isHost;

  @override
  Widget build(BuildContext context) {
    final connected = player['connected'] == true;
    final name = isMe ? 'You' : (player['name'] as String? ?? 'Player');
    final teamId = player['teamId'] as int?;
    final role = isHost
        ? 'Host'
        : teamId == null
        ? 'Player'
        : 'Team ${String.fromCharCode(65 + teamId)}';
    return _LiveLobbySeat(
      name: name,
      status: '$role · ${connected ? 'Connected' : 'Disconnected'}',
      isMe: isMe,
    );
  }
}

class _LiveLobbySeat extends StatelessWidget {
  const _LiveLobbySeat({
    required this.name,
    required this.status,
    this.isMe = false,
    this.isOpen = false,
    this.onTap,
  });

  final String name;
  final String status;
  final bool isMe;
  final bool isOpen;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Material(
    color: isOpen ? const Color(0xFF073426) : const Color(0xFF052F25),
    borderRadius: BorderRadius.circular(8),
    child: InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Container(
        height: 50,
        padding: const EdgeInsets.symmetric(horizontal: 7),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color: isMe || isOpen
                ? _lobbyGold.withValues(alpha: 0.6)
                : _lobbyBorder,
          ),
        ),
        child: Row(
          children: [
            Container(
              width: 27,
              height: 27,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: const Color(0xFF174A39),
                border: Border.all(color: _lobbyGold.withValues(alpha: 0.5)),
              ),
              child: isOpen
                  ? const Icon(Icons.add_rounded, color: _lobbyGold, size: 17)
                  : Text(
                      name.characters.first.toUpperCase(),
                      style: const TextStyle(
                        color: _lobbyGold,
                        fontSize: 10,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
            ),
            const SizedBox(width: 6),
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 10.5,
                      fontWeight: FontWeight.w800,
                      height: 1.05,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    status,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: isOpen ? _lobbyGold : _lobbyMuted,
                      fontSize: 8.5,
                      height: 1,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

class _DeckPacket extends StatelessWidget {
  const _DeckPacket({
    required this.label,
    required this.count,
    required this.highlighted,
  });

  final String label;
  final int count;
  final bool highlighted;

  @override
  Widget build(BuildContext context) {
    final accent = highlighted ? SpaColors.gold : SpaColors.leaf;
    return Column(
      children: [
        SizedBox(
          width: 76,
          height: 100,
          child: Stack(
            alignment: Alignment.center,
            children: [
              for (var offset = 0; offset < 3; offset++)
                Positioned(
                  left: offset * 4.0,
                  right: (2 - offset) * 4.0,
                  top: offset * 2.0,
                  bottom: offset * 2.0,
                  child: Container(
                    decoration: BoxDecoration(
                      color: SpaColors.deepForest,
                      borderRadius: BorderRadius.circular(9),
                      border: Border.all(color: accent.withValues(alpha: 0.68)),
                    ),
                    child: Icon(Icons.style_rounded, color: accent, size: 26),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        Text(
          label,
          style: const TextStyle(
            color: SpaColors.ink,
            fontSize: 9,
            fontWeight: FontWeight.w800,
            letterSpacing: 0.6,
          ),
        ),
        Text(
          '$count ${count == 1 ? 'card' : 'cards'}',
          style: const TextStyle(color: SpaColors.muted, fontSize: 11),
        ),
      ],
    );
  }
}

class _DeckBack extends StatelessWidget {
  const _DeckBack({this.width = 70, this.height = 102});

  final double width;
  final double height;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: width,
      height: height,
      padding: const EdgeInsets.all(5),
      decoration: BoxDecoration(
        color: SpaColors.deepForest,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: SpaColors.gold, width: 1.4),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.24),
            blurRadius: 8,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(6),
          border: Border.all(color: SpaColors.leaf.withValues(alpha: 0.68)),
        ),
        child: Icon(
          Icons.style_rounded,
          color: SpaColors.gold,
          size: width * 0.38,
        ),
      ),
    );
  }
}

class _GameHudChip extends StatelessWidget {
  const _GameHudChip({
    required this.label,
    this.icon,
    this.onTap,
    this.emphasized = false,
  });

  final String label;
  final IconData? icon;
  final VoidCallback? onTap;
  final bool emphasized;

  @override
  Widget build(BuildContext context) {
    final content = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (icon != null) ...[
          Icon(icon, size: 11, color: SpaColors.gold),
          const SizedBox(width: 4),
        ],
        Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            color: emphasized ? SpaColors.gold : SpaColors.ink,
            fontSize: 9,
            fontWeight: FontWeight.w800,
          ),
        ),
      ],
    );
    return Material(
      color: SpaColors.deepForest.withValues(alpha: 0.92),
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: SpaColors.gold.withValues(alpha: emphasized ? 0.72 : 0.38),
            ),
          ),
          child: content,
        ),
      ),
    );
  }
}

class _PlayerPlayedStack extends StatelessWidget {
  const _PlayerPlayedStack({
    required this.playerName,
    required this.isMe,
    required this.vertical,
    required this.plays,
    required this.activeCardId,
    required this.cardWidth,
    required this.origin,
  });

  final String playerName;
  final bool isMe;
  final bool vertical;
  final List<Map<String, dynamic>> plays;
  final String? activeCardId;
  final double cardWidth;
  final Offset origin;

  @override
  Widget build(BuildContext context) {
    final step = cardWidth * 0.42;
    final fanWidth = plays.isEmpty
        ? cardWidth * 0.7
        : cardWidth + (plays.length - 1) * step;
    final label =
        (isMe ? 'YOU' : playerName) + '  |  ' + plays.length.toString();
    final fan = SizedBox(
      width: fanWidth,
      height: cardWidth * 1.48 + 6,
      child: plays.isEmpty
          ? Center(
              child: Container(
                width: cardWidth * 0.68,
                height: cardWidth,
                decoration: BoxDecoration(
                  color: const Color(0x4D173E32),
                  borderRadius: BorderRadius.circular(7),
                  border: Border.all(
                    color: SpaColors.gold.withValues(alpha: 0.42),
                  ),
                ),
                child: Icon(
                  Icons.style_outlined,
                  color: SpaColors.ink.withValues(alpha: 0.55),
                  size: 17,
                ),
              ),
            )
          : Stack(
              clipBehavior: Clip.none,
              children: [
                for (var index = 0; index < plays.length; index++)
                  Builder(
                    builder: (context) {
                      final play = plays[index];
                      final rawCard = play['card'];
                      if (rawCard is! Map) return const SizedBox.shrink();
                      final card = Map<String, dynamic>.from(rawCard);
                      final highlighted = card['id'] == activeCardId;
                      final tilt = (index - (plays.length - 1) / 2) * 0.045;
                      return Positioned(
                        left: index * step,
                        top: 3,
                        child: TweenAnimationBuilder<Offset>(
                          key: ValueKey('played-${card['id']}'),
                          tween: Tween<Offset>(begin: origin, end: Offset.zero),
                          duration: const Duration(seconds: 2),
                          curve: Curves.easeOutCubic,
                          builder: (context, offset, child) =>
                              Transform.translate(offset: offset, child: child),
                          child: Transform.rotate(
                            angle: tilt,
                            alignment: Alignment.bottomCenter,
                            child: _CardFace(
                              card: card,
                              width: cardWidth,
                              highlighted: highlighted,
                            ),
                          ),
                        ),
                      );
                    },
                  ),
              ],
            ),
    );
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          constraints: BoxConstraints(maxWidth: vertical ? 88 : 164),
          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
          decoration: BoxDecoration(
            color: const Color(0xE523150D),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: isMe
                  ? SpaColors.gold.withValues(alpha: 0.75)
                  : SpaColors.gold.withValues(alpha: 0.4),
            ),
          ),
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: TextStyle(
              color: isMe ? SpaColors.gold : SpaColors.ink,
              fontSize: 8,
              fontWeight: FontWeight.w900,
            ),
          ),
        ),
        const SizedBox(height: 3),
        RotatedBox(quarterTurns: vertical ? 1 : 0, child: fan),
      ],
    );
  }
}

class _WoodTablePainter extends CustomPainter {
  const _WoodTablePainter();

  @override
  void paint(Canvas canvas, Size size) {
    final base = Paint()..color = const Color(0xFF6A3D22);
    canvas.drawRect(Offset.zero & size, base);
    final plankColors = [
      const Color(0xFF754629),
      const Color(0xFF63391F),
      const Color(0xFF80502E),
      const Color(0xFF60371F),
      const Color(0xFF78482A),
    ];
    final plankHeight = size.height / plankColors.length;
    for (var i = 0; i < plankColors.length; i++) {
      final top = i * plankHeight;
      canvas.drawRect(
        Rect.fromLTWH(0, top, size.width, plankHeight),
        Paint()..color = plankColors[i],
      );
      canvas.drawLine(
        Offset(0, top),
        Offset(size.width, top),
        Paint()
          ..color = const Color(0xFF2B180F).withValues(alpha: 0.7)
          ..strokeWidth = 2,
      );
      final grain = Paint()
        ..color = const Color(0xFFD39A5B).withValues(alpha: 0.14)
        ..strokeWidth = 1
        ..style = PaintingStyle.stroke;
      final path = Path()
        ..moveTo(size.width * 0.08, top + plankHeight * 0.62)
        ..quadraticBezierTo(
          size.width * 0.45,
          top + plankHeight * 0.34,
          size.width * 0.91,
          top + plankHeight * 0.55,
        );
      canvas.drawPath(path, grain);
    }
    canvas.drawRRect(
      RRect.fromRectAndRadius(Offset.zero & size, const Radius.circular(18)),
      Paint()
        ..color = const Color(0xFF301B11)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 4,
    );
  }

  @override
  bool shouldRepaint(covariant _WoodTablePainter oldDelegate) => false;
}

class _ShuffleDeckAnimation extends StatefulWidget {
  @override
  State<_ShuffleDeckAnimation> createState() => _ShuffleDeckAnimationState();
}

class _ShuffleDeckAnimationState extends State<_ShuffleDeckAnimation>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 520),
  )..repeat(reverse: true);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) {
        final t = _controller.value;
        return SizedBox(
          width: 270,
          height: 190,
          child: Stack(
            alignment: Alignment.center,
            clipBehavior: Clip.none,
            children: [
              for (var index = 0; index < 5; index++)
                Transform.translate(
                  offset: Offset(
                    (index.isEven ? -1 : 1) * (8 + t * 22),
                    (index - 2) * 5 + (index.isEven ? t * 10 : -t * 10),
                  ),
                  child: Transform.rotate(
                    angle:
                        (index - 2) * 0.045 +
                        (index.isEven ? -1 : 1) * t * 0.12,
                    child: const _DeckBack(width: 76, height: 110),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}

class _DeckCutAnimation extends StatefulWidget {
  const _DeckCutAnimation({required this.cutCount});

  final int? cutCount;

  @override
  State<_DeckCutAnimation> createState() => _DeckCutAnimationState();
}

class _DeckCutAnimationState extends State<_DeckCutAnimation>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 760),
  )..forward();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) {
        final t = Curves.easeInOutCubic.transform(_controller.value);
        if (widget.cutCount == null) {
          return Transform.translate(
            offset: Offset(0, (1 - t) * 8),
            child: Transform.scale(
              scale: 0.94 + 0.06 * t,
              child: const _DeckBack(width: 84, height: 122),
            ),
          );
        }
        final liftedCount = widget.cutCount!;
        return SizedBox(
          width: 300,
          height: 150,
          child: Stack(
            alignment: Alignment.center,
            children: [
              Transform.translate(
                offset: Offset(-72 * t, 0),
                child: _DeckPacket(
                  label: 'LIFTED TOP',
                  count: liftedCount,
                  highlighted: false,
                ),
              ),
              Transform.translate(
                offset: Offset(72 * t, 0),
                child: _DeckPacket(
                  label: 'REMAINDER',
                  count: 35 - liftedCount,
                  highlighted: true,
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _DeckReassemblyAnimation extends StatefulWidget {
  const _DeckReassemblyAnimation({required this.cutCount});

  final int cutCount;

  @override
  State<_DeckReassemblyAnimation> createState() =>
      _DeckReassemblyAnimationState();
}

class _DeckReassemblyAnimationState extends State<_DeckReassemblyAnimation>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 820),
  )..forward();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) {
        final t = Curves.easeInOutCubic.transform(_controller.value);
        return SizedBox(
          width: 260,
          height: 180,
          child: Stack(
            alignment: Alignment.center,
            children: [
              Transform.translate(
                offset: Offset(50 * t, 11),
                child: _DeckPacket(
                  label: 'LIFTED PACKET',
                  count: widget.cutCount,
                  highlighted: false,
                ),
              ),
              Transform.translate(
                offset: Offset(-70 * (1 - t) - 4 * t, -8 * (1 - t)),
                child: _DeckPacket(
                  label: 'REMAINING ON TOP',
                  count: 35 - widget.cutCount,
                  highlighted: true,
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _DealFlight extends StatefulWidget {
  const _DealFlight({
    required this.recipientAlignment,
    required this.batchSize,
    super.key,
  });

  final Alignment recipientAlignment;
  final int batchSize;

  @override
  State<_DealFlight> createState() => _DealFlightState();
}

class _DealFlightState extends State<_DealFlight>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 650),
  )..forward();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) => AnimatedBuilder(
        animation: _controller,
        builder: (context, _) {
          final t = Curves.easeInOutCubic.transform(_controller.value);
          if (t >= 1) return const SizedBox.expand();
          final width = constraints.maxWidth;
          final height = constraints.maxHeight;
          final startX = width / 2;
          final startY = height / 2;
          final endX = (widget.recipientAlignment.x + 1) * width / 2;
          final endY = (widget.recipientAlignment.y + 1) * height / 2;
          return Stack(
            fit: StackFit.expand,
            children: [
              for (var index = 0; index < widget.batchSize; index++)
                if (t >= index * 0.14)
                  _flightCard(index, t, startX, startY, endX, endY),
            ],
          );
        },
      ),
    );
  }

  Widget _flightCard(
    int index,
    double t,
    double startX,
    double startY,
    double endX,
    double endY,
  ) {
    const cardWidth = 38.0;
    const cardHeight = 56.0;
    final delay = index * 0.14;
    final progress = ((t - delay) / (1 - delay)).clamp(0.0, 1.0).toDouble();
    if (progress >= 1) return const SizedBox.shrink();
    final fanOffset = (index - (widget.batchSize - 1) / 2) * 5.0;
    final left =
        startX + (endX - startX) * progress + fanOffset - cardWidth / 2;
    final arc = 28 * (1 - (2 * progress - 1).abs());
    final top = startY + (endY - startY) * progress - cardHeight / 2 - arc;
    return Positioned(
      left: left,
      top: top,
      child: Transform.rotate(
        angle: (1 - progress) * (index.isEven ? 0.12 : -0.12),
        child: const _DeckBack(width: cardWidth, height: cardHeight),
      ),
    );
  }
}

class _DealTableSeat extends StatelessWidget {
  const _DealTableSeat({
    required this.player,
    required this.compass,
    required this.isYou,
    required this.isRecipient,
    required this.hand,
  });

  final Map<String, dynamic> player;
  final String compass;
  final bool isYou;
  final bool isRecipient;
  final List<Map<String, dynamic>> hand;

  @override
  Widget build(BuildContext context) {
    final compact = compass == 'EAST' || compass == 'WEST';
    final cardCount = player['cardCount'] as int? ?? 0;
    final name = player['name'] as String? ?? 'Player';
    return Container(
      width: compact ? 92 : 194,
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 6),
      decoration: BoxDecoration(
        color: isYou
            ? SpaColors.deepForest.withValues(alpha: 0.95)
            : SpaColors.surface.withValues(alpha: 0.96),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: isRecipient ? SpaColors.gold : SpaColors.line,
          width: isRecipient ? 1.7 : 1,
        ),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            '$compass${isYou ? ' · YOU' : ''}',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: SpaColors.gold,
              fontSize: 8,
              fontWeight: FontWeight.w900,
              letterSpacing: 0.6,
            ),
          ),
          Text(
            name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: SpaColors.ink,
              fontSize: 10,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 4),
          if (isYou && hand.isNotEmpty)
            SizedBox(
              width: 172,
              height: 54,
              child: Stack(
                clipBehavior: Clip.hardEdge,
                children: [
                  for (var index = 0; index < hand.length; index++)
                    Positioned(
                      left: index * 25.0,
                      bottom: 0,
                      child: _CardFace(card: hand[index], width: 33),
                    ),
                ],
              ),
            )
          else
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                SizedBox(
                  width: 39,
                  height: 39,
                  child: Stack(
                    children: [
                      for (
                        var index = 0;
                        index < cardCount && index < 3;
                        index++
                      )
                        Positioned(
                          left: index * 8.0,
                          top: 2,
                          child: const _DeckBack(width: 23, height: 34),
                        ),
                    ],
                  ),
                ),
                Text(
                  '$cardCount/5',
                  style: const TextStyle(
                    color: SpaColors.muted,
                    fontSize: 9,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ],
            ),
        ],
      ),
    );
  }
}

class _MiniTrickPile extends StatelessWidget {
  const _MiniTrickPile({required this.result});

  final Map<String, dynamic> result;

  @override
  Widget build(BuildContext context) {
    final plays = (result['plays'] as List? ?? const [])
        .whereType<Map>()
        .toList();
    final winningCardId = (result['winningCard'] as Map?)?['id'];
    return Container(
      width: 58,
      height: 58,
      margin: const EdgeInsets.only(right: 3),
      padding: const EdgeInsets.fromLTRB(4, 3, 4, 2),
      decoration: BoxDecoration(
        color: SpaColors.deepForest,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: SpaColors.leaf.withValues(alpha: 0.4)),
      ),
      child: Column(
        children: [
          SizedBox(
            height: 36,
            width: 50,
            child: Stack(
              children: [
                for (var index = 0; index < plays.length; index++)
                  Positioned(
                    left: index * 7.5,
                    child: _TinyPlayedCard(
                      card: Map<String, dynamic>.from(
                        plays[index]['card'] as Map,
                      ),
                      isWinner: plays[index]['card']['id'] == winningCardId,
                    ),
                  ),
              ],
            ),
          ),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(
                Icons.workspace_premium_rounded,
                color: SpaColors.gold,
                size: 10,
              ),
              const SizedBox(width: 2),
              Text(
                'T${result['trickNumber']}',
                style: const TextStyle(
                  color: SpaColors.ink,
                  fontSize: 9,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _TinyPlayedCard extends StatelessWidget {
  const _TinyPlayedCard({required this.card, required this.isWinner});

  final Map<String, dynamic> card;
  final bool isWinner;

  @override
  Widget build(BuildContext context) {
    final suit = card['suit'];
    final red = suit == 'HEARTS' || suit == 'DIAMONDS';
    final ink = red ? const Color(0xFFC63E42) : const Color(0xFF192822);
    return Container(
      width: 23,
      height: 34,
      padding: const EdgeInsets.all(2),
      decoration: BoxDecoration(
        color: const Color(0xFFFFFEFA),
        borderRadius: BorderRadius.circular(4),
        border: Border.all(
          color: isWinner ? SpaColors.gold : const Color(0xFFE5E0D4),
          width: isWinner ? 1.3 : 0.5,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            _rankLabel(card['rank']),
            style: TextStyle(
              color: ink,
              fontSize: 7,
              height: 1,
              fontWeight: FontWeight.w900,
            ),
          ),
          Expanded(
            child: Center(
              child: Text(
                _suitGlyph(suit),
                style: TextStyle(color: ink, fontSize: 11, height: 1),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ScoreTile extends StatelessWidget {
  const _ScoreTile({required this.player, required this.isMe});

  final Map<String, dynamic>? player;
  final bool isMe;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 11),
      decoration: BoxDecoration(
        color: SpaColors.surface,
        borderRadius: BorderRadius.circular(15),
        border: Border.all(
          color: isMe ? SpaColors.gold.withValues(alpha: 0.45) : SpaColors.line,
        ),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${player?['name'] ?? 'Waiting'}${isMe ? ' · YOU' : ''}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: SpaColors.muted, fontSize: 11),
                ),
                const SizedBox(height: 3),
                Text(
                  '${player?['score'] ?? 0}',
                  style: const TextStyle(
                    color: SpaColors.ink,
                    fontSize: 22,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ],
            ),
          ),
          if (player != null)
            Text(
              '${player?['cardCount'] ?? 0} left',
              style: const TextStyle(color: SpaColors.muted, fontSize: 10),
            ),
        ],
      ),
    );
  }
}

class _TargetBadge extends StatelessWidget {
  const _TargetBadge({required this.score});

  final Object score;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
      decoration: BoxDecoration(
        color: SpaColors.raisedSurface,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Text(
        'TARGET  $score',
        style: const TextStyle(
          color: SpaColors.gold,
          fontSize: 10,
          fontWeight: FontWeight.w800,
        ),
      ),
    );
  }
}

class _PlayedCard extends StatelessWidget {
  const _PlayedCard({
    required this.playerName,
    required this.card,
    required this.cardWidth,
    this.isWinner = false,
    this.dimmed = false,
  });

  final String playerName;
  final Map<String, dynamic> card;
  final double cardWidth;
  final bool isWinner;
  final bool dimmed;

  @override
  Widget build(BuildContext context) {
    final labelScale = (cardWidth / 56).clamp(1.0, 1.24).toDouble();
    return AnimatedOpacity(
      duration: const Duration(milliseconds: 220),
      opacity: dimmed ? 0.42 : 1,
      child: Container(
        padding: EdgeInsets.all(3 * labelScale),
        decoration: BoxDecoration(
          color: isWinner
              ? SpaColors.gold.withValues(alpha: 0.22)
              : Colors.transparent,
          borderRadius: BorderRadius.circular(13 * labelScale),
          border: isWinner
              ? Border.all(color: SpaColors.gold, width: 2 * labelScale)
              : null,
          boxShadow: isWinner
              ? [
                  BoxShadow(
                    color: SpaColors.gold.withValues(alpha: 0.35),
                    blurRadius: 15,
                    spreadRadius: 2,
                  ),
                ]
              : null,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              constraints: BoxConstraints(
                maxWidth: cardWidth + 38 * labelScale,
              ),
              padding: EdgeInsets.symmetric(
                horizontal: 7 * labelScale,
                vertical: 3 * labelScale,
              ),
              decoration: BoxDecoration(
                color: SpaColors.deepForest,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text(
                playerName,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: SpaColors.ink,
                  fontSize: 10 * labelScale,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            SizedBox(height: 4 * labelScale),
            _CardFace(card: card, width: cardWidth),
          ],
        ),
      ),
    );
  }
}

class _DualBoardStatusPill extends StatelessWidget {
  const _DualBoardStatusPill({
    required this.title,
    required this.detail,
    required this.complete,
  });

  final String title;
  final String detail;
  final bool complete;

  @override
  Widget build(BuildContext context) {
    final accent = complete ? SpaColors.gold : SpaColors.leaf;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 10),
      decoration: BoxDecoration(
        color: SpaColors.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: accent.withValues(alpha: 0.28)),
      ),
      child: Row(
        children: [
          Icon(
            complete
                ? Icons.check_circle_rounded
                : Icons.table_restaurant_rounded,
            color: accent,
            size: 17,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800),
            ),
          ),
          Text(
            detail,
            style: TextStyle(
              color: accent,
              fontSize: 10,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}

class _BoardPlayerLabel extends StatelessWidget {
  const _BoardPlayerLabel({
    required this.name,
    required this.active,
    this.isLocal = false,
  });

  final String name;
  final bool active;
  final bool isLocal;

  @override
  Widget build(BuildContext context) {
    return Container(
      constraints: const BoxConstraints(maxWidth: 190),
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
      decoration: BoxDecoration(
        color: active
            ? SpaColors.gold.withValues(alpha: 0.18)
            : SpaColors.deepForest.withValues(alpha: 0.9),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: active
              ? SpaColors.gold
              : SpaColors.leaf.withValues(alpha: 0.18),
        ),
      ),
      child: Text(
        '$name${isLocal ? ' · YOU' : ''}${active ? ' · TURN' : ''}',
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          color: active ? SpaColors.gold : SpaColors.ink,
          fontSize: 10,
          fontWeight: FontWeight.w800,
        ),
      ),
    );
  }
}

class _BoardResultCard extends StatelessWidget {
  const _BoardResultCard({
    required this.title,
    required this.board,
    required this.result,
    required this.playerNames,
  });

  final String title;
  final Map<String, dynamic>? board;
  final Map<String, dynamic>? result;
  final List<String> playerNames;

  @override
  Widget build(BuildContext context) {
    final teamId = result?['winnerTeamId'] as int?;
    final points = result?['points'] as int? ?? 0;
    return Container(
      constraints: const BoxConstraints(minHeight: 114),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: SpaColors.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: SpaColors.line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: _eyebrow.copyWith(fontSize: 9, letterSpacing: 0.6),
          ),
          const SizedBox(height: 7),
          Text(
            'Table ${board?['boardId'] == 'BOARD_1' ? '1' : '2'}',
            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 4),
          Text(
            result == null
                ? 'Waiting for result'
                : 'Team ${teamId == null ? '—' : String.fromCharCode(65 + teamId)} +$points',
            style: const TextStyle(
              color: SpaColors.gold,
              fontSize: 11,
              fontWeight: FontWeight.w800,
            ),
          ),
          if (result?['reason'] is String) ...[
            const SizedBox(height: 3),
            Text(
              result!['reason'] as String,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(color: SpaColors.muted, fontSize: 10),
            ),
          ],
          if (playerNames.isNotEmpty) ...[
            const SizedBox(height: 5),
            Text(
              playerNames.join(' vs '),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(color: SpaColors.muted, fontSize: 8),
            ),
          ],
        ],
      ),
    );
  }
}

class _TeamScoreTile extends StatelessWidget {
  const _TeamScoreTile({
    required this.teamId,
    required this.players,
    required this.score,
    required this.isMyTeam,
  });

  final int teamId;
  final List<Map<String, dynamic>> players;
  final Object score;
  final bool isMyTeam;

  @override
  Widget build(BuildContext context) {
    final names = players
        .map((player) => player['name'] as String? ?? 'Player')
        .join(' · ');
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: SpaColors.surface,
        borderRadius: BorderRadius.circular(15),
        border: Border.all(
          color: isMyTeam
              ? SpaColors.gold.withValues(alpha: 0.45)
              : SpaColors.line,
        ),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'TEAM ${String.fromCharCode(65 + teamId)}${isMyTeam ? ' · YOU' : ''}',
                  style: const TextStyle(
                    color: SpaColors.gold,
                    fontSize: 10,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  names,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: SpaColors.muted, fontSize: 9),
                ),
              ],
            ),
          ),
          Text(
            '$score',
            style: const TextStyle(
              color: SpaColors.ink,
              fontSize: 22,
              fontWeight: FontWeight.w800,
            ),
          ),
        ],
      ),
    );
  }
}

class _CardFace extends StatelessWidget {
  const _CardFace({
    required this.card,
    required this.width,
    this.enabled = false,
    this.highlighted = false,
    this.onTap,
  });

  final Map<String, dynamic> card;
  final double width;
  final bool enabled;
  final bool highlighted;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final rank = _rankLabel(card['rank']);
    final suit = _suitGlyph(card['suit']);
    final red = card['suit'] == 'HEARTS' || card['suit'] == 'DIAMONDS';
    final color = red ? const Color(0xFFC63E42) : const Color(0xFF192822);
    final fontScale = (width / 60).clamp(1.0, 1.28).toDouble();
    final face = Container(
      width: width,
      height: width * 1.48,
      padding: const EdgeInsets.fromLTRB(7, 7, 6, 5),
      decoration: BoxDecoration(
        color: const Color(0xFFFFFEFA),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: enabled || highlighted
              ? SpaColors.gold
              : const Color(0xFFE5E0D4),
          width: highlighted
              ? 2.6
              : enabled
              ? 1.6
              : 0.8,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.25),
            blurRadius: 8,
            offset: const Offset(0, 4),
          ),
          if (highlighted)
            BoxShadow(
              color: SpaColors.gold.withValues(alpha: 0.58),
              blurRadius: 15,
              spreadRadius: 2,
            ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            rank,
            style: TextStyle(
              color: color,
              fontSize: 14 * fontScale,
              fontWeight: FontWeight.w900,
              height: 1,
            ),
          ),
          Text(
            suit,
            style: TextStyle(color: color, fontSize: 11 * fontScale, height: 1),
          ),
          Expanded(
            child: Center(
              child: Text(
                suit,
                style: TextStyle(
                  color: color,
                  fontSize: width * 0.53,
                  height: 1,
                ),
              ),
            ),
          ),
        ],
      ),
    );
    return GestureDetector(
      onTap: enabled ? onTap : null,
      child: enabled || highlighted
          ? Hero(tag: 'hand-${card['id']}', child: face)
          : face,
    );
  }
}

class _RulesSummary extends StatelessWidget {
  const _RulesSummary();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(
        color: SpaColors.raisedSurface,
        borderRadius: BorderRadius.circular(17),
      ),
      child: const Row(
        children: [
          Icon(Icons.style_rounded, color: SpaColors.gold),
          SizedBox(width: 11),
          Expanded(
            child: Text(
              'Tricks 1-4 set up; Trick 5 scores. Matching 6/7 wins on Tricks 4 and 5 add 2-3 bonus points.',
              style: TextStyle(color: SpaColors.ink, fontSize: 13),
            ),
          ),
        ],
      ),
    );
  }
}

String _rankLabel(Object? rank) => switch (rank) {
  11 => 'J',
  12 => 'Q',
  13 => 'K',
  14 => 'A',
  null => '?',
  _ => rank.toString(),
};

String _localSuitName(Object? suit) => switch (suit) {
  'SPADES' => 'Spa',
  'HEARTS' => 'Yet',
  'CLUBS' => 'Krin',
  'DIAMONDS' => 'Kelo',
  _ => 'Unknown suit',
};

String _cardDescription(Map<String, dynamic> card) =>
    '${_rankLabel(card['rank'])} ${_localSuitName(card['suit'])} (${_suitGlyph(card['suit'])})';

String _ordinal(int number) {
  if (number % 100 >= 11 && number % 100 <= 13) return 'th';
  return switch (number % 10) {
    1 => 'st',
    2 => 'nd',
    3 => 'rd',
    _ => 'th',
  };
}

String _suitGlyph(Object? suit) => switch (suit) {
  'SPADES' => '♠',
  'HEARTS' => '♥',
  'DIAMONDS' => '♦',
  'CLUBS' => '♣',
  _ => '•',
};
