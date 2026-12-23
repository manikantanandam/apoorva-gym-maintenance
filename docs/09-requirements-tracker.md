# Requirements tracker

The single list of what the app must do and where each item stands. **Change rule:** a new or changed requirement is written here first, with a status, and a decision file in `decisions/` when it settles a design question. Work that isn't on this list waits.

Status: **Done** (written and committed), **Unverified** (written, not built or run yet), **Open** (not started or undecided).
Last updated 2026-12-22. The project rule is that builds only run when asked, so most recent work is Unverified.

> **Locked:** T-10 to T-16 (View Member design and functionality) are locked by the owner. Do not change them unless the owner asks; record any change here first.

## Delivered

| ID | Requirement | Status | Decision |
|---|---|---|---|
| T-1 | Members, plans, partial payments, dues derived from plan minus payments | Done | [members-plans-billing](decisions/members-plans-billing.md) |
| T-2 | Discounts per member, including editing start and end cycle | Unverified | [members-plans-billing](decisions/members-plans-billing.md) |
| T-3 | Edit member cannot change prices; only the gym's plans can be picked | Unverified | [members-plans-billing](decisions/members-plans-billing.md) |
| T-4 | One "Starts from" cycle dropdown in Edit member; cycles that would run over a paid bill are not listed, by plan length | Unverified | [members-plans-billing](decisions/members-plans-billing.md) |
| T-5 | Email login and Google sign-in | Unverified | [observability-and-auth](decisions/observability-and-auth.md) |
| T-6 | Full Firestore sync of six collections, local DB kept current | Unverified | [sync](decisions/sync.md) |
| T-7 | Sync status on the Profile screen | Unverified | [sync](decisions/sync.md) |
| T-8 | Analytics, Crashlytics, non-fatal error logging | Unverified | [observability-and-auth](decisions/observability-and-auth.md) |
| T-10 | Deletes go to Firestore first, then local; a refused delete changes nothing | Unverified | [sync](decisions/sync.md) |
| T-11 | Plan timeline on the member page: per-cycle plan, offer, charge and status; set a plan or add an offer per row | Unverified | [members-plans-billing](decisions/members-plans-billing.md) |
| T-15 | Timeline card per run of continuous cycles on the same plan, each cycle a line with dates, price and status; a different plan or pause splits the card | Unverified | [members-plans-billing](decisions/members-plans-billing.md) |
| T-16 | Discounts live on the plan card (revised 2026-12-22 from per cycle): a tag per discount (tap: Edit/Remove) and one "+ Discount" per card that covers the card's cycles | Unverified | [members-plans-billing](decisions/members-plans-billing.md) |
| T-12 | Plan sheet: pick a plan or pause, a "From" cycle, and "Until next change" or "All unpaid cycles" (replaces every later unpaid cycle) | Unverified | [members-plans-billing](decisions/members-plans-billing.md) |
| T-17 | Plan sheet is cycle-first: one panel per changeable cycle (oldest first) with a plan/pause menu, draft picks, changed badge, summary, discount warning, reason chips, confirm before bulk save | Unverified | [members-plans-billing](decisions/members-plans-billing.md) |
| T-13 | Paused cycles: a deliberate "no plan" history entry, charges 0, resume needs an explicit plan pick; "Pause" on each card | Unverified | [members-plans-billing](decisions/members-plans-billing.md) |
| T-14 | Remove plan changes from Edit member (details only); relabel top card "Current plan (from <cycle>)" | Unverified | [members-plans-billing](decisions/members-plans-billing.md) |
| T-18 | Custom plan in the plan sheet: a one-off, member-only plan with a free-form end date and an amount (prorated by default, or fixed, 0 allowed). It fills the gap so later cycles chain from its end and the billing day moves (e.g. 16th to 1st) | Unverified | [members-plans-billing](decisions/members-plans-billing.md) |
| T-19 | Add member has no Plan and fees section (like Edit member): a new member starts with "No plan set" and the plan is chosen on the plan timeline | Unverified | [members-plans-billing](decisions/members-plans-billing.md) |
| T-9 | Firestore rules for the synced collections, deployed to debug and prod | Done | [sync](decisions/sync.md) |

## Open

| ID | Requirement | Status | Notes |
|---|---|---|---|
| O-1 | Verify sync end to end on iOS and Android (first sync, edit on one phone shows on another) | Open | Last failure (nested transaction) is fixed but not rerun |
| O-2 | Re-download Firebase config files so Analytics collection turns on | Open | Needs the user's OK to download |
| O-3 | Staff roles and per-role rules (FR-10 to FR-12) | Open | docs/05 |
| O-4 | Reminders and revenue reports polish (FR-6, FR-7) | Open | Local notifications plus WhatsApp link first |
| O-5 | Machines and service log (FR-8) | Open | |
| O-6 | Personal training (FR-9) | Open | |
| O-7 | Data export (FR-13) | Open | |
| O-8 | Pull-to-refresh or realtime listeners | Open | See sync decision |
| O-9 | Enforce no-fee-edit in the repository, not only the form | Open | See members-plans-billing decision |
| O-11 | Timeout and offline behaviour for remote-first deletes (today they wait for the server with no limit) | Open | See sync decision |
| O-10 | Pilot with one gym and collect feedback | Open | Roadmap step 7 |

## Not doing

- Server push notifications for now (local notifications and a WhatsApp link first).
- PIN switching on a shared device.
- Depending on the `Apoorva*` packages.
