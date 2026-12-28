# Ghanaian Spa Multiplayer Game Documentation

This documentation set describes the proposed product, game rules, and technical design for a cross-platform digital version of Ghanaian Spa (also known as Spar). The project targets Android and iOS users who play together through a shared real-time backend.

The documents are numbered in the recommended reading order. Product and game-rule proposals remain subject to confirmation; consult **11 Decisions** before treating an unresolved item as final.

## Documentation index

| No. | Document | Description |
|---:|---|---|
| 00 | [README](00-README.md) | Project introduction and documentation guide |
| 01 | [Product Overview](01-product-overview.md) | Vision, objectives, scope, platforms, and users |
| 02 | [Requirements](02-requirements.md) | Functional and non-functional requirements |
| 03 | [Game Rules](03-game-rules.md) | Deck, dealing, tricks, scoring, and winning |
| 04 | [System Architecture](04-system-architecture.md) | Overall architecture and components |
| 05 | [Backend Design](05-backend-design.md) | Services, data models, API, authentication, and real-time communication |
| 06 | [Game State Machine](06-game-state-machine.md) | Game phases, transitions, and action validation |
| 07 | [Security](07-security.md) | Fair play, hidden cards, authentication, and reconnection |
| 08 | [UI/UX Design](08-ui-ux-design.md) | Android and iOS user experience requirements |
| 09 | [Testing](09-testing.md) | Test cases and acceptance criteria |
| 10 | [Deployment](10-deployment.md) | Environments, builds, hosting, and release readiness |
| 11 | [Decisions](11-decisions.md) | Unresolved rules and technical decisions |

## Status and conventions

- **Confirmed** means the project owner has approved the item.
- **Proposed** means the item is a current design recommendation awaiting approval.
- **Open** means the documentation does not define a final answer.
- Requirements use stable IDs (for example, `FR-001`) so they can be referenced in design and test discussions.

Unless specifically confirmed, game-rule values in this documentation are proposals from the current project material. The server is the intended authority for game state and rule enforcement.

## Recommended reading order

Read 01 and 02 for product intent and scope, then 03 for the rules that the software must implement. Documents 04 through 08 describe system design and user experience. Document 09 maps requirements to verification, document 10 covers release concerns, and document 11 collects decisions that block final implementation.

## Project summary

The clients are a Flutter Android application and a responsive Next.js web application for iPhone Safari. Both use the same Supabase Auth project and Socket.IO backend. Team 2v2 runs two simultaneous 1v1 boards from one shared deck, with private hands, independent timers, and a shared scoring barrier. The Safari client source is in `../ios_web`.
