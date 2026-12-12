# Scope and stack

## Decision

- A standalone app, not built on the `Apoorva*` packages. Copy the patterns and reuse `ManiSwiftUIComponents` and `ManiLogger` from git.
- Its own new Firebase project.
- Auth and Firestore sync from v1 (Option B). Staff use their own phones and accounts, so data must be shared.
- Email and password login for now. Phone OTP waits for the Blaze plan.
- No PIN switching: staff log out and log in.
- Organization and user management mirror Apoorva (`users`, `organizations/{orgId}`, email invites).
- Staff roles with owner-configured permissions, and personal training, are in scope.

## Why

- Apoorva's org, tenant and storage code is tied to its own models.
- Staff on separate phones can't share data with a local-only database.
- The goal is recognition through a small pilot, so keep the scope simple.

## Open

- Per-staff permission overrides
- In-app data export
