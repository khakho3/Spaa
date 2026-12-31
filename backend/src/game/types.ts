export const SUITS = ['SPADES', 'HEARTS', 'DIAMONDS', 'CLUBS'] as const;
export type Suit = (typeof SUITS)[number];

export const RANKS = [6, 7, 8, 9, 10, 11, 12, 13, 14] as const;
export type Rank = (typeof RANKS)[number];
export type TurnTimerSeconds = 0 | 12 | 15;

export interface Card {
  id: string;
  suit: Suit;
  rank: Rank;
}

/**
 * PLAYING: the person holds this seat. LEFT: they walked out mid-match, so the AI
 * finishes for them. SITTING_OUT: they never agreed to the current rematch.
 */
export type SeatStatus = 'PLAYING' | 'LEFT' | 'SITTING_OUT';

export interface Player {
  id: string;
  name: string;
  /** Safe to show strangers on the leaderboard; null when only an email is known. */
  publicName: string | null;
  seatIndex: number;
  connected: boolean;
  socketId: string | null;
  status: SeatStatus;
  hand: Card[];
  score: number;
  teamId: number | null;
}

export interface PlayedCard {
  playerId: string;
  playerName: string;
  card: Card;
}

export interface TrickResult {
  trickNumber: number;
  winnerId: string;
  winnerName: string;
  winningCard: Card;
  points: number;
  chainBonus: number;
  comboName: string | null;
  plays: PlayedCard[];
}

export type BoardId = 'BOARD_1' | 'BOARD_2';
export type BoardPhase = 'TRICK_PLAY' | 'TRICK_RESOLVING' | 'WAITING_FOR_OTHER_BOARD';

export interface BoardRoundResult {
  winnerPlayerId: string;
  winnerTeamId: 0 | 1;
  points: number;
  reason: string;
}

export interface SubBoardState {
  boardId: BoardId;
  playerIds: [string, string];
  phase: BoardPhase;
  currentTurnPlayerId: string;
  trickNumber: number;
  ledSuit: Suit | null;
  currentTrick: PlayedCard[];
  roundTricks: TrickResult[];
  roundResult: BoardRoundResult | null;
  turnReadyAt: number | null;
  turnEndsAt: number | null;
  turnToken: number;
  resolutionToken: number;
  pendingTrickWinnerId: string | null;
}

/** What one player has achieved so far in the current match. */
export interface MatchTally {
  roundsWon: number;
  points: number;
  dry6: number;
  dry7: number;
  chains: number;
  doubleSixes: number;
  bestRound: number;
}

export interface MatchReportPlayer extends MatchTally {
  playerId: string;
  name: string;
  teamId: number | null;
  score: number;
  won: boolean;
}

export interface MatchReport {
  matchNumber: number;
  rounds: number;
  durationSeconds: number;
  players: MatchReportPlayer[];
}

export interface DealBatch {
  playerId: string;
  count: 2 | 3;
}

export type GamePhase =
  | 'WAITING_FOR_PLAYERS'
  | 'SHUFFLING'
  | 'CUT_DECK'
  | 'CUTTING_DECK'
  | 'REASSEMBLE_DECK'
  | 'REASSEMBLING_DECK'
  | 'DEALING_CARDS'
  | 'TRICK_PLAY'
  | 'TRICK_RESOLVING'
  | 'ROUND_OVER'
  | 'MATCH_OVER';

export type GameMode = 'PRIVATE' | 'AI';
export type ScoringMode = 'INDIVIDUAL' | 'TEAM_2V2';
export type MaxPlayers = 2 | 3 | 4;
export type AiDifficulty = 'CASUAL' | 'STREET_PRO' | 'DRY_6_MASTER';

export interface TournamentTable {
  code: string;
  /** For example "Semi-finals". */
  roundName: string;
}

export interface Room {
  code: string;
  hostId: string;
  targetScore: number;
  gameMode: GameMode;
  aiDifficulty: AiDifficulty;
  includeAceOfSpades: boolean;
  /** False when the game is played without any ace. */
  includeAces: boolean;
  turnTimerSeconds: TurnTimerSeconds;
  turnEndsAt: number | null;
  scoringMode: ScoringMode;
  maxPlayers: MaxPlayers;
  phase: GamePhase;
  deck: Card[];
  players: Player[];
  shufflerId: string | null;
  cutterId: string | null;
  cutCount: number | null;
  shuffleToken: number;
  shuffleEndsAt: number | null;
  cutToken: number;
  cutEndsAt: number | null;
  reassemblyToken: number;
  reassemblyEndsAt: number | null;
  dealToken: number;
  dealQueue: DealBatch[];
  dealIndex: number;
  dealFinalizing: boolean;
  dealEndsAt: number | null;
  dealSequenceNumber: number;
  lastDealtPlayerId: string | null;
  lastDealtBatchSize: number;
  roundNumber: number;
  trickNumber: number;
  leadPlayerId: string | null;
  turnPlayerId: string | null;
  turnReadyAt: number | null;
  roundStarterId: string;
  currentTrick: PlayedCard[];
  trickResults: TrickResult[];
  lastRoundPoints: number;
  matchWinnerId: string | null;
  matchWinnerTeam: number | null;
  teamScores: [number, number];
  boards: Record<BoardId, SubBoardState> | null;
  roundTeamPoints: [number, number];
  suddenDeath: boolean;
  roundWinnerId: string | null;
  pendingTrickWinnerId: string | null;
  resolutionToken: number;
  redealCount: number;
  /** When the table acts for a player who is holding up the cut, stack, or next deal. */
  actionEndsAt: number | null;
  matchNumber: number;
  matchStartedAt: number | null;
  tallies: Record<string, MatchTally>;
  matchReport: MatchReport | null;
  /** True once the finished match has been added to the players' records. */
  matchRecorded: boolean;
  rematchVotes: string[];
  /** When the last connected person dropped off; null while someone is here. */
  emptySince: number | null;
  /** Set when this match is part of a tournament. */
  tournament: TournamentTable | null;
}

export interface PlayerView {
  id: string;
  name: string;
  connected: boolean;
  score: number;
  seatIndex: number;
  teamId: number | null;
  cardCount: number;
  hand: Card[] | null;
  /** True while the AI is playing this person's seat. */
  autopilot: boolean;
}

export interface RoomView {
  /** The server's clock, so a phone with the wrong time still counts down correctly. */
  serverTime: number;
  roomCode: string;
  hostId: string;
  targetScore: number;
  gameMode: GameMode;
  aiDifficulty: AiDifficulty;
  includeAceOfSpades: boolean;
  /** False when the game is played without any ace. */
  includeAces: boolean;
  turnTimerSeconds: TurnTimerSeconds;
  turnEndsAt: number | null;
  scoringMode: ScoringMode;
  maxPlayers: MaxPlayers;
  phase: GamePhase;
  shufflerId: string | null;
  cutterId: string | null;
  cutCount: number | null;
  shuffleEndsAt: number | null;
  cutEndsAt: number | null;
  reassemblyEndsAt: number | null;
  dealIndex: number;
  dealTotal: number;
  dealFinalizing: boolean;
  dealSequenceNumber: number;
  lastDealtPlayerId: string | null;
  lastDealtBatchSize: number;
  players: PlayerView[];
  myPlayerId: string;
  roundNumber: number;
  trickNumber: number;
  leadPlayerId: string | null;
  turnPlayerId: string | null;
  turnReadyAt: number | null;
  currentTrick: PlayedCard[];
  trickResults: TrickResult[];
  lastRoundPoints: number;
  matchWinnerId: string | null;
  matchWinnerTeam: number | null;
  teamScores: [number, number];
  boards: Record<BoardId, SubBoardState> | null;
  roundTeamPoints: [number, number];
  suddenDeath: boolean;
  roundWinnerId: string | null;
  redealCount: number;
  actionEndsAt: number | null;
  matchNumber: number;
  matchReport: MatchReport | null;
  /** Present once the match is over: who wants another, and who must agree. */
  rematch: { votes: string[]; needed: string[] } | null;
  tournament: TournamentTable | null;
}

export interface RoomPreviewPlayer {
  id: string;
  name: string;
  connected: boolean;
  seatIndex: number;
}

export interface RoomPreview {
  roomCode: string;
  hostId: string;
  hostName: string;
  targetScore: number;
  gameMode: GameMode;
  scoringMode: ScoringMode;
  maxPlayers: MaxPlayers;
  includeAceOfSpades: boolean;
  /** False when the game is played without any ace. */
  includeAces: boolean;
  turnTimerSeconds: TurnTimerSeconds;
  phase: GamePhase;
  players: RoomPreviewPlayer[];
}
