'use client';

import { FormEvent, useCallback, useEffect, useRef, useState } from 'react';
import type { Session, User } from '@supabase/supabase-js';
import { io, Socket } from 'socket.io-client';
import { EffectsLayer } from '@/effects/effects_layer';
import { wakeSound } from '@/effects/sound';
import { resetClock, syncClock } from '@/game/clock';
import { aceSettings, type AceRule } from '@/game/table';
import { standing } from '@/game/tournament';
import type { Friends, Leaderboard, LeaderboardScope, MatchProgress, PlayerProfile, Room, Tournament, TournamentPreview } from '@/game/types';
import { supabase } from '@/lib/supabase';
import { FriendsScreen } from './friends_pieces';
import { MatchScreen } from './match_screen';
import { CreateTableSetup, JoinTableScreen, ProfileScreen, QuickMatchSetup, RoomCloseDialog, SpaHome, TableLobbyScreen, type CloseKind, type SpaPreview } from './spa_screens';
import { TournamentScreen } from './tournament_screen';

type AppScreen = 'home' | 'quick' | 'create' | 'join' | 'profile' | 'friends';
type HomeTab = 'home' | 'leaderboard' | 'rules';
type Ack = {
  ok?: boolean;
  data?: {
    state?: Room; preview?: SpaPreview; profile?: PlayerProfile; leaderboard?: Leaderboard;
    friends?: Friends; tournament?: Tournament;
  };
  error?: { code?: string; message?: string };
};
/** The server said no, and why. Without a code it did not answer. */
class Refusal extends Error {
  constructor(message: string, readonly code?: string) { super(message); }
}

const ROOM_KEY = 'spa-room-code';
const TOURNAMENT_KEY = 'spa-tournament-code';
const INVITE_KEY = 'spa-invite';
const ANSWER_MS = 12000;
const OFFLINE_NOTICE = 'Could not reach the game server. Trying again…';
const cleanCode = (text: string) => text.replace(/[^a-z0-9]/gi, '').slice(0, 5).toUpperCase();
const playerName = ({ user_metadata: details, email }: User) =>
  String(details?.display_name || details?.full_name || details?.name || email?.split('@')[0] || 'Spa Player');

const onboardingSlides = [
  { eyebrow: 'A GHANAIAN CLASSIC', title: 'A classic worth sharing.', description: 'Gather around for Spa, a Ghanaian game of cards, tricks, and friendly competition.' },
  { eyebrow: 'YOUR PEOPLE', title: 'Your table. Your people.', description: 'Create a private room, set the winning score, and invite friends to play.' },
  { eyebrow: 'PLAY TOGETHER', title: 'Every phone. One table.', description: 'Bring Android and iPhone players together for the same hand of Spa.' },
];

export default function Home() {
  useEffect(() => {
    // Browsers only allow sound after the player has touched the page.
    window.addEventListener('pointerup', wakeSound);
    window.addEventListener('keydown', wakeSound);
    return () => {
      window.removeEventListener('pointerup', wakeSound);
      window.removeEventListener('keydown', wakeSound);
    };
  }, []);
  return <><SpaApp /><EffectsLayer /></>;
}

function SpaApp() {
  const [session, setSession] = useState<Session | null>(null);
  const [authReady, setAuthReady] = useState(false);
  const [introReady, setIntroReady] = useState(false);
  const [introStep, setIntroStep] = useState<number | null>(null);
  const [activeTab, setActiveTab] = useState<HomeTab>('home');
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
  const [aces, setAces] = useState<AceRule>('NO_SPADE');
  const [turnTimerSeconds, setTurnTimerSeconds] = useState(12);
  const [roomCodeInput, setRoomCodeInput] = useState('');
  const [roomPreview, setRoomPreview] = useState<SpaPreview | null>(null);
  const [closeChoice, setCloseChoice] = useState<CloseKind | null>(null);
  const [room, setRoom] = useState<Room | null>(null);
  const [tournament, setTournament] = useState<Tournament | null>(null);
  const [tournamentPreview, setTournamentPreview] = useState<TournamentPreview | null>(null);
  const [friends, setFriends] = useState<Friends | null>(null);
  const [busy, setBusy] = useState(false);
  const [notice, setNotice] = useState('');
  const [profile, setProfile] = useState<PlayerProfile | null>(null);
  const [progress, setProgress] = useState<MatchProgress | null>(null);
  const [serverConnected, setServerConnected] = useState(false);
  const socketRef = useRef<Socket | null>(null);
  const roomCodeRef = useRef<string | null>(null);
  const tournamentCodeRef = useRef<string | null>(null);
  const accessToken = useRef('');
  const userId = session?.user.id;

  /** Shows a table and remembers it, so a reload or a lost connection comes back to it. */
  const enterRoom = useCallback((state: Room) => {
    syncClock(state.serverTime);
    roomCodeRef.current = state.roomCode;
    window.localStorage.setItem(ROOM_KEY, state.roomCode);
    if (state.phase !== 'MATCH_OVER') setProgress(null);
    setRoom(state);
  }, []);
  const forgetRoom = useCallback(() => {
    roomCodeRef.current = null;
    window.localStorage.removeItem(ROOM_KEY);
    setRoom(null);
    setProgress(null);
    setCloseChoice(null);
  }, []);

  /** Shows a tournament, and sits down at the table it has ready for this player. */
  const enterTournament = useCallback((state: Tournament) => {
    syncClock(state.serverTime);
    tournamentCodeRef.current = state.code;
    window.localStorage.setItem(TOURNAMENT_KEY, state.code);
    setTournament(state);
    const socket = socketRef.current;
    const table = state.myRoomCode;
    if (!table || !socket || table === roomCodeRef.current) return;
    roomCodeRef.current = table;
    setCloseChoice(null);
    socket.timeout(ANSWER_MS).emit('join_room', { roomCode: table }, (error: Error | null, response?: Ack) => {
      if (roomCodeRef.current !== table) return;
      if (response?.data?.state) enterRoom(response.data.state);
      // The next update from the tournament tries again.
      else if (!error || socket.connected) roomCodeRef.current = null;
    });
  }, [enterRoom]);
  const forgetTournament = useCallback(() => {
    tournamentCodeRef.current = null;
    window.localStorage.removeItem(TOURNAMENT_KEY);
    setTournament(null);
    setCloseChoice(null);
  }, []);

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
    roomCodeRef.current = window.localStorage.getItem(ROOM_KEY);
    tournamentCodeRef.current = window.localStorage.getItem(TOURNAMENT_KEY);
    // An invite link carries the code. Keep it through sign-in, and out of the address bar.
    const invite = cleanCode(new URLSearchParams(window.location.search).get('room') ?? '');
    if (invite.length !== 5) return;
    window.sessionStorage.setItem(INVITE_KEY, invite);
    window.history.replaceState(null, '', window.location.pathname);
  }, []);

  useEffect(() => {
    accessToken.current = session?.access_token ?? '';
    // The server turns away an expired token for good, so knock again with the new one.
    const socket = socketRef.current;
    if (socket && !socket.active) socket.connect();
  }, [session?.access_token]);

  useEffect(() => {
    if (!userId) return;
    const hostname = window.location.hostname;
    const isLocalHost = hostname === 'localhost' || hostname === '127.0.0.1' ||
      /^10\./.test(hostname) || /^192\.168\./.test(hostname) ||
      /^172\.(1[6-9]|2\d|3[01])\./.test(hostname);
    const serverUrl = process.env.NEXT_PUBLIC_GAME_SERVER_URL ||
      (isLocalHost ? `http://${hostname}:3000` : '');
    if (!serverUrl) {
      setServerConnected(false);
      setNotice('The game server is not configured yet. Set NEXT_PUBLIC_GAME_SERVER_URL to its public address and build the site again.');
      return;
    }
    // Start over polling, then upgrade to WebSocket when the browser/network allows it.
    // Keeping Socket.IO's default transports prevents WebSocket-only network blocks from
    // taking the whole game offline; polling remains a supported real-time fallback.
    const socket = io(serverUrl, {
      // Read at every connection: the token is renewed hourly, often in mid-match.
      auth: (send) => send({ accessToken: accessToken.current }),
      reconnection: true,
      timeout: ANSWER_MS,
    });
    socketRef.current = socket;
    let refusal = '';
    socket.on('connect', () => {
      setServerConnected(true);
      setNotice((current) => (current === OFFLINE_NOTICE || current === refusal ? '' : current));
      resetClock();
      // Servers from before player records never answer this; the home screen copes.
      socket.timeout(ANSWER_MS).emit('get_profile', {}, (error: Error | null, response?: Ack) => {
        if (!error && response?.data?.profile) setProfile(response.data.profile);
      });
      socket.timeout(ANSWER_MS).emit('get_friends', {}, (error: Error | null, response?: Ack) => {
        if (!error && response?.data?.friends) setFriends(response.data.friends);
      });
      const cup = tournamentCodeRef.current;
      const code = roomCodeRef.current;
      if (cup) socket.timeout(ANSWER_MS).emit('join_tournament', { code: cup }, (error: Error | null, response?: Ack) => {
        if (error || tournamentCodeRef.current !== cup) return;
        if (response?.data?.tournament) { enterTournament(response.data.tournament); return; }
        forgetTournament();
        setNotice('Your last tournament has closed.');
      });
      if (!code) return;
      socket.timeout(ANSWER_MS).emit('join_room', { roomCode: code }, (error: Error | null, response?: Ack) => {
        if (error || roomCodeRef.current !== code) return;
        if (response?.data?.state) { enterRoom(response.data.state); return; }
        forgetRoom();
        if (!cup) setNotice('Your last table has closed.');
      });
    });
    socket.on('disconnect', () => setServerConnected(false));
    // A table this player has left may still send updates; they must not reopen it.
    socket.on('room_state', (state: Room) => { if (state.roomCode === roomCodeRef.current) enterRoom(state); });
    socket.on('match_progress', (next: MatchProgress) => { setProgress(next); setProfile(next.profile); });
    socket.on('room_closed', ({ roomCode }: { roomCode: string }) => {
      if (roomCodeRef.current !== roomCode) return;
      forgetRoom();
      if (tournamentCodeRef.current) return;
      setScreen('join');
      setNotice('The host closed this table. Enter another room code to join.');
    });
    socket.on('friends_changed', setFriends);
    socket.on('tournament_state', (state: Tournament) => {
      if (state.code === tournamentCodeRef.current) enterTournament(state);
    });
    socket.on('tournament_closed', ({ code }: { code: string }) => {
      if (tournamentCodeRef.current !== code) return;
      forgetTournament();
      setScreen('join');
      setNotice('The host closed this tournament.');
    });
    socket.on('connect_error', (error) => {
      setServerConnected(false);
      refusal = socket.active ? '' : error.message || 'Could not connect to the game server.';
      setNotice(refusal || OFFLINE_NOTICE);
    });
    return () => { socket.disconnect(); socketRef.current = null; setServerConnected(false); setProfile(null); setFriends(null); };
  }, [userId, enterRoom, forgetRoom, enterTournament, forgetTournament]);

  const emit = useCallback(async (event: string, payload: Record<string, unknown> = {}) => {
    const socket = socketRef.current;
    if (!socket?.connected) throw new Error('The game server is disconnected.');
    return await new Promise<Ack>((resolve, reject) => {
      socket.timeout(ANSWER_MS).emit(event, payload, (error: Error | null, response: Ack) => {
        if (error) reject(new Error('The server did not respond in time.'));
        else if (!response?.ok) reject(new Refusal(response?.error?.message ?? 'The action failed.', response?.error?.code ?? 'UNKNOWN'));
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
        // Without this, the link in the confirmation email leads to Supabase's own address.
        ? await client.auth.signUp({ email, password, options: { emailRedirectTo: window.location.origin, data: { display_name: displayName } } })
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
    if (scoringMode === 'TOURNAMENT') {
      const { data } = await emit('create_tournament', { targetScore: Number(targetScore), ...aceSettings(aces), turnTimerSeconds });
      if (data?.tournament) enterTournament(data.tournament);
      return;
    }
    const { data } = await emit('create_room', { targetScore: Number(targetScore), maxPlayers: playerCount, scoringMode: playerCount === 4 ? scoringMode : 'INDIVIDUAL', ...aceSettings(aces), turnTimerSeconds });
    if (data?.state) enterRoom(data.state);
  }
  async function quickMatch() {
    const { data } = await emit('quick_match_ai', { targetScore: Number(targetScore), playerCount: quickPlayerCount, scoringMode: quickPlayerCount === 4 ? quickScoringMode : 'INDIVIDUAL', aiDifficulty, ...aceSettings(aces) });
    if (data?.state) enterRoom(data.state);
  }
  function finishOnboarding() {
    window.localStorage.setItem('spa-web-onboarding-complete', 'true');
    setIntroStep(null);
  }
  async function searchRoom(code: string) {
    setRoomPreview(null);
    setTournamentPreview(null);
    try {
      const { data } = await emit('preview_room', { roomCode: code });
      if (data?.preview) setRoomPreview(data.preview);
    } catch (error) {
      if (!(error instanceof Refusal) || error.code !== 'ROOM_NOT_FOUND') throw error;
      // The code may belong to a tournament. If not, the first answer explains it best.
      const found = await emit('preview_tournament', { code }).catch(() => null);
      if (!found?.data?.tournament) throw error;
      setTournamentPreview(found.data.tournament as unknown as TournamentPreview);
    }
  }
  async function joinRoom() {
    if (tournamentPreview) {
      const { data } = await emit('join_tournament', { code: tournamentPreview.code });
      setTournamentPreview(null);
      if (data?.tournament) enterTournament(data.tournament);
      return;
    }
    const { data } = await emit('join_room', { roomCode: roomPreview?.roomCode ?? roomCodeInput });
    if (data?.state) enterRoom(data.state);
  }
  const loadLeaderboard = useCallback(async (scope: LeaderboardScope) => {
    const { data } = await emit('get_leaderboard', { scope });
    if (!data?.leaderboard) throw new Error('The leaderboard is not available.');
    return data.leaderboard;
  }, [emit]);

  useEffect(() => {
    if (!serverConnected || room) return;
    const invite = window.sessionStorage.getItem(INVITE_KEY);
    if (!invite) return;
    window.sessionStorage.removeItem(INVITE_KEY);
    setRoomCodeInput(invite);
    setScreen('join');
    void run(() => searchRoom(invite));
  }, [serverConnected, room]);

  /** Before the match: the host closes the table, anyone else gives up their seat. */
  async function exitLobby() {
    if (!room) return;
    const isHost = room.hostId === room.myPlayerId;
    await emit(isHost ? 'close_room' : 'leave_room', { roomCode: room.roomCode });
    forgetRoom();
    setScreen(isHost ? 'create' : 'join');
  }
  /** During or after a match. The table closes here at once, even without a connection. */
  function leaveMatch() {
    if (!room) return;
    const roomCode = room.roomCode;
    // Walking out of a match that counts is walking out of its tournament.
    if (room.tournament && room.phase !== 'MATCH_OVER') forgetTournament();
    forgetRoom();
    setScreen('home');
    void emit('leave_room', { roomCode })
      .then(() => emit('get_profile'))
      .then(({ data }) => { if (data?.profile) setProfile(data.profile); })
      .catch(() => undefined);
  }
  /** Before the start the place is given up; afterwards the AI takes over. */
  function leaveTournament() {
    if (!tournament) return;
    const { code } = tournament;
    forgetTournament();
    forgetRoom();
    setScreen('home');
    void emit('leave_tournament', { code }).catch(() => undefined);
  }
  function askToLeaveTournament() {
    if (!tournament) return;
    const state = standing(tournament);
    if (state === 'LOBBY') setCloseChoice(tournament.hostId === tournament.myPlayerId ? 'closeTournament' : 'leaveTournament');
    else if (state === 'OUT' || tournament.phase === 'FINISHED') leaveTournament();
    else setCloseChoice('forfeitTournament');
  }
  /** Friend lists come back as an update for every open page, this one included. */
  const friendAction = (event: string, payload: Record<string, unknown>) => void run(() => emit(event, payload));
  async function inviteFriends(code: string, what: string) {
    const text = `Join my Spa ${what}. Code: ${code}\n${window.location.origin}/?room=${code}`;
    if (navigator.share) await navigator.share({ text }).catch(() => undefined);
    else window.open(`https://wa.me/?text=${encodeURIComponent(text)}`, '_blank', 'noopener');
  }
  function showRules() {
    setScreen('home');
    setActiveTab('rules');
    setNotice('');
  }
  async function pasteRoomCode() {
    try {
      const pasted = await navigator.clipboard.readText();
      setRoomCodeInput(cleanCode(pasted));
      setRoomPreview(null);
      setTournamentPreview(null);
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

  if (!room && tournament) return <>
    <TournamentScreen
      tournament={tournament} friends={friends} busy={busy} connected={serverConnected} notice={notice}
      onBack={askToLeaveTournament}
      onInvite={() => void inviteFriends(tournament.code, 'tournament')}
      onPartner={(partnerId) => void run(() => emit('choose_tournament_partner', { code: tournament.code, partnerId }))}
      onStart={() => void run(() => emit('start_tournament', { code: tournament.code }))}
      onTable={() => enterTournament(tournament)}
      onFriend={friendAction}
    />
    {closeChoice && <RoomCloseDialog kind={closeChoice} onNo={() => setCloseChoice(null)} onYes={leaveTournament} />}
  </>;

  if (!room && screen === 'friends') return <FriendsScreen
    friends={friends} connected={serverConnected} busy={busy} notice={notice} act={friendAction}
    onBack={() => { setScreen('home'); setNotice(''); }}
  />;

  if (!room && screen === 'quick') return <QuickMatchSetup
    playerCount={quickPlayerCount} setPlayerCount={setQuickPlayerCount}
    scoringMode={quickScoringMode} setScoringMode={setQuickScoringMode}
    difficulty={aiDifficulty} setDifficulty={setAiDifficulty}
    aces={aces} setAces={setAces}
    target={targetScore} setTarget={setTargetScore}
    disabled={!serverConnected} connected={serverConnected} busy={busy} notice={notice}
    onBack={() => { setScreen('home'); setNotice(''); }}
    onPlay={() => void run(quickMatch)}
  />;

  if (!room && screen === 'create') return <CreateTableSetup
    playerCount={playerCount} setPlayerCount={setPlayerCount}
    scoringMode={scoringMode} setScoringMode={setScoringMode}
    aces={aces} setAces={setAces}
    target={targetScore} setTarget={setTargetScore}
    timer={turnTimerSeconds} setTimer={setTurnTimerSeconds}
    disabled={!serverConnected} busy={busy} notice={notice}
    onHelp={showRules}
    onBack={() => { setScreen('home'); setNotice(''); }}
    onCreate={() => void run(createRoom)}
  />;

  if (!room && screen === 'join') return <JoinTableScreen
    code={roomCodeInput}
    setCode={(code) => { setRoomCodeInput(code); setRoomPreview(null); setTournamentPreview(null); setNotice(''); }}
    preview={roomPreview} tournament={tournamentPreview} myId={userId} busy={busy} connected={serverConnected} notice={notice}
    onHelp={showRules}
    onBack={() => { setScreen('home'); setRoomPreview(null); setTournamentPreview(null); setNotice(''); }}
    onPaste={() => void pasteRoomCode()}
    onSearch={() => void run(() => searchRoom(roomCodeInput))}
    onConnect={() => void run(joinRoom)}
  />;

  if (!room && screen === 'profile') return <ProfileScreen
    name={playerName(session.user)}
    email={session.user.email ?? ''}
    profile={profile}
    onBack={() => setScreen('home')}
    onSignOut={() => { setScreen('home'); forgetRoom(); forgetTournament(); void supabase?.auth.signOut(); }}
  />;

  if (!room) return <SpaHome
    name={playerName(session.user)}
    profile={profile}
    loadLeaderboard={loadLeaderboard}
    notice={notice}
    tab={activeTab}
    onTab={setActiveTab}
    onOpen={setScreen}
    connected={serverConnected}
    requests={friends?.incoming.length ?? 0}
  />;

  if (room.phase === 'WAITING_FOR_PLAYERS') return <>
    <TableLobbyScreen
      room={room}
      busy={busy}
      notice={notice}
      onBack={() => setCloseChoice(room.hostId === room.myPlayerId ? 'close' : 'leave')}
      onInvite={() => void inviteFriends(room.roomCode, 'table')}
      onStart={() => void run(() => emit('start_room', { roomCode: room.roomCode }))}
      onMode={(mode) => void run(() => emit('set_scoring_mode', { roomCode: room.roomCode, scoringMode: mode }))}
      onPartner={(partnerId) => void run(() => emit('choose_partner', { roomCode: room.roomCode, partnerId }))}
      friends={friends} onFriend={friendAction}
      onSeat={(seatIndex) => void run(() => emit('choose_seat', { roomCode: room.roomCode, seatIndex }))}
    />
    {closeChoice && <RoomCloseDialog
      kind={closeChoice}
      onNo={() => setCloseChoice(null)}
      onYes={() => void run(exitLobby)}
    />}
  </>;

  return <>
    <MatchScreen
      room={room}
      connected={serverConnected}
      busy={busy}
      notice={notice}
      progress={progress}
      friends={friends} onFriend={friendAction}
      act={(event, payload) => run(() => emit(event, { roomCode: room.roomCode, ...payload }))}
      onLeave={() => (room.phase === 'MATCH_OVER' ? leaveMatch() : setCloseChoice(room.tournament ? 'forfeitTournament' : 'forfeit'))}
    />
    {closeChoice && <RoomCloseDialog kind={closeChoice} onNo={() => setCloseChoice(null)} onYes={leaveMatch} />}
  </>;
}

function SpaLogo() {
  return <span className="spa-logo" aria-hidden="true"><i>♠</i><i>♥</i><i>♦</i></span>;
}
