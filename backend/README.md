# Ghanaian Spa Game Server

The server supports authenticated two- to four-player private rooms and Quick Match against the server-controlled Spa AI over Socket.IO. Supabase Auth validates each connection; the server owns room membership, deck shuffling and cutting, card dealing, turn order, legal plays, trick winners, and scores.

## Run locally

1. Copy `.env.example` to `.env` and set `SUPABASE_URL` and `SUPABASE_PUBLISHABLE_KEY` to the same Supabase project used by the Android app.
2. From this directory, run `npm install`.
3. Run `npm run dev`.
4. Check `http://localhost:3000/health` for the health response.
5. Run `npm test` after changing anything. It plays whole matches over real sockets with shortened pauses and needs no Supabase project.

For a physical Android phone, bind to the computer's network interface (the server already listens on `0.0.0.0`) and set `GAME_SERVER_URL` in the Flutter run configuration to the computer's LAN URL, for example `http://192.168.1.20:3000`. The phone and development computer must be on the same network. Android emulators can use `http://10.0.2.2:3000`.

## First playable rules

Private rooms support two, three, or four players. Quick Match supports 1v1, three-player, four-player solo, and four-player Team 2v2 tables against AI opponents. Quick Match offers Casual, Street Pro, and Dry 6 Master AI levels, plus the 35-card default deck or an optional 36-card deck with the Ace of Spades. After shuffling, the next player can tap unchanged or lift a top packet; after a cut, the shuffler puts the remaining packet on top. Deal 3 cards to each player, then 2 more. Any all-one-suit hand or hand without a Jack, Queen, King, or Ace triggers a full redeal. The player immediately before the dealer leads Trick 1, and play proceeds anticlockwise. Each card flies to the middle for 2 seconds, and the next turn unlocks when that flight ends. Players follow suit when possible; there are no trumps; Trick 5 alone scores 3 for a 6, 2 for a 7, or 1 for an 8 through Ace. Solo scores are individual. In Team 2v2, opposite seats share one score. The individual who wins Trick 5 deals the next round. The host chooses any positive whole-number target.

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
| `play_card` | `{ roomCode, cardId, boardId? }` | Updated `room_state` |
| `start_next_round` | `{ roomCode }` | Updated `room_state`; anybody may deal when an AI seat won the round |
| `leave_room` | `{ roomCode }` | Gives up a lobby seat, or hands a seat in a match to the AI |
| `close_room` | `{ roomCode }` | The host closes a lobby for everyone |
| `rematch` | `{ roomCode }` | Starts another match once everyone connected has asked |
| `get_profile` | `{}` | `{ profile }` with the player's own record, rank, and achievements |
| `get_leaderboard` | `{ scope: 'WEEK' \| 'ALL_TIME' }` | `{ leaderboard }` |
| `preview_tournament` | `{ code }` | `{ tournament }` with its settings and number of players, without joining |
| `create_tournament` | `{ targetScore, includeAces, includeAceOfSpades, turnTimerSeconds }` | `{ tournament }` |
| `join_tournament`, `start_tournament` | `{ code }` | `{ tournament }` |
| `choose_tournament_partner` | `{ code, partnerId }` | `{ tournament }` |
| `leave_tournament` | `{ code }` | Gives up the place; before the start, the host closes it for everyone |
| `get_friends` | `{}` | `{ friends }` with the player's code, friends, and requests |
| `send_friend_request` | `{ code }`, or `{ playerId }` for somebody at the same table or in the same tournament | `{ friends }` |
| `answer_friend_request` | `{ playerId, accept }` | `{ friends }` |
| `remove_friend` | `{ playerId }` | `{ friends }`; also takes back a request |
| `room_state` | Server push | The requesting player's view; opponents' card faces are omitted |
| `room_closed` | Server push | The table is gone |
| `match_progress` | Server push | What a finished match added to the player's record |
| `tournament_state`, `tournament_closed` | Server push | A tournament changed, or its host closed it |
| `friends_changed` | Server push | The player's friends list changed |

[`src/protocol.ts`](src/protocol.ts) lists every event with its types.

There are three AI levels. Casual plays any legal card. Street Pro wins as cheaply as it can and saves its 6s and 7s. Dry 6 Master also counts cards: it imagines the hands it cannot see many times over and plays the card that does best. No level is given hidden cards, and every AI action goes through the same turn and legality checks as a human action. Quick Match begins immediately and does not use a room code or require another human player.

## Player records

Wins, XP, ranks, and achievements are saved in `players.json`, and friends lists in `friends.json`. The folder is `STATS_DIR` when that variable is set, otherwise the one systemd provides, otherwise `data/` in this directory. The first log lines say which folder is in use, or that it cannot be written to. Names on the leaderboard are visible to every signed-in player. [05 Backend Design](../docs/05-backend-design.md) explains how XP is worked out.

## Scope and production note

Room state currently lives in process memory. Rooms and tournaments disappear when this server restarts; player records and friends lists do not. Before a production launch, add durable match persistence/recovery, rate limits, reconnect/session expiry policy, monitoring, and a production host with WebSocket support. Never place a Supabase secret or service-role key in the mobile app.

## AWS EC2 deployment

The server is prepared to run as a compiled Node.js service on Amazon Linux 2023. See [`deploy/ec2/README.md`](deploy/ec2/README.md) for the Free plan setup, secure network rules, HTTPS reverse proxy, and website configuration. Do not expose port 3000 publicly; allow web traffic through HTTPS on port 443.

Restarting the EC2 instance or Node.js process clears active rooms. The AWS Free plan is time- and credit-limited, so this setup is for testing and early play rather than a production availability commitment.
