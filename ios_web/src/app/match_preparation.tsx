'use client';

import { useEffect, useLayoutEffect, useRef, useState, type CSSProperties } from 'react';
import { DEAL_BLUR_COPIES, DEAL_MS, dealPose, fly, prefersReducedMotion } from '@/effects/card_motion';
import { DeckScene, type DeckState } from '@/effects/deck_scene';
import { SHUFFLE_MOVES, SHUFFLE_SECONDS } from '@/effects/shuffle_motion';
import { playSound } from '@/effects/sound';
import { serverNow } from '@/game/clock';
import { useCountdown } from '@/game/hooks';
import { deckSize, nameOf, seatDirection } from '@/game/table';
import type { Room } from '@/game/types';
import { CardBack, Mover, SeatLabel, type Act } from './table_pieces';

const DEAL_STAGGER_MS = 90;
const LARGEST_PACKET = 3;

const PREPARING = [
  'SHUFFLING', 'CUT_DECK', 'CUTTING_DECK', 'REASSEMBLE_DECK', 'REASSEMBLING_DECK', 'DEALING_CARDS',
];
export const isPreparing = (phase: string) => PREPARING.includes(phase);

/** Everything between two rounds: the shuffle, the cut, joining the packets, and the deal. */
export function Preparation({ room, busy, act }: { room: Room; busy: boolean; act: Act }) {
  const cards = deckSize(room);
  const [cutChoice, setCutChoice] = useState(Math.floor(cards / 2));
  const myCut = room.phase === 'CUT_DECK' && room.cutterId === room.myPlayerId;
  const myJoin = room.phase === 'REASSEMBLE_DECK' && room.shufflerId === room.myPlayerId;
  const autoIn = useCountdown(room.actionEndsAt);
  const who = (id: string | null) => (id === room.myPlayerId ? 'You' : nameOf(room, id));
  const verb = (id: string | null, mine: string, theirs: string) =>
    `${who(id)} ${id === room.myPlayerId ? mine : theirs}`;

  if (room.phase === 'DEALING_CARDS') return <DealTable room={room} />;

  const lifted = (room.cutCount ?? 0) / cards;
  const deck: DeckState = room.phase === 'SHUFFLING'
    ? { step: 'shuffling', endsAt: room.shuffleEndsAt ?? 0 }
    : room.phase === 'CUT_DECK'
      ? { step: 'choosing', lifted: myCut ? cutChoice / cards : 0 }
      : { step: room.phase === 'REASSEMBLING_DECK' ? 'joined' : 'parted', lifted };

  const title = {
    SHUFFLING: verb(room.shufflerId, 'are shuffling', 'is shuffling'),
    CUT_DECK: myCut ? 'Your cut' : `${who(room.cutterId)} is choosing the cut`,
    CUTTING_DECK: room.cutCount === null
      ? `${verb(room.cutterId, 'tap', 'taps')} the deck. No cut.`
      : `${verb(room.cutterId, 'lift', 'lifts')} ${room.cutCount} cards`,
    REASSEMBLE_DECK: myJoin ? 'Put the packets together' : `Waiting for ${who(room.shufflerId)}`,
  }[room.phase] ?? 'Back together';
  const detail = {
    SHUFFLING: prefersReducedMotion() ? 'The next player cuts it when this is done.' : 'Tap the deck to make it jump.',
    CUT_DECK: myCut ? 'Lift a packet off the top, or tap to leave the deck as it is.' : 'The next player cuts before the deal.',
    CUTTING_DECK: room.cutCount === null ? 'The deck stays as it was shuffled.' : `${cards - room.cutCount} cards stay behind.`,
    REASSEMBLE_DECK: 'The remaining cards go on top of the lifted packet.',
  }[room.phase] ?? 'The deck is ready to deal.';

  return <>
    <section className="felt-table stage">
      <div className="table-head">
        <span>Round {room.roundNumber + 1}</span>
        {(room.redealCount ?? 0) > 0 && <em>One hand broke the deal rules, so everyone gets new cards</em>}
      </div>
      <DeckScene state={deck} label={title} />
      <h1>{title}</h1>
      <p>{detail}</p>
    </section>
    <section className="stage-controls">
      {room.phase === 'SHUFFLING' && <ShuffleMoves endsAt={room.shuffleEndsAt ?? 0} />}
      {myCut && <>
        <div className="cut-counts"><span><b>{cutChoice}</b> lifted</span><span><b>{cards - cutChoice}</b> stay</span></div>
        <input aria-label="Cards to lift from the top" type="range" min={1} max={cards - 1} value={cutChoice} onChange={(event) => setCutChoice(Number(event.target.value))} />
        <div className="action-row">
          <button className="secondary" disabled={busy} onClick={() => void act('cut_deck', { cutCount: null })}>Tap · no cut</button>
          <button className="primary" disabled={busy} onClick={() => void act('cut_deck', { cutCount: cutChoice })}>Lift {cutChoice} cards</button>
        </div>
      </>}
      {myJoin && <button className="primary" disabled={busy} onClick={() => void act('reassemble_deck')}>Place remaining packet on top</button>}
      {autoIn !== null && <p className="auto-note">{myCut || myJoin ? `Done for you in ${autoIn}s` : `Moves on by itself in ${autoIn}s`}</p>}
    </section>
  </>;
}

/** The five moves of the shuffle, filling up as they are performed. */
function ShuffleMoves({ endsAt }: { endsAt: number }) {
  const [left, setLeft] = useState(SHUFFLE_SECONDS);
  useEffect(() => {
    const update = () => setLeft(Math.max(0, (endsAt - serverNow()) / 1000));
    update();
    const timer = window.setInterval(update, 100);
    return () => window.clearInterval(timer);
  }, [endsAt]);
  const done = SHUFFLE_SECONDS - left;
  return <>
    <ol className="shuffle-moves">
      {SHUFFLE_MOVES.map(({ label, start, seconds }) => <li
        key={label}
        className={done >= start + seconds ? 'done' : done >= start ? 'now' : ''}
        style={{ '--done': Math.min(1, Math.max(0, (done - start) / seconds)) } as CSSProperties}
      >{label}</li>)}
    </ol>
    <p className="auto-note">{left > 0 ? `Cut in ${Math.ceil(left)}s` : 'Ready to cut'}</p>
  </>;
}

function DealTable({ room }: { room: Room }) {
  const hands = useRef(new Map<string, HTMLElement>());
  const seated = [...room.players].sort((a, b) => a.seatIndex - b.seatIndex);
  const receiver = room.players.find((player) => player.id === room.lastDealtPlayerId);
  const share = room.dealTotal > 0 ? room.dealIndex / room.dealTotal : 0;
  const remember = (id: string) => (element: HTMLElement | null) => {
    if (element) hands.current.set(id, element);
    else hands.current.delete(id);
  };
  const hand = (id: string, cardCount: number, className: string) => <div className={className} ref={remember(id)}>
    {Array.from({ length: cardCount }, (_, index) => <CardBack key={index} style={{ '--i': index } as CSSProperties} />)}
  </div>;

  const mine = seated.find((player) => player.id === room.myPlayerId);
  const title = room.dealFinalizing
    ? 'Everyone has five cards'
    : receiver
      ? `${receiver.id === room.myPlayerId ? 'You get' : `${receiver.name} gets`} ${room.lastDealtBatchSize} cards`
      : 'Three cards each, then two';
  return <>
    <section className="felt-table dealing">
      <div className="table-head"><span>Round {room.roundNumber + 1}</span><em>{title}</em></div>
      <div className="table-space"><div className="table-surface">
        {seated.map((player) => <div className={`seat seat-${seatDirection(seated, player.id, room.myPlayerId)}`} key={player.id}>
          <SeatLabel player={player} room={room} active={player.id === receiver?.id && !room.dealFinalizing} />
          {player.id !== room.myPlayerId && hand(player.id, player.cardCount, 'dealt')}
        </div>)}
        <div className="deal-deck">
          {Array.from({ length: Math.round(12 - share * 6) }, (_, layer) =>
            <CardBack key={layer} style={{ translate: `${layer * 0.6}px ${-layer * 1.2}px` }} />)}
          <DealFlight
            packet={room.dealSequenceNumber}
            cards={room.lastDealtBatchSize}
            hand={() => hands.current.get(room.lastDealtPlayerId ?? '')}
          />
        </div>
      </div></div>
    </section>
    <section className="hand-section">
      {mine && hand(mine.id, mine.cardCount, 'hand face-down')}
    </section>
  </>;
}

/** Each packet on its way from the deck to a player. The same three cards fly every time. */
function DealFlight({ packet, cards, hand }: {
  packet: number;
  cards: number;
  hand: () => HTMLElement | undefined;
}) {
  const deck = useRef<HTMLDivElement>(null);
  useLayoutEffect(() => {
    const target = hand()?.getBoundingClientRect();
    if (!deck.current || !target) return;
    const sounds = Array.from({ length: cards }, (_, card) =>
      window.setTimeout(() => playSound('deal'), card * DEAL_STAGGER_MS));
    const start = deck.current.getBoundingClientRect();
    const flying = prefersReducedMotion() ? [] : [...deck.current.children].slice(0, cards);
    const stops = flying.map((flight, card) => {
      const to = {
        x: target.left + target.width / 2 - (start.left + start.width / 2) + (card - (cards - 1) / 2) * 14,
        y: target.top + target.height / 2 - (start.top + start.height / 2),
      };
      const turn = (card % 2 === 0 ? 1 : -1) * 180;
      return fly(flight as HTMLElement, (ms) => dealPose(to, turn, ms), DEAL_MS, card * DEAL_STAGGER_MS);
    });
    return () => {
      sounds.forEach((sound) => window.clearTimeout(sound));
      stops.forEach((stop) => stop());
    };
    // A packet flies once, however often the room updates while it is in the air.
  }, [packet]);
  return <div className="deal-flight" ref={deck} aria-hidden="true">
    {Array.from({ length: LARGEST_PACKET }, (_, card) =>
      <div key={card}><Mover blurCopies={DEAL_BLUR_COPIES}><CardBack /></Mover></div>)}
  </div>;
}
