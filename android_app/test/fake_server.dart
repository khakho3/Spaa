import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:ghanaian_spa/game/progress.dart';
import 'package:ghanaian_spa/game/room.dart';
import 'package:ghanaian_spa/game/social.dart';
import 'package:ghanaian_spa/services/game_server_service.dart';

/// A game server that writes down what it was asked to do.
class FakeServer implements GameServerService {
  FakeServer({Json? tournament, Json? friends, Json? room})
    : tournament = ValueNotifier(
        tournament == null ? null : Tournament.fromJson(tournament),
      ),
      friends = ValueNotifier(
        friends == null ? null : Friends.fromJson(friends),
      ),
      room = ValueNotifier(room == null ? null : Room.fromJson(room));

  final List<String> asked = [];
  final closed = StreamController<String>.broadcast(sync: true);

  @override
  final ValueNotifier<Tournament?> tournament;
  @override
  final ValueNotifier<Friends?> friends;
  @override
  final ValueNotifier<Room?> room;
  @override
  final ValueListenable<bool> isConnected = ValueNotifier(true);
  @override
  final ValueListenable<MatchProgress?> progress = ValueNotifier(null);
  @override
  Stream<String> get closures => closed.stream;

  @override
  Future<void> refreshFriends() async {}
  @override
  Future<void> chooseTournamentPartner(String playerId) async =>
      asked.add('partner $playerId');
  @override
  Future<void> startTournament() async => asked.add('start');
  @override
  Future<void> leaveTournament() async => asked.add('leave');
  @override
  Future<void> goToMyTable() async => asked.add('table');
  @override
  Future<void> addFriend(String playerId) async => asked.add('add $playerId');
  @override
  Future<void> sendFriendRequest(String code) async => asked.add('send $code');
  @override
  Future<void> answerFriendRequest(String playerId, bool accept) async =>
      asked.add('${accept ? 'accept' : 'decline'} $playerId');
  @override
  Future<void> removeFriend(String playerId) async =>
      asked.add('remove $playerId');

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// A tournament seen by the player "You". The names sit in teams of two.
Json tournamentOf(
  List<String> names, {
  String phase = 'LOBBY',
  String host = 'You',
  List<Json> rounds = const [],
  int? champion,
  String? myRoomCode,
  int? nextRoundAt,
}) => {
  'code': 'CUP42',
  'hostId': host,
  'myPlayerId': 'You',
  'phase': phase,
  'targetScore': 10,
  'includeAces': true,
  'includeAceOfSpades': false,
  'turnTimerSeconds': 12,
  'minPlayers': 4,
  'maxPlayers': 16,
  'players': [
    for (final (index, name) in names.indexed)
      {
        'id': name,
        'name': name,
        'connected': true,
        'left': false,
        'teamId': index ~/ 2,
      },
  ],
  'rounds': rounds,
  'nextRoundAt': nextRoundAt,
  'championTeamId': champion,
  'myRoomCode': myRoomCode,
};

Json matchOf(int first, int second, List<int> scores, [int? winner]) => {
  'teamIds': [first, second],
  'scores': scores,
  'winnerTeamId': winner,
};
