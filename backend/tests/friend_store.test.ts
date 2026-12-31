import assert from 'node:assert/strict';
import { mkdtemp, rm } from 'node:fs/promises';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { beforeEach, describe, mock, test } from 'node:test';

import { FriendStore } from '../src/friends/friend_store.js';

const nobody = () => false;
const refusedWith = (code: string) => (error: { code?: string }) => error.code === code;
let store: FriendStore;

beforeEach(() => {
  store = new FriendStore();
  for (const name of ['ama', 'kofi', 'esi']) store.remember(name, name);
});
const names = (list: Array<{ name: string }>) => list.map(({ name }) => name);

describe('friend requests', () => {
  test('are sent by code, wait for an answer, and make both people friends', () => {
    const code = store.view('kofi', nobody).code;
    assert.match(code, /^[A-Z2-9]{6}$/);
    store.sendRequest('ama', store.findByCode(` ${code.toLowerCase().slice(0, 3)}-${code.slice(3)} `));
    assert.deepEqual(names(store.view('ama', nobody).outgoing), ['kofi']);
    assert.deepEqual(names(store.view('kofi', nobody).incoming), ['ama']);
    assert.deepEqual(store.view('kofi', nobody).friends, []);

    store.answerRequest('kofi', 'ama', true);
    assert.deepEqual(store.view('ama', (id) => id === 'kofi').friends, [{ id: 'kofi', name: 'kofi', online: true }]);
    assert.deepEqual(names(store.view('kofi', nobody).friends), ['ama']);
    assert.deepEqual(store.view('ama', nobody).outgoing, []);
    assert.throws(() => store.sendRequest('kofi', 'ama'), refusedWith('ALREADY_FRIENDS'));
  });

  test('from both sides make a friendship without an answer', () => {
    store.sendRequest('ama', 'kofi');
    store.sendRequest('kofi', 'ama');
    assert.deepEqual(names(store.view('ama', nobody).friends), ['kofi']);
    assert.deepEqual(store.view('kofi', nobody).incoming, []);
  });

  test('cannot be repeated once declined, and the sender is not told', () => {
    store.sendRequest('ama', 'kofi');
    store.answerRequest('kofi', 'ama', false);
    assert.deepEqual(names(store.view('ama', nobody).outgoing), ['kofi']);
    assert.throws(() => store.sendRequest('ama', 'kofi'), refusedWith('REQUEST_PENDING'));
    store.remove('ama', 'kofi');
    assert.deepEqual(store.view('ama', nobody).outgoing, []);
    store.sendRequest('ama', 'kofi');
    assert.deepEqual(store.view('kofi', nobody).incoming, [], 'still hidden from the person who said no');
    assert.throws(() => store.answerRequest('kofi', 'ama', true), refusedWith('REQUEST_NOT_FOUND'));
    // Changing their mind is up to the person who declined.
    store.sendRequest('kofi', 'ama');
    assert.deepEqual(names(store.view('kofi', nobody).friends), ['ama']);
  });

  test('cannot be answered by anyone else, sent to oneself, or sent to an unknown code', () => {
    store.sendRequest('ama', 'kofi');
    assert.throws(() => store.answerRequest('esi', 'ama', true), refusedWith('REQUEST_NOT_FOUND'));
    assert.throws(() => store.answerRequest('ama', 'kofi', true), refusedWith('REQUEST_NOT_FOUND'));
    assert.throws(() => store.sendRequest('ama', 'ama'), refusedWith('INVALID_FRIEND'));
    for (const code of ['', 'NOBODY1', null, { $gt: '' }]) {
      assert.throws(() => store.findByCode(code), refusedWith('FRIEND_CODE_NOT_FOUND'));
    }
  });

  test('can be taken back, and friends can be removed', () => {
    store.sendRequest('ama', 'kofi');
    store.remove('ama', 'kofi');
    assert.deepEqual(store.view('kofi', nobody).incoming, []);
    store.sendRequest('ama', 'kofi');
    store.answerRequest('kofi', 'ama', true);
    store.remove('kofi', 'ama');
    assert.deepEqual(store.view('ama', nobody).friends, []);
    assert.throws(() => store.remove('kofi', 'ama'), refusedWith('FRIEND_NOT_FOUND'));
  });
});

test('friends, requests, and codes survive a restart', async (context) => {
  mock.method(console, 'log', () => {});
  const folder = await mkdtemp(join(tmpdir(), 'spa-friends-'));
  context.after(() => rm(folder, { recursive: true, force: true }));
  const first = await FriendStore.open(folder);
  for (const name of ['ama', 'kofi', 'esi']) first.remember(name, name);
  first.sendRequest('ama', 'kofi');
  first.answerRequest('kofi', 'ama', true);
  first.sendRequest('esi', 'ama');
  const before = first.view('ama', nobody);
  await first.flush();

  const second = await FriendStore.open(folder);
  second.remember('ama', null);
  assert.deepEqual(second.view('ama', nobody), before);
  assert.equal(second.findByCode(before.code), 'ama');
  await second.flush();
});
