# Members, plans and billing (decided 2026-12-22)

## Decision

- **Edit member never changes prices.** Only the gym's plans can be chosen (no Custom chip). Billing cycle and fees show read-only. Add member can still use custom fees.
- **Discounts are the way to adjust a price** for one member. They are given from the member's discount screen.
- **Editing a discount** can change its start cycle and its end cycle. A change is refused when it would alter a bill that already has payments.
- **Discount cycles skip paid bills.** The start list leaves out cycles that have a payment, and the end list stops before the first paid cycle after the start, so a discount never runs over a paid bill. The cycle an edited discount already sits on stays listed.
- **Plan and start are one section** in Edit member, with one "Starts from" cycle dropdown (no separate billing-start date, no moving the joining-date anchor):
  - A different plan is chosen: it defaults to the next cycle, with an optional reason. Saved in the member's plan history.
  - The current plan: "Keep current start" by default. Picking a cycle restarts the same plan from it, as a new plan-history entry.
- **Which cycles are listed:** every cycle from the joining month to the next one, except starts whose months would overlap a cycle that already has a payment. The length of the chosen plan matters: with August paid, a monthly plan can still start in July, but a quarterly, half-yearly or yearly plan can't (July to September would run over August). The paid month itself is never listed.
- **No cycle without a plan.** A new member's first plan entry is dated at the joining month. Cycles are never silently filled with a plan: a cycle before the first plan entry shows "No plan set" on the timeline and the owner sets it.
- A paid bill is never changed: plan changes and billing-start moves are refused when they would alter a cycle with payments.

## Why

- Prices come from plans, so ad hoc edits make reports and dues disagree with the plan list.
- Per-member exceptions already have a home: discounts.

## Open

- Enforce "no fee edits" in the repository as well as the form (today it is the form only).
- Add member: keep the Custom chip, or plans only?

## Plan timeline (decided 2026-12-22)

With several months pending, the member page shows one **Plan timeline** instead of Plan history and Pending months:

- One row per billing cycle that has begun, plus the next one: cycle label (Jul 2026, or Aug to Oct 2026), plan name, cycle length, fee, the offer taken off, what it charges, and paid, partly paid or unpaid. The reason and who changed the plan show under the row.
- Mixed plans work: a monthly plan for July and a quarterly plan from August give rows Jul, Aug to Oct, Nov to Jan.
- A cycle with no plan entry reaching it shows "No plan set" and is set by tapping it.
- Tap a row for **Set plan from here** (pick one of the gym's plans; it runs from that cycle until the next plan entry) and **Add offer** (the discount form opens on that cycle).
- A row with a payment is locked. Setting a plan is refused when the plan's months would run over a paid cycle.
- Setting a plan for the latest cycle updates the member's current plan; for an earlier cycle it leaves the current plan alone.
- Offers stay as they are when a plan is set from the timeline (the Edit member plan change still ends offers where the new plan starts).
