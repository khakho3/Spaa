import 'dart:math' as math;

import 'room.dart';

const int tricksPerRound = 5;

/// The Spa deck in a fixed order: 35 cards, or 36 with the Ace of Spades.
List<SpaCard> deckCards({required bool includeAceOfSpades}) => [
  for (final suit in Suit.values)
    for (var rank = 6; rank <= 14; rank++)
      if (includeAceOfSpades || suit != Suit.spades || rank != 14)
        SpaCard.of(rank, suit),
];

/// Cards that may be played now: the led suit when held, otherwise anything.
List<SpaCard> legalCards(List<SpaCard> hand, List<Play> plays) {
  if (plays.isEmpty) return hand;
  final led = plays.first.card.suit;
  final matching = [
    for (final card in hand)
      if (card.suit == led) card,
  ];
  return matching.isEmpty ? hand : matching;
}

/// The highest card of the led suit so far. There are no trumps.
Play? leadingPlay(List<Play> plays) {
  Play? best;
  for (final play in plays) {
    if (play.card.suit != plays.first.card.suit) continue;
    if (best == null || play.card.rank > best.card.rank) best = play;
  }
  return best;
}

SpaCard lowestCard(List<SpaCard> cards) =>
    cards.reduce((lowest, card) => card.rank < lowest.rank ? card : lowest);

SpaCard highestCard(List<SpaCard> cards) =>
    cards.reduce((highest, card) => card.rank > highest.rank ? card : highest);

/// The whole table redeals when a hand is all one suit or has no Jack or higher.
bool needsRedeal(List<SpaCard> hand) =>
    hand.every((card) => card.rank <= 10) ||
    hand.every((card) => card.suit == hand.first.suit);

typedef TrickAward = ({int points, int chainBonus, String? comboName});

/// Scores the last trick. [trickFourRank] is the card that won trick 4, or null
/// when a different player won that trick, which breaks the chain.
TrickAward lastTrickAward(int rank, int? trickFourRank) {
  final points = _worth(rank);
  if (trickFourRank == null || trickFourRank > 7 || rank > 7) {
    return (points: points, chainBonus: 0, comboName: null);
  }
  final chainBonus = _worth(trickFourRank);
  return (
    points: points + chainBonus,
    chainBonus: chainBonus,
    comboName: trickFourRank == rank
        ? 'Double $rank'
        : '$trickFourRank-to-$rank',
  );
}

int _worth(int rank) => math.max(1, 9 - rank);
