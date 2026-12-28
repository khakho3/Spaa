import 'dart:async';
import 'dart:math';

import 'game_session.dart';

/// An in-process AI game for testing and playing without the hosted game server.
/// Its state shape mirrors the online room view consumed by MatchRoomScreen.
class LocalAiGameService implements GameSession {
  LocalAiGameService();

  static const _humanId = 'local:you';
  static const _suits = ['SPADES', 'HEARTS', 'DIAMONDS', 'CLUBS'];
  static const _ranks = [6, 7, 8, 9, 10, 11, 12, 13, 14];
  static const _flightDuration = Duration(seconds: 2);
  static const _resolutionDuration = Duration(milliseconds: 1800);

  final Random _random = Random();
  final StreamController<Map<String, dynamic>> _stateController =
      StreamController<Map<String, dynamic>>.broadcast();
  final StreamController<String> _roomClosedController =
      StreamController<String>.broadcast();
  final List<_LocalPlayer> _players = [];
  final List<Map<String, dynamic>> _currentTrick = [];
  final List<Map<String, dynamic>> _trickResults = [];
  final List<_DealBatch> _dealQueue = [];
  final List<Map<String, dynamic>> _deck = [];
  final List<int> _teamScores = [0, 0];
  Timer? _phaseTimer;
  Timer? _clockTimer;

  String _roomCode = 'LOCAL';
  String _phase = 'WAITING_FOR_PLAYERS';
  String _scoringMode = 'INDIVIDUAL';
  String _aiDifficulty = 'STREET_PRO';
  String _shufflerId = _humanId;
  String _cutterId = '';
  String _roundStarterId = _humanId;
  String? _turnPlayerId;
  String? _leadPlayerId;
  String? _roundWinnerId;
  String? _matchWinnerId;
  int? _cutCount;
  int? _lastDealtBatchSize;
  String? _lastDealtPlayerId;
  DateTime? _shuffleEndsAt;
  DateTime? _cutEndsAt;
  DateTime? _reassemblyEndsAt;
  DateTime? _dealEndsAt;
  DateTime? _turnReadyAt;
  DateTime? _turnEndsAt;
  int _targetScore = 10;
  int _maxPlayers = 3;
  int _roundNumber = 1;
  int _trickNumber = 1;
  int _dealIndex = 0;
  int _dealSequenceNumber = 0;
  int _redealCount = 0;
  int _lastRoundPoints = 0;
  int? _pendingTrickWinnerSeat;
  bool _includeAceOfSpades = false;
  bool _dealFinalizing = false;
  bool _disposed = false;
  bool _suddenDeath = false;

  @override
  Stream<Map<String, dynamic>> get states => _stateController.stream;

  @override
  Stream<String> get roomClosures => _roomClosedController.stream;

  Future<Map<String, dynamic>> quickMatchAgainstAi(
    int targetScore, {
    int playerCount = 2,
    String scoringMode = 'INDIVIDUAL',
    String aiDifficulty = 'STREET_PRO',
    bool includeAceOfSpades = false,
  }) async {
    if (targetScore < 1) {
      throw ArgumentError.value(
        targetScore,
        'targetScore',
        'Must be positive.',
      );
    }
    if (playerCount < 2 || playerCount > 4) {
      throw ArgumentError.value(playerCount, 'playerCount', 'Use 2, 3, or 4.');
    }
    _targetScore = targetScore;
    _maxPlayers = playerCount;
    _scoringMode = playerCount == 4 && scoringMode == 'TEAM_2V2'
        ? 'TEAM_2V2'
        : 'INDIVIDUAL';
    _aiDifficulty = aiDifficulty;
    _includeAceOfSpades = includeAceOfSpades;
    _roomCode = 'LOCAL';
    _players
      ..clear()
      ..add(
        _LocalPlayer(
          id: _humanId,
          name: 'You',
          seatIndex: 0,
          teamId: _scoringMode == 'TEAM_2V2' ? 0 : null,
        ),
      );
    for (var seat = 1; seat < playerCount; seat++) {
      _players.add(
        _LocalPlayer(
          id: 'ai:local:$seat',
          name: seat == 1 ? 'Spa AI' : 'Spa AI $seat',
          seatIndex: seat,
          teamId: _scoringMode == 'TEAM_2V2' ? seat % 2 : null,
        ),
      );
    }
    _roundNumber = 1;
    _teamScores
      ..[0] = 0
      ..[1] = 0;
    _suddenDeath = false;
    _matchWinnerId = null;
    _redealCount = 0;
    _clockTimer?.cancel();
    _clockTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (_disposed) return;
      if (_phase == 'TRICK_PLAY' &&
          _turnPlayerId == _humanId &&
          _turnReadyAt == null &&
          _turnEndsAt != null &&
          DateTime.now().isAfter(_turnEndsAt!)) {
        final legal = _legalCards(_players.first);
        if (legal.isNotEmpty) _playCardFor(_players.first, legal.first);
      } else if (_phase == 'TRICK_PLAY') {
        _publish();
      }
    });

    _prepareShuffle(_humanId, _playerAfter(_humanId).id);
    return {'roomCode': _roomCode, 'state': _view()};
  }

  @override
  Future<void> chooseSeat(int seatIndex) async =>
      throw UnsupportedError('Local practice has no room seats.');

  @override
  Future<void> setScoringMode(String scoringMode) async =>
      throw UnsupportedError('Choose a local mode before the match starts.');

  @override
  Future<void> startRoom() async =>
      throw UnsupportedError('Local practice starts from Quick Match.');

  @override
  Future<void> closeRoom() async =>
      throw UnsupportedError('Local practice does not use room codes.');

  @override
  Future<void> leaveRoom() async =>
      throw UnsupportedError('Local practice does not use room codes.');

  @override
  Future<void> cutDeck(int? cutCount) async {
    if (_phase != 'CUT_DECK' || _cutterId != _humanId) {
      throw StateError('It is not your turn to cut the deck.');
    }
    if (cutCount != null && (cutCount < 1 || cutCount >= _deck.length)) {
      throw ArgumentError.value(cutCount, 'cutCount', 'Invalid packet size.');
    }
    _completeCut(cutCount);
  }

  void _completeCut(int? count) {
    _phaseTimer?.cancel();
    _cutCount = count;
    _phase = 'CUTTING_DECK';
    _cutEndsAt = DateTime.now().add(const Duration(milliseconds: 850));
    _publish();
    _schedule(const Duration(milliseconds: 850), () {
      _cutEndsAt = null;
      if (_cutCount == null) {
        _beginDeal();
      } else {
        _phase = 'REASSEMBLE_DECK';
        _publish();
        if (_shufflerId != _humanId) {
          _schedule(const Duration(milliseconds: 900), _completeReassembly);
        }
      }
    });
  }

  @override
  Future<void> reassembleDeck() async {
    if (_phase != 'REASSEMBLE_DECK' || _shufflerId != _humanId) {
      throw StateError('It is not your turn to reassemble the deck.');
    }
    _completeReassembly();
  }

  void _completeReassembly() {
    if (_phase != 'REASSEMBLE_DECK') return;
    final cut = _cutCount;
    if (cut == null || cut < 1 || cut >= _deck.length) return;
    final liftedPacket = _deck.take(cut).toList();
    final remainingPacket = _deck.skip(cut).toList();
    _deck
      ..clear()
      ..addAll(remainingPacket)
      ..addAll(liftedPacket);
    _phase = 'REASSEMBLING_DECK';
    _reassemblyEndsAt = DateTime.now().add(const Duration(milliseconds: 900));
    _publish();
    _schedule(const Duration(milliseconds: 900), () {
      _reassemblyEndsAt = null;
      _cutCount = null;
      _beginDeal();
    });
  }

  @override
  Future<void> playCard(String cardId, {String? boardId}) async {
    if (_phase != 'TRICK_PLAY' || _turnPlayerId != _humanId) {
      throw StateError('It is not your turn.');
    }
    if (_turnReadyAt != null) {
      throw StateError('Wait for the card to reach the middle.');
    }
    final player = _players.first;
    final cardIndex = player.hand.indexWhere((held) => held['id'] == cardId);
    if (cardIndex < 0) throw StateError('That card is no longer in your hand.');
    final card = player.hand[cardIndex];
    final legal = _legalCards(player);
    if (!legal.any((candidate) => candidate['id'] == cardId)) {
      throw StateError('Follow the suit that was led.');
    }
    _playCardFor(player, card);
  }

  void _playCardFor(_LocalPlayer player, Map<String, dynamic> card) {
    if (_phase != 'TRICK_PLAY' || _turnPlayerId != player.id) return;
    player.hand.removeWhere((held) => held['id'] == card['id']);
    _currentTrick.add({
      'playerId': player.id,
      'playerName': player.name,
      'card': Map<String, dynamic>.from(card),
    });

    if (_currentTrick.length == _players.length) {
      _completeTrick();
      return;
    }
    _turnPlayerId = _playerAfter(player.id).id;
    _turnReadyAt = DateTime.now().add(_flightDuration);
    _turnEndsAt = _turnReadyAt!.add(const Duration(seconds: 12));
    _publish();
    _schedule(_flightDuration, _finishCardFlight);
  }

  void _finishCardFlight() {
    if (_phase != 'TRICK_PLAY') return;
    _turnReadyAt = null;
    _turnEndsAt = DateTime.now().add(const Duration(seconds: 12));
    _publish();
    if (_turnPlayerId != _humanId) {
      _schedule(const Duration(milliseconds: 320), _playAiTurn);
    }
  }

  void _playAiTurn() {
    if (_phase != 'TRICK_PLAY' ||
        _turnPlayerId == null ||
        _turnPlayerId == _humanId ||
        _turnReadyAt != null) {
      return;
    }
    final player = _players.firstWhere(
      (candidate) => candidate.id == _turnPlayerId,
    );
    final legal = _legalCards(player);
    if (legal.isEmpty) return;
    _playCardFor(player, _chooseAiCard(player, legal));
  }

  List<Map<String, dynamic>> _legalCards(_LocalPlayer player) {
    if (_currentTrick.isEmpty) return player.hand;
    final ledSuit = _currentTrick.first['card']['suit'];
    final matching = player.hand
        .where((card) => card['suit'] == ledSuit)
        .toList();
    return matching.isEmpty ? player.hand : matching;
  }

  Map<String, dynamic> _chooseAiCard(
    _LocalPlayer player,
    List<Map<String, dynamic>> legal,
  ) {
    if (_aiDifficulty == 'CASUAL') return legal[_random.nextInt(legal.length)];
    final options = _aiDifficulty == 'DRY_6_MASTER' && _trickNumber < 5
        ? legal.where((card) => (card['rank'] as int) > 7).toList()
        : legal;
    final playable = options.isEmpty ? legal : options;
    if (_currentTrick.isEmpty) {
      if (_trickNumber == 5) {
        final score = _scoringMode == 'TEAM_2V2'
            ? _teamScores[player.teamId ?? 0]
            : player.score;
        final needed = _targetScore - score;
        final preferredRank = needed >= 3
            ? 6
            : needed >= 2
            ? 7
            : null;
        if (preferredRank != null) {
          final preferred = playable.where(
            (card) => card['rank'] == preferredRank,
          );
          if (preferred.isNotEmpty) return preferred.first;
        }
      }
      return _lowest(playable);
    }
    final ledSuit = _currentTrick.first['card']['suit'];
    final ledRank = _currentTrick.first['card']['rank'] as int;
    final winning = playable
        .where(
          (card) => card['suit'] == ledSuit && (card['rank'] as int) > ledRank,
        )
        .toList();
    if (winning.isEmpty) return _lowest(playable);
    if (_trickNumber == 5) {
      winning.sort((a, b) {
        final pointDiff =
            _scoreForRank(b['rank'] as int) - _scoreForRank(a['rank'] as int);
        return pointDiff != 0
            ? pointDiff
            : (a['rank'] as int) - (b['rank'] as int);
      });
      return winning.first;
    }
    return _lowest(winning);
  }

  Map<String, dynamic> _lowest(List<Map<String, dynamic>> cards) =>
      cards.reduce((a, b) => (a['rank'] as int) <= (b['rank'] as int) ? a : b);

  void _completeTrick() {
    final ledSuit = _currentTrick.first['card']['suit'];
    final eligible = _currentTrick
        .where((play) => play['card']['suit'] == ledSuit)
        .toList();
    eligible.sort(
      (a, b) => (a['card']['rank'] as int).compareTo(b['card']['rank'] as int),
    );
    final winningPlay = eligible.last;
    final winner = _players.firstWhere(
      (player) => player.id == winningPlay['playerId'],
    );
    var points = 0;
    var chainBonus = 0;
    String? comboName;
    if (_trickNumber == 5) {
      points = _scoreForRank(winningPlay['card']['rank'] as int);
      final trickFour = _trickResults.where(
        (result) => result['trickNumber'] == 4,
      );
      if (trickFour.isNotEmpty) {
        final fourth = trickFour.first;
        final fourthRank = fourth['winningCard']['rank'] as int;
        final fifthRank = winningPlay['card']['rank'] as int;
        final sameSide = _scoringMode == 'TEAM_2V2'
            ? fourth['winnerTeamId'] == winner.teamId
            : fourth['winnerId'] == winner.id;
        if (sameSide &&
            (fourthRank == 6 || fourthRank == 7) &&
            (fifthRank == 6 || fifthRank == 7)) {
          chainBonus = _scoreForRank(fourthRank);
          points += chainBonus;
          comboName = fourthRank == fifthRank
              ? 'Double $fourthRank'
              : '$fourthRank-to-$fifthRank';
        }
      }
    }
    final winnerTeamId = winner.teamId;
    final result = <String, dynamic>{
      'trickNumber': _trickNumber,
      'winnerId': winner.id,
      'winnerName': winner.name,
      'winnerTeamId': winnerTeamId,
      'winningCard': Map<String, dynamic>.from(winningPlay['card'] as Map),
      'points': points,
      'chainBonus': chainBonus,
      'comboName': comboName,
      'plays': _currentTrick
          .map(
            (play) => {
              ...play,
              'card': Map<String, dynamic>.from(play['card'] as Map),
            },
          )
          .toList(),
    };
    _trickResults.add(result);
    _pendingTrickWinnerSeat = winner.seatIndex;
    _phase = 'TRICK_RESOLVING';
    _turnPlayerId = null;
    _turnReadyAt = null;
    _turnEndsAt = null;

    if (_trickNumber == 5) {
      if (_scoringMode == 'TEAM_2V2') {
        _teamScores[winner.teamId ?? 0] += points;
      } else {
        winner.score += points;
      }
      _lastRoundPoints = points;
      _roundWinnerId = winner.id;
    }
    _publish();
    // Each card gets its full two-second flight, then the result stays visible.
    _schedule(_flightDuration + _resolutionDuration, _resolveTrick);
  }

  void _resolveTrick() {
    if (_phase != 'TRICK_RESOLVING') return;
    final winnerSeat = _pendingTrickWinnerSeat;
    if (winnerSeat == null) return;
    final winner = _players[winnerSeat];
    _pendingTrickWinnerSeat = null;
    if (_trickNumber == 5) {
      final winnerScore = _scoringMode == 'TEAM_2V2'
          ? _teamScores[winner.teamId ?? 0]
          : winner.score;
      if (winnerScore >= _targetScore) {
        _phase = 'MATCH_OVER';
        _matchWinnerId = winner.id;
      } else {
        _phase = 'ROUND_OVER';
        _leadPlayerId = winner.id;
      }
      _turnPlayerId = null;
      _currentTrick.clear();
    } else {
      _trickNumber += 1;
      _phase = 'TRICK_PLAY';
      _leadPlayerId = winner.id;
      _turnPlayerId = winner.id;
      _turnReadyAt = null;
      _turnEndsAt = DateTime.now().add(const Duration(seconds: 12));
      _currentTrick.clear();
    }
    _publish();
    if (_phase == 'TRICK_PLAY' && _turnPlayerId != _humanId) {
      _schedule(const Duration(milliseconds: 320), _playAiTurn);
    }
  }

  int _scoreForRank(int rank) => rank == 6
      ? 3
      : rank == 7
      ? 2
      : 1;

  @override
  Future<void> startNextRound() async {
    if (_phase != 'ROUND_OVER') throw StateError('The round is still in play.');
    final nextDealer = _roundWinnerId;
    if (nextDealer == null) throw StateError('The round winner is missing.');
    _roundNumber += 1;
    _redealCount = 0;
    _prepareShuffle(nextDealer, _playerAfter(nextDealer).id);
  }

  void _prepareShuffle(String dealerId, String cutterId) {
    _phaseTimer?.cancel();
    _roundStarterId = dealerId;
    _shufflerId = dealerId;
    _cutterId = cutterId;
    _cutCount = null;
    _deck
      ..clear()
      ..addAll(_createDeck());
    for (final player in _players) {
      player.hand.clear();
    }
    _currentTrick.clear();
    _trickResults.clear();
    _dealQueue.clear();
    _dealIndex = 0;
    _dealSequenceNumber = 0;
    _dealFinalizing = false;
    _lastDealtPlayerId = null;
    _lastDealtBatchSize = null;
    _turnPlayerId = null;
    _leadPlayerId = null;
    _turnReadyAt = null;
    _turnEndsAt = null;
    _roundWinnerId = null;
    _lastRoundPoints = 0;
    _phase = 'SHUFFLING';
    _shuffleEndsAt = DateTime.now().add(const Duration(seconds: 10));
    _publish();
    _schedule(const Duration(seconds: 10), _finishShuffle);
  }

  List<Map<String, dynamic>> _createDeck() {
    final cards = <Map<String, dynamic>>[];
    for (final suit in _suits) {
      for (final rank in _ranks) {
        if (suit == 'SPADES' && rank == 14 && !_includeAceOfSpades) continue;
        cards.add({'id': '${rank}_$suit', 'suit': suit, 'rank': rank});
      }
    }
    for (var index = cards.length - 1; index > 0; index--) {
      final swapIndex = _random.nextInt(index + 1);
      final card = cards[index];
      cards[index] = cards[swapIndex];
      cards[swapIndex] = card;
    }
    return cards;
  }

  void _finishShuffle() {
    if (_phase != 'SHUFFLING') return;
    _shuffleEndsAt = null;
    _phase = 'CUT_DECK';
    _publish();
    if (_cutterId != _humanId) {
      _schedule(const Duration(milliseconds: 900), () {
        final noCut = _random.nextInt(5) == 0;
        _completeCut(noCut ? null : 1 + _random.nextInt(_deck.length - 1));
      });
    }
  }

  void _beginDeal() {
    final dealerIndex = _players.indexWhere(
      (player) => player.id == _roundStarterId,
    );
    if (dealerIndex < 0) return;
    for (final player in _players) {
      player.hand.clear();
    }
    _dealQueue.clear();
    final clockwisePlayers = <_LocalPlayer>[];
    for (var offset = 1; offset <= _players.length; offset++) {
      clockwisePlayers.add(
        _players[(dealerIndex - offset + _players.length) % _players.length],
      );
    }
    for (final count in [3, 2]) {
      for (final player in clockwisePlayers) {
        _dealQueue.add(_DealBatch(player.id, count));
      }
    }
    _phase = 'DEALING_CARDS';
    _dealIndex = 0;
    _dealSequenceNumber = 0;
    _dealFinalizing = false;
    _dealEndsAt = DateTime.now().add(const Duration(milliseconds: 350));
    _lastDealtBatchSize = null;
    _lastDealtPlayerId = null;
    _currentTrick.clear();
    _trickResults.clear();
    _publish();
    _schedule(const Duration(milliseconds: 350), _dealNextBatch);
  }

  void _dealNextBatch() {
    if (_phase != 'DEALING_CARDS') return;
    _dealEndsAt = null;
    if (_dealFinalizing) {
      _finishDeal();
      return;
    }
    if (_dealIndex >= _dealQueue.length) return;
    final batch = _dealQueue[_dealIndex];
    final player = _players.firstWhere(
      (candidate) => candidate.id == batch.playerId,
    );
    player.hand.addAll(_deck.take(batch.count));
    _deck.removeRange(0, batch.count);
    _dealIndex += 1;
    _dealSequenceNumber += 1;
    _lastDealtPlayerId = player.id;
    _lastDealtBatchSize = batch.count;
    if (_dealIndex == _dealQueue.length) {
      final invalid = _players.any(
        (candidate) =>
            candidate.hand.length != 5 ||
            candidate.hand.every((card) => (card['rank'] as int) <= 10) ||
            candidate.hand.every(
              (card) => card['suit'] == candidate.hand.first['suit'],
            ),
      );
      if (invalid) {
        _redealCount += 1;
        final nextCutter = _playerAfter(_roundStarterId);
        _prepareShuffle(_roundStarterId, nextCutter.id);
        return;
      }
      for (final handOwner in _players) {
        handOwner.hand.sort((a, b) {
          final suitOrder = _suits
              .indexOf(a['suit'] as String)
              .compareTo(_suits.indexOf(b['suit'] as String));
          return suitOrder != 0
              ? suitOrder
              : (a['rank'] as int).compareTo(b['rank'] as int);
        });
      }
      _dealFinalizing = true;
      _dealEndsAt = DateTime.now().add(const Duration(milliseconds: 650));
      _publish();
      _schedule(const Duration(milliseconds: 650), _dealNextBatch);
      return;
    }
    _dealEndsAt = DateTime.now().add(const Duration(milliseconds: 850));
    _publish();
    _schedule(const Duration(milliseconds: 850), _dealNextBatch);
  }

  void _finishDeal() {
    final dealerIndex = _players.indexWhere(
      (player) => player.id == _roundStarterId,
    );
    if (dealerIndex < 0) return;
    final openingLeader =
        _players[(dealerIndex - 1 + _players.length) % _players.length];
    _phase = 'TRICK_PLAY';
    _trickNumber = 1;
    _leadPlayerId = openingLeader.id;
    _turnPlayerId = openingLeader.id;
    _turnReadyAt = null;
    _turnEndsAt = DateTime.now().add(const Duration(seconds: 12));
    _dealFinalizing = false;
    _dealEndsAt = null;
    _publish();
    if (openingLeader.id != _humanId) {
      _schedule(const Duration(milliseconds: 450), _playAiTurn);
    }
  }

  _LocalPlayer _playerAfter(String playerId) {
    final index = _players.indexWhere((player) => player.id == playerId);
    return _players[(index - 1 + _players.length) % _players.length];
  }

  Map<String, dynamic> _view() {
    return {
      'roomCode': _roomCode,
      'hostId': _humanId,
      'targetScore': _targetScore,
      'gameMode': 'AI',
      'localGame': true,
      'aiDifficulty': _aiDifficulty,
      'includeAceOfSpades': _includeAceOfSpades,
      'scoringMode': _scoringMode,
      'maxPlayers': _maxPlayers,
      'phase': _phase,
      'shufflerId': _shufflerId,
      'cutterId': _cutterId,
      'cutCount': _cutCount,
      'shuffleEndsAt': _shuffleEndsAt?.millisecondsSinceEpoch,
      'cutEndsAt': _cutEndsAt?.millisecondsSinceEpoch,
      'reassemblyEndsAt': _reassemblyEndsAt?.millisecondsSinceEpoch,
      'dealIndex': _dealIndex,
      'dealTotal': _dealQueue.length,
      'dealFinalizing': _dealFinalizing,
      'dealSequenceNumber': _dealSequenceNumber,
      'lastDealtPlayerId': _lastDealtPlayerId,
      'lastDealtBatchSize': _lastDealtBatchSize,
      'players': _players.map((player) {
        final teamScore = player.teamId == null
            ? player.score
            : _teamScores[player.teamId!];
        return {
          'id': player.id,
          'name': player.name,
          'connected': true,
          'score': teamScore,
          'seatIndex': player.seatIndex,
          'teamId': player.teamId,
          'cardCount': player.hand.length,
          'hand': player.id == _humanId
              ? player.hand.map(Map<String, dynamic>.from).toList()
              : null,
        };
      }).toList(),
      'myPlayerId': _humanId,
      'roundNumber': _roundNumber,
      'trickNumber': _trickNumber,
      'leadPlayerId': _leadPlayerId,
      'turnPlayerId': _turnPlayerId,
      'turnReadyAt': _turnReadyAt?.millisecondsSinceEpoch,
      'turnEndsAt': _turnEndsAt?.millisecondsSinceEpoch,
      'currentTrick': _currentTrick
          .map(
            (play) => {
              ...play,
              'card': Map<String, dynamic>.from(play['card'] as Map),
            },
          )
          .toList(),
      'trickResults': _trickResults
          .map(
            (result) => {
              ...result,
              'winningCard': Map<String, dynamic>.from(
                result['winningCard'] as Map,
              ),
              'plays': (result['plays'] as List)
                  .map(
                    (play) => {
                      ...Map<String, dynamic>.from(play as Map),
                      'card': Map<String, dynamic>.from(play['card'] as Map),
                    },
                  )
                  .toList(),
            },
          )
          .toList(),
      'lastRoundPoints': _lastRoundPoints,
      'matchWinnerId': _matchWinnerId,
      'matchWinnerTeam': null,
      'teamScores': List<int>.from(_teamScores),
      'boards': null,
      'roundTeamPoints': [0, 0],
      'suddenDeath': _suddenDeath,
      'roundWinnerId': _roundWinnerId,
      'redealCount': _redealCount,
    };
  }

  void _publish() {
    if (!_disposed && !_stateController.isClosed) {
      _stateController.add(_view());
    }
  }

  void _schedule(Duration duration, void Function() callback) {
    _phaseTimer?.cancel();
    _phaseTimer = Timer(duration, () {
      _phaseTimer = null;
      if (!_disposed) callback();
    });
  }

  @override
  Future<void> dispose() async {
    _disposed = true;
    _phaseTimer?.cancel();
    _clockTimer?.cancel();
    if (!_stateController.isClosed) await _stateController.close();
    if (!_roomClosedController.isClosed) await _roomClosedController.close();
  }
}

class _LocalPlayer {
  _LocalPlayer({
    required this.id,
    required this.name,
    required this.seatIndex,
    required this.teamId,
  });

  final String id;
  final String name;
  final int seatIndex;
  final int? teamId;
  final List<Map<String, dynamic>> hand = [];
  int score = 0;
}

class _DealBatch {
  const _DealBatch(this.playerId, this.count);

  final String playerId;
  final int count;
}
