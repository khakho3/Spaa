# 11 Decisions

## Confirmed game rules

| ID | Decision | Current rule |
|---|---|---|
| D-001 | Player counts | Support 2, 3, or 4 players; Quick Match is one human against AI. |
| D-002 | Four-player format | Select 1 vs 3 or Team 2v2 before play. In 2v2, seats 0/2 and 1/3 are partners; seats 0/1 play Board 1 and seats 2/3 play Board 2 simultaneously from one shared deck. |
| D-003 | Suit names | Spades = Spa, Hearts = Yet, Clubs = Krin, Diamonds = Kelo. |
| D-004 | Deck | 35 cards; remove all 2–5 and the Ace of Spades. |
| D-005 | Deal | Deal 3 cards per player, then 2 per player. |
| D-006 | Invalid hand | Any all-one-suit hand or hand with no rank above 10 causes a whole-table redeal. |
| D-007 | Round | Tricks 1-4 score zero. Trick 5 scores 1/2/3 for an 8-Ace/7/6. Matching 6/7 wins by the same player or team on Trick 4 and Trick 5 add a 2/3 point chain bonus. |
| D-008 | Play direction | First lead is the player immediately before the dealer in seat order; play continues anticlockwise. The trick winner leads the next trick. |
| D-009 | Next dealer | Individual games: Trick 5 winner deals next. Team 2v2: the selected round-winning player deals after both boards finish. |
| D-010 | Target score | Host chooses any positive whole number; 10 and 12 are common choices. |
| D-011 | Card flight and reveal | Each card flies to the middle for 2 seconds; the next turn unlocks after the flight. A completed trick remains face-up for 2.25 seconds, with the winner glowing gold and other cards dimmed. |
| D-012 | Played history | Public history records each player's card and the winner for completed tricks in the current round. |
| D-013 | Partner coordination | No table talk or signals; communicate only through legal card plays. |
| D-014 | Chain bonuses | Confirmed: same player (Individual) or team (2v2) must win Tricks 4 and 5, and both winning cards must be a 6 or 7. Trick 4's card value is added to the Trick 5 score. |
| D-015 | Game server storage | Active rooms currently live in server memory and are lost when the process restarts. |
| D-016 | Team 2v2 synchronization | A board that finishes first waits while its players spectate the other board; shared scores update only after both boards finish. |
| D-017 | Team 2v2 deal | Both boards draw their five-card hands from the same shuffled deck; Board 1 is dealt before Board 2. |

## Remaining technical work

| ID | Decision | Status |
|---|---|---|
| T-001 | Durable active matches and reconnection recovery | Open before production release. |
| T-002 | Hosting provider, monitoring, and release process | Initial Socket.IO server deployed to AWS EC2 Free plan at `my-spa-game.duckdns.org`; monitoring and release automation remain open. |
| T-003 | Matchmaking queue behavior | Open. |
| T-004 | iOS delivery and release approach | Open. |
| T-005 | Optional turn timeout and automatic play policy | Open; not part of the supplied rules. |
| T-006 | iOS Safari deployment | The Next.js Safari client is deployed to Netlify at `ghanaian-spa-card-game.netlify.app` and configured to use the HTTPS game server. |
