# Architecture (high level)

Same approach as the Apoorva app (`../apoorva-skip-2`), but a standalone codebase. It does not depend on any `Apoorva*` package, because those are tied to Apoorva's models.

## Stack

- Swift and SwiftUI, built for iOS and Android with Skip
- Local SQLite via `skip-sql`, the source of truth
- Firebase: Auth, Firestore (sync), Remote Config (feature flags), Analytics, Crashlytics
- Remote libraries from git, pinned by version: `ManiSwiftUIComponents` (UI) and `ManiLogger` (logging)

## Layers (planned SwiftPM packages)

```mermaid
flowchart TD
  App[App shell] --> Core[GymAppCore: composition root]
  Core --> Modules[GymModules: views and view models]
  Modules --> Repo[GymRepository: offline-first coordination]
  Repo --> Storage[GymStorage: SQLite DAOs]
  Repo --> Services[GymServices: Firebase Auth, Firestore, analytics]
  Storage --> Models[GymModels]
  Services --> Models
  Modules --> Flags[GymFeatureFlags]
```

- A composition root wires the dependencies, with no singletons.
- DAOs and services sit behind protocols, so the repository layer can be tested.

## Sync

- Reads and writes hit SQLite first, so the app works offline.
- A background job pushes local changes to Firestore and pulls changes by `updatedAt`.
- Conflicts are last-write-wins. Payments are append-only, and dues are derived, so neither conflicts.

Details: [Firestore layout and rules](08-firestore-and-rules.md). Entities: [Data model](07-data-model.md).

## UI

Screens use `ManiSwiftUIComponents`: `ManiAppBar`, `ManiBottomTabs`, `ManiListRow`, `ManiAvatar`, `ManiStatusBadge`, `ManiKPITile`, `ManiHeroAmount`, `ManiCharts` and others. The library has no date picker, so the app needs its own.
