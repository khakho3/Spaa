# Ghanaian Spa Game Server

The server supports authenticated two- to four-player private rooms and Quick Match against the server-controlled Spa AI over Socket.IO. Supabase Auth validates each connection; the server owns room membership, deck shuffling and cutting, card dealing, turn order, legal plays, trick winners, and scores.

## Run locally

1. Copy `.env.example` to `.env` and set `SUPABASE_URL` and `SUPABASE_PUBLISHABLE_KEY` to the same Supabase project used by the Android app.
2. From this directory, run `npm install`.
3. Run `npm run dev`.
4. Check `http://localhost:3000/health` for the health response.

For a physical Android phone, bind to the computer's network interface (the server already listens on `0.0.0.0`) and set `GAME_SERVER_URL` in the Flutter run configuration to the computer's LAN URL, for example `http://192.168.1.20:3000`. The phone and development computer must be on the same network. Android emulators can use `http://10.0.2.2:3000`.

## First playable rules

Private rooms support two, three, or four players. Quick Match supports 1v1, three-player, four-player solo, and four-player Team 2v2 tables against AI opponents. Quick Match offers Casual, Street Pro, and Dry 6 Master AI levels, plus the 35-card default deck or an optional 36-card deck with the Ace of Spades. After shuffling, the next player can tap unchanged or lift a top packet; after a cut, the shuffler puts the remaining packet on top. Deal 3 cards to each player, then 2 more. Any all-one-suit hand or hand without a Jack, Queen, King, or Ace triggers a full redeal. The player immediately before the dealer leads Trick 1, and play proceeds anticlockwise. Each card flies to the middle for 2 seconds, and the next turn unlocks when that flight ends. Players follow suit when possible; there are no trumps; Trick 5 alone scores 3 for a 6, 2 for a 7, or 1 for an 8 through Ace. Two- and three-player scores are individual. Four players form opposite-seat teams with shared scores. The individual who wins Trick 5 deals the next round. The host chooses any positive whole-number target.

## Socket protocol

The client connects with `{ auth: { accessToken } }`. Each state-changing request uses Socket.IO's acknowledgement callback; accepted room changes also produce a personalized `room_state` event.

| Event | Request | Result |
|---|---|---|
| `preview_room` | `{ roomCode }` | Public table format, settings, and connected-seat preview without joining or revealing hands |
| `create_room` | `{ targetScore }` | `{ roomCode, state }` |
| `join_room` | `{ roomCode }` | `{ roomCode, state }` |
| `quick_match_ai` | `{ targetScore }` | `{ roomCode, state }` with a game against Spa AI |
| `cut_deck` | `{ roomCode, cutCount: number \| null }` | Starts the cut packet or deals unchanged when `cutCount` is `null` |
| `reassemble_deck` | `{ roomCode }` | Shuffler places the remaining packet on top; server deals |
| `play_card` | `{ roomCode, cardId }` | Updated `room_state` |
| `start_next_round` | `{ roomCode }` | Updated `room_state` |
| `room_state` | Server push | The requesting player's view; opponents' card faces are omitted |

The AI uses a simple rule-based policy: it follows suit, conserves high cards where practical, and considers the final-trick points when choosing a play. Every AI action goes through the same turn and legality checks as a human action. Quick Match begins immediately and does not use a room code or require another human player.

## Scope and production note

Room state currently lives in process memory. Rooms disappear when this server restarts, and the prototype is intended for local development. Before public deployment, add durable match persistence/recovery, rate limits, reconnect/session expiry policy, monitoring, and a production host with WebSocket support. Never place a Supabase secret or service-role key in the mobile app.

## AWS EC2 deployment

The server is prepared to run as a compiled Node.js service on Amazon Linux 2023. See [`deploy/ec2/README.md`](deploy/ec2/README.md) for the Free plan setup, secure network rules, HTTPS reverse proxy, and Netlify configuration. Do not expose port 3000 publicly; allow web traffic through HTTPS on port 443.

Room state currently lives in process memory. Restarting the EC2 instance or Node.js process clears active rooms. The AWS Free plan is time- and credit-limited, so this setup is for testing and early play rather than a production availability commitment.
