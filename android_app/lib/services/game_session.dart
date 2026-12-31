import 'package:flutter/foundation.dart';

import '../game/progress.dart';
import '../game/room.dart';
import '../game/social.dart';

/// A seat at a table, whether the server runs the table or this phone does.
abstract interface class GameSession {
  /// The table as it is now, or null when this player is not at one.
  ValueListenable<Room?> get room;

  /// False while a lost connection is being restored.
  ValueListenable<bool> get isConnected;

  /// What the match just finished was worth. Null until it is known, and for good
  /// when nobody keeps records.
  ValueListenable<MatchProgress?> get progress;

  /// Null for guests, and until it is known.
  ValueListenable<Friends?> get friends;

  /// Tells the player why their table is gone, when it was not their own doing.
  Stream<String> get closures;

  Future<void> chooseSeat(int seatIndex);

  /// Seats another player opposite this one, which makes them a team in 2v2.
  Future<void> choosePartner(String playerId);
  Future<void> setScoringMode(String scoringMode);
  Future<void> startRoom();
  Future<void> closeRoom();
  Future<void> leaveRoom();
  Future<void> playCard(String cardId, {String? boardId});
  Future<void> cutDeck(int? cutCount);
  Future<void> reassembleDeck();
  Future<void> startNextRound();
  Future<void> rematch();

  /// Asks someone at the same table to be friends.
  Future<void> addFriend(String playerId);
}
