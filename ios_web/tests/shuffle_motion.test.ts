import assert from 'node:assert/strict';
import { readFileSync, writeFileSync } from 'node:fs';
import { test } from 'node:test';

import {
  SHUFFLE_BEATS,
  SHUFFLE_CARDS,
  SHUFFLE_SECONDS,
  shuffleLabel,
  shufflePose,
} from '../src/effects/shuffle_motion.ts';

const FRAME = 1 / 60;
const cards = Array.from({ length: SHUFFLE_CARDS }, (_, card) => card);

test('no card ever jumps between two frames', () => {
  for (const card of cards) {
    let previous = shufflePose(card, 0);
    for (let time = FRAME; time <= SHUFFLE_SECONDS; time += FRAME) {
      const pose = shufflePose(card, time);
      const moved = Math.hypot(pose.x - previous.x, pose.y - previous.y);
      const turned = Math.abs(pose.angle - previous.angle) % 180;
      const at = `card ${card} at ${time.toFixed(2)}s (${shuffleLabel(time)})`;
      assert.ok(moved < 26, `${at} moved ${moved.toFixed(1)}`);
      assert.ok(Math.min(turned, 180 - turned) < 16, `${at} turned ${turned.toFixed(1)}`);
      assert.ok(Math.abs(pose.scale - previous.scale) < 0.03, `${at} changed size`);
      previous = pose;
    }
  }
});

test('the deck starts and ends squared, with every card in its own place', () => {
  for (const time of [0, SHUFFLE_SECONDS]) {
    const poses = cards.map((card) => shufflePose(card, time));
    for (const pose of poses) {
      assert.ok(Math.abs(pose.x) < 0.01, `x is ${pose.x}`);
      assert.ok(Math.abs(pose.angle % 180) < 0.01, `angle is ${pose.angle}`);
    }
    assert.equal(new Set(poses.map((pose) => pose.y.toFixed(2))).size, SHUFFLE_CARDS);
  }
});

test('the cards really are shuffled, and stay inside the scene', () => {
  const order = [...cards].sort((a, b) => shufflePose(a, SHUFFLE_SECONDS).depth - shufflePose(b, SHUFFLE_SECONDS).depth);
  assert.notDeepEqual(order, cards);
  for (const card of cards) {
    for (let time = 0; time <= SHUFFLE_SECONDS; time += FRAME) {
      const { x, y } = shufflePose(card, time);
      assert.ok(Math.abs(x) <= 112 && y >= -92 && y <= 78, `card ${card} at ${time}: ${x}, ${y}`);
    }
  }
});

test('something happens at least every second and a half', () => {
  const moments = [0, ...SHUFFLE_BEATS.map((beat) => beat.at), SHUFFLE_SECONDS];
  for (let index = 1; index < moments.length; index += 1) {
    const gap = moments[index]! - moments[index - 1]!;
    assert.ok(gap >= 0 && gap < 1.5, `a ${gap.toFixed(2)}s gap before ${moments[index]}`);
  }
});

test('times outside the routine hold the first or last picture', () => {
  assert.deepEqual(shufflePose(3, -5), shufflePose(3, 0));
  assert.deepEqual(shufflePose(3, 99), shufflePose(3, SHUFFLE_SECONDS));
});

test('the Android app shuffles in exactly the same way', () => {
  const file = new URL('../../android_app/test/fixtures/shuffle_poses.json', import.meta.url);
  const round = (value: number) => Math.round(value * 1000) / 1000;
  const poses = [];
  for (let time = 0; time <= SHUFFLE_SECONDS; time += 0.23) {
    for (const card of [0, 5, 13, 14, 22, 27]) {
      const { x, y, angle, scale, depth } = shufflePose(card, round(time));
      poses.push([round(time), card, ...[x, y, angle, scale, depth].map(round)]);
    }
  }
  const beats = SHUFFLE_BEATS.map(({ at, kind, x, y }) => [round(at), kind, x, y]);
  const routine = JSON.stringify({ beats, poses });
  // After changing the routine, run this once with UPDATE_SHUFFLE=1 and make the
  // same change in android_app/lib/effects/shuffle_motion.dart.
  if (process.env.UPDATE_SHUFFLE) writeFileSync(file, `${routine}\n`);
  assert.equal(routine, readFileSync(file, 'utf8').trim());
});
