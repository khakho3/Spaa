'use client';

import { useEffect, useState } from 'react';
import { isSoundOn, playSound, setSoundOn } from '@/effects/sound';

/** The choice is remembered on this phone. */
export function SoundButton() {
  const [on, setOn] = useState(true);
  useEffect(() => setOn(isSoundOn()), []);
  return <button className={`sound-button ${on ? '' : 'muted'}`} aria-label="Sound" aria-pressed={on} onClick={() => {
    setSoundOn(!on);
    setOn(!on);
    playSound('turn');
  }}><svg viewBox="0 0 24 24" aria-hidden="true">
    <path className="cone" d="M3 9.5v5h3.5L12 19V5L6.5 9.5z" />
    <path d={on ? 'M15.5 9a4.2 4.2 0 0 1 0 6M18.5 6.2a8.2 8.2 0 0 1 0 11.6' : 'm16 9.5 5 5m0-5-5 5'} />
  </svg></button>;
}
