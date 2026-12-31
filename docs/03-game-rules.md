# 03 Game Rules

## Match goal

Be the first player, or the first team in a four-player game, to reach the table's target score. The host chooses a positive whole-number target; 10 and 12 are common choices.

## Players and teams

- Play with 2, 3, or 4 players.
- Two- and three-player games are individual: every player competes for their own score.
- Four-player rooms can use Individual (1 vs 3) or Team 2v2 scoring. In Team 2v2, opposite seats 0 and 2 form one partnership; seats 1 and 3 form the other. Each team shares one score.
- In a four-player room, players can choose an open seat before the host starts the game. The host selects 1 vs 3 or 2 vs 2 before play begins. In 2 vs 2, players can also choose their partner until the host starts the game, even when every seat is taken.
- Partners do not use table talk or signals. Play is the only way to communicate.

## Tournaments

- A tournament is a 2v2 knockout for 4 to 16 players. Everybody joins with one code, and players choose their partners until the host starts it.
- It can start once the number of players is even, so that everyone has a partner.
- The first matches are drawn at random. A pair that loses a match is out, and winners play each other until one pair is left.
- With an odd number of teams, one team rests and goes straight to the next round. A team that has rested waits its turn before it rests again.
- Every match follows the normal 2v2 rules, with the target, aces, and timer the host chose for the tournament. There is no rematch.
- When a player leaves, the AI plays for them. They can come back with the tournament code.

## Deck and card order

Use a standard deck after removing every 2, 3, 4, and 5, and the Ace of Spades. The remaining 35 cards are ranked from high to low:

`A, K, Q, J, 10, 9, 8, 7, 6`

The Ace of Spades is absent. The local suit names are:

Every table defaults to this 35-card deck. Whoever sets the table up can choose two others: all four aces for a 36-card game, where the Ace of Spades is the highest spade, or no aces at all for a 32-card game, where the King is the highest card of every suit.

| Standard suit | Spa name |
|---|---|
| Spades | Spa |
| Hearts | Yet |
| Clubs | Krin |
| Diamonds | Kelo |

There are no trump cards. A card can win only if it matches the suit led for that trick.

## Shuffle, cut, and deal

1. The dealer shuffles and offers the deck to the next player clockwise.
2. That player either taps the deck to leave it uncut or lifts a packet from the top and puts it aside.
3. After a cut, the dealer places the remaining packet on top of the lifted packet.
4. Deal clockwise in two passes: first 3 cards to each player, then 2 to each. Each pass starts with the player immediately after the dealer—the cutter or player who tapped the deck.
5. The player immediately before the dealer in seat order (the next player anticlockwise) leads Trick 1.

The table shows the dealer shuffling for 10 seconds before the cut opens. A cut is animated so everyone sees the lifted packet separate; the dealer's reassembly is also shown. In individual games, deal packets are delivered clockwise: 3 cards to each player, followed by 2 cards to each. In Team 2v2, one shuffled deck is shared by both boards: seats 0 and 1 (Board 1) receive 3 cards each and then 2 each; seats 2 and 3 (Board 2) then receive 3 cards each and 2 each from the remaining deck. The 20 dealt cards are unique across the two tables; the other 15 remain unused. The deal uses the same felt table as trick play. Cards fly from the center deck to each seat in real time; only a player sees the faces of their own cards.

Each player receives 5 cards. The undealt cards stay out of play for that round.

## Invalid hands and redeal

Before Trick 1, the entire table redeals if any player has either:

- Five cards all in the same suit; or
- Five cards all ranked 10 or lower, with no Jack, Queen, King, or Ace.

The existing dealer shuffles again and offers the deck to the next player to cut. Repeat until every hand is valid. Redealing does not advance the round number.

## Trick play

Each round has five tricks. Individual games use one trick table with one card per player; Team 2v2 uses two independent 1v1 boards with two cards per trick on each board.

1. The player immediately before the dealer in seat order leads Trick 1 with any card.
2. Play proceeds anticlockwise. Players must follow the led suit if they have a card of that suit.
3. A player with no card in the led suit may play any card. An off-suit card cannot win, even if it is an Ace.
4. The highest card in the led suit wins. The winner leads the next trick.
5. Tricks 1–4 award no points. They determine who leads and which cards are spent.
6. The winner of Trick 4 leads Trick 5, the final trick of the round.

Each played card flies from its player's seat to the middle over 2 seconds. The next player's turn stays locked until that flight finishes. The final card remains face-up briefly after its flight so the whole table can see the trick result.

## Trick 5 scoring and the Trick 4-5 chain bonus

Tricks 1-4 normally award zero points. Trick 5 scores for its winner:

| Winning card | Points |
|---|---:|
| 8, 9, 10, Jack, Queen, King, or Ace | 1 |
| 7 (Dry 7) | 2 |
| 6 (Dry 6) | 3 |

The Trick 4-5 chain bonus adds Trick 4's card value to Trick 5 when the same player wins both tricks in Individual mode, or the same scoring side wins both in Team 2v2. Both winning cards must be a 6 or 7. In simultaneous 2v2, chain checks are local to each board: the same player on that board must win Tricks 4 and 5.

| Trick 4 winner card | Trick 5 winner card | Combo | Total points |
|---|---|---|---:|
| 7 | 7 | Double 7 | 4 |
| 7 | 6 | 7-to-6 | 5 |
| 6 | 7 | 6-to-7 | 5 |
| 6 | 6 | Double 6 | 6 |

The Trick 4 result itself remains at zero; its value is added to the Trick 5 award. The chain breaks if Trick 5 is won with an 8 through Ace, or if another player (Individual) or the other team (Team 2v2) wins either of the final two tricks. Earlier tricks do not qualify.

In a four-player Team 2v2 match, either partner can earn scoring points for their shared team on their own board. Partners must follow suit, so a teammate's higher card can beat their low scoring card in the same trick table.

Four-player Individual mode keeps a separate score for each player. Four-player Team 2v2 mode uses the shared team scores described above.

### Simultaneous dual-board 2v2

Team A is seats 0 and 2; Team B is seats 1 and 3. Board 1 pairs seats 0 and 1, and Board 2 pairs seats 2 and 3. Both boards play at once from the single shared deck, with independent turns, turn timers, trick histories, and 2.25-second trick reveals. Each board follows the regular 1v1 rules and scores its Trick 5 result (plus any board-local chain bonus) for the winning player's team.

If a board finishes first, its players wait and can watch the still-active board. Unplayed hands remain private. Once both boards finish Trick 5, both board awards are added to the shared team scores together. If one team reaches the target, it wins; if both reach it in the same round, the higher total wins, with an exact tie leading to a sudden-death round. The round summary shows both table results and the combined points. The next round begins only after the shared round result is ready.

## Next round and match end

The player selected as the round winner deals the next round. The next player clockwise cuts. In Team 2v2, team scores update only after both boards finish; a team wins when the target rule is resolved at that barrier. In a team game, the whole team wins together.

## Time limits and empty seats

These limits are proposed, not confirmed; see P-001 to P-004 in [11 Decisions](11-decisions.md). They never change what a legal play is worth.

- The host picks a 12-second or 15-second turn timer, or none. When it runs out, the server plays the player's lowest legal card.
- With no turn timer, only a disconnected player's turn is limited: it is played after 20 seconds.
- At a private table, a cut or a reassembly is done for the player after 20 seconds, and the next round is dealt 30 seconds after the last one ended.
- A table with nobody connected waits. The first person back gets a full countdown.
- A player who leaves a match in progress counts as having lost it. The AI plays the seat, and the player can take it back with the room code while the match lasts.

## Table transparency

During a trick, each card appears near the seat of the player who played it, with that player's name. A completed trick stays centered for 2.25 seconds: the winning card glows gold and the other cards dim. Then the cards settle into a compact face-up pile on the table. Every played card remains visible on the table until the round ends. The public played-card history lists each completed trick, every player's card, and the trick winner.
