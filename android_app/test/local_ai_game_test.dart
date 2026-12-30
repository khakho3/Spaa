import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:ghanaian_spa/game/cards.dart';
import 'package:ghanaian_spa/game/game_clock.dart';
import 'package:ghanaian_spa/game/room.dart';
import 'package:ghanaian_spa/game/table_view.dart';
import 'package:ghanaian_spa/services/game_server_service.dart';
import 'package:ghanaian_spa/services/local_ai_game_service.dart';

void main() {
  final phoneClock = GameClock.deviceTime;
  tearDown(() => GameClock.deviceTime = phoneClock);

  LocalAiGameService start(
    WidgetTester tester, {
    int players = 2,
    bool teams = false,
    int target = 6,
    int seed = 1,
  }) {
    GameClock.deviceTime = () =>
        tester.binding.clock.now().millisecondsSinceEpoch;
    return LocalAiGameService(
      targetScore: target,
      playerCount: players,
      isTeamGame: teams,
      random: math.Random(seed),
    );
  }

  /// Makes this phone's moves until the table reaches the wanted state.
  Future<Room> playUntil(
    WidgetTester tester,
    LocalAiGameService game,
    bool Function(Room room) isReached,
  ) async {
    for (var step = 0; step < 6000; step++) {
      final room = game.room.value!;
      if (isReached(room)) return room;
      final view = TableView.of(room);
      if (room.phase == RoomPhase.cutDeck && room.cutterId == 'me') {
        await game.cutDeck(12);
      } else if (room.phase == RoomPhase.reassembleDeck &&
          room.shufflerId == 'me') {
        await game.reassembleDeck();
      } else if (view.myTurn) {
        final card = legalCards(room.me!.hand!, view.plays).first;
        await game.playCard(card.id, boardId: view.board?.boardId);
      } else if (room.phase == RoomPhase.roundOver) {
        await game.startNextRound();
      } else {
        await tester.pump(const Duration(milliseconds: 250));
      }
    }
    fail('The table is stuck in ${game.room.value!.phase}.');
  }

  for (final players in [2, 3, 4]) {
    testWidgets('a match for $players runs to its target', (tester) async {
      final game = start(tester, players: players);
      final end = await playUntil(
        tester,
        game,
        (room) => room.phase == RoomPhase.matchOver,
      );
      final winner = end.playerWith(end.matchWinnerId)!;
      expect(winner.score, greaterThanOrEqualTo(6));
      expect(end.players.where((player) => player.score >= 6), [winner]);
      expect(end.matchReport!.rounds, end.roundNumber);
      expect(
        end.matchReport!.players.fold(
          0,
          (sum, player) => sum + player.roundsWon,
        ),
        end.roundNumber,
      );

      await game.rematch();
      final again = await playUntil(
        tester,
        game,
        (room) => room.phase == RoomPhase.trickPlay,
      );
      expect(again.roundNumber, 1);
      expect(again.players.every((player) => player.score == 0), isTrue);
      await game.leaveRoom();
    });
  }

  testWidgets('2v2 plays two tables at once and adds their points', (
    tester,
  ) async {
    final game = start(tester, players: 4, teams: true, target: 5);
    var room = await playUntil(
      tester,
      game,
      (room) => room.phase == RoomPhase.trickPlay,
    );
    expect(room.boards.map((board) => board.playerIds), [
      ['me', 'ai:1'],
      ['ai:2', 'ai:3'],
    ]);
    room = await playUntil(
      tester,
      game,
      (room) =>
          room.phase == RoomPhase.roundOver ||
          room.phase == RoomPhase.matchOver,
    );
    final points = [0, 0];
    for (final board in room.boards) {
      final last = board.roundTricks.last;
      points[room.playerWith(last.winnerId)!.teamId!] += last.points;
    }
    expect(room.roundTeamPoints, points);
    expect(room.teamScores, points);

    room = await playUntil(
      tester,
      game,
      (room) => room.phase == RoomPhase.matchOver,
    );
    final [a, b] = room.teamScores;
    expect(room.matchWinnerTeam, a > b ? 0 : 1);
    await game.leaveRoom();
  });

  testWidgets('the cut, the deal, and the first lead go round the right way', (
    tester,
  ) async {
    final game = start(tester, players: 4);
    var room = game.room.value!;
    expect([room.shufflerId, room.cutterId], ['me', 'ai:1']);

    final firstPackets = <String?>[];
    room = await playUntil(tester, game, (room) {
      final receiver = room.lastDealtPlayerId;
      if (receiver != null && room.dealIndex == firstPackets.length + 1) {
        firstPackets.add(receiver);
      }
      return room.phase == RoomPhase.trickPlay;
    });
    // Clockwise from the cutter: three cards each, then two.
    const round = ['ai:1', 'ai:2', 'ai:3', 'me'];
    expect(firstPackets, [...round, ...round]);
    expect(needsRedeal(room.me!.hand!), isFalse);

    // The player before the dealer leads, and play runs anticlockwise.
    room = await playUntil(
      tester,
      game,
      (room) => room.trickResults.isNotEmpty,
    );
    expect(room.trickResults.first.plays.map((play) => play.playerId), [
      'ai:3',
      'ai:2',
      'ai:1',
      'me',
    ]);
    await game.leaveRoom();
  });

  testWidgets('a card must follow suit, and nobody may play out of turn', (
    tester,
  ) async {
    // Looks for a turn where some of the hand is not allowed.
    for (var seed = 0; ; seed++) {
      final game = start(tester, seed: seed);
      final room = await playUntil(tester, game, (room) {
        final view = TableView.of(room);
        final hand = room.me!.hand!;
        return room.phase == RoomPhase.roundOver ||
            (view.myTurn && legalCards(hand, view.plays).length < hand.length);
      });
      if (room.phase == RoomPhase.roundOver) {
        await game.leaveRoom();
        continue;
      }
      final legal = legalCards(room.me!.hand!, room.currentTrick);
      final wrong = room.me!.hand!.firstWhere((card) => !legal.contains(card));
      await expectLater(
        game.playCard(wrong.id),
        throwsA(isA<GameServerException>()),
      );
      await game.playCard(legal.first.id);
      await expectLater(
        game.playCard(legal.first.id),
        throwsA(isA<GameServerException>()),
      );
      await game.leaveRoom();
      return;
    }
  });
}
