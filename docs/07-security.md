# 07 Security

## 1. Purpose

This document defines security and fair-play requirements for multiplayer rooms, hidden card information, player actions, and reconnection.

## 2. Server authority

The server is the only authority that changes official game state. Clients submit intended actions. They must not submit replacement hands, scores, trick winners, turn indexes, or other authoritative state.

For each action, the backend must authenticate the connection, identify the player, verify room membership and turn ownership, validate the action against the current phase and rules, and reject invalid requests without mutating state.

## 3. Hidden card information

Each player should receive a personalized state view. It may include that player's own cards and opponents' card counts, but must not include opponents' card identities. Reconnect credentials, socket IDs, and internal matchmaking data must also be excluded from player broadcasts.

Example pattern:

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

Use explicit response models rather than relying on serialization of internal server objects.

## 4. Authentication and reconnect credentials

Email/password accounts are handled by Supabase Auth. Passwords are not stored in the app or `public.profiles`; the app sends them over HTTPS to Supabase Auth, which verifies credentials and stores salted password hashes in its private auth schema. Store only a player's display name in the app profile row.

The Flutter client may contain the Supabase project URL and publishable key. Never include a secret/service-role key in a mobile binary. Persist refresh sessions in encrypted platform storage and exclude those records from Android cloud backup. Enable row-level security for every exposed table. The `profiles` policies must limit reads and updates to the row whose ID equals `auth.uid()`.

Authenticate a socket connection before accepting game actions. The Node backend verifies the Supabase access-token signature and claims using the project's published JWKS, then binds the verified user ID to the connection. Never trust a player ID supplied by the client. A reconnect credential should be high entropy, stored securely on the device, transmitted only over TLS, and protected at rest if persisted. Do not send it to other clients or write it to logs.

Invalid or expired credentials must not reclaim a seat. The policy for credential rotation, expiry, and account recovery remains to be designed.

## 4.1 Friends

- A request needs the other player's code, or a table or tournament shared with them.
- Only friends can see whether a player is online.
- A declined request is not announced to the sender, and cannot be sent again.
- At most 50 requests can wait for one player's answer.

## 5. Transport and request safeguards

- Use HTTPS and secure WebSocket connections.
- Restrict CORS to approved origins.
- Validate payload schemas and enforce size limits.
- Rate-limit room creation, joining, and other sensitive operations.
- Check room membership before every room update or broadcast.
- Protect state changes against duplicate retries.
- Keep private card data and credentials out of logs and analytics.

## 6. Reconnection security

When a player reconnects, the server should authenticate the credential, locate the assigned seat, bind the new connection, and send only that player's current view. A reconnect request must not allow the requester to select another player's ID or seat.

## 7. Anti-cheat validation

At minimum, the backend must prevent players from playing cards they do not hold, acting out of turn, failing to follow suit when legally required, viewing opponents' cards, joining full rooms, or submitting actions after the match has ended. Security and multiplayer test cases are listed in [09 Testing](09-testing.md).
