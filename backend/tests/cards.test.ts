import assert from 'node:assert/strict';
import { test } from 'node:test';

import {
  createDeck,
  legalCards,
  needsRedeal,
  scoreForWinningCard,
  trickFiveAward,
  winningPlay,
} from '../src/game/cards.js';
import type { Rank } from '../src/game/types.js';
import { card, cards } from './support/table.js';

const standard = { includeAceOfSpades: false, includeAces: true };
const ids = (hand: { id: string }[]) => hand.map(({ id }) => id).sort();

test('GT-001 the standard deck has 35 unique cards and no Ace of Spades', () => {
  const deck = createDeck(standard);
  assert.equal(new Set(ids(deck)).size, 35);
  assert.ok(!deck.some(({ id }) => id === '14_SPADES'));
});

test('GT-002 the optional deck adds the Ace of Spades', () => {
  const deck = createDeck({ ...standard, includeAceOfSpades: true });
  assert.equal(new Set(ids(deck)).size, 36);
  assert.ok(deck.some(({ id }) => id === '14_SPADES'));
});

test('a game without aces has 32 cards, whatever the Ace of Spades setting says', () => {
  for (const includeAceOfSpades of [false, true]) {
    const deck = createDeck({ includeAceOfSpades, includeAces: false });
    assert.equal(new Set(ids(deck)).size, 32);
    assert.ok(!deck.some(({ rank }) => rank === 14));
  }
});

test('shuffling keeps the cards but changes their order', () => {
  const orders = new Set(Array.from({ length: 5 }, () => createDeck(standard).map(({ id }) => id).join()));
  assert.equal(orders.size, 5);
});

test('a player must follow the led suit, and may play anything without it', () => {
  const hand = cards('7H KH 9C AD 10S');
  assert.deepEqual(legalCards(hand, [{ card: card('8H') }]), cards('7H KH'));
  assert.deepEqual(legalCards(cards('9C AD'), [{ card: card('8H') }]), cards('9C AD'));
  assert.deepEqual(legalCards(hand, []), hand);
});

test('GT-009 the highest led-suit card wins, even against an off-suit Ace', () => {
  const plays = cards('8H AD 10H KC').map((played) => ({ card: played }));
  assert.equal(winningPlay(plays).card.id, card('10H').id);
});

test('GT-010 Trick 5 scores 3 for a 6, 2 for a 7, and 1 for anything higher', () => {
  const scores = [6, 7, 8, 9, 10, 11, 12, 13, 14].map((rank) => scoreForWinningCard(rank as Rank));
  assert.deepEqual(scores, [3, 2, 1, 1, 1, 1, 1, 1, 1]);
});

test('GT-011 each Trick 4-5 chain adds the Trick 4 card value', () => {
  const award = (trickFour: Rank, trickFive: Rank) => trickFiveAward(trickFive, trickFour);
  assert.deepEqual(award(7, 7), { points: 4, chainBonus: 2, comboName: 'Double 7' });
  assert.deepEqual(award(7, 6), { points: 5, chainBonus: 2, comboName: '7-to-6' });
  assert.deepEqual(award(6, 7), { points: 5, chainBonus: 3, comboName: '6-to-7' });
  assert.deepEqual(award(6, 6), { points: 6, chainBonus: 3, comboName: 'Double 6' });
});

test('GT-013 a chain breaks when either winning card is an 8 or higher', () => {
  assert.deepEqual(trickFiveAward(8, 6), { points: 1, chainBonus: 0, comboName: null });
  assert.deepEqual(trickFiveAward(6, 8), { points: 3, chainBonus: 0, comboName: null });
  assert.deepEqual(trickFiveAward(6, null), { points: 3, chainBonus: 0, comboName: null });
});

test('a hand is redealt when it is all one suit or has nothing above a 10', () => {
  assert.equal(needsRedeal(cards('6H 8H JH QH AH')), true);
  assert.equal(needsRedeal(cards('6H 7C 8D 9S 10H')), true);
  assert.equal(needsRedeal(cards('6H 7C 8D 9S JH')), false);
});
