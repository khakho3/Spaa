'use client';

import { useEffect, useRef, useState, type KeyboardEvent, type PointerEvent, type ReactNode } from 'react';
import { ACE_RULES, acesOf, type AceRule } from '@/game/table';
import type { Friends, Leaderboard, LeaderboardScope, PlayerProfile, TournamentPreview } from '@/game/types';
import { AppearanceButton, AppearanceChoice } from './appearance_controls';
import { AddTablemates, type FriendAction } from './friends_pieces';
import { AchievementRow, nextGoal, RankMeter } from './progress_pieces';
import { SoundButton } from './sound_button';

export type SpaPreview = {
  roomCode: string;
  hostName: string;
  targetScore: number;
  gameMode: string;
  scoringMode: string;
  maxPlayers: number;
  includeAceOfSpades: boolean;
  includeAces?: boolean;
  turnTimerSeconds: number;
  phase: string;
  players: Array<{ id: string; name: string; connected: boolean; seatIndex: number }>;
};

export type SpaLobby = {
  roomCode: string;
  hostId: string;
  myPlayerId: string;
  phase: string;
  scoringMode: string;
  maxPlayers: number;
  targetScore: number;
  includeAceOfSpades?: boolean;
  includeAces?: boolean;
  turnTimerSeconds?: number;
  players: Array<{ id: string; name: string; connected: boolean; seatIndex: number; teamId: number | null }>;
};

type LoadLeaderboard = (scope: LeaderboardScope) => Promise<Leaderboard>;

export function SpaHome({
  name,
  profile,
  loadLeaderboard,
  notice,
  tab,
  onTab,
  onOpen,
  connected,
  requests,
}: {
  name: string;
  profile: PlayerProfile | null;
  loadLeaderboard: LoadLeaderboard;
  notice: string;
  tab: 'home' | 'leaderboard' | 'rules';
  onTab: (tab: 'home' | 'leaderboard' | 'rules') => void;
  onOpen: (screen: 'quick' | 'create' | 'join' | 'profile' | 'friends') => void;
  connected: boolean;
  /** Friend requests waiting for an answer. */
  requests: number;
}) {
  return <main className="spa-home-shell">
    <header className="spa-player-header">
      <button className="spa-player-trigger" onClick={() => onOpen('profile')}>
        <span className="spa-avatar">{name.slice(0, 1).toUpperCase()}</span>
        <span className="spa-player-copy"><b>{name}{profile && <em>🏆 {profile.matchesWon} {profile.matchesWon === 1 ? 'Win' : 'Wins'}</em>}</b><small>{profile ? profile.rank : 'Spa player'}</small></span>
      </button>
      <div className="spa-header-actions"><button className="friends-button" aria-label={requests > 0 ? `Friends, ${requests} new` : 'Friends'} onClick={() => onOpen('friends')}><svg viewBox="0 0 24 24" aria-hidden="true"><circle cx="9" cy="8" r="3.5" /><path d="M2.5 19.5c.6-4 3-6 6.500-6s5.900 2 6.500 6M16 5a3.300 3.300 0 0 1 0 6.200M18 14c2 .8 3.200 2.700 3.500 5.500" /></svg>{requests > 0 && <em>{requests}</em>}</button><AppearanceButton /><SoundButton /><button aria-label="How to play" onClick={() => onTab('rules')}>?</button></div>
    </header>
    {tab === 'home' ? <div className="spa-home-content">
      <section className="spa-home-art" aria-label="Spa playing cards"><h1>SPA</h1><p>GHANA MULTIPLAYER CARDS</p><div className="spa-card-fan"><div className="spa-fan-card fan-left"><b>6</b><span>♠</span></div><div className="spa-fan-card fan-back">♣</div><div className="spa-fan-card fan-right"><b>A</b><span>♠</span></div><div className="spa-fan-card fan-front"><b>7</b><span>♥</span></div></div></section>
      {profile && <GoalCard profile={profile} onOpen={() => onOpen('profile')} />}
      <button className="spa-quick-home" onClick={() => onOpen('quick')}><span className="spa-quick-copy"><b>Quick Match</b><small>Play the AI right away</small></span><span className="spa-bolt">ϟ</span><strong>Play Now <i>→</i></strong></button>
      <div className="spa-home-actions"><button className="spa-home-action" onClick={() => onOpen('create')}><span className="spa-action-icon">☷</span><span className="spa-action-arrow">›</span><b>Create Table</b><small>Set rules, choose players<br />&amp; invite friends</small><strong>Create</strong></button><button className="spa-home-action" onClick={() => onOpen('join')}><span className="spa-action-icon">⚿</span><span className="spa-action-arrow">›</span><b>Join Table</b><small>Enter a room code</small><strong>Join</strong></button></div>
      <p className="spa-connection"><i className={connected ? 'online' : ''} />{connected ? 'Game server connected' : 'Connecting to game server...'}</p>
    </div> : tab === 'leaderboard' ? <LeaderboardTab connected={connected} load={loadLeaderboard} /> : <RulesTab />}
    <nav className="spa-bottom-nav" aria-label="Main navigation">{([['home', '⌂', 'Lobby'], ['leaderboard', '♛', 'Leaderboard'], ['rules', '♧', 'How to Play']] as const).map(([id, icon, label]) => <button key={id} className={tab === id ? 'active' : ''} onClick={() => onTab(id)}><span>{icon}</span>{label}</button>)}</nav>
    {notice && <p className="spa-notice home-notice">{notice}</p>}
  </main>;
}

/** Rank, and the one thing worth trying next. */
function GoalCard({ profile, onOpen }: { profile: PlayerProfile; onOpen: () => void }) {
  const goal = nextGoal(profile);
  return <button className="spa-goal" onClick={onOpen}>
    <span><b>{profile.rank}</b>{profile.streak > 1 && <em>{profile.streak} wins in a row</em>}</span>
    <RankMeter profile={profile} />
    {goal && <small><b>Next goal:</b> {goal.description}{goal.goal > 1 && ` (${goal.progress}/${goal.goal})`}</small>}
  </button>;
}

function LeaderboardTab({ connected, load }: { connected: boolean; load: LoadLeaderboard }) {
  const [scope, setScope] = useState<LeaderboardScope>('WEEK');
  const [board, setBoard] = useState<Leaderboard | null>(null);
  const [failed, setFailed] = useState(false);
  useEffect(() => {
    if (!connected) return;
    let current = true;
    setFailed(false);
    load(scope).then(
      (next) => { if (current) setBoard(next); },
      () => { if (current) { setBoard(null); setFailed(true); } },
    );
    return () => { current = false; };
  }, [connected, load, scope]);

  const shown = board?.scope === scope ? board : null;
  const meBelow = shown?.me && !shown.entries.some((entry) => entry.isMe) ? shown.me : null;
  return <section className="spa-tab-content">
    <span className="spa-eyebrow">SPA PLAYERS</span><h1>Leaderboard</h1>
    <p>Ranked by XP. Beating people earns the most.</p>
    <div className="spa-segment board-scope">{([['WEEK', 'This week'], ['ALL_TIME', 'All time']] as const).map(([id, label]) =>
      <button key={id} className={scope === id ? 'active' : ''} aria-pressed={scope === id} onClick={() => setScope(id)}>{label}</button>)}</div>
    {shown && shown.entries.length > 0
      ? <ol className="board">{[...shown.entries, ...(meBelow ? [meBelow] : [])].map((entry) => <li key={entry.position} className={entry.isMe ? 'mine' : ''}>
          <i>{entry.position}</i>
          <span><b>{entry.isMe ? `${entry.name} (you)` : entry.name}</b><small>{entry.rank} · {entry.wins} {entry.wins === 1 ? 'win' : 'wins'}</small></span>
          <strong>{entry.xp} XP</strong>
        </li>)}</ol>
      : <div className="spa-empty-state"><span>♛</span>{shown
          ? <><b>Nobody has scored yet</b><small>{scope === 'WEEK' ? 'The week starts on Monday. Win a match to take first place.' : 'Win a match to take first place.'}</small></>
          : <b>{failed ? 'The leaderboard is not available right now' : 'Loading…'}</b>}</div>}
  </section>;
}

function RulesTab() {
  return <section className="spa-tab-content"><span className="spa-eyebrow">LEARN THE GAME</span><h1>How to Play</h1><p>Five cards, five tricks. Only the last trick scores.</p><div className="spa-rule-list">
    <Rule number="01" title="Get your hand">The dealer shuffles, the next player cuts, and everyone gets 3 cards, then 2 more. If a hand is all one suit, or has nothing above a 10, everyone is dealt again.</Rule>
    <Rule number="02" title="Play anticlockwise">Follow the suit that was led whenever you can. If you cannot, play any card, but it cannot win.</Rule>
    <Rule number="03" title="Win the trick">There are no trumps. The highest card in the suit led wins, and the winner leads next.</Rule>
    <Rule number="04" title="Score on the last trick">Win trick 5 with a 6 for 3 points, a 7 for 2, or an 8 or higher for 1. So keep a low card, and find a way to win with it.</Rule>
    <Rule number="05" title="Build a chain">Win trick 4 and trick 5, both with a 6 or 7, and both cards count: 7 then 7 is 4 points, 7 and 6 is 5, and 6 then 6 is 6.</Rule>
    <Rule number="06" title="Reach the target">The first player or team to the target wins the match. The winner of each round deals the next one.</Rule>
    <Rule number="07" title="Play as a team (2v2)">You and your partner play at two tables from the same deck. When both are done, your points are added together.</Rule>
  </div></section>;
}

export function QuickMatchSetup(props: {
  playerCount: number; setPlayerCount: (count: number) => void;
  scoringMode: string; setScoringMode: (mode: string) => void;
  difficulty: string; setDifficulty: (difficulty: string) => void;
  aces: AceRule; setAces: (rule: AceRule) => void;
  target: string; setTarget: (target: string) => void;
  disabled: boolean; connected: boolean; busy: boolean; notice: string;
  onBack: () => void; onPlay: () => void;
}) {
  return <main className="spa-flow-page">
    <FlowHeader title="Quick Match vs. AI" subtitle="Choose your table setup and start instantly" badge="⚡ INSTANT" onBack={props.onBack} />
    <div className="spa-flow-scroll quick-setup-flow">
      <section className="spa-feature-banner ai"><div className="spa-scene-player human">♙<small>YOU</small></div><div className="spa-scene-table"><span>♠</span><span>♥</span><span>♣</span></div><div className="spa-scene-player robot">◉<small>AI</small></div></section>
      <SectionTitle>CHOOSE TABLE FORMAT</SectionTitle>
      <div className="spa-format-grid">{[
        { count: 2, mode: 'INDIVIDUAL', title: '1v1 Duel', sub: 'You vs. 1 AI Bot', icon: '♙' },
        { count: 3, mode: 'INDIVIDUAL', title: '3 Players', sub: 'You vs. 2 AI Bots', icon: '♧' },
        { count: 4, mode: 'INDIVIDUAL', title: '4 Players Solo', sub: 'You vs. 3 AI Bots', icon: '♧' },
        { count: 4, mode: 'TEAM_2V2', title: '4P Team (2v2)', sub: 'You + AI Partner vs. 2 AIs', icon: '♢' },
      ].map((item) => <FormatCard key={item.title} {...item} active={props.playerCount === item.count && props.scoringMode === item.mode} onClick={() => { props.setPlayerCount(item.count); props.setScoringMode(item.mode); }} />)}</div>
      <SectionTitle>AI SKILL LEVEL</SectionTitle>
      <div className="spa-skill-grid">{[['CASUAL','Casual','Relaxed play','20% XP'],['STREET_PRO','Street Pro','Saves 6s & 7s','40% XP'],['DRY_6_MASTER','Dry 6 Master','Counts every card','60% XP']].map(([id,title,sub,xp]) => <button key={id} className={`spa-skill-card ${props.difficulty === id ? 'active' : ''}`} onClick={() => props.setDifficulty(id)}><b>{title}</b><small>{sub}</small><small>{xp}</small></button>)}</div>
      <Option title="Aces in the Deck"><AceChoice value={props.aces} onChange={props.setAces} /></Option>
      <TargetControl value={props.target} onChange={props.setTarget} />
    </div>
    <StickyButton disabled={props.disabled || props.busy} onClick={props.onPlay}>{props.busy ? 'Setting the table...' : '♟  Deal Cards & Play Now'}</StickyButton>
    {props.notice && <p className="spa-notice">{props.notice}</p>}
  </main>;
}

export function CreateTableSetup(props: {
  playerCount: number; setPlayerCount: (count: number) => void;
  scoringMode: string; setScoringMode: (mode: string) => void;
  aces: AceRule; setAces: (rule: AceRule) => void;
  target: string; setTarget: (target: string) => void;
  timer: number; setTimer: (timer: number) => void;
  disabled: boolean; busy: boolean; notice: string; onBack: () => void; onHelp: () => void; onCreate: () => void;
}) {
  return <main className="spa-flow-page">
    <FlowHeader title="Create Table" subtitle="Set your rules and invite friends" onBack={props.onBack} onHelp={props.onHelp} />
    <div className="spa-flow-scroll create-setup-flow">
      <section className="spa-feature-banner create"><div className="spa-scene-player human">♙<small>YOU</small></div><div className="spa-scene-table"><span>♠</span><span>♥</span><span>♣</span></div><div className="spa-scene-player friend">♙<small>FRIEND</small></div></section>
      <SectionTitle>TABLE FORMAT</SectionTitle>
      <div className="spa-format-grid">{[
        { count: 2, mode: 'INDIVIDUAL', title: '1v1 Duel', sub: 'You vs. 1 player', icon: '♙' },
        { count: 3, mode: 'INDIVIDUAL', title: '3 Players', sub: 'You vs. 2 players', icon: '♧' },
        { count: 4, mode: 'INDIVIDUAL', title: '4 Players Solo', sub: 'You vs. 3 players', icon: '♧' },
        { count: 4, mode: 'TEAM_2V2', title: '4P Team (2v2)', sub: 'You + partner vs. 2', icon: '♢' },
        { count: 4, mode: 'TOURNAMENT', title: '2v2 Tournament', sub: '4 to 16 players in pairs, until one pair is left', icon: '♛' },
      ].map((item) => <FormatCard key={item.title} {...item} active={props.playerCount === item.count && props.scoringMode === item.mode} onClick={() => { props.setPlayerCount(item.count); props.setScoringMode(item.mode); }} />)}</div>
      <Option title="Aces in the Deck"><AceChoice value={props.aces} onChange={props.setAces} /></Option>
      <TargetControl value={props.target} onChange={props.setTarget} />
      <Option title="Turn Timer"><div className="spa-timer-options">{[[12,'12s'],[15,'15s'],[0,'Off']].map(([value,label]) => <button key={String(value)} className={props.timer === value ? 'active' : ''} onClick={() => props.setTimer(value as number)}>{label}</button>)}</div></Option>
    </div>
    <StickyButton disabled={props.disabled || props.busy} onClick={props.onCreate}>{props.busy ? 'Creating...' : `Create ${props.scoringMode === 'TOURNAMENT' ? 'Tournament' : 'Table'} & Get Code  →`}</StickyButton>
    {props.notice && <p className="spa-notice">{props.notice}</p>}
  </main>;
}

export function JoinTableScreen(props: {
  code: string; setCode: (code: string) => void; preview: SpaPreview | null; myId: string | undefined;
  tournament: TournamentPreview | null;
  busy: boolean; connected: boolean; notice: string; onBack: () => void; onHelp: () => void;
  onPaste: () => void; onSearch: () => void; onConnect: () => void;
}) {
  const { preview, tournament } = props;
  const canEnter = tournament !== null &&
    (tournament.isMember || (tournament.phase === 'LOBBY' && tournament.playerCount < tournament.maxPlayers));
  // Someone who left a match still owns a seat there and may take it back from the AI.
  const mySeat = preview?.players.some((entry) => entry.id === props.myId) ?? false;
  const canJoin = preview !== null && (mySeat ||
    (preview.phase === 'WAITING_FOR_PLAYERS' && preview.players.length < preview.maxPlayers));
  return <main className="spa-flow-page">
    <FlowHeader title="Join Table" subtitle="Enter a 5-letter code or open a WhatsApp invite" onBack={props.onBack} onHelp={props.onHelp} />
    <div className="spa-flow-scroll spa-join-scroll">
      <div className="spa-join-code-heading"><SectionTitle>ROOM CODE</SectionTitle><button className="spa-paste" onClick={props.onPaste}>▣ &nbsp; Paste</button></div>
      <div className="spa-code-entry"><div className="spa-code-boxes" aria-hidden="true">{Array.from({ length: 5 }, (_, index) => <span key={index}>{props.code[index] ?? ''}</span>)}</div><input className="spa-code-input" aria-label="Room code" maxLength={5} value={props.code} onChange={(event) => props.setCode(event.target.value.replace(/[^a-z0-9]/gi, '').slice(0, 5).toUpperCase())} /></div>
      <p className="spa-join-hint">Type the code shared by the host</p>
      {tournament && <section className="tournament-preview"><b>♛ {tournament.hostName}'s 2v2 Tournament</b><p>{tournament.playerCount} of {tournament.maxPlayers} players · {acesOf(tournament).title} · {tournament.targetScore} Pts a match</p><p>{tournament.phase === 'LOBBY' ? 'You choose your partner in the lobby.' : tournament.isMember ? 'It has started, and your place is still yours.' : 'This tournament has already started.'}</p></section>}
      {props.preview && <section className="spa-preview-card"><div className="spa-preview-title"><span>{props.preview.hostName.slice(0,1).toUpperCase()}</span><div><b>{props.preview.hostName}'s Table</b><small>Host · {props.preview.phase === 'WAITING_FOR_PLAYERS' ? 'Waiting for players' : 'Match in progress'}</small></div></div><div className="spa-preview-mode"><b>{props.preview.scoringMode === 'TEAM_2V2' ? '♢ 4P Team (2v2 Dual-Board)' : `${props.preview.maxPlayers} Players`}</b><span>{props.preview.players.length}/{props.preview.maxPlayers}</span></div><SectionTitle>PARTICIPANTS</SectionTitle><div className="spa-preview-seats">{Array.from({length: props.preview.maxPlayers}, (_, seat) => { const entry = props.preview!.players.find((candidate) => candidate.seatIndex === seat); return <div key={seat} className={entry ? '' : 'open'}><span>{entry ? entry.name.slice(0,1).toUpperCase() : '+'}</span><b>{entry?.name ?? 'Open seat'}<small>{entry ? (entry.connected ? 'Connected' : 'Reconnecting') : 'Available to join'}</small></b></div>; })}</div><div className="spa-preview-tags"><span>{acesOf(props.preview).cards} Cards ({acesOf(props.preview).title})</span><span>{props.preview.targetScore} Pts Target</span><span>{props.preview.turnTimerSeconds ? `${props.preview.turnTimerSeconds}s Timer` : 'Off Timer'}</span></div></section>}
    </div>
    {props.notice && <p className="spa-notice">{props.notice}</p>}
    {tournament ? <StickyButton disabled={props.busy || !props.connected || !canEnter} onClick={props.onConnect}>{props.busy ? 'Connecting...' : canEnter ? 'Join Tournament  →' : tournament.phase === 'LOBBY' ? 'This Tournament Is Full' : 'Already Started'}</StickyButton> : props.preview ? <StickyButton disabled={props.busy || !props.connected || !canJoin} onClick={props.onConnect}>{props.busy ? 'Connecting...' : mySeat ? 'Take Your Seat Back  →' : canJoin ? 'Connect to Table  →' : 'This Table Is Full'}</StickyButton> : <StickyButton disabled={props.busy || !props.connected || props.code.length !== 5} onClick={props.onSearch}>{props.busy ? 'Searching...' : 'Search for Table  →'}</StickyButton>}
  </main>;
}

export function ProfileScreen({ name, email, profile, onBack, onSignOut }: { name: string; email: string; profile: PlayerProfile | null; onBack: () => void; onSignOut: () => void }) {
  return <main className="spa-flow-page spa-profile-page"><FlowHeader title="Profile" onBack={onBack} />
    <div className="spa-flow-scroll">
      <section className="spa-profile-card"><span className="spa-profile-avatar">{name.slice(0,1).toUpperCase()}</span><h1>{name}</h1><p>{email}</p>{profile && <><b>{profile.rank} · {profile.xp} XP</b><RankMeter profile={profile} /></>}</section>
      <SectionTitle>APPEARANCE</SectionTitle><AppearanceChoice />
      {profile && <>
        <SectionTitle>YOUR RECORD</SectionTitle>
        <dl className="spa-record">{[
          ['Matches won', `${profile.matchesWon}/${profile.matchesPlayed}`],
          ['Best streak', profile.bestStreak],
          ['Rounds won', profile.roundsWon],
          ['Points', profile.points],
          ['Dry 6 wins', profile.dry6],
          ['Dry 7 wins', profile.dry7],
          ['Chains', profile.chains],
          ['Double 6s', profile.doubleSixes],
        ].map(([label, value]) => <div key={label}><dt>{label}</dt><dd>{value}</dd></div>)}</dl>
        <SectionTitle>ACHIEVEMENTS · {profile.achievements.filter((entry) => entry.earnedAt).length}/{profile.achievements.length}</SectionTitle>
        <div className="spa-achievements">{profile.achievements.map((entry) => <AchievementRow key={entry.id} achievement={entry} />)}</div>
      </>}
    </div>
    <StickyButton onClick={onSignOut}>Sign out</StickyButton></main>;
}

export function TableLobbyScreen(props: {
  room: SpaLobby; busy: boolean; notice: string; onBack: () => void;
  onInvite: () => void; onStart: () => void; onMode: (mode: string) => void; onSeat: (seat: number) => void;
  onPartner: (playerId: string) => void;
  friends: Friends | null; onFriend: FriendAction;
}) {
  const [copied, setCopied] = useState(false);
  const copyCode = () => navigator.clipboard?.writeText(props.room.roomCode).then(() => setCopied(true), () => undefined);
  const { room } = props;
  const isHost = room.hostId === room.myPlayerId;
  const full = room.players.length >= room.maxPlayers;
  const ready = full && room.players.every((entry) => entry.connected);
  const teamGame = room.scoringMode === 'TEAM_2V2';
  const me = room.players.find((entry) => entry.id === room.myPlayerId);
  // In 2v2 each row is one team: partners sit opposite each other at the table.
  const seats = teamGame ? [0, 2, 1, 3] : Array.from({ length: room.maxPlayers }, (_, seat) => seat);
  const lobbySeat = (seat: number) => {
    const entry = room.players.find((candidate) => candidate.seatIndex === seat);
    const team = teamGame ? `Team ${seat % 2 === 0 ? 'A' : 'B'} · ` : '';
    if (!entry) return <button key={seat} className="open" disabled={props.busy} onClick={() => props.onSeat(seat)}><span>+</span><b>Open seat<small>{team}{teamGame ? 'Tap to sit here' : 'Available to join'}</small></b></button>;
    const partner = teamGame && entry !== me && entry.teamId === me?.teamId;
    const canPair = teamGame && entry !== me && !partner;
    const state = !entry.connected ? 'Disconnected' : partner ? 'Your partner' : canPair ? 'Tap to pair' : 'Connected';
    return <button key={seat} className={partner ? 'partner' : ''} disabled={props.busy || !canPair} onClick={() => props.onPartner(entry.id)}><span>{entry.name.slice(0, 1).toUpperCase()}</span><b>{entry === me ? 'You' : entry.name}<small>{team}{entry.id === room.hostId ? 'Host · ' : ''}{state}</small></b></button>;
  };
  const format = room.maxPlayers === 2 ? '1v1' : room.maxPlayers === 3 ? '3 Players' : room.scoringMode === 'TEAM_2V2' ? '2v2' : '4P Solo';
  return <main className="spa-lobby-page"><header className="spa-screen-header"><button className="spa-back" aria-label="Back" onClick={props.onBack}>‹</button><b>Table Lobby</b><span /></header><section className="spa-room-code-card"><label>TABLE CODE</label><strong>{room.roomCode.split('').join(' ')}</strong><div className="spa-share"><button onClick={() => void copyCode()}>{copied ? 'Copied' : 'Copy code'}</button><button onClick={props.onInvite}>Invite friends</button></div><small>{acesOf(room).cards} Cards ({acesOf(room).title}) · {format} · {room.targetScore} Pts</small></section><section className="spa-lobby-middle"><h2>{ready ? 'Everyone is here' : full ? 'Waiting for someone to reconnect' : 'Waiting for players'}</h2><p>{room.players.filter((entry) => entry.connected).length}/{room.maxPlayers} connected</p>{room.maxPlayers === 4 && <div className="spa-lobby-mode"><button className={room.scoringMode === 'INDIVIDUAL' ? 'active' : ''} disabled={!isHost || props.busy} onClick={() => props.onMode('INDIVIDUAL')}>4 Players Solo</button><button className={room.scoringMode === 'TEAM_2V2' ? 'active' : ''} disabled={!isHost || props.busy} onClick={() => props.onMode('TEAM_2V2')}>4P Team (2v2)</button></div>}{teamGame && room.players.length > 1 && <p className="spa-partner-hint">Tap a player to choose them as your partner.</p>}<div className={`spa-lobby-seats count-${room.maxPlayers}`}>{seats.map(lobbySeat)}</div><AddTablemates people={room.players} myId={room.myPlayerId} friends={props.friends} busy={props.busy} act={props.onFriend} /></section><footer className="spa-lobby-footer">{isHost ? <button className="spa-sticky-button" disabled={!ready || props.busy} onClick={props.onStart}>{props.busy ? 'Starting match...' : 'Start Match  →'}</button> : <div className="spa-waiting-note">Waiting for the host to start the match.</div>}<small>{isHost ? 'Friends can join with the code or your invite link.' : 'Stay on this page while the host starts the match.'}</small></footer>{props.notice && <p className="spa-notice">{props.notice}</p>}</main>;
}

export type CloseKind = keyof typeof CLOSE_DIALOGS;
const CLOSE_DIALOGS = {
  close: ['Close room?', 'Closing the room clears this table code and returns you to setup.'],
  leave: ['Leave table?', 'Leaving removes you from this seat and returns you to the join page.'],
  closeTournament: ['Close tournament?', 'Closing it clears this code and sends everyone back.'],
  leaveTournament: ['Leave tournament?', 'You give up your place, and your partner has to choose someone else.'],
  forfeitTournament: ['Leave the tournament?', 'The AI plays for you from now on. You can come back with the tournament code.'],
  forfeit: ['Leave the match?', 'The AI takes over your seat and the match counts as a loss. While the others are still playing, you can come back with the room code.'],
};

export function RoomCloseDialog({ kind, onNo, onYes }: { kind: keyof typeof CLOSE_DIALOGS; onNo: () => void; onYes: () => void }) {
  const [title, text] = CLOSE_DIALOGS[kind];
  return <div className="spa-modal-backdrop"><section className="spa-close-dialog" role="dialog" aria-modal="true" aria-labelledby="close-dialog-title"><h2 id="close-dialog-title">{title}</h2><p>{text}</p><SlideCloseChoice onSelect={(yes) => yes ? onYes() : onNo()} /></section></div>;
}

function SlideCloseChoice({ onSelect }: { onSelect: (yes: boolean) => void }) {
  const [position, setPosition] = useState(0);
  const [dragging, setDragging] = useState(false);
  const start = useRef<{ x: number; value: number } | null>(null);
  const finish = (event: PointerEvent<HTMLElement>) => {
    const from = start.current?.x ?? 0;
    const box = event.currentTarget.getBoundingClientRect();
    start.current = null;
    setDragging(false);
    // Staying is always safe, so a tap is enough. Yes needs the slide.
    if (Math.abs(event.clientX - from) < 6 && from < box.left + (box.width - 44) / 2) { onSelect(false); return; }
    if (position <= -0.45) { onSelect(false); return; }
    if (position >= 0.45) { onSelect(true); return; }
    setPosition(0);
  };
  const answerByKey = (event: KeyboardEvent) => {
    if (event.key === 'ArrowLeft' || event.key === 'Escape') onSelect(false);
    if (event.key === 'ArrowRight') onSelect(true);
  };
  return <div className="spa-close-slider" role="slider" tabIndex={0} onKeyDown={answerByKey} aria-label="Slide left for No or right for Yes" aria-valuemin={-1} aria-valuemax={1} aria-valuenow={position} onPointerDown={(event) => { event.currentTarget.setPointerCapture(event.pointerId); start.current = { x: event.clientX, value: position }; setDragging(true); }} onPointerMove={(event) => { if (!start.current) return; const travel = Math.max(1, (event.currentTarget.clientWidth - 44) / 2); setPosition(Math.max(-1, Math.min(1, start.current.value + (event.clientX - start.current.x) / travel))); }} onPointerUp={finish} onPointerCancel={() => { start.current = null; setPosition(0); setDragging(false); }}><span className="spa-close-no">No</span><span className="spa-close-yes">Yes</span><span className={`spa-close-knob ${position < -0.08 ? 'no' : position > 0.08 ? 'yes' : ''} ${dragging ? 'dragging' : ''}`} style={{ left: `max(0px, calc(${(position + 1) * 50}% - 22px))` }}>{position < -0.08 ? '‹‹' : position > 0.08 ? '››' : '↔'}</span></div>;
}

export function FlowHeader({ title, subtitle, badge, onBack, onHelp }: { title: string; subtitle?: string; badge?: string; onBack: () => void; onHelp?: () => void }) {
  return <header className="spa-flow-header"><button className="spa-back" aria-label="Back" onClick={onBack}>‹</button><div><b>{title}</b>{subtitle && <small>{subtitle}</small>}</div>{badge ? <span className="spa-header-badge">{badge}</span> : onHelp ? <button className="spa-help" aria-label="How to play" onClick={onHelp}>?</button> : <span className="spa-header-spacer" />}</header>;
}
export function SectionTitle({ children }: { children: ReactNode }) { return <h2 className="spa-section-title">{children}</h2>; }
function FormatCard({ mode, title, sub, icon, active, onClick }: { count: number; mode: string; title: string; sub: string; icon: string; active: boolean; onClick: () => void }) { return <button className={`spa-format-card ${active ? 'active' : ''} ${mode === 'TOURNAMENT' ? 'wide' : ''}`} onClick={onClick}><span className="spa-format-icon">{icon}</span><b>{title}</b><small>{sub}</small>{active && <em>ACTIVE</em>}</button>; }
function Option({ title, children }: { title: string; children: ReactNode }) { return <section className="spa-option"><h2>{title}</h2>{children}</section>; }
function AceChoice({ value, onChange }: { value: AceRule; onChange: (rule: AceRule) => void }) { return <div className="spa-segment">{ACE_RULES.map(({ rule, title, cards }) => <button key={rule} className={rule === value ? 'active' : ''} onClick={() => onChange(rule)}>{title} ({cards})</button>)}</div>; }
function TargetControl({ value, onChange }: { value: string; onChange: (value: string) => void }) { const target = Math.max(5, Math.min(100, Number(value) || 10)); return <section className="spa-target-panel"><div><h2>Winning Target</h2><label><input type="number" min="1" step="1" value={value} onChange={(event) => onChange(event.target.value)} /> Pts</label></div><div className="spa-target-range"><small>5</small><input aria-label="Winning target" type="range" min="5" max="100" value={target} onChange={(event) => onChange(event.target.value)} /><small>100</small></div></section>; }
function StickyButton({ children, onClick, disabled = false }: { children: ReactNode; onClick: () => void; disabled?: boolean }) { return <footer className="spa-sticky-footer"><button className="spa-sticky-button" disabled={disabled} onClick={onClick}>{children}</button></footer>; }
function Rule({ number, title, children }: { number: string; title: string; children: ReactNode }) { return <article className="spa-rule"><b>{number}</b><span><strong>{title}</strong><small>{children}</small></span></article>; }
