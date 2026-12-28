'use client';

import { FormEvent, useCallback, useEffect, useMemo, useRef, useState } from 'react';
import type { Session } from '@supabase/supabase-js';
import { io, Socket } from 'socket.io-client';
import { supabase } from '@/lib/supabase';
import { CreateTableSetup, JoinTableScreen, ProfileScreen, QuickMatchSetup, RoomCloseDialog, SpaHome, TableLobbyScreen, type SpaPreview } from './spa_screens';

type Player = { id: string; name: string; teamId: number | null; seatIndex: number; cardCount: number; hand: Card[] | null; connected: boolean; score: number };
type Card = { id: string; rank: number; suit: string };
type Play = { playerId: string; playerName: string; card: Card };
type Trick = { trickNumber: number; winnerId: string; winnerName: string; points: number; comboName: string | null; plays: Play[] };
type Board = { boardId: string; playerIds: string[]; phase: string; currentTurnPlayerId: string; trickNumber: number; currentTrick: Play[]; roundTricks: Trick[]; roundResult: { winnerPlayerId: string; winnerTeamId: number; points: number; reason: string } | null; turnReadyAt: number | null; turnEndsAt: number | null };
type Room = { roomCode: string; hostId: string; myPlayerId: string; phase: string; gameMode: string; scoringMode: string; maxPlayers: number; targetScore: number; includeAceOfSpades?: boolean; turnTimerSeconds?: number; roundNumber: number; roundWinnerId: string | null; matchWinnerId: string | null; matchWinnerTeam: number | null; suddenDeath: boolean; teamScores: number[]; roundTeamPoints: number[]; dealIndex: number; dealTotal: number; dealFinalizing: boolean; dealSequenceNumber: number; lastDealtPlayerId: string | null; lastDealtBatchSize: number; players: Player[]; boards: Record<string, Board> | null; currentTrick: Play[]; trickResults: Trick[]; trickNumber: number; turnPlayerId: string | null; turnReadyAt: number | null; shufflerId: string | null; cutterId: string | null; cutCount: number | null };
type AppScreen = 'home' | 'quick' | 'create' | 'join' | 'profile';

const rankLabel = (rank: number) => ({ 14: 'A', 13: 'K', 12: 'Q', 11: 'J' }[rank] ?? String(rank));
const suitLabel = (suit: string) => ({ SPADES: '♠', HEARTS: '♥', CLUBS: '♣', DIAMONDS: '♦' }[suit] ?? '');
const redSuit = (suit: string) => suit === 'HEARTS' || suit === 'DIAMONDS';
const onboardingSlides = [
  { eyebrow: 'A GHANAIAN CLASSIC', title: 'A classic worth sharing.', description: 'Gather around for Spa, a Ghanaian game of cards, tricks, and friendly competition.' },
  { eyebrow: 'YOUR PEOPLE', title: 'Your table. Your people.', description: 'Create a private room, set the winning score, and invite friends to play.' },
  { eyebrow: 'PLAY TOGETHER', title: 'Every phone. One table.', description: 'Bring Android and iPhone players together for the same hand of Spa.' },
];

export default function Home() {
  const [session, setSession] = useState<Session | null>(null);
  const [authReady, setAuthReady] = useState(false);
  const [introReady, setIntroReady] = useState(false);
  const [introStep, setIntroStep] = useState<number | null>(null);
  const [activeTab, setActiveTab] = useState<'home' | 'leaderboard' | 'rules'>('home');
  const [screen, setScreen] = useState<AppScreen>('home');
  const [mode, setMode] = useState<'login' | 'signup'>('login');
  const [email, setEmail] = useState('');
  const [password, setPassword] = useState('');
  const [confirmPassword, setConfirmPassword] = useState('');
  const [displayName, setDisplayName] = useState('');
  const [targetScore, setTargetScore] = useState('10');
  const [playerCount, setPlayerCount] = useState(4);
  const [scoringMode, setScoringMode] = useState('TEAM_2V2');
  const [quickPlayerCount, setQuickPlayerCount] = useState(3);
  const [quickScoringMode, setQuickScoringMode] = useState('INDIVIDUAL');
  const [aiDifficulty, setAiDifficulty] = useState('STREET_PRO');
  const [includeAceOfSpades, setIncludeAceOfSpades] = useState(false);
  const [turnTimerSeconds, setTurnTimerSeconds] = useState(12);
  const [roomCodeInput, setRoomCodeInput] = useState('');
  const [roomPreview, setRoomPreview] = useState<SpaPreview | null>(null);
  const [closeChoice, setCloseChoice] = useState<'close' | 'leave' | null>(null);
  const [room, setRoom] = useState<Room | null>(null);
  const [busy, setBusy] = useState(false);
  const [nowMs, setNowMs] = useState(() => Date.now());
  const [cutChoice, setCutChoice] = useState(17);
  const [notice, setNotice] = useState('');
  const [history, setHistory] = useState<Trick[] | null>(null);
  const [serverConnected, setServerConnected] = useState(false);
  const socketRef = useRef<Socket | null>(null);
  const roomCodeRef = useRef<string | null>(null);

  useEffect(() => {
    if (!supabase) { setAuthReady(true); return; }
    supabase.auth.getSession().then(({ data }) => {
      setSession(data.session);
      setAuthReady(true);
    });
    const { data } = supabase.auth.onAuthStateChange((_event, next) => setSession(next));
    return () => data.subscription.unsubscribe();
  }, []);

  useEffect(() => {
    setIntroStep(window.localStorage.getItem('spa-web-onboarding-complete') === 'true' ? null : -2);
    setIntroReady(true);
  }, []);

  useEffect(() => {
    const saved = window.localStorage.getItem('spa-room-code');
    if (saved) roomCodeRef.current = saved;
  }, []);

  useEffect(() => {
    if (!session?.access_token) return;
    const hostname = window.location.hostname;
    const isLocalHost = hostname === 'localhost' || hostname === '127.0.0.1' ||
      /^10\./.test(hostname) || /^192\.168\./.test(hostname) ||
      /^172\.(1[6-9]|2\d|3[01])\./.test(hostname);
    const serverUrl = process.env.NEXT_PUBLIC_GAME_SERVER_URL ||
      (isLocalHost ? `http://${hostname}:3000` : '');
    if (!serverUrl) {
      setServerConnected(false);
      setNotice('The game server is not configured yet. Add its public URL in Netlify site environment variables.');
      return;
    }
    // Start over polling, then upgrade to WebSocket when the browser/network allows it.
    // Keeping Socket.IO's default transports prevents WebSocket-only network blocks from
    // taking the whole game offline; polling remains a supported real-time fallback.
    const socket = io(serverUrl, {
      auth: { accessToken: session.access_token },
      reconnection: true,
      timeout: 12000,
    });
    socketRef.current = socket;
    socket.on('connect', () => {
      setServerConnected(true);
      const code = roomCodeRef.current;
      if (code) socket.emit('join_room', { roomCode: code }, (response: Ack) => {
        if (response?.ok && response.data?.state) setRoom(response.data.state as Room);
      });
    });
    socket.on('disconnect', () => setServerConnected(false));
    socket.on('room_state', (state: Room) => setRoom(state));
    socket.on('room_closed', ({ roomCode }: { roomCode: string }) => {
      if (roomCodeRef.current !== roomCode) return;
      roomCodeRef.current = null;
      window.localStorage.removeItem('spa-room-code');
      setRoom(null);
      setScreen('join');
      setCloseChoice(null);
      setNotice('The host closed this table. Enter another room code to join.');
    });
    socket.on('connect_error', (error) => { setServerConnected(false); setNotice(error.message || 'Could not connect to the game server.'); });
    return () => { socket.disconnect(); socketRef.current = null; setServerConnected(false); };
  }, [session?.access_token]);

  useEffect(() => {
    const timer = window.setInterval(() => setNowMs(Date.now()), 500);
    return () => window.clearInterval(timer);
  }, []);

  useEffect(() => {
    if (room?.roomCode) {
      roomCodeRef.current = room.roomCode;
      window.localStorage.setItem('spa-room-code', room.roomCode);
    }
  }, [room?.roomCode]);

  const player = useMemo(() => room?.players.find((entry) => entry.id === room.myPlayerId), [room]);
  const myBoard = useMemo(() => {
    if (!room?.boards) return null;
    return Object.values(room.boards).find((board) => board.playerIds.includes(room.myPlayerId)) ?? null;
  }, [room]);
  const otherBoard = useMemo(() => {
    if (!room?.boards) return null;
    return Object.values(room.boards).find((board) => board.boardId !== myBoard?.boardId) ?? null;
  }, [room, myBoard]);
  const watching = myBoard?.phase === 'WAITING_FOR_OTHER_BOARD';
  const displayBoard = watching && otherBoard?.phase !== 'WAITING_FOR_OTHER_BOARD' ? otherBoard : myBoard;
  const hand = !watching ? player?.hand ?? [] : [];
  const myTurn = Boolean(myBoard && myBoard.phase === 'TRICK_PLAY' && myBoard.currentTurnPlayerId === room?.myPlayerId && myBoard.turnReadyAt == null);

  const emit = useCallback(async (event: string, payload: Record<string, unknown> = {}) => {
    const socket = socketRef.current;
    if (!socket?.connected) throw new Error('The game server is disconnected.');
    return await new Promise<Ack>((resolve, reject) => {
      socket.timeout(12000).emit(event, payload, (error: Error | null, response: Ack) => {
        if (error) reject(new Error('The server did not respond in time.'));
        else if (!response?.ok) reject(new Error(response?.error?.message ?? 'The action failed.'));
        else resolve(response);
      });
    });
  }, []);

  async function run(action: () => Promise<unknown>) {
    setBusy(true); setNotice('');
    try { await action(); } catch (error) { setNotice(error instanceof Error ? error.message : 'Something went wrong.'); }
    finally { setBusy(false); }
  }

  async function authSubmit(event: FormEvent) {
    event.preventDefault();
    const client = supabase;
    if (!client) { setNotice('Set the Supabase URL and publishable key in the web environment.'); return; }
    if (mode === 'signup' && password !== confirmPassword) { setNotice('Your passwords do not match.'); return; }
    await run(async () => {
      const result = mode === 'signup'
        ? await client.auth.signUp({ email, password, options: { data: { display_name: displayName } } })
        : await client.auth.signInWithPassword({ email, password });
      if (result.error) throw result.error;
      if (mode === 'signup' && !result.data.session) setNotice('Check your email to confirm your account, then sign in.');
    });
  }

  async function googleSignIn() {
    const client = supabase;
    if (!client) { setNotice('Set the Supabase URL and publishable key in the web environment.'); return; }
    await run(async () => {
      const { error } = await client.auth.signInWithOAuth({ provider: 'google', options: { redirectTo: window.location.origin } });
      if (error) throw error;
    });
  }

  async function createRoom() {
    const result = await emit('create_room', { targetScore: Number(targetScore), maxPlayers: playerCount, scoringMode: playerCount === 4 ? scoringMode : 'INDIVIDUAL', includeAceOfSpades, turnTimerSeconds });
    if (result.data?.state) setRoom(result.data.state as Room);
  }
  async function quickMatch() {
    const result = await emit('quick_match_ai', { targetScore: Number(targetScore), playerCount: quickPlayerCount, scoringMode: quickPlayerCount === 4 ? quickScoringMode : 'INDIVIDUAL', aiDifficulty, includeAceOfSpades });
    if (result.data?.state) setRoom(result.data.state as Room);
  }
  function finishOnboarding() {
    window.localStorage.setItem('spa-web-onboarding-complete', 'true');
    setIntroStep(null);
  }
  async function searchRoom() {
    setRoomPreview(null);
    const result = await emit('preview_room', { roomCode: roomCodeInput.trim().toUpperCase() });
    if (result.data?.preview) setRoomPreview(result.data.preview as SpaPreview);
  }
  async function joinRoom() {
    const result = await emit('join_room', { roomCode: (roomPreview?.roomCode ?? roomCodeInput).trim().toUpperCase() });
    if (result.data?.state) setRoom(result.data.state as Room);
  }

  async function exitRoom() {
    if (!room) return;
    const isHost = room.hostId === room.myPlayerId;
    await emit(isHost ? 'close_room' : 'leave_room', { roomCode: room.roomCode });
    roomCodeRef.current = null;
    window.localStorage.removeItem('spa-room-code');
    setRoom(null);
    setCloseChoice(null);
    setScreen(isHost ? 'create' : 'join');
  }
  async function pasteRoomCode() {
    try {
      const pasted = await navigator.clipboard.readText();
      setRoomCodeInput(pasted.replace(/[^a-z0-9]/gi, '').slice(0, 5).toUpperCase());
      setRoomPreview(null);
      setNotice('');
    } catch {
      setNotice('Clipboard access is unavailable. Type the room code instead.');
    }
  }

  if (!authReady || (!session && !introReady)) return <main className="center"><div className="loader" /><p>Preparing your table…</p></main>;
  if (!session && introStep !== null) return introStep === -2 ? <main className="intro-page">
    <div className="intro-brand"><SpaLogo /><span><b>SPA</b><small>GHANAIAN CARD GAME</small></span></div>
    <div className="welcome-art" aria-hidden="true"><div className="glow-orb" /><div className="welcome-playing-card card-back">♠</div><div className="welcome-playing-card card-left"><b>Q</b><span>♥</span></div><div className="welcome-playing-card card-right"><b>A</b><span>♣</span></div><div className="welcome-playing-card card-front"><b>6</b><span>♠</span></div></div>
    <div className="intro-copy"><p className="eyebrow">GHANAIAN SPA · PLAY TOGETHER</p><h1>Welcome to Spa</h1><p>The Ghanaian card game, ready to play with your people.</p></div>
    <button className="continue-button" onClick={() => setIntroStep(0)}>Continue <span>→</span></button>
  </main> : <main className="intro-page onboarding-page">
    <div className="onboarding-top"><div className="progress-bars">{[0, 1, 2].map((step) => <i key={step} className={step <= introStep ? 'filled' : ''} />)}</div><button className="text-button" onClick={finishOnboarding}>Skip</button></div>
    <p className="step-count">{introStep + 1} / 3</p>
    <div className="onboarding-content"><div className="onboarding-art" aria-hidden="true"><span className="art-orbit orbit-one" /><span className="art-orbit orbit-two" /><div className="onboarding-card card-back">♠</div><div className="onboarding-card card-left"><b>Q</b><span>♥</span></div><div className="onboarding-card card-right"><b>A</b><span>♣</span></div><div className="onboarding-card card-front"><b>{introStep === 0 ? '6' : introStep === 1 ? 'K' : '7'}</b><span>{introStep === 0 ? '♠' : introStep === 1 ? '♦' : '♥'}</span></div></div><p className="eyebrow">{onboardingSlides[introStep]?.eyebrow}</p><h1>{onboardingSlides[introStep]?.title}</h1><p>{onboardingSlides[introStep]?.description}</p></div>
    <button className="continue-button" onClick={() => introStep === 2 ? finishOnboarding() : setIntroStep(introStep + 1)}>{introStep === 2 ? 'Continue' : 'Next'} <span>→</span></button>
  </main>;

  if (!session) return <main className="auth-page"><section className="auth-card">
    <div className="auth-art"><div className="auth-art-card auth-card-one">Q<span>♥</span></div><div className="auth-art-card auth-card-two">A<span>♠</span></div><div className="auth-art-card auth-card-three">K<span>♦</span></div></div>
    <div className="auth-brand"><SpaLogo /><span><b>SPA</b><small>GHANAIAN CARD GAME</small></span></div>
    <p className="eyebrow">YOUR PEOPLE. YOUR TABLE.</p><h1>{mode === 'login' ? 'Welcome back.' : 'Make it your table.'}</h1>
    <p className="muted">{mode === 'login' ? 'Log in to get back to your Spa table.' : 'Create a player profile and keep your name with you.'}</p>
    <button className="google" onClick={() => void googleSignIn()} disabled={busy}><b className="google-g">G</b>Continue with Google</button>
    <div className="divider"><span>or use email</span></div>
    <form onSubmit={(event) => void authSubmit(event)} className="form">
      {mode === 'signup' && <label>Player name<input required minLength={2} maxLength={32} autoComplete="name" value={displayName} onChange={(event) => setDisplayName(event.target.value)} /></label>}
      <label>Email address<input required type="email" autoComplete="email" value={email} onChange={(event) => setEmail(event.target.value)} /></label>
      <label>Password<input required type="password" minLength={mode === 'signup' ? 8 : 1} autoComplete={mode === 'login' ? 'current-password' : 'new-password'} value={password} onChange={(event) => setPassword(event.target.value)} /></label>
      {mode === 'signup' && <label>Confirm password<input required type="password" minLength={8} autoComplete="new-password" value={confirmPassword} onChange={(event) => setConfirmPassword(event.target.value)} /></label>}
      <button className="primary" disabled={busy}>{busy ? 'Please wait…' : mode === 'login' ? 'Log in' : 'Create account'}</button>
    </form>
    <button className="text-button" onClick={() => { setMode(mode === 'login' ? 'signup' : 'login'); setNotice(''); }}>{mode === 'login' ? 'New here? Create an account' : 'Already have an account? Log in'}</button>
    {notice && <p className="notice">{notice}</p>}
  </section></main>;

  if (!room && screen === 'quick') return <QuickMatchSetup
    playerCount={quickPlayerCount} setPlayerCount={setQuickPlayerCount}
    scoringMode={quickScoringMode} setScoringMode={setQuickScoringMode}
    difficulty={aiDifficulty} setDifficulty={setAiDifficulty}
    includeAce={includeAceOfSpades} setIncludeAce={setIncludeAceOfSpades}
    target={targetScore} setTarget={setTargetScore}
    disabled={!serverConnected} connected={serverConnected} busy={busy} notice={notice}
    onBack={() => { setScreen('home'); setNotice(''); }}
    onPlay={() => void run(quickMatch)}
  />;

  if (!room && screen === 'create') return <CreateTableSetup
    playerCount={playerCount} setPlayerCount={setPlayerCount}
    scoringMode={scoringMode} setScoringMode={setScoringMode}
    includeAce={includeAceOfSpades} setIncludeAce={setIncludeAceOfSpades}
    target={targetScore} setTarget={setTargetScore}
    timer={turnTimerSeconds} setTimer={setTurnTimerSeconds}
    disabled={!serverConnected} busy={busy} notice={notice}
    onBack={() => { setScreen('home'); setNotice(''); }}
    onCreate={() => void run(createRoom)}
  />;

  if (!room && screen === 'join') return <JoinTableScreen
    code={roomCodeInput}
    setCode={(code) => { setRoomCodeInput(code); setRoomPreview(null); setNotice(''); }}
    preview={roomPreview} busy={busy} connected={serverConnected} notice={notice}
    onBack={() => { setScreen('home'); setRoomPreview(null); setNotice(''); }}
    onPaste={() => void pasteRoomCode()}
    onSearch={() => void run(searchRoom)}
    onConnect={() => void run(joinRoom)}
  />;

  if (!room && screen === 'profile') return <ProfileScreen
    name={(session.user.user_metadata?.display_name ?? 'Spa Player').toString()}
    email={session.user.email ?? ''}
    onBack={() => setScreen('home')}
    onSignOut={() => { setScreen('home'); void supabase?.auth.signOut(); }}
  />;

  if (!room) return <SpaHome
    name={(session.user.user_metadata?.display_name ?? session.user.email?.split('@')[0] ?? 'Spa Player').toString()}
    email={session.user.email ?? ''}
    notice={notice}
    tab={activeTab}
    onTab={setActiveTab}
    onOpen={setScreen}
    connected={serverConnected}
  />;

  if (room.phase === 'WAITING_FOR_PLAYERS') return <>
    <TableLobbyScreen
      room={room}
      busy={busy}
      notice={notice}
      onBack={() => setCloseChoice(room.hostId === room.myPlayerId ? 'close' : 'leave')}
      onStart={() => void run(() => emit('start_room', { roomCode: room.roomCode }))}
      onMode={(mode) => void run(() => emit('set_scoring_mode', { roomCode: room.roomCode, scoringMode: mode }))}
      onSeat={(seatIndex) => void run(() => emit('choose_seat', { roomCode: room.roomCode, seatIndex }))}
    />
    {closeChoice && <RoomCloseDialog
      kind={closeChoice}
      onNo={() => setCloseChoice(null)}
      onYes={() => void run(exitRoom)}
    />}
  </>;
  const teamGame = room.scoringMode === 'TEAM_2V2';
  const phase = room.phase;
  const ended = phase === 'ROUND_OVER' || phase === 'MATCH_OVER';
  const spectator = watching && otherBoard?.phase !== 'WAITING_FOR_OTHER_BOARD';
  const currentTrick = displayBoard?.currentTrick ?? room.currentTrick ?? [];
  const results = displayBoard?.roundTricks ?? room.trickResults ?? [];
  const latest = results.at(-1);
  const resolving = (displayBoard?.phase ?? phase) === 'TRICK_RESOLVING';
  const visibleTrick = currentTrick.length > 0 ? currentTrick : resolving ? latest?.plays ?? [] : [];
  const visibleHistory = resolving && results.length > 0 ? results.slice(0, -1) : results;
  const tablePlays = [...visibleHistory.flatMap((trick) => trick.plays), ...visibleTrick];
  const playsByPlayer = new Map<string, Play[]>();
  for (const play of tablePlays) playsByPlayer.set(play.playerId, [...(playsByPlayer.get(play.playerId) ?? []), play]);
  const activePlay = resolving
    ? latest?.plays.find((play) => play.playerId === latest.winnerId) ?? visibleTrick.at(-1)
    : visibleTrick.at(-1) ?? latest?.plays.at(-1);
  const tablePlayers = (displayBoard
    ? displayBoard.playerIds.map((id) => room.players.find((entry) => entry.id === id)).filter((entry): entry is Player => Boolean(entry))
    : [...room.players].sort((first, second) => first.seatIndex - second.seatIndex));
  const seatAnchorId = displayBoard && !displayBoard.playerIds.includes(room.myPlayerId)
    ? displayBoard.playerIds[0]
    : room.myPlayerId;
  const trickNum = displayBoard?.trickNumber ?? room.trickNumber;
  const targetPassed = phase === 'MATCH_OVER';
  const points = room.roundTeamPoints ?? [0, 0];

  if (['SHUFFLING', 'CUT_DECK', 'CUTTING_DECK', 'REASSEMBLE_DECK', 'REASSEMBLING_DECK', 'DEALING_CARDS'].includes(phase)) {
    return <main className="game-page">
      <header className="topbar"><div className="brand-inline"><span>♠</span> SPA <small>ROOM {room.roomCode}</small></div><button className="text-button" onClick={() => { setRoom(null); roomCodeRef.current = null; window.localStorage.removeItem('spa-room-code'); }}>Leave table</button></header>
      <section className="lobby-card room-lobby">
        <p className="eyebrow">ROUND {room.roundNumber + 1} · TABLE PREPARATION</p>
        {phase === 'SHUFFLING' && <><ShuffleAnimation /><h1>{nameOf(room, room.shufflerId)} is shuffling</h1><p className="muted">Riffle-shuffling the deck for 10 seconds before the cut.</p></>}
        {phase === 'CUT_DECK' && <><h1>Cut the deck</h1><p className="muted">{nameOf(room, room.cutterId)} may tap the stack or lift a packet from the top.</p>{room.cutterId === room.myPlayerId ? <div className="cut-panel"><div className="cut-packets"><span>{cutChoice} lifted</span><span>{35 - cutChoice} remaining</span></div><input aria-label="Cards to remove from the top" type="range" min="1" max="34" value={cutChoice} onChange={(event) => setCutChoice(Number(event.target.value))} /><div className="action-row"><button className="secondary" disabled={busy} onClick={() => void run(() => emit('cut_deck', { roomCode: room.roomCode, cutCount: null }))}>Tap · no cut</button><button className="primary" disabled={busy} onClick={() => void run(() => emit('cut_deck', { roomCode: room.roomCode, cutCount: cutChoice }))}>Lift {cutChoice} cards</button></div></div> : <div className="banner">Waiting for {nameOf(room, room.cutterId)} to cut.</div>}</>}
        {phase === 'CUTTING_DECK' && <><h1>Packet lifted</h1><div className="packet packet-small"><b>{room.cutCount}</b><span>lifted from top</span></div><div className="packet packet-large"><b>{35 - (room.cutCount ?? 0)}</b><span>remaining packet</span></div><p className="muted">The cut is being shown to the table.</p></>}
        {phase === 'REASSEMBLE_DECK' && <><h1>Put the packets together</h1><p className="muted">The remaining cards go back on top of the lifted packet.</p><DeckReassemblyAnimation cutCount={room.cutCount} />{room.shufflerId === room.myPlayerId ? <button className="primary" disabled={busy} onClick={() => void run(() => emit('reassemble_deck', { roomCode: room.roomCode }))}>Place remaining packet on top</button> : <div className="banner">Waiting for {nameOf(room, room.shufflerId)}.</div>}</>}
        {phase === 'REASSEMBLING_DECK' && <><h1>Putting the deck together</h1><DeckReassemblyAnimation cutCount={room.cutCount} moving /><p className="muted">{nameOf(room, room.shufflerId)} places the remaining packet on top.</p></>}
        {phase === 'DEALING_CARDS' && <><h1>Dealing around the table</h1><DealAnimation room={room} />{teamGame && <p className="muted">The same shuffled deck is shared across both tables.</p>}</>}
        {notice && <p className="notice">{notice}</p>}
      </section>
    </main>;
  }

  return <main className="game-page">
    <header className="topbar"><div className="brand-inline"><span>♠</span> SPA <small>ROOM {room.roomCode}</small></div><button className="text-button" onClick={() => { setRoom(null); roomCodeRef.current = null; window.localStorage.removeItem('spa-room-code'); }}>Leave table</button></header>
    {phase === 'WAITING_FOR_PLAYERS' ? <section className="lobby-card room-lobby"><p className="eyebrow">ROOM CODE</p><h1 className="room-code">{room.roomCode}</h1><p className="muted">Share this code with the other players.</p>
      <div className="player-list">{room.players.map((entry) => <div className="player-row" key={entry.id}><span className="seat">{entry.seatIndex + 1}</span><span>{entry.name}{entry.id === room.myPlayerId ? ' · You' : ''}</span><span className={entry.connected ? 'online-dot' : 'offline-dot'} /></div>)}</div>
      {room.maxPlayers === 4 && <div className="segmented"><button disabled={busy || room.hostId !== room.myPlayerId} className={room.scoringMode === 'INDIVIDUAL' ? 'selected' : ''} onClick={() => void run(() => emit('set_scoring_mode', { roomCode: room.roomCode, scoringMode: 'INDIVIDUAL' }))}>1 vs 3</button><button disabled={busy || room.hostId !== room.myPlayerId} className={room.scoringMode === 'TEAM_2V2' ? 'selected' : ''} onClick={() => void run(() => emit('set_scoring_mode', { roomCode: room.roomCode, scoringMode: 'TEAM_2V2' }))}>2 vs 2</button></div>}
      {room.maxPlayers === 4 && <div className="seat-grid">{Array.from({ length: 4 }, (_, seat) => { const seated = room.players.find((entry) => entry.seatIndex === seat); return <button key={seat} disabled={busy || Boolean(seated)} onClick={() => void run(() => emit('choose_seat', { roomCode: room.roomCode, seatIndex: seat }))}>{['North', 'East', 'South', 'West'][seat]}<b>{seated?.name ?? 'Open seat'}</b></button>; })}</div>}
      {room.hostId === room.myPlayerId && room.players.length === room.maxPlayers && <button className="primary" disabled={busy} onClick={() => void run(() => emit('start_room', { roomCode: room.roomCode }))}>Start game</button>}
      {room.hostId !== room.myPlayerId && <p className="muted">Waiting for the host to start the game when every seat is filled.</p>}
      {notice && <p className="notice">{notice}</p>}
    </section> : <>
      <section className="score-strip">
        {teamGame ? <><Score team="A" value={room.teamScores?.[0] ?? 0} active={player?.teamId === 0} names={room.players.filter((p) => p.teamId === 0).map((p) => p.name).join(' & ')} /><span className="versus">VS</span><Score team="B" value={room.teamScores?.[1] ?? 0} active={player?.teamId === 1} names={room.players.filter((p) => p.teamId === 1).map((p) => p.name).join(' & ')} /></> : room.players.map((entry) => <Score key={entry.id} team={entry.name} value={entry.score} active={entry.id === room.myPlayerId} names={entry.id === room.myPlayerId ? 'You' : ''} />)}
        <span className="target">TARGET {room.targetScore}</span>
      </section>
      {teamGame && otherBoard && <div className="partner-pill">{watching ? 'Your table finished · ' : ''}Partner’s table: {otherBoard.phase === 'WAITING_FOR_OTHER_BOARD' ? 'Complete' : `Trick ${otherBoard.trickNumber}/5`}</div>}
      {spectator && <div className="banner">Your table finished! Watching the other table. Unplayed hands are hidden.</div>}
      {watching && !spectator && <div className="banner quiet">Both tables are complete.</div>}
      {phase === 'SHUFFLING' && <div className="shuffle-stage"><ShuffleAnimation /><strong>{nameOf(room, room.shufflerId)} is shuffling</strong><span>Riffle-shuffling the deck for the next round</span></div>}
      {phase === 'CUT_DECK' && <div className="banner">{nameOf(room, room.cutterId)} is choosing the cut.</div>}
      {phase === 'REASSEMBLE_DECK' && <div className="deal-stage"><DeckReassemblyAnimation cutCount={room.cutCount} />{room.shufflerId === room.myPlayerId ? <button className="primary action" disabled={busy} onClick={() => void run(() => emit('reassemble_deck', { roomCode: room.roomCode }))}>Place the remaining packet on top</button> : <p>{nameOf(room, room.shufflerId)} is about to put the packets together.</p>}</div>}
      {phase === 'CUT_DECK' && room.cutterId === room.myPlayerId && <div className="cut-panel"><div className="cut-packets"><span>{cutChoice} cards lifted</span><span>{35 - cutChoice} cards remain</span></div><input aria-label="Cards to remove from the top" type="range" min="1" max="34" value={cutChoice} onChange={(event) => setCutChoice(Number(event.target.value))} /><div className="action-row"><button className="secondary" disabled={busy} onClick={() => void run(() => emit('cut_deck', { roomCode: room.roomCode, cutCount: null }))}>Tap · no cut</button><button className="primary" disabled={busy} onClick={() => void run(() => emit('cut_deck', { roomCode: room.roomCode, cutCount: cutChoice }))}>Lift {cutChoice} cards</button></div></div>}
      {phase === 'CUTTING_DECK' && <div className="deal-stage"><div className="packet packet-small"><b>{room.cutCount}</b><span>lifted</span></div><div className="packet packet-large"><b>{35 - (room.cutCount ?? 0)}</b><span>remaining packet</span></div><p>The top packet has been lifted from the deck.</p></div>}
      {phase === 'REASSEMBLING_DECK' && <div className="deal-stage"><DeckReassemblyAnimation cutCount={room.cutCount} moving /><p>{nameOf(room, room.shufflerId)} places the remaining packet on top.</p></div>}
      {phase === 'DEALING_CARDS' && <div className="deal-stage"><DealAnimation room={room} /></div>}
      {ended ? <section className="summary">
        <h1>{targetPassed ? teamGame ? `Team ${String.fromCharCode(65 + (room.matchWinnerTeam ?? 0))} wins!` : `${nameOf(room, room.matchWinnerId)} wins!` : teamGame ? 'Both tables complete' : 'Round complete'}</h1>
        {teamGame && room.boards && <div className="result-grid">{Object.values(room.boards).map((board) => <article className="result-card" key={board.boardId}><b>{board.boardId.replace('_', ' ')}</b><strong>Team {String.fromCharCode(65 + (board.roundResult?.winnerTeamId ?? 0))} +{board.roundResult?.points ?? 0}</strong><span>{board.roundResult?.reason}</span><button className="text-button" onClick={() => setHistory(board.roundTricks)}>Review played cards</button></article>)}</div>}
        {teamGame && <p className="round-points">Round points · Team A +{points[0] ?? 0} · Team B +{points[1] ?? 0}</p>}
        {room.suddenDeath && !targetPassed && <p className="notice">Exact tie at the target · sudden-death round next.</p>}
        {targetPassed ? <button className="primary" onClick={() => { setRoom(null); roomCodeRef.current = null; window.localStorage.removeItem('spa-room-code'); }}>Back to table selection</button> : room.roundWinnerId === room.myPlayerId && <button className="primary" disabled={busy} onClick={() => void run(() => emit('start_next_round', { roomCode: room.roomCode }))}>Shuffle and deal next round</button>}
      </section> : displayBoard ? <>
        <section className="felt-table">
          <div className="table-head"><span>{displayBoard.boardId === 'BOARD_1' ? 'TABLE 1' : 'TABLE 2'} · TRICK {trickNum}/5</span>{displayBoard.turnEndsAt && <span className="timer">{Math.max(0, Math.ceil((displayBoard.turnEndsAt - nowMs) / 1000))}s</span>}<button className="text-button" onClick={() => setHistory(results)}>History · {results.length}</button></div>
          {results.length > 0 && <div className="trick-piles">{results.map((trick) => <button key={trick.trickNumber} onClick={() => setHistory(results)}><small>T{trick.trickNumber}</small><span>{trick.plays.map((play) => `${rankLabel(play.card.rank)}${suitLabel(play.card.suit)}`).join(' ')}</span></button>)}</div>}
          <div className={`table-players seat-count-${tablePlayers.length}`}>
            {tablePlayers.map((entry) => {
              const direction = tableSeatDirection(tablePlayers, entry.id, seatAnchorId);
              const playerPlays = playsByPlayer.get(entry.id) ?? [];
              const active = displayBoard.phase === 'TRICK_PLAY' && displayBoard.currentTurnPlayerId === entry.id && displayBoard.turnReadyAt == null;
              return <div className={`played-seat seat-${direction}`} key={entry.id}>
                <div className={`player-label ${active ? 'turn' : ''}`}>{entry.name}{entry.id === room.myPlayerId ? ' · YOU' : ''}{active ? ' · TURN' : ''}<small>{playerPlays.length} played</small></div>
                <div className={`played-stack ${direction === 'east' || direction === 'west' ? 'side' : ''} ${playerPlays.length === 0 ? 'empty' : ''}`}>
                  {playerPlays.length === 0
                    ? <span className="played-placeholder" aria-label={`${entry.name}'s played cards`} />
                    : playerPlays.map((play, index) => <CardView key={play.card.id} card={play.card} direction={direction} active={play.card.id === activePlay?.card.id} dim={resolving && play.card.id !== activePlay?.card.id} index={index} total={playerPlays.length} />)}
                </div>
              </div>;
            })}
          </div>
          <p className="table-caption">{displayBoard.phase === 'TRICK_RESOLVING' ? `${latest?.winnerName ?? 'Player'} wins the trick` : displayBoard.turnReadyAt != null ? 'Card flying to the middle · next play in 2 seconds' : myTurn ? 'Your turn · choose a card' : `${nameOf(room, displayBoard.currentTurnPlayerId)} is playing`}</p>
        </section>
        {!watching && <section className="hand-section"><div className="hand-title">YOUR HAND <span>{hand.length} cards</span></div><div className="hand">{hand.map((card) => <button key={card.id} className={`card ${redSuit(card.suit) ? 'red' : ''} ${!myTurn || busy ? 'disabled' : ''}`} disabled={!myTurn || busy} onClick={() => void run(() => emit('play_card', { roomCode: room.roomCode, cardId: card.id, ...(teamGame ? { boardId: myBoard?.boardId } : {}) }))}><b>{rankLabel(card.rank)}</b><span>{suitLabel(card.suit)}</span><small>{suitLabel(card.suit)}</small></button>)}</div></section>}
      </> : <>
        <section className="felt-table">
          <div className="table-head"><span>ROUND {room.roundNumber} · TRICK {room.trickNumber}/5</span><button className="text-button" onClick={() => setHistory(room.trickResults ?? [])}>History · {room.trickResults?.length ?? 0}</button></div>
          {room.trickResults?.length > 0 && <div className="trick-piles">{room.trickResults.map((trick) => <button key={trick.trickNumber} onClick={() => setHistory(room.trickResults)}><small>T{trick.trickNumber}</small><span>{trick.plays.map((play) => `${rankLabel(play.card.rank)}${suitLabel(play.card.suit)}`).join(' ')}</span></button>)}</div>}
          <div className={`table-players seat-count-${tablePlayers.length}`}>
            {tablePlayers.map((entry) => {
              const direction = tableSeatDirection(tablePlayers, entry.id, seatAnchorId);
              const playerPlays = playsByPlayer.get(entry.id) ?? [];
              const active = room.turnPlayerId === entry.id && room.turnReadyAt == null;
              return <div className={`played-seat seat-${direction}`} key={entry.id}>
                <div className={`player-label ${active ? 'turn' : ''}`}>{entry.name}{entry.id === room.myPlayerId ? ' · YOU' : ''}{active ? ' · TURN' : ''}<small>{playerPlays.length} played</small></div>
                <div className={`played-stack ${direction === 'east' || direction === 'west' ? 'side' : ''} ${playerPlays.length === 0 ? 'empty' : ''}`}>
                  {playerPlays.length === 0
                    ? <span className="played-placeholder" aria-label={`${entry.name}'s played cards`} />
                    : playerPlays.map((play, index) => <CardView key={play.card.id} card={play.card} direction={direction} active={play.card.id === activePlay?.card.id} dim={resolving && play.card.id !== activePlay?.card.id} index={index} total={playerPlays.length} />)}
                </div>
              </div>;
            })}
          </div>
          <p className="table-caption">{room.phase === 'TRICK_RESOLVING' ? `${room.trickResults.at(-1)?.winnerName ?? 'Player'} wins the trick` : room.turnReadyAt != null ? 'Card flying to the middle · next play in 2 seconds' : room.turnPlayerId === room.myPlayerId ? 'Your turn · choose a card' : `${nameOf(room, room.turnPlayerId)} is playing`}</p>
        </section>
        <section className="hand-section"><div className="hand-title">YOUR HAND <span>{hand.length} cards</span></div><div className="hand">{hand.map((card) => <button key={card.id} className={`card ${redSuit(card.suit) ? 'red' : ''} ${room.turnPlayerId !== room.myPlayerId || room.turnReadyAt != null || busy ? 'disabled' : ''}`} disabled={room.turnPlayerId !== room.myPlayerId || room.turnReadyAt != null || busy} onClick={() => void run(() => emit('play_card', { roomCode: room.roomCode, cardId: card.id }))}><b>{rankLabel(card.rank)}</b><span>{suitLabel(card.suit)}</span><small>{suitLabel(card.suit)}</small></button>)}</div></section>
      </>}
    </>}
    {notice && <p className="notice toast">{notice}</p>}
    {history && <div className="modal-backdrop" onClick={() => setHistory(null)}><section className="history-modal" onClick={(event) => event.stopPropagation()}><button className="close" onClick={() => setHistory(null)}>×</button><h2>Played cards</h2>{history.map((trick) => <article key={trick.trickNumber}><strong>Trick {trick.trickNumber} · {trick.winnerName} won</strong>{trick.plays.map((play) => <p key={play.playerId}>{play.playerName}<span>{rankLabel(play.card.rank)}{suitLabel(play.card.suit)}</span></p>)}</article>)}</section></div>}
  </main>;
}

function nameOf(room: Room, id: string | null) { return room.players.find((entry) => entry.id === id)?.name ?? 'Player'; }

function SpaLogo() {
  return <span className="spa-logo" aria-hidden="true"><i>♠</i><i>♥</i><i>♦</i></span>;
}

function ShuffleAnimation() {
  return <div className="shuffle-scene" role="img" aria-label="Cards are being riffle-shuffled">
    <span className="shuffle-glow" />
    <div className="shuffle-stack shuffle-stack-left"><span>♠</span></div>
    <div className="shuffle-stack shuffle-stack-right"><span>♥</span></div>
    <div className="shuffle-flight-cards">{Array.from({ length: 12 }, (_, index) => <i key={index} className={`shuffle-flight-card ${index % 2 === 0 ? 'from-left' : 'from-right'}`} style={{ animationDelay: `${index * 90}ms` }} />)}</div>
    <span className="shuffle-spark spark-left">✦</span><span className="shuffle-spark spark-right">✧</span>
  </div>;
}

function DeckReassemblyAnimation({ cutCount, moving = false }: { cutCount: number | null; moving?: boolean }) {
  const liftedCount = cutCount ?? 0;
  const remainingCount = 35 - liftedCount;
  return <div className={`reassembly-scene ${moving ? 'is-moving' : 'is-ready'}`} role="img" aria-label={`${remainingCount} remaining cards are placed on top of ${liftedCount} lifted cards`}>
    <span className="reassembly-glow" />
    <div className="reassembly-packet lifted-packet"><span className="packet-stamp">{liftedCount} cards · lifted</span></div>
    <div className="reassembly-packet remaining-packet"><span className="packet-stamp">{remainingCount} cards · remaining</span></div>
  </div>;
}

function DealAnimation({ room }: { room: Room }) {
  const recipient = room.players.find((entry) => entry.id === room.lastDealtPlayerId) ?? null;
  const batchSize = recipient ? room.lastDealtBatchSize : 0;
  const direction = recipient ? seatDirection(room, recipient.id) : 'north';
  const packetNumber = Math.min(room.dealIndex, room.dealTotal);
  const progress = room.dealTotal > 0 ? Math.min(100, (packetNumber / room.dealTotal) * 100) : 0;
  const remainingDeckLayers = Math.max(2, 8 - Math.ceil(progress / 20));

  return <section className="live-deal" aria-live="polite" aria-label="Cards being dealt to every player">
    <div className="deal-table-scene">
      <div className="deal-table-felt" />
      {room.players.map((entry) => {
        const seat = seatDirection(room, entry.id);
        const isRecipient = recipient?.id === entry.id;
        const shownCards = Math.min(entry.cardCount, 5);
        return <div key={entry.id} className={`deal-seat seat-${seat} ${isRecipient ? 'is-recipient' : ''}`}>
          <span className="deal-avatar">{entry.id === room.myPlayerId ? 'YOU' : entry.name.slice(0, 1).toUpperCase()}</span>
          <span className="deal-seat-copy"><b>{entry.id === room.myPlayerId ? 'You' : entry.name}</b><small>{entry.cardCount} {entry.cardCount === 1 ? 'card' : 'cards'}</small></span>
          <span className="deal-hand-backs" aria-hidden="true">{Array.from({ length: shownCards }, (_, index) => <i key={index} style={{ left: `${index * 7}px` }} />)}</span>
        </div>;
      })}
      <div className="deal-center-deck" aria-label="Center deck">
        <div className="deal-deck-layers" aria-hidden="true">{Array.from({ length: remainingDeckLayers }, (_, index) => <i key={index} style={{ transform: `translate(${index * 1.6}px, ${-index * 1.6}px) rotate(${index * 1.2}deg)` }} />)}</div>
        <small>SPA DECK</small>
      </div>
      {recipient && batchSize > 0 && <div key={room.dealSequenceNumber} className={`deal-flight to-${direction}`} aria-hidden="true">
        {Array.from({ length: batchSize }, (_, index) => <i key={index} className="deal-flight-card" style={{ animationDelay: `${index * 85}ms` }} />)}
      </div>}
    </div>
    <div className="deal-status">
      <div className="deal-status-copy"><b>{room.dealFinalizing ? 'Deal complete' : recipient ? `${recipient.id === room.myPlayerId ? 'You' : recipient.name} receives ${batchSize} cards` : 'The first packet is ready'}</b><span>{room.dealFinalizing ? 'The cards are settling into each hand…' : `Packet ${packetNumber} of ${room.dealTotal}`}</span></div>
      <div className="deal-progress-track" role="progressbar" aria-label="Dealing progress" aria-valuemin={0} aria-valuemax={100} aria-valuenow={Math.round(progress)}><i style={{ width: `${progress}%` }} /></div>
    </div>
  </section>;
}

function tableSeatDirection(players: Player[], playerId: string, anchorId: string): 'north' | 'east' | 'south' | 'west' {
  const playerIndex = players.findIndex((entry) => entry.id === playerId);
  const anchorIndex = players.findIndex((entry) => entry.id === anchorId);
  if (playerIndex < 0 || anchorIndex < 0) return 'north';
  const relativeSeat = (playerIndex - anchorIndex + players.length) % players.length;
  if (relativeSeat === 0) return 'south';
  if (players.length === 2) return 'north';
  if (players.length === 3) return relativeSeat === 1 ? 'west' : 'east';
  return (['south', 'west', 'north', 'east'][relativeSeat] ?? 'north') as 'north' | 'east' | 'south' | 'west';
}

function seatDirection(room: Room, playerId: string): 'north' | 'east' | 'south' | 'west' {
  return tableSeatDirection([...room.players].sort((first, second) => first.seatIndex - second.seatIndex), playerId, room.myPlayerId);
}

function Score({ team, value, active, names }: { team: string; value: number; active: boolean; names: string }) {
  return <div className={`score ${active ? 'active' : ''}`}><b>{teamGameLabel(team)}</b>{names && <small>{names}</small>}<strong>{value}</strong></div>;
}
function teamGameLabel(team: string) { return team === 'A' || team === 'B' ? `TEAM ${team}` : team; }
function CardView({ card, direction, active, dim, index, total }: { card: Card; direction: 'north' | 'east' | 'south' | 'west'; active: boolean; dim: boolean; index: number; total: number }) {
  const tilt = (index - (total - 1) / 2) * 6;
  return <div className={`played from-${direction} ${redSuit(card.suit) ? 'red' : ''} ${active ? 'winner active-card' : ''} ${dim ? 'dim' : ''}`} style={{ left: `${index * 22}px`, zIndex: index + 1, transform: `rotate(${tilt}deg)` }}><div>{rankLabel(card.rank)}<span>{suitLabel(card.suit)}</span></div></div>;
}
type Ack = { ok?: boolean; data?: { state?: Room; roomCode?: string; preview?: SpaPreview }; error?: { message?: string } };
