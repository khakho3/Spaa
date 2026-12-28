import 'dotenv/config';

import { createClient } from '@supabase/supabase-js';
import cors from 'cors';
import express from 'express';
import { createServer } from 'node:http';
import { Server, type Socket } from 'socket.io';

import { CARD_FLIGHT_DURATION_MS, chooseAiCut, GameError, playAiTurns, roomView } from './game/rules.js';
import type {
  AiDifficulty,
  BoardId,
  MaxPlayers,
  Room,
  RoomPreview,
  RoomView,
  ScoringMode,
  TurnTimerSeconds,
} from './game/types.js';
import { RoomStore } from './rooms/room_store.js';

// Keep each played card visible until its 2-second flight animation has finished.
const TRICK_RESOLUTION_DELAY_MS = CARD_FLIGHT_DURATION_MS + 250;
const TURN_DURATION_MS = 12_000;

interface AuthenticatedPlayer {
  id: string;
  name: string;
}

interface ClientToServerEvents {
  preview_room: (
    payload: { roomCode: string },
    acknowledge: (response: ActionResponse<{ preview: RoomPreview }>) => void,
  ) => void;
  create_room: (
    payload: {
      targetScore: number;
      maxPlayers: MaxPlayers;
      scoringMode?: ScoringMode;
      includeAceOfSpades?: boolean;
      turnTimerSeconds?: TurnTimerSeconds;
    },
    acknowledge: (response: ActionResponse<{ roomCode: string; state: RoomView }>) => void,
  ) => void;
  join_room: (
    payload: { roomCode: string },
    acknowledge: (response: ActionResponse<{ roomCode: string; state: RoomView }>) => void,
  ) => void;
  choose_seat: (
    payload: { roomCode: string; seatIndex: number },
    acknowledge: (response: ActionResponse<{ roomCode: string; state: RoomView }>) => void,
  ) => void;
  set_scoring_mode: (
    payload: { roomCode: string; scoringMode: ScoringMode },
    acknowledge: (response: ActionResponse<{ roomCode: string; state: RoomView }>) => void,
  ) => void;
  start_room: (
    payload: { roomCode: string },
    acknowledge: (response: ActionResponse<{ roomCode: string; state: RoomView }>) => void,
  ) => void;
  close_room: (
    payload: { roomCode: string },
    acknowledge: (response: ActionResponse) => void,
  ) => void;
  leave_room: (
    payload: { roomCode: string },
    acknowledge: (response: ActionResponse) => void,
  ) => void;
  cut_deck: (
    payload: { roomCode: string; cutCount: number | null },
    acknowledge: (response: ActionResponse) => void,
  ) => void;
  reassemble_deck: (
    payload: { roomCode: string },
    acknowledge: (response: ActionResponse) => void,
  ) => void;
  quick_match_ai: (
    payload: {
      targetScore: number;
      playerCount?: MaxPlayers;
      scoringMode?: ScoringMode;
      aiDifficulty?: AiDifficulty;
      includeAceOfSpades?: boolean;
    },
    acknowledge: (response: ActionResponse<{ roomCode: string; state: RoomView }>) => void,
  ) => void;
  play_card: (
    payload: { roomCode: string; cardId: string; boardId?: BoardId },
    acknowledge: (response: ActionResponse) => void,
  ) => void;
  start_next_round: (
    payload: { roomCode: string },
    acknowledge: (response: ActionResponse) => void,
  ) => void;
}

interface ServerToClientEvents {
  room_state: (state: RoomView) => void;
  room_closed: (payload: { roomCode: string }) => void;
}

interface InterServerEvents {}
interface SocketData {
  player: AuthenticatedPlayer;
}

type SpaSocket = Socket<ClientToServerEvents, ServerToClientEvents, InterServerEvents, SocketData>;
type ActionResponse<T = undefined> =
  | { ok: true; data?: T }
  | { ok: false; error: { code: string; message: string } };

const port = Number.parseInt(process.env.PORT ?? '3000', 10);
const supabaseUrl = process.env.SUPABASE_URL;
const supabaseKey = process.env.SUPABASE_PUBLISHABLE_KEY;

if (!supabaseUrl || !supabaseKey) {
  throw new Error('Set SUPABASE_URL and SUPABASE_PUBLISHABLE_KEY in backend/.env.');
}
if (process.env.NODE_ENV === 'production' && !process.env.CORS_ORIGINS?.trim()) {
  throw new Error('Set CORS_ORIGINS before starting the production game server.');
}

const supabase = createClient(supabaseUrl, supabaseKey, {
  auth: { autoRefreshToken: false, persistSession: false },
});
const rooms = new RoomStore();
const scheduledPhaseTimers = new Map<string, string>();
const scheduledBoardTimers = new Map<string, { key: string; handle: NodeJS.Timeout }>();
const scheduledAiCuts = new Set<string>();
const scheduledAiReassemblies = new Set<string>();
const app = express();
const httpServer = createServer(app);
const allowedOrigins = (process.env.CORS_ORIGINS ?? '')
  .split(',')
  .map((origin) => origin.trim())
  .filter(Boolean);

const corsOptions: cors.CorsOptions = {
  origin(origin, callback) {
    // Native Android/iOS clients do not send a browser Origin header.
    if (!origin || process.env.NODE_ENV !== 'production' || allowedOrigins.includes(origin)) {
      callback(null, true);
      return;
    }
    callback(new Error('Origin is not allowed.'));
  },
};

app.disable('x-powered-by');
app.use(cors(corsOptions));
app.get('/', (_request, response) => {
  response.json({
    status: 'ok',
    service: 'ghanaian-spa-game-server',
    health: '/health',
    client: 'https://ghanaian-spa-card-game.netlify.app',
  });
});
app.get('/health', (_request, response) => {
  response.json({ status: 'ok', service: 'ghanaian-spa-game-server' });
});

const io = new Server<ClientToServerEvents, ServerToClientEvents, InterServerEvents, SocketData>(
  httpServer,
  {
    cors: {
      origin: allowedOrigins.length > 0 ? allowedOrigins : true,
      methods: ['GET', 'POST'],
    },
    transports: ['websocket', 'polling'],
  },
);

io.use(async (socket, next) => {
  const accessToken = socket.handshake.auth.accessToken;
  if (typeof accessToken !== 'string' || accessToken.length === 0) {
    console.warn('[auth] Socket.IO connection did not include an access token.');
    next(new Error('Sign in to connect to a game.'));
    return;
  }

  try {
    // getUser validates this bearer token with Supabase Auth; identity never comes from the payload.
    const { data, error } = await supabase.auth.getUser(accessToken);
    if (error) {
      console.warn('[auth] Supabase rejected a game connection token.', {
        status: error.status,
        code: error.code,
      });
      if (error.status === 401) {
        next(new Error('Your sign-in session was rejected. Sign out, then sign in again.'));
      } else if (error.status === 403) {
        next(new Error('Supabase rejected the game server key. Check backend/.env.'));
      } else if (error.status === 429 || (error.status !== undefined && error.status >= 500)) {
        next(new Error('Supabase sign-in verification is temporarily unavailable. Try again shortly.'));
      } else {
        next(new Error('The game server could not reach Supabase to verify your sign-in.'));
      }
      return;
    }
    if (!data.user) {
      console.warn('[auth] Supabase returned no user for a game connection token.');
      next(new Error('Your session is invalid. Sign in again.'));
      return;
    }
    const metadata = data.user.user_metadata ?? {};
    const metadataName = metadata.display_name ?? metadata.full_name ?? metadata.name;
    const emailName = data.user.email?.split('@')[0];
    const name = typeof metadataName === 'string' && metadataName.trim()
      ? metadataName.trim().slice(0, 32)
      : (emailName || 'Spa player').slice(0, 32);
    socket.data.player = { id: data.user.id, name };
    next();
  } catch (error) {
    console.error('[auth] Could not reach Supabase to verify a game session.', {
      errorName: error instanceof Error ? error.name : 'UnknownError',
    });
    next(new Error('Could not verify your session. Try again.'));
  }
});

io.on('connection', (socket) => {
  socket.on('preview_room', (payload, acknowledge) => {
    handleAction(socket, acknowledge, async () => {
      if (typeof payload?.roomCode !== 'string' || payload.roomCode.trim().length !== 5) {
        throw new GameError('INVALID_ROOM_CODE', 'Enter a valid five-character room code.');
      }
      return { preview: rooms.previewRoom(payload.roomCode) };
    });
  });

  socket.on('create_room', (payload, acknowledge) => {
    handleAction(socket, acknowledge, async () => {
      const room = rooms.createRoom({
        playerId: socket.data.player.id,
        playerName: socket.data.player.name,
        socketId: socket.id,
        targetScore: payload?.targetScore,
        maxPlayers: payload?.maxPlayers,
        scoringMode: payload?.scoringMode,
        includeAceOfSpades: payload?.includeAceOfSpades,
        turnTimerSeconds: payload?.turnTimerSeconds,
      });
      await socket.join(room.code);
      await publishRoom(room);
      return { roomCode: room.code, state: roomView(room, socket.data.player.id) };
    });
  });

  socket.on('join_room', (payload, acknowledge) => {
    handleAction(socket, acknowledge, async () => {
      if (typeof payload?.roomCode !== 'string' || payload.roomCode.trim().length !== 5) {
        throw new GameError('INVALID_ROOM_CODE', 'Enter a valid five-character room code.');
      }
      const room = rooms.joinRoom({
        roomCode: payload.roomCode,
        playerId: socket.data.player.id,
        playerName: socket.data.player.name,
        socketId: socket.id,
      });
      await socket.join(room.code);
      await publishRoom(room);
      return { roomCode: room.code, state: roomView(room, socket.data.player.id) };
    });
  });

  socket.on('choose_seat', (payload, acknowledge) => {
    handleAction(socket, acknowledge, async () => {
      const room = rooms.chooseSeat(
        payload.roomCode,
        socket.data.player.id,
        payload.seatIndex,
      );
      await publishRoom(room);
      return { roomCode: room.code, state: roomView(room, socket.data.player.id) };
    });
  });

  socket.on('set_scoring_mode', (payload, acknowledge) => {
    handleAction(socket, acknowledge, async () => {
      const room = rooms.setScoringMode(
        payload.roomCode,
        socket.data.player.id,
        payload.scoringMode,
      );
      await publishRoom(room);
      return { roomCode: room.code, state: roomView(room, socket.data.player.id) };
    });
  });

  socket.on('start_room', (payload, acknowledge) => {
    handleAction(socket, acknowledge, async () => {
      const room = rooms.startRoom(payload.roomCode, socket.data.player.id);
      await publishRoom(room);
      return { roomCode: room.code, state: roomView(room, socket.data.player.id) };
    });
  });

  socket.on('close_room', (payload, acknowledge) => {
    handleAction(socket, acknowledge, async () => {
      const room = rooms.closeRoom(payload.roomCode, socket.data.player.id);
      const roomSockets = await io.in(room.code).fetchSockets();
      for (const roomSocket of roomSockets) {
        if (roomSocket.id !== socket.id) {
          roomSocket.emit('room_closed', { roomCode: room.code });
        }
        await roomSocket.leave(room.code);
      }
      return undefined;
    });
  });

  socket.on('leave_room', (payload, acknowledge) => {
    handleAction(socket, acknowledge, async () => {
      const room = rooms.leaveRoom({
        roomCode: payload.roomCode,
        playerId: socket.data.player.id,
        socketId: socket.id,
      });
      await socket.leave(room.code);
      await publishRoom(room);
      return undefined;
    });
  });

  socket.on('quick_match_ai', (payload, acknowledge) => {
    handleAction(socket, acknowledge, async () => {
      const room = rooms.createAiRoom({
        playerId: socket.data.player.id,
        playerName: socket.data.player.name,
        socketId: socket.id,
        targetScore: payload?.targetScore,
        playerCount: payload?.playerCount,
        scoringMode: payload?.scoringMode,
        aiDifficulty: payload?.aiDifficulty,
        includeAceOfSpades: payload?.includeAceOfSpades,
      });
      await socket.join(room.code);
      await publishRoom(room);
      return { roomCode: room.code, state: roomView(room, socket.data.player.id) };
    });
  });

  socket.on('cut_deck', (payload, acknowledge) => {
    handleAction(socket, acknowledge, async () => {
      const room = rooms.cutDeck(
        payload.roomCode,
        socket.data.player.id,
        payload.cutCount,
      );
      playAiTurns(room);
      await publishRoom(room);
      return undefined;
    });
  });

  socket.on('reassemble_deck', (payload, acknowledge) => {
    handleAction(socket, acknowledge, async () => {
      const room = rooms.reassembleDeck(payload.roomCode, socket.data.player.id);
      playAiTurns(room);
      await publishRoom(room);
      return undefined;
    });
  });

  socket.on('play_card', (payload, acknowledge) => {
    handleAction(socket, acknowledge, async () => {
      const room = rooms.playCard(
        payload.roomCode,
        socket.data.player.id,
        payload.cardId,
        payload.boardId,
      );
      playAiTurns(room);
      await publishRoom(room);
      return undefined;
    });
  });

  socket.on('start_next_round', (payload, acknowledge) => {
    handleAction(socket, acknowledge, async () => {
      const room = rooms.startNextRound(payload.roomCode, socket.data.player.id);
      await publishRoom(room);
      return undefined;
    });
  });

  socket.on('disconnect', async () => {
    for (const room of rooms.disconnectPlayer(socket.data.player.id, socket.id)) {
      await publishRoom(room);
    }
  });
});

function scheduleAiCut(room: Room): void {
  if (
    room.gameMode !== 'AI' ||
    room.phase !== 'CUT_DECK' ||
    !room.cutterId?.startsWith(`ai:${room.code}`)
  ) {
    return;
  }
  const actionKey = `${room.code}:cut:${room.shuffleToken}:${room.cutterId}`;
  if (scheduledAiCuts.has(actionKey)) return;
  scheduledAiCuts.add(actionKey);
  setTimeout(async () => {
    scheduledAiCuts.delete(actionKey);
    if (room.phase !== 'CUT_DECK' || !room.cutterId) return;
    try {
      const aiId = room.cutterId;
      const cutCount = chooseAiCut(room, aiId);
      rooms.cutDeck(room.code, aiId, cutCount);
      await publishRoom(room);
    } catch (error) {
      console.error('[game] AI could not finish the deck cut.', {
        code: error instanceof GameError ? error.code : 'SERVER_ERROR',
      });
    }
  }, 900);
}

function scheduleAiReassembly(room: Room): void {
  if (
    room.gameMode !== 'AI' ||
    room.phase !== 'REASSEMBLE_DECK' ||
    !room.shufflerId?.startsWith(`ai:${room.code}`)
  ) {
    return;
  }
  const actionKey = `${room.code}:reassemble:${room.reassemblyToken}:${room.shufflerId}`;
  if (scheduledAiReassemblies.has(actionKey)) return;
  scheduledAiReassemblies.add(actionKey);
  setTimeout(async () => {
    scheduledAiReassemblies.delete(actionKey);
    if (room.phase !== 'REASSEMBLE_DECK' || !room.shufflerId) return;
    try {
      rooms.reassembleDeck(room.code, room.shufflerId);
      await publishRoom(room);
    } catch (error) {
      console.error('[game] AI could not reassemble the deck.', {
        code: error instanceof GameError ? error.code : 'SERVER_ERROR',
      });
    }
  }, 900);
}

async function publishRoom(room: Room): Promise<void> {
  const roomSockets = await io.in(room.code).fetchSockets();
  for (const roomSocket of roomSockets) {
    const playerId = roomSocket.data.player?.id;
    if (!playerId || !room.players.some((player) => player.id === playerId)) continue;
    roomSocket.emit('room_state', roomView(room, playerId));
  }
  scheduleRoomPhase(room);
  scheduleDualBoardTimers(room);
  scheduleAiCut(room);
  scheduleAiReassembly(room);
}

function scheduleDualBoardTimers(room: Room): void {
  if (room.scoringMode !== 'TEAM_2V2' || room.phase !== 'TRICK_PLAY' || !room.boards) {
    for (const [key, timer] of scheduledBoardTimers) {
      if (key.startsWith(`${room.code}:`)) {
        clearTimeout(timer.handle);
        scheduledBoardTimers.delete(key);
      }
    }
    return;
  }

  for (const boardId of ['BOARD_1', 'BOARD_2'] as const) {
    const board = room.boards[boardId];
    const timerKey = `${room.code}:${boardId}`;
    let key: string;
    let delayMs: number;
    if (board.phase === 'TRICK_RESOLVING') {
      key = `resolve:${board.resolutionToken}`;
      delayMs = TRICK_RESOLUTION_DELAY_MS;
    } else if (board.phase === 'TRICK_PLAY') {
      if (board.turnReadyAt === null && room.turnTimerSeconds === 0) {
        const previous = scheduledBoardTimers.get(timerKey);
        if (previous) clearTimeout(previous.handle);
        scheduledBoardTimers.delete(timerKey);
        continue;
      }
      if (board.turnReadyAt !== null) {
        const readyAt = board.turnReadyAt;
        key = `card-flight:${board.turnToken}:${readyAt}`;
        delayMs = Math.max(0, readyAt - Date.now());
      } else {
        key = `turn:${board.turnToken}:${board.currentTurnPlayerId}`;
        delayMs = Math.max(0, (board.turnEndsAt ?? Date.now() + TURN_DURATION_MS) - Date.now());
      }
    } else {
      const previous = scheduledBoardTimers.get(timerKey);
      if (previous) clearTimeout(previous.handle);
      scheduledBoardTimers.delete(timerKey);
      continue;
    }

    const existing = scheduledBoardTimers.get(timerKey);
    if (existing?.key === key) continue;
    if (existing) clearTimeout(existing.handle);
    const handle = setTimeout(async () => {
      const current = scheduledBoardTimers.get(timerKey);
      if (!current || current.key !== key) return;
      scheduledBoardTimers.delete(timerKey);
      try {
        if (board.phase === 'TRICK_RESOLVING') {
          rooms.resolveBoardTrick(room.code, boardId, board.resolutionToken);
        } else if (board.turnReadyAt !== null) {
          board.turnReadyAt = null;
          board.turnEndsAt = room.turnTimerSeconds === 0
            ? null
            : Date.now() + room.turnTimerSeconds * 1_000;
        } else {
          rooms.timeoutBoardTurn(room.code, boardId, board.currentTurnPlayerId);
        }
        playAiTurns(room);
        await publishRoom(room);
      } catch (error) {
        console.error('[game] Could not advance a dual-board timer.', {
          code: error instanceof GameError ? error.code : 'SERVER_ERROR',
          boardId,
        });
      }
    }, delayMs);
    scheduledBoardTimers.set(timerKey, { key, handle });
  }
}

function scheduleRoomPhase(room: Room): void {
  let key: string;
  let delayMs: number;
  let advance: () => Room;
  switch (room.phase) {
    case 'SHUFFLING':
      key = `shuffle:${room.shuffleToken}`;
      delayMs = Math.max(0, (room.shuffleEndsAt ?? Date.now()) - Date.now());
      advance = () => rooms.finishShuffle(room.code, room.shuffleToken);
      break;
    case 'CUTTING_DECK':
      key = `cut:${room.cutToken}`;
      delayMs = Math.max(0, (room.cutEndsAt ?? Date.now()) - Date.now());
      advance = () => rooms.finishDeckCut(room.code, room.cutToken);
      break;
    case 'REASSEMBLING_DECK':
      key = `reassembly:${room.reassemblyToken}`;
      delayMs = Math.max(0, (room.reassemblyEndsAt ?? Date.now()) - Date.now());
      advance = () => rooms.finishDeckReassembly(room.code, room.reassemblyToken);
      break;
    case 'DEALING_CARDS':
      key = `deal:${room.dealToken}:${room.dealIndex}:${room.dealFinalizing}`;
      delayMs = Math.max(0, (room.dealEndsAt ?? Date.now()) - Date.now());
      advance = () => rooms.dealNextBatch(room.code, room.dealToken);
      break;
    case 'TRICK_RESOLVING':
      key = `trick:${room.resolutionToken}`;
      delayMs = TRICK_RESOLUTION_DELAY_MS;
      advance = () => rooms.resolveTrick(room.code, room.resolutionToken);
      break;
    case 'TRICK_PLAY':
      if (room.boards) return;
      if (room.turnReadyAt === null && room.turnTimerSeconds === 0) return;
      if (room.turnReadyAt === null) {
        const turnEndsAt = room.turnEndsAt ?? Date.now() + TURN_DURATION_MS;
        key = `turn:${room.trickNumber}:${room.currentTrick.length}:${room.turnPlayerId}:${turnEndsAt}`;
        delayMs = Math.max(0, turnEndsAt - Date.now());
        advance = () => rooms.timeoutTurn(room.code, room.turnPlayerId!);
      } else {
        const readyAt = room.turnReadyAt;
        key = `card-flight:${room.trickNumber}:${room.currentTrick.length}:${room.turnPlayerId}:${readyAt}`;
        delayMs = Math.max(0, readyAt - Date.now());
        advance = () => {
          if (room.turnReadyAt === readyAt) {
            room.turnReadyAt = null;
            room.turnEndsAt = room.turnTimerSeconds === 0
              ? null
              : Date.now() + room.turnTimerSeconds * 1_000;
          }
          return room;
        };
      }
      break;
    default:
      return;
  }

  if (scheduledPhaseTimers.get(room.code) === key) return;
  scheduledPhaseTimers.set(room.code, key);
  setTimeout(async () => {
    if (scheduledPhaseTimers.get(room.code) !== key) return;
    scheduledPhaseTimers.delete(room.code);
    try {
      advance();
      if (room.phase === 'TRICK_PLAY') playAiTurns(room);
      await publishRoom(room);
    } catch (error) {
      console.error('[game] Could not advance the room animation phase.', {
        code: error instanceof GameError ? error.code : 'SERVER_ERROR',
      });
    }
  }, delayMs);
}

async function handleAction<T>(
  socket: SpaSocket,
  acknowledge: (response: ActionResponse<T>) => void,
  action: () => Promise<T>,
): Promise<void> {
  try {
    const data = await action();
    acknowledge({ ok: true, ...(data === undefined ? {} : { data }) });
  } catch (error) {
    if (error instanceof GameError) {
      acknowledge({ ok: false, error: { code: error.code, message: error.message } });
      return;
    }
    acknowledge({ ok: false, error: { code: 'SERVER_ERROR', message: 'That action could not be completed.' } });
  }
}

httpServer.listen(port, '0.0.0.0', () => {
  console.log(`Spa game server listening on port ${port}`);
});
