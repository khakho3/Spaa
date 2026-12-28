# 04 System Architecture

## 1. Purpose

This document describes the complete proposed system for the Ghanaian Spa multiplayer game: the Android and iPhone experiences, web delivery, backend services, real-time game flow, persistence, security boundaries, and production hosting.

The iPhone Safari client is a responsive Next.js web application in `../ios_web`. It connects to the same game backend and Supabase Auth project as the Flutter Android application. A native iOS application is not currently in scope. Supabase Auth and Supabase Postgres provide account identity and player profiles; Node.js, Express, and Socket.IO provide the authoritative game backend. See [11 Decisions](11-decisions.md).

## 2. System context

Players use a mobile client to create or join a room, play cards, and receive state updates. Both clients communicate with one shared backend. The backend validates every action and owns the official match state. A database preserves information needed by the product and for recovery; Redis may support short-lived state and coordination if the backend is scaled across instances.

```mermaid
flowchart LR
    subgraph Players
        A[Android player]
        I[iPhone player]
    end

    subgraph Client_Applications[Client applications]
        FA[Flutter Android app]
        IW[Responsive iOS web app<br/>React or Next.js in Safari]
        A --> FA
        I --> IW
    end

    subgraph Delivery[Web and network delivery]
        DNS[DNS and HTTPS]
        WEB[Web hosting and CDN<br/>serves iOS web app]
        EDGE[HTTPS load balancer or edge proxy]
    end

    subgraph Backend[Game backend]
        API[Node.js API<br/>Express]
        WS[Socket.IO gateway]
        ROOM[Room and matchmaking services]
        GAME[Authoritative game engine<br/>rules, state machine, scoring]
        TIMER[Turn and timeout service]
    end

    subgraph Supabase[Identity and database]
        AUTH[Supabase Auth<br/>email/password and sessions]
        DB[(Supabase Postgres<br/>auth.users and profiles)]
    end

    subgraph Data[Persistence and operations]
        REDIS[(Optional Redis<br/>adapter, queue, cache)]
        OBS[Logs, metrics, alerts]
    end

    FA -->|HTTPS / WSS| DNS
    IW -->|downloads app| WEB
    IW -->|HTTPS / WSS| DNS
    FA -->|HTTPS signup and login| AUTH
    IW -->|HTTPS signup and login| AUTH
    DNS --> EDGE
    EDGE --> API
    EDGE --> WS
    AUTH --> DB
    API -. verifies JWT with Supabase JWKS .-> AUTH
    WS -. verifies JWT with Supabase JWKS .-> AUTH
    API --> ROOM
    WS --> ROOM
    ROOM --> GAME
    GAME --> BOARD1[Board 1 state]
    GAME --> BOARD2[Board 2 state]
    BOARD1 --> TIMER[Per-board timers]
    BOARD2 --> TIMER
    ROOM --> DB
    GAME --> DB
    ROOM -. optional coordination .-> REDIS
    WS -. multi-instance adapter .-> REDIS
    API --> OBS
    WS --> OBS
    GAME --> OBS
```

## 3. Client applications

### 3.1 Android application

The proposed Android client is a Flutter application. It provides the game interface and sends player actions to the backend. Its responsibilities include:

- Showing the home screen, room creation, room joining, and matchmaking.
- Showing the lobby, player seats, readiness, and room configuration.
- Rendering the player's hand, current trick, scores, and turn indicator.
- Sending actions and displaying server responses.
- Showing network status and recovering the match after a reconnect.
- Storing a reconnect credential using secure device storage.
- Signing up and signing in through Supabase Auth; the game backend receives only the resulting access token.

The real-time client package is `socket_io_client`. Team 2v2 renders the local player's board and the other board's status; after the local board ends, it shows the other live board read-only. The client protocol should be versioned independently of the UI implementation.

### 3.2 iPhone web application

The iPhone experience is a responsive Next.js web application in `../ios_web`, served over HTTPS and opened in Safari. It signs players in with Supabase Auth and uses Socket.IO to connect to the game backend for room actions and real-time events.

The web application provides:

- Providing the same room, lobby, matchmaking, and gameplay capabilities as Android.
- Email/password and Google sign-in through the shared Supabase project.
- A two-table 2v2 view, live read-only spectator handoff, private hands, played-card history, and combined round summary.
- Adapting the table and cards to iPhone screen sizes and touch interaction.
- Handling Safari lifecycle events, including switching apps, screen locking, reloads, and suspended tabs.
- Respecting safe-area insets and Safari viewport behavior.
- Persisting only the minimum reconnect information needed, using an appropriate browser storage mechanism and protecting it from exposure to other users of the device.
- Re-establishing the Socket.IO connection and requesting the latest player-specific state after a network interruption.

The proposed JavaScript real-time package is `socket.io-client`. Add to Home Screen support may be added, but the initial design does not depend on it. A browser-based client is not a native iOS app and does not use native iOS distribution unless the product scope changes.

### 3.3 Shared client rules

Both clients use the same backend endpoints, event names, payload schemas, and server-enforced game rules. Clients render state and submit intents; they do not decide official scores, validate a card play, or select the winner of a trick. Each client receives a tailored view that omits opponents' card identities.

## 4. Web and network delivery

### 4.1 iOS web delivery

The iPhone web client is a static or server-rendered web application hosted on an HTTPS-capable web platform. A CDN may cache versioned static assets such as JavaScript bundles, styles, and images. API calls and Socket.IO connections go to the backend domain and must not be served from a cache.

Use separate, explicit origins for the web client and backend where appropriate. Configure the backend CORS allowlist for approved web origins. Production traffic must use HTTPS and secure WebSockets (`wss`).

### 4.2 Backend delivery

The backend should run on hosting that supports long-lived WebSocket connections. A load balancer or edge proxy may terminate TLS and route HTTP and WebSocket traffic to the backend. It must support WebSocket upgrades and connection timeouts suitable for active games.

The current hosting target is a single Node.js process on AWS EC2, fronted by an HTTPS reverse proxy for secure Socket.IO connections. Serverless functions that cannot maintain persistent Socket.IO connections are not appropriate for the real-time gateway. The EC2 prototype keeps room state in process memory, so restarts end active rooms.

## 5. Backend components

| Component | Responsibility |
|---|---|
| HTTP API | Health checks and request-response operations such as room creation or account/session actions, where assigned to HTTP. |
| Socket.IO gateway | Authenticates real-time connections, accepts game action events, and sends player-specific updates. |
| Authentication/session service | Supabase Auth manages email/password identity and sessions. The game API and Socket.IO gateway verify Supabase access tokens and derive player identity from the verified subject claim. |
| Room service | Creates rooms, assigns seats, validates capacity, and manages room membership. |
| Matchmaking service | Places players in queues and creates a match when enough eligible players are available. |
| Game state machine | Controls legal phases and transitions. |
| Rules engine | Builds and shuffles decks, deals cards, validates plays, resolves tricks, and calculates scores. |
| Turn/timer service | Manages turn deadlines, timeout policies, and stale timer cancellation. |
| Persistence service | Stores player, room, and match data required by product features and recovery. |
| Observability | Records operational events, service health, errors, and performance without exposing secrets or hidden cards. |

The rules engine should be independent of Express, Socket.IO, the database, and frontend frameworks. The backend module layout and event examples are described in [05 Backend Design](05-backend-design.md).

## 6. Data and infrastructure

### 6.1 Persistent database

Supabase Postgres stores Supabase-managed credentials in its private `auth` schema and player names in `public.profiles`. The profiles migration enables row-level security so a client can read or update only its own profile. The same Postgres project is the selected target for durable game records, subject to match recovery, retention, backups, and transaction design.

### 6.2 Redis (optional)

Redis may be used for matchmaking queues, short-lived coordination, caching, or the Socket.IO adapter when the backend runs multiple instances. Redis does not remove the need to define durable match recovery. The source of truth and recovery behavior must be explicit before using Redis to hold active state.

### 6.3 Prototype storage

An in-memory JavaScript `Map` can be used for an early prototype. It loses rooms on restart and cannot provide shared room state across multiple backend instances. It is not a production persistence strategy.

## 7. Main request and game flows

### 7.1 Initial load and connection

1. The Android player opens the Flutter application. The iPhone player opens the web URL in Safari; Safari downloads the web client from the web host or CDN.
2. The client loads configuration and establishes an HTTPS connection to the backend.
3. The client signs in or resumes its Supabase Auth session. Supabase Auth issues and refreshes the access token.
4. The client opens a Socket.IO connection using secure WebSockets and presents the access token.
5. The backend verifies the token signature and claims, then associates the socket with the verified player identity.

### 7.2 Create or join a private room

1. The client sends a create-room or join-room request.
2. The backend checks the request, room rules, room capacity, and player authorization.
3. The room service assigns a seat and initializes the room record.
4. The backend returns the room code and current player-specific lobby state.
5. Room updates are sent to authorized members only.

### 7.3 Play a card

1. The client sends a `game_action` containing the room and intended card action.
2. The backend identifies the player from the authenticated socket, not from a client-supplied player ID.
3. The game engine validates phase, turn, card ownership, follow-suit, and duplicate submission.
4. The backend applies the action to authoritative state and persists it according to the recovery design.
5. The backend constructs a personalized state for each player and emits a `game_state` update.
6. Each client renders the received state.

```mermaid
sequenceDiagram
    participant A as Android Flutter app
    participant I as iPhone Safari web app
    participant S as Socket.IO gateway
    participant G as Game engine
    participant D as Database

    A->>S: game_action (authenticated socket)
    S->>G: Validate player, turn, card, phase
    G->>G: Apply legal play and resolve state
    G->>D: Persist action/state as configured
    D-->>G: Commit result
    G-->>S: Updated authoritative state
    S-->>A: Personalized game_state
    S-->>I: Personalized game_state
    Note over A,I: Each client receives its own hand only
```

## 8. iPhone-specific lifecycle and reconnection

Safari may suspend a tab or interrupt its network connection when the user switches apps, locks the phone, or loses connectivity. The iPhone client should treat Socket.IO connection status as transient and not assume a disconnected socket means the match ended.

On reconnection, the client presents its protected reconnect credential or authenticated session. The backend verifies it, locates the existing player seat, binds the new socket, and sends a fresh player-specific state. The client replaces any stale local game state with that server response.

```mermaid
sequenceDiagram
    participant I as iPhone Safari
    participant S as Socket.IO gateway
    participant R as Room and session services
    participant D as Persistent database

    I->>S: Reconnect with authenticated session
    S->>R: Validate identity and find existing seat
    R->>D: Load current room state if needed
    D-->>R: Room and player seat
    R-->>S: Authorized player and room
    S-->>I: Fresh personalized game_state
    I->>I: Replace stale local view and resume
```

## 9. Security boundaries

- Device clients are untrusted, including the browser client.
- TLS protects traffic between clients, web hosting, and backend services.
- The backend authenticates users and authorizes each room action.
- The game engine validates every state-changing action.
- Personalized state responses prevent hidden card identities from crossing player boundaries.
- The database and Redis are private infrastructure and must not be directly accessible from clients.
- Logs and metrics must not contain reconnect credentials or hidden card identities.

Detailed controls are defined in [07 Security](07-security.md).

## 10. Environments and deployment view

Maintain separate development, staging, and production configurations. A typical production deployment includes:

```mermaid
flowchart TB
    subgraph Clients
        AND[Android app]
        IPH[iPhone Safari]
    end
    CDN[HTTPS web host / CDN]
    EDGE[Backend HTTPS and WebSocket edge]
    APP[Node.js backend instances]
    DB[(Persistent database)]
    REDIS[(Optional Redis)]
    MON[Monitoring and logs]

    IPH --> CDN
    AND --> EDGE
    IPH --> EDGE
    CDN -. serves web assets .-> IPH
    EDGE --> APP
    APP --> DB
    APP -. optional shared coordination .-> REDIS
    APP --> MON
```

The deployment must route HTTP and WebSocket traffic correctly, keep secrets outside source control, configure approved web origins, and provide backups and a recovery procedure. Hosting selection and operational ownership remain open.

## 11. Architecture decisions and dependencies

| Area | Current direction | Status |
|---|---|---|
| Android | Flutter mobile application | Implemented; dual-board 2v2 UI added |
| iPhone | Next.js web application in Safari | Implemented in `ios_web`; production deployment open |
| API | Node.js, TypeScript, and Express | Implemented prototype |
| Real-time transport | Socket.IO over secure WebSockets | Implemented prototype |
| Game authority | Backend game engine and state machine | Required design principle |
| Authentication | Supabase Auth with email/password, email verification, and access tokens | Selected for account milestone |
| Database | Supabase Postgres for profiles and the planned durable game records | Selected; game schema/recovery open |
| Redis | Optional queue and multi-instance coordination | Optional; design required if scaling |
| Hosting | Web host/CDN plus WebSocket-capable backend hosting | Provider open |

## 12. Related documents

- [01 Product Overview](01-product-overview.md) - product purpose and supported platforms.
- [02 Requirements](02-requirements.md) - product and system requirements.
- [05 Backend Design](05-backend-design.md) - modules, payloads, and data structures.
- [06 Game State Machine](06-game-state-machine.md) - phases and legal transitions.
- [07 Security](07-security.md) - authentication, hidden information, and fair play.
- [08 UI/UX Design](08-ui-ux-design.md) - user journeys and mobile interaction requirements.
- [10 Deployment](10-deployment.md) - environments, release, and operations.
- [11 Decisions](11-decisions.md) - unresolved architecture and product choices.
