import 'dart:math' as math;

import 'cards.dart';
import 'room.dart';

/// Imagined deals the card counter compares before each move, and how few cards
/// must be left before it plays every line out instead of estimating.
const int _sampleDeals = 48;
const int _exactSearchCards = 6;

/// Extra worth of a hand that ends the match, so the counter plays to win it.
const int _matchPointWorth = 3;

enum AiDifficulty {
  casual('CASUAL', 'Casual', 'Relaxed play', 20),
  streetPro('STREET_PRO', 'Street Pro', 'Saves 6s & 7s', 40),
  dry6Master('DRY_6_MASTER', 'Dry 6 Master', 'Counts every card', 60);

  const AiDifficulty(this.code, this.title, this.style, this.xpShare);

  final String code;
  final String title;
  final String style;

  /// Percent of the XP that beating a person would earn, as the server pays it
  /// (backend/src/stats/progression.ts).
  final int xpShare;
}

/// Everything an AI may look at. Other hands and the undealt deck are left out on
/// purpose, so no skill level can cheat: it only knows what a person could see.
class AiView {
  const AiView({
    required this.hand,
    required this.plays,
    required this.trickNumber,
    required this.tricks,
    required this.turnOrder,
    required this.pointsNeeded,
    required this.includeAceOfSpades,
    this.otherSeenCards = const [],
  });

  final List<SpaCard> hand;

  /// Cards already on the table in this trick, in play order.
  final List<Play> plays;
  final int trickNumber;

  /// Earlier tricks this round at this player's table.
  final List<Trick> tricks;

  /// Players at this table in turn order, starting with the AI itself.
  final List<String> turnOrder;

  /// Points each player's side still needs to win the match.
  final Map<String, int> pointsNeeded;
  final bool includeAceOfSpades;

  /// Face-up cards from the other 2v2 table, which every player can see.
  final List<SpaCard> otherSeenCards;
}

/// The same three opponents as backend/src/game/ai.ts, for matches without the
/// server.
SpaCard chooseCard(AiView view, AiDifficulty difficulty, math.Random random) {
  final legal = legalCards(view.hand, view.plays);
  if (legal.length == 1) return legal.single;
  return switch (difficulty) {
    AiDifficulty.casual => legal[random.nextInt(legal.length)],
    AiDifficulty.streetPro => _streetProCard(
      view.hand,
      view.plays,
      view.trickNumber,
    ),
    AiDifficulty.dry6Master => _countingCard(view, legal, random),
  };
}

/// Wins as cheaply as possible and saves 6s and 7s for the tricks that can score.
SpaCard _streetProCard(List<SpaCard> hand, List<Play> plays, int trickNumber) {
  final legal = legalCards(hand, plays);
  final decidingSoon = trickNumber >= tricksPerRound - 1;
  final best = leadingPlay(plays)?.card;
  if (best == null) {
    // Winning trick 4 earns the lead for trick 5, so spend the strongest card.
    return decidingSoon ? highestCard(legal) : _spareCard(legal);
  }
  final winners = [
    for (final card in legal)
      if (card.suit == best.suit && card.rank > best.rank) card,
  ];
  if (winners.isNotEmpty) return lowestCard(winners);
  // Trick 4 is lost: only a high card can still win trick 5 without the lead.
  return decidingSoon ? lowestCard(legal) : _spareCard(legal);
}

SpaCard _spareCard(List<SpaCard> cards) {
  final spares = [
    for (final card in cards)
      if (card.rank > 7) card,
  ];
  return lowestCard(spares.isEmpty ? cards : spares);
}

/// Deals the unseen cards many ways, plays each legal card out, and keeps the best
/// average.
SpaCard _countingCard(AiView view, List<SpaCard> legal, math.Random random) {
  final totals = {for (final card in legal) card: 0};
  final knowledge = _Knowledge.read(view);
  for (var sample = 0; sample < _sampleDeals; sample++) {
    final round = _ImaginedRound.deal(view, knowledge, random);
    for (final card in legal) {
      totals[card] = totals[card]! + round.afterPlaying(card)[0];
    }
  }
  // On a tie, prefer the card a Street Pro would play.
  final habit = _streetProCard(view.hand, view.plays, view.trickNumber);
  return legal.reduce((best, card) {
    final difference = totals[card]! - totals[best]!;
    return difference > 0 || (difference == 0 && card == habit) ? card : best;
  });
}

class _Opponent {
  _Opponent(this.playerId, this.seat);

  final String playerId;

  /// Place in turn order; the AI itself is seat 0.
  final int seat;
  final List<SpaCard> played = [];
  final Set<Suit> missingSuits = {};

  int get cardsLeft => tricksPerRound - played.length;
}

/// Which cards are unseen, and which suits each opponent has run out of.
class _Knowledge {
  _Knowledge._(this.unseen, this.opponents);

  factory _Knowledge.read(AiView view) {
    final seen = {...view.hand, ...view.otherSeenCards};
    final opponents = [
      for (var seat = 1; seat < view.turnOrder.length; seat++)
        _Opponent(view.turnOrder[seat], seat),
    ];
    for (final plays in [
      ...view.tricks.map((trick) => trick.plays),
      view.plays,
    ]) {
      for (final play in plays) {
        seen.add(play.card);
        for (final opponent in opponents) {
          if (opponent.playerId != play.playerId) continue;
          opponent.played.add(play.card);
          final led = plays.first.card.suit;
          if (play.card.suit != led) opponent.missingSuits.add(led);
        }
      }
    }
    // Fill the most restricted hands first so a consistent deal is easy to find.
    opponents.sort((a, b) => b.missingSuits.length - a.missingSuits.length);
    return _Knowledge._([
      for (final card in deckCards(includeAceOfSpades: view.includeAceOfSpades))
        if (!seen.contains(card)) card,
    ], opponents);
  }

  final List<SpaCard> unseen;
  final List<_Opponent> opponents;

  List<List<SpaCard>> imagineHands(AiView view, math.Random random) {
    for (var attempt = 0; attempt < 24; attempt++) {
      final hands = _dealUnseen(view, random, strict: true);
      if (hands != null) return hands;
    }
    // Extremely tight deals can defeat the quick method; ignore the limits then.
    return _dealUnseen(view, random, strict: false)!;
  }

  List<List<SpaCard>>? _dealUnseen(
    AiView view,
    math.Random random, {
    required bool strict,
  }) {
    final pool = [...unseen]..shuffle(random);
    final hands = [
      for (var seat = 0; seat < view.turnOrder.length; seat++)
        if (seat == 0) [...view.hand] else <SpaCard>[],
    ];
    for (final opponent in opponents) {
      final hand = hands[opponent.seat];
      for (
        var index = pool.length - 1;
        index >= 0 && hand.length < opponent.cardsLeft;
        index--
      ) {
        if (strict && opponent.missingSuits.contains(pool[index].suit)) {
          continue;
        }
        hand.add(pool.removeAt(index));
      }
      if (!strict) continue;
      if (hand.length < opponent.cardsLeft) return null;
      // Nobody can be holding a hand that would have been redealt.
      if (needsRedeal([...opponent.played, ...hand])) return null;
    }
    return hands;
  }
}

class _ImaginedRound {
  _ImaginedRound.deal(AiView view, _Knowledge knowledge, math.Random random)
    : hands = knowledge.imagineHands(view, random),
      plays = view.plays,
      ids = view.turnOrder,
      leader =
          (view.turnOrder.length - view.plays.length) % view.turnOrder.length,
      trickNumber = view.trickNumber,
      pointsNeeded = [
        for (final id in view.turnOrder) view.pointsNeeded[id] ?? 1,
      ] {
    for (final trick in view.tricks) {
      if (trick.trickNumber != tricksPerRound - 1) continue;
      trickFourWinner = view.turnOrder.indexOf(trick.winnerId);
      trickFourRank = trick.bestCard?.rank;
    }
  }

  /// Hands by turn order; seat 0 is the AI.
  final List<List<SpaCard>> hands;
  final List<String> ids;
  final List<int> pointsNeeded;
  List<Play> plays;
  int leader;
  int trickNumber;
  int? trickFourWinner;
  int? trickFourRank;

  int get _turn => (leader + plays.length) % hands.length;

  /// Plays one card, finishes the round, then puts everything back as it was.
  /// Returns what the round was worth to each seat.
  List<int> afterPlaying(SpaCard card) {
    final playsBefore = plays;
    final leaderBefore = leader;
    final trickBefore = trickNumber;
    final fourWinnerBefore = trickFourWinner;
    final fourRankBefore = trickFourRank;
    final seat = _turn;
    final hand = hands[seat];
    hands[seat] = [
      for (final held in hand)
        if (held != card) held,
    ];
    plays = [...plays, Play(playerId: ids[seat], playerName: '', card: card)];

    List<int>? worth;
    if (plays.length == hands.length) {
      final best = leadingPlay(plays)!;
      final winner = ids.indexOf(best.playerId);
      if (trickNumber == tricksPerRound) {
        worth = _roundWorth(winner, best.card.rank);
      } else {
        if (trickNumber == tricksPerRound - 1) {
          trickFourWinner = winner;
          trickFourRank = best.card.rank;
        }
        plays = const [];
        leader = winner;
        trickNumber++;
      }
    }
    worth ??= _finish();

    hands[seat] = hand;
    plays = playsBefore;
    leader = leaderBefore;
    trickNumber = trickBefore;
    trickFourWinner = fourWinnerBefore;
    trickFourRank = fourRankBefore;
    return worth;
  }

  /// The winner's gain is everyone else's loss.
  List<int> _roundWorth(int winner, int rank) {
    final chain = trickFourWinner == winner ? trickFourRank : null;
    final points = lastTrickAward(rank, chain).points;
    final needed = pointsNeeded[winner];
    final worth =
        math.min(points, needed) + (points >= needed ? _matchPointWorth : 0);
    return [
      for (var seat = 0; seat < hands.length; seat++)
        seat == winner ? worth : -worth,
    ];
  }

  /// Estimates early tricks with Street Pro habits, then checks every line left.
  List<int> _finish() {
    final seat = _turn;
    final hand = hands[seat];
    final cardsLeft = hands.fold(0, (total, held) => total + held.length);
    if (cardsLeft > _exactSearchCards) {
      return afterPlaying(_streetProCard(hand, plays, trickNumber));
    }
    List<int>? best;
    for (final card in legalCards(hand, plays)) {
      final worth = afterPlaying(card);
      if (best == null || worth[seat] > best[seat]) best = worth;
    }
    return best!;
  }
}
