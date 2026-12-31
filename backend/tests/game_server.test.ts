import assert from 'node:assert/strict';
import { after, before, describe, mock, test } from 'node:test';

import type { RoomView } from '../src/game/types.js';
import {
  openSocket,
  pause,
  startTestServer,
  useFastTimings,
  type TestPlayer,
  type TestServer,
} from './support/server.js';

let server: TestServer;

before(async () => {
  useFastTimings();
  // Rejected sign-ins and malformed requests are logged on purpose.
  mock.method(console, 'warn', () => {});
  mock.method(console, 'error', () => {});
  server = await startTestServer();
});
after(() => server.close());

const matchOver = (state: RoomView) => state.phase === 'MATCH_OVER';

/** Seats the named players at a private table and starts it when it is full. */
async function privateTable(
  names: string[],
  options: Record<string, unknown> = {},
): Promise<{ code: string; players: TestPlayer[] }> {
  const players = await Promise.all(names.map((name) => server.connect(name)));
  const created = await players[0]!.call('create_room', {
    targetScore: 3, maxPlayers: names.length, ...options,
  });
  const code = created.data.roomCode as string;
  for (const player of players.slice(1)) {
    assert.equal((await player.call('join_room', { roomCode: code })).ok, true);
  }
  return { code, players };
}

describe('connections', () => {
  test('refuse sockets that are not signed in', async () => {
    for (const token of [undefined, 'expired']) {
      const socket = openSocket(server.url, token);
      const error = await new Promise<Error>((resolve) => socket.once('connect_error', resolve));
      assert.match(error.message, /sign in/i);
      socket.disconnect();
    }
  });

  test('a request without a callback, or with nonsense in it, never stops the server', async () => {
    const player = await server.connect('careless');
    for (const event of ['cut_deck', 'play_card', 'leave_room', 'rematch', 'join_room', 'get_leaderboard']) {
      player.socket.emit(event);
      player.socket.emit(event, null);
      player.socket.emit(event, { roomCode: 'ZZZZZ' });
      player.socket.emit(event, { roomCode: { $gt: '' } }, 'not a function');
    }
    const reply = await player.call('join_room', { roomCode: 'ZZZZZ' });
    assert.equal(reply.error?.code, 'ROOM_NOT_FOUND');
    assert.equal((await fetch(`${server.url}/health`)).status, 200);
  });
});

test('choosing a partner reseats the table for everybody', async () => {
  const { code, players } = await privateTable(
    ['pair host', 'pair two', 'pair three', 'pair four'], { scoringMode: 'TEAM_2V2' },
  );
  const [host, second] = players;
  const teams = (state: RoomView) => Object.fromEntries(state.players.map((p) => [p.name, p.teamId]));
  const before = (await host!.call('choose_seat', { roomCode: code, seatIndex: 9 })).error?.code;
  assert.equal(before, 'INVALID_SEAT');

  const preview = await host!.call('preview_room', { roomCode: code });
  const seated = preview.data.preview.players as Array<{ id: string; name: string; seatIndex: number }>;
  const partnerId = seated.find((entry) => entry.seatIndex === 1)!.id;
  const reply = await host!.call('choose_partner', { roomCode: code, partnerId });
  assert.equal(reply.ok, true);
  const state = reply.data.state as RoomView;
  const mine = state.players.find((entry) => entry.id === state.myPlayerId)!;
  const partner = state.players.find((entry) => entry.id === partnerId)!;
  assert.equal(partner.teamId, mine.teamId);
  assert.equal(partner.seatIndex, (mine.seatIndex + 2) % 4);
  assert.deepEqual(Object.values(teams(state)).sort(), [0, 0, 1, 1]);

  // The others hear about it without asking.
  await second!.until((view) => view.players.find((entry) => entry.id === partnerId)?.seatIndex === partner.seatIndex);
});

// Every test uses its own players and tables, so these can share one server at the same time.
describe('whole matches', { concurrency: true }, () => {
  for (const [label, options] of [
    ['heads-up', { playerCount: 2 }],
    ['four-player', { playerCount: 4 }],
    ['Team 2v2', { playerCount: 4, scoringMode: 'TEAM_2V2' }],
  ] as const) {
    test(`a ${label} match against the AI plays to the end and is recorded`, async () => {
      const name = `solo ${label}`;
      const player = await server.connect(name);
      player.autoplay();
      await player.call('quick_match_ai', { targetScore: 3, aiDifficulty: 'CASUAL', ...options });
      const final = await player.until(matchOver);
      const mine = final.matchReport!.players.find(({ playerId }) => playerId === name)!;
      while (player.progress.length === 0) await pause(5);
      assert.equal(player.progress.length, 1);
      assert.equal(player.progress[0]!.won, mine.won);
      assert.equal(server.stats.profile(name, null).matchesPlayed, 1);

      await player.call('rematch', { roomCode: final.roomCode });
      const next = await player.until((state) => state.matchNumber === 2 && state.phase === 'SHUFFLING');
      assert.ok(next.players.every(({ score }) => score === 0));
      await player.call('leave_room', { roomCode: final.roomCode });
    });
  }

  test('two people finish a private match and see the same result', async () => {
    const { code, players } = await privateTable(['host1', 'guest1']);
    for (const player of players) player.autoplay();
    await players[0]!.call('start_room', { roomCode: code });
    const finals = await Promise.all(players.map((player) => player.until(matchOver)));
    assert.equal(finals[0]!.matchWinnerId, finals[1]!.matchWinnerId);
    assert.deepEqual(finals[0]!.matchReport, finals[1]!.matchReport);

    // No message sent at any point may reveal another player's hand.
    for (const player of players) {
      for (const state of player.states) {
        for (const seat of state.players) {
          if (seat.id !== player.id) assert.equal(seat.hand, null);
        }
      }
    }
    const wins = ['host1', 'guest1'].map((id) => server.stats.profile(id, null).matchesWon);
    assert.deepEqual(wins.sort(), [0, 1]);
  });
});

describe('leaving a match', { concurrency: true }, () => {
  test('the AI finishes for the person who left, and it counts as their loss', async () => {
    const { code, players: [host, guest] } = await privateTable(['host2', 'guest2'], { turnTimerSeconds: 0 });
    host!.autoplay();
    await host!.call('start_room', { roomCode: code });
    await guest!.until((state) => state.phase === 'SHUFFLING');
    assert.equal((await guest!.call('leave_room', { roomCode: code })).ok, true);
    const seenByGuest = guest!.states.length;
    const final = await host!.until(matchOver);
    assert.equal(final.players[1]!.autopilot, true);
    assert.equal(guest!.states.length, seenByGuest, 'no more updates reach the person who left');
    const record = server.stats.profile('guest2', null);
    assert.deepEqual([record.matchesPlayed, record.matchesWon, record.xp], [1, 0, 0]);
  });

  test('starting another table gives up the old one instead of showing both', async () => {
    const player = await server.connect('hopper');
    const first = (await player.call('quick_match_ai', { targetScore: 50 })).data.roomCode;
    const second = (await player.call('quick_match_ai', { targetScore: 50 })).data.roomCode;
    const alreadySeen = player.states.length;
    await pause(120);
    const later = player.states.slice(alreadySeen);
    assert.ok(later.length > 0);
    assert.ok(later.every(({ roomCode }) => roomCode === second));
    assert.ok(!later.some(({ roomCode }) => roomCode === first));
    assert.equal((await player.call('preview_room', { roomCode: first })).error?.code, 'ROOM_NOT_FOUND');
    await player.call('leave_room', { roomCode: second });
  });

  test('closing a lobby tells the guests', async () => {
    const { code, players: [host, guest] } = await privateTable(['host3', 'guest3']);
    await host!.call('close_room', { roomCode: code });
    while (guest!.closedRooms.length === 0) await pause(5);
    assert.deepEqual(guest!.closedRooms, [code]);
    assert.deepEqual(host!.closedRooms, []);
  });
});

describe('a player who disappears', { concurrency: true }, () => {
  test('cannot stall the cut, the turn, or the next deal, even with the timer off', async () => {
    const { code, players: [host, guest] } = await privateTable(['host4', 'guest4'], { turnTimerSeconds: 0 });
    host!.autoplay();
    await host!.call('start_room', { roomCode: code });
    guest!.socket.disconnect();
    const final = await host!.until(matchOver);
    assert.equal(final.players[1]!.connected, false);
    assert.equal(final.players[1]!.autopilot, false);
  });

  test('can rejoin with the same code and carries on in the same seat', async () => {
    const { code, players: [host, guest] } = await privateTable(['host5', 'guest5'], { targetScore: 500 });
    await host!.call('start_room', { roomCode: code });
    guest!.socket.disconnect();
    await host!.until((state) => state.players[1]?.connected === false);
    const returned = await server.connect('guest5');
    const reply = await returned.call('join_room', { roomCode: code });
    assert.equal(reply.data.state.players[1].id, 'guest5');
    assert.equal(reply.data.state.players[1].connected, true);
    await returned.call('leave_room', { roomCode: code });
    await host!.call('leave_room', { roomCode: code });
  });
});

test('profiles and the leaderboard are available on request', async () => {
  const player = await server.connect('reader');
  const profile = (await player.call('get_profile')).data.profile;
  assert.equal(profile.rank, 'New Face');
  assert.ok(profile.achievements.length > 5);
  const board = (await player.call('get_leaderboard', { scope: 'WEEK' })).data.leaderboard;
  assert.equal(board.scope, 'WEEK');
  assert.ok(Array.isArray(board.entries));
});
