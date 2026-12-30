import type { Metadata, Viewport } from 'next';
import './globals.css';
import './match.css';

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
  return <html lang="en"><body>{children}</body></html>;
}
