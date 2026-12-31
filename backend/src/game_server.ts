import cors from 'cors';
import express from 'express';
import { createServer, type Server as HttpServer } from 'node:http';
import { Server, type Socket } from 'socket.io';

import { AuthError, type Authenticate } from './auth/supabase_auth.js';
import {
  chooseAiCut,
  finishCardFlight,
  GameError,
  isAiPlayer,
  isBotSeat,
  playAiTurns,
  roomView,
  someoneIsHere,
  syncAwayTurnDeadline,
} from './game/rules.js';
import { timings } from './game/timing.js';
import type { BoardId, Player, Room } from './game/types.js';
import type {
  ActionResponse,
  ClientToServerEvents,
  SeatedResult,
  ServerToClientEvents,
  SocketData,
} from './protocol.js';
import { RoomStore, type DepartedTable } from './rooms/room_store.js';
import type { FriendStore } from './friends/friend_store.js';
import {
  TournamentStore,
  tournamentView,
  type Tournament,
  type TournamentView,
} from './tournaments/tournament_store.js';
import type { MatchProgress, MatchResult } from './stats/progression.js';
import type { StatsStore } from './stats/stats_store.js';

const SWEEP_INTERVAL_MS = 60_000;
/** Long enough to survive a locked phone or a shared code that nobody has used yet. */
const ABANDONED_AFTER_MS = 30 * 60_000;
/** The other teams wait for this one, so it ends sooner. */
const ABANDONED_TOURNAMENT_TABLE_MS = 3 * 60_000;
const BOARD_IDS = ['BOARD_1', 'BOARD_2'] as const satisfies readonly BoardId[];
const TIMER_SLOTS = ['TABLE', ...BOARD_IDS] as const;

type EventMap = Record<string, never>;
type SpaSocket = Socket<ClientToServerEvents, ServerToClientEvents, EventMap, SocketData>;
type TimerSlot = (typeof TIMER_SLOTS)[number];

/** The next thing a table does on its own. `key` identifies it, so it is only scheduled once. */
interface TableStep {
  key: string;
  delayMs: number;
  run: () => void;
}

export interface GameServerOptions {
  authenticate: Authenticate;
  stats: StatsStore;
  friends: FriendStore;
  /** Browser origins that may connect. An empty list allows any, for local development. */
  allowedOrigins?: string[];
}

export interface GameServer {
  httpServer: HttpServer;
  rooms: RoomStore;
  close: () => Promise<void>;
}

export function createGameServer({
  authenticate,
  stats,
  friends,
  allowedOrigins = [],
}: GameServerOptions): GameServer {
  // Players type table and tournament codes in the same place, so no two may be alike.
  const rooms: RoomStore = new RoomStore((code) => tournaments.has(code));
  const tournaments = new TournamentStore((code) => rooms.has(code));
  const scheduled = new Map<string, { key: string; handle: NodeJS.Timeout }>();
  const app = express();
  const httpServer = createServer(app);

  app.disable('x-powered-by');
  app.use(cors({
    origin(origin, callback) {
      // Native Android/iOS clients do not send a browser Origin header.
      if (!origin || allowedOrigins.length === 0 || allowedOrigins.includes(origin)) {
        callback(null, true);
        return;
      }
      callback(new Error('Origin is not allowed.'));
    },
  }));
  app.get('/', (_request, response) => {
    response.json({
      status: 'ok',
      service: 'ghanaian-spa-game-server',
      health: '/health',
      client: 'https://ghanaian-spa-card-game.vercel.app',
    });
  });
  app.get('/health', (_request, response) => {
    response.json({ status: 'ok', service: 'ghanaian-spa-game-server' });
  });

  const io = new Server<ClientToServerEvents, ServerToClientEvents, EventMap, SocketData>(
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
      socket.data.player = await authenticate(accessToken);
      next();
    } catch (error) {
      if (error instanceof AuthError) {
        next(error);
        return;
      }
      console.error('[auth] Could not verify a game session.', { errorName: errorName(error) });
      next(new Error('Could not verify your session. Try again.'));
    }
  });

  io.on('connection', (socket) => {
    const { player } = socket.data;
    friends.remember(player.id, player.publicName);
    void socket.join(personal(player.id));

    socket.on('preview_room', (payload, acknowledge) => {
      void respond(acknowledge, async () => ({ preview: rooms.previewRoom(payload.roomCode) }));
    });

    socket.on('create_room', (payload, acknowledge) => {
      void respond(acknowledge, () => takeSeat(socket, rooms.createRoom({
        ...seatRequest(socket),
        targetScore: payload.targetScore,
        maxPlayers: payload.maxPlayers,
        scoringMode: payload.scoringMode,
        includeAceOfSpades: payload.includeAceOfSpades,
        includeAces: payload.includeAces,
        turnTimerSeconds: payload.turnTimerSeconds,
      })));
    });

    socket.on('quick_match_ai', (payload, acknowledge) => {
      void respond(acknowledge, () => takeSeat(socket, rooms.createAiRoom({
        ...seatRequest(socket),
        targetScore: payload.targetScore,
        playerCount: payload.playerCount,
        scoringMode: payload.scoringMode,
        aiDifficulty: payload.aiDifficulty,
        includeAceOfSpades: payload.includeAceOfSpades,
        includeAces: payload.includeAces,
      })));
    });

    socket.on('join_room', (payload, acknowledge) => {
      void respond(acknowledge, () => takeSeat(socket, rooms.joinRoom({
        ...seatRequest(socket),
        roomCode: payload.roomCode,
      })));
    });

    socket.on('choose_seat', (payload, acknowledge) => {
      void respond(acknowledge, () =>
        seated(socket, rooms.chooseSeat(payload.roomCode, player.id, payload.seatIndex)));
    });

    socket.on('choose_partner', (payload, acknowledge) => {
      void respond(acknowledge, () =>
        seated(socket, rooms.choosePartner(payload.roomCode, player.id, payload.partnerId)));
    });

    socket.on('set_scoring_mode', (payload, acknowledge) => {
      void respond(acknowledge, () =>
        seated(socket, rooms.setScoringMode(payload.roomCode, player.id, payload.scoringMode)));
    });

    socket.on('start_room', (payload, acknowledge) => {
      void respond(acknowledge, () => seated(socket, rooms.startRoom(payload.roomCode, player.id)));
    });

    socket.on('close_room', (payload, acknowledge) => {
      void respond(acknowledge, async () => {
        const room = rooms.closeRoom(payload.roomCode, player.id);
        await socket.leave(room.code);
        await dismissTable(room);
      });
    });

    socket.on('leave_room', (payload, acknowledge) => {
      void respond(acknowledge, () => depart(socket, rooms.leaveRoom({
        roomCode: payload.roomCode,
        playerId: player.id,
        socketId: socket.id,
      })));
    });

    socket.on('cut_deck', (payload, acknowledge) => {
      void respond(acknowledge, () =>
        moveOn(rooms.cutDeck(payload.roomCode, player.id, payload.cutCount)));
    });

    socket.on('reassemble_deck', (payload, acknowledge) => {
      void respond(acknowledge, () => moveOn(rooms.reassembleDeck(payload.roomCode, player.id)));
    });

    socket.on('play_card', (payload, acknowledge) => {
      void respond(acknowledge, () =>
        moveOn(rooms.playCard(payload.roomCode, player.id, payload.cardId, payload.boardId)));
    });

    socket.on('start_next_round', (payload, acknowledge) => {
      void respond(acknowledge, () => moveOn(rooms.startNextRound(payload.roomCode, player.id)));
    });

    socket.on('rematch', (payload, acknowledge) => {
      void respond(acknowledge, () => moveOn(rooms.voteRematch(payload.roomCode, player.id)));
    });

    socket.on('get_profile', (_payload, acknowledge) => {
      void respond(acknowledge, async () => ({
        profile: stats.profile(player.id, player.publicName),
      }));
    });

    socket.on('preview_tournament', (payload, acknowledge) => {
      void respond(acknowledge, async () => ({
        tournament: tournaments.preview(payload.code, player.id),
      }));
    });

    socket.on('create_tournament', (payload, acknowledge) => {
      void respond(acknowledge, () => enterTournament(socket, tournaments.create({
        ...seatRequest(socket),
        targetScore: payload.targetScore,
        includeAces: payload.includeAces,
        includeAceOfSpades: payload.includeAceOfSpades,
        turnTimerSeconds: payload.turnTimerSeconds,
      })));
    });

    socket.on('join_tournament', (payload, acknowledge) => {
      void respond(acknowledge, () => enterTournament(socket, tournaments.join({
        ...seatRequest(socket),
        code: payload.code,
      })));
    });

    socket.on('choose_tournament_partner', (payload, acknowledge) => {
      void respond(acknowledge, () =>
        inTournament(socket, tournaments.choosePartner(payload.code, player.id, payload.partnerId)));
    });

    socket.on('start_tournament', (payload, acknowledge) => {
      void respond(acknowledge, () =>
        inTournament(socket, tournaments.start(payload.code, player.id)));
    });

    socket.on('leave_tournament', (payload, acknowledge) => {
      void respond(acknowledge, () => leaveTournament(payload.code, player.id));
    });

    socket.on('get_friends', (_payload, acknowledge) => {
      void respond(acknowledge, async () => ({ friends: friendsOf(player.id) }));
    });

    socket.on('send_friend_request', (payload, acknowledge) => {
      void respond(acknowledge, async () => {
        const { playerId } = payload;
        // An id is only good for someone this player can see now.
        const known = typeof playerId === 'string' &&
          (rooms.sharedBy(player.id, playerId) || tournaments.sharedBy(player.id, playerId));
        const other = known ? playerId : friends.findByCode(payload.code);
        friends.sendRequest(player.id, other);
        return friendsChanged(player.id, other);
      });
    });

    socket.on('answer_friend_request', (payload, acknowledge) => {
      void respond(acknowledge, async () => {
        friends.answerRequest(player.id, payload.playerId, payload.accept === true);
        return friendsChanged(player.id, payload.playerId);
      });
    });

    socket.on('remove_friend', (payload, acknowledge) => {
      void respond(acknowledge, async () => {
        friends.remove(player.id, payload.playerId);
        return friendsChanged(player.id, payload.playerId);
      });
    });

    socket.on('get_leaderboard', (payload, acknowledge) => {
      void respond(acknowledge, async () => ({
        leaderboard: stats.leaderboard(payload?.scope === 'WEEK' ? 'WEEK' : 'ALL_TIME', player.id),
      }));
    });

    socket.on('disconnect', async () => {
      try {
        for (const room of rooms.disconnectPlayer(player.id, socket.id)) await publishRoom(room);
        for (const tournament of tournaments.disconnect(player.id, socket.id)) {
          await publishTournament(tournament);
        }
      } catch (error) {
        logFailure('Could not update a table after a disconnect.', error);
      }
    });
  });

  function seatRequest(socket: SpaSocket) {
    const { id, name, publicName } = socket.data.player;
    return { playerId: id, playerName: name, publicName, socketId: socket.id };
  }

  /** Sits a player at a table, first giving up any other table they were still holding. */
  async function takeSeat(socket: SpaSocket, room: Room): Promise<SeatedResult> {
    await leaveOthers(socket, room.code, room.tournament?.code ?? null);
    if (room.tournament && tournaments.has(room.tournament.code)) {
      // Taking the seat also brings back someone who had walked out of the tournament.
      await enterTournament(socket, tournaments.join({ ...seatRequest(socket), code: room.tournament.code }), room.code);
    }
    await socket.join(room.code);
    return seated(socket, room);
  }

  /** One person, one table: gives up whatever this player was still part of. */
  async function leaveOthers(socket: SpaSocket, roomCode: string | null, tournamentCode: string | null): Promise<void> {
    const { id } = socket.data.player;
    for (const { code } of tournaments.othersWith(id, tournamentCode)) await leaveTournament(code, id);
    for (const departed of rooms.releaseOtherTables(id, roomCode)) await depart(socket, departed);
  }

  async function enterTournament(
    socket: SpaSocket,
    tournament: Tournament,
    roomCode: string | null = null,
  ): Promise<{ tournament: TournamentView }> {
    const { id } = socket.data.player;
    const current = tournamentView(tournament, id).myRoomCode;
    await leaveOthers(socket, roomCode ?? current, tournament.code);
    await socket.join(tournamentChannel(tournament.code));
    return inTournament(socket, tournament);
  }

  async function inTournament(socket: SpaSocket, tournament: Tournament): Promise<{ tournament: TournamentView }> {
    await publishTournament(tournament);
    return { tournament: tournamentView(tournament, socket.data.player.id) };
  }

  async function leaveTournament(code: string, playerId: string): Promise<void> {
    const { tournament, closed } = tournaments.leave(code, playerId);
    const channel = tournamentChannel(tournament.code);
    io.in(personal(playerId)).socketsLeave(channel);
    if (closed) {
      io.to(channel).emit('tournament_closed', { code: tournament.code });
      io.in(channel).socketsLeave(channel);
      return;
    }
    await publishTournament(tournament);
  }

  /** Opens the tables a tournament is waiting for, then shows everyone where it stands. */
  async function publishTournament(tournament: Tournament): Promise<void> {
    if (!tournaments.isOpen(tournament)) return;
    const opened: Room[] = [];
    for (const match of tournaments.matchesToSeat(tournament)) {
      const room = rooms.createTournamentTable({
        tournament: { code: tournament.code, roundName: tournament.rounds.at(-1)!.name },
        targetScore: tournament.targetScore,
        includeAces: tournament.includeAces,
        includeAceOfSpades: tournament.includeAceOfSpades,
        turnTimerSeconds: tournament.turnTimerSeconds,
        seats: tournaments.seatsFor(tournament, match)
          .map(({ id, name, publicName, left }) => ({ id, name, publicName, left })),
      });
      match.roomCode = room.code;
      opened.push(room);
    }
    syncTournamentTimer(tournament);
    for (const socket of await io.in(tournamentChannel(tournament.code)).fetchSockets()) {
      socket.emit('tournament_state', tournamentView(tournament, socket.data.player.id));
    }
    for (const room of opened) await moveOn(room);
  }

  function syncTournamentTimer(tournament: Tournament): void {
    const id = tournamentChannel(tournament.code);
    const { nextRoundAt } = tournament;
    if (nextRoundAt === null || scheduled.has(id)) return;
    const handle = setTimeout(async () => {
      scheduled.delete(id);
      if (!tournaments.isOpen(tournament)) return;
      try {
        tournaments.startNextRound(tournament);
        await publishTournament(tournament);
      } catch (error) {
        logFailure('Could not start the next round of a tournament.', error);
      }
    }, Math.max(0, nextRoundAt - Date.now()));
    scheduled.set(id, { key: id, handle });
  }

  /** Passes a tournament table's score on to its tournament. `closed` tables end as they stand. */
  async function reportToTournament(room: Room, closed: boolean): Promise<void> {
    const tournament = room.tournament && tournaments.find(room.tournament.code);
    if (!tournament) return;
    const [a, b] = room.teamScores;
    const over = room.phase === 'MATCH_OVER' || closed;
    const winner = !over ? null : room.matchWinnerTeam === 1 || (room.matchWinnerTeam === null && b > a) ? 1 : 0;
    if (tournaments.updateScore(tournament, room.code, [a, b], winner)) await publishTournament(tournament);
  }

  function friendsOf(playerId: string) {
    return friends.view(playerId, (id) => (io.sockets.adapter.rooms.get(personal(id))?.size ?? 0) > 0);
  }

  /** Tells both people, and answers the one who acted. */
  function friendsChanged(playerId: string, otherId: string) {
    io.to(personal(otherId)).emit('friends_changed', friendsOf(otherId));
    const mine = friendsOf(playerId);
    io.to(personal(playerId)).emit('friends_changed', mine);
    return { friends: mine };
  }

  async function seated(socket: SpaSocket, room: Room): Promise<SeatedResult> {
    await publishRoom(room);
    return { roomCode: room.code, state: roomView(room, socket.data.player.id) };
  }

  async function depart(socket: SpaSocket, { room, closed }: DepartedTable): Promise<void> {
    await socket.leave(room.code);
    const { id } = socket.data.player;
    const unfinished = room.tournament !== null && room.phase !== 'MATCH_OVER' &&
      tournaments.find(room.tournament.code)?.players.some((entry) => entry.id === id && !entry.left);
    // Walking out of a tournament match is walking out of the tournament.
    if (unfinished) await leaveTournament(room.tournament!.code, id);
    if (closed) await dismissTable(room);
    else await moveOn(room);
  }

  /** Lets any waiting AI seat act, then shows everyone the result. */
  async function moveOn(room: Room): Promise<void> {
    playAiTurns(room);
    await publishRoom(room);
  }

  /** Clears up after a table the store has already removed. */
  async function dismissTable(room: Room): Promise<void> {
    for (const slot of TIMER_SLOTS) cancelStep(room, slot);
    recordForfeits(room);
    io.to(room.code).emit('room_closed', { roomCode: room.code });
    io.in(room.code).socketsLeave(room.code);
    await reportToTournament(room, true);
  }

  async function publishRoom(room: Room): Promise<void> {
    if (!rooms.isOpen(room)) return;
    syncAwayTurnDeadline(room);
    syncTimers(room);
    const progress = recordFinishedMatch(room);
    for (const socket of await io.in(room.code).fetchSockets()) {
      const playerId = socket.data.player?.id;
      const seat = room.players.find((candidate) => candidate.id === playerId);
      if (!seat || seat.status !== 'PLAYING') continue;
      socket.emit('room_state', roomView(room, seat.id));
      const earned = progress.get(seat.id);
      if (earned) socket.emit('match_progress', earned);
    }
    await reportToTournament(room, false);
  }

  function recordFinishedMatch(room: Room): Map<string, MatchProgress> {
    const progress = new Map<string, MatchProgress>();
    if (room.phase !== 'MATCH_OVER' || room.matchRecorded) return progress;
    room.matchRecorded = true;
    for (const player of room.players) {
      if (isAiPlayer(room, player.id) || player.status === 'SITTING_OUT') continue;
      progress.set(
        player.id,
        stats.recordMatch(player.id, player.publicName, matchResultFor(room, player)),
      );
    }
    return progress;
  }

  /** A match that closes unfinished still counts against the people who walked out of it. */
  function recordForfeits(room: Room): void {
    if (room.matchRecorded) return;
    room.matchRecorded = true;
    for (const player of room.players) {
      if (player.status !== 'LEFT') continue;
      stats.recordMatch(player.id, player.publicName, matchResultFor(room, player));
    }
  }

  function syncTimers(room: Room): void {
    setStep(room, 'TABLE', tableStep(room));
    for (const boardId of BOARD_IDS) setStep(room, boardId, boardStep(room, boardId));
  }

  function setStep(room: Room, slot: TimerSlot, step: TableStep | null): void {
    const id = `${room.code}:${slot}`;
    if (step !== null && scheduled.get(id)?.key === step.key) return;
    cancelStep(room, slot);
    if (step === null) return;
    const handle = setTimeout(async () => {
      scheduled.delete(id);
      if (!rooms.isOpen(room)) return;
      try {
        step.run();
        await moveOn(room);
      } catch (error) {
        logFailure('Could not advance a table.', error);
      }
    }, Math.max(0, step.delayMs));
    scheduled.set(id, { key: step.key, handle });
  }

  function cancelStep(room: Room, slot: TimerSlot): void {
    const id = `${room.code}:${slot}`;
    clearTimeout(scheduled.get(id)?.handle);
    scheduled.delete(id);
  }

  function tableStep(room: Room): TableStep | null {
    const until = (time: number | null) => (time ?? Date.now()) - Date.now();
    switch (room.phase) {
      case 'SHUFFLING':
        return {
          key: `shuffle:${room.shuffleToken}`,
          delayMs: until(room.shuffleEndsAt),
          run: () => rooms.finishShuffle(room.code, room.shuffleToken),
        };
      case 'CUT_DECK': {
        const cutterId = room.cutterId!;
        if (isBotSeat(room, cutterId)) {
          return {
            key: `ai-cut:${room.shuffleToken}`,
            delayMs: timings.aiDeckAction,
            run: () => rooms.cutDeck(room.code, cutterId, chooseAiCut(room, cutterId)),
          };
        }
        return overdueStep(room, () => rooms.cutDeck(room.code, cutterId, null));
      }
      case 'CUTTING_DECK':
        return {
          key: `cut:${room.cutToken}`,
          delayMs: until(room.cutEndsAt),
          run: () => rooms.finishDeckCut(room.code, room.cutToken),
        };
      case 'REASSEMBLE_DECK': {
        const shufflerId = room.shufflerId!;
        const reassemble = () => rooms.reassembleDeck(room.code, shufflerId);
        if (isBotSeat(room, shufflerId)) {
          return {
            key: `ai-reassemble:${room.cutToken}`,
            delayMs: timings.aiDeckAction,
            run: reassemble,
          };
        }
        return overdueStep(room, reassemble);
      }
      case 'REASSEMBLING_DECK':
        return {
          key: `reassembly:${room.reassemblyToken}`,
          delayMs: until(room.reassemblyEndsAt),
          run: () => rooms.finishDeckReassembly(room.code, room.reassemblyToken),
        };
      case 'DEALING_CARDS':
        return {
          key: `deal:${room.dealToken}:${room.dealIndex}:${room.dealFinalizing}`,
          delayMs: until(room.dealEndsAt),
          run: () => rooms.dealNextBatch(room.code, room.dealToken),
        };
      case 'TRICK_PLAY':
        if (room.boards) return null;
        if (room.turnReadyAt !== null) {
          return {
            key: `flight:${room.turnPlayerId}:${room.turnReadyAt}`,
            delayMs: until(room.turnReadyAt),
            run: () => finishCardFlight(room),
          };
        }
        if (room.turnEndsAt === null || !someoneIsHere(room)) return null;
        return {
          key: `turn:${room.turnPlayerId}:${room.turnEndsAt}`,
          delayMs: until(room.turnEndsAt),
          run: () => rooms.timeoutTurn(room.code, room.turnPlayerId!),
        };
      case 'TRICK_RESOLVING':
        return {
          key: `trick:${room.resolutionToken}`,
          delayMs: timings.cardFlight + timings.trickReview,
          run: () => rooms.resolveTrick(room.code, room.resolutionToken),
        };
      case 'ROUND_OVER':
        return overdueStep(room, () => rooms.startNextRound(room.code, room.roundWinnerId!));
      default:
        return null;
    }
  }

  /** Acts for a player who has kept a private table waiting. Paused while nobody is there. */
  function overdueStep(room: Room, run: () => void): TableStep | null {
    if (room.actionEndsAt === null || !someoneIsHere(room)) return null;
    return {
      key: `overdue:${room.phase}:${room.actionEndsAt}`,
      delayMs: room.actionEndsAt - Date.now(),
      run,
    };
  }

  function boardStep(room: Room, boardId: BoardId): TableStep | null {
    const board = room.phase === 'TRICK_PLAY' ? room.boards?.[boardId] : undefined;
    if (board?.phase === 'TRICK_RESOLVING') {
      return {
        key: `trick:${board.resolutionToken}`,
        delayMs: timings.cardFlight + timings.trickReview,
        run: () => rooms.resolveBoardTrick(room.code, boardId, board.resolutionToken),
      };
    }
    if (board?.phase !== 'TRICK_PLAY') return null;
    if (board.turnReadyAt !== null) {
      return {
        key: `flight:${board.turnToken}:${board.turnReadyAt}`,
        delayMs: board.turnReadyAt - Date.now(),
        run: () => finishCardFlight(room, boardId),
      };
    }
    if (board.turnEndsAt === null || !someoneIsHere(room)) return null;
    return {
      key: `turn:${board.turnToken}:${board.turnEndsAt}`,
      delayMs: board.turnEndsAt - Date.now(),
      run: () => rooms.timeoutBoardTurn(room.code, boardId, board.currentTurnPlayerId),
    };
  }

  const sweeper = setInterval(() => {
    for (const room of rooms.sweepAbandoned(ABANDONED_AFTER_MS, ABANDONED_TOURNAMENT_TABLE_MS)) {
      void dismissTable(room);
    }
    tournaments.sweepAbandoned(ABANDONED_AFTER_MS);
  }, SWEEP_INTERVAL_MS);
  sweeper.unref();

  return {
    httpServer,
    rooms,
    async close() {
      clearInterval(sweeper);
      for (const { handle } of scheduled.values()) clearTimeout(handle);
      scheduled.clear();
      await io.close();
    },
  };
}

/** Every device one player has open. */
const personal = (playerId: string) => `player:${playerId}`;
const tournamentChannel = (code: string) => `tournament:${code}`;

function matchResultFor(room: Room, player: Player): MatchResult {
  const teamGame = room.scoringMode === 'TEAM_2V2';
  const facedSomeone = room.players.some((other) =>
    other.id !== player.id &&
    !isAiPlayer(room, other.id) &&
    other.status !== 'SITTING_OUT' &&
    !(teamGame && other.teamId === player.teamId),
  );
  return {
    won: teamGame
      ? room.matchWinnerTeam !== null && player.teamId === room.matchWinnerTeam
      : room.matchWinnerId === player.id,
    forfeited: player.status === 'LEFT',
    teamGame,
    opponents: facedSomeone ? 'HUMAN' : room.aiDifficulty,
    targetScore: room.targetScore,
    tally: room.tallies[player.id] ?? {
      roundsWon: 0, points: 0, dry6: 0, dry7: 0, chains: 0, doubleSixes: 0, bestRound: 0,
    },
  };
}

/**
 * Runs one player action and answers it. Clients may leave out the callback or
 * send nonsense; neither may ever throw from here, because that would stop the
 * whole process and every table in it.
 */
async function respond<T>(
  acknowledge: ((response: ActionResponse<T>) => void) | undefined,
  action: () => Promise<T>,
): Promise<void> {
  let response: ActionResponse<T>;
  try {
    const data = await action();
    response = { ok: true, ...(data === undefined ? {} : { data }) };
  } catch (error) {
    if (!(error instanceof GameError)) logFailure('An action failed unexpectedly.', error);
    response = {
      ok: false,
      error: error instanceof GameError
        ? { code: error.code, message: error.message }
        : { code: 'SERVER_ERROR', message: 'That action could not be completed.' },
    };
  }
  if (typeof acknowledge === 'function') acknowledge(response);
}

function errorName(error: unknown): string {
  return error instanceof Error ? error.name : 'UnknownError';
}

/** Logs what went wrong without card or account details. */
function logFailure(message: string, error: unknown): void {
  console.error(`[game] ${message}`, {
    code: error instanceof GameError ? error.code : errorName(error),
  });
}
