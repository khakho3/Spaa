import type { Tournament, TournamentMatch } from './types';

export type TournamentStanding = 'PLAYING' | 'WAITING' | 'OUT' | 'CHAMPION' | 'LOBBY';

export const myTeam = (tournament: Tournament) =>
  tournament.players.find(({ id }) => id === tournament.myPlayerId)?.teamId ?? -1;

/** "You & Kofi". The viewer always comes first. */
export function teamLabel(tournament: Tournament, teamId: number): string {
  return tournament.players
    .filter((player) => player.teamId === teamId)
    .sort((a, b) => Number(b.id === tournament.myPlayerId) - Number(a.id === tournament.myPlayerId))
    .map((player) => (player.id === tournament.myPlayerId ? 'You' : player.name))
    .join(' & ');
}

const lost = (match: TournamentMatch, teamId: number) =>
  match.winnerTeamId !== null && match.winnerTeamId !== teamId && match.teamIds.includes(teamId);

export function standing(tournament: Tournament): TournamentStanding {
  if (tournament.phase === 'LOBBY') return 'LOBBY';
  const team = myTeam(tournament);
  if (tournament.championTeamId === team) return 'CHAMPION';
  if (tournament.rounds.some((round) => round.matches.some((match) => lost(match, team)))) return 'OUT';
  return tournament.myRoomCode ? 'PLAYING' : 'WAITING';
}

/** Why the host cannot start yet, or null when everything is ready. */
export function startProblem(tournament: Tournament): string | null {
  const { players, minPlayers } = tournament;
  if (players.length < minPlayers) {
    const missing = minPlayers - players.length;
    return `${missing} more ${missing === 1 ? 'player' : 'players'} needed`;
  }
  if (players.length % 2 !== 0) return 'One player still needs a partner';
  return players.some(({ connected }) => !connected) ? 'Waiting for someone to reconnect' : null;
}
