import type { AddressInfo } from 'node:net';
import { io, type Socket } from 'socket.io-client';

import { AuthError } from '../../src/auth/supabase_auth.js';
import { createGameServer, type GameServer } from '../../src/game_server.js';
import { legalCards } from '../../src/game/cards.js';
import { timings } from '../../src/game/timing.js';
import type { RoomView } from '../../src/game/types.js';
import type { MatchProgress } from '../../src/stats/progression.js';
import { FriendStore } from '../../src/friends/friend_store.js';
import type { TournamentView } from '../../src/tournaments/tournament_store.js';
import { StatsStore } from '../../src/stats/stats_store.js';

const WAIT_LIMIT_MS = 8_000;

/** Shrinks every pause so a real match over real sockets takes about a second. */
export function useFastTimings(): void {
  for (const name of Object.keys(timings) as (keyof typeof timings)[]) timings[name] = 5;
  timings.deckActionLimit = 40;
  timings.nextRoundLimit = 40;
  timings.awayTurnLimit = 40;
}

export interface Reply {
  ok: boolean;
  data?: any;
  error?: { code: string; message: string };
}

export class TestPlayer {
  readonly states: RoomView[] = [];
  readonly progress: MatchProgress[] = [];
  readonly closedRooms: string[] = [];
  readonly tournaments: TournamentView[] = [];

  constructor(readonly id: string, readonly socket: Socket) {
    socket.on('room_state', (state: RoomView) => this.states.push(state));
    socket.on('match_progress', (progress: MatchProgress) => this.progress.push(progress));
    socket.on('tournament_state', (tournament: TournamentView) => this.tournaments.push(tournament));
    socket.on('room_closed', ({ roomCode }: { roomCode: string }) => this.closedRooms.push(roomCode));
  }

  get state(): RoomView {
    return this.states.at(-1)!;
  }

  call(event: string, payload: unknown = {}): Promise<Reply> {
    return this.socket.timeout(WAIT_LIMIT_MS).emitWithAck(event, payload) as Promise<Reply>;
  }

  /** Resolves with the first state that matches, including ones already received. */
  async until(matches: (state: RoomView) => boolean): Promise<RoomView> {
    const deadline = Date.now() + WAIT_LIMIT_MS;
    for (;;) {
      const found = this.states.find(matches);
      if (found) return found;
      if (Date.now() > deadline) {
        throw new Error(`Timed out waiting. Last phase: ${this.states.at(-1)?.phase}`);
      }
      await pause(5);
    }
  }

  async untilTournament(matches: (tournament: TournamentView) => boolean): Promise<TournamentView> {
    const deadline = Date.now() + 2 * WAIT_LIMIT_MS;
    for (;;) {
      const found = this.tournaments.find(matches);
      if (found) return found;
      if (Date.now() > deadline) {
        throw new Error(`Timed out waiting. Last tournament: ${JSON.stringify(this.tournaments.at(-1))}`);
      }
      await pause(5);
    }
  }

  /** Sits down at every tournament table this player is called to, as the clients do. */
  followTournament(): void {
    let seatedAt = '';
    this.socket.on('tournament_state', ({ myRoomCode }: TournamentView) => {
      if (myRoomCode === null || myRoomCode === seatedAt) return;
      seatedAt = myRoomCode;
      this.socket.emit('join_room', { roomCode: myRoomCode });
    });
  }

  /** Makes every decision this player is asked for, as a simple bot would. */
  autoplay(): void {
    this.socket.on('room_state', (state: RoomView) => {
      const roomCode = state.roomCode;
      if (state.phase === 'CUT_DECK' && state.cutterId === this.id) {
        this.socket.emit('cut_deck', { roomCode, cutCount: 9 });
      } else if (state.phase === 'REASSEMBLE_DECK' && state.shufflerId === this.id) {
        this.socket.emit('reassemble_deck', { roomCode });
      } else if (state.phase === 'ROUND_OVER') {
        this.socket.emit('start_next_round', { roomCode });
      } else if (state.phase === 'TRICK_PLAY') {
        this.playIfAsked(state);
      }
    });
  }

  private playIfAsked(state: RoomView): void {
    const hand = state.players.find(({ id }) => id === this.id)!.hand!;
    const board = Object.values(state.boards ?? {}).find(({ playerIds }) => playerIds.includes(this.id));
    const turn = board
      ? { player: board.currentTurnPlayerId, plays: board.currentTrick, readyAt: board.turnReadyAt, open: board.phase === 'TRICK_PLAY' }
      : { player: state.turnPlayerId, plays: state.currentTrick, readyAt: state.turnReadyAt, open: true };
    if (!turn.open || turn.player !== this.id || turn.readyAt !== null || hand.length === 0) return;
    this.socket.emit('play_card', {
      roomCode: state.roomCode,
      cardId: legalCards(hand, turn.plays)[0]!.id,
      boardId: board?.boardId,
    });
  }
}

export interface TestServer {
  server: GameServer;
  stats: StatsStore;
  url: string;
  connect: (id: string) => Promise<TestPlayer>;
  close: () => Promise<void>;
}

/** Runs the real server with a stand-in sign-in: the access token is the player's id. */
export async function startTestServer(): Promise<TestServer> {
  const stats = StatsStore.inMemory();
  const server = createGameServer({
    authenticate: async (token) => {
      if (token === 'expired') throw new AuthError('Your session is invalid. Sign in again.');
      return { id: token, name: token.toUpperCase(), publicName: token };
    },
    stats,
    friends: new FriendStore(),
  });
  await new Promise<void>((resolve) => server.httpServer.listen(0, '127.0.0.1', resolve));
  const url = `http://127.0.0.1:${(server.httpServer.address() as AddressInfo).port}`;
  const sockets: Socket[] = [];
  return {
    server,
    stats,
    url,
    async connect(id) {
      const socket = openSocket(url, id);
      sockets.push(socket);
      await new Promise<void>((resolve, reject) => {
        socket.once('connect', resolve);
        socket.once('connect_error', reject);
      });
      return new TestPlayer(id, socket);
    },
    async close() {
      for (const socket of sockets) socket.disconnect();
      await server.close();
    },
  };
}

export function openSocket(url: string, accessToken?: string): Socket {
  return io(url, {
    transports: ['websocket'],
    auth: accessToken === undefined ? {} : { accessToken },
    reconnection: false,
    forceNew: true,
  });
}

export function pause(ms: number): Promise<void> {
  return new Promise((resolve) => setTimeout(resolve, ms));
}
