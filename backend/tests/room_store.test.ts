import assert from 'node:assert/strict';
import { describe, mock, test } from 'node:test';

import {
  finishShuffle,
  GameError,
  isBotSeat,
  nextRound,
  playAiTurns,
  roomView,
  syncAwayTurnDeadline,
} from '../src/game/rules.js';
import { timings } from '../src/game/timing.js';
import type { Room } from '../src/game/types.js';
import { RoomStore } from '../src/rooms/room_store.js';
import { dealHands, playTrick, startedTable } from './support/table.js';

const rejects = (code: string, action: () => void) =>
  assert.throws(action, (error) => error instanceof GameError && error.code === code);
const seatOf = (room: Room, playerId: string) => room.players.find(({ id }) => id === playerId)!;

/** p1 wins the match in one round. */
function finishedMatch(players: 2 | 3 = 2) {
  const { store, room } = startedTable({ players, targetScore: 3 });
  const hands = ['8H 9H 10H JS QS', 'AH KH QH 8C 6D', '7S 8S 9S 7C KS'].slice(0, players);
  dealHands(room, hands, players === 3 ? 2 : 0);
  for (let trick = 0; trick < 5; trick += 1) {
    playTrick(room, Object.fromEntries(
      room.players.map((player, seat) => [player.id, hands[seat]!.split(' ')[trick]!]),
    ));
  }
  return { store, room };
}

describe('the lobby', () => {
  test('rejects bad codes, full tables, and late arrivals', () => {
    const store = new RoomStore();
    const room = store.createRoom({ playerId: 'p0', playerName: 'P0', socketId: 's0', targetScore: 5 });
    const join = (roomCode: unknown, playerId = 'p9') => store.joinRoom({
      roomCode: roomCode as string, playerId, playerName: playerId, socketId: playerId,
    });
    rejects('ROOM_NOT_FOUND', () => join('ZZZZZ'));
    rejects('INVALID_ROOM_CODE', () => join('ABC'));
    rejects('INVALID_ROOM_CODE', () => join(undefined));
    join(room.code.toLowerCase(), 'p1');
    rejects('ROOM_FULL', () => join(room.code, 'p2'));
    store.startRoom(room.code, 'p0');
    rejects('GAME_ALREADY_STARTED', () => join(room.code, 'p2'));
  });

  test('a guest may leave, but the host closes the table instead', () => {
    const store = new RoomStore();
    const room = store.createRoom({
      playerId: 'p0', playerName: 'P0', socketId: 's0', targetScore: 5, maxPlayers: 3,
    });
    store.joinRoom({ roomCode: room.code, playerId: 'p1', playerName: 'P1', socketId: 's1' });
    rejects('HOST_MUST_CLOSE_ROOM', () =>
      store.leaveRoom({ roomCode: room.code, playerId: 'p0', socketId: 's0' }));
    const { closed } = store.leaveRoom({ roomCode: room.code, playerId: 'p1', socketId: 's1' });
    assert.equal(closed, false);
    assert.deepEqual(room.players.map(({ id }) => id), ['p0']);
  });
});

describe('leaving a started match', () => {
  test('hands the seat to the AI, which then takes the waiting turn', () => {
    const { store, room } = startedTable({ players: 2 });
    dealHands(room, ['8H 9H 10H JS QS', 'AH KH QH 8C 6D']);
    assert.equal(room.turnPlayerId, 'p1');
    const { closed } = store.leaveRoom({ roomCode: room.code, playerId: 'p1', socketId: 's1' });
    assert.equal(closed, false);
    assert.equal(isBotSeat(room, 'p1'), true);
    assert.equal(roomView(room, 'p0').players[1]!.autopilot, true);
    playAiTurns(room);
    assert.equal(room.currentTrick.length, 1);
    assert.equal(room.currentTrick[0]!.playerId, 'p1');
  });

  test('coming back returns the same seat, hand, and score', () => {
    const { store, room } = startedTable({ players: 2 });
    dealHands(room, ['8H 9H 10H JS QS', 'AH KH QH 8C 6D']);
    seatOf(room, 'p1').score = 4;
    store.leaveRoom({ roomCode: room.code, playerId: 'p1', socketId: 's1' });
    store.joinRoom({ roomCode: room.code, playerId: 'p1', playerName: 'P1', socketId: 'new' });
    assert.equal(isBotSeat(room, 'p1'), false);
    assert.equal(seatOf(room, 'p1').score, 4);
    assert.equal(seatOf(room, 'p1').hand.length, 5);
    playAiTurns(room);
    assert.equal(room.currentTrick.length, 0, 'the AI must not move for a player who is back');
  });

  test('closes the table once no people remain', () => {
    const store = new RoomStore();
    const room = store.createAiRoom({ playerId: 'p0', playerName: 'P0', socketId: 's0', targetScore: 5 });
    const { closed } = store.leaveRoom({ roomCode: room.code, playerId: 'p0', socketId: 's0' });
    assert.equal(closed, true);
    assert.equal(store.isOpen(room), false);
  });

  test('a stale socket cannot give up a seat that moved to a newer one', () => {
    const { store, room } = startedTable({ players: 2 });
    store.joinRoom({ roomCode: room.code, playerId: 'p1', playerName: 'P1', socketId: 'new' });
    rejects('NOT_IN_ROOM', () =>
      store.leaveRoom({ roomCode: room.code, playerId: 'p1', socketId: 's1' }));
  });

  test('anyone may ask an AI-held round winner to deal', () => {
    const { store, room } = startedTable({ players: 2 });
    dealHands(room, ['8H 9H 10H JS QS', 'AH KH QH 8C 6D']);
    for (const [p0, p1] of [['8H', 'AH'], ['9H', 'KH'], ['10H', 'QH'], ['JS', '8C'], ['QS', '6D']]) {
      playTrick(room, { p0: p0!, p1: p1! });
    }
    rejects('ROUND_WINNER_ONLY', () => nextRound(room, 'p0'));
    store.leaveRoom({ roomCode: room.code, playerId: 'p1', socketId: 's1' });
    nextRound(room, 'p0');
    assert.equal(room.shufflerId, 'p1', 'the winner still deals');
  });
});

test('taking a new seat gives up every other table', () => {
  const store = new RoomStore();
  const solo = store.createAiRoom({ playerId: 'p0', playerName: 'P0', socketId: 's0', targetScore: 5 });
  const lobby = store.createRoom({ playerId: 'p0', playerName: 'P0', socketId: 's0', targetScore: 5 });
  store.joinRoom({ roomCode: lobby.code, playerId: 'p1', playerName: 'P1', socketId: 's1' });
  const next = store.createAiRoom({ playerId: 'p0', playerName: 'P0', socketId: 's0', targetScore: 5 });
  const departed = store.releaseOtherTables('p0', next.code);
  assert.deepEqual(departed.map(({ room }) => room.code), [solo.code, lobby.code]);
  assert.ok(departed.every(({ closed }) => closed));
  assert.equal(store.isOpen(next), true);
});

describe('rematch', () => {
  test('starts only when everyone here agrees, and resets the match', () => {
    const { store, room } = finishedMatch();
    assert.equal(room.phase, 'MATCH_OVER');
    store.voteRematch(room.code, 'p0');
    assert.equal(room.phase, 'MATCH_OVER');
    assert.deepEqual(roomView(room, 'p1').rematch, { votes: ['p0'], needed: ['p0', 'p1'] });
    store.voteRematch(room.code, 'p1');
    assert.equal(room.phase, 'SHUFFLING');
    assert.equal(room.shufflerId, 'p1', 'the last round winner deals');
    assert.deepEqual(room.players.map(({ score }) => score), [0, 0]);
    assert.deepEqual(
      [room.matchNumber, room.roundNumber, room.matchWinnerId, room.matchReport, room.tallies],
      [2, 0, null, null, {}],
    );
  });

  test('asks again when someone leaves, then lets the AI cover them', () => {
    const { store, room } = finishedMatch(3);
    store.voteRematch(room.code, 'p0');
    store.leaveRoom({ roomCode: room.code, playerId: 'p2', socketId: 's2' });
    assert.deepEqual(room.rematchVotes, []);
    store.voteRematch(room.code, 'p0');
    store.voteRematch(room.code, 'p1');
    assert.equal(room.phase, 'SHUFFLING');
    assert.equal(isBotSeat(room, 'p2'), true);
  });

  test('is refused while a match is still running', () => {
    const { store, room } = startedTable({ players: 2 });
    rejects('MATCH_NOT_OVER', () => store.voteRematch(room.code, 'p0'));
  });
});

describe('tables that would otherwise wait forever', () => {
  test('private tables limit how long a cut may take; solo tables never do', () => {
    const { room } = startedTable({ players: 2 });
    finishShuffle(room, room.shuffleToken);
    assert.ok(room.actionEndsAt! > Date.now());
    const solo = new RoomStore().createAiRoom({
      playerId: 'p0', playerName: 'P0', socketId: 's0', targetScore: 5,
    });
    finishShuffle(solo, solo.shuffleToken);
    assert.equal(solo.actionEndsAt, null);
  });

  test('with the timer off, only a disconnected player gets a deadline', () => {
    const { store, room } = startedTable({ players: 2, turnTimerSeconds: 0 });
    dealHands(room, ['8H 9H 10H JS QS', 'AH KH QH 8C 6D']);
    syncAwayTurnDeadline(room);
    assert.equal(room.turnEndsAt, null);
    store.disconnectPlayer('p1', 's1');
    syncAwayTurnDeadline(room);
    assert.ok(room.turnEndsAt! > Date.now());
    store.joinRoom({ roomCode: room.code, playerId: 'p1', playerName: 'P1', socketId: 'new' });
    syncAwayTurnDeadline(room);
    assert.equal(room.turnEndsAt, null);
  });

  test('an empty table pauses, then gives the first person back a full turn', () => {
    const { store, room } = startedTable({ players: 2, turnTimerSeconds: 12 });
    dealHands(room, ['8H 9H 10H JS QS', 'AH KH QH 8C 6D']);
    store.disconnectPlayer('p0', 's0');
    store.disconnectPlayer('p1', 's1');
    room.turnEndsAt = Date.now() - 60_000;
    store.joinRoom({ roomCode: room.code, playerId: 'p1', playerName: 'P1', socketId: 'new' });
    assert.ok(room.turnEndsAt! > Date.now() + 11_000);
  });

  test('abandoned tables are swept, occupied ones are kept', () => {
    mock.timers.enable({ apis: ['Date'] });
    try {
      const { store, room } = startedTable({ players: 2 });
      store.disconnectPlayer('p0', 's0');
      mock.timers.tick(60_000);
      assert.deepEqual(store.sweepAbandoned(30_000), [], 'p1 is still connected');
      store.disconnectPlayer('p1', 's1');
      assert.deepEqual(store.sweepAbandoned(30_000), []);
      mock.timers.tick(30_000);
      assert.deepEqual(store.sweepAbandoned(30_000), [room]);
      assert.equal(store.isOpen(room), false);
    } finally {
      mock.timers.reset();
    }
  });
});

test('the confirmed 10-second shuffle and 2-second card flight are unchanged', () => {
  assert.equal(timings.shuffle, 10_000);
  assert.equal(timings.cardFlight, 2_000);
  assert.equal(timings.cardFlight + timings.trickReview, 2_250);
});
