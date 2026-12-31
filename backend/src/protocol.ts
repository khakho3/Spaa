import type { AuthenticatedPlayer } from './auth/supabase_auth.js';
import type {
  AiDifficulty,
  BoardId,
  MaxPlayers,
  RoomPreview,
  RoomView,
  ScoringMode,
  TurnTimerSeconds,
} from './game/types.js';
import type { MatchProgress, PlayerProfile } from './stats/progression.js';
import type { LeaderboardScope, LeaderboardView } from './stats/stats_store.js';

export type ActionResponse<T = void> =
  | { ok: true; data?: T }
  | { ok: false; error: { code: string; message: string } };

type Action<Payload, Result = void> = (
  payload: Payload,
  acknowledge: (response: ActionResponse<Result>) => void,
) => void;

export interface SeatedResult {
  roomCode: string;
  state: RoomView;
}

/** Payloads are typed for the client's benefit; the server still treats them as untrusted. */
export interface ClientToServerEvents {
  preview_room: Action<{ roomCode: string }, { preview: RoomPreview }>;
  create_room: Action<{
    targetScore: number;
    maxPlayers: MaxPlayers;
    scoringMode?: ScoringMode;
    includeAceOfSpades?: boolean;
    includeAces?: boolean;
    turnTimerSeconds?: TurnTimerSeconds;
  }, SeatedResult>;
  join_room: Action<{ roomCode: string }, SeatedResult>;
  choose_seat: Action<{ roomCode: string; seatIndex: number }, SeatedResult>;
  choose_partner: Action<{ roomCode: string; partnerId: string }, SeatedResult>;
  set_scoring_mode: Action<{ roomCode: string; scoringMode: ScoringMode }, SeatedResult>;
  start_room: Action<{ roomCode: string }, SeatedResult>;
  close_room: Action<{ roomCode: string }>;
  leave_room: Action<{ roomCode: string }>;
  quick_match_ai: Action<{
    targetScore: number;
    playerCount?: MaxPlayers;
    scoringMode?: ScoringMode;
    aiDifficulty?: AiDifficulty;
    includeAceOfSpades?: boolean;
    includeAces?: boolean;
  }, SeatedResult>;
  cut_deck: Action<{ roomCode: string; cutCount: number | null }>;
  reassemble_deck: Action<{ roomCode: string }>;
  play_card: Action<{ roomCode: string; cardId: string; boardId?: BoardId }>;
  start_next_round: Action<{ roomCode: string }>;
  rematch: Action<{ roomCode: string }>;
  get_profile: Action<Record<string, never>, { profile: PlayerProfile }>;
  get_leaderboard: Action<{ scope?: LeaderboardScope }, { leaderboard: LeaderboardView }>;
}

export interface ServerToClientEvents {
  room_state: (state: RoomView) => void;
  room_closed: (payload: { roomCode: string }) => void;
  match_progress: (progress: MatchProgress) => void;
}

export interface SocketData {
  player: AuthenticatedPlayer;
}
