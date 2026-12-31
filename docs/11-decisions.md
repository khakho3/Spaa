# 11 Decisions

## Confirmed game rules

| ID | Decision | Current rule |
|---|---|---|
| D-001 | Player counts | Support 2, 3, or 4 players; Quick Match is one human against AI. |
| D-002 | Four-player format | Select 1 vs 3 or Team 2v2 before play. In 2v2, seats 0/2 and 1/3 are partners; seats 0/1 play Board 1 and seats 2/3 play Board 2 simultaneously from one shared deck. |
| D-003 | Suit names | Spades = Spa, Hearts = Yet, Clubs = Krin, Diamonds = Kelo. |
| D-004 | Deck | 35 cards; remove all 2–5 and the Ace of Spades. A table can instead use all four aces (36 cards) or no aces (32 cards). |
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
| D-015 | Game server storage | Active rooms currently live in server memory and are lost when the process restarts. Player records are saved to a file. |
| D-016 | Team 2v2 synchronization | A board that finishes first waits while its players spectate the other board; shared scores update only after both boards finish. |
| D-017 | Team 2v2 deal | Both boards draw their five-card hands from the same shuffled deck; Board 1 is dealt before Board 2. |

## Proposed behaviour, already built

The project owner has not confirmed these yet. They are built and tested, and each can be changed in one place.

| ID | Proposal | Current behaviour | Where to change it |
|---|---|---|---|
| P-001 | Late turns | With a 12- or 15-second timer, the lowest legal card is played when it runs out. With no timer, only a disconnected player's turn is played, after 20 seconds. | `backend/src/game/timing.ts` |
| P-002 | Waiting for a private table | The cut and the reassembly are done after 20 seconds, and the next round is dealt after 30. | `backend/src/game/timing.ts` |
| P-003 | Leaving a match | The AI takes the seat, the match counts as a loss without XP, and the player may come back with the room code. | `backend/src/rooms/room_store.ts` |
| P-004 | Rematch | The same table plays again when everyone still connected asks for it. | `backend/src/rooms/room_store.ts` |
| P-005 | XP and ranks | Beating people earns the most; the AI levels pay 60, 40, and 20 percent. | `backend/src/stats/progression.ts` |
| P-006 | Achievements | Twelve, from the first win to 25 finished matches. | `backend/src/stats/progression.ts` |
| P-007 | Leaderboard | Most XP this week (from Monday 00:00 UTC) and overall. Player names are visible to every signed-in player. | `backend/src/stats/stats_store.ts` |
| P-008 | AI levels | Casual plays loosely, Street Pro saves its 6s and 7s, and Dry 6 Master also counts every card it has seen. No level sees hidden cards. | `backend/src/game/ai.ts` and `android_app/lib/game/ai.dart` |
| P-009 | Guests | On Android, guests can play the AI without an account or a connection, and without XP. | `android_app/lib/services/local_ai_game_service.dart` |
| P-010 | Shuffle | Ten seconds of riffle, overhand, table wash, ribbon, and square up, the same on every phone. | `shuffle_motion` in both clients |
| P-011 | Choosing a partner | In a Team 2v2 lobby, any player can pick any other as their partner, without being asked to confirm. The latest choice counts until the host starts. | `choosePartner` in `backend/src/rooms/room_store.ts` |
| P-012 | Tournaments | A 2v2 knockout for 4 to 16 players in pairs, joined with one code. The first round is drawn at random. With an odd number of teams, one team rests a round. Matches use the host's settings and count for XP like any other. There are 12 seconds between rounds. | `backend/src/tournaments/tournament_store.ts`; the break is in `backend/src/game/timing.ts` |
| P-013 | Friends | A player asks with a friend code, or by tapping someone they are playing with, and the other person has to accept. Friends see each other's name and whether they are online. A declined request is not announced and cannot be sent again. At most 200 friends. | `backend/src/friends/friend_store.ts` |

## Remaining technical work

| ID | Decision | Status |
|---|---|---|
| T-001 | Durable active matches and reconnection recovery | Open before production release. |
| T-002 | Hosting provider, monitoring, and release process | Initial Socket.IO server deployed to AWS EC2 Free plan at `my-spa-game.duckdns.org`; monitoring and release automation remain open. |
| T-003 | Matchmaking queue behavior | Open. |
| T-004 | iOS delivery and release approach | Open. |
| T-005 | Optional turn timeout and automatic play policy | Built; see P-001 and P-002. |
| T-006 | iOS Safari deployment | The Next.js Safari client is deployed to Vercel at `ghanaian-spa-card-game.vercel.app` and configured to use the HTTPS game server. It replaces the Netlify address, `ghanaian-spa-card-game.netlify.app`, which still works. |
