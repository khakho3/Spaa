import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:ghanaian_spa/game/progress.dart';
import 'package:ghanaian_spa/game/room.dart';
import 'package:ghanaian_spa/game/social.dart';
import 'package:ghanaian_spa/services/game_session.dart';

/// A table that stands still and writes down what it was asked to do.
class FakeSession implements GameSession {
  FakeSession(Json table, {MatchProgress? progress})
    : room = ValueNotifier(Room.fromJson(table)),
      progress = ValueNotifier(progress);

  final List<String> moves = [];

  @override
  final ValueNotifier<Room?> room;
  @override
  final ValueNotifier<MatchProgress?> progress;
  @override
  final ValueListenable<bool> isConnected = ValueNotifier(true);
  @override
  final ValueNotifier<Friends?> friends = ValueNotifier(null);
  @override
  Stream<String> get closures => const Stream.empty();

  @override
  Future<void> chooseSeat(int seatIndex) async => moves.add('seat $seatIndex');
  @override
  Future<void> choosePartner(String playerId) async =>
      moves.add('partner $playerId');
  @override
  Future<void> setScoringMode(String scoringMode) async =>
      moves.add('mode $scoringMode');
  @override
  Future<void> startRoom() async => moves.add('start');
  @override
  Future<void> closeRoom() async => moves.add('close');
  @override
  Future<void> leaveRoom() async => moves.add('leave');
  @override
  Future<void> playCard(String cardId, {String? boardId}) async =>
      moves.add('play $cardId');
  @override
  Future<void> cutDeck(int? cutCount) async => moves.add('cut $cutCount');
  @override
  Future<void> reassembleDeck() async => moves.add('reassemble');
  @override
  Future<void> startNextRound() async => moves.add('next round');
  @override
  Future<void> rematch() async => moves.add('rematch');
  @override
  Future<void> addFriend(String playerId) async =>
      moves.add('friend $playerId');
}

/// A 2v2 table that is waiting to start. The names sit in seat order.
Json waitingTeamTable(List<String?> names, {String me = 'You'}) => {
  'roomCode': 'ABCDE',
  'hostId': names.first,
  'myPlayerId': me,
  'phase': 'WAITING_FOR_PLAYERS',
  'scoringMode': 'TEAM_2V2',
  'maxPlayers': 4,
  'targetScore': 10,
  'turnTimerSeconds': 12,
  'players': [
    for (final (seat, name) in names.indexed)
      if (name != null)
        {
          'id': name,
          'name': name,
          'seatIndex': seat,
          'teamId': seat % 2,
          'connected': true,
        },
  ],
};
