# 10 Deployment

## 1. Purpose

This document outlines the development, hosting, build, and release approach. The Safari frontend is on Vercel, and the Socket.IO backend runs on AWS EC2.

## 2. Environments

Maintain separate development, staging, and production environments. Each environment should use its own credentials, service configuration, approved web origins, and data. Staging should mirror production behavior closely enough to validate WebSocket connections, reconnection, and deployment procedures.

## 3. Hosting

The game backend runs on an EC2 instance because Socket.IO needs a persistent WebSocket-capable process. It is deployed on Amazon Linux 2023 at `https://my-spa-game.duckdns.org`, behind Nginx and a Let's Encrypt certificate. The EC2 deployment walkthrough is in [`../backend/deploy/ec2/README.md`](../backend/deploy/ec2/README.md). AWS Free plan access and credits have a time limit; monitor the account plan and usage. The `ios_web` Next.js client is hosted on Vercel at `https://ghanaian-spa-card-game.vercel.app` and its production bundle is configured to use this game-server URL; [its README](../ios_web/README.md) explains how to publish it. The Android client uses the same endpoint by default; local emulator development can override `GAME_SERVER_URL`.

The Flutter Android application may be distributed through Google Play or another approved Android channel. The proposed iPhone client is a website hosted for Safari access; native iOS distribution would require a revised scope.

## 3.1 Updating the game

The backend and the clients can be updated in any order: new clients work with the previous server, and the previous clients work with the new one. Until the server is updated, the new clients show no records or leaderboard, have no tournaments or friends, cannot choose a 2v2 partner, and get the 35-card deck when they ask for a game without aces. Restarting the server ends the matches and tournaments being played, so pick a quiet moment. The steps are in [`../backend/deploy/ec2/README.md`](../backend/deploy/ec2/README.md).

Vercel's free Hobby plan is for personal, non-commercial use, so earning money with the game needs a paid plan.

The earlier Netlify address still serves the web client. Publishing there costs credits: the Free plan gives 300 per billing period and each production deploy takes 15, so 20 deploys use them all. After that Netlify refuses new deploys until the next period, and its documentation says the site itself is paused. Check **Usage & billing** in Netlify before publishing, and collect small changes into one deploy. Deploy previews and rolling back to an earlier deploy are free.

## 4. Production readiness

Before production release:

- Configure secrets and environment variables through managed secret storage.
- Enable HTTPS and secure WebSocket transport.
- Restrict CORS to approved origins.
- Back up the player records and friends lists (`players.json` and `friends.json` in `/var/lib/ghanaian-spa` on EC2) and agree on a match-recovery plan.
- Enable socket authentication and authorization.
- Configure structured logs, monitoring, and alerts.
- Test concurrent rooms and reconnect behavior.
- Configure database backups and exercise restoration.
- Document incident response and rollback procedures.

## 5. Build and release flow

1. Implement and review changes in development.
2. Run automated rules, API, security, and client checks.
3. Deploy the backend and web client to staging.
4. Verify cross-platform gameplay, reconnects, and operational monitoring.
5. Approve a release candidate and deploy to production.
6. Publish the Android build through the selected distribution channel.
7. Monitor service health and be prepared to roll back backend or web releases.

The specific CI/CD platform, release approval roles, versioning policy, and store submission process remain to be defined.

## 6. Operational considerations

Socket.IO requires persistent connections. Hosting and scaling must support WebSocket traffic and preserve room coordination when more than one backend instance is used. A process-local room store alone is not sufficient for production recovery or horizontal scaling.

## 7. Deployment decisions

Durable match storage, monitoring, service-level targets, backups, and release ownership remain open. Track these in [11 Decisions](11-decisions.md).
