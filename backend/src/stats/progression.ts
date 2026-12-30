import type { AiDifficulty, MatchTally } from '../game/types.js';

/** Everything the server remembers about one player between matches. */
export interface PlayerRecord {
  name: string | null;
  xp: number;
  matchesPlayed: number;
  matchesWon: number;
  humanWins: number;
  teamWins: number;
  masterWins: number;
  streak: number;
  bestStreak: number;
  roundsWon: number;
  points: number;
  dry6: number;
  dry7: number;
  chains: number;
  doubleSixes: number;
  week: { id: string; xp: number; wins: number };
  /** Achievement id mapped to the ISO date it was earned. */
  achievements: Record<string, string>;
}

export interface MatchResult {
  won: boolean;
  /** The player walked out and the AI finished for them. */
  forfeited: boolean;
  teamGame: boolean;
  /** HUMAN when at least one opponent was a person, otherwise the AI's skill. */
  opponents: 'HUMAN' | AiDifficulty;
  targetScore: number;
  tally: MatchTally;
}

export interface AchievementView {
  id: string;
  title: string;
  description: string;
  goal: number;
  progress: number;
  earnedAt: string | null;
}

export interface PlayerProfile {
  name: string | null;
  xp: number;
  rank: string;
  /** XP at which the current rank began, for drawing progress towards the next. */
  rankXp: number;
  nextRank: { title: string; xp: number } | null;
  matchesPlayed: number;
  matchesWon: number;
  streak: number;
  bestStreak: number;
  roundsWon: number;
  points: number;
  dry6: number;
  dry7: number;
  chains: number;
  doubleSixes: number;
  week: { xp: number; wins: number };
  achievements: AchievementView[];
}

/** Sent to a player when a match they finished has been added to their record. */
export interface MatchProgress {
  won: boolean;
  xpEarned: number;
  /** The new rank's title, only when this match reached it. */
  rankUp: string | null;
  newAchievements: AchievementView[];
  profile: PlayerProfile;
}

const PLAYER_RANKS = [
  { title: 'New Face', xp: 0 },
  { title: 'Regular', xp: 100 },
  { title: 'Street Player', xp: 400 },
  { title: 'Card Reader', xp: 1_000 },
  { title: 'Table Boss', xp: 2_500 },
  { title: 'Closer', xp: 5_000 },
  { title: 'Spa Legend', xp: 10_000 },
];

const XP_PER_POINT = 10;
const XP_PER_TARGET_POINT = 5;
const LARGEST_REWARDED_TARGET = 15;
/** Beating people is worth the most, so the leaderboard cannot be farmed from easy AI games. */
const OPPONENT_WORTH: Record<MatchResult['opponents'], number> = {
  HUMAN: 1,
  DRY_6_MASTER: 0.6,
  STREET_PRO: 0.4,
  CASUAL: 0.2,
};

const ACHIEVEMENTS: {
  id: string;
  title: string;
  description: string;
  goal: number;
  progress: (record: PlayerRecord) => number;
}[] = [
  { id: 'first_win', title: 'First win', description: 'Win a match.', goal: 1, progress: (r) => r.matchesWon },
  { id: 'dry_7', title: 'Dry 7', description: 'Win Trick 5 with a 7.', goal: 1, progress: (r) => r.dry7 },
  { id: 'dry_6', title: 'Dry 6', description: 'Win Trick 5 with a 6.', goal: 1, progress: (r) => r.dry6 },
  { id: 'chain', title: 'Chain', description: 'Win Tricks 4 and 5 with a 6 or 7.', goal: 1, progress: (r) => r.chains },
  { id: 'double_6', title: 'Double 6', description: 'Win Tricks 4 and 5 with two 6s for 6 points.', goal: 1, progress: (r) => r.doubleSixes },
  { id: 'streak_3', title: 'On a roll', description: 'Win 3 matches in a row.', goal: 3, progress: (r) => r.bestStreak },
  { id: 'streak_7', title: 'Seven straight', description: 'Win 7 matches in a row.', goal: 7, progress: (r) => r.bestStreak },
  { id: 'beat_master', title: 'Master beaten', description: 'Beat the Dry 6 Master.', goal: 1, progress: (r) => r.masterWins },
  { id: 'human_win', title: 'Bragging rights', description: 'Beat another person at a private table.', goal: 1, progress: (r) => r.humanWins },
  { id: 'team_win', title: 'Good partners', description: 'Win a Team 2v2 match.', goal: 1, progress: (r) => r.teamWins },
  { id: 'dry_6_10', title: 'Ten dry 6s', description: 'Win Trick 5 with a 6 ten times.', goal: 10, progress: (r) => r.dry6 },
  { id: 'matches_25', title: 'Always at the table', description: 'Finish 25 matches.', goal: 25, progress: (r) => r.matchesPlayed },
];

export function newRecord(): PlayerRecord {
  return {
    name: null,
    xp: 0,
    matchesPlayed: 0,
    matchesWon: 0,
    humanWins: 0,
    teamWins: 0,
    masterWins: 0,
    streak: 0,
    bestStreak: 0,
    roundsWon: 0,
    points: 0,
    dry6: 0,
    dry7: 0,
    chains: 0,
    doubleSixes: 0,
    week: { id: '', xp: 0, wins: 0 },
    achievements: {},
  };
}

export function matchXp(result: MatchResult): number {
  if (result.forfeited) return 0;
  const winBonus = result.won
    ? XP_PER_TARGET_POINT * Math.min(result.targetScore, LARGEST_REWARDED_TARGET)
    : 0;
  return Math.round(
    (XP_PER_POINT * result.tally.points + winBonus) * OPPONENT_WORTH[result.opponents],
  );
}

/** Adds one finished match to a record and reports what the player gained from it. */
export function applyMatch(record: PlayerRecord, result: MatchResult, now: Date): MatchProgress {
  const won = result.won && !result.forfeited;
  const rankBefore = rankFor(record.xp).title;
  const xpEarned = matchXp(result);

  record.xp += xpEarned;
  record.matchesPlayed += 1;
  record.streak = won ? record.streak + 1 : 0;
  record.bestStreak = Math.max(record.bestStreak, record.streak);
  if (won) {
    record.matchesWon += 1;
    if (result.opponents === 'HUMAN') record.humanWins += 1;
    if (result.opponents === 'DRY_6_MASTER') record.masterWins += 1;
    if (result.teamGame) record.teamWins += 1;
  }
  record.roundsWon += result.tally.roundsWon;
  record.points += result.tally.points;
  record.dry6 += result.tally.dry6;
  record.dry7 += result.tally.dry7;
  record.chains += result.tally.chains;
  record.doubleSixes += result.tally.doubleSixes;

  record.week = currentWeek(record, now);
  record.week.xp += xpEarned;
  if (won) record.week.wins += 1;

  const newlyEarned = ACHIEVEMENTS.filter(
    (achievement) =>
      !record.achievements[achievement.id] && achievement.progress(record) >= achievement.goal,
  ).map((achievement) => achievement.id);
  for (const id of newlyEarned) record.achievements[id] = now.toISOString();

  const profile = profileFor(record, now);
  return {
    won,
    xpEarned,
    rankUp: profile.rank === rankBefore ? null : profile.rank,
    newAchievements: profile.achievements.filter((view) => newlyEarned.includes(view.id)),
    profile,
  };
}

export function profileFor(record: PlayerRecord, now: Date): PlayerProfile {
  const rank = rankFor(record.xp);
  const next = PLAYER_RANKS[PLAYER_RANKS.indexOf(rank) + 1];
  const week = currentWeek(record, now);
  return {
    name: record.name,
    xp: record.xp,
    rank: rank.title,
    rankXp: rank.xp,
    nextRank: next ? { title: next.title, xp: next.xp } : null,
    matchesPlayed: record.matchesPlayed,
    matchesWon: record.matchesWon,
    streak: record.streak,
    bestStreak: record.bestStreak,
    roundsWon: record.roundsWon,
    points: record.points,
    dry6: record.dry6,
    dry7: record.dry7,
    chains: record.chains,
    doubleSixes: record.doubleSixes,
    week: { xp: week.xp, wins: week.wins },
    achievements: ACHIEVEMENTS.map(({ id, title, description, goal, progress }) => ({
      id,
      title,
      description,
      goal,
      progress: Math.min(goal, progress(record)),
      earnedAt: record.achievements[id] ?? null,
    })),
  };
}

export function rankFor(xp: number): { title: string; xp: number } {
  return PLAYER_RANKS.filter((rank) => xp >= rank.xp).at(-1) ?? PLAYER_RANKS[0]!;
}

/** This week's running totals; an older week simply counts as zero. */
export function currentWeek(record: PlayerRecord, now: Date): PlayerRecord['week'] {
  const id = weekId(now);
  return record.week.id === id ? record.week : { id, xp: 0, wins: 0 };
}

/** ISO week in UTC, which is Ghana's time zone, so the board resets on Monday at midnight there. */
export function weekId(date: Date): string {
  const thursday = new Date(Date.UTC(date.getUTCFullYear(), date.getUTCMonth(), date.getUTCDate()));
  thursday.setUTCDate(thursday.getUTCDate() + 4 - (thursday.getUTCDay() || 7));
  const yearStart = Date.UTC(thursday.getUTCFullYear(), 0, 1);
  const week = Math.ceil(((thursday.getTime() - yearStart) / 86_400_000 + 1) / 7);
  return `${thursday.getUTCFullYear()}-W${String(week).padStart(2, '0')}`;
}
