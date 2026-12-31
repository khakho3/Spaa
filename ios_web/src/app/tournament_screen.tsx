'use client';

import { useEffect, useState } from 'react';
import { burst } from '@/effects/effects_layer';
import { playSound } from '@/effects/sound';
import { useCountdown } from '@/game/hooks';
import { acesOf } from '@/game/table';
import { myTeam, standing, startProblem, teamLabel } from '@/game/tournament';
import type { Friends, Tournament, TournamentRound } from '@/game/types';
import { AddTablemates, type FriendAction } from './friends_pieces';

export function TournamentScreen({ tournament, friends, busy, connected, notice, onBack, onInvite, onPartner, onStart, onTable, onFriend }: {
  tournament: Tournament;
  friends: Friends | null;
  busy: boolean;
  connected: boolean;
  notice: string;
  onBack: () => void;
  onInvite: () => void;
  onPartner: (playerId: string) => void;
  onStart: () => void;
  onTable: () => void;
  onFriend: FriendAction;
}) {
  const [copied, setCopied] = useState(false);
  const lobby = tournament.phase === 'LOBBY';
  const copyCode = () => navigator.clipboard?.writeText(tournament.code).then(() => setCopied(true), () => undefined);
  return <main className="spa-lobby-page tournament-page">
    <header className="spa-screen-header"><button className="spa-back" aria-label="Back" onClick={onBack}>‹</button><b>2v2 Tournament</b><span /></header>
    <div className="spa-flow-scroll">
      {lobby
        ? <section className="spa-room-code-card"><label>TOURNAMENT CODE</label><strong>{tournament.code.split('').join(' ')}</strong><div className="spa-share"><button onClick={() => void copyCode()}>{copied ? 'Copied' : 'Copy code'}</button><button onClick={onInvite}>Invite friends</button></div><small>{acesOf(tournament).cards} Cards ({acesOf(tournament).title}) · Knockout · {tournament.targetScore} Pts a match</small></section>
        : <Progress tournament={tournament} onTable={onTable} />}
      {lobby ? <Teams tournament={tournament} busy={busy} onPartner={onPartner} /> : <Bracket tournament={tournament} />}
      <AddTablemates people={tournament.players} myId={tournament.myPlayerId} friends={friends} busy={busy} act={onFriend} />
    </div>
    <footer className="spa-lobby-footer">{lobby
      ? <StartButton tournament={tournament} busy={busy || !connected} onStart={onStart} />
      : tournament.phase === 'FINISHED' && <button className="spa-sticky-button" onClick={onBack}>Back to lobby</button>}</footer>
    {(notice || !connected) && <p className="spa-notice">{notice || 'Connection lost. Reconnecting…'}</p>}
  </main>;
}

function Teams({ tournament, busy, onPartner }: { tournament: Tournament; busy: boolean; onPartner: (id: string) => void }) {
  const { players, myPlayerId, hostId } = tournament;
  const teams = Array.from({ length: Math.ceil(players.length / 2) }, (_, team) => team);
  const mine = myTeam(tournament);
  return <section className="tournament-teams">
    <h2>{players.length} of {tournament.maxPlayers} players</h2>
    <p>Tap a player to choose them as your partner.</p>
    <ol>{teams.map((team) => {
      const pair = players.filter(({ teamId }) => teamId === team);
      return <li key={team} className={team === mine ? 'mine' : ''}><small>Team {team + 1}</small><div>
        {pair.map((player) => {
          const me = player.id === myPlayerId;
          const canPair = !me && team !== mine;
          const state = !player.connected ? 'Disconnected' : player.id === hostId ? 'Host' : me ? 'You' : team === mine ? 'Your partner' : 'Tap to pair';
          return <button key={player.id} disabled={busy || !canPair} onClick={() => onPartner(player.id)}><b>{me ? 'You' : player.name}</b><small>{state}</small></button>;
        })}
        {pair.length === 1 && <span className="open-place"><b>Open place</b><small>Needs a partner</small></span>}
      </div></li>;
    })}</ol>
  </section>;
}

function StartButton({ tournament, busy, onStart }: { tournament: Tournament; busy: boolean; onStart: () => void }) {
  const problem = startProblem(tournament);
  const isHost = tournament.hostId === tournament.myPlayerId;
  return <>
    {isHost && <button className="spa-sticky-button" disabled={busy || problem !== null} onClick={onStart}>Start Tournament  →</button>}
    <p>{problem ?? (isHost ? 'The first matches are drawn at random.' : 'Waiting for the host to start')}</p>
  </>;
}

/** What this player should know or do now. */
function Progress({ tournament, onTable }: { tournament: Tournament; onTable: () => void }) {
  const state = standing(tournament);
  const seconds = useCountdown(tournament.nextRoundAt);
  const champions = tournament.championTeamId === null ? null : teamLabel(tournament, tournament.championTeamId);
  useEffect(() => {
    if (state !== 'CHAMPION') return;
    playSound('match');
    for (const share of [0.15, 0.5, 0.85]) burst('confetti', window.innerWidth * share, window.innerHeight * 0.9);
  }, [state]);
  const round = tournament.rounds.at(-1);
  const [title, detail] = champions !== null
    ? [state === 'CHAMPION' ? 'You are the champions!' : `${champions} win the tournament`, `${tournament.players.length} players, one winning pair`]
    : state === 'PLAYING'
      ? ['Your match is on', 'Your table is waiting for you.']
      : state === 'OUT'
        ? ['You are out', 'Follow the rest of the tournament here.']
        : seconds !== null
          ? ['You are through!', 'Your next match opens by itself.']
          : round?.byeTeamId === myTeam(tournament)
            ? ['You rest this round', 'The number of teams is odd, so you go straight to the next one.']
            : ['You are through!', 'Waiting for the other matches to finish.'];
  return <section className={`tournament-progress ${state === 'CHAMPION' ? 'champion' : ''}`}>
    <h2>{champions !== null && '🏆 '}{title}</h2><p>{detail}</p>
    {state === 'PLAYING' && <button className="spa-sticky-button" onClick={onTable}>Go to your table  →</button>}
    {seconds !== null && <p className="auto-note">Next round in {seconds}s</p>}
  </section>;
}

function Bracket({ tournament }: { tournament: Tournament }) {
  return <div className="bracket">{[...tournament.rounds].reverse().map((round) =>
    <RoundCard key={`${round.name}-${round.matches[0]?.teamIds.join()}`} tournament={tournament} round={round} />)}</div>;
}

function RoundCard({ tournament, round }: { tournament: Tournament; round: TournamentRound }) {
  const mine = myTeam(tournament);
  return <section><h3 className="spa-section-title">{round.name.toUpperCase()}</h3>
    {round.matches.map((match) => <div className={`bracket-match ${match.teamIds.includes(mine) ? 'mine' : ''}`} key={match.teamIds.join()}>
      {match.teamIds.map((team, side) => <p key={team} className={match.winnerTeamId === null ? '' : match.winnerTeamId === team ? 'won' : 'lost'}>
        <span>{teamLabel(tournament, team)}</span><strong>{match.scores[side]}</strong>
      </p>)}
    </div>)}
    {round.byeTeamId !== null && <p className="bracket-bye"><b>{teamLabel(tournament, round.byeTeamId)}</b> rest this round</p>}
  </section>;
}
