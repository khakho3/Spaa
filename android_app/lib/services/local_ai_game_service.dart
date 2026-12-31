import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';

import '../game/ai.dart';
import '../game/cards.dart';
import '../game/game_clock.dart';
import '../game/progress.dart';
import '../game/room.dart';
import '../game/social.dart';
import 'game_server_service.dart' show GameServerException;
import 'game_session.dart';

const int _me = 0;

/// The same pauses as backend/src/game/timing.ts.
const _shuffleTime = Duration(seconds: 10);
const _cutTime = Duration(milliseconds: 850);
const _joinTime = Duration(milliseconds: 900);
const _dealLeadIn = Duration(milliseconds: 350);
const _dealTime = Duration(milliseconds: 850);
const _dealSettle = Duration(milliseconds: 650);
const _cardFlight = Duration(seconds: 2);
const _trickReview = Duration(milliseconds: 2250);
const _aiDeckAction = Duration(milliseconds: 900);

class _Seat {
  _Seat(this.index, {required this.teamId})
    : id = index == _me ? 'me' : 'ai:$index',
      name = switch (index) {
        _me => 'You',
        1 => 'Spa AI',
        _ => 'Spa AI $index',
      };

  final int index;
  final int? teamId;
  final String id;
  final String name;
  List<SpaCard> hand = [];
  int score = 0;

  int roundsWon = 0;
  int dry6 = 0;
  int dry7 = 0;
  int chains = 0;
  int bestRound = 0;

  bool get isAi => index != _me;
}

/// The one table everybody shares, or one of the two in a 2v2 round.
class _Table {
  _Table(this.boardId, this.order, this.turn);

  final String boardId;

  /// Seats in playing order, which is anticlockwise.
  final List<int> order;
  int turn;
  int trickNumber = 1;
  List<Play> plays = [];
  List<Trick> tricks = [];
  String phase = 'TRICK_PLAY';

  /// Set while a card is in the air and nobody may play.
  int? readyAt;
  Timer? timer;

  bool get isDone => phase == 'WAITING_FOR_OTHER_BOARD';
  int after(int seat) => order[(order.indexOf(seat) + 1) % order.length];
}

/// A match against the AI on this phone alone: no account and no connection. It
/// follows backend/src/game/rules.ts and describes the table in the same words,
/// so the match screen cannot tell the two apart.
class LocalAiGameService implements GameSession {
  LocalAiGameService({
    required this.targetScore,
    required int playerCount,
    bool isTeamGame = false,
    this.difficulty = AiDifficulty.streetPro,
    this.aces = AceRule.noSpade,
    math.Random? random,
  }) : _random = random ?? math.Random.secure(),
       _isTeamGame = isTeamGame && playerCount == 4,
       _seats = [
         for (var seat = 0; seat < playerCount; seat++)
           _Seat(
             seat,
             teamId: isTeamGame && playerCount == 4 ? seat % 2 : null,
           ),
       ] {
    _shuffle(dealer: _me);
  }

  final int targetScore;
  final AiDifficulty difficulty;
  final AceRule aces;
  final bool _isTeamGame;
  final math.Random _random;
  final List<_Seat> _seats;
  final _room = ValueNotifier<Room?>(null);

  RoomPhase _phase = RoomPhase.shuffling;
  Timer? _deckTimer;
  List<SpaCard> _deck = [];
  int _dealer = _me;
  int? _cutCount;
  int? _shuffleEndsAt;
  List<({int seat, int cards})> _packets = const [];
  int _dealt = 0;
  bool _dealFinalizing = false;
  int _redealCount = 0;
  List<_Table> _tables = [];

  int _matchStartedAt = GameClock.now();
  int _roundNumber = 0;
  int _lastRoundPoints = 0;
  int? _roundWinner;
  int? _matchWinner;
  int? _matchWinnerTeam;
  bool _suddenDeath = false;
  List<int> _teamScores = [0, 0];
  List<int> _roundTeamPoints = [0, 0];

  @override
  ValueListenable<Room?> get room => _room;
  @override
  final ValueListenable<bool> isConnected = ValueNotifier(true);
  @override
  final ValueListenable<MatchProgress?> progress = ValueNotifier(null);
  @override
  final ValueListenable<Friends?> friends = ValueNotifier(null);
  @override
  Stream<String> get closures => const Stream.empty();

  int get _cutter => (_dealer + 1) % _seats.length;

  // Before the first card: shuffle, cut, join, deal.

  void _shuffle({required int dealer}) {
    _dealer = dealer;
    _deck = deckCards(aces)..shuffle(_random);
    _cutCount = null;
    _tables = [];
    for (final seat in _seats) {
      seat.hand = [];
    }
    _phase = RoomPhase.shuffling;
    _shuffleEndsAt = GameClock.now() + _shuffleTime.inMilliseconds;
    _nextStep(_shuffleTime, () {
      _phase = RoomPhase.cutDeck;
      if (_cutter == _me) return;
      // The AI sometimes taps the deck and leaves it as it is.
      final cut = _random.nextInt(100) < 20
          ? null
          : 1 + _random.nextInt(_deck.length - 1);
      _nextStep(_aiDeckAction, () => _cut(cut));
    });
    _publish();
  }

  void _cut(int? cutCount) {
    _cutCount = cutCount;
    _phase = RoomPhase.cuttingDeck;
    _nextStep(_cutTime, () {
      if (cutCount == null) {
        _deal();
        return;
      }
      _phase = RoomPhase.reassembleDeck;
      if (_dealer != _me) _nextStep(_aiDeckAction, _join);
    });
  }

  void _join() {
    // The remaining packet goes on top of the one that was lifted off.
    final cutCount = _cutCount!;
    _deck = [..._deck.skip(cutCount), ..._deck.take(cutCount)];
    _phase = RoomPhase.reassemblingDeck;
    _nextStep(_joinTime, _deal);
  }

  void _deal() {
    final count = _seats.length;
    int? leaderAmong(List<int> seats) => [
      for (var step = 1; step <= count; step++) (_dealer - step) % count,
    ].where(seats.contains).firstOrNull;

    if (_isTeamGame) {
      _tables = [
        for (final (index, order) in const [
          [1, 0],
          [3, 2],
        ].indexed)
          _Table('BOARD_${index + 1}', order, leaderAmong(order)!),
      ];
      // One table gets all its cards before the other, from the same deck.
      _packets = [
        for (final table in _tables)
          for (final cards in const [3, 2])
            for (final seat in table.order.reversed) (seat: seat, cards: cards),
      ];
    } else {
      final order = [for (var seat = count - 1; seat >= 0; seat--) seat];
      _tables = [_Table('', order, leaderAmong(order)!)];
      // The cutter gets the first packet, and dealing runs clockwise.
      _packets = [
        for (final cards in const [3, 2])
          for (var step = 1; step <= count; step++)
            (seat: (_dealer + step) % count, cards: cards),
      ];
    }
    _dealt = 0;
    _dealFinalizing = false;
    _phase = RoomPhase.dealing;
    _nextStep(_dealLeadIn, _dealPacket);
  }

  void _dealPacket() {
    final (:seat, :cards) = _packets[_dealt];
    _seats[seat].hand.addAll(_deck.take(cards));
    _deck.removeRange(0, cards);
    _dealt++;
    if (_dealt < _packets.length) {
      _nextStep(_dealTime, _dealPacket);
      return;
    }
    if (_seats.any((seat) => needsRedeal(seat.hand))) {
      _redealCount++;
      _shuffle(dealer: _dealer);
      return;
    }
    for (final seat in _seats) {
      seat.hand.sort(
        (a, b) =>
            a.suit == b.suit ? a.rank - b.rank : a.suit.index - b.suit.index,
      );
    }
    _dealFinalizing = true;
    _nextStep(_dealSettle, () {
      _phase = RoomPhase.trickPlay;
      _roundNumber++;
      _tables.forEach(_letAiPlay);
    });
  }

  // The round itself.

  void _letAiPlay(_Table table) {
    final seat = _seats[table.turn];
    if (!seat.isAi) return;
    int needed(_Seat seat) => math.max(
      1,
      targetScore -
          (seat.teamId == null ? seat.score : _teamScores[seat.teamId!]),
    );
    final start = table.order.indexOf(seat.index);
    final card = chooseCard(
      AiView(
        hand: seat.hand,
        plays: table.plays,
        trickNumber: table.trickNumber,
        tricks: table.tricks,
        turnOrder: [
          for (var step = 0; step < table.order.length; step++)
            _seats[table.order[(start + step) % table.order.length]].id,
        ],
        pointsNeeded: {for (final seat in _seats) seat.id: needed(seat)},
        aces: aces,
        otherSeenCards: [
          for (final other in _tables)
            if (other != table) ...[
              for (final trick in other.tricks)
                for (final play in trick.plays) play.card,
              for (final play in other.plays) play.card,
            ],
        ],
      ),
      difficulty,
      _random,
    );
    _play(table, seat, card);
  }

  void _play(_Table table, _Seat seat, SpaCard card) {
    seat.hand = [
      for (final held in seat.hand)
        if (held != card) held,
    ];
    table.plays = [
      ...table.plays,
      Play(playerId: seat.id, playerName: seat.name, card: card),
    ];
    if (table.plays.length < table.order.length) {
      table.turn = table.after(seat.index);
      table.readyAt = GameClock.now() + _cardFlight.inMilliseconds;
      table.timer = Timer(_cardFlight, () {
        table.readyAt = null;
        _letAiPlay(table);
        _publish();
      });
      return;
    }

    final best = leadingPlay(table.plays)!;
    final winner = _seats.firstWhere((seat) => seat.id == best.playerId);
    final isLast = table.trickNumber == tricksPerRound;
    final trickFour = table.tricks.lastOrNull;
    final award = isLast
        ? lastTrickAward(
            best.card.rank,
            trickFour?.winnerId == winner.id ? trickFour?.bestCard?.rank : null,
          )
        : (points: 0, chainBonus: 0, comboName: null);
    table.tricks = [
      ...table.tricks,
      Trick(
        trickNumber: table.trickNumber,
        winnerId: winner.id,
        winnerName: winner.name,
        plays: table.plays,
        winningCard: best.card,
        points: award.points,
        chainBonus: award.chainBonus,
        comboName: award.comboName,
      ),
    ];
    table.phase = 'TRICK_RESOLVING';
    if (isLast) _recordWin(winner, best.card.rank, award);
    table.timer = Timer(_trickReview, () {
      _clearTrick(table, winner.index);
      _publish();
    });
  }

  void _recordWin(_Seat winner, int rank, TrickAward award) {
    winner.score += award.points;
    winner.roundsWon++;
    winner.bestRound = math.max(winner.bestRound, award.points);
    if (rank == 6) winner.dry6++;
    if (rank == 7) winner.dry7++;
    if (award.chainBonus > 0) winner.chains++;
  }

  void _clearTrick(_Table table, int winner) {
    table.plays = [];
    if (table.trickNumber < tricksPerRound) {
      table
        ..trickNumber += 1
        ..turn = winner
        ..phase = 'TRICK_PLAY';
      _letAiPlay(table);
      return;
    }
    table.phase = 'WAITING_FOR_OTHER_BOARD';
    if (_tables.every((table) => table.isDone)) _finishRound();
  }

  void _finishRound() {
    final results = [for (final table in _tables) table.tricks.last];
    int seatOf(Trick trick) =>
        _seats.indexWhere((seat) => seat.id == trick.winnerId);

    if (!_isTeamGame) {
      final winner = seatOf(results.single);
      _lastRoundPoints = results.single.points;
      _roundWinner = winner;
      _endRound(isDecided: _seats[winner].score >= targetScore);
      return;
    }

    _roundTeamPoints = [0, 0];
    for (final trick in results) {
      _roundTeamPoints[_seats[seatOf(trick)].teamId!] += trick.points;
    }
    _teamScores = [
      for (final team in const [0, 1])
        _teamScores[team] + _roundTeamPoints[team],
    ];
    _lastRoundPoints = _roundTeamPoints[0] + _roundTeamPoints[1];
    // The best win of the better team deals next; after a tie the dealer stays.
    final [a, b] = _roundTeamPoints;
    final wins = [
      for (final trick in results)
        if (a != b && _seats[seatOf(trick)].teamId == (a > b ? 0 : 1)) trick,
    ]..sort((a, b) => b.points - a.points);
    _roundWinner = wins.isEmpty ? _dealer : seatOf(wins.first);

    final [scoreA, scoreB] = _teamScores;
    final isTied = scoreA == scoreB;
    final hasReached = math.max(scoreA, scoreB) >= targetScore;
    if (!isTied) _matchWinnerTeam = scoreA > scoreB ? 0 : 1;
    _endRound(isDecided: !isTied && (hasReached || _suddenDeath));
    if (isTied && hasReached) _suddenDeath = true;
  }

  void _endRound({required bool isDecided}) {
    _phase = isDecided ? RoomPhase.matchOver : RoomPhase.roundOver;
    if (isDecided) {
      _matchWinner = _roundWinner;
    } else {
      _matchWinnerTeam = null;
    }
  }

  void _nextStep(Duration delay, void Function() step) {
    _deckTimer?.cancel();
    _deckTimer = Timer(delay, () {
      step();
      _publish();
    });
  }

  // The player's own moves.

  @override
  Future<void> cutDeck(int? cutCount) async {
    _require(_phase == RoomPhase.cutDeck && _cutter == _me);
    _require(cutCount == null || (cutCount > 0 && cutCount < _deck.length));
    _cut(cutCount);
    _publish();
  }

  @override
  Future<void> reassembleDeck() async {
    _require(_phase == RoomPhase.reassembleDeck && _dealer == _me);
    _join();
    _publish();
  }

  @override
  Future<void> playCard(String cardId, {String? boardId}) async {
    final table = _tables
        .where((table) => table.order.contains(_me))
        .firstOrNull;
    _require(
      _phase == RoomPhase.trickPlay &&
          table != null &&
          table.phase == 'TRICK_PLAY' &&
          table.readyAt == null &&
          table.turn == _me,
    );
    final card = legalCards(
      _seats[_me].hand,
      table!.plays,
    ).where((card) => card.id == cardId).firstOrNull;
    _require(card != null, 'Play a card in the suit that was led.');
    _play(table, _seats[_me], card!);
    _publish();
  }

  @override
  Future<void> startNextRound() async {
    _require(_phase == RoomPhase.roundOver);
    _redealCount = 0;
    _roundTeamPoints = [0, 0];
    _shuffle(dealer: _roundWinner!);
  }

  /// The AI opponents have no friends list.
  @override
  Future<void> addFriend(String playerId) async {}

  @override
  Future<void> rematch() async {
    _require(_phase == RoomPhase.matchOver);
    for (final seat in _seats) {
      seat
        ..score = 0
        ..roundsWon = 0
        ..dry6 = 0
        ..dry7 = 0
        ..chains = 0
        ..bestRound = 0;
    }
    _matchStartedAt = GameClock.now();
    _roundNumber = 0;
    _redealCount = 0;
    _lastRoundPoints = 0;
    _matchWinner = null;
    _matchWinnerTeam = null;
    _suddenDeath = false;
    _teamScores = [0, 0];
    _roundTeamPoints = [0, 0];
    _shuffle(dealer: _roundWinner!);
  }

  @override
  Future<void> leaveRoom() async {
    _deckTimer?.cancel();
    for (final table in _tables) {
      table.timer?.cancel();
    }
    _room.value = null;
  }

  @override
  Future<void> closeRoom() => leaveRoom();

  // A table against the AI has no lobby, so these are never needed.
  @override
  Future<void> chooseSeat(int seatIndex) async {}
  @override
  Future<void> choosePartner(String playerId) async {}
  @override
  Future<void> setScoringMode(String scoringMode) async {}
  @override
  Future<void> startRoom() async {}

  void _require(bool allowed, [String reason = 'That move is not open now.']) {
    if (!allowed) throw GameServerException(reason, code: 'NOT_ALLOWED');
  }

  // What the match screen sees.

  void _publish() {
    final single = _isTeamGame ? null : _tables.firstOrNull;
    final isPlaying = _phase == RoomPhase.trickPlay;
    final lastPacket = _phase == RoomPhase.dealing && _dealt > 0
        ? _packets[_dealt - 1]
        : null;
    _room.value = Room.fromJson({
      'localGame': true,
      'gameMode': 'AI',
      'hostId': _seats[_me].id,
      'myPlayerId': _seats[_me].id,
      'phase': isPlaying && single?.phase == 'TRICK_RESOLVING'
          ? RoomPhase.trickResolving.code
          : _phase.code,
      'scoringMode': _isTeamGame ? 'TEAM_2V2' : 'INDIVIDUAL',
      'maxPlayers': _seats.length,
      'targetScore': targetScore,
      ...aces.toJson(),
      'roundNumber': _roundNumber,
      'roundWinnerId': _idOf(_roundWinner),
      'lastRoundPoints': _lastRoundPoints,
      'matchWinnerId': _idOf(_matchWinner),
      'matchWinnerTeam': _matchWinnerTeam,
      'suddenDeath': _suddenDeath,
      'teamScores': _teamScores,
      'roundTeamPoints': _roundTeamPoints,
      'redealCount': _redealCount,
      'shufflerId': _idOf(_dealer),
      'cutterId': _idOf(_cutter),
      'cutCount': _cutCount,
      'shuffleEndsAt': _shuffleEndsAt,
      'dealIndex': _dealt,
      'dealTotal': _packets.length,
      'dealFinalizing': _dealFinalizing,
      'dealSequenceNumber': _dealt,
      'lastDealtPlayerId': _idOf(lastPacket?.seat),
      'lastDealtBatchSize': lastPacket?.cards,
      'players': [
        for (final seat in _seats)
          {
            'id': seat.id,
            'name': seat.name,
            'seatIndex': seat.index,
            'teamId': seat.teamId,
            'connected': true,
            'score': seat.score,
            'cardCount': seat.hand.length,
            'hand': seat.isAi
                ? null
                : [for (final card in seat.hand) card.toJson()],
          },
      ],
      if (single != null) ...{
        'trickNumber': single.trickNumber,
        'turnPlayerId': isPlaying ? _idOf(single.turn) : null,
        'turnReadyAt': single.readyAt,
        'currentTrick': _plays(single),
        'trickResults': _tricks(single),
      },
      if (_isTeamGame && _tables.isNotEmpty)
        'boards': {
          for (final table in _tables)
            table.boardId: {
              'boardId': table.boardId,
              'playerIds': [
                for (final seat in table.order.reversed) _idOf(seat),
              ],
              'phase': table.phase,
              'currentTurnPlayerId': _idOf(table.turn),
              'trickNumber': table.trickNumber,
              'turnReadyAt': table.readyAt,
              'currentTrick': _plays(table),
              'roundTricks': _tricks(table),
            },
        },
      if (_phase == RoomPhase.matchOver) ...{
        'rematch': {
          'votes': const <String>[],
          'needed': [_seats[_me].id],
        },
        'matchReport': {
          'rounds': _roundNumber,
          'durationSeconds': (GameClock.now() - _matchStartedAt) ~/ 1000,
          'players': [
            for (final seat in _seats)
              {
                'playerId': seat.id,
                'name': seat.name,
                'roundsWon': seat.roundsWon,
                'dry6': seat.dry6,
                'dry7': seat.dry7,
                'chains': seat.chains,
                'bestRound': seat.bestRound,
              },
          ],
        },
      },
    });
  }

  String? _idOf(int? seat) => seat == null ? null : _seats[seat].id;
  List<Json> _plays(_Table table) => [
    for (final play in table.plays) play.toJson(),
  ];
  List<Json> _tricks(_Table table) => [
    for (final trick in table.tricks) trick.toJson(),
  ];
}
