import assert from 'node:assert/strict';
import { after, before, mock, test } from 'node:test';

import type { FriendsView } from '../src/friends/friend_store.js';
import { startTestServer, useFastTimings, type TestPlayer, type TestServer } from './support/server.js';

let server: TestServer;

before(async () => {
  useFastTimings();
  mock.method(console, 'warn', () => {});
  mock.method(console, 'error', () => {});
  server = await startTestServer();
});
after(() => server.close());

async function tournamentOf(prefix: string, count: number): Promise<{ code: string; players: TestPlayer[] }> {
  const players = await Promise.all(Array.from({ length: count }, (_, index) => server.connect(`${prefix} ${index + 1}`)));
  const created = await players[0]!.call('create_tournament', { targetScore: 2 });
  const code = created.data.tournament.code as string;
  for (const player of players.slice(1)) {
    assert.equal((await player.call('join_tournament', { code })).ok, true);
  }
  return { code, players };
}

test('six people play a whole tournament, and everyone sees the same champion', async () => {
  const { code, players } = await tournamentOf('cup', 6);
  for (const player of players) {
    player.autoplay();
    player.followTournament();
  }
  const partner = await players[0]!.call('choose_tournament_partner', { code, partnerId: 'cup 5' });
  const teams = partner.data.tournament.players as Array<{ id: string; teamId: number }>;
  const teamOf = (id: string) => teams.find((entry) => entry.id === id)!.teamId;
  assert.equal(teamOf('cup 1'), teamOf('cup 5'));

  assert.equal((await players[0]!.call('start_tournament', { code })).ok, true);
  const finals = await Promise.all(players.map((player) =>
    player.untilTournament(({ phase }) => phase === 'FINISHED')));
  assert.equal(new Set(finals.map(({ championTeamId }) => championTeamId)).size, 1);
  assert.deepEqual(finals[0]!.rounds.map(({ name }) => name), ['Semi-final', 'Final']);
  assert.ok(finals[0]!.rounds[1]!.matches[0]!.scores.some((score) => score >= 2));

  // Each match counts for the people who played it, and cannot be played again.
  const champion = finals[0]!.players.find(({ teamId }) => teamId === finals[0]!.championTeamId)!.id;
  assert.ok(server.stats.profile(champion, null).matchesWon >= 1);
  const winner = players.find(({ id }) => id === champion)!;
  const table = winner.states.at(-1)!;
  assert.equal(table.tournament?.roundName, 'Final');
  assert.equal(table.rematch, null);
  assert.equal((await winner.call('rematch', { roomCode: table.roomCode })).error?.code, 'TOURNAMENT_MATCH');
});

test('a tournament goes on when people walk out, and they may come back', async () => {
  const { code, players } = await tournamentOf('exit', 4);
  const [host, second, ...others] = players;
  for (const player of [host!, ...others]) {
    player.autoplay();
    player.followTournament();
  }
  second!.followTournament();
  await host!.call('start_tournament', { code });
  const seat = await second!.until(({ phase }) => phase !== 'WAITING_FOR_PLAYERS');
  await second!.call('leave_room', { roomCode: seat.roomCode });
  const without = await host!.untilTournament(({ players: all }) => all.some(({ left }) => left));
  assert.equal(without.players.find(({ left }) => left)!.id, 'exit 2');
  const back = await second!.call('join_tournament', { code });
  assert.equal(back.ok, true);
  assert.ok(back.data.tournament.players.every(({ left }: { left: boolean }) => !left));
  await second!.call('leave_tournament', { code });
  await host!.untilTournament(({ phase }) => phase === 'FINISHED');
});

test('a tournament ends even if a whole table is abandoned', async () => {
  const { code, players } = await tournamentOf('gone', 4);
  await players[0]!.call('start_tournament', { code });
  const { myRoomCode } = await players[0]!.untilTournament((state) => state.myRoomCode !== null);
  for (const player of players) assert.equal((await player.call('join_room', { roomCode: myRoomCode })).ok, true);
  for (const player of players) await player.call('leave_room', { roomCode: myRoomCode });
  const state = (await players[0]!.call('join_tournament', { code })).data.tournament;
  assert.equal(state.phase, 'FINISHED');
});

test('closing the lobby tells everyone, and one person is only ever in one place', async () => {
  const { code, players } = await tournamentOf('shut', 3);
  const closed = new Promise<{ code: string }>((resolve) => players[2]!.socket.once('tournament_closed', resolve));
  await players[1]!.call('create_room', { targetScore: 3, maxPlayers: 2 });
  await players[0]!.untilTournament(({ players: all }) => all.length === 2);
  await players[0]!.call('leave_tournament', { code });
  assert.equal((await closed).code, code);
  assert.equal((await players[1]!.call('join_tournament', { code })).error?.code, 'TOURNAMENT_NOT_FOUND');
});

test('friend requests arrive at once, and ids only work for people at the same table', async () => {
  const [ama, kofi, far] = await Promise.all(['f ama', 'f kofi', 'f far'].map((name) => server.connect(name)));
  const nextFriends = (player: TestPlayer) =>
    new Promise<FriendsView>((resolve) => player.socket.once('friends_changed', resolve));

  const room = await ama!.call('create_room', { targetScore: 3, maxPlayers: 2 });
  await kofi!.call('join_room', { roomCode: room.data.roomCode });
  assert.equal((await far!.call('send_friend_request', { playerId: 'f ama' })).error?.code, 'FRIEND_CODE_NOT_FOUND');

  const asked = nextFriends(kofi!);
  assert.equal((await ama!.call('send_friend_request', { playerId: 'f kofi' })).ok, true);
  assert.deepEqual((await asked).incoming, [{ id: 'f ama', name: 'f ama' }]);
  const accepted = nextFriends(ama!);
  await kofi!.call('answer_friend_request', { playerId: 'f ama', accept: true });
  assert.deepEqual((await accepted).friends, [{ id: 'f kofi', name: 'f kofi', online: true }]);

  const { code } = (await ama!.call('get_friends')).data.friends as FriendsView;
  assert.deepEqual((await far!.call('send_friend_request', { code })).data.friends.outgoing, [{ id: 'f ama', name: 'f ama' }]);
  kofi!.socket.disconnect();
  await ama!.until((state) => state.players.some(({ connected }) => !connected));
  assert.equal((await ama!.call('get_friends')).data.friends.friends[0].online, false);
});

test('nonsense in the new actions never stops the server', async () => {
  const player = await server.connect('careless too');
  for (const event of [
    'preview_tournament', 'create_tournament', 'join_tournament', 'choose_tournament_partner', 'start_tournament',
    'leave_tournament', 'get_friends', 'send_friend_request', 'answer_friend_request', 'remove_friend',
  ]) {
    player.socket.emit(event);
    player.socket.emit(event, null);
    player.socket.emit(event, { code: { $gt: '' }, playerId: ['x'], targetScore: 'ten' });
  }
  assert.equal((await player.call('join_tournament', { code: 'ZZZZZ' })).error?.code, 'TOURNAMENT_NOT_FOUND');
  assert.equal((await player.call('create_tournament', { targetScore: 0 })).error?.code, 'INVALID_TARGET_SCORE');
});
