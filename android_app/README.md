# Spa Android App

Flutter client for the Ghanaian Spa multiplayer card game.

## Current milestone

The app shell and first mobile screens are in place:

- First-launch welcome screen and three-page onboarding, remembered between launches.
- Separate login and sign-up forms, connected to Supabase Auth when project configuration is supplied.
- Email verification deep links and persistent signed-in sessions.
- Explicit guest preview path into the home screen.
- Home screen with private-room, room-code, and Quick Match entry points.
- Private-room setup form for player count and target score.
- Room-code entry with five-character input formatting and validation.
- Shared visual theme using forest green, cream, and gold.
- A playing-card fan logo and supplied card photos in the welcome, account-entry, and onboarding screens.

Private rooms, Quick Match, and gameplay use the authenticated Socket.IO server in `../backend` by default. Room-code lookup shows the live table format and connected seats before joining. For offline layout previews, explicitly run with `--dart-define=SPAA_LOCAL_TABLE_PREVIEW=true`. Account authentication uses Supabase Auth. This workspace's Android config and backend environment both point to the same Supabase project, and the live Auth endpoint has been verified. The profile migration exists locally, but the remote project currently does not have `public.profiles` yet.

## Connect authentication and the database

1. In the Supabase Dashboard for the connected project, open **SQL Editor**, paste `../supabase/migrations/202612120001_profiles.sql`, and run it. This creates the protected profile table and signup trigger.
2. Confirm email signups and email confirmation are enabled. Add `com.ghanaian.spa.app://login-callback/` to the Auth redirect URL allowlist.
3. The current project URL and **publishable key** are configured in `supabase.local.json` and `../backend/.env`. For a different project, update both places to the same URL and publishable key. Never put a secret or service-role key in the mobile app.
4. Start the backend from `../backend`, then run the app with:

```powershell
flutter run --dart-define-from-file=supabase.local.json --dart-define=GAME_SERVER_URL=http://10.0.2.2:3000
```

The app's default game-server URL is `https://my-spa-game.duckdns.org`. The command above overrides it for an Android emulator using a backend running on the development computer. For a physical phone connecting to a local backend, use the computer's LAN IP; for the hosted server, omit the override or set it to the HTTPS URL.

### Google sign-in

The login and sign-up screens include **Continue with Google**. To enable it, create a Google OAuth client with application type **Web application**. In Google Auth Platform, add the Supabase Auth callback shown in the Supabase Google provider setup as an authorized redirect URI. Then enable **Authentication → Sign In / Providers → Google** in Supabase and enter the Google client ID and client secret there. Keep the Google client secret in Supabase; it must not go into the Flutter app.

Also allow `com.ghanaian.spa.app://login-callback/` in Supabase Auth's redirect URLs. The Android app already registers this deep link. Email/password signup sends a verification link to the address entered; opening it verifies the address and returns to Spa.

Supabase stores and verifies email/password credentials. The app stores only the player name in `public.profiles`; row-level security limits profile reads and updates to the signed-in owner. Login sessions are persisted in Android encrypted storage. For production email delivery, configure a custom SMTP provider in Supabase.

## Run locally

From this directory, with Flutter and an Android device or emulator installed:

```powershell
flutter pub get
flutter run
```

## Source layout

```text
lib/
  main.dart
  screens/
    home_screen.dart
    create_room_screen.dart
    join_room_screen.dart
    entry_flow_screen.dart
    auth_screens.dart
  services/
    spa_auth_service.dart
  widgets/
    spa_card_logo.dart
  assets/
    images/
      welcome_card_fan.jpeg
      classic_face_cards.jpeg
      spade_face_card_fan.jpeg
      ace_and_card_backs.jpeg
  theme/
    spa_theme.dart
```

## Project documentation

The product, game rules, architecture, backend, and release documentation is in the parent [`docs`](../docs/00-README.md) directory.
