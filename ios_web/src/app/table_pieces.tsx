'use client';

import type { CSSProperties, ReactNode } from 'react';
import { cardLabel, isRedSuit, rankLabel, seatStatus, suitLabel } from '@/game/table';
import type { Card, Player, Room, Trick } from '@/game/types';

/** Sends a move to the server. Resolves once it has been accepted or refused. */
export type Act = (event: string, payload?: Record<string, unknown>) => Promise<void>;

export function CardFace({ card }: { card: Card }) {
  return <span className={`card-face ${isRedSuit(card.suit) ? 'red' : ''}`} data-suit={suitLabel(card.suit)}>
    <b className={card.rank === 10 ? 'ten' : ''}>{rankLabel(card.rank)}</b><i>{suitLabel(card.suit)}</i>
  </span>;
}

export function CardBack({ style }: { style?: CSSProperties }) {
  return <span className="card-back-face" style={style} aria-hidden="true" />;
}

/** A card that can fly, with the copies that blur its path while it does. */
export function Mover({ blurCopies, children }: { blurCopies: number; children: ReactNode }) {
  return <>
    {Array.from({ length: blurCopies }, (_, copy) =>
      <span key={copy} className="mover blur-copy" aria-hidden="true">{children}</span>)}
    <span className="mover">{children}</span>
  </>;
}

export function SeatLabel({ player, room, active = false, children }: {
  player: Player;
  room: Room;
  active?: boolean;
  children?: ReactNode;
}) {
  const status = seatStatus(room, player);
  return <div className={`seat-label ${active ? 'turn' : ''}`}>
    <i aria-hidden="true">{player.name.slice(0, 1).toUpperCase()}</i>
    <b>{player.id === room.myPlayerId ? 'You' : player.name}</b>
    {status && <small>{status}</small>}
    {children}
  </div>;
}

export function PlayedCardsDialog({ tricks, onClose }: { tricks: Trick[]; onClose: () => void }) {
  return <div className="modal-backdrop" onClick={onClose}>
    <section className="history-modal" role="dialog" aria-modal="true" aria-label="Played cards" onClick={(event) => event.stopPropagation()}>
      <button className="close" aria-label="Close" onClick={onClose}>×</button>
      <h2>Played cards</h2>
      {tricks.length === 0 && <p className="muted">No trick has been finished yet.</p>}
      {tricks.map((trick) => <article key={trick.trickNumber}>
        <strong>Trick {trick.trickNumber} · {trick.winnerName} won{trick.points > 0 ? ` · +${trick.points}` : ''}</strong>
        {trick.plays.map((play) => <p key={play.playerId}>
          {play.playerName}
          <span className={isRedSuit(play.card.suit) ? 'red' : ''}>{cardLabel(play.card)}</span>
        </p>)}
      </article>)}
    </section>
  </div>;
}
