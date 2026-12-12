# Firestore layout, sync and security rules (draft)

Entities and fields are in `docs/07-data-model.md`. Organization and user management deliberately mirror Apoorva (`../apoorva-skip-2/docs/12-firestore-data-model.md`), but with gym-specific code and a separate Firebase project.

## Auth

- Email and password via Firebase Auth, with email verification.
- Phone OTP is deferred, because it needs the paid Blaze plan.
- No Cloud Functions. All logic is client code plus security rules.

## Collection layout (same shape as Apoorva)

```
users/{uid}                          -> AppUser: name, email, role, assignedOrgs[], assignedOrgIds[], selectedOrganization, orgMembership
organizations/{orgId}                -> Organization (the gym)
invites/{orgId}_{email}              -> MemberInvite (top-level; the invitee doesn't know the org yet)
organizations/{orgId}/roles/{roleId}
organizations/{orgId}/members/{id}        gym members (customers)
organizations/{orgId}/plans/{id}
organizations/{orgId}/memberships/{id}
organizations/{orgId}/payments/{id}
organizations/{orgId}/machines/{id}
organizations/{orgId}/serviceLogs/{id}
organizations/{orgId}/trainingPackages/{id}
organizations/{orgId}/trainingEnrollments/{id}
organizations/{orgId}/trainingSessions/{id}
organizations/{orgId}/reminders/{id}
organizations/{orgId}/settings/org
```

- Tenancy is by path. Documents under `organizations/{orgId}` don't repeat an `orgId` field, as in Apoorva.
- Staff are not a subcollection. As in Apoorva, they are `users` whose `assignedOrgIds` contains the org, and their per-org role is in `orgMembership`.
- To avoid confusion, call gym customers `members` in Firestore and call staff "staff" in the UI and code. Apoorva's own docs warn about the same name clash.
- The selected org is `users/{uid}.selectedOrganization.orgId`, and `assignedOrgs` limits what can sync. This also allows one login to work at several gyms.

## Onboarding flow (same as Apoorva)

1. A user signs up with email, verifies it and registers a gym. The app creates `organizations/{orgId}` and writes `assignedOrgs`, `selectedOrganization` and an owner `orgMembership` on their `users/{uid}` doc.
2. The owner invites staff by email with a role. The app writes `invites/{orgId}_{email}` with status `pending`.
3. The staff member creates their own account with that email. The invite is matched by verified email.
4. Accepting writes `assignedOrgs`, `assignedOrgIds` and `orgMembership` on the staff member's `users` doc, and the invite becomes `accepted`.
5. The owner can change a role or deactivate staff. Deactivation removes the org from `assignedOrgIds` or marks the membership inactive, so rules deny access.

## Security rules plan

- Helpers read the caller's `users/{uid}` document: `inOrg(orgId)` checks that `orgId` is in `assignedOrgIds`, and `level(orgId, feature)` reads the role's permissions (none, view, edit).
- Every access requires a signed-in user with a verified email who is in that org with an active membership.
- Each subcollection maps to a feature key: members, plans, payments, dues, reports, machines, staff, personalTraining, settings.
- `payments`: create requires `payments` edit. Updates may only set `deletedAt` and never change the amount. Hard delete is denied.
- `roles`, `invites` and org membership changes are limited to the owner, plus roles with `staff` edit access, but never the owner's own record.
- A user can't edit their own `orgMembership` or role. Only an accepted invite or the owner can write it. This is the hardest rule to get right, so test it in the emulator.
- The UI hides screens by permission, but the rules are the real enforcement.
- Apoorva has no enforcing rules yet (`firebase/firestore.rules.superadmin-draft` is only a draft). This app must have them from the first release.

## Sync behavior

- Local SQLite is the source of truth, with a background sync to Firestore, like `FirestoreSyncService` in Apoorva.
- Pull is incremental: `updatedAt > lastSync` per collection, with a `SyncState` table locally holding the cursor.
- Conflicts: last-write-wins by `updatedAt`. Payments are append-only, so they don't conflict. Dues are derived, so they never conflict.
- A staff member's sync requests only the collections their role can read, otherwise the rules reject the query.
- Prefer server timestamps for `updatedAt`, because device clocks can be wrong.

## Cost notes

- Use incremental pulls only. Never read a full collection on every launch.
- The Spark free plan (50k reads and 20k writes a day) should cover one pilot gym, but check it.

## Open questions

- Do you want per-staff permission overrides, or are role permissions enough?
- Should the owner have an in-app data export as a backup outside Firestore?
