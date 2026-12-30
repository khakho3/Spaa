/**
 * How cards move across the table, and the motion blur that follows them.
 * android_app/lib/effects/card_motion.dart uses the same curves.
 */
export interface Pose {
  /** Pixels from the card's resting place. */
  x: number;
  y: number;
  /** Degrees clockwise. */
  angle: number;
  scale: number;
  opacity?: number;
}

/** When a thrown card hits the table, and when it has stopped moving. */
export const LANDING_MS = 760;
export const THROW_MS = 1300;
export const DEAL_MS = 480;

/**
 * Motion blur is drawn with fading copies of the card, each a few milliseconds
 * behind the last. The trail is therefore long while the card is fast, short as it
 * slows, and hidden exactly underneath once the card is still.
 */
export const THROW_BLUR_COPIES = 7;
/** Fewer for the deal, where three cards are in the air at once. */
export const DEAL_BLUR_COPIES = 4;
const BLUR_LAG_MS = 11;
const KEYFRAME_MS = 28;

const clamp = (value: number) => Math.min(1, Math.max(0, value));
const mix = (from: number, to: number, amount: number) => from + (to - from) * amount;
const easeOut = (value: number) => 1 - (1 - value) ** 3;
const easeInOut = (value: number) =>
  value < 0.5 ? 4 * value ** 3 : 1 - (2 - 2 * value) ** 3 / 2;

/** True when the player has asked their phone to cut down on movement. */
export const prefersReducedMotion = () =>
  window.matchMedia('(prefers-reduced-motion: reduce)').matches;

/** A short wind-up, a fast flight, and a slap on the table. */
export function throwPose(from: Pose, restAngle: number, ms: number): Pose {
  const flight = clamp(ms / LANDING_MS);
  const windUp = Math.sin(Math.PI * clamp(ms / 200)) * 0.05;
  const travel = easeInOut(clamp((ms - 60) / (LANDING_MS - 60))) - windUp;
  const curve = Math.sin(Math.PI * flight) * 0.12;
  // Rises slowly and drops quickly, so the card lands with a slap.
  const height = Math.sin(Math.PI * flight ** 1.6);
  const landed = Math.max(0, ms - LANDING_MS) / 1000;
  const wobble = Math.exp(-8 * landed) * Math.sin(30 * landed);
  return {
    x: from.x * (1 - travel) - from.y * curve,
    y: from.y * (1 - travel) + from.x * curve,
    angle: mix(from.angle, restAngle, easeOut(flight)) + wobble * 6,
    scale: mix(from.scale, 1, flight) + height * 0.3 - wobble * 0.08,
  };
}

/** A card flicked from the deck to a player, vanishing into their hand. */
export function dealPose(to: { x: number; y: number }, turn: number, ms: number): Pose {
  const flight = clamp(ms / DEAL_MS);
  const travel = easeOut(flight);
  return {
    x: to.x * travel,
    y: to.y * travel,
    angle: turn * travel,
    scale: 1 + Math.sin(Math.PI * flight) * 0.2,
    opacity: clamp((1 - flight) / 0.15),
  };
}

/**
 * Animates the `.mover` children of an element. The last one is the card itself;
 * the ones before it are its blur copies. Returns a function that stops everything.
 */
export function fly(
  host: HTMLElement,
  poseAt: (ms: number) => Pose,
  duration: number,
  delay = 0,
): () => void {
  const movers = [...host.querySelectorAll<HTMLElement>(':scope > .mover')];
  const steps = Math.ceil(duration / KEYFRAME_MS);
  const path = Array.from({ length: steps + 1 }, (_, step) => poseAt((step / steps) * duration));
  const transform = path.map(({ x, y, angle, scale }) =>
    `translate(${x}px, ${y}px) rotate(${angle}deg) scale(${scale})`);
  const animations = movers.map((mover, index) => {
    const behind = movers.length - 1 - index;
    const strength = behind === 0 ? 1 : 0.42 * (1 - behind / movers.length);
    const opacity = path.map((pose) => (pose.opacity ?? 1) * strength);
    return mover.animate({ transform, opacity }, {
      duration,
      delay: delay + behind * BLUR_LAG_MS,
      fill: 'backwards',
    });
  });
  return () => animations.forEach((animation) => animation.cancel());
}
