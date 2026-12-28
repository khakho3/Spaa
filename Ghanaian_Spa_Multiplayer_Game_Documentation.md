# Ghanaian Spa Multiplayer Game

## Product and Technical Specification

| Document detail | Value |
|---|---|
| Version | 1.0 |
| Status | Draft for review |
| Product type | Real-time multiplayer card game |
| Target platforms | Android and iOS (web) |
| Scope | Product requirements, game rules, architecture, security, operations, and quality assurance |

## Document purpose

This document describes a proposed cross-platform digital version of Spa, also known as Spar, a Ghanaian card game. It defines the initial product scope, records the game rules currently supplied, and outlines an implementation in which a shared backend manages rooms and authoritative game state.

Some rules and implementation choices have not been confirmed. They are identified as proposals or open decisions rather than treated as settled requirements. The decisions in [Open decisions](#15-open-decisions) should be resolved before the corresponding features are considered final.

## Contents

1. [Introduction](#1-introduction)
2. [Product overview](#2-product-overview)
3. [Game rules and mechanics](#3-game-rules-and-mechanics)
4. [System architecture](#4-system-architecture)
5. [Rooms and matchmaking](#5-rooms-and-matchmaking)
6. [Backend design](#6-backend-design)
7. [Data models](#7-data-models)
8. [Game lifecycle and state machine](#8-game-lifecycle-and-state-machine)
9. [Client applications](#9-client-applications)
10. [Security and fair play](#10-security-and-fair-play)
11. [Reconnection and turn management](#11-reconnection-and-turn-management)
12. [Deployment and operations](#12-deployment-and-operations)
13. [Testing and quality assurance](#13-testing-and-quality-assurance)
14. [Potential future features](#14-potential-future-features)
15. [Open decisions](#15-open-decisions)

---

## 1. Introduction

### 1.1 Background

Spa is played with a reduced standard deck. Players select and play cards, follow suit when possible, compete to win tricks, and earn points according to the final trick under the rules documented here.

The project will make the game available as a real-time multiplayer experience. Android and iOS users will connect to the same backend and be able to play together.

### 1.2 Objectives

The initial product is intended to:

- Provide a digital version of Ghanaian Spa.
- Support cross-platform multiplayer play.
- Let players create private rooms and invite friends.
- Provide public matchmaking.
- Keep game state synchronized across devices.
- Enforce game rules on the server.
- Let a player reconnect after a temporary loss of connectivity.

### 1.3 Initial scope

The proposed first release includes player entry, private rooms, public matchmaking, two-, three-, and four-player room configurations, card dealing and play, turn management, scoring, match completion, reconnection, and real-time state updates.

Tournaments, rankings, voice chat, and expanded social features are outside the initial scope.

## 2. Product overview

### 2.1 Client and server components

| Component | Proposed technology | Responsibility |
|---|---|---|
| Android client | Flutter | Native mobile interface and gameplay |
| iOS client | Responsive React or Next.js web application | Browser-based gameplay on iPhone, including Safari |
| Backend | Node.js, TypeScript, Express, and Socket.IO | Room management, authoritative game logic, and real-time communication |

Both clients connect to the same backend and use the same game protocol. The iOS web application may support installation from Safari using Add to Home Screen.

### 2.2 Functional requirements

| ID | Requirement | Description |
|---|---|---|
| FR-001 | Create a private room | A player can create a room and receive an invitation code or link. |
| FR-002 | Join a room | A player can join with a valid room code or invitation link. |
| FR-003 | Configure player count | A room can be configured for 2, 3, or 4 players. |
| FR-004 | Public matchmaking | A player can enter a queue for the selected player count. |
| FR-005 | Deal cards | The server creates and deals the cards. |
| FR-006 | Validate plays | The server checks each submitted card against the rules and current state. |
| FR-007 | Manage turns | The server determines which player may act. |
| FR-008 | Calculate score | The server calculates and records points. |
| FR-009 | Complete a match | The server determines when the match ends and who wins. |
| FR-010 | Reconnect | A disconnected player can reclaim their seat with valid credentials. |
| FR-011 | Synchronize state | Connected clients receive current game updates. |
| FR-012 | Protect private hands | A player receives their own cards, not opponents' card identities. |

### 2.3 Non-functional requirements

- **Security:** Clients submit actions; they do not own or alter authoritative game state.
- **Reliability:** A temporary disconnect should not automatically end a match.
- **Performance:** Game actions should be delivered with low delay under normal network conditions.
- **Scalability:** The backend should support multiple concurrent rooms.
- **Maintainability:** Rules should be separated from transport, storage, and interface code.
- **Compatibility:** Android and iOS clients should follow the same protocol and server rules.

## 3. Game rules and mechanics

This section records the supplied rules as the current proposal. House-rule variations and unresolved points are listed in [Open decisions](#15-open-decisions).

### 3.1 Deck

The proposed standard deck contains 35 cards: four suits, each with ranks 6 through Ace, with the Ace of Spades removed. A configurable 36-card variant, which retains the Ace of Spades, is also proposed.

The proposed numeric rank values are:

| Card | Rank value |
|---|---:|
| 6 | 6 |
| 7 | 7 |
| 8 | 8 |
| 9 | 9 |
| 10 | 10 |
| Jack | 11 |
| Queen | 12 |
| King | 13 |
| Ace | 14 |

An internal card identifier may use a value such as `6_HEARTS`.

### 3.2 Deal

The proposed deal gives each player five cards in two passes: three cards per player, then two more. The remaining cards stay undealt unless the final rules specify otherwise.

| Players | Cards dealt | Cards per player | Cards undealt from 35-card deck |
|---:|---:|---:|---:|
| 2 | 10 | 5 | 25 |
| 3 | 15 | 5 | 20 |
| 4 | 20 | 5 | 15 |

The relationship between the five-card hand, the number of tricks played, and any undealt cards must be confirmed for each player count before implementation is finalized.

### 3.3 Invalid hands and redealing

The supplied rules identify these possible invalid-hand conditions:

1. A player is dealt all five cards from one suit.
2. A player is dealt no card higher than 10.

If invalid-hand redealing is enabled for the room, the server deals again. Whether a hand is invalid if *any* player meets either condition, and how repeated redeals are bounded, remain to be confirmed.

### 3.4 Trick play

A trick consists of one card played by each player in the match. The proposed rules are:

1. The lead player may play any card in their hand.
2. Other players must follow the led suit if they hold a card in that suit.
3. A player with no card in the led suit may play any card.
4. There are no trumps under the documented rules.
5. The highest-ranked card in the led suit wins the trick.
6. The trick winner leads the next trick.

The provided scoring rule refers to a fifth and final trick. The number and structure of tricks should be reconciled with the selected player count and deal before the rules are treated as final.

### 3.5 Scoring

Under the proposed standard scoring, points are awarded only on the fifth and final trick:

| Winning card | Points |
|---|---:|
| 8, 9, 10, Jack, Queen, King, or Ace | 1 |
| 7 | 2 |
| 6 | 3 |

### 3.6 Optional chain bonuses

The following optional combinations are proposed. The same player must win both the fourth and fifth tricks for the bonus to apply.

| Fourth-trick winning card | Fifth-trick winning card | Bonus points |
|---|---|---:|
| 6 | 6 | 6 |
| 7 | 6 | 5 |
| 7 | 7 | 4 |

Chain bonuses are controlled by room rules and require confirmation before release.

### 3.7 Match completion

The proposed default target is 10 points. A target of 12 points has also been suggested as a configurable option. The match ends when a player reaches the configured target, and that player is declared the winner. The handling of ties or multiple players reaching the target in the same round remains open.

## 4. System architecture

### 4.1 Architecture overview

The mobile and web clients render the game and submit player actions. The backend owns the official state and is responsible for room membership, seats, dealing, validation, trick resolution, scoring, timers, and state updates.

```mermaid
flowchart TD
    A[Android player] --> B[Flutter client]
    C[iPhone player] --> D[React or Next.js web client]
    B --> E[Node.js backend]
    D --> E
    E --> F[Express HTTP API]
    E --> G[Socket.IO server]
    G --> H[Room manager]
    H --> I[Game state machine]
    I --> J[Rules engine]
    I --> K[Turn and timer manager]
    E --> L[(Persistent database)]
    G --> B
    G --> D
```

### 4.2 Design principles

- **Authoritative server:** Only the server changes the official game state.
- **Shared rules:** Implement game rules once on the backend rather than maintaining separate authoritative copies in each client.
- **Real-time updates:** Use Socket.IO for event-based communication between the clients and backend.
- **Personalized views:** Construct a player-specific state response so hidden cards are never sent to opponents.
- **Separation of concerns:** Keep rules independent of Express, Socket.IO, persistence, and frontend frameworks.

## 5. Rooms and matchmaking

### 5.1 Room configuration

The proposed supported player counts are 2, 3, and 4. A room also stores the selected match target and rule options.

```typescript
type MaxPlayers = 2 | 3 | 4;

interface RoomRules {
  maxPlayers: MaxPlayers;
  targetScore: number;
  excludeAceOfSpades: boolean;
  allowInvalidHandRedeal: boolean;
  enableChainBonus: boolean;
}
```

### 5.2 Private rooms

A private-room creator receives a unique room code and a shareable invitation link. For example:

- Room code: `K7M2P`
- Invitation link: `https://yourdomain.com/play?room=K7M2P`

Players can join by entering the code or opening the link. Android App Links may open the Flutter application. iPhone users can open the responsive web application in Safari.

```mermaid
flowchart TD
    A[Create private room] --> B[Select player count and rules]
    B --> C[Server creates room and code]
    C --> D[Share invitation]
    D --> E[Friends join]
    E --> F{Room full?}
    F -->|No| E
    F -->|Yes| G[Initialize match]
    G --> H[Play]
```

### 5.3 Public matchmaking

For public matchmaking, a player chooses a player count and enters the corresponding queue. When enough eligible players are available, the server creates a room, assigns seats, initializes the match, and notifies the players. Queue rules, wait limits, and handling of players who cancel while queued remain to be specified.

```mermaid
flowchart TD
    A[Select Quick Match] --> B[Select player count]
    B --> C[Join matching queue]
    C --> D{Enough players?}
    D -->|No| E[Continue waiting]
    E --> D
    D -->|Yes| F[Create match room]
    F --> G[Assign seats and initialize]
    G --> H[Start match]
```

### 5.4 Reconnection identity

Each player should receive a high-entropy reconnect credential. The server uses it to associate a returning connection with the player's existing seat. Store it securely on the device, transmit it only over a secure connection, and never include it in room broadcasts or other players' state.

## 6. Backend design

### 6.1 Proposed technology

| Technology | Purpose |
|---|---|
| Node.js | Server runtime |
| TypeScript | Backend implementation language |
| Express | HTTP API and middleware |
| Socket.IO | Real-time client connections and events |
| Database | Durable player, room, and match records; product choice is open |
| Redis | Optional shared room state, caching, or coordination across server instances |

### 6.2 Module responsibilities

The backend should separate transport, room management, persistence, and rules. One possible layout is:

```text
backend/
  src/
    config/
    controllers/
    middleware/
    models/
    routes/
    sockets/
    services/
    game/
      spaTypes.ts
      spaRules.ts
      spaMachine.ts
      spaScoring.ts
    rooms/
    matchmaking/
    timers/
    server.ts
  tests/
  package.json
  tsconfig.json
```

The rules engine should build and shuffle the deck, deal cards, detect invalid hands, validate plays, resolve tricks, and calculate points. It should not depend on the network or database layers, which allows the rules to be reviewed and tested independently.

### 6.3 Socket events

| Event | Direction | Purpose |
|---|---|---|
| `create_room` | Client to server | Request private-room creation |
| `join_room` | Client to server | Join a room or reconnect to a seat |
| `game_action` | Client to server | Submit an action for validation |
| `game_state` | Server to client | Deliver the viewer's current game state |
| `disconnect` | Connection lifecycle | Mark the connection as disconnected and begin recovery handling |

Additional events may be needed for matchmaking, readiness, errors, and match completion. Event names and payload schemas should be versioned and documented as the protocol is finalized.

### 6.4 Example action payload

```json
{
  "roomId": "K7M2P",
  "action": {
    "type": "PLAY_CARD",
    "cardId": "6_HEARTS"
  }
}
```

The server must derive the acting player from the authenticated socket connection. It must not trust a player ID supplied in the action payload.

## 7. Data models

The following TypeScript definitions illustrate the proposed model. They are a design starting point, not a finalized database schema.

### 7.1 Card

```typescript
export type Suit = "SPADES" | "HEARTS" | "DIAMONDS" | "CLUBS";

export type Rank = 6 | 7 | 8 | 9 | 10 | 11 | 12 | 13 | 14;

export interface Card {
  id: string;
  suit: Suit;
  rank: Rank;
}
```

### 7.2 Player state

```typescript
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
```

Reconnect credentials should be managed separately from public player data and should not be included in state sent to other players.

### 7.3 Room and trick records

```typescript
export interface Room {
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

export interface PlayedCard {
  playerId: string;
  card: Card;
}

export interface WonTrick {
  trickNumber: number;
  winningCard: Card;
}
```

### 7.4 Persistence

An in-memory `Map` can support a prototype, but it loses active room state when the process restarts and does not share state across multiple server instances. A production design should persist enough room and match state to support recovery and should define retention, cleanup, and backup policies. The database and schema have not yet been selected.

## 8. Game lifecycle and state machine

### 8.1 Phases

| Phase | Purpose |
|---|---|
| `WAITING_FOR_PLAYERS` | Wait for the configured number of players. |
| `CUT_DECK` | Wait for the deck-cut action, if used by the finalized rules. |
| `DEALING` | Shuffle and distribute cards. |
| `TRICK_PLAY` | Accept legal card plays. |
| `ROUND_OVER` | Show the completed round and update scores. |
| `MATCH_OVER` | Show the final result and stop match actions. |

The source design combines dealing with the deck-cut transition in one example. Keep `DEALING` as a distinct phase if the client needs to show it or if it has separate server behavior.

### 8.2 State transitions

```mermaid
stateDiagram-v2
    [*] --> WAITING_FOR_PLAYERS
    WAITING_FOR_PLAYERS --> CUT_DECK: Required players joined
    CUT_DECK --> DEALING: Cut completed
    DEALING --> TRICK_PLAY: Cards distributed
    TRICK_PLAY --> TRICK_PLAY: Legal card played
    TRICK_PLAY --> ROUND_OVER: Round completed
    TRICK_PLAY --> MATCH_OVER: Target score reached
    ROUND_OVER --> CUT_DECK: Next round
    MATCH_OVER --> [*]
```

### 8.3 Action validation

Before accepting a card play, the server verifies that:

1. The room is in `TRICK_PLAY`.
2. The authenticated player is assigned to the room and has the active turn.
3. The selected card is in that player's hand.
4. The player follows suit if required.
5. The action has not already been processed.

Invalid actions should return a structured error and leave the game state unchanged.

### 8.4 Resolving a trick and round

When every player has played one card, the server compares the cards of the led suit, selects the highest-ranked card, records its player as the trick winner, and makes that player the next lead. At the end of a round, the server calculates points, updates the scores, checks the match target, and either ends the match or prepares the next round. Dealer rotation and the next round's lead must follow the finalized rules.

## 9. Client applications

### 9.1 Android

The Android client will be built with Flutter. It will provide the home screen, room creation and joining, lobby, player and score displays, card table, action submission, real-time updates, connection status, and secure local storage for reconnect credentials. The proposed Socket.IO client package is `socket_io_client`.

### 9.2 iOS web client

The iPhone experience will use a responsive React or Next.js web application. It will provide the same gameplay and room features as the Android client. The proposed Socket.IO package is `socket.io-client`.

The web application should account for iPhone screen sizes, Safari viewport behavior, safe-area insets, touch-friendly card interactions, and persistence of reconnect information.

### 9.3 Shared client behavior

Both clients should render the server-provided state, show only the local player's cards, send actions, display server errors and connection status, and restore the game after reconnecting. Clients may provide visual hints, but the backend remains responsible for official validation, trick winners, and scores.

## 10. Security and fair play

### 10.1 Server authority and hidden information

Clients send intended actions, not replacement game states. For each update, the server should create a personalized view that includes the viewer's hand and opponents' card counts without exposing opponents' card identities.

```typescript
export function stateForPlayer(
  state: SpaGameState,
  viewerPlayerId: string
) {
  return {
    ...state,
    players: state.players.map((player) => ({
      id: player.id,
      name: player.name,
      seatIndex: player.seatIndex,
      score: player.score,
      wonTricksCount: player.wonTricks.length,
      cardCount: player.hand.length,
      hand: player.id === viewerPlayerId ? player.hand : undefined
    }))
  };
}
```

Ensure the state contains no other private fields before broadcasting it. In particular, do not broadcast reconnect credentials, socket identifiers, or internal matchmaking data.

### 10.2 Authentication and validation

For each connection and action, the backend should:

- Authenticate the connection and bind it to a player.
- Confirm the player belongs to the specified room.
- Confirm the current phase and turn permit the action.
- Validate the action schema and card ownership.
- Reject invalid or unauthorized requests without changing state.
- Prevent duplicate processing of retried actions.

The sample design does not fully implement these protections; they are required before production deployment.

### 10.3 Additional safeguards

- Use HTTPS and secure WebSocket connections.
- Restrict CORS to approved application origins.
- Validate and rate-limit sensitive requests.
- Protect reconnect credentials in transit and at rest.
- Check room membership before sending room updates.
- Keep private player data out of logs.

## 11. Reconnection and turn management

### 11.1 Reconnection

The server should retain a disconnected player's seat and current match state. After authenticating a reconnect credential, it should bind the new connection to the existing player and send that player a personalized current state.

```mermaid
sequenceDiagram
    participant P as Player device
    participant S as Socket.IO server
    participant R as Room manager
    P->>S: Connect with reconnect credential
    S->>R: Find player and room
    R-->>S: Return seat and current state
    S->>R: Bind new connection
    S->>P: Send personalized game state
    P->>P: Restore game interface
```

### 11.2 Turn timeout

The proposed turn duration is 12 seconds. On timeout, the server may automatically play a legal card. The intended policy is to select the lowest legal card, but the supplied example selects the first legal card in hand. Implement and document one deterministic policy before release.

Timer callbacks must read the latest room state before acting. They should be cancelled or invalidated when a turn ends, the room closes, or the match completes so that an old timer cannot modify a newer state.

### 11.3 Trick display delay

A delay of approximately 1.2 seconds after a trick is proposed so players can see the result before the table resets. The delay should be configurable or consistently applied by the server so clients remain synchronized.

## 12. Deployment and operations

### 12.1 Hosting

The backend requires a persistent WebSocket-capable process. AWS EC2 Free plan is selected for the initial Node.js server, with Nginx and HTTPS in front of Socket.IO. The Flutter Android app and the Netlify-hosted Safari client connect to the same public game-server URL. The Free plan is for prototype use and active rooms remain in process memory.

The Flutter Android application may be distributed through Google Play or other approved Android distribution channels.

### 12.2 Production readiness

Before public release, the deployment should include:

- Managed environment variables and secrets.
- HTTPS and secure WebSocket configuration.
- Explicit CORS allowlists.
- Persistent storage and a recovery plan for active matches.
- Socket authentication and authorization.
- Structured logging, monitoring, and alerting.
- Load and reconnect testing for concurrent rooms.
- Database backups and a tested restore procedure.

## 13. Testing and quality assurance

### 13.1 Rules tests

| ID | Scenario | Expected result |
|---|---|---|
| GT-001 | Build the standard deck | 35 unique cards; Ace of Spades excluded |
| GT-002 | Build the optional deck | 36 unique cards; Ace of Spades included |
| GT-003 | Deal to two players | Five cards per player |
| GT-004 | Deal to three players | Five cards per player |
| GT-005 | Deal to four players | Five cards per player |
| GT-006 | Play a card not in the player's hand | Reject the action |
| GT-007 | Play out of turn | Reject the action |
| GT-008 | Fail to follow suit while holding that suit | Reject the action |
| GT-009 | Complete a trick | Select the correct winner |
| GT-010 | Complete a scoring trick | Calculate points according to configured rules |

### 13.2 Multiplayer scenarios

Verify two-, three-, and four-player rooms; mixed Android and iPhone rooms; full rooms; invalid room codes; disconnects during a turn; reconnection during a match; simultaneous submissions; and matchmaking cancellation and completion.

### 13.3 Security scenarios

Verify that players cannot play another player's card, act out of turn, see opponents' cards, join a full room, or submit actions with an invalid reconnect credential. Confirm that unauthenticated sockets are rejected and retried actions cannot cause duplicate plays.

### 13.4 Cross-platform consistency

Run Android and iPhone clients in the same room and confirm they show consistent player order, played cards, active turn, scores, trick number, and match status.

## 14. Potential future features

These features may be considered after the initial multiplayer release:

- **Player profiles:** Usernames, profile pictures, match history, and win statistics.
- **Social features:** Friends, invitations, quick chat, local expressions and reactions, and player reporting.
- **Competitive play:** Leaderboards, ranked matchmaking, tournaments, and seasonal competitions.
- **Gameplay enhancements:** Additional house rules, more game modes, card animations, sound and haptic feedback, and spectator mode.

These are possibilities for future planning, not confirmed first-release requirements.

## 15. Open decisions

| ID | Decision | Current proposal or issue | Status |
|---|---|---|---|
| OD-001 | Supported player counts | Room design proposes 2, 3, and 4 players. | Confirm |
| OD-002 | Four-player format | Team arrangement and turn rules are not defined. | Open |
| OD-003 | Suit names | Traditional names (Spa, Yet, Krin, Kelo) need mapping to standard suit identifiers. | Confirm mapping |
| OD-004 | Standard deck | 35 cards, excluding the Ace of Spades. | Confirm |
| OD-005 | Optional deck | A 36-card mode retaining the Ace of Spades is proposed. | Optional; confirm |
| OD-006 | Invalid hands | Same-suit five-card hand or no card above 10. | Confirm and define redeal limits |
| OD-007 | Hand and trick structure | Five cards are dealt, while scoring references a fifth trick; confirm the complete round structure for each player count. | Open |
| OD-008 | Chain bonuses | Three fourth/fifth-trick combinations are proposed. | Confirm |
| OD-009 | Match target | 10 points by default; 12 also proposed. | Confirm |
| OD-010 | Turn timeout | 12 seconds proposed. | Confirm |
| OD-011 | Timeout card selection | Lowest legal card intended; example code uses the first legal card. | Define and implement |
| OD-012 | Database | Product and schema have not been selected. | Open |
| OD-013 | Hosting provider | Initial Socket.IO server is deployed to AWS EC2 Free plan at `my-spa-game.duckdns.org`. | Deployed; monitor Free plan limits |
| OD-014 | Authentication | Socket authentication is required; implementation is incomplete. | Implement |
| OD-015 | Match recovery | Durable storage or a Redis-backed approach is proposed. | Design |
| OD-016 | Ties and dealer rotation | Tie handling and dealer rotation between rounds are not defined. | Open |

## Conclusion

The proposed product connects Flutter Android and React or Next.js iPhone clients through a shared backend. The backend manages rooms, game state, card distribution, rule enforcement, scoring, timers, and reconnection, while each client displays a player-specific view.

The architecture provides a foundation for cross-platform multiplayer play. Finalizing the open rule decisions, persistence design, authentication, and hosting approach is necessary before production implementation.

**Document status:** Draft for review; game-rule and technical decisions remain open as listed above.
