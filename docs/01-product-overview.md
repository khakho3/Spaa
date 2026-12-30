# 01 Product Overview

## 1. Purpose

This document defines the product direction and initial scope for a digital multiplayer version of Ghanaian Spa. It gives product stakeholders and implementers a shared description of the intended users, platforms, and first-release capabilities.

## 2. Product vision

Make Spa accessible as a convenient, real-time multiplayer game that lets friends and public players participate together across Android and iPhone.

## 3. Objectives

- Digitize the traditional card game while preserving its agreed rules.
- Support cross-platform multiplayer matches.
- Let players create private rooms and invite friends.
- Provide public matchmaking for players seeking a match.
- Keep game state synchronized across all connected devices.
- Enforce rules consistently and fairly on the server.
- Allow players to reconnect after temporary network or application interruptions.

## 4. Target users

| User | Need |
|---|---|
| Friend group | Create a private game and invite known players. |
| Public-match player | Find a match without coordinating invitations. |
| Returning player | Resume a seat after a temporary disconnect. |
| Game operator | Monitor service health and resolve operational issues. |

These are initial user categories; account, identity, moderation, and support workflows remain to be defined.

## 5. Platforms and product components

| Platform | Proposed experience |
|---|---|
| Android | Dedicated Flutter application. |
| iPhone | Responsive React or Next.js web application in Safari; Add to Home Screen may be supported. |
| Shared services | Backend services for rooms, game rules, matchmaking, persistence, and real-time updates. |

## 6. Initial scope

The proposed first release includes player entry, private-room creation and joining, Quick Match against a server-controlled AI, two-player dealing, trick play, score tracking, match completion, real-time synchronization, and reconnection. Public matchmaking and three- and four-player formats remain future scope.

Tournaments, voice chat, spectator mode, and expanded social systems are future possibilities rather than first-release commitments. Player records, ranks, and a leaderboard are built and proposed for the first release; see [11 Decisions](11-decisions.md).

## 7. Product principles

- The game should be usable on touch screens of different sizes.
- Players on supported platforms should be able to join the same room.
- The server should resolve official outcomes consistently.
- Private card information must remain private.
- The interface should communicate whose turn it is and whether a player is connected.

## 8. Dependencies and constraints

The exact Spa rules, especially for four players and the relationship between hand size and trick count, must be confirmed before implementation is considered complete. Backend persistence, authentication, hosting, and room recovery also need design decisions. See [11 Decisions](11-decisions.md).
