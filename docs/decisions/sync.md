# Sync (decided 2026-12-22)

## Decision

- Local SQLite is the source of truth. Screens read local data only, which keeps Firestore read cost down.
- Every local write is pushed to `gyms/{gymId}/{collection}/{id}` from the storage layer (`onSave` hook), so no write path can skip it. The push stamps `serverUpdatedAt` with the server's time.
- Pulls read only what changed: documents with `serverUpdatedAt` after a stored cursor, minus a 10-minute overlap. Cursors live in the `SyncState` table, one per gym and collection.
- Conflicts: the copy with the newer `updatedAt` wins. Remote changes are written locally without pushing back, so nothing echoes.
- Deletes are soft (`deletedAt`); a deleted payment stays in Firestore with `deletedAt` set, never removed (rules deny hard deletes).
- **Deletes go to Firestore first, then the local copy.** The storage waits for the server's answer, with no timeout yet. Accepted: the local row is marked deleted and no second push is made. Refused (rules, signed out): nothing changes locally and the user sees an error. While offline the delete waits for the connection, so the timeout and offline behaviour are still to be decided. Applies to members, plans, payments, discounts and bill adjustments. Other writes stay local first.
- The first full read also uploads records that exist only on this device.
- Collections: members, plans, planHistory, payments, discounts, adjustments.
- Triggers: when the gym loads, on returning to the foreground, and from the Profile "Sync" row. Failures show on that row and go to Crashlytics as non-fatals.
- Rules allow those six collections for users assigned to the gym. Deletes are denied. Deployed to debug and production.

## Why

- Same pattern as Apoorva (`OrgCollectionRepository`, `SyncEngine`), so it is proven and cheap on reads.
- A storage-level hook gives data integrity without relying on each repository remembering to push.

## Open

- Realtime listeners or pull-to-refresh (today: launch, foreground and manual).
- Per-role rules (payments: only `deletedAt` may change after create).
- Whether to clear local data when a different account signs in on the same device.
- Whether the `serverUpdatedAt` query needs a Firestore index.
