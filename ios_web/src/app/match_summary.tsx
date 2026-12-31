'use client';

import { useEffect, useRef, type CSSProperties } from 'react';
import { burst, burstFrom } from '@/effects/effects_layer';
import { playSound } from '@/effects/sound';
import { useCountdown } from '@/game/hooks';
import { canDealNextRound, nameOf, trickHeadline } from '@/game/table';
import type { Friends, MatchProgress, MatchReport, Room, Trick } from '@/game/types';
import { AddTablemates, type FriendAction } from './friends_pieces';
import { AchievementRow, RankMeter } from './progress_pieces';
import { CardFace, type Act } from './table_pieces';

const teamName = (team: number | null | undefined) => `Team ${team === 1 ? 'B' : 'A'}`;

/** The end of a round, and of the match: who scored, how, and what comes next. */
export function Summary({ room, progress, friends, busy, act, onFriend, onLeave, onReview }: {
  room: Room;
  progress: MatchProgress | null;
  friends: Friends | null;
  busy: boolean;
  act: Act;
  onFriend: FriendAction;
  onLeave: () => void;
  onReview: (tricks: Trick[]) => void;
}) {
  const matchOver = room.phase === 'MATCH_OVER';
  const teamGame = room.scoringMode === 'TEAM_2V2';
  const me = room.players.find((player) => player.id === room.myPlayerId);
  const iWon = matchOver && (teamGame
    ? me?.teamId === room.matchWinnerTeam
    : room.matchWinnerId === room.myPlayerId);
  useCelebration(matchOver, iWon);

  const rounds = teamGame
    ? Object.values(room.boards ?? {}).map((board) => ({
        id: board.boardId, name: `Table ${board.boardId.slice(-1)}`, tricks: board.roundTricks,
      }))
    : [{ id: 'table', name: null, tricks: room.trickResults }];
  const title = !matchOver
    ? 'Round over'
    : iWon
      ? teamGame ? 'Your team wins the match!' : 'You win the match!'
      : `${teamGame ? teamName(room.matchWinnerTeam) : nameOf(room, room.matchWinnerId)} wins the match`;
  return <section className={`summary ${matchOver ? 'final' : ''}`}>
    <h1>{title}</h1>
    {room.suddenDeath && !matchOver && <p className="match-alert">Tied at the target. The next round decides it.</p>}
    <div className="round-results">
      {rounds.map((round) => <RoundResult key={round.id} name={round.name} tricks={round.tricks} me={room.myPlayerId} onReview={onReview} />)}
    </div>
    <Standings room={room} />
    {matchOver && progress && <Rewards progress={progress} />}
    {matchOver && room.matchReport && <Report report={room.matchReport} me={room.myPlayerId} />}
    {matchOver && <AddTablemates people={room.players} myId={room.myPlayerId} friends={friends} busy={busy} act={onFriend} />}
    {matchOver
      ? <AfterMatch room={room} busy={busy} act={act} onLeave={onLeave} />
      : <NextRound room={room} busy={busy} act={act} />}
  </section>;
}

function useCelebration(matchOver: boolean, iWon: boolean): void {
  useEffect(() => {
    if (!matchOver) return;
    playSound(iWon ? 'match' : 'lost');
    if (!iWon) return;
    const throwConfetti = () => {
      for (const share of [0.12, 0.5, 0.88]) {
        burst('confetti', window.innerWidth * share, window.innerHeight * 0.92);
      }
    };
    const timers = [0, 800].map((delay) => window.setTimeout(throwConfetti, delay));
    return () => timers.forEach((timer) => window.clearTimeout(timer));
  }, [matchOver, iWon]);
}

/** The card that scored, and where every point came from. */
function RoundResult({ name, tricks, me, onReview }: {
  name: string | null;
  tricks: Trick[];
  me: string;
  onReview: (tricks: Trick[]) => void;
}) {
  const last = tricks.at(-1);
  const card = last?.winningCard ?? last?.plays.find((play) => play.playerId === last.winnerId)?.card;
  if (!last || !card) return null;
  const chain = last.chainBonus ?? 0;
  return <article className="round-result">
    {name && <small>{name}</small>}
    <CardFace card={card} />
    <div>
      <b>{trickHeadline(last, me).title}</b>
      <span>Last trick +{last.points - chain}{chain > 0 && ` · chain from trick 4 +${chain}`}</span>
      <button className="text-button" onClick={() => onReview(tricks)}>Played cards</button>
    </div>
    <strong>+{last.points}</strong>
  </article>;
}

function Standings({ room }: { room: Room }) {
  const sides = room.scoringMode === 'TEAM_2V2'
    ? [0, 1].map((team) => ({
        id: String(team),
        name: teamName(team),
        mine: room.players.some((player) => player.id === room.myPlayerId && player.teamId === team),
        score: room.teamScores[team] ?? 0,
        gained: room.roundTeamPoints[team] ?? 0,
      }))
    : room.players.map((player) => ({
        id: player.id,
        name: player.id === room.myPlayerId ? 'You' : player.name,
        mine: player.id === room.myPlayerId,
        score: player.score,
        gained: player.id === room.roundWinnerId ? room.lastRoundPoints ?? 0 : 0,
      }));
  const width = (score: number) => `${Math.min(100, Math.max(0, (score / room.targetScore) * 100))}%`;
  return <ol className="standings" aria-label={`First to ${room.targetScore}`}>
    {sides.sort((a, b) => b.score - a.score).map((side) => <li key={side.id} className={side.mine ? 'mine' : ''}>
      <b>{side.name}</b>
      <span className="meter"><i style={{ '--from': width(side.score - side.gained), width: width(side.score) } as CSSProperties} /></span>
      <strong>{side.score}{side.gained > 0 && <em>+{side.gained}</em>}</strong>
    </li>)}
  </ol>;
}

function NextRound({ room, busy, act }: { room: Room; busy: boolean; act: Act }) {
  const autoIn = useCountdown(room.actionEndsAt);
  const dealer = room.players.find((player) => player.id === room.roundWinnerId);
  return <>
    {canDealNextRound(room)
      ? <button className="primary" disabled={busy} onClick={() => void act('start_next_round')}>Shuffle and deal next round</button>
      : <p className="muted">{dealer?.name ?? 'The winner'} won the round and deals next.</p>}
    {autoIn !== null && <p className="auto-note">Next round starts by itself in {autoIn}s</p>}
  </>;
}

function AfterMatch({ room, busy, act, onLeave }: { room: Room; busy: boolean; act: Act; onLeave: () => void }) {
  const { rematch } = room;
  const voted = rematch?.votes.includes(room.myPlayerId) ?? false;
  return <div className="after-match">
    {rematch && <button className="primary" disabled={busy || voted} onClick={() => void act('rematch')}>
      {voted ? 'Waiting for the others…' : 'Play again'}
    </button>}
    {rematch && rematch.needed.length > 1 && <p className="auto-note">{rematch.votes.length} of {rematch.needed.length} want a rematch</p>}
    <button className={rematch ? 'secondary' : 'primary'} onClick={onLeave}>{room.tournament ? 'Back to the tournament' : 'Back to lobby'}</button>
  </div>;
}

/** What the match was worth to this player beyond the score. */
function Rewards({ progress }: { progress: MatchProgress }) {
  const panel = useRef<HTMLElement>(null);
  const { profile, xpEarned, rankUp, newAchievements } = progress;
  useEffect(() => {
    if (panel.current && (rankUp || newAchievements.length > 0)) burstFrom('trickWon', panel.current);
  }, [rankUp, newAchievements.length]);
  return <section className="rewards" ref={panel}>
    <header><b>{rankUp ? `New rank: ${rankUp}` : profile.rank}</b><strong>{xpEarned > 0 ? `+${xpEarned} XP` : 'No XP this time'}</strong></header>
    <RankMeter profile={profile} />
    {profile.streak > 1 && <p>{profile.streak} wins in a row</p>}
    {newAchievements.map((achievement) => <AchievementRow key={achievement.id} achievement={achievement} />)}
  </section>;
}

function Report({ report, me }: { report: MatchReport; me: string }) {
  const minutes = Math.max(1, Math.round(report.durationSeconds / 60));
  return <table className="report">
    <caption>{report.rounds} {report.rounds === 1 ? 'round' : 'rounds'} in {minutes} min</caption>
    <thead><tr><th scope="col">Player</th><th scope="col">Rounds</th><th scope="col">Dry 6</th><th scope="col">Dry 7</th><th scope="col">Chains</th><th scope="col">Best</th></tr></thead>
    <tbody>{report.players.map((player) => <tr key={player.playerId} className={player.playerId === me ? 'mine' : ''}>
      <th scope="row">{player.playerId === me ? 'You' : player.name}</th>
      <td>{player.roundsWon}</td><td>{player.dry6}</td><td>{player.dry7}</td><td>{player.chains}</td><td>{player.bestRound}</td>
    </tr>)}</tbody>
  </table>;
}
