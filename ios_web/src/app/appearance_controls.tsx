'use client';

import { useEffect, useState } from 'react';
import { chooseAppearance, savedAppearance, shownAppearance, type Appearance } from '@/appearance';

/** Swaps what is on the screen now for the other mode. */
export function AppearanceButton() {
  const [shown, setShown] = useState<'light' | 'dark'>('dark');
  useEffect(() => {
    const update = () => setShown(shownAppearance());
    update();
    const watcher = new MutationObserver(update);
    watcher.observe(document.documentElement, { attributes: true, attributeFilter: ['data-theme'] });
    return () => watcher.disconnect();
  }, []);
  const other = shown === 'light' ? 'dark' : 'light';
  return <button className="sound-button" aria-label={`Use ${other} mode`} onClick={() => chooseAppearance(other)}>
    <svg viewBox="0 0 24 24" aria-hidden="true">{shown === 'light'
      ? <path className="cone" d="M20 14.5A8.5 8.5 0 0 1 9.5 4 8.5 8.5 0 1 0 20 14.5z" />
      : <><circle className="cone" cx="12" cy="12" r="4" /><path d="M12 2.5v2M12 19.5v2M2.5 12h2M19.5 12h2M5.3 5.3l1.4 1.4M17.3 17.3l1.4 1.4M5.3 18.7l1.4-1.4M17.3 6.7l1.4-1.4" /></>}</svg>
  </button>;
}

export function AppearanceChoice() {
  const [choice, setChoice] = useState<Appearance>('system');
  useEffect(() => setChoice(savedAppearance()), []);
  return <div className="spa-segment">{([['system', 'Device'], ['light', 'Light'], ['dark', 'Dark']] as const).map(([id, label]) =>
    <button key={id} className={choice === id ? 'active' : ''} aria-pressed={choice === id} onClick={() => { chooseAppearance(id); setChoice(id); }}>{label}</button>)}</div>;
}
