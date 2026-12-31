import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:ghanaian_spa/game/ai.dart';
import 'package:ghanaian_spa/game/cards.dart';
import 'package:ghanaian_spa/game/room.dart';

Play _play(String player, SpaCard card) =>
    Play(playerId: player, playerName: player, card: card);

void main() {
  test('the last trick pays 3, 2, or 1, and chains add trick 4', () {
    int points(int rank, [int? trickFour]) =>
        lastTrickAward(rank, trickFour).points;
    expect([6, 7, 8, 14].map(points), [3, 2, 1, 1]);
    expect(
      [points(7, 7), points(6, 7), points(7, 6), points(6, 6)],
      [4, 5, 5, 6],
    );
    expect([points(9, 6), points(6, 9)], [1, 3]);
    expect(lastTrickAward(6, 7).comboName, '7-to-6');
    expect(lastTrickAward(6, 6).comboName, 'Double 6');
  });

  test('the deck has 35 cards, 36 with the Ace of Spades, 32 without aces', () {
    for (final rule in AceRule.values) {
      expect(deckCards(rule).toSet(), hasLength(rule.deckSize));
      expect(AceRule.fromJson(rule.toJson()), rule);
    }
    expect(deckCards(AceRule.none).where((card) => card.rank == 14), isEmpty);
    expect(AceRule.fromJson({}), AceRule.noSpade);
  });

  test('a Street Pro saves its 6 and wins as cheaply as it can', () {
    final hand = [
      SpaCard.of(6, Suit.hearts),
      SpaCard.of(12, Suit.hearts),
      SpaCard.of(14, Suit.hearts),
      SpaCard.of(9, Suit.clubs),
    ];
    SpaCard choose(int trick, List<Play> plays) => chooseCard(
      AiView(
        hand: hand,
        plays: plays,
        trickNumber: trick,
        tricks: const [],
        turnOrder: const ['ai', 'me'],
        pointsNeeded: const {},
        aces: AceRule.noSpade,
      ),
      AiDifficulty.streetPro,
      math.Random(1),
    );
    expect(choose(2, []).label, '9♣');
    expect(choose(2, [_play('me', SpaCard.of(10, Suit.hearts))]).label, 'Q♥');
    expect(choose(4, []).label, 'A♥');
  });

  // Plays whole two-player rounds between two levels, each hand from both sides.
  double winRate(AiDifficulty strong, AiDifficulty weak, int deals) {
    final random = math.Random(5);
    final points = [0, 0];
    for (var deal = 0; deal < deals; deal++) {
      final deck = deckCards(AceRule.noSpade);
      do {
        deck.shuffle(random);
      } while (needsRedeal(deck.sublist(0, 5)) ||
          needsRedeal(deck.sublist(5, 10)));
      for (final seats in const [
        ['strong', 'weak'],
        ['weak', 'strong'],
      ]) {
        final hands = {
          seats[0]: deck.sublist(0, 5),
          seats[1]: deck.sublist(5, 10),
        };
        var leader = seats[0];
        final tricks = <Trick>[];
        for (var number = 1; number <= tricksPerRound; number++) {
          final plays = <Play>[];
          final other = leader == 'strong' ? 'weak' : 'strong';
          for (final player in [leader, other]) {
            final card = chooseCard(
              AiView(
                hand: hands[player]!,
                plays: plays,
                trickNumber: number,
                tricks: tricks,
                turnOrder: [player, player == leader ? other : leader],
                pointsNeeded: const {'strong': 10, 'weak': 10},
                aces: AceRule.noSpade,
              ),
              player == 'strong' ? strong : weak,
              random,
            );
            expect(legalCards(hands[player]!, plays), contains(card));
            hands[player]!.remove(card);
            plays.add(_play(player, card));
          }
          final best = leadingPlay(plays)!;
          leader = best.playerId;
          tricks.add(
            Trick(
              trickNumber: number,
              winnerId: leader,
              winnerName: leader,
              plays: plays,
              winningCard: best.card,
            ),
          );
        }
        points[leader == 'strong' ? 0 : 1]++;
      }
    }
    return points[0] / (points[0] + points[1]);
  }

  test('each level beats the one below it', () {
    expect(
      winRate(AiDifficulty.streetPro, AiDifficulty.casual, 1000),
      greaterThan(0.52),
    );
    expect(
      winRate(AiDifficulty.dry6Master, AiDifficulty.streetPro, 400),
      greaterThan(0.52),
    );
  });
}
