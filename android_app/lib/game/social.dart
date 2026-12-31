/// Friends and tournaments, as the game server sends them.
library;

import 'room.dart' show AceRule, Json;

int? _maybeInt(Object? value) => value is num ? value.toInt() : null;
int _int(Object? value) => _maybeInt(value) ?? 0;
String _text(Object? value) => value is String ? value : '';
List<T> _list<T>(Object? value, T Function(Json) read) => [
  if (value is List)
    for (final item in value)
      if (item is Map) read(Json.from(item)),
];
List<int> _pair(Object? value) => value is List && value.length >= 2
    ? [_int(value[0]), _int(value[1])]
    : const [0, 0];

class Person {
  Person.fromJson(Json json)
    : id = _text(json['id']),
      name = _text(json['name']),
      isOnline = json['online'] == true;

  final String id;
  final String name;

  /// Only known for friends.
  final bool isOnline;
}

class Friends {
  Friends.fromJson(Json json)
    : code = _text(json['code']),
      friends = _list(json['friends'], Person.fromJson),
      incoming = _list(json['incoming'], Person.fromJson),
      outgoing = _list(json['outgoing'], Person.fromJson);

  static const codeLength = 6;

  /// What someone else types to send this player a request.
  final String code;
  final List<Person> friends;

  /// Waiting for this player's answer.
  final List<Person> incoming;

  /// Waiting for the other person's answer.
  final List<Person> outgoing;

  bool hasAsked(String id) => incoming.any((person) => person.id == id);
  bool knows(String id) =>
      [...friends, ...outgoing].any((person) => person.id == id);
}

enum TournamentPhase { lobby, playing, finished }

TournamentPhase _phase(Object? code) => switch (code) {
  'PLAYING' => TournamentPhase.playing,
  'FINISHED' => TournamentPhase.finished,
  _ => TournamentPhase.lobby,
};

class TournamentPlayer {
  TournamentPlayer.fromJson(Json json)
    : id = _text(json['id']),
      name = _text(json['name']),
      teamId = _int(json['teamId']),
      connected = json['connected'] == true;

  final String id;
  final String name;
  final int teamId;
  final bool connected;
}

class TournamentMatch {
  TournamentMatch.fromJson(Json json)
    : teamIds = _pair(json['teamIds']),
      scores = _pair(json['scores']),
      winnerTeamId = _maybeInt(json['winnerTeamId']);

  final List<int> teamIds;
  final List<int> scores;
  final int? winnerTeamId;

  bool wasLostBy(int teamId) =>
      winnerTeamId != null &&
      winnerTeamId != teamId &&
      teamIds.contains(teamId);
}

class TournamentRound {
  TournamentRound.fromJson(Json json)
    : name = _text(json['name']),
      matches = _list(json['matches'], TournamentMatch.fromJson),
      byeTeamId = _maybeInt(json['byeTeamId']);

  final String name;
  final List<TournamentMatch> matches;

  /// The team that goes through without playing.
  final int? byeTeamId;
}

/// Where this player is in a tournament.
enum Standing { lobby, playing, waiting, out, champion }

class Tournament {
  Tournament.fromJson(Json json)
    : code = _text(json['code']),
      hostId = _text(json['hostId']),
      myPlayerId = _text(json['myPlayerId']),
      phase = _phase(json['phase']),
      targetScore = _int(json['targetScore']),
      aces = AceRule.fromJson(json),
      minPlayers = _int(json['minPlayers']),
      maxPlayers = _int(json['maxPlayers']),
      players = _list(json['players'], TournamentPlayer.fromJson),
      rounds = _list(json['rounds'], TournamentRound.fromJson),
      nextRoundAt = _maybeInt(json['nextRoundAt']),
      championTeamId = _maybeInt(json['championTeamId']),
      myRoomCode = json['myRoomCode'] as String?,
      serverTime = _maybeInt(json['serverTime']);

  final String code;
  final String hostId;
  final String myPlayerId;
  final TournamentPhase phase;
  final int targetScore;
  final AceRule aces;
  final int minPlayers;
  final int maxPlayers;
  final List<TournamentPlayer> players;
  final List<TournamentRound> rounds;
  final int? nextRoundAt;
  final int? championTeamId;

  /// The table this player should be sitting at now.
  final String? myRoomCode;
  final int? serverTime;

  bool get isHost => hostId == myPlayerId;
  int get myTeam =>
      players.where((player) => player.id == myPlayerId).firstOrNull?.teamId ??
      -1;

  /// "You & Kofi". The player on this phone always comes first.
  String teamLabel(int teamId) {
    final names = [
      for (final player in players)
        if (player.teamId == teamId && player.id != myPlayerId) player.name,
    ];
    return [if (teamId == myTeam) 'You', ...names].join(' & ');
  }

  Standing get standing {
    if (phase == TournamentPhase.lobby) return Standing.lobby;
    if (championTeamId == myTeam) return Standing.champion;
    final isOut = rounds.any(
      (round) => round.matches.any((match) => match.wasLostBy(myTeam)),
    );
    if (isOut) return Standing.out;
    return myRoomCode == null ? Standing.waiting : Standing.playing;
  }

  /// Why the host cannot start yet, or null when everything is ready.
  String? get startProblem {
    final missing = minPlayers - players.length;
    if (missing > 0) {
      return '$missing more ${missing == 1 ? 'player' : 'players'} needed';
    }
    if (players.length.isOdd) return 'One player still needs a partner';
    return players.every((player) => player.connected)
        ? null
        : 'Waiting for someone to reconnect';
  }
}

/// What someone sees of a tournament before they join it.
class TournamentPreview {
  TournamentPreview.fromJson(Json json)
    : code = _text(json['code']),
      hostName = _text(json['hostName']),
      phase = _phase(json['phase']),
      targetScore = _int(json['targetScore']),
      aces = AceRule.fromJson(json),
      playerCount = _int(json['playerCount']),
      maxPlayers = _int(json['maxPlayers']),
      isMember = json['isMember'] == true;

  final String code;
  final String hostName;
  final TournamentPhase phase;
  final int targetScore;
  final AceRule aces;
  final int playerCount;
  final int maxPlayers;

  /// Already has a place, and may come back to it.
  final bool isMember;

  bool get isOpen => phase == TournamentPhase.lobby;
  bool get canJoin => isMember || (isOpen && playerCount < maxPlayers);
}
