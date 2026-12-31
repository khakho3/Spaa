import { randomInt } from 'node:crypto';

import { GameError } from '../game/rules.js';
import { timings } from '../game/timing.js';
import type { TurnTimerSeconds } from '../game/types.js';
import { checkTableSettings, makeCode } from '../rooms/room_store.js';

export const MIN_TOURNAMENT_PLAYERS = 4;
export const MAX_TOURNAMENT_PLAYERS = 16;

export type TournamentPhase = 'LOBBY' | 'PLAYING' | 'FINISHED';

export interface TournamentPlayer {
  id: string;
  name: string;
  publicName: string | null;
  socketId: string | null;
  connected: boolean;
  /** They walked out. The AI plays for them until they come back. */
  left: boolean;
}

export interface TournamentMatch {
  teamIds: [number, number];
  /** The table it is played at; null for a match that nobody had to play. */
  roomCode: string | null;
  scores: [number, number];
  winnerTeamId: number | null;
}

export interface TournamentRound {
  name: string;
  matches: TournamentMatch[];
  /** The team that goes through without playing when the number of teams is odd. */
  byeTeamId: number | null;
}

export interface Tournament {
  code: string;
  hostId: string;
  targetScore: number;
  includeAces: boolean;
  includeAceOfSpades: boolean;
  turnTimerSeconds: TurnTimerSeconds;
  phase: TournamentPhase;
  /** Partners are next to each other: the first two, the next two, and so on. */
  players: TournamentPlayer[];
  /** Fixed at the start. A team's id is its place in this list. */
  teams: Array<[string, string]>;
  rounds: TournamentRound[];
  nextRoundAt: number | null;
  championTeamId: number | null;
  emptySince: number | null;
}

export interface TournamentView {
  serverTime: number;
  code: string;
  hostId: string;
  myPlayerId: string;
  phase: TournamentPhase;
  targetScore: number;
  includeAces: boolean;
  includeAceOfSpades: boolean;
  turnTimerSeconds: TurnTimerSeconds;
  minPlayers: number;
  maxPlayers: number;
  players: Array<{ id: string; name: string; connected: boolean; left: boolean; teamId: number }>;
  rounds: Array<Omit<TournamentRound, 'matches'> & { matches: Array<Omit<TournamentMatch, 'roomCode'>> }>;
  nextRoundAt: number | null;
  championTeamId: number | null;
  /** The table this player should be sitting at now. */
  myRoomCode: string | null;
}

export interface TournamentPreview {
  code: string;
  hostName: string;
  phase: TournamentPhase;
  targetScore: number;
  includeAces: boolean;
  includeAceOfSpades: boolean;
  turnTimerSeconds: TurnTimerSeconds;
  playerCount: number;
  maxPlayers: number;
  /** True for someone who already has a place and may come back to it. */
  isMember: boolean;
}

interface JoiningPlayer {
  playerId: string;
  playerName: string;
  publicName?: string | null;
  socketId: string;
}

/** Knockout tournaments of Team 2v2 matches. Each match is an ordinary table. */
export class TournamentStore {
  private readonly tournaments = new Map<string, Tournament>();

  /** `codeInUse` keeps these codes apart from table codes, because players type both in one place. */
  constructor(private readonly codeInUse: (code: string) => boolean) {}

  has(code: string): boolean {
    return this.tournaments.has(code);
  }

  isOpen(tournament: Tournament): boolean {
    return this.tournaments.get(tournament.code) === tournament;
  }

  create(input: JoiningPlayer & {
    targetScore: number;
    includeAces?: boolean;
    includeAceOfSpades?: boolean;
    turnTimerSeconds?: TurnTimerSeconds;
  }): Tournament {
    const turnTimerSeconds = input.turnTimerSeconds ?? 12;
    checkTableSettings({ targetScore: input.targetScore, turnTimerSeconds });
    let code = makeCode();
    while (this.has(code) || this.codeInUse(code)) code = makeCode();
    const includeAces = input.includeAces !== false;
    const tournament: Tournament = {
      code,
      hostId: input.playerId,
      targetScore: input.targetScore,
      includeAces,
      includeAceOfSpades: includeAces && input.includeAceOfSpades === true,
      turnTimerSeconds,
      phase: 'LOBBY',
      players: [newPlayer(input)],
      teams: [],
      rounds: [],
      nextRoundAt: null,
      championTeamId: null,
      emptySince: null,
    };
    this.tournaments.set(code, tournament);
    return tournament;
  }

  /** Takes a new place, or comes back to one. */
  join(input: JoiningPlayer & { code: string }): Tournament {
    const tournament = this.get(input.code);
    const player = tournament.players.find(({ id }) => id === input.playerId);
    if (player) {
      Object.assign(player, newPlayer(input), { publicName: input.publicName ?? player.publicName });
    } else {
      if (tournament.phase !== 'LOBBY') {
        throw new GameError('TOURNAMENT_STARTED', 'This tournament has already started.');
      }
      if (tournament.players.length >= MAX_TOURNAMENT_PLAYERS) {
        throw new GameError('TOURNAMENT_FULL', 'This tournament is already full.');
      }
      tournament.players.push(newPlayer(input));
    }
    tournament.emptySince = null;
    return tournament;
  }

  preview(code: string, playerId: string): TournamentPreview {
    const tournament = this.get(code);
    return {
      code: tournament.code,
      hostName: tournament.players.find(({ id }) => id === tournament.hostId)?.name ?? 'Host',
      phase: tournament.phase,
      targetScore: tournament.targetScore,
      includeAces: tournament.includeAces,
      includeAceOfSpades: tournament.includeAceOfSpades,
      turnTimerSeconds: tournament.turnTimerSeconds,
      playerCount: tournament.players.length,
      maxPlayers: MAX_TOURNAMENT_PLAYERS,
      isMember: tournament.players.some(({ id }) => id === playerId),
    };
  }

  /** Swaps the chosen player into the place beside the one who chose. */
  choosePartner(code: string, playerId: string, partnerId: string): Tournament {
    const tournament = this.get(code);
    const { players } = tournament;
    this.requireLobby(tournament);
    const mine = this.placeOf(tournament, playerId);
    const theirs = players.findIndex(({ id }) => id === partnerId);
    if (theirs < 0 || theirs === mine) {
      throw new GameError('INVALID_PARTNER', 'Choose another player in this tournament.');
    }
    const beside = mine ^ 1;
    // Someone without a partner is last in the list, and moves to the chosen player instead.
    if (beside < players.length) swap(players, beside, theirs);
    else swap(players, mine, theirs ^ 1);
    return tournament;
  }

  start(code: string, playerId: string): Tournament {
    const tournament = this.get(code);
    const { players } = tournament;
    if (tournament.hostId !== playerId) {
      throw new GameError('HOST_ONLY', 'Only the host can start this tournament.');
    }
    this.requireLobby(tournament);
    if (players.length < MIN_TOURNAMENT_PLAYERS) {
      throw new GameError('NOT_ENOUGH_PLAYERS', `A tournament needs at least ${MIN_TOURNAMENT_PLAYERS} players.`);
    }
    if (players.length % 2 !== 0) {
      throw new GameError('ODD_PLAYERS', 'Everyone needs a partner. One more player has to join, or one has to leave.');
    }
    if (players.some(({ connected }) => !connected)) {
      throw new GameError('PLAYERS_NOT_CONNECTED', 'Wait until every player is connected before starting.');
    }
    tournament.teams = Array.from({ length: players.length / 2 }, (_, team) =>
      [players[team * 2]!.id, players[team * 2 + 1]!.id]);
    tournament.phase = 'PLAYING';
    this.openRound(tournament, shuffled(tournament.teams.map((_, team) => team)));
    return tournament;
  }

  /** Draws the next round once its pause is over. */
  startNextRound(tournament: Tournament): void {
    const last = tournament.rounds.at(-1);
    if (!last || tournament.nextRoundAt === null) return;
    tournament.nextRoundAt = null;
    // The team that rested goes first, so it plays now.
    this.openRound(tournament, [
      ...(last.byeTeamId === null ? [] : [last.byeTeamId]),
      ...last.matches.map(({ winnerTeamId }) => winnerTeamId!),
    ]);
  }

  /** Matches that still need a table. */
  matchesToSeat(tournament: Tournament): TournamentMatch[] {
    return (tournament.rounds.at(-1)?.matches ?? [])
      .filter(({ roomCode, winnerTeamId }) => roomCode === null && winnerTeamId === null);
  }

  /** The four people of a match in seat order: partners sit opposite each other. */
  seatsFor(tournament: Tournament, { teamIds: [a, b] }: TournamentMatch): TournamentPlayer[] {
    const [first, second] = [tournament.teams[a]!, tournament.teams[b]!];
    return [first[0], second[0], first[1], second[1]]
      .map((id) => tournament.players.find((player) => player.id === id)!);
  }

  /** Notes the score of a match. Returns false if nothing has changed. */
  updateScore(tournament: Tournament, roomCode: string, scores: [number, number], winner: 0 | 1 | null): boolean {
    const match = tournament.rounds.at(-1)?.matches.find((candidate) => candidate.roomCode === roomCode);
    if (!match || match.winnerTeamId !== null) return false;
    if (winner === null && scores.every((score, side) => score === match.scores[side])) return false;
    match.scores = [...scores];
    if (winner !== null) {
      match.winnerTeamId = match.teamIds[winner];
      this.finishRound(tournament);
    }
    return true;
  }

  /** Gives up a place: for good in the lobby, or until they return once play has begun. */
  leave(code: string, playerId: string): { tournament: Tournament; closed: boolean } {
    const tournament = this.get(code);
    const { players } = tournament;
    const place = this.placeOf(tournament, playerId);
    if (tournament.phase === 'LOBBY') {
      if (playerId === tournament.hostId) {
        this.tournaments.delete(tournament.code);
        return { tournament, closed: true };
      }
      // The last player fills the gap, so the other pairs stay as they are.
      const last = players.pop()!;
      if (place < players.length) players[place] = last;
    } else {
      Object.assign(players[place]!, { left: true, connected: false, socketId: null });
    }
    this.noteEmpty(tournament);
    return { tournament, closed: false };
  }

  /** Tournaments, other than this one, in which a player still has something to play for. */
  othersWith(playerId: string, exceptCode: string | null): Tournament[] {
    return [...this.tournaments.values()].filter((tournament) =>
      tournament.code !== exceptCode &&
      tournament.phase !== 'FINISHED' &&
      tournament.players.some(({ id, left }) => id === playerId && !left));
  }

  sharedBy(playerId: string, otherId: string): boolean {
    return [...this.tournaments.values()].some(({ players }) =>
      [playerId, otherId].every((wanted) => players.some(({ id }) => id === wanted)));
  }

  disconnect(playerId: string, socketId: string): Tournament[] {
    const changed: Tournament[] = [];
    for (const tournament of this.tournaments.values()) {
      const player = tournament.players.find((candidate) =>
        candidate.id === playerId && candidate.socketId === socketId);
      if (!player) continue;
      player.connected = false;
      player.socketId = null;
      this.noteEmpty(tournament);
      changed.push(tournament);
    }
    return changed;
  }

  /** Deletes tournaments that nobody has been connected to for a while. */
  sweepAbandoned(maxEmptyMs: number): Tournament[] {
    const abandoned = [...this.tournaments.values()].filter(
      ({ emptySince }) => emptySince !== null && Date.now() - emptySince >= maxEmptyMs,
    );
    for (const { code } of abandoned) this.tournaments.delete(code);
    return abandoned;
  }

  find(code: string): Tournament | undefined {
    return this.tournaments.get(code);
  }

  private openRound(tournament: Tournament, teamIds: number[]): void {
    const order = [...teamIds];
    let byeTeamId: number | null = null;
    if (order.length % 2 !== 0) {
      const rests = (team: number) => tournament.rounds.filter((round) => round.byeTeamId === team).length;
      const fewest = Math.min(...order.map(rests));
      byeTeamId = [...order].reverse().find((team) => rests(team) === fewest)!;
      order.splice(order.indexOf(byeTeamId), 1);
    }
    const gone = (team: number) => tournament.teams[team]!.every((id) =>
      tournament.players.find((player) => player.id === id)!.left);
    tournament.rounds.push({
      name: roundName(teamIds.length, tournament.rounds.length + 1),
      byeTeamId,
      matches: Array.from({ length: order.length / 2 }, (_, index) => {
        const pair: [number, number] = [order[index * 2]!, order[index * 2 + 1]!];
        // A team that has gone home loses without a match.
        const winnerTeamId = gone(pair[1]) ? pair[0] : gone(pair[0]) ? pair[1] : null;
        return { teamIds: pair, roomCode: null, scores: [0, 0], winnerTeamId };
      }),
    });
    this.finishRound(tournament);
  }

  private finishRound(tournament: Tournament): void {
    const round = tournament.rounds.at(-1)!;
    if (round.matches.some(({ winnerTeamId }) => winnerTeamId === null)) return;
    if (round.matches.length === 1 && round.byeTeamId === null) {
      tournament.phase = 'FINISHED';
      tournament.championTeamId = round.matches[0]!.winnerTeamId;
      return;
    }
    tournament.nextRoundAt = Date.now() + timings.tournamentBreak;
  }

  private noteEmpty(tournament: Tournament): void {
    if (!tournament.players.some(({ connected }) => connected)) tournament.emptySince ??= Date.now();
  }

  private requireLobby(tournament: Tournament): void {
    if (tournament.phase !== 'LOBBY') {
      throw new GameError('TOURNAMENT_STARTED', 'This tournament has already started.');
    }
  }

  private placeOf(tournament: Tournament, playerId: string): number {
    const place = tournament.players.findIndex(({ id }) => id === playerId);
    if (place < 0) throw new GameError('NOT_IN_TOURNAMENT', 'You are not in this tournament.');
    return place;
  }

  private get(code: unknown): Tournament {
    const tournament = this.tournaments.get(typeof code === 'string' ? code.trim().toUpperCase() : '');
    if (!tournament) throw new GameError('TOURNAMENT_NOT_FOUND', 'No tournament matches that code.');
    return tournament;
  }
}

export function tournamentView(tournament: Tournament, playerId: string): TournamentView {
  const teamOf = (id: string, place: number) => tournament.phase === 'LOBBY'
    ? Math.floor(place / 2)
    : tournament.teams.findIndex((team) => team.includes(id));
  const players = tournament.players.map(({ id, name, connected, left }, place) =>
    ({ id, name, connected, left, teamId: teamOf(id, place) }));
  const me = players.find(({ id }) => id === playerId);
  const current = tournament.rounds.at(-1)?.matches.find(({ teamIds, winnerTeamId }) =>
    winnerTeamId === null && me !== undefined && !me.left && teamIds.includes(me.teamId));
  return {
    serverTime: Date.now(),
    code: tournament.code,
    hostId: tournament.hostId,
    myPlayerId: playerId,
    phase: tournament.phase,
    targetScore: tournament.targetScore,
    includeAces: tournament.includeAces,
    includeAceOfSpades: tournament.includeAceOfSpades,
    turnTimerSeconds: tournament.turnTimerSeconds,
    minPlayers: MIN_TOURNAMENT_PLAYERS,
    maxPlayers: MAX_TOURNAMENT_PLAYERS,
    players,
    rounds: tournament.rounds.map(({ name, byeTeamId, matches }) => ({
      name,
      byeTeamId,
      matches: matches.map(({ teamIds, scores, winnerTeamId }) => ({ teamIds, scores, winnerTeamId })),
    })),
    nextRoundAt: tournament.nextRoundAt,
    championTeamId: tournament.championTeamId,
    myRoomCode: current?.roomCode ?? null,
  };
}

function newPlayer(input: JoiningPlayer): TournamentPlayer {
  return {
    id: input.playerId,
    name: input.playerName,
    publicName: input.publicName ?? null,
    socketId: input.socketId,
    connected: true,
    left: false,
  };
}

function roundName(teams: number, number: number): string {
  if (teams === 2) return 'Final';
  if (teams <= 4) return teams === 3 ? 'Semi-final' : 'Semi-finals';
  if (teams <= 8) return 'Quarter-finals';
  return `Round ${number}`;
}

function swap<T>(list: T[], a: number, b: number): void {
  [list[a], list[b]] = [list[b]!, list[a]!];
}

function shuffled<T>(list: T[]): T[] {
  const result = [...list];
  for (let index = result.length - 1; index > 0; index -= 1) swap(result, index, randomInt(index + 1));
  return result;
}
