import type { BeatKind } from './shuffle_motion';

/** Every sound is made on the spot with Web Audio, so there is nothing to download. */
export type Sound = BeatKind | 'deal' | 'turn' | 'tick' | 'trick' | 'dry' | 'match' | 'lost';

const STORAGE_KEY = 'spa-sound';
const SILENCE = 0.0001;

let audio: AudioContext | null = null;
let noise: AudioBuffer | null = null;

export function isSoundOn(): boolean {
  return window.localStorage.getItem(STORAGE_KEY) !== 'off';
}

export function setSoundOn(on: boolean): void {
  window.localStorage.setItem(STORAGE_KEY, on ? 'on' : 'off');
  if (on) wakeSound();
}

/** Browsers keep audio off until the player touches the page, so call this from a tap. */
export function wakeSound(): void {
  if (!isSoundOn() || !('AudioContext' in window)) return;
  audio ??= new AudioContext();
  if (audio.state !== 'running') void audio.resume().catch(() => undefined);
}

export function playSound(sound: Sound): void {
  if (audio?.state !== 'running' || document.hidden || !isSoundOn()) return;
  RECIPES[sound](audio);
}

/** Filtered noise: card edges, air, and the surface of the table. */
function hiss(context: AudioContext, options: {
  filter: BiquadFilterType;
  from: number;
  to?: number;
  seconds: number;
  volume: number;
  attack?: number;
}): void {
  if (!noise) {
    noise = context.createBuffer(1, context.sampleRate, context.sampleRate);
    const samples = noise.getChannelData(0);
    for (let index = 0; index < samples.length; index += 1) samples[index] = Math.random() * 2 - 1;
  }
  const start = context.currentTime;
  const end = start + options.seconds;
  const source = context.createBufferSource();
  source.buffer = noise;
  const filter = context.createBiquadFilter();
  filter.type = options.filter;
  filter.frequency.setValueAtTime(options.from, start);
  filter.frequency.exponentialRampToValueAtTime(options.to ?? options.from, end);
  source.connect(filter).connect(envelope(context, start, end, options.volume, options.attack));
  source.start(start, Math.random() * 0.5);
  source.stop(end);
}

function note(context: AudioContext, options: {
  pitch: number;
  to?: number;
  seconds: number;
  volume: number;
  delay?: number;
  wave?: OscillatorType;
}): void {
  const start = context.currentTime + (options.delay ?? 0);
  const end = start + options.seconds;
  const oscillator = context.createOscillator();
  oscillator.type = options.wave ?? 'sine';
  oscillator.frequency.setValueAtTime(options.pitch, start);
  oscillator.frequency.exponentialRampToValueAtTime(options.to ?? options.pitch, end);
  oscillator.connect(envelope(context, start, end, options.volume));
  oscillator.start(start);
  oscillator.stop(end);
}

function envelope(
  context: AudioContext,
  start: number,
  end: number,
  volume: number,
  attack = 0.005,
): GainNode {
  const gain = context.createGain();
  gain.gain.setValueAtTime(SILENCE, start);
  gain.gain.exponentialRampToValueAtTime(volume, start + attack);
  gain.gain.exponentialRampToValueAtTime(SILENCE, end);
  gain.connect(context.destination);
  return gain;
}

function melody(context: AudioContext, pitches: number[], gap: number, volume: number): void {
  pitches.forEach((pitch, index) => {
    note(context, { pitch, seconds: 0.4, volume, delay: index * gap, wave: 'triangle' });
  });
}

const RECIPES: Record<Sound, (context: AudioContext) => void> = {
  riffle: (context) => hiss(context, {
    filter: 'bandpass', from: 2400 + Math.random() * 1600, seconds: 0.03, volume: 0.3,
  }),
  slap: (context) => {
    hiss(context, { filter: 'lowpass', from: 3200, to: 400, seconds: 0.09, volume: 0.5 });
    note(context, { pitch: 190, to: 70, seconds: 0.1, volume: 0.35 });
  },
  whoosh: (context) => hiss(context, {
    filter: 'bandpass', from: 380, to: 1700, seconds: 0.36, volume: 0.22, attack: 0.16,
  }),
  thud: (context) => {
    note(context, { pitch: 130, to: 48, seconds: 0.17, volume: 0.6 });
    hiss(context, { filter: 'lowpass', from: 900, to: 200, seconds: 0.06, volume: 0.35 });
  },
  deal: (context) => hiss(context, {
    filter: 'bandpass', from: 1700, to: 3600, seconds: 0.12, volume: 0.28, attack: 0.04,
  }),
  turn: (context) => {
    note(context, { pitch: 620, to: 500, seconds: 0.08, volume: 0.2, wave: 'triangle' });
    note(context, { pitch: 830, to: 700, seconds: 0.1, volume: 0.2, delay: 0.11, wave: 'triangle' });
  },
  tick: (context) => note(context, { pitch: 1050, seconds: 0.04, volume: 0.16, wave: 'square' }),
  trick: (context) => melody(context, [659, 880], 0.09, 0.18),
  dry: (context) => {
    melody(context, [523, 659, 784, 1047], 0.075, 0.22);
    hiss(context, { filter: 'highpass', from: 5000, seconds: 0.6, volume: 0.06, attack: 0.1 });
  },
  match: (context) => melody(context, [523, 659, 784, 1047, 784, 1047, 1319], 0.12, 0.22),
  lost: (context) => melody(context, [440, 392, 330], 0.16, 0.14),
};
