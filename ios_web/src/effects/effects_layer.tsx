'use client';

import { useEffect, useRef } from 'react';
import { prefersReducedMotion } from './card_motion';
import { ParticleField, type BurstKind } from './particles';

let field: ParticleField | null = null;

/** Sets off particles at a point in the window. Does nothing under reduced motion. */
export function burst(kind: BurstKind, x: number, y: number): void {
  if (!prefersReducedMotion()) field?.burst(kind, x, y);
}

/** Sets off particles from the middle of an element. */
export function burstFrom(kind: BurstKind, element: Element): void {
  const box = element.getBoundingClientRect();
  burst(kind, box.left + box.width / 2, box.top + box.height / 2);
}

/** The one canvas that every particle is drawn on. It sits above the page and ignores taps. */
export function EffectsLayer() {
  const canvas = useRef<HTMLCanvasElement>(null);
  useEffect(() => {
    if (!canvas.current) return;
    const own = new ParticleField(canvas.current);
    field = own;
    return () => {
      own.stop();
      if (field === own) field = null;
    };
  }, []);
  return <canvas ref={canvas} className="effects-layer" aria-hidden="true" />;
}
