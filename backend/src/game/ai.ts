import {
  deckCards,
  legalCards,
  lowestCard,
  needsRedeal,
  trickFiveAward,
  winningPlay,
} from './cards.js';
import type { AiDifficulty, Card, PlayedCard, Rank, Suit, TrickResult } from './types.js';

const TRICKS_PER_ROUND = 5;
/**
 * Imagined deals the card counter compares before each move, and how few cards
 * must be left before it plays every line out instead of estimating. Raising
 * either one slows every table on the server while the AI thinks.
 */
const SAMPLE_DEALS = 48;
const EXACT_SEARCH_CARDS = 6;
/** Extra worth of a hand that ends the match, so the counter plays to win it or stop it. */
const MATCH_POINT_WORTH = 3;

/**
 * Everything an AI may look at. Other hands and the undealt deck are left out on
 * purpose, so no skill level can cheat: it only knows what a person could see.
 */
export interface AiView {
  hand: Card[];
  /** Cards already on the table in this trick, in play order. */
  plays: PlayedCard[];
  trickNumber: number;
  /** Earlier tricks this round at this player's table. */
  tricks: TrickResult[];
  /** Face-up cards from the other 2v2 board, which every player can see. */
  otherSeenCards: Card[];
  /** Players at this table in turn order, starting with the AI itself. */
  turnOrder: string[];
  /** Points each player's side still needs to win the match. */
  pointsNeeded: Record<string, number>;
  includeAceOfSpades: boolean;
  includeAces: boolean;
}

export type Random = () => number;

export function chooseCard(
  view: AiView,
  difficulty: AiDifficulty,
  random: Random = Math.random,
): Card {
  const legal = legalCards(view.hand, view.plays);
  if (legal.length === 0) throw new Error('The AI has no cards to play.');
  if (legal.length === 1) return legal[0]!;
  switch (difficulty) {
    case 'CASUAL':
      return legal[Math.floor(random() * legal.length)]!;
    case 'STREET_PRO':
      return streetProCard(view.hand, view.plays, view.trickNumber);
    case 'DRY_6_MASTER':
      return countingCard(view, legal, random);
  }
}

/** Wins as cheaply as possible and saves 6s and 7s for the tricks that can score. */
function streetProCard(hand: Card[], plays: Pick<PlayedCard, 'card'>[], trickNumber: number): Card {
  const legal = legalCards(hand, plays);
  const decidingSoon = trickNumber >= TRICKS_PER_ROUND - 1;
  if (plays.length === 0) {
    // Winning Trick 4 earns the lead for Trick 5, so spend the strongest card on it.
    return decidingSoon ? highestCard(legal) : spareCard(legal);
  }
  const best = winningPlay(plays).card;
  const winners = legal.filter((card) => card.suit === best.suit && card.rank > best.rank);
  if (winners.length > 0) return lowestCard(winners);
  // Trick 4 is lost: only a high card can still win Trick 5 without the lead.
  return decidingSoon ? lowestCard(legal) : spareCard(legal);
}

function spareCard(cards: Card[]): Card {
  const spares = cards.filter((card) => card.rank > 7);
  return lowestCard(spares.length > 0 ? spares : cards);
}

function highestCard(cards: Card[]): Card {
  return cards.reduce((highest, card) => (card.rank > highest.rank ? card : highest));
}

/** Deals the unseen cards many ways, plays each legal card out, and keeps the best average. */
function countingCard(view: AiView, legal: Card[], random: Random): Card {
  const totals = new Map(legal.map((card) => [card.id, 0]));
  const knowledge = readTable(view);
  for (let sample = 0; sample < SAMPLE_DEALS; sample += 1) {
    const round = imagineRound(view, knowledge, random);
    for (const card of legal) {
      const [worth] = afterPlaying(round, card, finishRound);
      totals.set(card.id, totals.get(card.id)! + worth!);
    }
  }
  // On a tie, prefer the card a Street Pro would play.
  const habit = streetProCard(view.hand, view.plays, view.trickNumber);
  return legal.reduce((best, card) => {
    const difference = totals.get(card.id)! - totals.get(best.id)!;
    return difference > 0 || (difference === 0 && card.id === habit.id) ? card : best;
  });
}

interface TableKnowledge {
  unseen: Card[];
  opponents: { seat: number; played: Card[]; cardsLeft: number; missingSuits: Set<Suit> }[];
}

/** Works out which cards are unseen and which suits each opponent has run out of. */
function readTable(view: AiView): TableKnowledge {
  const seen = new Set([...view.hand, ...view.otherSeenCards].map((card) => card.id));
  const opponents = view.turnOrder.slice(1).map((playerId, index) => ({
    playerId,
    seat: index + 1,
    played: [] as Card[],
    cardsLeft: TRICKS_PER_ROUND,
    missingSuits: new Set<Suit>(),
  }));
  for (const plays of [...view.tricks.map((trick) => trick.plays), view.plays]) {
    for (const play of plays) {
      seen.add(play.card.id);
      const opponent = opponents.find((candidate) => candidate.playerId === play.playerId);
      if (!opponent) continue;
      opponent.played.push(play.card);
      opponent.cardsLeft -= 1;
      const ledSuit = plays[0]!.card.suit;
      if (play.card.suit !== ledSuit) opponent.missingSuits.add(ledSuit);
    }
  }
  return {
    unseen: deckCards(view).filter((card) => !seen.has(card.id)),
    // Fill the most restricted hands first so a consistent deal is easy to find.
    opponents: opponents.sort((a, b) => b.missingSuits.size - a.missingSuits.size),
  };
}

interface ImaginedRound {
  /** Hands by turn order; seat 0 is the AI. */
  hands: Card[][];
  plays: { seat: number; card: Card }[];
  leader: number;
  trickNumber: number;
  trickFour: { seat: number; rank: Rank } | null;
  pointsNeeded: number[];
}

function imagineRound(view: AiView, knowledge: TableKnowledge, random: Random): ImaginedRound {
  const players = view.turnOrder.length;
  const seatOf = (playerId: string) => view.turnOrder.indexOf(playerId);
  const trickFour = view.tricks.find((trick) => trick.trickNumber === 4);
  return {
    hands: imagineHands(view, knowledge, random),
    plays: view.plays.map((play) => ({ seat: seatOf(play.playerId), card: play.card })),
    leader: (players - view.plays.length) % players,
    trickNumber: view.trickNumber,
    trickFour: trickFour
      ? { seat: seatOf(trickFour.winnerId), rank: trickFour.winningCard.rank }
      : null,
    pointsNeeded: view.turnOrder.map((playerId) => view.pointsNeeded[playerId] ?? 1),
  };
}

function imagineHands(view: AiView, knowledge: TableKnowledge, random: Random): Card[][] {
  for (let attempt = 0; attempt < 24; attempt += 1) {
    const hands = dealUnseen(view, knowledge, random, true);
    if (hands) return hands;
  }
  // Extremely tight deals can defeat the quick method; ignore the restrictions then.
  return dealUnseen(view, knowledge, random, false)!;
}

function dealUnseen(
  view: AiView,
  knowledge: TableKnowledge,
  random: Random,
  respectKnowledge: boolean,
): Card[][] | null {
  const pool = [...knowledge.unseen];
  for (let index = pool.length - 1; index > 0; index -= 1) {
    const swapIndex = Math.floor(random() * (index + 1));
    [pool[index], pool[swapIndex]] = [pool[swapIndex]!, pool[index]!];
  }
  const hands: Card[][] = view.turnOrder.map(() => []);
  hands[0] = [...view.hand];
  for (const opponent of knowledge.opponents) {
    const hand = hands[opponent.seat]!;
    for (let index = pool.length - 1; index >= 0 && hand.length < opponent.cardsLeft; index -= 1) {
      const card = pool[index]!;
      if (respectKnowledge && opponent.missingSuits.has(card.suit)) continue;
      hand.push(card);
      pool.splice(index, 1);
    }
    if (!respectKnowledge) continue;
    if (hand.length < opponent.cardsLeft) return null;
    // Nobody can be holding a hand that would have been redealt.
    if (needsRedeal([...opponent.played, ...hand])) return null;
  }
  return hands;
}

/** Plays one card, continues with `next`, then puts the round back as it was. */
function afterPlaying(
  round: ImaginedRound,
  card: Card,
  next: (round: ImaginedRound) => number[],
): number[] {
  const { plays, leader, trickNumber, trickFour } = round;
  const seat = (leader + plays.length) % round.hands.length;
  const hand = round.hands[seat]!;
  round.hands[seat] = hand.filter((held) => held !== card);
  round.plays = [...plays, { seat, card }];

  let worth: number[];
  if (round.plays.length < round.hands.length) {
    worth = next(round);
  } else {
    const winner = winningPlay(round.plays);
    if (trickNumber === TRICKS_PER_ROUND) {
      worth = roundWorth(round, winner.seat, winner.card.rank);
    } else {
      if (trickNumber === 4) round.trickFour = { seat: winner.seat, rank: winner.card.rank };
      round.plays = [];
      round.leader = winner.seat;
      round.trickNumber = trickNumber + 1;
      worth = next(round);
    }
  }

  round.hands[seat] = hand;
  round.plays = plays;
  round.leader = leader;
  round.trickNumber = trickNumber;
  round.trickFour = trickFour;
  return worth;
}

/** What a finished round is worth to each seat: the winner's gain is everyone else's loss. */
function roundWorth(round: ImaginedRound, winner: number, rank: Rank): number[] {
  const trickFour = round.trickFour?.seat === winner ? round.trickFour.rank : null;
  const { points } = trickFiveAward(rank, trickFour);
  const needed = round.pointsNeeded[winner]!;
  const worth = Math.min(points, needed) + (points >= needed ? MATCH_POINT_WORTH : 0);
  return round.hands.map((_, seat) => (seat === winner ? worth : -worth));
}

/** Estimates early tricks with Street Pro habits, then checks every remaining line. */
function finishRound(round: ImaginedRound): number[] {
  const seat = (round.leader + round.plays.length) % round.hands.length;
  const hand = round.hands[seat]!;
  const cardsLeft = round.hands.reduce((total, held) => total + held.length, 0);
  if (cardsLeft > EXACT_SEARCH_CARDS) {
    return afterPlaying(round, streetProCard(hand, round.plays, round.trickNumber), finishRound);
  }
  let best: number[] | null = null;
  for (const card of legalCards(hand, round.plays)) {
    const worth = afterPlaying(round, card, finishRound);
    if (best === null || worth[seat]! > best[seat]!) best = worth;
  }
  return best!;
}
