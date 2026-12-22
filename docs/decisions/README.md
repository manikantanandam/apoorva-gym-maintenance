# Decisions log

One file per topic. Update a topic's file in place instead of creating a new one.

| Topic | Decision |
|---|---|
| [Scope and stack](scope-and-stack.md) | Standalone app, own Firebase project, reuse Mani libraries, Auth plus Firestore sync from v1 |
| [Sync](sync.md) | SQLite is the source of truth; storage-level push, delta pull by server timestamp, newest copy wins |
| [Members, plans and billing](members-plans-billing.md) | Edit member never changes prices; one cycle dropdown for plan start and billing start; discounts for exceptions |
| [Observability and sign-in](observability-and-auth.md) | Google sign-in; Crashlytics non-fatals; PII-free analytics, production only |
