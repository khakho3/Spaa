import { randomInt } from 'node:crypto';

import { RANKS, SUITS, type Card, type PlayedCard, type Rank, type Room } from './types.js';

/** Which aces are in the deck: a game without aces never has the Ace of Spades. */
export type AceSettings = Pick<Room, 'includeAceOfSpades' | 'includeAces'>;

/** The Spa deck in a fixed order: 35 cards, 36 with the Ace of Spades, or 32 without any ace. */
export function deckCards({ includeAceOfSpades, includeAces }: AceSettings): Card[] {
  const cards: Card[] = [];
  for (const suit of SUITS) {
    for (const rank of RANKS) {
      if (rank === 14 && (!includeAces || (suit === 'SPADES' && !includeAceOfSpades))) continue;
      cards.push({ id: `${rank}_${suit}`, suit, rank });
    }
  }
  return cards;
}

export function createDeck(settings: AceSettings): Card[] {
  const cards = deckCards(settings);
  for (let index = cards.length - 1; index > 0; index -= 1) {
    const swapIndex = randomInt(index + 1);
    [cards[index], cards[swapIndex]] = [cards[swapIndex]!, cards[index]!];
  }
  return cards;
}

/** Cards that may be played now: the led suit when held, otherwise anything. */
export function legalCards(hand: Card[], plays: Pick<PlayedCard, 'card'>[]): Card[] {
  const ledSuit = plays[0]?.card.suit;
  const suitCards = ledSuit ? hand.filter((card) => card.suit === ledSuit) : [];
  return suitCards.length > 0 ? suitCards : hand;
}

/** The highest card of the led suit. There are no trumps. */
export function winningPlay<T extends Pick<PlayedCard, 'card'>>(plays: T[]): T {
  const ledSuit = plays[0]!.card.suit;
  return plays
    .filter((play) => play.card.suit === ledSuit)
    .reduce((best, play) => (play.card.rank > best.card.rank ? play : best));
}

export function lowestCard(cards: Card[]): Card {
  return cards.reduce((lowest, card) => (card.rank < lowest.rank ? card : lowest));
}

/** The whole table redeals when a hand is all one suit or has no Jack or higher. */
export function needsRedeal(hand: Card[]): boolean {
  return (
    hand.every((card) => card.rank <= 10) ||
    hand.every((card) => card.suit === hand[0]?.suit)
  );
}

export function scoreForWinningCard(rank: Rank): number {
  if (rank === 6) return 3;
  if (rank === 7) return 2;
  return 1;
}

export interface TrickFiveAward {
  points: number;
  chainBonus: number;
  comboName: string | null;
}

/**
 * Scores Trick 5. `trickFourRank` is the card that won Trick 4, or null when a
 * different player won that trick, which breaks the chain.
 */
export function trickFiveAward(rank: Rank, trickFourRank: Rank | null): TrickFiveAward {
  const points = scoreForWinningCard(rank);
  if (trickFourRank === null || trickFourRank > 7 || rank > 7) {
    return { points, chainBonus: 0, comboName: null };
  }
  const chainBonus = scoreForWinningCard(trickFourRank);
  return {
    points: points + chainBonus,
    chainBonus,
    comboName: trickFourRank === rank ? `Double ${rank}` : `${trickFourRank}-to-${rank}`,
  };
}
