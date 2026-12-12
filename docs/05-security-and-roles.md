# Security and roles

## Authentication

- Firebase Auth with email and password, plus email verification.
- Phone OTP is deferred because it needs the paid Blaze plan.
- Staff log out and log in to switch. There is no PIN switching on a shared device.

## Organizations and users

Mirrors Apoorva: a user's `users/{uid}` document holds `assignedOrgs`, `selectedOrganization` and `orgMembership`. Staff join through an email invite at `invites/{orgId}_{email}`, matched by verified email. See [Firestore layout and rules](08-firestore-and-rules.md).

## Roles and permissions

- The owner creates roles and sets each feature to none, view or edit.
- Seeded roles: Owner (fixed, full access), Manager, Trainer, Front Desk.
- Feature keys: members, plans, payments, dues, reports, machines, staff, personalTraining, settings.

## Enforcement

- Firestore security rules are the real enforcement. The UI hiding a screen is only convenience.
- Apoorva has no enforcing rules yet, so this app must ship with them.
- A user can't edit their own role or org membership. Test this in the Firebase emulator.

## Data protection

- Payments are append-only. Corrections soft-delete and re-add, with `recordedByStaffId` for accountability.
- Analytics events carry no personal data.
- The Firebase config files stay out of git.
