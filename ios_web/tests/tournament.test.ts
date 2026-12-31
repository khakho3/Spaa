import assert from 'node:assert/strict';
import { test } from 'node:test';

import { standing, startProblem, teamLabel } from '../src/game/tournament.ts';
import type { Tournament } from '../src/game/types.ts';

const cup = (count: number, changes: Partial<Tournament> = {}): Tournament => ({
  serverTime: 0, code: 'CUPAA', hostId: 'p0', myPlayerId: 'p1', phase: 'LOBBY', targetScore: 10,
  includeAces: true, includeAceOfSpades: false, turnTimerSeconds: 12, minPlayers: 4, maxPlayers: 16,
  players: Array.from({ length: count }, (_, place) => ({
    id: `p${place}`, name: `P${place}`, connected: true, left: false, teamId: Math.floor(place / 2),
  })),
  rounds: [], nextRoundAt: null, championTeamId: null, myRoomCode: null, ...changes,
});

test('the host is told what is missing until everyone has a partner', () => {
  assert.equal(startProblem(cup(1)), '3 more players needed');
  assert.equal(startProblem(cup(3)), '1 more player needed');
  assert.equal(startProblem(cup(5)), 'One player still needs a partner');
  assert.equal(startProblem(cup(6)), null);
  const away = cup(4);
  away.players[2]!.connected = false;
  assert.match(startProblem(away)!, /reconnect/);
});

test('a team is named after its players, the viewer first', () => {
  assert.equal(teamLabel(cup(4), 0), 'You & P0');
  assert.equal(teamLabel(cup(4), 1), 'P2 & P3');
});

test('a player knows whether they play, wait, are out, or have won', () => {
  const match = (winnerTeamId: number | null) =>
    [{ name: 'Semi-final', byeTeamId: 2, matches: [{ teamIds: [0, 1] as [number, number], scores: [0, 0] as [number, number], winnerTeamId }] }];
  assert.equal(standing(cup(6)), 'LOBBY');
  assert.equal(standing(cup(6, { phase: 'PLAYING', rounds: match(null), myRoomCode: 'TABLE' })), 'PLAYING');
  assert.equal(standing(cup(6, { phase: 'PLAYING', rounds: match(0) })), 'WAITING');
  assert.equal(standing(cup(6, { phase: 'PLAYING', rounds: match(1) })), 'OUT');
  assert.equal(standing(cup(6, { phase: 'PLAYING', rounds: match(null), myPlayerId: 'p4' })), 'WAITING');
  assert.equal(standing(cup(6, { phase: 'FINISHED', rounds: match(0), championTeamId: 0 })), 'CHAMPION');
});
