import assert from 'node:assert/strict';
import { test } from 'node:test';

import { advance, createBurst, type BurstKind } from '../src/effects/particles.ts';

const KINDS: BurstKind[] = ['landing', 'trickWon', 'dryWin', 'confetti', 'riffle', 'thud', 'glint', 'ember'];

test('every burst ends by itself, so the frame loop can stop', () => {
  for (const kind of KINDS) {
    let alive = createBurst(kind, 100, 100);
    assert.ok(alive.length > 0, kind);
    for (let time = 0; time < 4; time += 1 / 60) {
      alive = alive.filter((particle) => advance(particle, 1 / 60));
      for (const { x, y } of alive) assert.ok(Number.isFinite(x) && Number.isFinite(y), kind);
    }
    assert.equal(alive.length, 0, `${kind} still has ${alive.length} particles after 4 seconds`);
  }
});

test('a rarer win makes a bigger burst', () => {
  const size = (kind: BurstKind) => createBurst(kind, 0, 0).length;
  assert.ok(size('landing') < size('trickWon'));
  assert.ok(size('trickWon') < size('dryWin'));
});

test('confetti goes up before gravity brings it down', () => {
  const pieces = createBurst('confetti', 0, 0);
  for (let time = 0; time < 0.2; time += 1 / 60) for (const piece of pieces) advance(piece, 1 / 60);
  assert.ok(pieces.every((piece) => piece.y < 0));
  for (let time = 0; time < 1.8; time += 1 / 60) for (const piece of pieces) advance(piece, 1 / 60);
  assert.ok(pieces.every((piece) => piece.vy > 0));
});
