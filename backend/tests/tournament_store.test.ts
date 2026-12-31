import assert from 'node:assert/strict';
import { describe, test } from 'node:test';

import {
  TournamentStore,
  tournamentView,
  type Tournament,
} from '../src/tournaments/tournament_store.js';

const refusedWith = (code: string) => (error: { code?: string }) => error.code === code;
const seat = (id: string) => ({ playerId: id, playerName: id, socketId: `socket ${id}` });
const ids = (count: number) => Array.from({ length: count }, (_, index) => `p${index + 1}`);

function lobby(count: number): { store: TournamentStore; tournament: Tournament } {
  const store = new TournamentStore(() => false);
  const tournament = store.create({ ...seat('p1'), targetScore: 5 });
  for (const id of ids(count).slice(1)) store.join({ ...seat(id), code: tournament.code });
  return { store, tournament };
}

/** Gives every open match a table, and lets the first team win it. */
function playRound(store: TournamentStore, tournament: Tournament): void {
  for (const match of store.matchesToSeat(tournament)) {
    match.roomCode = `R${tournament.rounds.length}${match.teamIds.join('')}`;
  }
  for (const { roomCode, winnerTeamId } of [...tournament.rounds.at(-1)!.matches]) {
    if (winnerTeamId === null) store.updateScore(tournament, roomCode!, [5, 2], 0);
  }
}

describe('a tournament lobby', () => {
  test('takes 4 to 16 players and starts only with an even number', () => {
    for (const [count, code] of [[2, 'NOT_ENOUGH_PLAYERS'], [5, 'ODD_PLAYERS']] as const) {
      const { store, tournament } = lobby(count);
      assert.throws(() => store.start(tournament.code, 'p1'), refusedWith(code));
    }
    const { store, tournament } = lobby(16);
    assert.throws(() => store.join({ ...seat('late'), code: tournament.code }), refusedWith('TOURNAMENT_FULL'));
    assert.throws(() => store.start(tournament.code, 'p2'), refusedWith('HOST_ONLY'));
    store.disconnect('p3', 'socket p3');
    assert.throws(() => store.start(tournament.code, 'p1'), refusedWith('PLAYERS_NOT_CONNECTED'));
    store.join({ ...seat('p3'), code: tournament.code });
    store.start(tournament.code, 'p1');
    assert.throws(() => store.join({ ...seat('late'), code: tournament.code }), refusedWith('TOURNAMENT_STARTED'));
  });

  test('lets anyone choose a partner without losing or doubling a player', () => {
    for (const count of [4, 5, 6, 7]) {
      for (const chooser of ids(count)) {
        for (const partner of ids(count)) {
          if (chooser === partner) continue;
          const { store, tournament } = lobby(count);
          store.choosePartner(tournament.code, chooser, partner);
          const { players } = tournamentView(tournament, chooser);
          const teamOf = (id: string) => players.find((player) => player.id === id)!.teamId;
          assert.equal(teamOf(chooser), teamOf(partner), `${chooser} chose ${partner} of ${count}`);
          assert.deepEqual(players.map(({ id }) => id).sort(), ids(count).sort());
        }
      }
    }
    const { store, tournament } = lobby(4);
    for (const wrong of ['p1', 'stranger', undefined]) {
      assert.throws(() => store.choosePartner(tournament.code, 'p1', wrong as string), refusedWith('INVALID_PARTNER'));
    }
  });

  test('keeps the other pairs when somebody leaves, and closes with its host', () => {
    const { store, tournament } = lobby(6);
    store.leave(tournament.code, 'p2');
    assert.deepEqual(tournament.players.map(({ id }) => id), ['p1', 'p6', 'p3', 'p4', 'p5']);
    store.leave(tournament.code, 'p5');
    assert.deepEqual(tournament.players.map(({ id }) => id), ['p1', 'p6', 'p3', 'p4']);
    assert.equal(store.leave(tournament.code, 'p1').closed, true);
    assert.throws(() => store.preview(tournament.code, 'p2'), refusedWith('TOURNAMENT_NOT_FOUND'));
  });
});

describe('a knockout', () => {
  for (const [players, rounds] of [[4, 1], [6, 2], [8, 2], [10, 3], [12, 3], [14, 3], [16, 3]] as const) {
    test(`of ${players} players has one champion after ${rounds} ${rounds === 1 ? 'round' : 'rounds'}`, () => {
      const { store, tournament } = lobby(players);
      store.start(tournament.code, 'p1');
      const lost = new Set<number>();
      const rested: number[] = [];
      for (let round = 1; tournament.phase === 'PLAYING'; round += 1) {
        assert.ok(round <= rounds);
        const current = tournament.rounds.at(-1)!;
        const playing = [...current.matches.flatMap(({ teamIds }) => teamIds), ...(current.byeTeamId === null ? [] : [current.byeTeamId])];
        assert.equal(new Set(playing).size, playing.length, 'nobody plays twice in a round');
        assert.equal(playing.length, players / 2 - lost.size, 'everyone still in it is in the round');
        assert.ok(playing.every((team) => !lost.has(team)));
        if (current.byeTeamId !== null) rested.push(current.byeTeamId);
        playRound(store, tournament);
        for (const { teamIds, winnerTeamId } of current.matches) lost.add(teamIds.find((id) => id !== winnerTeamId)!);
        store.startNextRound(tournament);
      }
      assert.equal(tournament.rounds.length, rounds);
      assert.equal(tournament.rounds.at(-1)!.name, 'Final');
      assert.equal(lost.size, players / 2 - 1);
      assert.ok(!lost.has(tournament.championTeamId!));
      assert.equal(new Set(rested).size, rested.length, 'no team rests twice');
    });
  }

  test('seats partners opposite each other and counts a result once', () => {
    const { store, tournament } = lobby(4);
    store.start(tournament.code, 'p1');
    const [match] = store.matchesToSeat(tournament);
    const seats = store.seatsFor(tournament, match!).map(({ id }) => id);
    assert.deepEqual([seats[0], seats[2]], tournament.teams[match!.teamIds[0]]);
    assert.deepEqual([seats[1], seats[3]], tournament.teams[match!.teamIds[1]]);
    match!.roomCode = 'TABLE';
    assert.equal(tournamentView(tournament, 'p3').myRoomCode, 'TABLE');
    assert.equal(tournamentView(tournament, 'stranger').myRoomCode, null);
    assert.equal(store.updateScore(tournament, 'TABLE', [0, 0], null), false);
    assert.equal(store.updateScore(tournament, 'TABLE', [2, 0], null), true);
    assert.equal(store.updateScore(tournament, 'TABLE', [2, 5], 1), true);
    assert.equal(store.updateScore(tournament, 'TABLE', [9, 5], 0), false);
    assert.equal(tournament.championTeamId, match!.teamIds[1]);
    assert.equal(tournamentView(tournament, 'p3').myRoomCode, null);
  });

  test('a team that has gone home loses its next match without playing', () => {
    const { store, tournament } = lobby(6);
    store.start(tournament.code, 'p1');
    const rested = tournament.rounds[0]!.byeTeamId!;
    for (const id of tournament.teams[rested]!) store.leave(tournament.code, id);
    playRound(store, tournament);
    store.startNextRound(tournament);
    assert.equal(tournament.phase, 'FINISHED');
    assert.notEqual(tournament.championTeamId, rested);
  });
});
