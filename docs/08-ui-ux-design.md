# 08 UI/UX Design

## 1. Purpose

This document defines the proposed user experience across Android and iPhone. The screen layouts are not yet visual designs; this is a functional baseline for interaction design and implementation.

## 2. Platform experiences

| Platform | Proposed implementation | Key considerations |
|---|---|---|
| Android | Flutter application | Mobile touch targets, connection feedback, Android lifecycle, secure local credential storage. |
| iPhone | Responsive React or Next.js web application in Safari | Safe areas, viewport behavior, touch interactions, browser lifecycle, persistent reconnect information. |

The iPhone experience is currently a web application. Native iOS app development is not part of the proposed scope.

## 2.1 Visual direction

Use a polished, tactile card-table style: deep forest green, warm cream surfaces, restrained gold accents, crisp card faces, and a clear visual hierarchy. The home screen should lead with a strong invitation to play; secondary room actions should stay easy to scan. Gameplay should prioritize readable cards, player seats, scores, and turn status over decorative effects.

This direction takes broad inspiration from Dribbble card-game concepts that emphasize legible play, mobile-friendly interactions, and elegant card visuals. It is an original Spa design and does not reproduce a specific Dribbble shot: [Card Game UI/UX by Majidur Rahman](https://dribbble.com/shots/26184620-Card-Game-UI-UX-Intuitive-Gameplay-Engaging-Interactions), [Card Game App Concept by Kothiya Monika](https://dribbble.com/shots/26416169-Card-Game-App-Concept).

The brand mark uses a small fan of playing cards. The supplied card photographs appear in the welcome, account-entry, and onboarding panels; crops keep the cards prominent while leaving controls and copy on separate surfaces.

The welcome screen follows the supplied video’s composition: a soft lilac-to-peach background, centered focal artwork, short greeting and supporting line, then one dark pill-shaped Continue button. The user’s fan of playing cards replaces the video’s glowing orb.

## 2.2 Light and dark mode

Both clients have a light and a dark mode. They follow the device's setting until the player chooses for themselves: with the sun or moon button on the home screen, or on the profile screen. The choice is remembered on the device.

- **Dark** is the deep green and gold of the original design. The welcome and sign-in screens are near black.
- **Light** has cream surfaces, dark green text, and a deeper gold for text and lines, because bright gold cannot be read on cream.
- **The same in both:** the wooden table and everything on it, the playing cards, the particles, and gold buttons with green text.

The colours that differ are in `SpaPalette` in `android_app/lib/theme/spa_theme.dart`, and screens read them with `context.spa`. A test checks that text has a contrast of at least 4.5 to 1 on every surface in both modes. New screens should use the palette, not fixed colours.

The web client has the same colours as CSS variables in `ios_web/src/app/globals.css`. A short script in the page's head sets the mode before anything is drawn, so the page never flashes in the wrong colours.

## 3. Core user journeys

### 3.1 First launch and account entry

1. A new player sees a welcome screen and starts onboarding.
2. The player moves through three short slides about the game, private rooms, and cross-platform play. Completion is remembered on the device.
3. The player chooses Log in, Create an account, or Continue as guest.
4. Login and sign-up forms validate input locally. They must not imply authentication until an identity service is connected.
5. On Android, a guest goes to the home screen and can play the AI on the phone. Playing with people needs an account.

### 3.2 Private game

1. Player opens the game.
2. Player creates a room and selects the player count and available rule options.
3. The server returns a room code and invitation link.
4. Friends join and appear in the lobby.
5. In Team 2v2, each row of the lobby is one team. Tapping a player on the other team makes them your partner.
6. When the room is ready, the host starts the match.

### 3.2.1 Tournament

1. The host picks 2v2 Tournament when creating a table and shares the code. Friends enter it where they would enter a room code.
2. In the lobby each row is one team. Tapping a player makes them your partner. The host can start once everyone has one, and the screen says what is missing.
3. Each player's table opens by itself. After a match the player returns to the tournament, which shows every round and score.
4. The next table opens by itself after a countdown. Players who are out can follow the rest.

### 3.2.2 Friends

The button on the home screen opens the friends list and shows a badge when requests are waiting. It has the player's own code, a box for someone else's, requests both ways, and who is online. Lobbies, tournaments, and match results also offer to add the people in them.

### 3.3 Join by invitation

1. Player enters a room code or opens an invitation link.
2. The client requests to join the room.
3. The server confirms eligibility and room capacity.
4. The client shows the lobby or current match state.

### 3.4 Public match

1. Player selects Quick Match and a player count.
2. The client displays queue status and a cancel option.
3. The server creates a match when enough players are available.
4. The clients show assigned seats and the game state.

The queue waiting and cancellation behavior requires product definition.

## 4. Gameplay information hierarchy

During a match, the interface should make these items easy to identify:

- Current phase and trick number.
- Active player and turn status.
- Cards in the local player's hand.
- Cards already played in the current trick.
- Opponents' names, seat order, and remaining card counts.
- The dealing animation and trick play use the same felt table and seat positions: the viewing player sits South, with other players placed North, East, and West as the player count allows. Cards fly from the center deck to those seats, and only the local hand is face-up.
- Current scores and target score.
- Connection or reconnection status.
- Server feedback when an action is rejected.

The client must not display opponents' hidden cards. The server's player-specific state is authoritative.

## 5. Interaction and feedback

- Make legal card selection clear and touch-friendly.
- Prevent accidental duplicate taps where practical, while relying on server-side idempotency for correctness.
- Clearly indicate when an action is pending, accepted, or rejected.
- Show a useful connection state and reconnect progress.
- Keep completed tricks visible for 2.25 seconds before clearing or advancing.
- Say what the current trick is worth, because only the last one scores.
- When a card is refused, say which suit has to be played.
- Avoid client-only outcomes that may disagree with the server.

## 5.1 Motion, particles, and sound

Both clients use the same choreography, so a table looks alike on every phone.

- **Shuffle.** Ten seconds of five moves: riffle, overhand, table wash, ribbon, and square up. It follows the server's clock, so everybody sees the same card in the same place. Tapping the deck makes it jump.
- **Motion blur.** Shuffled, dealt, and thrown cards leave a short trail of fading copies of themselves, longest where they move fastest.
- **Particles.** Dust where a card lands, sparks from a riffle, embers while the scoring trick is played, stars for a won trick, a burst for a dry 6 or 7, and confetti in Ghana's colours for a won match.
- **Sound.** Eleven short sounds, all made from the recipes in `ios_web/src/effects/sound.ts`. The browser plays the recipes live; the Android app ships them as small WAV files. A speaker button in every match switches them off, and the choice is remembered. On Android it also switches off vibration.
- **Reduced motion.** When a phone asks for less movement, cards move without flight, blur, shaking, or particles. Nothing a player needs to know is shown by motion alone.

The shuffle is written twice, in TypeScript and in Dart. A test in each client compares its poses with one shared file, so they cannot drift apart.

## 6. Accessibility and responsiveness

Use readable text, sufficient color contrast, scalable layouts, and touch targets appropriate to phone screens. Do not communicate turn ownership or card legality through color alone. The layout should remain usable in portrait mode and account for iPhone safe-area insets and Safari viewport changes.

Phones replace the characters ♠ ♥ ♣ ♦ with colour emoji, which turns spades and clubs grey and hard to read on the dark table. The Android app therefore draws the suits as shapes (`SuitSign` and `SuitText`), and the web client asks for the plain characters.

## 7. UI decisions still required

Visual identity, card artwork, typography, animations, sound and haptics, error copy, and exact lobby/game screen layouts are built and await design approval. Localization is open. The rules that affect UI presentation are tracked in [11 Decisions](11-decisions.md).
