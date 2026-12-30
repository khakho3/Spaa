'use client';

import { useEffect, useState } from 'react';
import { serverNow } from './clock';

/** Whole seconds left until a moment on the server's clock, or null when nothing is due. */
export function useCountdown(endsAt: number | null | undefined): number | null {
  const [seconds, setSeconds] = useState<number | null>(null);
  useEffect(() => {
    if (endsAt == null) return;
    const update = () => setSeconds(Math.max(0, Math.ceil((endsAt - serverNow()) / 1000)));
    update();
    const timer = window.setInterval(update, 200);
    return () => window.clearInterval(timer);
  }, [endsAt]);
  return endsAt == null ? null : seconds;
}

/** Keeps the screen on during a match: a phone that falls asleep drops off the table. */
export function useWakeLock(): void {
  useEffect(() => {
    if (!('wakeLock' in navigator)) return;
    let lock: WakeLockSentinel | null = null;
    let stopped = false;
    const hold = async () => {
      if (document.visibilityState !== 'visible') return;
      try {
        const next = await navigator.wakeLock.request('screen');
        if (stopped) void next.release();
        else lock = next;
      } catch {
        // The phone may refuse, for example in low power mode. The match still works.
      }
    };
    void hold();
    // The browser drops the lock whenever the page is hidden.
    document.addEventListener('visibilitychange', hold);
    return () => {
      stopped = true;
      document.removeEventListener('visibilitychange', hold);
      void lock?.release();
    };
  }, []);
}
