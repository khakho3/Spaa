/** How far the server's clock is ahead of this phone's, in milliseconds. */
let offset: number | null = null;

/** A message can arrive late but never early, so the largest difference is the truest. */
export function syncClock(serverTime: number | undefined): void {
  if (serverTime === undefined) return;
  const sample = serverTime - Date.now();
  offset = offset === null ? sample : Math.max(offset, sample);
}

/** Call on every new connection, in case the phone's clock was changed meanwhile. */
export function resetClock(): void {
  offset = null;
}

/** The time on the server's clock. Older servers do not send it, so assume no difference. */
export function serverNow(): number {
  return Date.now() + (offset ?? 0);
}
