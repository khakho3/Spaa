import assert from 'node:assert/strict';
import { mkdtemp, readdir, readFile, rm, writeFile } from 'node:fs/promises';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { after, before, describe, mock, test } from 'node:test';

import { playerNames } from '../src/auth/supabase_auth.js';
import { matchXp, rankFor, weekId, type MatchResult } from '../src/stats/progression.js';
import { StatsStore } from '../src/stats/stats_store.js';

const tally = {
  roundsWon: 3, points: 10, dry6: 0, dry7: 0, chains: 0, doubleSixes: 0, bestRound: 3,
};
const match = (overrides: Partial<MatchResult> = {}): MatchResult => ({
  won: true, forfeited: false, teamGame: false, opponents: 'HUMAN', targetScore: 10, tally, ...overrides,
});

describe('XP', () => {
  test('beating people is worth more than beating any AI', () => {
    const xp = (['HUMAN', 'DRY_6_MASTER', 'STREET_PRO', 'CASUAL'] as const)
      .map((opponents) => matchXp(match({ opponents })));
    assert.deepEqual(xp, [150, 90, 60, 30]);
  });

  test('a loss still pays for points won, and walking out pays nothing', () => {
    assert.equal(matchXp(match({ won: false })), 100);
    assert.equal(matchXp(match({ forfeited: true })), 0);
  });

  test('short targets and huge targets cannot be farmed', () => {
    const quick = matchXp(match({ targetScore: 1, tally: { ...tally, points: 1 } }));
    assert.equal(quick, 15);
    const huge = matchXp(match({ targetScore: 1_000_000, tally: { ...tally, points: 1 } }));
    assert.equal(huge, 85);
  });

  test('ranks follow XP', () => {
    assert.deepEqual([0, 99, 100, 10_000].map((xp) => rankFor(xp).title), [
      'New Face', 'New Face', 'Regular', 'Spa Legend',
    ]);
  });
});

describe('player records', () => {
  test('track streaks, forfeits, and achievements earned once', () => {
    const stats = StatsStore.inMemory();
    const first = stats.recordMatch('a', 'Ama', match());
    assert.deepEqual(first.newAchievements.map(({ id }) => id), ['first_win', 'human_win']);
    assert.equal(first.rankUp, 'Regular');
    assert.deepEqual(stats.recordMatch('a', 'Ama', match()).newAchievements, []);
    const third = stats.recordMatch('a', 'Ama', match());
    assert.deepEqual(third.newAchievements.map(({ id }) => id), ['streak_3']);

    const forfeit = stats.recordMatch('a', 'Ama', match({ won: true, forfeited: true }));
    assert.equal(forfeit.won, false);
    const { matchesPlayed, matchesWon, streak, bestStreak } = forfeit.profile;
    assert.deepEqual([matchesPlayed, matchesWon, streak, bestStreak], [4, 3, 0, 3]);
  });

  test('a new player has an empty profile and is not on the board', () => {
    const stats = StatsStore.inMemory();
    const profile = stats.profile('new', 'Esi');
    assert.deepEqual([profile.name, profile.xp, profile.rank], ['Esi', 0, 'New Face']);
    assert.deepEqual(profile.nextRank, { title: 'Regular', xp: 100 });
    assert.ok(profile.achievements.every(({ earnedAt }) => earnedAt === null));
    assert.equal(stats.leaderboard('ALL_TIME', 'new').me, null);
  });
});

describe('the leaderboard', () => {
  test('ranks by XP, marks the viewer, and never sends player ids', () => {
    const stats = StatsStore.inMemory();
    stats.recordMatch('id-ama', 'Ama', match({ opponents: 'CASUAL' }));
    stats.recordMatch('id-kofi', 'Kofi', match());
    stats.recordMatch('id-hidden', null, match({ opponents: 'STREET_PRO' }));
    const board = stats.leaderboard('ALL_TIME', 'id-ama');
    assert.deepEqual(
      board.entries.map(({ position, name, isMe }) => [position, name, isMe]),
      [[1, 'Kofi', false], [2, 'Spa player', false], [3, 'Ama', true]],
    );
    assert.equal(board.me?.position, 3);
    assert.ok(!JSON.stringify(board).includes('id-'));
  });

  test('the weekly board starts again on Monday', () => {
    const stats = StatsStore.inMemory();
    const sunday = new Date('2026-12-27T23:59:00Z');
    const monday = new Date('2026-12-28T00:00:00Z');
    stats.recordMatch('a', 'Ama', match(), sunday);
    assert.equal(stats.leaderboard('WEEK', 'a', sunday).entries[0]?.xp, 150);
    assert.deepEqual(stats.leaderboard('WEEK', 'a', monday).entries, []);
    assert.equal(stats.leaderboard('ALL_TIME', 'a', monday).entries.length, 1);
    assert.equal(stats.recordMatch('a', 'Ama', match(), monday).profile.week.xp, 150);
  });

  test('ISO weeks are right around New Year', () => {
    assert.equal(weekId(new Date('2026-12-31T12:00:00Z')), '2026-W53');
    assert.equal(weekId(new Date('2027-01-03T12:00:00Z')), '2026-W53');
    assert.equal(weekId(new Date('2027-01-04T00:00:00Z')), '2027-W01');
  });
});

describe('names shown to strangers', () => {
  test('use the chosen name, else only a first name, and never an email', () => {
    assert.equal(playerNames({ display_name: ' Ama K ' }, 'x@y.z').publicName, 'Ama K');
    const google = playerNames({ full_name: 'Kofi Test Person' }, 'kofi@example.test');
    assert.deepEqual(google, { name: 'Kofi Test Person', publicName: 'Kofi' });
    const emailOnly = playerNames({}, 'secret.name@example.test');
    assert.deepEqual(emailOnly, { name: 'secret.name', publicName: null });
    assert.equal(playerNames({ display_name: 'me@example.test' }, undefined).publicName, null);
  });
});

describe('saving records', () => {
  let folder = '';
  before(async () => {
    folder = await mkdtemp(join(tmpdir(), 'spa-stats-'));
    mock.method(console, 'log', () => {});
    mock.method(console, 'error', () => {});
  });
  after(async () => {
    mock.restoreAll();
    await rm(folder, { recursive: true });
  });

  test('records survive a restart', async () => {
    const directory = join(folder, 'restart');
    const stats = await StatsStore.open(directory);
    stats.recordMatch('a', 'Ama', match());
    await stats.flush();
    const reopened = await StatsStore.open(directory);
    assert.equal(reopened.profile('a', null).xp, 150);
    assert.equal(reopened.profile('a', null).name, 'Ama');
    assert.deepEqual(await readdir(directory), ['players.json'], 'no temporary file is left behind');
  });

  test('a damaged file is kept for repair instead of being overwritten', async () => {
    const directory = join(folder, 'damaged');
    await (await StatsStore.open(directory)).flush();
    await writeFile(join(directory, 'players.json'), '{"players": {"a": ');
    const stats = await StatsStore.open(directory);
    assert.equal(stats.profile('a', null).xp, 0);
    const kept = (await readdir(directory)).find((name) => name.includes('.damaged-'));
    assert.equal(await readFile(join(directory, kept!), 'utf8'), '{"players": {"a": ');
  });

  test('an unusable folder falls back to memory instead of stopping the server', async () => {
    const notAFolder = join(folder, 'file');
    await writeFile(notAFolder, '');
    const stats = await StatsStore.open(notAFolder);
    assert.equal(stats.recordMatch('a', 'Ama', match()).profile.matchesWon, 1);
    await stats.flush();
  });
});
