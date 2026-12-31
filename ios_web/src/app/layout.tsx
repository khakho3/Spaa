import type { Metadata, Viewport } from 'next';
import { APPEARANCE_SCRIPT } from '@/appearance';
import './globals.css';
import './match.css';
import './social.css';

export const metadata: Metadata = {
  title: 'Spa · Ghanaian Card Game',
  description: 'Play Ghanaian Spa with friends in real time.',
  appleWebApp: { capable: true, statusBarStyle: 'black-translucent', title: 'Spa' },
};

export const viewport: Viewport = {
  themeColor: '#063d31',
  width: 'device-width',
  initialScale: 1,
  viewportFit: 'cover',
};

export default function RootLayout({ children }: Readonly<{ children: React.ReactNode }>) {
  // The script sets data-theme before React starts, which React would otherwise report as a mismatch.
  return <html lang="en" suppressHydrationWarning>
    <head><script dangerouslySetInnerHTML={{ __html: APPEARANCE_SCRIPT }} /></head>
    <body>{children}</body>
  </html>;
}
