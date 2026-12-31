'use client';

import { useEffect, useLayoutEffect, useMemo, useRef, useState, type CSSProperties, type RefObject } from 'react';
import { fly, LANDING_MS, prefersReducedMotion, THROW_BLUR_COPIES, THROW_MS, throwPose } from '@/effects/card_motion';
import { burst, burstFrom } from '@/effects/effects_layer';
import { playSound } from '@/effects/sound';
import { serverNow } from '@/game/clock';
import { useCountdown, useWakeLock } from '@/game/hooks';
import {
  cardLabel,
  handHint,
  leadingPlay,
  legalCards,
  nameOf,
  seatDirection,
  seatStatus,
  stakesFor,
  suitLabel,
  suitName,
  tableView,
  trickHeadline,
  type Direction,
  type TableView,
} from '@/game/table';
import type { Card, Friends, MatchProgress, Play, Room, Trick } from '@/game/types';
import type { FriendAction } from './friends_pieces';
import { isPreparing, Preparation } from './match_preparation';
import { Summary } from './match_summary';
import { SoundButton } from './sound_button';
import { CardFace, Mover, PlayedCardsDialog, SeatLabel, type Act } from './table_pieces';

/** The winner lights up just after the last card has landed. */
const REVEAL_MS = LANDING_MS + 180;
/** Cards rest at slightly different angles, as if thrown by hand. */
const TILTS = [-7, 4, -3, 7, -5];
/** The server gives an absent player this long when the table has no turn timer. */
const AWAY_TURN_SECONDS = 20;

/** Where a card was on screen when its player tapped it. */
type Launch = { cardId: string; box: DOMRect };

export function MatchScreen({ room, connected, busy, notice, progress, friends, act, onFriend, onLeave }: {
  room: Room;
  connected: boolean;
  busy: boolean;
  notice: string;
  progress: MatchProgress | null;
  friends: Friends | null;
  act: Act;
  onFriend: FriendAction;
  onLeave: () => void;
}) {
  const [review, setReview] = useState<Trick[] | null>(null);
  const ended = room.phase === 'ROUND_OVER' || room.phase === 'MATCH_OVER';
  useWakeLock();
  return <main className="match-page">
    <header className="match-bar">
      <b>♠&#xFE0E; SPA</b><small>{room.tournament ? room.tournament.roundName.toUpperCase() : `ROOM ${room.roomCode}`} · FIRST TO {room.targetScore}</small>
      <SoundButton />
      <button className="text-button" onClick={onLeave}>Leave</button>
    </header>
    <Scores room={room} />
    {!connected && <p className="match-alert" role="status">Connection lost. Reconnecting…</p>}
    {isPreparing(room.phase)
      ? <Preparation room={room} busy={busy} act={act} />
      : ended
        ? <Summary room={room} progress={progress} friends={friends} busy={busy} act={act} onFriend={onFriend} onLeave={onLeave} onReview={setReview} />
        : <PlayArea room={room} busy={busy} act={act} onReview={setReview} />}
    {notice && <p className="notice toast" role="alert">{notice}</p>}
    {review && <PlayedCardsDialog tricks={review} onClose={() => setReview(null)} />}
  </main>;
}

function Scores({ room }: { room: Room }) {
  // The server adds the points as the last card is played. Keep them quiet until it has landed.
  const deciding = room.phase === 'TRICK_RESOLVING' ? room.trickResults.at(-1) : undefined;
  const me = room.players.find((player) => player.id === room.myPlayerId);
  const sides = room.scoringMode === 'TEAM_2V2'
    ? [0, 1].map((team) => ({
        id: `team-${team}`,
        name: `Team ${team === 0 ? 'A' : 'B'}`,
        detail: room.players.filter((player) => player.teamId === team).map((player) => {
          const status = seatStatus(room, player);
          return `${player.id === room.myPlayerId ? 'You' : player.name}${status ? ` (${status})` : ''}`;
        }).join(' & '),
        score: room.teamScores[team] ?? 0,
        mine: me?.teamId === team,
      }))
    : room.players.map((player) => ({
        id: player.id,
        name: player.id === room.myPlayerId ? 'You' : player.name,
        detail: seatStatus(room, player),
        score: player.score - (deciding?.winnerId === player.id ? deciding.points : 0),
        mine: player.id === room.myPlayerId,
      }));
  return <section className="scores" aria-label="Scores">
    {sides.map((side) => <div className={side.mine ? 'mine' : ''} key={side.id}>
      <b>{side.name}</b>{side.detail && <small>{side.detail}</small>}
      <strong key={side.score}>{side.score}</strong>
      <i style={{ width: `${Math.min(100, (side.score / room.targetScore) * 100)}%` }} />
    </div>)}
  </section>;
}

function PlayArea({ room, busy, act, onReview }: {
  room: Room;
  busy: boolean;
  act: Act;
  onReview: (tricks: Trick[]) => void;
}) {
  const view = useMemo(() => tableView(room), [room]);
  const launch = useRef<Launch | null>(null);
  const hand = room.players.find((player) => player.id === room.myPlayerId)?.hand ?? [];
  const partnerTable = view.spectating
    ? null
    : Object.values(room.boards ?? {}).find((board) => board.boardId !== view.boardId);

  useEffect(() => {
    if (!view.myTurn) return;
    playSound('turn');
    const title = document.title;
    document.title = '● Your turn · Spa';
    return () => { document.title = title; };
  }, [view.myTurn]);

  const play = (card: Card, element: HTMLElement) => {
    launch.current = { cardId: card.id, box: element.getBoundingClientRect() };
    return act('play_card', { cardId: card.id, ...(view.boardId ? { boardId: view.boardId } : {}) });
  };
  return <>
    {view.spectating && <p className="match-alert calm">Your table is done. Now watching the other one.</p>}
    {partnerTable && <p className="partner-table">
      {partnerTable.phase === 'WAITING_FOR_OTHER_BOARD'
        ? 'Your partner’s table is done'
        : `Your partner’s table is on trick ${partnerTable.trickNumber} of 5`}
    </p>}
    <CardTable key={`${room.roundNumber}-${view.boardId}`} room={room} view={view} launch={launch} onReview={onReview} />
    <Prompt room={room} view={view} hand={hand} />
    {!view.spectating && <Hand key={room.roundNumber} hand={hand} view={view} busy={busy} onPlay={play} />}
  </>;
}

function CardTable({ room, view, launch, onReview }: {
  room: Room;
  view: TableView;
  launch: RefObject<Launch | null>;
  onReview: (tricks: Trick[]) => void;
}) {
  const surface = useRef<HTMLDivElement>(null);
  // Cards that were down before this table appeared are simply there; later ones are thrown.
  const [alreadyDown] = useState(() =>
    new Set([...view.earlier.flatMap((trick) => trick.plays), ...view.plays]
      .filter((play) => play !== view.inAir)
      .map((play) => play.card.id)));
  const [revealed, setRevealed] = useState<number | null>(null);
  const settled = view.settled;
  const winner = settled && revealed === settled.trickNumber ? settled : null;
  const leader = settled ? null : leadingPlay(view.plays);
  const latest = view.plays.at(-1);
  const stakes = stakesFor(room, view);

  useEffect(() => {
    if (!settled) return;
    const thrown = settled.plays.some((play) => !alreadyDown.has(play.card.id));
    const timer = window.setTimeout(() => {
      setRevealed(settled.trickNumber);
      const { dry } = trickHeadline(settled, room.myPlayerId);
      const card = surface.current?.querySelector(`[data-card="${winningCardId(settled)}"]`);
      if (card) burstFrom(dry ? 'dryWin' : 'trickWon', card);
      if (dry) shake(surface.current, 7);
      playSound(dry ? 'dry' : 'trick');
    }, thrown ? REVEAL_MS : 0);
    return () => window.clearTimeout(timer);
    // One celebration for each trick, however often the server repeats itself.
  }, [settled?.trickNumber]);

  // Embers rise from the table for as long as the scoring trick is being played.
  useEffect(() => {
    if (!stakes.scoring) return;
    const timer = window.setInterval(() => {
      const box = surface.current?.getBoundingClientRect();
      if (box) burst('ember', box.left + Math.random() * box.width, box.bottom);
    }, 160);
    return () => window.clearInterval(timer);
  }, [stakes.scoring]);

  const land = (card: Element) => {
    burstFrom('landing', card);
    playSound('slap');
    shake(surface.current, 3);
  };
  const headline = winner && trickHeadline(winner, room.myPlayerId);
  return <section className={`felt-table ${stakes.scoring ? 'hot' : ''}`}>
    <div className="table-head">
      <span>{view.boardId ? `Table ${view.boardId.slice(-1)}` : `Round ${room.roundNumber}`}</span>
      <RoundTrack me={room.myPlayerId} trickNumber={view.trickNumber} finished={winner ? [...view.earlier, winner] : view.earlier} />
      <button className="text-button" onClick={() => onReview(view.earlier)}>Played cards</button>
    </div>
    <p className="stakes"><b>{stakes.title}</b><span>{stakes.detail}</span></p>
    <div className="table-space"><div className={`table-surface seats-${view.players.length}`} ref={surface}>
      {view.players.map((player) => {
        const direction = seatDirection(view.players, player.id, view.anchorId);
        const past = view.earlier.flatMap((trick) => trick.plays).filter((play) => play.playerId === player.id);
        const plays = [...past, ...view.plays.filter((play) => play.playerId === player.id)];
        const active = view.turnPlayerId === player.id;
        return <div className={`seat seat-${direction}`} key={player.id}>
          <SeatLabel player={player} room={room} active={active}>
            {active && view.turnEndsAt !== null && <TurnBar
              key={view.turnEndsAt}
              endsAt={view.turnEndsAt}
              seconds={room.turnTimerSeconds || AWAY_TURN_SECONDS}
            />}
          </SeatLabel>
          <div className="stack">
            {plays.length === 0 && <span className="empty-slot" />}
            {plays.map((play, index) => <PlayedCard
              key={play.card.id}
              play={play}
              index={index}
              count={plays.length}
              direction={direction}
              tone={index < past.length
                ? 'past'
                : winner
                  ? winningCardId(winner) === play.card.id ? 'winner' : 'beaten'
                  : leader?.card.id === play.card.id && view.plays.length > 1 ? 'leading' : ''}
              thrown={play.card.id === latest?.card.id && !alreadyDown.has(play.card.id)}
              launch={launch}
              onLand={land}
            />)}
          </div>
        </div>;
      })}
      {headline && <div className={`trick-banner ${headline.dry ? 'dry' : ''}`} role="status">
        <b>{headline.title}</b>{headline.points > 0 && <strong>+{headline.points}</strong>}
      </div>}
    </div></div>
  </section>;
}

const winningCardId = (trick: Trick) =>
  trick.winningCard?.id ?? trick.plays.find((play) => play.playerId === trick.winnerId)?.card.id;

function shake(element: HTMLElement | null, pixels: number): void {
  if (!element || prefersReducedMotion()) return;
  element.animate(
    [0, pixels, -pixels * 0.6, pixels * 0.3, 0].map((y) => ({ transform: `translateY(${y}px)` })),
    { duration: 240, easing: 'ease-out' },
  );
}

function PlayedCard({ play, index, count, direction, tone, thrown, launch, onLand }: {
  play: Play;
  index: number;
  count: number;
  direction: Direction;
  tone: string;
  thrown: boolean;
  launch: RefObject<Launch | null>;
  onLand: (card: Element) => void;
}) {
  const slot = useRef<HTMLDivElement>(null);
  const [flying, setFlying] = useState(thrown);
  // Players at the sides see their own cards upright, so those lie across the table.
  const turned = { north: 0, south: 0, west: 90, east: -90 }[direction];
  const angle = turned + TILTS[index % TILTS.length];

  useLayoutEffect(() => {
    const card = slot.current;
    if (!flying || !card) return;
    if (prefersReducedMotion()) {
      setFlying(false);
      onLand(card);
      return;
    }
    const rest = card.getBoundingClientRect();
    const tapped = launch.current?.cardId === play.card.id ? launch.current.box : null;
    const start = tapped ?? besideTable(card.closest('.table-surface')!.getBoundingClientRect(), direction);
    const from = {
      x: start.x + start.width / 2 - (rest.x + rest.width / 2),
      y: start.y + start.height / 2 - (rest.y + rest.height / 2),
      angle: tapped ? 0 : angle + 70,
      scale: tapped ? tapped.height / rest.height : 0.8,
    };
    const stop = fly(card, (ms) => throwPose(from, angle, ms), THROW_MS);
    const landing = window.setTimeout(() => onLand(card), LANDING_MS);
    const settled = window.setTimeout(() => setFlying(false), THROW_MS + 120);
    return () => {
      stop();
      window.clearTimeout(landing);
      window.clearTimeout(settled);
    };
    // A card is thrown once, when it first appears.
  }, []);

  const offset = index - (count - 1) / 2;
  const style = {
    '--rest': `${angle}deg`,
    '--along': turned === 0 ? offset : 0,
    '--down': turned === 0 ? 0 : offset,
    zIndex: flying ? 30 : index + 1,
  } as CSSProperties;
  return <div className={`slot ${tone}`} data-card={play.card.id} ref={slot} style={style}
    role="img" aria-label={`${play.playerName}: ${cardLabel(play.card)}`}>
    <Mover blurCopies={flying ? THROW_BLUR_COPIES : 0}><CardFace card={play.card} /></Mover>
  </div>;
}

/** The point just past the edge of the table where a player sits. */
function besideTable(table: DOMRect, direction: Direction): DOMRect {
  const middle = { x: table.x + table.width / 2, y: table.y + table.height / 2 };
  const [x, y] = {
    north: [middle.x, table.top - 30],
    south: [middle.x, table.bottom + 40],
    west: [table.left - 30, middle.y],
    east: [table.right + 30, middle.y],
  }[direction];
  return new DOMRect(x, y, 0, 0);
}

/** Five steps to the only trick that scores. */
function RoundTrack({ me, trickNumber, finished }: { me: string; trickNumber: number; finished: Trick[] }) {
  return <ol className="round-track" aria-label={`Trick ${trickNumber} of 5`}>
    {[1, 2, 3, 4, 5].map((number) => {
      const trick = finished.find((candidate) => candidate.trickNumber === number);
      const state = trick
        ? trick.winnerId === me ? 'won' : 'lost'
        : number === trickNumber ? 'now' : '';
      return <li key={number} className={state} title={trick ? `${trick.winnerName} won trick ${number}` : `Trick ${number}`}>
        {trick ? trick.winnerName.slice(0, 1).toUpperCase() : number === 5 ? '★' : number}
      </li>;
    })}
  </ol>;
}

/** Runs down on its own once started, so the table does not redraw every second. */
function TurnBar({ endsAt, seconds }: { endsAt: number; seconds: number }) {
  const [elapsed] = useState(() => Math.max(0, seconds * 1000 - (endsAt - serverNow())));
  return <i className="turn-bar" aria-hidden="true"
    style={{ animationDuration: `${seconds}s`, animationDelay: `${-elapsed}ms` }} />;
}

/** One line above the hand that always says what is happening. */
function Prompt({ room, view, hand }: { room: Room; view: TableView; hand: Card[] }) {
  const seconds = useCountdown(view.turnEndsAt);
  const urgent = view.myTurn && seconds !== null && seconds <= 3;
  useEffect(() => {
    if (urgent && seconds > 0) playSound('tick');
  }, [urgent, seconds]);
  const latest = view.plays.at(-1);
  const text = view.myTurn
    ? handHint(view, hand)
    : view.turnPlayerId
      ? `${nameOf(room, view.turnPlayerId)} is choosing a card`
      : latest
        ? `${latest.playerId === room.myPlayerId ? 'You' : latest.playerName} played ${cardLabel(latest.card)}`
        : 'Get ready';
  return <p className={`prompt ${view.myTurn ? 'mine' : ''} ${urgent ? 'urgent' : ''}`} role="status">
    {view.myTurn && <b>Your turn</b>}<span>{text}</span>
    {seconds !== null && <strong>{seconds}s</strong>}
  </p>;
}

function Hand({ hand, view, busy, onPlay }: {
  hand: Card[];
  view: TableView;
  busy: boolean;
  onPlay: (card: Card, element: HTMLElement) => Promise<void>;
}) {
  const [leaving, setLeaving] = useState<string | null>(null);
  const [refused, setRefused] = useState('');
  const legal = view.myTurn ? legalCards(hand, view.plays) : hand;
  const led = view.plays[0]?.card.suit;

  const choose = async (card: Card, element: HTMLElement) => {
    if (!view.myTurn || busy) return;
    if (!legal.includes(card)) {
      setRefused(`Play a ${suitLabel(led ?? '')} ${suitName(led ?? '')} first.`);
      if (!prefersReducedMotion()) {
        element.animate([0, -6, 6, -4, 0].map((x) => ({ translate: `${x}px 0` })), 260);
      }
      return;
    }
    setRefused('');
    setLeaving(card.id);
    await onPlay(card, element);
    setLeaving(null);
  };
  return <section className="hand-section">
    <div className={`hand ${view.myTurn ? 'my-turn' : ''}`}>
      {hand.map((card, index) => <button
        key={card.id}
        className={`hand-card ${legal.includes(card) ? '' : 'blocked'} ${leaving === card.id ? 'leaving' : ''}`}
        style={{ '--i': index, '--lean': index - (hand.length - 1) / 2 } as CSSProperties}
        aria-label={cardLabel(card)}
        aria-disabled={!view.myTurn || busy || !legal.includes(card)}
        onClick={(event) => void choose(card, event.currentTarget)}
      ><CardFace card={card} /></button>)}
    </div>
    {refused && view.myTurn && <p className="refused" role="alert">{refused}</p>}
  </section>;
}
