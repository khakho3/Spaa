import { randomInt } from 'node:crypto';

import { GameError } from '../game/rules.js';
import { JsonFile } from '../storage/json_file.js';

export interface FriendPerson {
  id: string;
  name: string;
}

export interface FriendsView {
  /** What someone else types to send this player a request. */
  code: string;
  friends: Array<FriendPerson & { online: boolean }>;
  /** Waiting for this player's answer. */
  incoming: FriendPerson[];
  /** Waiting for the other person's answer. */
  outgoing: FriendPerson[];
}

interface FriendRecord {
  code: string;
  name: string | null;
  friends: string[];
}

/** A declined request is kept, so the same person cannot send it again and again. */
interface FriendRequest {
  from: string;
  to: string;
  declined: boolean;
  withdrawn: boolean;
}

interface StoredFriends {
  version: 1;
  players: Record<string, FriendRecord>;
  requests: FriendRequest[];
}

// Room codes have five characters, so the two cannot be confused.
const CODE_LENGTH = 6;
const CODE_ALPHABET = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
const FRIEND_LIMIT = 200;
const PENDING_LIMIT = 50;

/** Who is friends with whom, and who has asked. Player ids come from sign-in, never from a client. */
export class FriendStore {
  private readonly records = new Map<string, FriendRecord>();
  private readonly idByCode = new Map<string, string>();
  private requests: FriendRequest[] = [];
  private file: JsonFile | null = null;

  static async open(directory: string): Promise<FriendStore> {
    const store = new FriendStore();
    store.file = await JsonFile.open({
      directory,
      name: 'friends.json',
      label: 'friends',
      load: (stored) => store.load(stored as StoredFriends),
      snapshot: () => store.snapshot(),
    });
    return store;
  }

  /** Call whenever a player connects, so friends see the name they use now. */
  remember(playerId: string, name: string | null): void {
    const record = this.records.get(playerId);
    if (!record) {
      let code = makeCode();
      while (this.idByCode.has(code)) code = makeCode();
      this.records.set(playerId, { code, name, friends: [] });
      this.idByCode.set(code, playerId);
    } else if (name !== null && record.name !== name) {
      record.name = name;
    } else {
      return;
    }
    this.file?.scheduleSave();
  }

  /** The person a code belongs to. */
  findByCode(code: unknown): string {
    const cleaned = typeof code === 'string' ? code.replace(/[^a-z0-9]/gi, '').toUpperCase() : '';
    const id = this.idByCode.get(cleaned);
    if (cleaned.length !== CODE_LENGTH || !id) {
      throw new GameError('FRIEND_CODE_NOT_FOUND', 'No player has that friend code.');
    }
    return id;
  }

  /** Asks someone to be friends. If they had already asked, the two are friends at once. */
  sendRequest(from: string, to: string): void {
    if (from === to) throw new GameError('INVALID_FRIEND', 'That is your own friend code.');
    const mine = this.record(from);
    const theirs = this.record(to);
    if (mine.friends.includes(to)) {
      throw new GameError('ALREADY_FRIENDS', 'You are already friends.');
    }
    if (this.request(to, from)) {
      this.befriend(from, to);
      return;
    }
    const earlier = this.request(from, to);
    if (earlier) {
      if (!earlier.withdrawn) {
        throw new GameError('REQUEST_PENDING', 'You have already sent this player a request.');
      }
      earlier.withdrawn = false;
    } else {
      this.requireRoom(mine);
      this.requireRoom(theirs);
      const waiting = this.requests.filter((request) => request.from === from && !request.withdrawn);
      if (waiting.length >= PENDING_LIMIT) {
        throw new GameError('TOO_MANY_REQUESTS', 'Wait for some of your requests to be answered first.');
      }
      this.requests.push({ from, to, declined: false, withdrawn: false });
    }
    this.file?.scheduleSave();
  }

  answerRequest(playerId: string, from: string, accept: boolean): void {
    const request = this.request(from, playerId);
    if (!request || request.declined || request.withdrawn) {
      throw new GameError('REQUEST_NOT_FOUND', 'That request is no longer there.');
    }
    if (accept) {
      this.befriend(playerId, from);
      return;
    }
    request.declined = true;
    this.file?.scheduleSave();
  }

  /** Ends a friendship, or takes back a request that has not been answered. */
  remove(playerId: string, otherId: string): void {
    const mine = this.record(playerId);
    const request = this.request(playerId, otherId);
    if (mine.friends.includes(otherId)) {
      const theirs = this.record(otherId);
      mine.friends = mine.friends.filter((id) => id !== otherId);
      theirs.friends = theirs.friends.filter((id) => id !== playerId);
    } else if (request && !request.withdrawn) {
      if (request.declined) request.withdrawn = true;
      else this.requests = this.requests.filter((candidate) => candidate !== request);
    } else {
      throw new GameError('FRIEND_NOT_FOUND', 'That player is not in your list.');
    }
    this.file?.scheduleSave();
  }

  view(playerId: string, isOnline: (id: string) => boolean): FriendsView {
    const { code, friends } = this.record(playerId);
    const person = (id: string): FriendPerson => ({ id, name: this.records.get(id)?.name ?? 'Spa player' });
    return {
      code,
      friends: friends
        .map((id) => ({ ...person(id), online: isOnline(id) }))
        .sort((a, b) => Number(b.online) - Number(a.online) || a.name.localeCompare(b.name)),
      incoming: this.requests
        .filter(({ to, declined, withdrawn }) => to === playerId && !declined && !withdrawn)
        .map(({ from }) => person(from)),
      // A declined request still looks unanswered to the person who sent it.
      outgoing: this.requests
        .filter(({ from, withdrawn }) => from === playerId && !withdrawn)
        .map(({ to }) => person(to)),
    };
  }

  async flush(): Promise<void> {
    await this.file?.flush();
  }

  private befriend(a: string, b: string): void {
    const first = this.record(a);
    const second = this.record(b);
    this.requireRoom(first);
    this.requireRoom(second);
    first.friends.push(b);
    second.friends.push(a);
    this.requests = this.requests.filter(({ from, to }) =>
      !(from === a && to === b) && !(from === b && to === a));
    this.file?.scheduleSave();
  }

  private request(from: string, to: string): FriendRequest | undefined {
    return this.requests.find((request) => request.from === from && request.to === to);
  }

  private record(playerId: string): FriendRecord {
    const record = this.records.get(playerId);
    if (!record) throw new GameError('FRIEND_NOT_FOUND', 'That player could not be found.');
    return record;
  }

  private requireRoom(record: FriendRecord): void {
    if (record.friends.length >= FRIEND_LIMIT) {
      throw new GameError('FRIEND_LIMIT', `A friends list holds ${FRIEND_LIMIT} players.`);
    }
  }

  private load(stored: StoredFriends): void {
    const requests = [...stored.requests];
    for (const [id, record] of Object.entries(stored.players)) {
      this.records.set(id, record);
      this.idByCode.set(record.code, id);
    }
    this.requests = requests;
  }

  private snapshot(): StoredFriends {
    return { version: 1, players: Object.fromEntries(this.records), requests: this.requests };
  }
}

function makeCode(): string {
  return Array.from({ length: CODE_LENGTH }, () => CODE_ALPHABET[randomInt(CODE_ALPHABET.length)]).join('');
}
