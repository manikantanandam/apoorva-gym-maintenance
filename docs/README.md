# Gym Maintenance: planning docs

Offline-first gym management app (Swift and SwiftUI, Skip for iOS and Android). Local SQLite is the source of truth and it syncs to Firebase Firestore. It's a sibling of the Apoorva app, with its own codebase and Firebase project.

| # | Doc | Covers |
|---|-----|--------|
| 01 | [Product vision and features](01-product-vision-and-features.md) | Problem, personas, modules |
| 02 | [Requirements](02-requirements.md) | Functional and non-functional |
| 03 | [Architecture](03-architecture-hld.md) | Layers, stack, sync |
| 04 | [Feature flags and analytics](04-feature-flags-and-analytics.md) | Remote Config, events, crash reporting |
| 05 | [Security and roles](05-security-and-roles.md) | Auth, roles, enforcement |
| 06 | [Roadmap and risks](06-roadmap-and-risks.md) | Milestones, risks, open questions |
| 07 | [Data model](07-data-model.md) | Entities, derived values |
| 08 | [Firestore layout and rules](08-firestore-and-rules.md) | Collections, onboarding, rules plan, sync |
| 09 | [Requirements tracker](09-requirements-tracker.md) | What is done, unverified or open. New work is added here first |

**Decisions log:** one file per topic in [`decisions/`](decisions/README.md). Check it before re-exploring a topic.

Diagrams are Mermaid and render in GitHub and most Markdown previews.
