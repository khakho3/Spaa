/**
 * A small particle system drawn on one canvas above the page. Nothing runs while
 * the screen is quiet: the frame loop starts with a burst and stops with the last
 * particle. android_app/lib/effects/particles.dart uses the same recipes.
 */
export type BurstKind =
  | 'landing'
  | 'trickWon'
  | 'dryWin'
  | 'confetti'
  | 'riffle'
  | 'thud'
  | 'glint'
  | 'ember';

type Shape = 'spark' | 'dust' | 'flake' | 'star' | 'ring';
type Range = readonly [low: number, high: number];

interface Emitter {
  shape: Shape;
  count: number;
  /** Pixels per second. */
  speed: Range;
  /** Degrees, with 0 pointing right and 90 pointing down. */
  direction: Range;
  /** Seconds. */
  life: Range;
  size: Range;
  colors: readonly string[];
  gravity?: number;
  /** How quickly the air slows it: 0 never, 5 almost at once. */
  drag?: number;
  /** Squashes vertical movement so bursts lie flat on the table. */
  flatten?: number;
  /** Starts particles on the rim of a circle this wide, clear of the card in the middle. */
  spread?: number;
}

export interface Particle {
  shape: Shape;
  x: number;
  y: number;
  vx: number;
  vy: number;
  gravity: number;
  drag: number;
  age: number;
  life: number;
  size: number;
  angle: number;
  spin: number;
  color: string;
}

/** Everything drawn this frame is smeared over this many seconds of travel. */
const SHUTTER_SECONDS = 0.028;
const MAX_PARTICLES = 360;
const MAX_FRAME_SECONDS = 0.05;

const GOLD = ['#ffe9a8', '#ffc21c', '#f0a500'];
const DUST = ['#e6caa0', '#c49a68'];
const EMBER = ['#fff1c4', '#ffb020', '#ff6a1f', '#e2321c'];
/** Red, gold, and green, with the black star. */
const GHANA = ['#ce1126', '#fcd116', '#19a05c'];

const RECIPES: Record<BurstKind, Emitter[]> = {
  landing: [
    { shape: 'dust', count: 11, speed: [60, 170], direction: [0, 360], life: [0.35, 0.8], size: [9, 20], colors: DUST, drag: 3.4, spread: 36 },
    { shape: 'spark', count: 12, speed: [170, 380], direction: [0, 360], life: [0.2, 0.48], size: [1.4, 2.6], colors: GOLD, drag: 3.6, spread: 34 },
  ],
  trickWon: [
    { shape: 'ring', count: 1, speed: [0, 0], direction: [0, 0], life: [0.5, 0.5], size: [64, 64], colors: ['#ffc21c'] },
    { shape: 'spark', count: 26, speed: [120, 380], direction: [0, 360], life: [0.35, 0.85], size: [1.4, 2.8], colors: GOLD, gravity: 260, drag: 2.2, spread: 20 },
    { shape: 'star', count: 6, speed: [40, 150], direction: [200, 340], life: [0.6, 1.1], size: [5, 9], colors: GOLD, gravity: 60, drag: 1.6, spread: 24 },
  ],
  dryWin: [
    { shape: 'ring', count: 2, speed: [0, 0], direction: [0, 0], life: [0.5, 0.8], size: [80, 130], colors: ['#ff8a1f', '#ffd35c'] },
    { shape: 'spark', count: 64, speed: [160, 620], direction: [0, 360], life: [0.4, 1.1], size: [1.6, 3.4], colors: EMBER, gravity: 220, drag: 2, spread: 16 },
    { shape: 'dust', count: 14, speed: [30, 120], direction: [220, 320], life: [0.6, 1.2], size: [14, 30], colors: ['#ff9d3c', '#ffcf6b'], gravity: -120, drag: 1.4, spread: 26 },
    { shape: 'star', count: 12, speed: [80, 240], direction: [200, 340], life: [0.8, 1.5], size: [6, 12], colors: GOLD, gravity: 90, drag: 1.4, spread: 20 },
  ],
  confetti: [
    { shape: 'flake', count: 46, speed: [320, 900], direction: [248, 292], life: [2.2, 3.6], size: [6, 11], colors: GHANA, gravity: 420, drag: 1.5, spread: 30 },
    { shape: 'star', count: 7, speed: [300, 760], direction: [250, 290], life: [2, 3.2], size: [8, 13], colors: ['#111111', '#fcd116'], gravity: 420, drag: 1.5, spread: 30 },
  ],
  riffle: [
    { shape: 'spark', count: 5, speed: [110, 320], direction: [200, 340], life: [0.25, 0.6], size: [1.2, 2.4], colors: GOLD, gravity: 420, drag: 1.6, spread: 14 },
  ],
  thud: [
    { shape: 'dust', count: 14, speed: [80, 230], direction: [0, 360], life: [0.4, 0.85], size: [9, 22], colors: DUST, drag: 3, flatten: 0.25, spread: 46 },
    { shape: 'spark', count: 10, speed: [150, 340], direction: [190, 350], life: [0.25, 0.6], size: [1.3, 2.5], colors: GOLD, gravity: 460, drag: 1.4, flatten: 0.8, spread: 42 },
  ],
  glint: [
    { shape: 'spark', count: 14, speed: [120, 300], direction: [0, 360], life: [0.3, 0.7], size: [1.1, 2.2], colors: GOLD, drag: 2.6, flatten: 0.7, spread: 60 },
  ],
  ember: [
    { shape: 'spark', count: 2, speed: [20, 70], direction: [250, 290], life: [1.1, 2.2], size: [1.4, 2.8], colors: EMBER, gravity: -34, drag: 0.4, spread: 6 },
  ],
};

export function createBurst(kind: BurstKind, x: number, y: number, random = Math.random): Particle[] {
  const pick = ([low, high]: Range) => low + (high - low) * random();
  return RECIPES[kind].flatMap((emitter) =>
    Array.from({ length: emitter.count }, () => {
      const direction = (pick(emitter.direction) * Math.PI) / 180;
      const speed = pick(emitter.speed);
      const flatten = emitter.flatten ?? 1;
      const start = (emitter.spread ?? 0) * (0.7 + 0.3 * random());
      return {
        shape: emitter.shape,
        x: x + Math.cos(direction) * start,
        y: y + Math.sin(direction) * start * flatten,
        vx: Math.cos(direction) * speed,
        vy: Math.sin(direction) * speed * flatten,
        gravity: emitter.gravity ?? 0,
        drag: emitter.drag ?? 0,
        age: 0,
        life: pick(emitter.life),
        size: pick(emitter.size),
        angle: random() * Math.PI * 2,
        spin: (random() - 0.5) * 14,
        color: emitter.colors[Math.floor(random() * emitter.colors.length)]!,
      };
    }),
  );
}

/** Moves a particle forward and reports whether it is still alive. */
export function advance(particle: Particle, seconds: number): boolean {
  particle.age += seconds;
  if (particle.age >= particle.life) return false;
  const slowdown = Math.exp(-particle.drag * seconds);
  particle.vx *= slowdown;
  particle.vy = particle.vy * slowdown + particle.gravity * seconds;
  particle.x += particle.vx * seconds;
  particle.y += particle.vy * seconds;
  particle.angle += particle.spin * seconds;
  return true;
}

function draw(context: CanvasRenderingContext2D, particle: Particle): void {
  const { x, y, size, color, angle } = particle;
  const progress = particle.age / particle.life;
  const fade = 1 - progress;
  context.fillStyle = color;
  context.strokeStyle = color;
  switch (particle.shape) {
    case 'spark':
      // Motion blur: a streak from where it was when the shutter opened.
      context.globalAlpha = Math.min(1, fade * 1.6);
      context.lineWidth = size * (0.5 + fade * 0.5);
      context.beginPath();
      context.moveTo(x - particle.vx * SHUTTER_SECONDS, y - particle.vy * SHUTTER_SECONDS);
      context.lineTo(x + 0.01, y);
      context.stroke();
      return;
    case 'dust': {
      const radius = size * (0.6 + progress);
      const cloud = context.createRadialGradient(x, y, 0, x, y, radius);
      cloud.addColorStop(0, `${color}88`);
      cloud.addColorStop(1, `${color}00`);
      context.globalAlpha = fade * 0.8;
      context.fillStyle = cloud;
      context.fillRect(x - radius, y - radius, radius * 2, radius * 2);
      return;
    }
    case 'ring':
      context.globalAlpha = fade * fade;
      context.lineWidth = 1 + fade * 4;
      context.beginPath();
      context.arc(x, y, size * (0.35 + (1 - fade ** 3) * 0.75), 0, Math.PI * 2);
      context.stroke();
      return;
    case 'flake': {
      // Paper turns over as it falls, and smears while it is still quick.
      const turning = Math.cos(particle.age * 9 + angle);
      for (const [lag, alpha] of [[SHUTTER_SECONDS, 0.3], [0, 1]] as const) {
        context.save();
        context.globalAlpha = Math.min(1, fade * 3) * alpha;
        context.translate(x - particle.vx * lag, y - particle.vy * lag);
        context.rotate(angle);
        context.fillRect(-size / 2, (-size / 3) * turning, size, (size / 1.5) * turning);
        context.restore();
      }
      return;
    }
    case 'star':
      context.save();
      context.globalAlpha = Math.min(1, fade * 2.4);
      context.translate(x, y);
      context.rotate(angle);
      context.beginPath();
      for (let point = 0; point < 10; point += 1) {
        const radius = point % 2 === 0 ? size : size * 0.42;
        const turn = (point / 10) * Math.PI * 2;
        context.lineTo(Math.sin(turn) * radius, -Math.cos(turn) * radius);
      }
      context.fill();
      context.restore();
  }
}

export class ParticleField {
  private particles: Particle[] = [];
  private frame = 0;
  private previous = 0;
  private ratio = 1;
  private readonly canvas: HTMLCanvasElement;

  constructor(canvas: HTMLCanvasElement) {
    this.canvas = canvas;
  }

  /** Coordinates are CSS pixels measured from the canvas's top left corner. */
  burst(kind: BurstKind, x: number, y: number): void {
    // Past the limit the oldest particles go first; they are nearly invisible anyway.
    this.particles = [...this.particles, ...createBurst(kind, x, y)].slice(-MAX_PARTICLES);
    if (this.frame !== 0) return;
    this.fitCanvas();
    this.previous = performance.now();
    this.frame = requestAnimationFrame(this.tick);
  }

  stop(): void {
    cancelAnimationFrame(this.frame);
    this.frame = 0;
    this.particles = [];
    this.clear();
  }

  private fitCanvas(): void {
    this.ratio = Math.min(2, window.devicePixelRatio || 1);
    const width = Math.round(this.canvas.clientWidth * this.ratio);
    const height = Math.round(this.canvas.clientHeight * this.ratio);
    if (this.canvas.width !== width) this.canvas.width = width;
    if (this.canvas.height !== height) this.canvas.height = height;
  }

  private clear(): void {
    this.canvas.getContext('2d')?.clearRect(0, 0, this.canvas.width, this.canvas.height);
  }

  private tick = (now: number): void => {
    const seconds = Math.min(MAX_FRAME_SECONDS, Math.max(0, (now - this.previous) / 1000));
    this.previous = now;
    this.particles = this.particles.filter((particle) => advance(particle, seconds));
    this.clear();
    const context = this.canvas.getContext('2d');
    if (!context || this.particles.length === 0) {
      this.frame = 0;
      return;
    }
    context.save();
    context.scale(this.ratio, this.ratio);
    context.lineCap = 'round';
    for (const particle of this.particles) draw(context, particle);
    context.restore();
    this.frame = requestAnimationFrame(this.tick);
  };
}
