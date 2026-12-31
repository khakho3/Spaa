/** What the game server sends. Fields marked optional are missing from older servers. */
export type Suit = 'SPADES' | 'HEARTS' | 'CLUBS' | 'DIAMONDS';
export type Card = { id: string; rank: number; suit: string };
export type Play = { playerId: string; playerName: string; card: Card };

export type Player = {
  id: string;
  name: string;
  teamId: number | null;
  seatIndex: number;
  cardCount: number;
  hand: Card[] | null;
  connected: boolean;
  score: number;
  autopilot?: boolean;
};

export type Trick = {
  trickNumber: number;
  winnerId: string;
  winnerName: string;
  winningCard?: Card;
  points: number;
  chainBonus?: number;
  comboName: string | null;
  plays: Play[];
};

export type Board = {
  boardId: string;
  playerIds: string[];
  phase: string;
  currentTurnPlayerId: string;
  trickNumber: number;
  currentTrick: Play[];
  roundTricks: Trick[];
  roundResult: { winnerPlayerId: string; winnerTeamId: number; points: number; reason: string } | null;
  turnReadyAt: number | null;
  turnEndsAt: number | null;
};

export type MatchReportPlayer = {
  playerId: string;
  name: string;
  teamId: number | null;
  score: number;
  won: boolean;
  roundsWon: number;
  points: number;
  dry6: number;
  dry7: number;
  chains: number;
  bestRound: number;
};

export type MatchReport = { rounds: number; durationSeconds: number; players: MatchReportPlayer[] };

export type Room = {
  roomCode: string;
  hostId: string;
  myPlayerId: string;
  phase: string;
  gameMode: string;
  scoringMode: string;
  maxPlayers: number;
  targetScore: number;
  includeAceOfSpades?: boolean;
  includeAces?: boolean;
  turnTimerSeconds?: number;
  roundNumber: number;
  roundWinnerId: string | null;
  matchWinnerId: string | null;
  matchWinnerTeam: number | null;
  suddenDeath: boolean;
  teamScores: number[];
  roundTeamPoints: number[];
  lastRoundPoints?: number;
  redealCount?: number;
  dealIndex: number;
  dealTotal: number;
  dealFinalizing: boolean;
  dealSequenceNumber: number;
  lastDealtPlayerId: string | null;
  lastDealtBatchSize: number;
  players: Player[];
  boards: Record<string, Board> | null;
  currentTrick: Play[];
  trickResults: Trick[];
  trickNumber: number;
  turnPlayerId: string | null;
  turnReadyAt: number | null;
  turnEndsAt?: number | null;
  shufflerId: string | null;
  cutterId: string | null;
  cutCount: number | null;
  shuffleEndsAt?: number | null;
  actionEndsAt?: number | null;
  matchReport?: MatchReport | null;
  rematch?: { votes: string[]; needed: string[] } | null;
  tournament?: { code: string; roundName: string } | null;
  /** The server's clock when it sent this, for phones whose own clock is wrong. */
  serverTime?: number;
};

export type Achievement = {
  id: string;
  title: string;
  description: string;
  goal: number;
  progress: number;
  earnedAt: string | null;
};

export type PlayerProfile = {
  name: string | null;
  xp: number;
  rank: string;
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
  achievements: Achievement[];
};

export type MatchProgress = {
  won: boolean;
  xpEarned: number;
  rankUp: string | null;
  newAchievements: Achievement[];
  profile: PlayerProfile;
};

export type LeaderboardScope = 'WEEK' | 'ALL_TIME';
export type LeaderboardEntry = {
  position: number;
  name: string;
  rank: string;
  xp: number;
  wins: number;
  isMe: boolean;
};
export type Leaderboard = {
  scope: LeaderboardScope;
  entries: LeaderboardEntry[];
  me: LeaderboardEntry | null;
  playerCount: number;
};

export type Person = { id: string; name: string };
export type Friends = {
  code: string;
  friends: Array<Person & { online: boolean }>;
  incoming: Person[];
  outgoing: Person[];
};

export type TournamentMatch = { teamIds: [number, number]; scores: [number, number]; winnerTeamId: number | null };
export type TournamentRound = { name: string; matches: TournamentMatch[]; byeTeamId: number | null };
export type Tournament = {
  serverTime: number;
  code: string;
  hostId: string;
  myPlayerId: string;
  phase: 'LOBBY' | 'PLAYING' | 'FINISHED';
  targetScore: number;
  includeAces: boolean;
  includeAceOfSpades: boolean;
  turnTimerSeconds: number;
  minPlayers: number;
  maxPlayers: number;
  players: Array<Person & { connected: boolean; left: boolean; teamId: number }>;
  rounds: TournamentRound[];
  nextRoundAt: number | null;
  championTeamId: number | null;
  myRoomCode: string | null;
};
export type TournamentPreview = Pick<
  Tournament, 'code' | 'phase' | 'targetScore' | 'includeAces' | 'includeAceOfSpades' | 'turnTimerSeconds' | 'maxPlayers'
> & { hostName: string; playerCount: number; isMember: boolean };
