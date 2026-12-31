import { randomInt } from 'node:crypto';

import {
  completeDeckCut,
  completeDeckReassembly,
  dealNextBatch,
  GameError,
  finishDeckCut,
  finishDeckReassembly,
  finishShuffle,
  humansPlaying,
  isBotSeat,
  nextRound,
  playCard,
  prepareDeckCut,
  rematchVoters,
  resolveTrick,
  resolveBoardTrick,
  resumeTable,
  someoneIsHere,
  startRematch,
  timeoutTurn,
  timeoutBoardTurn,
} from '../game/rules.js';
import type {
  AiDifficulty,
  BoardId,
  MaxPlayers,
  Player,
  Room,
  RoomPreview,
  ScoringMode,
  TournamentTable,
  TurnTimerSeconds,
} from '../game/types.js';

const ROOM_ALPHABET = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';

/** A table one player has just given up, and whether that closed it for good. */
export interface DepartedTable {
  room: Room;
  closed: boolean;
}

function newPlayer(
  seat: Pick<Player, 'id' | 'name' | 'seatIndex' | 'socketId'> & { publicName?: string | null },
  scoringMode: ScoringMode,
): Player {
  return {
    ...seat,
    publicName: seat.publicName ?? null,
    connected: true,
    status: 'PLAYING',
    hand: [],
    score: 0,
    teamId: scoringMode === 'TEAM_2V2' ? seat.seatIndex % 2 : null,
  };
}

export function makeCode(): string {
  return Array.from({ length: 5 }, () => ROOM_ALPHABET[randomInt(ROOM_ALPHABET.length)]).join('');
}

/** The settings a table and a tournament have in common. They come from a client, so check them. */
export function checkTableSettings(input: { targetScore: number; turnTimerSeconds: number }): void {
  if (!Number.isSafeInteger(input.targetScore) || input.targetScore < 1) {
    throw new GameError('INVALID_TARGET_SCORE', 'Choose a positive whole-number winning score.');
  }
  if (![0, 12, 15].includes(input.turnTimerSeconds)) {
    throw new GameError('INVALID_TURN_TIMER', 'Choose a 12-second, 15-second, or disabled turn timer.');
  }
}

export class RoomStore {
  private readonly rooms = new Map<string, Room>();

  constructor(private readonly codeInUse: (code: string) => boolean = () => false) {}

  has(code: string): boolean {
    return this.rooms.has(code);
  }

  /** False once a table has been closed, even if an old timer still refers to it. */
  isOpen(room: Room): boolean {
    return this.rooms.get(room.code) === room;
  }

  createRoom(input: {
    playerId: string;
    playerName: string;
    publicName?: string | null;
    socketId: string;
    targetScore: number;
    maxPlayers?: MaxPlayers;
    scoringMode?: ScoringMode;
    aiDifficulty?: AiDifficulty;
    includeAceOfSpades?: boolean;
    includeAces?: boolean;
    turnTimerSeconds?: TurnTimerSeconds;
  }): Room {
    const turnTimerSeconds = input.turnTimerSeconds ?? 12;
    checkTableSettings({ targetScore: input.targetScore, turnTimerSeconds });
    const maxPlayers = input.maxPlayers ?? 2;
    if (![2, 3, 4].includes(maxPlayers)) {
      throw new GameError('INVALID_PLAYER_COUNT', 'A Spa table supports two, three, or four players.');
    }
    // Older clients do not send it, and mean the usual deck.
    const includeAces = input.includeAces !== false;
    const scoringMode = input.scoringMode ?? 'INDIVIDUAL';
    const aiDifficulty = input.aiDifficulty ?? 'STREET_PRO';
    if (!['CASUAL', 'STREET_PRO', 'DRY_6_MASTER'].includes(aiDifficulty)) {
      throw new GameError('INVALID_AI_DIFFICULTY', 'Choose a supported AI skill level.');
    }
    if (scoringMode !== 'INDIVIDUAL' && scoringMode !== 'TEAM_2V2') {
      throw new GameError('INVALID_SCORING_MODE', 'Choose individual play or Team 2v2.');
    }
    if (scoringMode === 'TEAM_2V2' && maxPlayers !== 4) {
      throw new GameError('TEAM_MODE_REQUIRES_FOUR', 'Team 2v2 requires a four-player table.');
    }

    let code = makeCode();
    while (this.rooms.has(code) || this.codeInUse(code)) code = makeCode();

    const host = newPlayer(
      {
        id: input.playerId,
        name: input.playerName,
        publicName: input.publicName,
        seatIndex: 0,
        socketId: input.socketId,
      },
      scoringMode,
    );
    const room: Room = {
      code,
      hostId: input.playerId,
      targetScore: input.targetScore,
      gameMode: 'PRIVATE',
      aiDifficulty,
      includeAceOfSpades: includeAces && (input.includeAceOfSpades ?? false),
      includeAces,
      turnTimerSeconds,
      turnEndsAt: null,
      scoringMode,
      maxPlayers,
      phase: 'WAITING_FOR_PLAYERS',
      deck: [],
      players: [host],
      shufflerId: null,
      cutterId: null,
      cutCount: null,
      shuffleToken: 0,
      shuffleEndsAt: null,
      cutToken: 0,
      cutEndsAt: null,
      reassemblyToken: 0,
      reassemblyEndsAt: null,
      dealToken: 0,
      dealQueue: [],
      dealIndex: 0,
      dealFinalizing: false,
      dealEndsAt: null,
      dealSequenceNumber: 0,
      lastDealtPlayerId: null,
      lastDealtBatchSize: 0,
      roundNumber: 0,
      trickNumber: 0,
      leadPlayerId: null,
      turnPlayerId: null,
      turnReadyAt: null,
      roundStarterId: input.playerId,
      currentTrick: [],
      trickResults: [],
      lastRoundPoints: 0,
      matchWinnerId: null,
      matchWinnerTeam: null,
      teamScores: [0, 0],
      boards: null,
      roundTeamPoints: [0, 0],
      suddenDeath: false,
      roundWinnerId: null,
      pendingTrickWinnerId: null,
      resolutionToken: 0,
      redealCount: 0,
      actionEndsAt: null,
      matchNumber: 1,
      matchStartedAt: null,
      tallies: {},
      matchReport: null,
      matchRecorded: false,
      rematchVotes: [],
      emptySince: null,
      tournament: null,
    };
    this.rooms.set(code, room);
    return room;
  }

  /**
   * Opens a table for one tournament match and starts it. The four seats belong to
   * the players from the start, and each takes theirs with joinRoom.
   */
  createTournamentTable(input: {
    tournament: TournamentTable;
    targetScore: number;
    includeAces: boolean;
    includeAceOfSpades: boolean;
    turnTimerSeconds: TurnTimerSeconds;
    seats: Array<Pick<Player, 'id' | 'name' | 'publicName'> & { left: boolean }>;
  }): Room {
    const [first] = input.seats;
    const room = this.createRoom({
      playerId: first!.id,
      playerName: first!.name,
      socketId: '',
      targetScore: input.targetScore,
      maxPlayers: 4,
      scoringMode: 'TEAM_2V2',
      includeAces: input.includeAces,
      includeAceOfSpades: input.includeAceOfSpades,
      turnTimerSeconds: input.turnTimerSeconds,
    });
    room.tournament = input.tournament;
    room.players = input.seats.map(({ left, ...seat }, seatIndex) => ({
      ...newPlayer({ ...seat, seatIndex, socketId: null }, room.scoringMode),
      connected: false,
      status: left ? 'LEFT' : 'PLAYING',
    }));
    room.emptySince = Date.now();
    room.matchStartedAt = Date.now();
    prepareDeckCut(room, room.players[0]!.id, room.players[1]!.id);
    return room;
  }

  /** Whether two people are at the same table now. */
  sharedBy(playerId: string, otherId: string): boolean {
    return [...this.rooms.values()].some(({ players }) =>
      [playerId, otherId].every((wanted) => players.some(({ id }) => id === wanted)));
  }

  createAiRoom(input: {
    playerId: string;
    playerName: string;
    publicName?: string | null;
    socketId: string;
    targetScore: number;
    playerCount?: MaxPlayers;
    scoringMode?: ScoringMode;
    aiDifficulty?: AiDifficulty;
    includeAceOfSpades?: boolean;
    includeAces?: boolean;
  }): Room {
    const room = this.createRoom({
      playerId: input.playerId,
      playerName: input.playerName,
      publicName: input.publicName,
      socketId: input.socketId,
      targetScore: input.targetScore,
      maxPlayers: input.playerCount,
      scoringMode: input.scoringMode,
      aiDifficulty: input.aiDifficulty,
      includeAceOfSpades: input.includeAceOfSpades,
      includeAces: input.includeAces,
    });
    room.gameMode = 'AI';
    for (let seat = 1; seat < room.maxPlayers; seat += 1) {
      room.players.push(newPlayer(
        {
          id: `ai:${room.code}:${seat}`,
          name: seat === 1 ? 'Spa AI' : `Spa AI ${seat}`,
          seatIndex: seat,
          socketId: null,
        },
        room.scoringMode,
      ));
    }
    room.matchStartedAt = Date.now();
    prepareDeckCut(room, input.playerId, room.players[1]!.id);
    return room;
  }

  joinRoom(input: {
    roomCode: string;
    playerId: string;
    playerName: string;
    publicName?: string | null;
    socketId: string;
  }): Room {
    const room = this.getRoom(input.roomCode);
    const player = room.players.find((candidate) => candidate.id === input.playerId);

    if (!player) {
      if (room.phase !== 'WAITING_FOR_PLAYERS') {
        throw new GameError('GAME_ALREADY_STARTED', 'This game has already started.');
      }
      if (room.players.length >= room.maxPlayers) {
        throw new GameError('ROOM_FULL', 'This table is already full.');
      }
      const occupiedSeats = new Set(room.players.map((candidate) => candidate.seatIndex));
      let seatIndex = 0;
      while (occupiedSeats.has(seatIndex)) seatIndex += 1;
      room.players.push(newPlayer(
        {
          id: input.playerId,
          name: input.playerName,
          publicName: input.publicName,
          seatIndex,
          socketId: input.socketId,
        },
        room.scoringMode,
      ));
      room.players.sort((a, b) => a.seatIndex - b.seatIndex);
    } else {
      // Coming back always returns the seat, even if the AI has been covering it.
      const tableWasPaused = !someoneIsHere(room);
      player.name = input.playerName;
      player.publicName = input.publicName ?? player.publicName;
      player.socketId = input.socketId;
      player.connected = true;
      player.status = 'PLAYING';
      if (tableWasPaused) resumeTable(room);
    }

    room.emptySince = null;
    return room;
  }

  previewRoom(roomCode: string): RoomPreview {
    const room = this.getRoom(roomCode);
    const host = room.players.find((player) => player.id === room.hostId);
    return {
      roomCode: room.code,
      hostId: room.hostId,
      hostName: host?.name ?? 'Host',
      targetScore: room.targetScore,
      gameMode: room.gameMode,
      scoringMode: room.scoringMode,
      maxPlayers: room.maxPlayers,
      includeAceOfSpades: room.includeAceOfSpades,
      includeAces: room.includeAces,
      turnTimerSeconds: room.turnTimerSeconds,
      phase: room.phase,
      players: room.players.map((player) => ({
        id: player.id,
        name: player.name,
        connected: player.connected,
        seatIndex: player.seatIndex,
      })),
    };
  }

  closeRoom(roomCode: string, playerId: string): Room {
    const room = this.getRoom(roomCode);
    if (room.hostId !== playerId) {
      throw new GameError('HOST_ONLY', 'Only the host can close this table.');
    }
    if (room.phase !== 'WAITING_FOR_PLAYERS') {
      throw new GameError(
        'ROOM_ALREADY_STARTED',
        'A started match cannot be closed from the lobby.',
      );
    }
    this.rooms.delete(room.code);
    return room;
  }

  /**
   * Gives up a seat. In the lobby the seat opens again. Once a match has started
   * the AI takes over so the others can finish, and the player may still return.
   */
  leaveRoom(input: {
    roomCode: string;
    playerId: string;
    socketId: string;
  }): DepartedTable {
    const room = this.getRoom(input.roomCode);
    if (room.phase === 'WAITING_FOR_PLAYERS' && room.hostId === input.playerId) {
      throw new GameError(
        'HOST_MUST_CLOSE_ROOM',
        'The host must close the table for everyone.',
      );
    }
    const player = room.players.find(
      (candidate) => candidate.id === input.playerId && candidate.socketId === input.socketId,
    );
    if (!player) {
      throw new GameError('NOT_IN_ROOM', 'You are not seated in this table.');
    }
    return this.giveUpSeat(room, player);
  }

  /** One person, one table: taking a new seat gives up any seat held elsewhere. */
  releaseOtherTables(playerId: string, keepRoomCode: string | null): DepartedTable[] {
    const departed: DepartedTable[] = [];
    for (const room of [...this.rooms.values()]) {
      const player = room.players.find((candidate) => candidate.id === playerId);
      if (room.code === keepRoomCode || !player || player.status !== 'PLAYING') continue;
      departed.push(this.giveUpSeat(room, player));
    }
    return departed;
  }

  private giveUpSeat(room: Room, player: Player): DepartedTable {
    if (room.phase === 'WAITING_FOR_PLAYERS') {
      const closed = player.id === room.hostId;
      if (closed) this.rooms.delete(room.code);
      else room.players.splice(room.players.indexOf(player), 1);
      return { room, closed };
    }
    player.status = room.phase === 'MATCH_OVER' ? 'SITTING_OUT' : 'LEFT';
    player.connected = false;
    player.socketId = null;
    this.notePlayerGone(room);
    const closed = humansPlaying(room).length === 0;
    if (closed) this.rooms.delete(room.code);
    return { room, closed };
  }

  /** Records a request to play again; the match starts once everyone here agrees. */
  voteRematch(roomCode: string, playerId: string): Room {
    const room = this.getRoom(roomCode);
    this.requireMember(room, playerId);
    if (room.phase !== 'MATCH_OVER') {
      throw new GameError('MATCH_NOT_OVER', 'The current match is still in progress.');
    }
    if (room.tournament !== null) {
      throw new GameError('TOURNAMENT_MATCH', 'A tournament match is played once.');
    }
    if (isBotSeat(room, playerId)) {
      throw new GameError('NOT_IN_ROOM', 'You have left this table.');
    }
    if (!room.rematchVotes.includes(playerId)) room.rematchVotes.push(playerId);
    if (rematchVoters(room).every((id) => room.rematchVotes.includes(id))) startRematch(room);
    return room;
  }

  /** Deletes tables that nobody has been connected to for a while. */
  sweepAbandoned(maxEmptyMs: number, maxEmptyTournamentMs = maxEmptyMs): Room[] {
    const abandoned = [...this.rooms.values()].filter((room) =>
      room.emptySince !== null &&
      // Other teams are waiting for the result of a tournament match.
      Date.now() - room.emptySince >= (room.tournament ? maxEmptyTournamentMs : maxEmptyMs));
    for (const room of abandoned) this.rooms.delete(room.code);
    return abandoned;
  }

  private notePlayerGone(room: Room): void {
    // The remaining players choose again, now that the table has changed.
    room.rematchVotes = [];
    if (!someoneIsHere(room)) room.emptySince ??= Date.now();
  }

  startRoom(roomCode: string, playerId: string): Room {
    const room = this.getRoom(roomCode);
    if (room.hostId !== playerId) {
      throw new GameError('HOST_ONLY', 'Only the host can start this table.');
    }
    if (room.phase !== 'WAITING_FOR_PLAYERS') {
      throw new GameError('ROOM_ALREADY_STARTED', 'This table has already started.');
    }
    if (room.players.length !== room.maxPlayers) {
      throw new GameError('ROOM_NOT_FULL', 'Wait for every seat to be filled before starting.');
    }
    if (room.players.some((player) => !player.connected)) {
      throw new GameError(
        'PLAYERS_NOT_CONNECTED',
        'Wait until every player is connected before starting the match.',
      );
    }
    room.players.sort((a, b) => a.seatIndex - b.seatIndex);
    if (room.players.some((player, index) => player.seatIndex !== index)) {
      throw new GameError('SEATS_NOT_READY', 'Every seat must be filled before starting.');
    }
    const shufflerIndex = room.players.findIndex(
      (candidate) => candidate.id === room.roundStarterId,
    );
    if (shufflerIndex < 0) {
      throw new GameError('ROOM_NOT_READY', 'The dealer is missing from this table.');
    }
    const cutter = room.players[(shufflerIndex + 1) % room.players.length]!;
    for (const player of room.players) {
      player.teamId = room.scoringMode === 'TEAM_2V2' ? player.seatIndex % 2 : null;
    }
    room.matchStartedAt = Date.now();
    prepareDeckCut(room, room.roundStarterId, cutter.id);
    return room;
  }

  chooseSeat(roomCode: string, playerId: string, seatIndex: number): Room {
    const room = this.getRoom(roomCode);
    this.requireMember(room, playerId);
    if (room.phase !== 'WAITING_FOR_PLAYERS') {
      throw new GameError('SEAT_CHANGE_CLOSED', 'Seats can only be changed before the game starts.');
    }
    if (!Number.isSafeInteger(seatIndex) || seatIndex < 0 || seatIndex >= room.maxPlayers) {
      throw new GameError('INVALID_SEAT', 'Choose an available seat at this table.');
    }
    if (room.players.some((player) => player.seatIndex === seatIndex)) {
      throw new GameError('SEAT_TAKEN', 'That seat is already taken.');
    }
    const player = room.players.find((candidate) => candidate.id === playerId)!;
    player.seatIndex = seatIndex;
    player.teamId = room.scoringMode === 'TEAM_2V2' ? seatIndex % 2 : null;
    room.players.sort((a, b) => a.seatIndex - b.seatIndex);
    return room;
  }

  /** Partners sit opposite each other, so the chosen player swaps into that seat. */
  choosePartner(roomCode: string, playerId: string, partnerId: string): Room {
    const room = this.getRoom(roomCode);
    this.requireMember(room, playerId);
    if (room.phase !== 'WAITING_FOR_PLAYERS') {
      throw new GameError('SEAT_CHANGE_CLOSED', 'Partners can only be changed before the game starts.');
    }
    if (room.scoringMode !== 'TEAM_2V2') {
      throw new GameError('TEAM_MODE_REQUIRED', 'Partners can only be chosen in Team 2v2.');
    }
    const partner = room.players.find((candidate) => candidate.id === partnerId);
    if (!partner || partnerId === playerId) {
      throw new GameError('INVALID_PARTNER', 'Choose another player at this table.');
    }
    const player = room.players.find((candidate) => candidate.id === playerId)!;
    const opposite = (player.seatIndex + 2) % 4;
    const displaced = room.players.find((candidate) => candidate.seatIndex === opposite);
    if (displaced) displaced.seatIndex = partner.seatIndex;
    partner.seatIndex = opposite;
    for (const candidate of room.players) candidate.teamId = candidate.seatIndex % 2;
    room.players.sort((a, b) => a.seatIndex - b.seatIndex);
    return room;
  }

  setScoringMode(roomCode: string, playerId: string, scoringMode: ScoringMode): Room {
    const room = this.getRoom(roomCode);
    if (room.hostId !== playerId) {
      throw new GameError('HOST_ONLY', 'Only the host can change the table mode.');
    }
    if (room.phase !== 'WAITING_FOR_PLAYERS') {
      throw new GameError('MODE_CHANGE_CLOSED', 'The table mode is locked after the game starts.');
    }
    if (scoringMode !== 'INDIVIDUAL' && scoringMode !== 'TEAM_2V2') {
      throw new GameError('INVALID_SCORING_MODE', 'Choose individual play or Team 2v2.');
    }
    if (scoringMode === 'TEAM_2V2' && room.maxPlayers !== 4) {
      throw new GameError('TEAM_MODE_REQUIRES_FOUR', 'Team 2v2 requires a four-player table.');
    }
    room.scoringMode = scoringMode;
    for (const player of room.players) {
      player.teamId = scoringMode === 'TEAM_2V2' ? player.seatIndex % 2 : null;
    }
    return room;
  }

  playCard(roomCode: string, playerId: string, cardId: string, boardId?: BoardId): Room {
    const room = this.getRoom(roomCode);
    this.requireMember(room, playerId);
    playCard(room, playerId, cardId, boardId);
    return room;
  }

  cutDeck(roomCode: string, playerId: string, cutCount: number | null): Room {
    const room = this.getRoom(roomCode);
    this.requireMember(room, playerId);
    completeDeckCut(room, playerId, cutCount);
    return room;
  }

  reassembleDeck(roomCode: string, playerId: string): Room {
    const room = this.getRoom(roomCode);
    this.requireMember(room, playerId);
    completeDeckReassembly(room, playerId);
    return room;
  }

  finishShuffle(roomCode: string, token: number): Room {
    const room = this.getRoom(roomCode);
    finishShuffle(room, token);
    return room;
  }

  finishDeckCut(roomCode: string, token: number): Room {
    const room = this.getRoom(roomCode);
    finishDeckCut(room, token);
    return room;
  }

  finishDeckReassembly(roomCode: string, token: number): Room {
    const room = this.getRoom(roomCode);
    finishDeckReassembly(room, token);
    return room;
  }

  dealNextBatch(roomCode: string, token: number): Room {
    const room = this.getRoom(roomCode);
    dealNextBatch(room, token);
    return room;
  }

  startNextRound(roomCode: string, playerId: string): Room {
    const room = this.getRoom(roomCode);
    this.requireMember(room, playerId);
    nextRound(room, playerId);
    return room;
  }

  timeoutTurn(roomCode: string, playerId: string): Room {
    const room = this.getRoom(roomCode);
    timeoutTurn(room, playerId);
    return room;
  }

  timeoutBoardTurn(roomCode: string, boardId: BoardId, playerId: string): Room {
    const room = this.getRoom(roomCode);
    timeoutBoardTurn(room, boardId, playerId);
    return room;
  }

  resolveBoardTrick(roomCode: string, boardId: BoardId, token: number): Room {
    const room = this.getRoom(roomCode);
    resolveBoardTrick(room, boardId, token);
    return room;
  }

  resolveTrick(roomCode: string, token: number): Room {
    const room = this.getRoom(roomCode);
    resolveTrick(room, token);
    return room;
  }

  roomForPlayer(roomCode: string, playerId: string): Room {
    const room = this.getRoom(roomCode);
    this.requireMember(room, playerId);
    return room;
  }

  disconnectPlayer(playerId: string, socketId: string): Room[] {
    const changed: Room[] = [];
    for (const room of this.rooms.values()) {
      const player = room.players.find(
        (candidate) => candidate.id === playerId && candidate.socketId === socketId,
      );
      if (!player) continue;
      player.connected = false;
      player.socketId = null;
      this.notePlayerGone(room);
      changed.push(room);
    }
    return changed;
  }

  private getRoom(roomCode: string): Room {
    const normalized = typeof roomCode === 'string' ? roomCode.trim().toUpperCase() : '';
    if (normalized.length !== 5) {
      throw new GameError('INVALID_ROOM_CODE', 'Enter a valid five-character room code.');
    }
    const room = this.rooms.get(normalized);
    if (!room) throw new GameError('ROOM_NOT_FOUND', 'No room matches that code.');
    return room;
  }

  private requireMember(room: Room, playerId: string): void {
    if (!room.players.some((player) => player.id === playerId)) {
      throw new GameError('NOT_IN_ROOM', 'You are not seated in this room.');
    }
  }
}
