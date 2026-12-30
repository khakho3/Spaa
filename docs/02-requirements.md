# 02 Requirements

## 1. Purpose

This document records the proposed functional and non-functional requirements for the first multiplayer release. Requirements use IDs to support traceability into design and testing.

## 2. Functional requirements

| ID | Requirement | Description |
|---|---|---|
| FR-001 | Create a private room | A player can create a room and receive a room code or invitation link. |
| FR-002 | Join a room | A player can join using a valid code or link. The server rejects invalid or full rooms. |
| FR-003 | Configure room rules | A room can be configured for 2, 3, or 4 players, a host-selected positive whole-number winning score, and the supported four-player scoring mode. |
| FR-004 | Public matchmaking | A player can join a queue for a selected player count and be matched when enough players are available. |
| FR-005 | Deal cards | The server creates, shuffles, and deals cards according to the configured rules. |
| FR-006 | Validate plays | The server verifies card ownership, turn order, game phase, and follow-suit requirements. |
| FR-007 | Manage turns | The server advances play anticlockwise and unlocks each next turn after the previous card's 2-second flight. |
| FR-008 | Resolve tricks | The server determines the trick winner from the cards played and agreed rules. |
| FR-009 | Calculate scores | The server calculates and records points using the configured scoring rules. |
| FR-010 | Complete a match | The server checks the target score and declares the winner according to the finalized tie rules. |
| FR-011 | Reconnect | A disconnected player can reclaim their seat with valid reconnect credentials. |
| FR-012 | Synchronize state | Connected clients receive current, player-specific game state after accepted actions. |
| FR-013 | Protect hidden hands | Clients receive their own card identities and only opponents' card counts. |
| FR-014 | Handle invalid actions | The server rejects invalid requests without changing official game state. |
| FR-015 | Show connection state | The client communicates connectivity and reconnection status to the player. |
| FR-016 | First-run onboarding | The client presents a welcome screen and onboarding slides on first launch, then remembers completion on the device. |
| FR-017 | Account entry screens | The client provides separate login and sign-up forms with input validation. Authentication requires a connected identity service before credentials can be submitted. |
| FR-018 | Guest play | On Android, a guest can play complete matches against the AI on the phone, without an account or a connection. These matches earn no XP. |
| FR-019 | Simultaneous 2v2 boards | In Team 2v2, run two 1v1 boards from one shared deck with independent turns, resolution timers, and public trick history. |
| FR-020 | Dual-board synchronization | Let a finished board spectate the other board, keep unplayed hands private, and aggregate team points only after both boards finish. |
| FR-021 | Rematch | After a match, the people at a table can play again without a new room code. |
| FR-022 | Leave a match | A player can leave a match in progress. The others play on, with the AI in that seat. |
| FR-023 | Keep tables moving | No single player can hold up a private table by not acting. |
| FR-024 | Player records | The server keeps each signed-in player's wins, XP, rank, and achievements. |
| FR-025 | Leaderboard | Signed-in players can see who earned the most XP this week and overall. |

## 3. Non-functional requirements

| ID | Area | Requirement |
|---|---|---|
| NFR-001 | Security | Clients submit actions but cannot directly change authoritative state. |
| NFR-002 | Privacy | Opponent hands and reconnect credentials are not sent to other players. |
| NFR-003 | Reliability | A temporary disconnect does not automatically destroy an active match. |
| NFR-004 | Performance | Under normal network conditions, game actions should synchronize with low delay. Define measurable service targets before launch. |
| NFR-005 | Scalability | The backend can support multiple simultaneous rooms and can scale without splitting a room's authoritative state. |
| NFR-006 | Maintainability | Rules, transport, storage, and presentation concerns are kept in separable modules. |
| NFR-007 | Compatibility | Android and iOS clients use a shared, versioned protocol. |
| NFR-008 | Observability | Production operations can monitor errors, connection health, and service availability without logging private card data or secrets. |

## 4. Requirement notes

Team 2v2 uses seats 0/2 and 1/3 as partnerships, with seats 0/1 on Board 1 and seats 2/3 on Board 2. Both boards draw their hands from the same shuffled deck. Remaining technical decisions and production limits are tracked in [11 Decisions](11-decisions.md).

## 5. Release acceptance summary

A first release should not be considered ready until room creation and joining, legal gameplay, scoring, hidden-card protection, reconnect behavior, and cross-platform synchronization pass the acceptance checks in [09 Testing](09-testing.md). Operational and security requirements in [10 Deployment](10-deployment.md) and [07 Security](07-security.md) also apply.
