import assert from 'node:assert/strict';
import { describe, test } from 'node:test';

import { chooseCard, type AiView } from '../src/game/ai.js';
import { legalCards } from '../src/game/cards.js';
import {
  chooseAiCard,
  dealNextBatch,
  dealRound,
  finishCardFlight,
  playCard,
  resolveTrick,
} from '../src/game/rules.js';
import type { AiDifficulty, GamePhase, TrickResult } from '../src/game/types.js';
import { RoomStore } from '../src/rooms/room_store.js';
import { card, cards } from './support/table.js';

const play = (playerId: string, played: string) => ({
  playerId, playerName: playerId, card: card(played),
});

function view(overrides: Partial<AiView> & { hand: AiView['hand'] }): AiView {
  return {
    plays: [],
    trickNumber: 1,
    tricks: [],
    otherSeenCards: [],
    turnOrder: ['ai', 'a', 'b'],
    pointsNeeded: { ai: 10, a: 10, b: 10 },
    includeAceOfSpades: false,
    includeAces: true,
    ...overrides,
  };
}

function trick(trickNumber: number, winnerId: string, plays: ReturnType<typeof play>[]): TrickResult {
  const winningCard = plays.find((played) => played.playerId === winnerId)!.card;
  return {
    trickNumber, winnerId, winnerName: winnerId, winningCard, plays,
    points: 0, chainBonus: 0, comboName: null,
  };
}

describe('Street Pro', () => {
  const choose = (overrides: Parameters<typeof view>[0]) => chooseCard(view(overrides), 'STREET_PRO').id;

  test('beats the best card on the table, not just the card that was led', () => {
    // 8 led and the King already played: the 9 loses, so only the Ace helps.
    const pick = choose({
      hand: cards('9H AH'), trickNumber: 4, plays: [play('a', '8H'), play('b', 'KH')],
    });
    assert.equal(pick, card('AH').id);
  });

  test('wins as cheaply as it can', () => {
    const pick = choose({ hand: cards('9H JH AH'), plays: [play('a', '8H')] });
    assert.equal(pick, card('9H').id);
  });

  test('saves 6s and 7s when the trick is already lost', () => {
    const pick = choose({ hand: cards('6H 7H 9H 6C'), plays: [play('a', 'KH')] });
    assert.equal(pick, card('9H').id);
  });

  test('spends its strongest card to win the lead for Trick 5', () => {
    assert.equal(choose({ hand: cards('6C KD'), trickNumber: 4 }), card('KD').id);
  });
});

describe('Dry 6 Master', () => {
  test('remembers which cards are gone', () => {
    // Every heart above the 9 has been played, so the 9 is certain to win Trick 4
    // and the 6 of diamonds can then lead Trick 5 for 3 points.
    const tricks = [
      trick(1, 'a', [play('a', 'AH'), play('ai', '10H')]),
      trick(2, 'a', [play('a', 'KH'), play('ai', 'JH')]),
      trick(3, 'ai', [play('a', '8C'), play('ai', 'QH')]),
    ];
    const pick = chooseCard(view({
      hand: cards('9H 6D'), trickNumber: 4, tricks, turnOrder: ['ai', 'a'],
    }), 'DRY_6_MASTER');
    assert.equal(pick.id, card('9H').id);
  });

  test('notices when an opponent has run out of a suit', () => {
    // `a` could not follow diamonds, so nothing they hold can beat the 6 of diamonds
    // at Trick 5. The King is what secures the lead.
    const tricks = [
      trick(1, 'ai', [play('ai', 'AD'), play('a', '9S')]),
      trick(2, 'ai', [play('ai', 'AC'), play('a', '8C')]),
      trick(3, 'ai', [play('ai', 'KC'), play('a', '9C')]),
    ];
    const pick = chooseCard(view({
      hand: cards('KH 6D'), trickNumber: 4, tricks, turnOrder: ['ai', 'a'],
    }), 'DRY_6_MASTER');
    assert.equal(pick.id, card('KH').id);
  });
});

test('every level only ever plays legal cards, at every table size', () => {
  for (const difficulty of ['CASUAL', 'STREET_PRO', 'DRY_6_MASTER'] as const) {
    for (const players of [2, 3, 4] as const) {
      for (let round = 0; round < 12; round += 1) playRound(Array(players).fill(difficulty));
    }
  }
});

// Each limit sits about three standard deviations from both results: the usual share
// of a working level, and the share a level that is no better than its opponents gets.
test('Street Pro beats Casual', () => {
  assert.ok(shareOfRounds('STREET_PRO', 'CASUAL', 2, 9_000) > 0.52); // Usually 0.54; even is 0.50.
});

test('Dry 6 Master beats a table of three Street Pros', () => {
  assert.ok(shareOfRounds('DRY_6_MASTER', 'STREET_PRO', 4, 1_200) > 0.285); // Usually 0.33; even is 0.25.
});

function shareOfRounds(
  level: AiDifficulty,
  opponent: AiDifficulty,
  players: 2 | 4,
  rounds: number,
): number {
  let wins = 0;
  for (let round = 0; round < rounds; round += 1) {
    // Move seats every round so the dealer's position favours nobody.
    const seat = round % players;
    const levels: AiDifficulty[] = Array(players).fill(opponent);
    levels[seat] = level;
    if (playRound(levels) === seat) wins += 1;
  }
  return wins / rounds;
}

/** Plays one round through the real rules and returns the winning seat. */
function playRound(levels: AiDifficulty[]): number {
  const room = new RoomStore().createAiRoom({
    playerId: 'p0',
    playerName: 'P0',
    socketId: 's0',
    targetScore: 100,
    playerCount: levels.length as 2 | 3 | 4,
  });
  const phase = (): GamePhase => room.phase;
  while (phase() !== 'TRICK_PLAY') {
    if (phase() === 'SHUFFLING') dealRound(room, 'p0');
    dealNextBatch(room, room.dealToken);
  }
  while (phase() !== 'ROUND_OVER') {
    if (phase() === 'TRICK_RESOLVING') {
      resolveTrick(room, room.resolutionToken);
      continue;
    }
    finishCardFlight(room);
    const seat = room.players.findIndex((player) => player.id === room.turnPlayerId);
    const player = room.players[seat]!;
    room.aiDifficulty = levels[seat]!;
    const chosen = chooseAiCard(room, player.id);
    assert.ok(legalCards(player.hand, room.currentTrick).includes(chosen));
    playCard(room, player.id, chosen.id);
  }
  return room.players.findIndex((player) => player.id === room.roundWinnerId);
}
