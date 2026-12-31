'use client';

import { useState } from 'react';
import type { Friends } from '@/game/types';
import { FlowHeader, SectionTitle } from './spa_screens';

export type FriendAction = (event: string, payload: Record<string, unknown>) => void;

const CODE_LENGTH = 6;

export function FriendsScreen({ friends, connected, busy, notice, act, onBack }: {
  friends: Friends | null;
  connected: boolean;
  busy: boolean;
  notice: string;
  act: FriendAction;
  onBack: () => void;
}) {
  const [code, setCode] = useState('');
  const [copied, setCopied] = useState(false);
  const locked = busy || !connected;
  const copy = () => navigator.clipboard?.writeText(friends?.code ?? '').then(() => setCopied(true), () => undefined);
  return <main className="spa-flow-page">
    <FlowHeader title="Friends" subtitle="Send a request with a friend code" onBack={onBack} />
    <div className="spa-flow-scroll">
      {!friends
        ? <div className="spa-empty-state"><span>♧</span><b>{connected ? 'Friends are not available right now' : 'Connecting to game server...'}</b></div>
        : <>
          <section className="friend-code"><span><small>YOUR FRIEND CODE</small><b>{friends.code}</b></span><button onClick={() => void copy()}>{copied ? 'Copied' : 'Copy'}</button></section>
          <form className="friend-form" onSubmit={(event) => { event.preventDefault(); act('send_friend_request', { code }); setCode(''); }}>
            <input aria-label="Friend code" placeholder="Their friend code" autoCapitalize="characters" autoComplete="off" value={code}
              onChange={(event) => setCode(event.target.value.replace(/[^a-z0-9]/gi, '').slice(0, CODE_LENGTH).toUpperCase())} />
            <button disabled={locked || code.length !== CODE_LENGTH}>Send request</button>
          </form>
          {friends.incoming.length > 0 && <>
            <SectionTitle>REQUESTS FOR YOU</SectionTitle>
            <ul className="friend-list">{friends.incoming.map((person) => <li key={person.id}>
              <i>{initial(person.name)}</i><b>{person.name}</b>
              <button className="quiet" disabled={locked} onClick={() => act('answer_friend_request', { playerId: person.id, accept: false })}>Decline</button>
              <button disabled={locked} onClick={() => act('answer_friend_request', { playerId: person.id, accept: true })}>Accept</button>
            </li>)}</ul>
          </>}
          <SectionTitle>YOUR FRIENDS · {friends.friends.length}</SectionTitle>
          {friends.friends.length === 0 && <p className="friend-hint">Nobody yet. Share your code, or add the people you play with from the table.</p>}
          <ul className="friend-list">{friends.friends.map((person) => <li key={person.id}>
            <i>{initial(person.name)}</i><b>{person.name}<small className={person.online ? 'online' : ''}>{person.online ? 'Online' : 'Offline'}</small></b>
            <RemoveButton locked={locked} onRemove={() => act('remove_friend', { playerId: person.id })} />
          </li>)}</ul>
          {friends.outgoing.length > 0 && <>
            <SectionTitle>WAITING FOR AN ANSWER</SectionTitle>
            <ul className="friend-list">{friends.outgoing.map((person) => <li key={person.id}>
              <i>{initial(person.name)}</i><b>{person.name}</b>
              <button className="quiet" disabled={locked} onClick={() => act('remove_friend', { playerId: person.id })}>Cancel</button>
            </li>)}</ul>
          </>}
        </>}
    </div>
    {notice && <p className="spa-notice">{notice}</p>}
  </main>;
}

/** Asks once more in place, because removing a friend cannot be undone. */
function RemoveButton({ locked, onRemove }: { locked: boolean; onRemove: () => void }) {
  const [asking, setAsking] = useState(false);
  return <button className="quiet" disabled={locked} onBlur={() => setAsking(false)}
    onClick={() => (asking ? onRemove() : setAsking(true))}>{asking ? 'Tap to confirm' : 'Remove'}</button>;
}

/** Sends a request to the people at the same table, without needing their code. */
export function AddTablemates({ people, myId, friends, busy, act }: {
  people: Array<{ id: string; name: string }>;
  myId: string;
  friends: Friends | null;
  busy: boolean;
  act: FriendAction;
}) {
  if (!friends) return null;
  const known = new Set([...friends.friends, ...friends.outgoing].map(({ id }) => id));
  const asking = new Set(friends.incoming.map(({ id }) => id));
  const others = people.filter(({ id }) => id !== myId && !id.startsWith('ai:') && !known.has(id));
  if (others.length === 0) return null;
  return <div className="add-tablemates"><small>ADD AS A FRIEND</small><div>{others.map(({ id, name }) =>
    <button key={id} disabled={busy} onClick={() => act('send_friend_request', { playerId: id })}>
      {asking.has(id) ? `✓ Accept ${name}` : `+ ${name}`}
    </button>)}</div></div>;
}

const initial = (name: string) => name.slice(0, 1).toUpperCase();
