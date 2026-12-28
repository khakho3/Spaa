import 'dart:async';

/// Shared contract used by the match UI for both online and local matches.
abstract interface class GameSession {
  Stream<Map<String, dynamic>> get states;
  Stream<String> get roomClosures;

  Future<void> chooseSeat(int seatIndex);
  Future<void> setScoringMode(String scoringMode);
  Future<void> startRoom();
  Future<void> closeRoom();
  Future<void> leaveRoom();
  Future<void> playCard(String cardId, {String? boardId});
  Future<void> cutDeck(int? cutCount);
  Future<void> reassembleDeck();
  Future<void> startNextRound();
  Future<void> dispose();
}
