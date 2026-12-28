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

export interface Player {
  id: string;
  name: string;
  seatIndex: number;
  connected: boolean;
  socketId: string | null;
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

export interface Room {
  code: string;
  hostId: string;
  targetScore: number;
  gameMode: GameMode;
  aiDifficulty: AiDifficulty;
  includeAceOfSpades: boolean;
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
}

export interface RoomView {
  roomCode: string;
  hostId: string;
  targetScore: number;
  gameMode: GameMode;
  aiDifficulty: AiDifficulty;
  includeAceOfSpades: boolean;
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
  turnTimerSeconds: TurnTimerSeconds;
  phase: GamePhase;
  players: RoomPreviewPlayer[];
}
