import { JsonFile } from '../storage/json_file.js';
import {
  applyMatch,
  currentWeek,
  newRecord,
  profileFor,
  rankFor,
  type MatchProgress,
  type MatchResult,
  type PlayerProfile,
  type PlayerRecord,
} from './progression.js';

export type LeaderboardScope = 'WEEK' | 'ALL_TIME';

export interface LeaderboardEntry {
  position: number;
  name: string;
  rank: string;
  xp: number;
  wins: number;
  isMe: boolean;
}

/** Player ids stay on the server; the board only shows names people chose to use. */
export interface LeaderboardView {
  scope: LeaderboardScope;
  entries: LeaderboardEntry[];
  /** The viewer's own row, even when it falls outside the listed entries. */
  me: LeaderboardEntry | null;
  playerCount: number;
}

const LEADERBOARD_SIZE = 50;

/** Keeps player records in memory, and in a file when there is a folder for it. */
export class StatsStore {
  private records = new Map<string, PlayerRecord>();
  private file: JsonFile | null = null;

  private constructor() {}

  static inMemory(): StatsStore {
    return new StatsStore();
  }

  static async open(directory: string): Promise<StatsStore> {
    const store = new StatsStore();
    store.file = await JsonFile.open({
      directory,
      name: 'players.json',
      label: 'player records',
      load: (stored) => {
        const { players } = stored as { players: Record<string, Partial<PlayerRecord>> };
        store.records = new Map(
          // Defaults fill in any field added since the file was written.
          Object.entries(players).map(([id, record]) => [id, { ...newRecord(), ...record }]),
        );
      },
      snapshot: () => ({ version: 1, players: Object.fromEntries(store.records) }),
    });
    return store;
  }

  recordMatch(
    playerId: string,
    name: string | null,
    result: MatchResult,
    now = new Date(),
  ): MatchProgress {
    let record = this.records.get(playerId);
    if (!record) {
      record = newRecord();
      this.records.set(playerId, record);
    }
    record.name = name ?? record.name;
    const progress = applyMatch(record, result, now);
    this.file?.scheduleSave();
    return progress;
  }

  profile(playerId: string, name: string | null, now = new Date()): PlayerProfile {
    const record = this.records.get(playerId) ?? newRecord();
    return { ...profileFor(record, now), name: name ?? record.name };
  }

  leaderboard(scope: LeaderboardScope, viewerId: string, now = new Date()): LeaderboardView {
    const rows = [...this.records]
      .map(([id, record]) => {
        const week = currentWeek(record, now);
        return {
          id,
          name: record.name ?? 'Spa player',
          rank: rankFor(record.xp).title,
          xp: scope === 'WEEK' ? week.xp : record.xp,
          wins: scope === 'WEEK' ? week.wins : record.matchesWon,
        };
      })
      .filter((row) => row.xp > 0)
      .sort((a, b) => b.xp - a.xp || b.wins - a.wins || a.name.localeCompare(b.name));
    const entries = rows.map(({ id, ...row }, index) => ({
      position: index + 1,
      ...row,
      isMe: id === viewerId,
    }));
    return {
      scope,
      entries: entries.slice(0, LEADERBOARD_SIZE),
      me: entries.find((entry) => entry.isMe) ?? null,
      playerCount: entries.length,
    };
  }

  /** Writes any unsaved results now. Call before the process stops. */
  async flush(): Promise<void> {
    await this.file?.flush();
  }
}
