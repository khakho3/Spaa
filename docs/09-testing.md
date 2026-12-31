# 09 Testing

## 1. Purpose

This document defines the proposed verification scenarios for rules, multiplayer behavior, security, and cross-platform consistency. Exact performance targets and release thresholds must be agreed before launch.

## 2. Rules test cases

| ID | Scenario | Expected result |
|---|---|---|
| GT-001 | Build the standard deck | 35 unique cards; Ace of Spades excluded. |
| GT-002 | Build the optional decks | 36 unique cards with the Ace of Spades included; 32 unique cards and no ace without aces. |
| GT-003 | Deal to two players | Each receives five cards. |
| GT-004 | Deal to three players | Each receives five cards. |
| GT-005 | Deal to four players | Each receives five cards. |
| GT-006 | Play a card not in the player's hand | Action is rejected; state is unchanged. |
| GT-007 | Play out of turn | Action is rejected; state is unchanged. |
| GT-008 | Fail to follow suit while holding led suit | Action is rejected. |
| GT-009 | Complete a trick | Correct winner is selected according to the approved rules. |
| GT-010 | Complete a scoring trick | Points match the configured scoring rules. |
| GT-011 | Score each 6/7 Trick 4-5 combo | 7+7=4, 7+6=5, 6+7=5, and 6+6=6 points when the same scoring side wins both tricks. |
| GT-012 | Reach target score | Match ends and winner is determined according to tie rules. |
| GT-013 | Break a chain | No bonus if Trick 4 and Trick 5 winners differ in Individual mode, belong to different teams in 2v2, or Trick 5 is won with an 8-Ace. |
| GT-014 | 4-player Individual scoring | The Trick 5 winner receives points on their own score; no team score is awarded. |
| GT-015 | 4-player Team 2v2 scoring | Seats 0+2 and 1+3 share scores; either partner can complete the Trick 4-5 chain. |
| GT-016 | Configure four-player lobby | Host can choose Solo or Teams 2v2, players can claim open seats, and the host starts once all seats are filled. |
| GT-017 | Deal simultaneous 2v2 boards | Deal Board 1's pair, then Board 2's pair from the same shuffled deck; confirm all 20 dealt cards are unique and all hands have five cards. |
| GT-018 | Resolve both boards independently | Confirm each board has separate turns, timers, 2.25-second trick reveals, scoring, and chain evaluation. |
| GT-019 | Finish one board early | Lock the completed board, show its players the other board live, and hide every unplayed hand. |
| GT-020 | Complete the 2v2 barrier | Do not aggregate scores or advance while either board is active; add both board results once both finish. |
| GT-021 | Resolve same-round target crossing | If both teams reach target together, higher score wins; equal totals start sudden death. |
| GT-022 | Ask for a rematch | Scores return to zero and the match restarts once every connected person has asked. |
| GT-023 | Leave a match in progress | The AI plays the seat, the match counts as a loss, and the seat can be taken back with the room code. |
| GT-024 | Do nothing at a private table | The cut, the reassembly, the turn, and the next deal each happen at their limit. |
| GT-025 | Let an AI seat win a round | Any person at the table can deal the next round. |
| GT-026 | Finish a match | Every signed-in player's record gains the right XP, exactly once. |
| GT-027 | Start a tournament with an odd number of players | It is refused until everyone has a partner. |
| GT-028 | Play a tournament with three teams | One team rests, the losers are out, and one pair wins the final. |
| GT-029 | Leave or drop out during a tournament | The AI plays on, and the player can return with the code. |
| GT-030 | Ask someone to be friends | They become friends only after accepting. A declined request does not come back. |

## 2.1 Automated tests

| Part | Command | Covers |
|---|---|---|
| Backend | `npm test` in `backend` | Rules, AI levels, rooms, sign-in checks, player records, tournaments, friends, and whole matches over real sockets with shortened pauses |
| iPhone web client | `npm test` in `ios_web` | How a table and a tournament are described to the player, particles, and the shuffle |
| Android app | `flutter test` in `android_app` | The same, plus the AI levels, the offline game, the leave dialog, the suit signs, and the tournament and friends screens |

The web tests need Node.js 22.18 or newer, which runs TypeScript directly. After changing the shuffle, run `UPDATE_SHUFFLE=1 npm test` in `ios_web`, then copy the change to `android_app/lib/effects/shuffle_motion.dart` until its test passes too.

## 3. Room and multiplayer scenarios

- Create and join private rooms with two, three, and four players.
- Reject invalid room codes and attempts to join full rooms.
- Match Android and iPhone clients in the same room.
- Match players through public matchmaking and cancel while queued.
- Disconnect during a turn and reconnect to the same seat.
- Reconnect after a server restart according to the approved recovery guarantee.
- Submit simultaneous or duplicate actions and confirm state changes only once.
- Confirm a finished board becomes a spectator view and the room waits at the two-board barrier before advancing.

## 4. Security scenarios

- A player cannot play a card belonging to another player.
- A player cannot act out of turn or after match completion.
- A player cannot see opponents' card identities in any state payload.
- A player cannot join a full room or impersonate another seat.
- Invalid reconnect credentials are rejected.
- Unauthenticated sockets cannot submit actions.
- Duplicate requests do not result in duplicate plays or score changes.
- Logs and client errors do not expose credentials or hidden card information.

## 5. Cross-platform acceptance criteria

In a mixed Android and iPhone match, all clients show consistent player order, current trick, active turn, scores, trick number, and match status. Each player sees their own cards and only opponents' card counts. A valid action accepted by the server appears consistently on all connected clients.

## 6. Release acceptance criteria

The first release is acceptable when:

1. Required private-room and matchmaking flows work for approved player counts.
2. The finalized rules are implemented and all rules tests pass.
3. Server-side validation rejects invalid actions without state corruption.
4. Hidden information is not exposed to other players.
5. Reconnection meets the approved recovery behavior.
6. Android and iPhone clients remain synchronized through normal play and reconnects.
7. Deployment, monitoring, and recovery procedures are documented and exercised.

Testing should use the final approved rules from [03 Game Rules](03-game-rules.md) and resolved entries in [11 Decisions](11-decisions.md).
