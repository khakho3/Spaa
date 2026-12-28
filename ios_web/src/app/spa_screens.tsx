'use client';

import { useRef, useState, type ReactNode } from 'react';

export type SpaPreview = {
  roomCode: string;
  hostName: string;
  targetScore: number;
  gameMode: string;
  scoringMode: string;
  maxPlayers: number;
  includeAceOfSpades: boolean;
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
  turnTimerSeconds?: number;
  players: Array<{ id: string; name: string; connected: boolean; seatIndex: number; teamId: number | null }>;
};

export function SpaHome({
  name,
  email,
  notice,
  tab,
  onTab,
  onOpen,
  connected,
}: {
  name: string;
  email: string;
  notice: string;
  tab: 'home' | 'leaderboard' | 'rules';
  onTab: (tab: 'home' | 'leaderboard' | 'rules') => void;
  onOpen: (screen: 'quick' | 'create' | 'join' | 'profile') => void;
  connected: boolean;
}) {
  return <main className="spa-home-shell">
    <header className="spa-player-header">
      <button className="spa-player-trigger" onClick={() => onOpen('profile')}>
        <span className="spa-avatar">{name.slice(0, 1).toUpperCase()}</span>
        <span className="spa-player-copy"><b>{name}<em>🏆 0 Wins</em></b><small>Online Table · Ready</small></span>
      </button>
      <div className="spa-header-actions"><button aria-label="Sound">◖))</button><button aria-label="How to play" onClick={() => onTab('rules')}>?</button></div>
    </header>
    {tab === 'home' ? <div className="spa-home-content">
      <section className="spa-home-art" aria-label="Spa playing cards"><h1>SPA</h1><p>GHANA MULTIPLAYER CARDS</p><div className="spa-card-fan"><div className="spa-fan-card fan-left"><b>6</b><span>♠</span></div><div className="spa-fan-card fan-back">♣</div><div className="spa-fan-card fan-right"><b>A</b><span>♠</span></div><div className="spa-fan-card fan-front"><b>7</b><span>♥</span></div></div></section>
      <button className="spa-quick-home" onClick={() => onOpen('quick')}><span className="spa-quick-copy"><b>Quick Match</b><small>Jump into a live online table</small></span><span className="spa-bolt">ϟ</span><strong>Play Now <i>→</i></strong></button>
      <div className="spa-home-actions"><button className="spa-home-action" onClick={() => onOpen('create')}><span className="spa-action-icon">☷</span><span className="spa-action-arrow">›</span><b>Create Table</b><small>Set rules, choose players<br />&amp; invite friends</small><strong>Create</strong></button><button className="spa-home-action" onClick={() => onOpen('join')}><span className="spa-action-icon">⚿</span><span className="spa-action-arrow">›</span><b>Join Table</b><small>Enter a room code</small><strong>Join</strong></button></div>
      <p className="spa-connection"><i className={connected ? 'online' : ''} />{connected ? 'Game server connected' : 'Connecting to game server...'}</p>
    </div> : tab === 'leaderboard' ? <section className="spa-tab-content"><span className="spa-eyebrow">SPA PLAYERS</span><h1>Leaderboard</h1><p>See who is leading at the Spa table.</p><div className="spa-empty-state"><span>♛</span><b>Leaderboard coming soon</b><small>Keep playing to build your standing.</small></div></section> : <section className="spa-tab-content"><span className="spa-eyebrow">LEARN THE GAME</span><h1>How to Play</h1><p>A quick guide before you join the table.</p><div className="spa-rule-list"><Rule number="01" title="Get your hand">The dealer shuffles and deals 3 cards, then 2 more to each player.</Rule><Rule number="02" title="Play anticlockwise">Follow the suit that was led whenever you can.</Rule><Rule number="03" title="Win the trick">There are no trumps. The highest card in the suit led wins.</Rule><Rule number="04" title="Score on the last trick">Trick 5 scores: a 6 earns 3 points, a 7 earns 2, and an 8 or higher earns 1.</Rule></div></section>}
    <nav className="spa-bottom-nav" aria-label="Main navigation">{([['home', '⌂', 'Lobby'], ['leaderboard', '♛', 'Leaderboard'], ['rules', '♧', 'How to Play']] as const).map(([id, icon, label]) => <button key={id} className={tab === id ? 'active' : ''} onClick={() => onTab(id)}><span>{icon}</span>{label}</button>)}</nav>
    {notice && <p className="spa-notice home-notice">{notice}</p>}
    <span className="spa-profile-email" aria-hidden="true">{email}</span>
  </main>;
}

export function QuickMatchSetup(props: {
  playerCount: number; setPlayerCount: (count: number) => void;
  scoringMode: string; setScoringMode: (mode: string) => void;
  difficulty: string; setDifficulty: (difficulty: string) => void;
  includeAce: boolean; setIncludeAce: (include: boolean) => void;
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
      <div className="spa-skill-grid">{[['CASUAL','Casual','Relaxed play'],['STREET_PRO','Street Pro','Saves 6s & 7s'],['DRY_6_MASTER','Dry 6 Master','Counts every card']].map(([id,title,sub]) => <button key={id} className={`spa-skill-card ${props.difficulty === id ? 'active' : ''}`} onClick={() => props.setDifficulty(id)}><b>{title}</b><small>{sub}</small></button>)}</div>
      <Option title="Ace of Spades (A♠)"><Segment left="No A♠ (35)" right="With A♠ (36)" value={props.includeAce} onChange={props.setIncludeAce} /></Option>
      <TargetControl value={props.target} onChange={props.setTarget} />
    </div>
    <StickyButton disabled={props.disabled || props.busy} onClick={props.onPlay}>{props.busy ? 'Setting the table...' : '♟  Deal Cards & Play Now'}</StickyButton>
    {props.notice && <p className="spa-notice">{props.notice}</p>}
  </main>;
}

export function CreateTableSetup(props: {
  playerCount: number; setPlayerCount: (count: number) => void;
  scoringMode: string; setScoringMode: (mode: string) => void;
  includeAce: boolean; setIncludeAce: (include: boolean) => void;
  target: string; setTarget: (target: string) => void;
  timer: number; setTimer: (timer: number) => void;
  disabled: boolean; busy: boolean; notice: string; onBack: () => void; onCreate: () => void;
}) {
  return <main className="spa-flow-page">
    <FlowHeader title="Create Table" subtitle="Set your rules and invite friends" onBack={props.onBack} help />
    <div className="spa-flow-scroll create-setup-flow">
      <section className="spa-feature-banner create"><div className="spa-scene-player human">♙<small>YOU</small></div><div className="spa-scene-table"><span>♠</span><span>♥</span><span>♣</span></div><div className="spa-scene-player friend">♙<small>FRIEND</small></div></section>
      <SectionTitle>TABLE FORMAT</SectionTitle>
      <div className="spa-format-grid">{[
        { count: 2, mode: 'INDIVIDUAL', title: '1v1 Duel', sub: 'You vs. 1 player', icon: '♙' },
        { count: 3, mode: 'INDIVIDUAL', title: '3 Players', sub: 'You vs. 2 players', icon: '♧' },
        { count: 4, mode: 'INDIVIDUAL', title: '4 Players Solo', sub: 'You vs. 3 players', icon: '♧' },
        { count: 4, mode: 'TEAM_2V2', title: '4P Team (2v2)', sub: 'You + partner vs. 2', icon: '♢' },
      ].map((item) => <FormatCard key={item.title} {...item} active={props.playerCount === item.count && props.scoringMode === item.mode} onClick={() => { props.setPlayerCount(item.count); props.setScoringMode(item.mode); }} />)}</div>
      <Option title="Ace of Spades (A♠)"><Segment left="No A♠ (35)" right="With A♠ (36)" value={props.includeAce} onChange={props.setIncludeAce} /></Option>
      <TargetControl value={props.target} onChange={props.setTarget} />
      <Option title="Turn Timer"><div className="spa-timer-options">{[[12,'12s'],[15,'15s'],[0,'Off']].map(([value,label]) => <button key={String(value)} className={props.timer === value ? 'active' : ''} onClick={() => props.setTimer(value as number)}>{label}</button>)}</div></Option>
    </div>
    <StickyButton disabled={props.disabled || props.busy} onClick={props.onCreate}>{props.busy ? 'Creating table...' : 'Create Table & Get Code  →'}</StickyButton>
    {props.notice && <p className="spa-notice">{props.notice}</p>}
  </main>;
}

export function JoinTableScreen(props: {
  code: string; setCode: (code: string) => void; preview: SpaPreview | null;
  busy: boolean; connected: boolean; notice: string; onBack: () => void;
  onPaste: () => void; onSearch: () => void; onConnect: () => void;
}) {
  return <main className="spa-flow-page">
    <FlowHeader title="Join Table" subtitle="Enter a 5-letter code or open a WhatsApp invite" onBack={props.onBack} help />
    <div className="spa-flow-scroll spa-join-scroll">
      <div className="spa-join-code-heading"><SectionTitle>ROOM CODE</SectionTitle><button className="spa-paste" onClick={props.onPaste}>▣ &nbsp; Paste</button></div>
      <div className="spa-code-entry"><div className="spa-code-boxes" aria-hidden="true">{Array.from({ length: 5 }, (_, index) => <span key={index}>{props.code[index] ?? ''}</span>)}</div><input className="spa-code-input" aria-label="Room code" maxLength={5} value={props.code} onChange={(event) => props.setCode(event.target.value.replace(/[^a-z0-9]/gi, '').slice(0, 5).toUpperCase())} /></div>
      <p className="spa-join-hint">Type the code shared by the host</p>
      {props.preview && <section className="spa-preview-card"><div className="spa-preview-title"><span>{props.preview.hostName.slice(0,1).toUpperCase()}</span><div><b>{props.preview.hostName}'s Table</b><small>Host · {props.preview.phase === 'WAITING_FOR_PLAYERS' ? 'Waiting for players' : 'Match in progress'}</small></div></div><div className="spa-preview-mode"><b>{props.preview.scoringMode === 'TEAM_2V2' ? '♢ 4P Team (2v2 Dual-Board)' : `${props.preview.maxPlayers} Players`}</b><span>{props.preview.players.length}/{props.preview.maxPlayers}</span></div><SectionTitle>PARTICIPANTS</SectionTitle><div className="spa-preview-seats">{Array.from({length: props.preview.maxPlayers}, (_, seat) => { const entry = props.preview!.players.find((candidate) => candidate.seatIndex === seat); return <div key={seat} className={entry ? '' : 'open'}><span>{entry ? entry.name.slice(0,1).toUpperCase() : '+'}</span><b>{entry?.name ?? 'Open seat'}<small>{entry ? (entry.connected ? 'Connected' : 'Reconnecting') : 'Available to join'}</small></b></div>; })}</div><div className="spa-preview-tags"><span>{props.preview.includeAceOfSpades ? '36 Cards (A♠)' : '35 Cards (No A♠)'}</span><span>{props.preview.targetScore} Pts Target</span><span>{props.preview.turnTimerSeconds ? `${props.preview.turnTimerSeconds}s Timer` : 'Off Timer'}</span></div></section>}
    </div>
    {props.notice && <p className="spa-notice">{props.notice}</p>}
    {props.preview ? <StickyButton disabled={props.busy || !props.connected || props.preview.phase !== 'WAITING_FOR_PLAYERS' || props.preview.players.length >= props.preview.maxPlayers} onClick={props.onConnect}>{props.busy ? 'Connecting...' : 'Connect to Table  →'}</StickyButton> : <StickyButton disabled={props.busy || !props.connected || props.code.length !== 5} onClick={props.onSearch}>{props.busy ? 'Searching...' : 'Search for Table  →'}</StickyButton>}
  </main>;
}

export function ProfileScreen({ name, email, onBack, onSignOut }: { name: string; email: string; onBack: () => void; onSignOut: () => void }) {
  return <main className="spa-flow-page spa-profile-page"><FlowHeader title="Profile" onBack={onBack} /><section className="spa-profile-card"><span className="spa-profile-avatar">{name.slice(0,1).toUpperCase()}</span><h1>{name}</h1><p>{email}</p><small>ACCOUNT CONNECTED</small></section><StickyButton onClick={onSignOut}>Sign out</StickyButton></main>;
}

export function TableLobbyScreen(props: {
  room: SpaLobby; busy: boolean; notice: string; onBack: () => void;
  onStart: () => void; onMode: (mode: string) => void; onSeat: (seat: number) => void;
}) {
  const { room } = props;
  const isHost = room.hostId === room.myPlayerId;
  const full = room.players.length >= room.maxPlayers;
  const ready = full && room.players.every((entry) => entry.connected);
  const format = room.maxPlayers === 2 ? '1v1' : room.maxPlayers === 3 ? '3 Players' : room.scoringMode === 'TEAM_2V2' ? '2v2' : '4P Solo';
  return <main className="spa-lobby-page"><header className="spa-screen-header"><button className="spa-back" aria-label="Back" onClick={props.onBack}>‹</button><b>Table Lobby</b><span /></header><section className="spa-room-code-card"><label>TABLE CODE</label><strong>{room.roomCode.split('').join(' ')}</strong><button onClick={() => void navigator.clipboard?.writeText(room.roomCode)}>Copy code</button><small>{room.includeAceOfSpades ? '36 Cards (A♠)' : '35 Cards'} · {format} · {room.targetScore} Pts</small></section><section className="spa-lobby-middle"><h2>{full ? 'Everyone is connected' : 'Waiting for participants'}</h2><p>{room.players.length}/{room.maxPlayers} connected</p>{room.maxPlayers === 4 && <div className="spa-lobby-mode"><button className={room.scoringMode === 'INDIVIDUAL' ? 'active' : ''} disabled={!isHost || props.busy} onClick={() => props.onMode('INDIVIDUAL')}>4 Players Solo</button><button className={room.scoringMode === 'TEAM_2V2' ? 'active' : ''} disabled={!isHost || props.busy} onClick={() => props.onMode('TEAM_2V2')}>4P Team (2v2)</button></div>}<div className={`spa-lobby-seats count-${room.maxPlayers}`}>{Array.from({length: room.maxPlayers}, (_, seat) => { const entry = room.players.find((candidate) => candidate.seatIndex === seat); return <button key={seat} className={entry ? '' : 'open'} disabled={props.busy || Boolean(entry) || seat === room.players.find((candidate) => candidate.id === room.myPlayerId)?.seatIndex} onClick={() => props.onSeat(seat)}><span>{entry ? entry.name.slice(0,1).toUpperCase() : '+'}</span><b>{entry ? (entry.id === room.myPlayerId ? 'You' : entry.name) : 'Open seat'}<small>{entry ? `${entry.id === room.hostId ? 'Host · ' : ''}${entry.connected ? 'Connected' : 'Disconnected'}` : 'Available to join'}</small></b></button>; })}</div></section><footer className="spa-lobby-footer">{isHost ? <button className="spa-sticky-button" disabled={!ready || props.busy} onClick={props.onStart}>{props.busy ? 'Starting match...' : 'Start Match  →'}</button> : <div className="spa-waiting-note">Waiting for the host to start the match.</div>}<small>{isHost ? 'Demo room · other players can join with this code.' : 'Stay on this page while the host starts the match.'}</small></footer></main>;
}

export function RoomCloseDialog({ kind, onNo, onYes }: { kind: 'close' | 'leave'; onNo: () => void; onYes: () => void }) {
  return <div className="spa-modal-backdrop"><section className="spa-close-dialog" role="dialog" aria-modal="true" aria-labelledby="close-dialog-title"><h2 id="close-dialog-title">{kind === 'close' ? 'Close room?' : 'Leave table?'}</h2><p>{kind === 'close' ? 'Closing the room clears this table code and returns you to setup.' : 'Leaving removes you from this seat and returns you to the join page.'}</p><SlideCloseChoice onSelect={(yes) => yes ? onYes() : onNo()} /></section></div>;
}

function SlideCloseChoice({ onSelect }: { onSelect: (yes: boolean) => void }) {
  const [position, setPosition] = useState(0);
  const [dragging, setDragging] = useState(false);
  const start = useRef<{ x: number; value: number } | null>(null);
  const finish = () => {
    setDragging(false);
    if (position <= -0.45) { onSelect(false); return; }
    if (position >= 0.45) { onSelect(true); return; }
    setPosition(0);
  };
  return <div className="spa-close-slider" role="slider" aria-label="Slide left for No or right for Yes" aria-valuemin={-1} aria-valuemax={1} aria-valuenow={position} onPointerDown={(event) => { event.currentTarget.setPointerCapture(event.pointerId); start.current = { x: event.clientX, value: position }; setDragging(true); }} onPointerMove={(event) => { if (!start.current) return; const travel = Math.max(1, (event.currentTarget.clientWidth - 44) / 2); setPosition(Math.max(-1, Math.min(1, start.current.value + (event.clientX - start.current.x) / travel))); }} onPointerUp={() => { start.current = null; finish(); }} onPointerCancel={() => { start.current = null; setPosition(0); setDragging(false); }}><span className="spa-close-no">No</span><span className="spa-close-yes">Yes</span><span className={`spa-close-knob ${position < -0.08 ? 'no' : position > 0.08 ? 'yes' : ''} ${dragging ? 'dragging' : ''}`} style={{ left: `max(0px, calc(${(position + 1) * 50}% - 22px))` }}>{position < -0.08 ? '‹‹' : position > 0.08 ? '››' : '↔'}</span></div>;
}

function FlowHeader({ title, subtitle, badge, onBack, help = false }: { title: string; subtitle?: string; badge?: string; onBack: () => void; help?: boolean }) {
  return <header className="spa-flow-header"><button className="spa-back" aria-label="Back" onClick={onBack}>‹</button><div><b>{title}</b>{subtitle && <small>{subtitle}</small>}</div>{badge ? <span className="spa-header-badge">{badge}</span> : help ? <button className="spa-help">?</button> : <span className="spa-header-spacer" />}</header>;
}
function SectionTitle({ children }: { children: ReactNode }) { return <h2 className="spa-section-title">{children}</h2>; }
function FormatCard({ title, sub, icon, active, onClick }: { count: number; mode: string; title: string; sub: string; icon: string; active: boolean; onClick: () => void }) { return <button className={`spa-format-card ${active ? 'active' : ''}`} onClick={onClick}><span className="spa-format-icon">{icon}</span><b>{title}</b><small>{sub}</small>{active && <em>ACTIVE</em>}</button>; }
function Option({ title, children }: { title: string; children: ReactNode }) { return <section className="spa-option"><h2>{title}</h2>{children}</section>; }
function Segment({ left, right, value, onChange }: { left: string; right: string; value: boolean; onChange: (value: boolean) => void }) { return <div className="spa-segment"><button className={!value ? 'active' : ''} onClick={() => onChange(false)}>{left}</button><button className={value ? 'active' : ''} onClick={() => onChange(true)}>{right}</button></div>; }
function TargetControl({ value, onChange }: { value: string; onChange: (value: string) => void }) { const target = Math.max(5, Math.min(100, Number(value) || 10)); return <section className="spa-target-panel"><div><h2>Winning Target</h2><label><input type="number" min="1" step="1" value={value} onChange={(event) => onChange(event.target.value)} /> Pts</label></div><div className="spa-target-range"><small>5</small><input aria-label="Winning target" type="range" min="5" max="100" value={target} onChange={(event) => onChange(event.target.value)} /><small>100</small></div></section>; }
function StickyButton({ children, onClick, disabled = false }: { children: ReactNode; onClick: () => void; disabled?: boolean }) { return <footer className="spa-sticky-footer"><button className="spa-sticky-button" disabled={disabled} onClick={onClick}>{children}</button></footer>; }
function Rule({ number, title, children }: { number: string; title: string; children: ReactNode }) { return <article className="spa-rule"><b>{number}</b><span><strong>{title}</strong><small>{children}</small></span></article>; }
