import 'dotenv/config';

import { delimiter, join } from 'node:path';

import { createSupabaseAuthenticator } from './auth/supabase_auth.js';
import { FriendStore } from './friends/friend_store.js';
import { createGameServer } from './game_server.js';
import { StatsStore } from './stats/stats_store.js';

const port = Number.parseInt(process.env.PORT ?? '3000', 10);
const supabaseUrl = process.env.SUPABASE_URL;
const supabaseKey = process.env.SUPABASE_PUBLISHABLE_KEY;
const corsOrigins = (process.env.CORS_ORIGINS ?? '')
  .split(',')
  .map((origin) => origin.trim())
  .filter(Boolean);

if (!supabaseUrl || !supabaseKey) {
  throw new Error('Set SUPABASE_URL and SUPABASE_PUBLISHABLE_KEY in backend/.env.');
}
if (process.env.NODE_ENV === 'production' && corsOrigins.length === 0) {
  throw new Error('Set CORS_ORIGINS before starting the production game server.');
}

// systemd supplies STATE_DIRECTORY when the service declares StateDirectory=.
const statsDirectory =
  process.env.STATS_DIR ||
  process.env.STATE_DIRECTORY?.split(delimiter)[0] ||
  join(process.cwd(), 'data');

const stats = await StatsStore.open(statsDirectory);
const friends = await FriendStore.open(statsDirectory);
const server = createGameServer({
  authenticate: createSupabaseAuthenticator(supabaseUrl, supabaseKey),
  stats,
  friends,
  allowedOrigins: corsOrigins,
});

for (const signal of ['SIGTERM', 'SIGINT'] as const) {
  process.once(signal, async () => {
    // A result from the last second may still be waiting to be written.
    await Promise.all([stats.flush(), friends.flush()]);
    process.exit(0);
  });
}

server.httpServer.listen(port, '0.0.0.0', () => {
  console.log(`Spa game server listening on port ${port}`);
});
