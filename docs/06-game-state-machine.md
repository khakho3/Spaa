# 06 Game State Machine

## Phases

| Phase | Purpose |
|---|---|
| `WAITING_FOR_PLAYERS` | Wait until the configured 2, 3, or 4 seats are filled; a four-player room waits for the host to start after seat selection. |
| `SHUFFLING` | Show the dealer shuffling for 10 seconds. |
| `CUT_DECK` | The next player taps the deck or lifts a top packet. |
| `CUTTING_DECK` | Show the top tap or packet lift to all players. |
| `REASSEMBLE_DECK` | After a cut, the dealer places the remaining packet on top. |
| `REASSEMBLING_DECK` | Show the dealer placing the remaining packet onto the lifted packet. |
| `DEALING_CARDS` | Deal a visible 3-card packet to each seat, then a visible 2-card packet to each seat. |
| `TRICK_PLAY` | Accept a legal card from the player whose turn it is; Team 2v2 tracks this state independently on each board. |
| `TRICK_RESOLVING` | Keep the current trick face-up for 2.25 seconds and highlight the winner on its board. |
| `WAITING_FOR_OTHER_BOARD` | A board has finished Trick 5; lock it while its players spectate the other active board. |
| `ROUND_OVER` | Trick 5 has resolved below the match target; the round winner deals next. |
| `MATCH_OVER` | A player or team has reached the target score. |

## Main transitions

```mermaid
stateDiagram-v2
    [*] --> WAITING_FOR_PLAYERS
    WAITING_FOR_PLAYERS --> SHUFFLING: 2-3 seats filled, or host starts full 4-player table
    ROUND_OVER --> SHUFFLING: Round winner deals and shuffles again
    SHUFFLING --> CUT_DECK: Shuffle ends
    CUT_DECK --> CUTTING_DECK: Cutter taps or lifts a top packet
    CUTTING_DECK --> REASSEMBLE_DECK: A packet was lifted
    CUTTING_DECK --> DEALING_CARDS: Cutter tapped without a cut
    REASSEMBLE_DECK --> REASSEMBLING_DECK: Dealer places remaining packet on top
    REASSEMBLING_DECK --> DEALING_CARDS: Reassembly animation ends
    DEALING_CARDS --> TRICK_PLAY: All packets dealt; hands are valid
    DEALING_CARDS --> SHUFFLING: Invalid hand; whole table redeals
    TRICK_PLAY --> TRICK_PLAY: Legal card; one board advances independently
    TRICK_PLAY --> TRICK_RESOLVING: Both players complete a board trick
    TRICK_RESOLVING --> TRICK_PLAY: Tricks 1-4; winner leads next on that board
    TRICK_RESOLVING --> WAITING_FOR_OTHER_BOARD: Board completes Trick 5
    WAITING_FOR_OTHER_BOARD --> ROUND_OVER: Both boards finish below target
    WAITING_FOR_OTHER_BOARD --> MATCH_OVER: Both boards finish and target is resolved
    TRICK_RESOLVING --> ROUND_OVER: Trick 5 below target
    TRICK_RESOLVING --> MATCH_OVER: Trick 5 reaches target
    MATCH_OVER --> SHUFFLING: Everyone still connected asks for a rematch
    MATCH_OVER --> [*]
```

For individual games, the dealer distributes 3 cards to each player clockwise, starting with the player immediately after the dealer, then repeats with 2. For Team 2v2, one shuffled deck deals Board 1's seats 0 and 1 (3 cards each, then 2 each), then Board 2's seats 2 and 3 (3 each, then 2 each). The server emits a room update for each packet so every client animates the same sequence; only the recipient sees card faces. If an invalid hand is found, clear all four hands and redeal both boards without advancing the round number. Each board's opening leader is the first player anticlockwise from the dealer at that board; later turns proceed anticlockwise, and each next turn unlocks after the previous card's 2-second flight. Subsequent tricks are led by the previous trick's winner. Completed trick cards remain available in public face-up table history until the round ends.

## Validation and resolution

The backend verifies room membership, active phase, turn ownership on the selected board, card ownership, and mandatory follow-suit before mutating a hand. Once both players on a board have played, it chooses the highest card of the led suit, records the plays and winner, and enters board-local `TRICK_RESOLVING`. That board keeps the cards visible for 2.25 seconds, covering the final card's 2-second flight and a brief result pause. Per-board resolution tokens make stale timers harmless. After the delay, the board advances and its completed cards remain in its public history. Tricks 1-4 score zero. Trick 5 awards 1/2/3 points for an 8-Ace/7/6. On each 1v1 board, a player who wins both Trick 4 and Trick 5 with a 6 or 7 earns the chain bonus.

Two- and three-player rooms score individually. A four-player room can be Individual (1 vs 3) or Team 2v2. In Team 2v2, seats 0 and 2 are Team A; seats 1 and 3 are Team B. Board 1 pairs seats 0 and 1; Board 2 pairs seats 2 and 3. After one board finishes, it waits and exposes the other board's public live play while keeping all remaining hands hidden. The barrier runs only after both boards report their Trick 5 result. It then aggregates both board awards into the shared team scores and resolves the target: higher score wins if both teams cross together, with an exact tie forcing sudden death.

## Deadlines and empty seats

`backend/src/game/timing.ts` holds every pause and limit, and [03 Game Rules](03-game-rules.md) describes the limits players notice. Each one ends in a transition above that the absent player could have made:

- `CUT_DECK`: the deck is tapped and stays uncut.
- `REASSEMBLE_DECK`: the remaining packet goes on top.
- `TRICK_PLAY`: the lowest legal card is played.
- `ROUND_OVER`: the round winner deals.

Quick Match tables have no limit on cutting, reassembling, or dealing, because nobody else is waiting. A seat whose player has left is marked `autopilot` in `room_state` and played by the AI until they return. If every person leaves, the table closes.

A rematch starts when every person who is still seated and connected has asked for it. Scores return to zero, seats and rules stay the same, and the winner of the last round deals.

## Public and private state

Each player receives their own hand only. The server sends every player's played cards, public score, seat, team assignment when applicable, current trick, chain-bonus details, and completed-trick history. During dealing, all clients see the same recipient and packet count while opponents' card identities stay hidden. During resolution all clients receive the same face-up cards and winner identity.
