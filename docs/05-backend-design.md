# 05 Backend Design

## 1. Purpose

This document defines the backend modules, real-time events, example payloads, and core data structures. The first playable prototype is implemented in `../backend` using Node.js, TypeScript, Express, and Socket.IO. It keeps live rooms in process memory, so rooms are lost when it restarts. Player records (wins, XP, achievements) are saved to a file and survive a restart.

## 2. Proposed technology stack

| Technology | Purpose |
|---|---|
| Node.js | Backend runtime |
| TypeScript | Implementation language |
| Express | HTTP routes and middleware |
| Socket.IO | Real-time connections and events |
| Supabase Auth | Email/password accounts, email confirmation, and access tokens |
| Supabase Postgres | Player profiles and planned durable room/match records |
| Redis | Optional shared room state, caching, or multi-instance coordination |

## 3. Module boundaries

```text
backend/
  src/
    server.ts            starts the server from environment variables
    game_server.ts       Express, Socket.IO, and every timer
    protocol.ts          the events both clients use
    auth/
      supabase_auth.ts   checks access tokens
    game/
      types.ts           rooms, boards, and the view each player receives
      cards.ts           the deck, legal plays, and scoring
      rules.ts           phases, turns, tricks, rounds, and matches
      ai.ts              the three AI levels
      timing.ts          every pause and time limit
    rooms/
      room_store.ts      who sits where, and what each player may do
    tournaments/
      tournament_store.ts  teams, the draw, rounds, and results
    friends/
      friend_store.ts    friend codes, requests, and friends lists
    storage/
      json_file.ts       saves a store to a file
    stats/
      progression.ts     XP, ranks, and achievements
      stats_store.ts     player records and the leaderboard
  tests/
```

The rules engine is independent of Express, Socket.IO, persistence, and frontend frameworks.

## 4. Authentication and player profiles

The Flutter client uses `supabase_flutter` for email/password signup and login. Supabase Auth owns credential verification, email confirmation, and the signed-in session. The app never writes passwords to the profile table. A signup includes the player's display name as user metadata; the SQL migration creates the corresponding `public.profiles` row through a database trigger. On Android, the refresh session is persisted with encrypted platform storage.

The profile migration is `../supabase/migrations/202612120001_profiles.sql`. It enables row-level security and allows an authenticated player to read or update only the profile whose `id` matches `auth.uid()`.

The mobile app contains only the project URL and publishable key. A publishable key identifies the project; it does not grant unrestricted database access. Do not place a Supabase secret/service-role key in the app. The current Socket.IO gateway validates the access token with Supabase Auth's `getUser` endpoint and derives the player ID from that verified user record. Never trust a client-supplied player ID.

Email confirmation links return to Android through `com.ghanaian.spa.app://login-callback/`, and to the website for people who signed up there. Add that exact URI and the website's address to Supabase Auth's redirect URL allowlist. Keep email confirmation enabled and configure a production SMTP provider before public release.

## 5. Proposed real-time events

| Event | Direction | Purpose |
|---|---|---|
| `create_room` | Client to server | Request creation of a private room. |
| `join_room` | Client to server | Join a room or request reconnection to a seat. |
| `choose_seat` | Client to server | Move to an open seat while the room is waiting. |
| `choose_partner` | Client to server | In a Team 2v2 lobby, seat another player opposite the sender. Whoever sat there takes that player's old seat. |
| `set_scoring_mode` | Client to server | Let the host choose Individual or Team 2v2 in a four-player lobby. |
| `start_room` | Client to server | Let the host start a full four-player table after seat selection. |
| `quick_match_ai` | Client to server | Start an AI match with a selected total of 2, 3, or 4 players. |
| `cut_deck`, `reassemble_deck`, `play_card`, `start_next_round` | Client to server | Submit validated game actions. |
| `leave_room` | Client to server | Give up a seat. In a match, the AI takes it over. |
| `close_room` | Client to server | Let the host close a lobby. |
| `rematch` | Client to server | Ask for another match at the same table. |
| `get_profile` | Client to server | Return the player's own record, rank, and achievements. |
| `get_leaderboard` | Client to server | Return the players with the most XP, this week or overall. |
| `preview_tournament` | Client to server | Look up a tournament by its code without joining. |
| `create_tournament`, `join_tournament`, `leave_tournament` | Client to server | Host, enter or return to, and leave a tournament. When the host leaves before the start, it closes. |
| `choose_tournament_partner`, `start_tournament` | Client to server | Pair up in the lobby; let the host start. |
| `get_friends`, `send_friend_request`, `answer_friend_request`, `remove_friend` | Client to server | Read and change the player's own friends list. |
| `room_state` | Server to client | Deliver updated player-specific state, including public scores and trick history. |
| `room_closed` | Server to client | Tell everybody at a table that it is gone. |
| `match_progress` | Server to client | Tell a player what a finished match added to their record. |
| `tournament_state` | Server to client | Teams, rounds, and scores, and the table this player should sit at now. |
| `tournament_closed` | Server to client | Tell everybody that the host closed the tournament. |
| `friends_changed` | Server to client | Send a player their new friends list. |
| `disconnect` | Connection lifecycle | Mark a player connection as disconnected and start recovery handling. |

Client actions use Socket.IO acknowledgements and accepted changes emit `room_state`. The Android client implementation is in `../android_app/lib/services/game_server_service.dart`. Room state is personalized before sending: only a player's own hand includes card identities. Played cards, scoring mode, scores, seats, board turns, and completed trick history are public. Four-player rooms can use individual scores or opposite-seat partner teams. Team 2v2 creates two simultaneous 1v1 boards (seats 0 vs 1 and seats 2 vs 3) dealt from the same shuffled deck. Each board has independent turn and trick-resolution timers; a board that finishes early waits while its players can spectate the other board. Team points are committed only after both boards finish. A player's hand is never included in another player's room view. Every completed trick enters a board-local `TRICK_RESOLVING` state for 2.25 seconds before that board advances.

Additional events may be needed for matchmaking. The protocol should define payload schemas, error codes, authentication behavior, and version compatibility.

## 6. Example action

```json
{
  "roomId": "K7M2P",
  "action": {
    "type": "PLAY_CARD",
    "cardId": "6_HEARTS",
    "boardId": "BOARD_1"
  }
}
```

The server must derive the player identity from the authenticated connection rather than trusting a player ID supplied by the client. It should validate room membership, phase, turn ownership, card ownership, and follow-suit rules before applying the action.

## 7. Example data structures

```typescript
export type Suit = "SPADES" | "HEARTS" | "DIAMONDS" | "CLUBS";
export type Rank = 6 | 7 | 8 | 9 | 10 | 11 | 12 | 13 | 14;

export interface Card {
  id: string;
  suit: Suit;
  rank: Rank;
}

export interface PlayerState {
  id: string;
  name: string;
  seatIndex: number;
  hand: Card[];
  score: number;
  wonTricks: WonTrick[];
  socketId: string | null;
  connected: boolean;
}

export interface PlayedCard {
  playerId: string;
  card: Card;
}

export interface WonTrick {
  trickNumber: number;
  winningCard: Card;
}

export interface SubBoardState {
  boardId: 'BOARD_1' | 'BOARD_2';
  playerIds: [string, string];
  phase: 'TRICK_PLAY' | 'TRICK_RESOLVING' | 'WAITING_FOR_OTHER_BOARD';
  currentTurnPlayerId: string;
  trickNumber: number;
  ledSuit: Suit | null;
  currentTrick: PlayedCard[];
  roundTricks: TrickRecord[];
  roundResult: {
    winnerPlayerId: string;
    winnerTeamId: 0 | 1;
    points: number;
    reason: string;
  } | null;
}

interface DualBoardRound {
  boards: { BOARD_1: SubBoardState; BOARD_2: SubBoardState };
  teamScores: [number, number];
}
```

In Team 2v2, `PLAY_CARD` also carries `boardId`. The server confirms that the authenticated player is seated on that board and owns the active turn. Each board stores its own turn deadline and stale-timer tokens in addition to the public state shown above.

Reconnect credentials must be held separately from public player data and excluded from all player-facing state payloads.

## 8. Room data

```typescript
type MaxPlayers = 2 | 3 | 4;

interface RoomRules {
  maxPlayers: MaxPlayers;
  targetScore: number;
  scoringMode: 'INDIVIDUAL' | 'TEAM_2V2';
  excludeAceOfSpades: boolean;
  allowInvalidHandRedeal: boolean;
}

interface Room {
  roomId: string;
  phase: GamePhase;
  rules: RoomRules;
  players: PlayerState[];
  dealerIndex: number;
  currentTurnIndex: number;
  trickNumber: number;
  ledSuit: Suit | null;
  currentTrick: PlayedCard[];
  lastRoundSummary: RoundSummary | null;
  matchWinnerId: string | null;
}
```

These interfaces are illustrative and should be aligned with the finalized state machine, privacy model, and database schema.

## 8.1 One clock for every client

A phone's clock can be minutes wrong, so every `room_state` carries `serverTime`. Clients measure their offset from it and compare every deadline with the corrected time: `shuffleEndsAt`, `turnReadyAt`, `turnEndsAt`, and `actionEndsAt` (when the server cuts, reassembles, or deals the next round for an absent player). This also keeps the shuffle animation in step on every phone.

## 8.2 Player records

The server saves one record per signed-in player when a match ends, in `players.json` inside `STATS_DIR` (or systemd's `STATE_DIRECTORY`, or `data/` next to the server). Clients never send results. If the folder cannot be written to, the server says so in its log and keeps records in memory only.

- XP for a match = (10 × points won + 5 × target for the winner, counting a target of at most 15) × the worth of the opponents: people 1, Dry 6 Master 0.6, Street Pro 0.4, Casual 0.2. Leaving a match earns nothing.
- Ranks start at: New Face 0, Regular 100, Street Player 400, Card Reader 1,000, Table Boss 2,500, Closer 5,000, Spa Legend 10,000 XP.
- The weekly leaderboard starts again on Monday at 00:00 UTC. It lists 50 players and always shows the viewer's own place.
- The leaderboard shows the name a player chose, never an email address or a player ID. Every signed-in player can see it.

One file suits one server process. Move the records to Supabase Postgres before running more than one.

## 8.3 Tournaments

A tournament match is an ordinary Team 2v2 room, so it has the same rules, timers, and reconnection. The tournament creates the rooms, and learns the result when a match ends. When `tournament_state` names a table in `myRoomCode`, the client joins it. Tournament codes and table codes never collide, so one box accepts both.

Tournaments live in memory, like rooms, and are lost when the server restarts.

## 8.4 Friends

Friends lists are saved in `friends.json`, next to `players.json`. Each player gets a six-character friend code. A request can be sent with that code, or by player ID to somebody at the same table or in the same tournament; any other ID is refused, so IDs cannot be used to find people.

## 9. Persistence and idempotency

An in-memory `Map` may be used for early prototyping only. Production design should persist enough information to recover active matches after a process restart. Actions should carry an idempotency identifier or otherwise be guarded against duplicate processing after retries. Database selection, transaction boundaries, retention, and backup policies remain open.

## 10. Error handling

Errors should use stable machine-readable codes and concise player-safe messages. Invalid requests must not mutate game state. Internal details, secrets, reconnect credentials, and opponents' hidden card data must not appear in client errors or logs.
