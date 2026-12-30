/**
 * The 10-second shuffle routine as a pure function of time. Every phone works out
 * the same picture from the server's clock, so the whole table watches one shuffle.
 * android_app/lib/effects/shuffle_motion.dart is the same routine; keep them equal.
 *
 * Units: a card is 62 x 88, and (0, 0) is where the squared deck rests.
 */
export const SHUFFLE_SECONDS = 10;
export const SHUFFLE_CARDS = 28;

export interface CardPose {
  x: number;
  y: number;
  /** Degrees clockwise. */
  angle: number;
  scale: number;
  /** Higher cards are drawn on top. */
  depth: number;
}

export type BeatKind = 'riffle' | 'slap' | 'whoosh' | 'thud';

/** A moment worth a sound and a few particles. */
export interface ShuffleBeat {
  at: number;
  kind: BeatKind;
  x: number;
  y: number;
}

interface Stage {
  label: string;
  start: number;
  seconds: number;
  /** Where each card sits in the deck before and after the stage. */
  from: number[];
  to: number[];
  pose: (card: number, progress: number, stage: Stage) => CardPose;
}

const CARD_THICKNESS = 0.8;
const HALF = SHUFFLE_CARDS / 2;
const TAU = Math.PI * 2;

const clamp = (value: number) => Math.min(1, Math.max(0, value));
const between = (value: number, start: number, end: number) => clamp((value - start) / (end - start));
const mix = (from: number, to: number, amount: number) => from + (to - from) * amount;
const smooth = (value: number) => value * value * (3 - 2 * value);
const easeOut = (value: number) => 1 - (1 - value) ** 3;
/** Rises from 0 to 1 and back to 0. */
const hump = (value: number) => Math.sin(Math.PI * clamp(value));
/** A steady pseudo-random number from 0 to 1 for each card. */
const scatter = (card: number, salt: number) => {
  const value = Math.sin(card * 127.1 + salt * 311.7) * 43758.5453;
  return value - Math.floor(value);
};

function resting(slot: number): CardPose {
  return { x: 0, y: -slot * CARD_THICKNESS, angle: 0, scale: 1, depth: slot };
}

const interleaved = (slot: number) => (slot < HALF ? slot * 2 : (slot - HALF) * 2 + 1);

/** Splits the deck, flicks the halves together, then arches them into a bridge. */
function riffle(card: number, progress: number, { from, to }: Stage): CardPose {
  const before = from[card]!;
  const after = to[card]!;
  const side = before < HALF ? -1 : 1;
  const split = smooth(between(progress, 0, 0.17));
  const dropStart = 0.19 + (after / SHUFFLE_CARDS) * 0.4;
  const drop = smooth(between(progress, dropStart, dropStart + 0.12));
  const square = smooth(between(progress, 0.72, 0.8));
  const arch = hump(between(progress, 0.8, 1));
  const height = after / (SHUFFLE_CARDS - 1) - 0.5;
  const heightInHalf = before < HALF ? before : before - HALF;
  // Dropped cards stay offset like meshed teeth until the deck is squared.
  const meshed = side * 9 * (1 - square);
  return {
    x: mix(side * 68 * split, meshed, drop) + arch * height * 84,
    y: mix(
      -mix(before, heightInHalf, split) * CARD_THICKNESS - split * 4,
      -after * CARD_THICKNESS,
      drop,
    ) - hump(drop) * 30 - arch * (24 - Math.abs(height) * 34),
    angle: mix(side * 17 * split, side * 5 * (1 - square), drop) + arch * height * 46,
    scale: 1 + hump(drop) * 0.07,
    depth: drop > 0 ? after + SHUFFLE_CARDS : before,
  };
}

const CHOPS = [8, 6, 9, 5];

/** Lifts packets from under the deck and slaps them on top, left and right. */
function overhand(card: number, progress: number, { from }: Stage): CardPose {
  const chop = Math.min(CHOPS.length - 1, Math.floor(progress * CHOPS.length));
  const local = progress * CHOPS.length - chop;
  let slot = from[card]!;
  for (let done = 0; done < chop; done += 1) slot = chopped(slot, CHOPS[done]!);
  const size = CHOPS[chop]!;
  const next = chopped(slot, size);
  const side = chop % 2 === 0 ? 1 : -1;
  if (slot >= size) {
    const fall = smooth(between(local, 0.2, 0.6));
    return { ...resting(mix(slot, next, fall)), depth: slot };
  }
  const travel = smooth(between(local, 0, 0.94));
  const swing = hump(travel);
  return {
    x: side * 86 * swing,
    y: -mix(slot, next, travel) * CARD_THICKNESS - swing * 40,
    angle: side * 20 * swing,
    scale: 1 + swing * 0.08,
    // Behind the deck on the way out, in front of it on the way back.
    depth: travel < 0.5 ? slot - SHUFFLE_CARDS : slot + SHUFFLE_CARDS,
  };
}

function chopped(slot: number, size: number): number {
  return slot < size ? slot + SHUFFLE_CARDS - size : slot - size;
}

/** Throws the cards into two rings that whirl in opposite directions, then gathers them. */
function wash(card: number, progress: number, { from, to }: Stage): CardPose {
  const outer = card % 2 === 0;
  const spread = easeOut(between(progress, 0, 0.24)) * (1 - smooth(between(progress, 0.78, 0.99)));
  const whirl = smooth(clamp(progress));
  const turn = (card / SHUFFLE_CARDS) * TAU + (outer ? 1 : -1) * whirl * TAU * (outer ? 1.35 : 1.1);
  const slot = progress < 0.5 ? from[card]! : to[card]!;
  const y = Math.sin(turn) * (outer ? 74 : 34) * spread - slot * CARD_THICKNESS * (1 - spread);
  return {
    x: Math.cos(turn) * (outer ? 104 : 54) * spread,
    y,
    // The back looks the same upside down, so half turns settle without a jump.
    angle: whirl * 180 * (2 + Math.round(scatter(card, 1) * 3)) * (outer ? 1 : -1),
    scale: 1 - spread * 0.12,
    depth: mix(slot, 40 + y, clamp(spread * 4)),
  };
}

/** Draws the deck into an arc and sends one wave along it. */
function ribbon(card: number, progress: number, { from }: Stage): CardPose {
  const slot = from[card]!;
  const along = slot / (SHUFFLE_CARDS - 1) - 0.5;
  const delay = (along + 0.5) * 0.1;
  const spread = smooth(between(progress, delay, 0.28 + delay)) *
    (1 - smooth(between(progress, 0.7 + (0.1 - delay), 0.88 + (0.1 - delay))));
  const wavePosition = mix(-0.8, 0.8, between(progress, 0.3, 0.74));
  const wave = Math.exp(-(((along - wavePosition) / 0.13) ** 2)) * spread;
  return {
    x: along * 218 * spread,
    y: mix(-slot * CARD_THICKNESS, along * along * 104 - 20, spread) - wave * 38,
    angle: along * 44 * spread + wave * 10,
    scale: 1 - spread * 0.1 + wave * 0.12,
    depth: slot,
  };
}

/** Knocks the edges square on the table, twice. */
function square(card: number, progress: number, { from }: Stage): CardPose {
  const slot = from[card]!;
  const knock = Math.abs(Math.sin(progress * TAU));
  const loose = (1 - smooth(clamp(progress * 1.3))) * smooth(clamp(progress * 12));
  return {
    ...resting(slot),
    x: (scatter(card, 2) - 0.5) * 14 * loose,
    y: -slot * CARD_THICKNESS - knock * 20 * (progress < 0.5 ? 1 : 0.6),
    angle: (scatter(card, 3) - 0.5) * 16 * loose + knock * (progress < 0.5 ? -4 : 3),
  };
}

const ROUTINE: Pick<Stage, 'label' | 'seconds' | 'pose'>[] = [
  { label: 'Riffle', seconds: 2.5, pose: riffle },
  { label: 'Overhand', seconds: 2.3, pose: overhand },
  { label: 'Table wash', seconds: 2.6, pose: wash },
  { label: 'Ribbon', seconds: 1.7, pose: ribbon },
  { label: 'Square up', seconds: 0.9, pose: square },
];

const STAGES: Stage[] = (() => {
  const stages: Stage[] = [];
  let start = 0;
  let slots = Array.from({ length: SHUFFLE_CARDS }, (_, card) => card);
  for (const step of ROUTINE) {
    const from = slots;
    // The four chops add up to the whole deck, so an overhand ends as it began.
    if (step.pose === riffle) slots = from.map(interleaved);
    if (step.pose === wash) slots = from.map((slot) => (slot * 11 + 5) % SHUFFLE_CARDS);
    stages.push({ ...step, start, from, to: slots });
    start += step.seconds;
  }
  return stages;
})();

/** The moves in order, for showing how far the shuffle has got. */
export const SHUFFLE_MOVES = STAGES.map(({ label, start, seconds }) => ({ label, start, seconds }));

function stageAt(seconds: number): Stage {
  return STAGES.findLast((stage) => seconds >= stage.start) ?? STAGES[0]!;
}

/** Where one card is after `seconds` of shuffling. */
export function shufflePose(card: number, seconds: number): CardPose {
  const time = Math.min(SHUFFLE_SECONDS, Math.max(0, seconds));
  const stage = stageAt(time);
  return stage.pose(card, clamp((time - stage.start) / stage.seconds), stage);
}

export function shuffleLabel(seconds: number): string {
  return stageAt(seconds).label;
}

/** Every sound and particle cue in the routine, in order. */
export const SHUFFLE_BEATS: ShuffleBeat[] = (() => {
  const beats: ShuffleBeat[] = [];
  const add = (stage: number, progress: number, kind: BeatKind, x = 0, y = 0) => {
    const { start, seconds } = STAGES[stage]!;
    beats.push({ at: start + progress * seconds, kind, x, y });
  };
  for (let drop = 0; drop < SHUFFLE_CARDS; drop += 2) {
    add(0, 0.27 + (drop / SHUFFLE_CARDS) * 0.4, 'riffle', drop % 4 === 0 ? -12 : 12, -30);
  }
  add(0, 0.8, 'slap', 0, 44);
  add(0, 0.86, 'whoosh');
  CHOPS.forEach((_, chop) => add(1, (chop + 0.93) / CHOPS.length, 'slap', 0, 44));
  add(2, 0.02, 'whoosh');
  add(2, 0.46, 'whoosh');
  add(2, 0.97, 'slap', 0, 44);
  for (let card = 0; card < 7; card += 1) add(3, 0.06 + card * 0.04, 'riffle', -96 + card * 32, 0);
  add(3, 0.72, 'whoosh');
  add(3, 0.96, 'slap', 0, 44);
  add(4, 0.5, 'thud', 0, 44);
  add(4, 0.99, 'thud', 0, 44);
  return beats.sort((a, b) => a.at - b.at);
})();
