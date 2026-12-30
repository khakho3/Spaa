import { deckCards } from '../../src/game/cards.js';
import {
  dealNextBatch,
  dealRound,
  finishCardFlight,
  playCard,
  resolveBoardTrick,
  resolveTrick,
} from '../../src/game/rules.js';
import type {
  BoardId,
  Card,
  MaxPlayers,
  Rank,
  Room,
  ScoringMode,
  Suit,
  TurnTimerSeconds,
} from '../../src/game/types.js';
import { RoomStore } from '../../src/rooms/room_store.js';

const SUIT_LETTERS: Record<string, Suit> = {
  S: 'SPADES', H: 'HEARTS', D: 'DIAMONDS', C: 'CLUBS',
};
const RANK_LETTERS: Record<string, Rank> = { J: 11, Q: 12, K: 13, A: 14 };

/** Reads shorthand such as `7H`, `10C`, or `AD`. */
export function card(shorthand: string): Card {
  const suit = SUIT_LETTERS[shorthand.slice(-1)]!;
  const face = shorthand.slice(0, -1);
  const rank = RANK_LETTERS[face] ?? (Number(face) as Rank);
  return { id: `${rank}_${suit}`, suit, rank };
}

export function cards(shorthand: string): Card[] {
  return shorthand.split(' ').map(card);
}

/** Seats people named p0, p1, ... and starts the match with p0 dealing. */
export function startedTable(options: {
  players: MaxPlayers;
  targetScore?: number;
  scoringMode?: ScoringMode;
  turnTimerSeconds?: TurnTimerSeconds;
}): { store: RoomStore; room: Room } {
  const store = new RoomStore();
  const room = store.createRoom({
    playerId: 'p0',
    playerName: 'P0',
    socketId: 's0',
    targetScore: options.targetScore ?? 10,
    maxPlayers: options.players,
    scoringMode: options.scoringMode,
    turnTimerSeconds: options.turnTimerSeconds,
  });
  for (let seat = 1; seat < options.players; seat += 1) {
    store.joinRoom({
      roomCode: room.code,
      playerId: `p${seat}`,
      playerName: `P${seat}`,
      socketId: `s${seat}`,
    });
  }
  store.startRoom(room.code, 'p0');
  return { store, room };
}

/**
 * Deals chosen five-card hands, listed by seat, through the real dealing code.
 * p0 deals unless told otherwise.
 */
export function dealHands(room: Room, hands: string[], dealerSeat = 0): void {
  const bySeat = hands.map(cards);
  const count = room.players.length;
  const stacked: Card[] = [];
  if (room.scoringMode === 'TEAM_2V2') {
    for (const [first, second] of [[0, 1], [2, 3]] as const) {
      stacked.push(...bySeat[first]!.slice(0, 3), ...bySeat[second]!.slice(0, 3));
      stacked.push(...bySeat[first]!.slice(3), ...bySeat[second]!.slice(3));
    }
  } else {
    const order = bySeat.map((_, offset) => (dealerSeat + 1 + offset) % count);
    for (const [from, to] of [[0, 3], [3, 5]] as const) {
      for (const seat of order) stacked.push(...bySeat[seat]!.slice(from, to));
    }
  }
  const used = new Set(stacked.map(({ id }) => id));
  const rest = deckCards(room.includeAceOfSpades).filter(({ id }) => !used.has(id));
  dealRound(room, room.players[dealerSeat]!.id, [...stacked, ...rest]);
  finishDealing(room);
}

export function finishDealing(room: Room): void {
  while (room.phase === 'DEALING_CARDS') dealNextBatch(room, room.dealToken);
}

/** Plays a whole trick in turn order and settles it. `plays` maps player ids to cards. */
export function playTrick(room: Room, plays: Record<string, string>): void {
  for (let count = 0; count < Object.keys(plays).length; count += 1) {
    const playerId = room.turnPlayerId!;
    playCard(room, playerId, card(plays[playerId]!).id);
    finishCardFlight(room);
  }
  resolveTrick(room, room.resolutionToken);
}

export function playBoardTrick(room: Room, boardId: BoardId, plays: Record<string, string>): void {
  const board = room.boards![boardId];
  for (let count = 0; count < 2; count += 1) {
    const playerId = board.currentTurnPlayerId;
    playCard(room, playerId, card(plays[playerId]!).id, boardId);
    finishCardFlight(room, boardId);
  }
  resolveBoardTrick(room, boardId, board.resolutionToken);
}
