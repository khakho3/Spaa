import { mkdir, readFile, rename, writeFile } from 'node:fs/promises';
import { join } from 'node:path';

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

const FILE_NAME = 'players.json';
const SAVE_DELAY_MS = 1_000;
const LEADERBOARD_SIZE = 50;

/**
 * Keeps player records in memory and mirrors them to one JSON file. This suits
 * the single server process the game runs as. Without a writable folder the
 * records still work, but only until the server restarts.
 */
export class StatsStore {
  private saveTimer: NodeJS.Timeout | null = null;
  private saving: Promise<void> = Promise.resolve();

  private constructor(
    private readonly records: Map<string, PlayerRecord>,
    private readonly filePath: string | null,
  ) {}

  static inMemory(): StatsStore {
    return new StatsStore(new Map(), null);
  }

  static async open(directory: string): Promise<StatsStore> {
    const filePath = join(directory, FILE_NAME);
    try {
      await mkdir(directory, { recursive: true });
      const records = await readRecords(filePath);
      // Prove the folder is writable now rather than after the first match.
      await writeRecords(filePath, records);
      console.log(`[stats] Player records are saved in ${filePath}`);
      return new StatsStore(records, filePath);
    } catch (error) {
      console.error(
        `[stats] Cannot save player records in ${directory}; wins and XP will be lost on restart.`,
        { reason: error instanceof Error ? error.message : 'Unknown error' },
      );
      return StatsStore.inMemory();
    }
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
    this.scheduleSave();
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
    if (this.saveTimer !== null) {
      clearTimeout(this.saveTimer);
      this.saveTimer = null;
      this.save();
    }
    await this.saving;
  }

  private scheduleSave(): void {
    if (this.filePath === null || this.saveTimer !== null) return;
    this.saveTimer = setTimeout(() => {
      this.saveTimer = null;
      this.save();
    }, SAVE_DELAY_MS);
  }

  private save(): void {
    const { filePath } = this;
    if (filePath === null) return;
    // One write at a time, so an older snapshot can never land on top of a newer one.
    this.saving = this.saving
      .then(() => writeRecords(filePath, this.records))
      .catch((error: unknown) => {
        console.error('[stats] Could not save player records; will try again after the next match.', {
          reason: error instanceof Error ? error.message : 'Unknown error',
        });
      });
  }
}

async function readRecords(filePath: string): Promise<Map<string, PlayerRecord>> {
  let text: string;
  try {
    text = await readFile(filePath, 'utf8');
  } catch (error) {
    if ((error as NodeJS.ErrnoException).code === 'ENOENT') return new Map();
    throw error;
  }
  try {
    const stored = JSON.parse(text) as { players: Record<string, Partial<PlayerRecord>> };
    return new Map(
      // Defaults fill in any field added since the file was written.
      Object.entries(stored.players).map(([id, record]) => [id, { ...newRecord(), ...record }]),
    );
  } catch {
    // Never overwrite a damaged file: it may still be possible to repair by hand.
    const keptAs = `${filePath}.damaged-${Date.now()}`;
    await rename(filePath, keptAs);
    console.error(`[stats] The player records file was unreadable. It was kept as ${keptAs}.`);
    return new Map();
  }
}

/** Writes beside the real file first, so a crash mid-write cannot damage it. */
async function writeRecords(filePath: string, records: Map<string, PlayerRecord>): Promise<void> {
  const temporaryPath = `${filePath}.tmp`;
  await writeFile(
    temporaryPath,
    JSON.stringify({ version: 1, players: Object.fromEntries(records) }),
    'utf8',
  );
  await rename(temporaryPath, filePath);
}
