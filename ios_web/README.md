# Spa iPhone Web Client

This Next.js client is designed for Safari on iPhone and connects to the same Supabase Auth project and Socket.IO game server as the Flutter app.

## Local development

1. Install Node.js 20 or newer.
2. Copy `.env.example` to `.env.local` and set the Supabase project URL and publishable key. The game server defaults to port 3000 on the same host; set its URL explicitly only when it is hosted elsewhere. Never put a Supabase secret/service-role key in a browser client.
3. Install packages with `npm install`.
4. Start the web client with `npm run dev`, then open the shown HTTPS/LAN URL on iPhone Safari.
5. Add the web origin to Supabase Auth's allowed redirect URLs (for this local network, `http://10.248.25.242:3001`) and to the backend's `CORS_ORIGINS` before testing from a browser. This is required for Google sign-in to return to the Safari client.

Team 2v2 uses Board 1 and Board 2 from the room state. The client renders only the current player's hand, switches a finished board to a read-only live spectator view, and shows public played-card history and the combined round result.

## Netlify deployment

The project exports static files to `out/`; [`netlify.toml`](netlify.toml) contains the build and publish settings. Create a Netlify site with `ios_web` as its base directory, or run the Netlify CLI from this directory after signing in. Set `NEXT_PUBLIC_SUPABASE_URL` and `NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY` in the Netlify production build environment. Add the deployed `https://<site>.netlify.app` origin to Supabase Auth's redirect URL allowlist for Google sign-in.

Online gameplay also needs `NEXT_PUBLIC_GAME_SERVER_URL` set to a public HTTPS/WSS-capable game backend. Netlify hosts this frontend; the Socket.IO game server must run on a separate host that supports persistent WebSocket connections. Do not point this variable at the Netlify site URL or a local/private-network IP.
