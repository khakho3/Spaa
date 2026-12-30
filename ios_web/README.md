# Spa iPhone Web Client

This Next.js client is designed for Safari on iPhone and connects to the same Supabase Auth project and Socket.IO game server as the Flutter app.

## Local development

1. Install Node.js 20 or newer.
2. Copy `.env.example` to `.env.local` and set the Supabase project URL and publishable key. The game server defaults to port 3000 on the same host; set its URL explicitly only when it is hosted elsewhere. Never put a Supabase secret/service-role key in a browser client.
3. Install packages with `npm install`.
4. Start the web client with `npm run dev`, then open the shown HTTPS/LAN URL on iPhone Safari.
5. Add the web origin to Supabase Auth's allowed redirect URLs (for this local network, `http://10.248.25.242:3001`) and to the backend's `CORS_ORIGINS` before testing from a browser. This is required for Google sign-in to return to the Safari client.

Team 2v2 uses Board 1 and Board 2 from the room state. The client renders only the current player's hand, switches a finished board to a read-only live spectator view, and shows public played-card history and the combined round result.

## Source layout

```text
src/
  app/       screens and styles
  effects/   the shuffle, motion blur, particles, and sound
  game/      room types, the server clock, and what the player is told about a table
  lib/       Supabase sign-in
tests/
```

The effects draw on one canvas and stop when nothing is moving. They follow the phone's Reduce Motion setting.

## Tests

```bash
npm test
npm run typecheck
```

The tests need Node.js 22.18 or newer. They compare the shuffle with `../android_app/test/fixtures/shuffle_poses.json`, which keeps the two clients in step; [09 Testing](../docs/09-testing.md) explains how to change it.

## Publishing

The website is on Vercel at `https://ghanaian-spa-card-game.vercel.app`. Sign in once with `npx vercel login`, then run these in this directory:

```bash
npx vercel pull --yes --environment=production
npx vercel build --prod
npx vercel deploy --prebuilt --prod
```

This builds the site here and uploads only the finished files, so the source code stays on your computer. The three `NEXT_PUBLIC_…` settings are kept in the Vercel project under **Settings → Environment Variables**. On a new computer, connect the project first by running `npx vercel link` in an empty folder and copying the `.vercel` folder it makes to this directory; run here, it would write its own `.env.local`.

An address that serves the website must also be known in two other places:

- **Game server:** list it in `CORS_ORIGINS` and restart the server. Without that, people can sign in but not connect to a table. See the [server guide](../backend/deploy/ec2/README.md).
- **Supabase:** add it under **Authentication → URL Configuration → Redirect URLs**, without a slash at the end. Without that, Google sign-in and the links in confirmation emails do not come back to the game.

`NEXT_PUBLIC_GAME_SERVER_URL` must be the public HTTPS address of the game server, not the address of this website or of a computer on a local network.

### Netlify

The earlier address, `https://ghanaian-spa-card-game.netlify.app`, still works; [`netlify.toml`](netlify.toml) holds its settings. Each production deploy there uses 15 of the Free plan's 300 credits; read [10 Deployment](../docs/10-deployment.md) first.

Netlify's Free plan also puts a "Powered by Netlify" badge in the bottom right corner. While it is on the page, `--badge-room` in `src/app/globals.css` keeps that strip empty, so the badge never covers a button or a card.
