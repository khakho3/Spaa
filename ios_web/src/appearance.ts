/** Light, dark, or whatever the device uses. Remembered in this browser. */
export type Appearance = 'system' | 'light' | 'dark';

const STORAGE_KEY = 'spa_appearance';
const PAGE_COLORS = { light: '#f4eedf', dark: '#063d31' };

/**
 * Runs in the page's head, before anything is drawn, so nobody sees a flash of the other mode.
 * It is sent to the browser as text and can use nothing from outside itself.
 */
function start(key: string, colors: typeof PAGE_COLORS): void {
  const device = window.matchMedia('(prefers-color-scheme: light)');
  const apply = () => {
    let saved: string | null = null;
    try { saved = window.localStorage.getItem(key); } catch { /* Private browsing: follow the device. */ }
    const mode = saved === 'light' || saved === 'dark' ? saved : device.matches ? 'light' : 'dark';
    document.documentElement.dataset.theme = mode;
    // Colours the browser's own bars. Next.js may put its tag back, so set every one there is.
    document.querySelectorAll('meta[name="theme-color"]').forEach((tag) => tag.setAttribute('content', colors[mode]));
  };
  apply();
  document.addEventListener('DOMContentLoaded', apply);
  device.addEventListener?.('change', apply);
  window.addEventListener('spa-appearance', apply);
}
export const APPEARANCE_SCRIPT = `(${start.toString()})(${JSON.stringify(STORAGE_KEY)},${JSON.stringify(PAGE_COLORS)})`;

export function savedAppearance(): Appearance {
  try {
    const saved = window.localStorage.getItem(STORAGE_KEY);
    return saved === 'light' || saved === 'dark' ? saved : 'system';
  } catch {
    return 'system';
  }
}

export function chooseAppearance(choice: Appearance): void {
  try { window.localStorage.setItem(STORAGE_KEY, choice); } catch { /* It cannot be remembered. */ }
  window.dispatchEvent(new Event('spa-appearance'));
}

/** What is on the screen now. */
export const shownAppearance = (): 'light' | 'dark' =>
  document.documentElement.dataset.theme === 'light' ? 'light' : 'dark';
