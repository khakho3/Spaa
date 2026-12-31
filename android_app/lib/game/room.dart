/// What the game server sends, as plain read-only objects. Fields that older
/// servers leave out are nullable or fall back to a quiet default.
library;

typedef Json = Map<String, dynamic>;

int _int(Object? value, [int fallback = 0]) =>
    value is num ? value.toInt() : fallback;
int? _maybeInt(Object? value) => value is num ? value.toInt() : null;
String _text(Object? value, [String fallback = '']) =>
    value is String ? value : fallback;
String? _maybeText(Object? value) => value is String ? value : null;
T? _maybe<T>(Object? value, T Function(Json) read) =>
    value is Map ? read(Json.from(value)) : null;
List<T> _list<T>(Object? value, T Function(Json) read) => [
  if (value is List)
    for (final item in value)
      if (item is Map) read(Json.from(item)),
];
List<String> _texts(Object? value) =>
    value is List ? value.whereType<String>().toList() : const [];
List<int> _scores(Object? value) => value is List && value.length >= 2
    ? [_int(value[0]), _int(value[1])]
    : const [0, 0];

enum Suit {
  spades('SPADES', '♠', 'Spa'),
  hearts('HEARTS', '♥', 'Yet'),
  clubs('CLUBS', '♣', 'Krin'),
  diamonds('DIAMONDS', '♦', 'Kelo');

  const Suit(this.code, this.symbol, this.localName);

  final String code;
  final String symbol;
  final String localName;

  bool get isRed => this == hearts || this == diamonds;

  static Suit parse(Object? code) =>
      values.firstWhere((suit) => suit.code == code, orElse: () => spades);
}

/// Which aces are in the deck.
enum AceRule {
  none(32, 'No aces'),
  noSpade(35, 'No A♠'),
  all(36, 'All aces');

  const AceRule(this.deckSize, this.title);

  /// The usual deck, unless the table says otherwise.
  factory AceRule.fromJson(Json json) => json['includeAces'] == false
      ? none
      : json['includeAceOfSpades'] == true
      ? all
      : noSpade;

  final int deckSize;
  final String title;

  Json toJson() => {
    'includeAces': this != none,
    'includeAceOfSpades': this == all,
  };
}

class SpaCard {
  const SpaCard({required this.id, required this.rank, required this.suit});

  SpaCard.of(this.rank, this.suit) : id = '${rank}_${suit.code}';

  factory SpaCard.fromJson(Json json) => SpaCard(
    id: _text(json['id']),
    rank: _int(json['rank'], 14),
    suit: Suit.parse(json['suit']),
  );

  final String id;
  final int rank;
  final Suit suit;

  String get rankLabel => switch (rank) {
    11 => 'J',
    12 => 'Q',
    13 => 'K',
    14 => 'A',
    _ => '$rank',
  };
  String get label => '$rankLabel${suit.symbol}';

  Json toJson() => {'id': id, 'rank': rank, 'suit': suit.code};

  @override
  bool operator ==(Object other) => other is SpaCard && other.id == id;

  @override
  int get hashCode => id.hashCode;

  @override
  String toString() => label;
}

class Play {
  const Play({
    required this.playerId,
    required this.playerName,
    required this.card,
  });

  Play.fromJson(Json json)
    : playerId = _text(json['playerId']),
      playerName = _text(json['playerName'], 'Player'),
      card = SpaCard.fromJson(Json.from(json['card'] as Map));

  final String playerId;
  final String playerName;
  final SpaCard card;

  Json toJson() => {
    'playerId': playerId,
    'playerName': playerName,
    'card': card.toJson(),
  };
}

class TablePlayer {
  const TablePlayer({
    required this.id,
    required this.name,
    required this.seatIndex,
    this.teamId,
    this.cardCount = 0,
    this.hand,
    this.connected = true,
    this.score = 0,
    this.autopilot = false,
  });

  TablePlayer.fromJson(Json json)
    : id = _text(json['id']),
      name = _text(json['name'], 'Player'),
      seatIndex = _int(json['seatIndex']),
      teamId = _maybeInt(json['teamId']),
      cardCount = _int(json['cardCount']),
      hand = json['hand'] is List
          ? _list(json['hand'], SpaCard.fromJson)
          : null,
      connected = json['connected'] == true,
      score = _int(json['score']),
      autopilot = json['autopilot'] == true;

  final String id;
  final String name;
  final int seatIndex;
  final int? teamId;
  final int cardCount;

  /// Only ever sent for this phone's own player.
  final List<SpaCard>? hand;
  final bool connected;
  final int score;

  /// True while the AI is playing this person's seat.
  final bool autopilot;
}

class Trick {
  const Trick({
    required this.trickNumber,
    required this.winnerId,
    required this.winnerName,
    required this.plays,
    this.winningCard,
    this.points = 0,
    this.chainBonus = 0,
    this.comboName,
  });

  Trick.fromJson(Json json)
    : trickNumber = _int(json['trickNumber'], 1),
      winnerId = _text(json['winnerId']),
      winnerName = _text(json['winnerName'], 'Player'),
      plays = _list(json['plays'], Play.fromJson),
      winningCard = _maybe(json['winningCard'], SpaCard.fromJson),
      points = _int(json['points']),
      chainBonus = _int(json['chainBonus']),
      comboName = _maybeText(json['comboName']);

  final int trickNumber;
  final String winnerId;
  final String winnerName;
  final List<Play> plays;
  final SpaCard? winningCard;
  final int points;
  final int chainBonus;
  final String? comboName;

  Json toJson() => {
    'trickNumber': trickNumber,
    'winnerId': winnerId,
    'winnerName': winnerName,
    'plays': [for (final play in plays) play.toJson()],
    'winningCard': winningCard?.toJson(),
    'points': points,
    'chainBonus': chainBonus,
    'comboName': comboName,
  };

  /// The card that took the trick, worked out from the plays if it was not sent.
  SpaCard? get bestCard =>
      winningCard ??
      plays
          .where((play) => play.playerId == winnerId)
          .map((play) => play.card)
          .firstOrNull;
}

/// One of the two tables of a 2v2 round.
class TeamBoard {
  const TeamBoard({
    required this.boardId,
    required this.playerIds,
    required this.phase,
    required this.currentTurnPlayerId,
    this.trickNumber = 1,
    this.currentTrick = const [],
    this.roundTricks = const [],
    this.turnReadyAt,
    this.turnEndsAt,
  });

  TeamBoard.fromJson(Json json)
    : boardId = _text(json['boardId']),
      playerIds = _texts(json['playerIds']),
      phase = _text(json['phase']),
      currentTurnPlayerId = _text(json['currentTurnPlayerId']),
      trickNumber = _int(json['trickNumber'], 1),
      currentTrick = _list(json['currentTrick'], Play.fromJson),
      roundTricks = _list(json['roundTricks'], Trick.fromJson),
      turnReadyAt = _maybeInt(json['turnReadyAt']),
      turnEndsAt = _maybeInt(json['turnEndsAt']);

  final String boardId;
  final List<String> playerIds;
  final String phase;
  final String currentTurnPlayerId;
  final int trickNumber;
  final List<Play> currentTrick;
  final List<Trick> roundTricks;
  final int? turnReadyAt;
  final int? turnEndsAt;

  bool get isDone => phase == 'WAITING_FOR_OTHER_BOARD';
  String get title => 'Table ${boardId.endsWith('2') ? 2 : 1}';
}

enum RoomPhase {
  waiting('WAITING_FOR_PLAYERS'),
  shuffling('SHUFFLING'),
  cutDeck('CUT_DECK'),
  cuttingDeck('CUTTING_DECK'),
  reassembleDeck('REASSEMBLE_DECK'),
  reassemblingDeck('REASSEMBLING_DECK'),
  dealing('DEALING_CARDS'),
  trickPlay('TRICK_PLAY'),
  trickResolving('TRICK_RESOLVING'),
  roundOver('ROUND_OVER'),
  matchOver('MATCH_OVER');

  const RoomPhase(this.code);

  final String code;

  static RoomPhase parse(Object? code) =>
      values.firstWhere((phase) => phase.code == code, orElse: () => waiting);
}

class MatchReportPlayer {
  MatchReportPlayer.fromJson(Json json)
    : playerId = _text(json['playerId']),
      name = _text(json['name'], 'Player'),
      roundsWon = _int(json['roundsWon']),
      dry6 = _int(json['dry6']),
      dry7 = _int(json['dry7']),
      chains = _int(json['chains']),
      bestRound = _int(json['bestRound']);

  final String playerId;
  final String name;
  final int roundsWon;
  final int dry6;
  final int dry7;
  final int chains;
  final int bestRound;
}

class MatchReport {
  MatchReport.fromJson(Json json)
    : rounds = _int(json['rounds']),
      durationSeconds = _int(json['durationSeconds']),
      players = _list(json['players'], MatchReportPlayer.fromJson);

  final int rounds;
  final int durationSeconds;
  final List<MatchReportPlayer> players;
}

class Rematch {
  Rematch.fromJson(Json json)
    : votes = _texts(json['votes']),
      needed = _texts(json['needed']);

  final List<String> votes;
  final List<String> needed;
}

/// The tournament a match belongs to.
class TournamentTable {
  TournamentTable.fromJson(Json json)
    : code = _text(json['code']),
      roundName = _text(json['roundName']);

  final String code;

  /// For example "Semi-finals".
  final String roundName;
}

class Room {
  Room.fromJson(Json json)
    : roomCode = _text(json['roomCode']),
      hostId = _text(json['hostId']),
      myPlayerId = _text(json['myPlayerId']),
      phase = RoomPhase.parse(json['phase']),
      isAiMatch = json['gameMode'] == 'AI',
      isLocal = json['localGame'] == true,
      isTeamGame = json['scoringMode'] == 'TEAM_2V2',
      maxPlayers = _int(json['maxPlayers'], 2),
      targetScore = _int(json['targetScore'], 10),
      aces = AceRule.fromJson(json),
      turnTimerSeconds = _int(json['turnTimerSeconds']),
      roundNumber = _int(json['roundNumber'], 1),
      roundWinnerId = _maybeText(json['roundWinnerId']),
      matchWinnerId = _maybeText(json['matchWinnerId']),
      matchWinnerTeam = _maybeInt(json['matchWinnerTeam']),
      suddenDeath = json['suddenDeath'] == true,
      teamScores = _scores(json['teamScores']),
      roundTeamPoints = _scores(json['roundTeamPoints']),
      lastRoundPoints = _int(json['lastRoundPoints']),
      redealCount = _int(json['redealCount']),
      dealIndex = _int(json['dealIndex']),
      dealTotal = _int(json['dealTotal']),
      dealFinalizing = json['dealFinalizing'] == true,
      dealSequenceNumber = _int(json['dealSequenceNumber']),
      lastDealtPlayerId = _maybeText(json['lastDealtPlayerId']),
      lastDealtBatchSize = _int(json['lastDealtBatchSize']),
      players = _list(json['players'], TablePlayer.fromJson)
        ..sort((a, b) => a.seatIndex.compareTo(b.seatIndex)),
      boards = json['boards'] is Map
          ? (_list((json['boards'] as Map).values.toList(), TeamBoard.fromJson)
              ..sort((a, b) => a.boardId.compareTo(b.boardId)))
          : const [],
      currentTrick = _list(json['currentTrick'], Play.fromJson),
      trickResults = _list(json['trickResults'], Trick.fromJson),
      trickNumber = _int(json['trickNumber'], 1),
      turnPlayerId = _maybeText(json['turnPlayerId']),
      turnReadyAt = _maybeInt(json['turnReadyAt']),
      turnEndsAt = _maybeInt(json['turnEndsAt']),
      shufflerId = _maybeText(json['shufflerId']),
      cutterId = _maybeText(json['cutterId']),
      cutCount = _maybeInt(json['cutCount']),
      shuffleEndsAt = _maybeInt(json['shuffleEndsAt']),
      actionEndsAt = _maybeInt(json['actionEndsAt']),
      matchReport = _maybe(json['matchReport'], MatchReport.fromJson),
      rematch = _maybe(json['rematch'], Rematch.fromJson),
      tournament = _maybe(json['tournament'], TournamentTable.fromJson),
      serverTime = _maybeInt(json['serverTime']);

  final String roomCode;
  final String hostId;
  final String myPlayerId;
  final RoomPhase phase;
  final bool isAiMatch;

  /// Played on this phone alone, without the server.
  final bool isLocal;
  final bool isTeamGame;
  final int maxPlayers;
  final int targetScore;
  final AceRule aces;

  /// 0 when the table plays without a timer.
  final int turnTimerSeconds;
  final int roundNumber;
  final String? roundWinnerId;
  final String? matchWinnerId;
  final int? matchWinnerTeam;
  final bool suddenDeath;
  final List<int> teamScores;
  final List<int> roundTeamPoints;
  final int lastRoundPoints;
  final int redealCount;
  final int dealIndex;
  final int dealTotal;
  final bool dealFinalizing;
  final int dealSequenceNumber;
  final String? lastDealtPlayerId;
  final int lastDealtBatchSize;

  /// In seat order.
  final List<TablePlayer> players;

  /// Both tables of a 2v2 round, or empty.
  final List<TeamBoard> boards;
  final List<Play> currentTrick;
  final List<Trick> trickResults;
  final int trickNumber;
  final String? turnPlayerId;
  final int? turnReadyAt;
  final int? turnEndsAt;
  final String? shufflerId;
  final String? cutterId;
  final int? cutCount;
  final int? shuffleEndsAt;

  /// When the table stops waiting for a cut, a join, or the next deal.
  final int? actionEndsAt;
  final MatchReport? matchReport;

  /// Null when this table cannot start a rematch.
  final Rematch? rematch;
  final TournamentTable? tournament;

  /// The server's clock when it sent this, for phones whose own clock is wrong.
  final int? serverTime;

  int get deckSize => aces.deckSize;
  bool get isHost => hostId == myPlayerId;
  TablePlayer? get me => playerWith(myPlayerId);
  TablePlayer? playerWith(String? id) =>
      players.where((player) => player.id == id).firstOrNull;
  String nameOf(String? id) => playerWith(id)?.name ?? 'Player';
}
