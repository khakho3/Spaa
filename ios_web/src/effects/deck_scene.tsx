'use client';

import { useEffect, useRef } from 'react';
import { serverNow } from '../game/clock';
import { prefersReducedMotion } from './card_motion';
import { burst } from './effects_layer';
import {
  SHUFFLE_BEATS,
  SHUFFLE_CARDS,
  SHUFFLE_SECONDS,
  shufflePose,
  type BeatKind,
  type CardPose,
} from './shuffle_motion';
import { playSound } from './sound';
import type { BurstKind } from './particles';

/** `lifted` is the share of the deck in the packet taken off the top, from 0 to 1. */
export type DeckState =
  | { step: 'shuffling'; endsAt: number }
  | { step: 'choosing'; lifted: number }
  | { step: 'parted'; lifted: number }
  | { step: 'joined'; lifted: number };

const CARD_WIDTH = 62;
const CARD_HEIGHT = 88;
const CARD_THICKNESS = 0.8;
/** Room for every pose in the routine, in the routine's own units. */
const SCENE_WIDTH = 310;
const SCENE_HEIGHT = 280;
/** Each card is smeared over the path it covered in this much time. */
const SHUTTER_SECONDS = 0.03;
const MAX_SMEARS = 7;
const STEP_SECONDS = 0.62;
const HYPE_SECONDS = 0.6;

const BEAT_BURSTS: Record<BeatKind, BurstKind> = {
  riffle: 'riffle',
  slap: 'thud',
  whoosh: 'glint',
  thud: 'thud',
};

const clamp = (value: number) => Math.min(1, Math.max(0, value));
const mix = (from: number, to: number, amount: number) => from + (to - from) * amount;
const smooth = (value: number) => value * value * (3 - 2 * value);
const scatter = (card: number, salt: number) => {
  const value = Math.sin(card * 91.7 + salt * 47.3) * 43758.5453;
  return value - Math.floor(value);
};

/** The deck during the shuffle, the cut, and the joining of the two packets. */
export function DeckScene({ state, label }: { state: DeckState; label: string }) {
  const canvas = useRef<HTMLCanvasElement>(null);
  const scene = useRef<DeckPainter | null>(null);

  useEffect(() => {
    if (!canvas.current) return;
    const painter = new DeckPainter(canvas.current);
    scene.current = painter;
    return () => painter.stop();
  }, []);
  useEffect(() => scene.current?.show(state), [state]);

  return <div className="deck-space">
    <canvas ref={canvas} role="img" aria-label={label} onPointerDown={() => scene.current?.hype()} />
  </div>;
}

class DeckPainter {
  private readonly canvas: HTMLCanvasElement;
  private readonly still = prefersReducedMotion();
  private state: DeckState | null = null;
  private stepStarted = 0;
  /** False from the start of a cut or join until its packet touches the table. */
  private packetDown = true;
  private frame = 0;
  private previousFrame = 0;
  private previousPoses: CardPose[] = [];
  private lastBeat: number | null = null;
  private hypedAt = -Infinity;
  private shake = 0;
  private sprite: HTMLCanvasElement | null = null;
  /** How far each card has risen with the lifted packet, so a moving cut ripples. */
  private readonly held = new Array<number>(SHUFFLE_CARDS).fill(0);

  constructor(canvas: HTMLCanvasElement) {
    this.canvas = canvas;
  }

  show(state: DeckState): void {
    if (state.step !== this.state?.step) {
      this.stepStarted = performance.now();
      this.packetDown = state.step !== 'parted' && state.step !== 'joined';
    }
    this.state = state;
    if (this.frame === 0) this.frame = requestAnimationFrame(this.paint);
  }

  /** A tap makes the cards jump, on this phone only. */
  hype(): void {
    const now = performance.now();
    if (this.still || this.state?.step !== 'shuffling' || now - this.hypedAt < 350) return;
    this.hypedAt = now;
    const { x, y, unit } = this.layout();
    const box = this.canvas.getBoundingClientRect();
    for (const side of [-40, 0, 40]) burst('riffle', box.left + x + side * unit, box.top + y);
    playSound('slap');
  }

  stop(): void {
    cancelAnimationFrame(this.frame);
    this.frame = 0;
  }

  private layout() {
    const width = this.canvas.clientWidth;
    const height = this.canvas.clientHeight;
    const unit = Math.min(width / SCENE_WIDTH, height / SCENE_HEIGHT, 1.7);
    return { width, height, unit, x: width / 2, y: height * 0.53 };
  }

  private paint = (now: number): void => {
    this.frame = 0;
    const context = this.canvas.getContext('2d');
    if (!context || !this.state) return;
    const { width, height, unit, x, y } = this.layout();
    if (width === 0 || height === 0) {
      // Hidden, or just taken off the page: there is nothing to draw on yet.
      this.frame = requestAnimationFrame(this.paint);
      return;
    }
    const ratio = Math.min(2, window.devicePixelRatio || 1);
    const [pixelWidth, pixelHeight] = [Math.round(width * ratio), Math.round(height * ratio)];
    if (this.canvas.width !== pixelWidth || this.canvas.height !== pixelHeight) {
      this.canvas.width = pixelWidth;
      this.canvas.height = pixelHeight;
      this.sprite = null;
    }
    this.sprite ??= cardBackSprite(unit * ratio);
    const elapsed = Math.min(0.05, Math.max(0, (now - this.previousFrame) / 1000));
    this.previousFrame = now;

    const { poses, blurFrom } = this.poses(now, elapsed);
    context.setTransform(1, 0, 0, 1, 0, 0);
    context.clearRect(0, 0, pixelWidth, pixelHeight);
    this.shake *= Math.exp(-14 * elapsed);
    const jolt = Math.sin(now / 11) * this.shake * 4;
    const place = (pose: CardPose, alpha: number) => {
      const size = unit * ratio * pose.scale;
      const turn = (pose.angle * Math.PI) / 180;
      const [cos, sin] = [Math.cos(turn) * size, Math.sin(turn) * size];
      context.setTransform(cos, sin, -sin, cos,
        (x + pose.x * unit) * ratio, (y + pose.y * unit + jolt) * ratio);
      context.globalAlpha = alpha;
      context.drawImage(this.sprite!, -CARD_WIDTH / 2, -CARD_HEIGHT / 2, CARD_WIDTH, CARD_HEIGHT);
    };

    drawShadow(context, poses, x * ratio, y * ratio, unit * ratio);
    const order = poses.map((_, card) => card).sort((a, b) => poses[a].depth - poses[b].depth);
    for (const card of order) {
      const pose = poses[card];
      const start = blurFrom[card] ?? pose;
      const distance = Math.hypot(pose.x - start.x, pose.y - start.y) * unit;
      const smears = this.still ? 0 : Math.min(MAX_SMEARS, Math.round(distance / 4));
      for (let step = 0; step < smears; step += 1) {
        const amount = step / smears;
        place({
          x: mix(start.x, pose.x, amount),
          y: mix(start.y, pose.y, amount),
          angle: mix(start.angle, pose.angle, amount),
          scale: mix(start.scale, pose.scale, amount),
          depth: pose.depth,
        }, 0.08 + 0.26 * amount);
      }
      // A fast card is slightly see-through, the way a camera would catch it.
      place(pose, smears === 0 ? 1 : 1 - Math.min(0.3, distance / 180));
    }
    this.previousPoses = poses;
    if (!this.still) this.frame = requestAnimationFrame(this.paint);
  };

  private poses(now: number, elapsed: number): { poses: CardPose[]; blurFrom: CardPose[] } {
    const state = this.state!;
    const cards = Array.from({ length: SHUFFLE_CARDS }, (_, card) => card);
    if (state.step === 'shuffling') {
      const time = this.still
        ? SHUFFLE_SECONDS
        : SHUFFLE_SECONDS - (state.endsAt - serverNow()) / 1000;
      this.playBeats(time);
      return {
        poses: cards.map((card) => this.hyped(shufflePose(card, time), card, now)),
        blurFrom: cards.map((card) =>
          this.hyped(shufflePose(card, time - SHUTTER_SECONDS), card, now - SHUTTER_SECONDS * 1000)),
      };
    }
    const progress = this.still ? 1 : clamp((now - this.stepStarted) / 1000 / STEP_SECONDS);
    if (progress === 1 && !this.packetDown) {
      this.packetDown = true;
      this.cue('slap', state.step === 'parted' && state.lifted > 0 ? 58 : 0, 44);
    }
    return {
      poses: cards.map((card) => this.cutPose(card, state, smooth(progress), now, elapsed)),
      blurFrom: this.previousPoses,
    };
  }

  /** The two packets of a cut: rising together, laid side by side, then stacked again. */
  private cutPose(
    slot: number,
    state: Exclude<DeckState, { step: 'shuffling' }>,
    progress: number,
    now: number,
    elapsed: number,
  ): CardPose {
    const top = state.lifted > 0
      ? Math.min(SHUFFLE_CARDS - 1, Math.max(1, Math.round(state.lifted * SHUFFLE_CARDS)))
      : 0;
    const remaining = SHUFFLE_CARDS - top;
    const isLifted = slot >= remaining;
    const goal = state.step === 'choosing' && isLifted ? 1 : 0;
    this.held[slot] = this.still ? goal : mix(goal, this.held[slot], Math.exp(-12 * elapsed));
    const held = this.held[slot];
    const bob = this.still ? 0 : Math.sin(now / 420) * 2.5 * held;
    const whole: CardPose = {
      x: held * 14,
      y: -slot * CARD_THICKNESS - held * 34 + bob,
      angle: held * 7,
      scale: 1 + held * 0.05,
      depth: slot,
    };
    if (state.step === 'choosing' || top === 0) return whole;

    const inPacket = isLifted ? slot - remaining : slot;
    const parted: CardPose = {
      x: isLifted ? 58 : -58,
      y: -inPacket * CARD_THICKNESS,
      angle: isLifted ? 6 : -5,
      scale: 1,
      depth: slot,
    };
    const arc = Math.sin(Math.PI * progress);
    if (state.step === 'parted') {
      return between(whole, parted, progress, isLifted ? arc * 26 : 0);
    }
    const joined: CardPose = {
      x: 0,
      y: -(isLifted ? inPacket : top + slot) * CARD_THICKNESS,
      angle: 0,
      scale: 1,
      depth: isLifted ? slot : slot + SHUFFLE_CARDS,
    };
    return between(parted, joined, progress, isLifted ? 0 : arc * 44);
  }

  private hyped(pose: CardPose, card: number, now: number): CardPose {
    const since = (now - this.hypedAt) / 1000;
    if (since < 0 || since > HYPE_SECONDS) return pose;
    const jump = Math.sin((Math.PI * since) / HYPE_SECONDS);
    return {
      ...pose,
      x: pose.x + (scatter(card, 1) - 0.5) * 70 * jump,
      y: pose.y - (0.35 + scatter(card, 2)) * 46 * jump,
      angle: pose.angle + (scatter(card, 3) - 0.5) * 60 * jump,
    };
  }

  private playBeats(time: number): void {
    const last = this.lastBeat;
    this.lastBeat = time;
    // Joining late, or coming back to the tab, should not fire everything missed.
    if (last === null || time - last > 0.3) return;
    for (const beat of SHUFFLE_BEATS) {
      if (beat.at > last && beat.at <= time) this.cue(beat.kind, beat.x, beat.y);
    }
  }

  private cue(kind: BeatKind, beatX: number, beatY: number): void {
    playSound(kind);
    if (kind === 'slap') this.shake = 0.6;
    if (kind === 'thud') this.shake = 1;
    const { x, y, unit } = this.layout();
    const box = this.canvas.getBoundingClientRect();
    burst(BEAT_BURSTS[kind], box.left + x + beatX * unit, box.top + y + beatY * unit);
  }
}

function between(from: CardPose, to: CardPose, amount: number, lift: number): CardPose {
  return {
    x: mix(from.x, to.x, amount),
    y: mix(from.y, to.y, amount) - lift,
    angle: mix(from.angle, to.angle, amount),
    scale: mix(from.scale, to.scale, amount) + lift * 0.002,
    depth: to.depth,
  };
}

/** One soft shadow under everything: wide when the cards are spread, tight when stacked. */
function drawShadow(
  context: CanvasRenderingContext2D,
  poses: CardPose[],
  x: number,
  y: number,
  unit: number,
): void {
  const reach = Math.max(...poses.map((pose) => Math.abs(pose.x)));
  const [radiusX, radiusY] = [(reach + 52) * unit, 62 * unit];
  context.setTransform(1, 0, 0, radiusY / radiusX, x, y + 14 * unit);
  const shadow = context.createRadialGradient(0, 0, radiusX * 0.25, 0, 0, radiusX);
  shadow.addColorStop(0, 'rgb(14 7 3 / 0.5)');
  shadow.addColorStop(1, 'rgb(14 7 3 / 0)');
  context.globalAlpha = 1;
  context.fillStyle = shadow;
  context.fillRect(-radiusX, -radiusX, radiusX * 2, radiusX * 2);
}

/** The card back, drawn once and reused: maroon and cream weave with a black star on gold. */
function cardBackSprite(pixelsPerUnit: number): HTMLCanvasElement {
  const sprite = document.createElement('canvas');
  sprite.width = Math.ceil(CARD_WIDTH * pixelsPerUnit);
  sprite.height = Math.ceil(CARD_HEIGHT * pixelsPerUnit);
  const context = sprite.getContext('2d')!;
  context.scale(sprite.width / CARD_WIDTH, sprite.height / CARD_HEIGHT);
  context.beginPath();
  context.roundRect(0.5, 0.5, CARD_WIDTH - 1, CARD_HEIGHT - 1, 6);
  context.fillStyle = '#f4e8d0';
  context.fill();
  context.strokeStyle = '#3b1c1266';
  context.stroke();

  context.save();
  context.beginPath();
  context.roundRect(4, 4, CARD_WIDTH - 8, CARD_HEIGHT - 8, 4);
  context.clip();
  context.fillStyle = '#7d2f2b';
  context.fillRect(0, 0, CARD_WIDTH, CARD_HEIGHT);
  context.strokeStyle = '#ecd8b2';
  context.lineWidth = 1;
  for (let offset = -CARD_HEIGHT; offset < CARD_WIDTH + CARD_HEIGHT; offset += 6) {
    context.beginPath();
    context.moveTo(offset, 0);
    context.lineTo(offset + CARD_HEIGHT, CARD_HEIGHT);
    context.moveTo(offset, CARD_HEIGHT);
    context.lineTo(offset + CARD_HEIGHT, 0);
    context.stroke();
  }
  context.restore();

  context.beginPath();
  context.arc(CARD_WIDTH / 2, CARD_HEIGHT / 2, 12, 0, Math.PI * 2);
  context.fillStyle = '#f0b429';
  context.fill();
  context.strokeStyle = '#f4e8d0';
  context.lineWidth = 1.5;
  context.stroke();
  context.beginPath();
  for (let point = 0; point < 10; point += 1) {
    const radius = point % 2 === 0 ? 8.5 : 3.6;
    const turn = (point / 10) * Math.PI * 2;
    context.lineTo(CARD_WIDTH / 2 + Math.sin(turn) * radius, CARD_HEIGHT / 2 - Math.cos(turn) * radius);
  }
  context.fillStyle = '#17110c';
  context.fill();
  return sprite;
}
