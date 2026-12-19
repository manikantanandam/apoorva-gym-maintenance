# Data model (draft)

Local SQLite via `skip-sql`. Every table has `id` (UUID string), `createdAt`, `updatedAt` and `deletedAt` (nullable, soft delete).
Locally, rows keep an `gymId` column. In Firestore, tenancy is by path (`gyms/{gymId}/…`) and the field isn't stored on documents, as in Apoorva. See `docs/08-firestore-and-rules.md`.
Staff are not a table of their own in Firestore: they are `users` linked to the gym through `gymMembership`. The Staff entity below describes that membership.
Money is stored as whole rupees (integers); the currency (ISO 4217, default "INR") is a gym setting, `gyms/{gymId}.currency`, so records never repeat it. Dates are stored as epoch seconds.

## Entities

**Gym** (one row for now)
- name, ownerName, phone, currency

**Member**
- name, phone, joinedOn, notes, status (active, inactive)

**MembershipPlan** (what the gym sells)
- name, durationMonths, price, isActive

**Membership** (one member's purchase of a plan)
- memberId, planId, startsOn, endsOn
- priceSnapshot, so later plan price changes don't alter old dues
- discount

**Payment**
- membershipId, amount, paidOn, mode (cash, upi, card, other), note
- Many payments can belong to one membership. This is what makes partial payments work.

**Machine**
- name, category, purchasedOn, status (working, needs_service, out_of_order)
- serviceIntervalDays, nextServiceOn

**ServiceLog**
- machineId, servicedOn, cost, vendor, note

**Reminder**
- kind (due_payment, membership_expiring, machine_service)
- targetId (membershipId or machineId), remindOn
- status (pending, sent, dismissed)

## Staff, roles and permissions

**Staff**
- name, phone, roleId, authUid (Firebase Auth user), status (active, inactive), isOwner, joinedOn
- No PIN switching. A different staff member logs out and logs in with their own account.
- Trainers are Staff whose role has trainer permissions.

**Role** (created and edited by the owner)
- name (for example Manager, Trainer, Front Desk)
- Seeded defaults: Owner (all access, cannot be edited or deleted), Manager, Trainer, Front Desk

**RolePermission**
- roleId, permissionKey, level (none, view, edit)
- Permission keys are fixed in code, one per feature area: members, plans, payments, dues, reports, machines, staff, personalTraining, settings.
- The owner turns each one on or off per role. Feature flags decide whether a feature exists. Permissions decide who can use it.
- Optional per-staff overrides can come later.

## Personal training

**TrainingPackage** (what the gym sells)
- name, sessionCount, price, validityDays, isActive

**TrainingEnrollment** (a member buys a package, similar to Membership)
- memberId, packageId, trainerId (Staff), startsOn, expiresOn
- priceSnapshot, discount, sessionsTotal, commissionPercent (optional)

**TrainingSession**
- enrollmentId, trainerId, scheduledAt, status (scheduled, completed, missed, cancelled), note
- sessionsRemaining = sessionsTotal - completed sessions (derived)

Training payments reuse **Payment**. Make `membershipId` nullable and add a nullable `enrollmentId`, with exactly one set. Dues, partial payments and reports then work the same way for both.

Staff attribution: Payment gets `recordedByStaffId`, so the owner can see who took each payment.

## Derived values (never stored)

- balance = priceSnapshot - discount - sum(payments of the membership)
- Due status: paid (balance 0), partial (some payments, balance above 0), unpaid (no payments).
- Overdue: balance above 0 and today is past a due date. A `dueOn` field on Membership may be needed later.
- Revenue for a period is the sum of Payment.amount by paidOn. Revenue is counted by payments received, not by price.

## Notes

- Payments are append-only. Corrections are made by soft-deleting a payment and adding a new one, so the history stays traceable.
- Indexes: Payment(membershipId), Membership(memberId), Membership(endsOn), Reminder(remindOn, status).
- Open questions: does a member ever hold two memberships at once, and should a due date be set per partial payment ("I'll pay the rest on the 15th")?
