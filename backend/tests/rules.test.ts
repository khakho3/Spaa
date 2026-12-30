import assert from 'node:assert/strict';
import { describe, test } from 'node:test';

import {
  completeDeckCut,
  completeDeckReassembly,
  dealNextBatch,
  dealRound,
  finishCardFlight,
  finishDeckCut,
  finishDeckReassembly,
  finishShuffle,
  GameError,
  nextRound,
  playCard,
  resolveTrick,
  roomView,
  timeoutTurn,
} from '../src/game/rules.js';
import type { MaxPlayers, Room } from '../src/game/types.js';
import {
  card,
  cards,
  dealHands,
  finishDealing,
  playBoardTrick,
  playTrick,
  startedTable,
} from './support/table.js';

const rejects = (code: string, action: () => void) =>
  assert.throws(action, (error) => error instanceof GameError && error.code === code);

// p1 leads. p0 has run out of clubs and diamonds by Trick 4, so p1 keeps winning.
const P0_LOSES = '8H 9H 10H JS QS';

function playedOut(p1Hand: string, targetScore = 100): Room {
  const { room } = startedTable({ players: 2, targetScore });
  dealHands(room, [P0_LOSES, p1Hand]);
  const p0 = P0_LOSES.split(' ');
  const p1 = p1Hand.split(' ');
  for (let trick = 0; trick < 5; trick += 1) playTrick(room, { p0: p0[trick]!, p1: p1[trick]! });
  return room;
}

describe('shuffle, cut, and deal', () => {
  test('the cutter is the next player clockwise, and only they may cut', () => {
    const { room } = startedTable({ players: 3 });
    assert.equal(room.shufflerId, 'p0');
    assert.equal(room.cutterId, 'p1');
    rejects('CUT_NOT_ACTIVE', () => completeDeckCut(room, 'p1', 5));
    finishShuffle(room, room.shuffleToken);
    rejects('NOT_THE_CUTTER', () => completeDeckCut(room, 'p2', 5));
    rejects('INVALID_CUT', () => completeDeckCut(room, 'p1', 35));
    rejects('INVALID_CUT', () => completeDeckCut(room, 'p1', 0));
  });

  test('a cut moves the lifted packet under the rest of the deck', () => {
    const { room } = startedTable({ players: 2 });
    finishShuffle(room, room.shuffleToken);
    const before = room.deck.map(({ id }) => id);
    completeDeckCut(room, 'p1', 10);
    finishDeckCut(room, room.cutToken);
    rejects('NOT_THE_SHUFFLER', () => completeDeckReassembly(room, 'p1'));
    completeDeckReassembly(room, 'p0');
    assert.deepEqual(room.deck.map(({ id }) => id), [...before.slice(10), ...before.slice(0, 10)]);
    finishDeckReassembly(room, room.reassemblyToken);
    assert.equal(room.phase, 'DEALING_CARDS');
  });

  for (const [id, players] of [['GT-003', 2], ['GT-004', 3], ['GT-005', 4]] as [string, MaxPlayers][]) {
    test(`${id} ${players} players each receive 3 cards then 2, starting beside the dealer`, () => {
      const { room } = startedTable({ players });
      dealRound(room, 'p0');
      const clockwise = Array.from({ length: players }, (_, offset) => `p${(offset + 1) % players}`);
      assert.deepEqual(room.dealQueue, [
        ...clockwise.map((playerId) => ({ playerId, count: 3 })),
        ...clockwise.map((playerId) => ({ playerId, count: 2 })),
      ]);
      while (room.dealIndex < players * 2 && room.phase === 'DEALING_CARDS') {
        dealNextBatch(room, room.dealToken);
      }
      if (room.phase !== 'DEALING_CARDS') return; // An invalid random hand redealt the table.
      assert.ok(room.players.every((player) => player.hand.length === 5));
    });
  }

  test('one invalid hand sends the whole table back to the same dealer', () => {
    const { room } = startedTable({ players: 2 });
    dealHands(room, ['6H 7C 8D 9S 10H', 'AH KH QC JD 9C']);
    assert.equal(room.phase, 'SHUFFLING');
    assert.equal(room.redealCount, 1);
    assert.equal(room.roundNumber, 0);
    assert.equal(room.shufflerId, 'p0');
    assert.ok(room.players.every((player) => player.hand.length === 0));
  });
});

describe('trick play', () => {
  test('the player before the dealer leads, and play runs anticlockwise', () => {
    const { room } = startedTable({ players: 4 });
    dealHands(room, ['8H 9H 10H JS QS', 'KH KC 9C 8C 7C', 'QH QC 10C 9D 8D', 'AH AC AD KD 6D']);
    const order: string[] = [];
    for (const played of ['AH', 'QH', 'KH', '8H']) {
      order.push(room.turnPlayerId!);
      playCard(room, room.turnPlayerId!, card(played).id);
      finishCardFlight(room);
    }
    assert.deepEqual(order, ['p3', 'p2', 'p1', 'p0']);
    resolveTrick(room, room.resolutionToken);
    assert.equal(room.turnPlayerId, 'p3', 'the trick winner leads next');
  });

  test('GT-006, GT-007 and GT-008 illegal plays are rejected and change nothing', () => {
    const { room } = startedTable({ players: 2 });
    dealHands(room, ['8H 9H 10C JS QS', 'AH KC QC 7D 6D']);
    const unchanged = () => JSON.stringify([room.players, room.currentTrick, room.turnPlayerId]);
    let before = unchanged();
    rejects('NOT_YOUR_TURN', () => playCard(room, 'p0', card('8H').id));
    rejects('CARD_NOT_IN_HAND', () => playCard(room, 'p1', card('8H').id));
    assert.equal(unchanged(), before);

    playCard(room, 'p1', card('AH').id);
    rejects('CARD_IN_FLIGHT', () => playCard(room, 'p0', card('8H').id));
    finishCardFlight(room);
    before = unchanged();
    rejects('MUST_FOLLOW_SUIT', () => playCard(room, 'p0', card('JS').id));
    assert.equal(unchanged(), before);
    playCard(room, 'p0', card('8H').id);
    assert.equal(room.phase, 'TRICK_RESOLVING');
  });

  test('a timed-out turn plays the lowest legal card', () => {
    const { room } = startedTable({ players: 2 });
    dealHands(room, ['8H 9H 10C JS QS', 'AH KC QC 7D 6D']);
    timeoutTurn(room, 'p1');
    assert.equal(room.currentTrick[0]!.card.id, card('6D').id);
    timeoutTurn(room, 'p0');
    assert.equal(room.currentTrick.length, 1, 'the next turn is locked during the card flight');
  });

  test('a stale timer token cannot settle a trick twice', () => {
    const { room } = startedTable({ players: 2 });
    dealHands(room, ['8H 9H 10H JS QS', 'AH KH QH 7C 6D']);
    playTrick(room, { p0: '8H', p1: 'AH' });
    const settled = room.resolutionToken;
    resolveTrick(room, settled);
    assert.equal(room.trickNumber, 2);
  });
});

describe('scoring', () => {
  test('GT-010 only Trick 5 scores', () => {
    const { room } = startedTable({ players: 2 });
    dealHands(room, [P0_LOSES, 'AH KH QH 8C 6D']);
    const scores: number[] = [];
    for (const [p0, p1] of [['8H', 'AH'], ['9H', 'KH'], ['10H', 'QH'], ['JS', '8C'], ['QS', '6D']]) {
      playTrick(room, { p0: p0!, p1: p1! });
      scores.push(room.players[1]!.score);
    }
    assert.deepEqual(scores, [0, 0, 0, 0, 3]);
    assert.equal(room.phase, 'ROUND_OVER');
  });

  for (const [hand, points, comboName] of [
    ['AH KH QH 7C 7D', 4, 'Double 7'],
    ['AH KH QH 7C 6D', 5, '7-to-6'],
    ['AH KH QH 6C 7D', 5, '6-to-7'],
    ['AH KH QH 6C 6D', 6, 'Double 6'],
  ] as const) {
    test(`GT-011 ${comboName} scores ${points}`, () => {
      const room = playedOut(hand);
      assert.equal(room.players[1]!.score, points);
      assert.equal(room.trickResults[4]!.comboName, comboName);
      assert.equal(room.trickResults[3]!.points, 0, 'Trick 4 itself stays at zero');
    });
  }

  test('GT-013 there is no chain when different players win Tricks 4 and 5', () => {
    const { room } = startedTable({ players: 2 });
    dealHands(room, ['8H 9H 10H JS 7D', 'AH KH QH 7C 6D']);
    for (const [p0, p1] of [['8H', 'AH'], ['9H', 'KH'], ['10H', 'QH'], ['JS', '7C'], ['7D', '6D']]) {
      playTrick(room, { p0: p0!, p1: p1! });
    }
    assert.equal(room.trickResults[3]!.winnerId, 'p1');
    assert.deepEqual([room.players[0]!.score, room.players[1]!.score], [2, 0]);
    assert.equal(room.trickResults[4]!.comboName, null);
  });

  test('GT-012 reaching the target ends the match with a report', () => {
    const room = playedOut('AH KH QH 7C 6D', 5);
    assert.equal(room.phase, 'MATCH_OVER');
    assert.equal(room.matchWinnerId, 'p1');
    const [loser, winner] = room.matchReport!.players;
    assert.equal(winner!.won, true);
    assert.equal(loser!.won, false);
    assert.deepEqual(
      [winner!.roundsWon, winner!.points, winner!.dry6, winner!.chains, winner!.bestRound],
      [1, 5, 1, 1, 5],
    );
    rejects('GAME_NOT_ACTIVE', () => playCard(room, 'p1', card('AH').id));
  });

  test('GT-014 four-player Individual play scores the Trick 5 winner alone', () => {
    const { room } = startedTable({ players: 4 });
    dealHands(room, ['8H 9H 10H JS QS', 'KH KC 9C 8C 7C', 'QH QC 10C 9D 8D', 'AH AC AD KD 6D']);
    playTrick(room, { p3: 'AH', p2: 'QH', p1: 'KH', p0: '8H' });
    playTrick(room, { p3: 'AC', p2: 'QC', p1: 'KC', p0: '9H' });
    playTrick(room, { p3: 'AD', p2: '9D', p1: '7C', p0: '10H' });
    playTrick(room, { p3: 'KD', p2: '8D', p1: '8C', p0: 'JS' });
    playTrick(room, { p3: '6D', p2: '10C', p1: '9C', p0: 'QS' });
    assert.deepEqual(room.players.map((player) => player.score), [0, 0, 0, 3]);
    assert.deepEqual(room.teamScores, [0, 0]);
  });

  test('only the round winner deals the next round, and the seat after them cuts', () => {
    const room = playedOut('AH KH QH 8C 8D');
    rejects('ROUND_WINNER_ONLY', () => nextRound(room, 'p0'));
    nextRound(room, 'p1');
    assert.equal(room.phase, 'SHUFFLING');
    assert.deepEqual([room.shufflerId, room.cutterId], ['p1', 'p0']);
  });
});

describe('Team 2v2 on two boards', () => {
  const HANDS = ['8H 9H 10H JS QS', 'AH KH QH 7C 6D', '8C 9C 10C KS 9S', 'AC KC QC 8D 9D'];

  function dualTable(targetScore = 10): Room {
    const { room } = startedTable({ players: 4, scoringMode: 'TEAM_2V2', targetScore });
    dealHands(room, HANDS);
    return room;
  }
  /** Team B wins Board 1 with 7-to-6 for 5 points. */
  function finishBoardOne(room: Room): void {
    for (const [p0, p1] of [['8H', 'AH'], ['9H', 'KH'], ['10H', 'QH'], ['JS', '7C'], ['QS', '6D']]) {
      playBoardTrick(room, 'BOARD_1', { p0: p0!, p1: p1! });
    }
  }
  /** Team B wins Board 2 with a 9 for 1 point. */
  function finishBoardTwo(room: Room): void {
    for (const [p2, p3] of [['8C', 'AC'], ['9C', 'KC'], ['10C', 'QC'], ['KS', '8D'], ['9S', '9D']]) {
      playBoardTrick(room, 'BOARD_2', { p2: p2!, p3: p3! });
    }
  }

  test('GT-017 both boards are dealt from one deck without repeats', () => {
    const { room } = startedTable({ players: 4, scoringMode: 'TEAM_2V2' });
    dealRound(room, 'p0');
    assert.deepEqual(
      room.dealQueue.map(({ playerId, count }) => `${playerId}:${count}`),
      ['p0:3', 'p1:3', 'p0:2', 'p1:2', 'p2:3', 'p3:3', 'p2:2', 'p3:2'],
    );
    const deck = room.deck.map(({ id }) => id);
    finishDealing(room);
    if (room.phase !== 'TRICK_PLAY') return; // An invalid random hand redealt the table.
    const dealt = room.players.flatMap((player) => player.hand.map(({ id }) => id));
    assert.equal(new Set(dealt).size, 20);
    assert.deepEqual([...dealt].sort(), deck.slice(0, 20).sort());
  });

  test('GT-018 each board keeps its own turn, trick, and leader', () => {
    const room = dualTable();
    assert.equal(room.boards!.BOARD_1.currentTurnPlayerId, 'p1');
    assert.equal(room.boards!.BOARD_2.currentTurnPlayerId, 'p3');
    playBoardTrick(room, 'BOARD_1', { p0: '8H', p1: 'AH' });
    assert.equal(room.boards!.BOARD_1.trickNumber, 2);
    assert.equal(room.boards!.BOARD_2.trickNumber, 1);
    rejects('NOT_ON_BOARD', () => playCard(room, 'p2', card('8C').id, 'BOARD_1'));
  });

  test('GT-019 and GT-020 a finished board waits before any score changes', () => {
    const room = dualTable();
    finishBoardOne(room);
    assert.equal(room.boards!.BOARD_1.phase, 'WAITING_FOR_OTHER_BOARD');
    assert.equal(room.phase, 'TRICK_PLAY');
    assert.deepEqual(room.teamScores, [0, 0]);
    assert.ok(roomView(room, 'p0').players.slice(1).every((player) => player.hand === null));
    finishBoardTwo(room);
    assert.equal(room.phase, 'ROUND_OVER');
    assert.deepEqual(room.roundTeamPoints, [0, 6]);
    assert.deepEqual(room.teamScores, [0, 6], 'GT-015 both boards count for the shared team');
  });

  test('GT-021 the higher total wins when both teams cross the target together', () => {
    const room = dualTable(5);
    room.teamScores = [7, 0];
    finishBoardOne(room);
    finishBoardTwo(room);
    assert.equal(room.phase, 'MATCH_OVER');
    assert.equal(room.matchWinnerTeam, 0);
    assert.deepEqual(room.matchReport!.players.map((player) => player.won), [true, false, true, false]);
  });

  test('GT-021 an exact tie at the target plays sudden death', () => {
    const room = dualTable(5);
    room.teamScores = [6, 0];
    finishBoardOne(room);
    finishBoardTwo(room);
    assert.equal(room.suddenDeath, true);
    assert.equal(room.phase, 'ROUND_OVER');
    assert.equal(room.matchReport, null);
  });
});

test('a player only ever receives their own cards', () => {
  const { room } = startedTable({ players: 3 });
  dealHands(room, ['8H 9H 10C JS QS', 'AH KC QC 7D 6D', 'AC JC 9D 8D 10S']);
  for (const viewer of room.players) {
    const view = roomView(room, viewer.id);
    const text = JSON.stringify(view);
    for (const other of room.players) {
      if (other.id === viewer.id) continue;
      for (const { id } of other.hand) assert.ok(!text.includes(id), `${viewer.id} can see ${id}`);
    }
    assert.deepEqual(view.players.find(({ id }) => id === viewer.id)!.hand, viewer.hand);
    assert.ok(cards('AD KD').every(({ id }) => !text.includes(id)), 'the undealt deck stays hidden');
  }
});
