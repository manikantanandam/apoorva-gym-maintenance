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
- Each card has its own buttons: **Change plan** (or **Set plan**), which picks one of the gym's plans to run from that cycle until the next plan entry, and **Add offer** (the discount form opens on that cycle). The offers covering the card are listed on it with **Edit** and **Remove**. The standalone Discounts section is gone.
- The card shows the final price large, with the plan price struck through when an offer applies.
- A card with a payment is locked: no plan or offer buttons. Setting a plan is refused when the plan's months would run over a paid cycle.
- Setting a plan for the latest cycle updates the member's current plan; for an earlier cycle it leaves the current plan alone.
- Offers stay as they are when a plan is set from the timeline (the Edit member plan change still ends offers where the new plan starts).

## Paused cycles and bulk plan setting (decided 2026-12-22)
- A cycle can have no plan on purpose (member dropped out, returns later). This is "Paused", different from "Not set", which needs attention.
- Paused is a history entry marked "no plan"; it charges 0 and adds nothing to dues or reminders. Paid cycles can't be paused.
- Resuming needs an explicit plan pick; nothing defaults to the last plan. The first cycle after a pause starts in the month chosen.
- The plan sheet (Change plan / Resume) has a "From" cycle picker and an "All unpaid cycles" option that replaces the plan on every later unpaid cycle; paid cycles are untouched. There is no separate "Set plan for unpaid months" button (removed 2026-12-22 as redundant).
- Edit member changes details only; plan changes live on the timeline.

## Timeline cards are plan runs (decided 2026-12-22)
- One card per run of consecutive cycles on the same plan (or the same pause): Monthly (Jul), Quarterly (Aug to the next cycle), and a later Monthly again if one is added. The card header has the plan and the date range, with no summary total: each cycle line carries its own price.
- Each cycle is a line inside the card with its first and last day (not just months, since cycles run from the joining day), price after offers (gross struck through) and paid status. The upcoming cycle is not shown when it just repeats the plan before it; it gets its own card only when its plan changes or a pause starts. It stays available in the plan sheet's From picker and the offer form.
- Offers and payments do not split a card. Each cycle line shows its offers as tags (tap for Edit/Remove) and a "+ Offer" for unpaid cycles; the line shows the discounted price. A new offer from a line covers just that cycle until extended; a tag shows its range and editing it changes every cycle it covers.
- The heading's Change plan / Pause act from the current plan's first unpaid cycle; the plan sheet's "From" picker chooses another. Cycles with a payment stay locked.

## Member screen style (locked 2026-12-22)
Approved by the owner. Change it only when they ask.
- **Header card:** small avatar at the left with name, phone, Active and plan badges; a divider; Cardio / Strength / Personal as three columns; "Total per cycle" row with billing cycle and joining date, total in bold.
- **Plan card:** plan name left, billing-cycle badge top right on the same line. No group total, no date range or "N cycles billed" in the header.
- **Cycle panel** (one per cycle, inside the card): top row has the first and last day at the left and the final price in bold at the right (gross struck through beside it when discounted); bottom row has the discount tags and a plain "+ Discount" text button at the left and the status badge at the right (Paid green, Unpaid/Partly paid amber, Next cycle/Paused grey). Users see "Discount", never "Offer".
- **Actions:** Change plan and Pause (Resume when paused) sit once, at the right edge of the "Plan timeline" heading, acting from the current plan's first unpaid cycle; cards have no footer buttons. Paid cycles show no "+ Offer".
- No "changed by" text on cards.
- **Order:** newest first. The current plan's card is on top and earlier plans follow; inside a card the latest cycle is first. Buttons still act from the earliest unpaid cycle.

## View Member: design and functionality locked (2026-12-22)
Approved by the owner. Nothing here changes unless they ask, and any change is recorded in the tracker first.
- **Design:** the "Member screen style" section above.
- **Functionality:** plan timeline built from plan runs (newest first, next cycle hidden unless its plan changes); explicit cycle dates from the joining day; pause and resume with an explicit plan pick; Change plan / Pause on the timeline heading with a From picker and "Until next change" / "All unpaid cycles"; per-cycle discounts (tags, "+ Discount", Edit/Remove); paid cycles locked; Edit member is details only; remote-first deletes.
- **Still open, not part of the lock:** a Paused status in the member list; timeout and offline behaviour for deletes (O-11).

## Plan sheet (decided 2026-12-22, reworked cycle-first)
- Focus is the cycles, not the plans. The sheet lists every cycle that can still change, oldest first, one panel each, with a plan menu (all plans plus "Pause"). Ten plans cost one menu, not ten rows.
- A pick carries forward to later cycles until the next plan change; "Replace all later unpaid cycles" extends it over later changes. Picks are drafts until Save.
- Menu entries whose length would run over a paid cycle are disabled. Changed panels show "Was ..." and a Changed badge.
- Summary: cycles changed, fees before and after, discount warning. Reason chips apply to all picks. Save asks to confirm for more than one change or any pause.
- One rule, no scope options: a pick changes its cycle and every unpaid cycle after it, and never the cycles above it. Picking on a cycle drops picks already made below it. Pausing a cycle pauses the ones after it; picking a plan on a later cycle resumes.
- After every pick the repository lays the cycles out again (`previewPlans`), so a longer plan swallows the cycles it covers and a pause shows its one-month cycles. Nothing is saved until Save, which applies all picks together (`applyPlans`) or none.
- A plan that would run over a paid cycle is greyed out, with a line saying which paid date limits the length.

## Paused runs and the header (decided 2026-12-22)
- On the member page, a run of paused cycles shows as one panel (first day to last day, "Paused · N cycles") instead of one panel per cycle. Asked for by the owner, so this changes the locked View Member screen on purpose.
- The header card reads the latest begun cycle: when paused it shows a "Paused" badge and zero fees; with no plan, "No plan". The member's own plan fields keep the last plan and are not used while paused.
- Wording (2026-12-22): owners see "No plan", not "Paused", everywhere (header, timeline, plan sheet menu, chips). The data is unchanged: it is still the "paused" history entry.

## Discounts belong to the plan card (decided 2026-12-22)
- The per-cycle "+ Discount" is gone. Each plan card has one "+ Discount" and the discount tags, so a discount is set once per plan the member is on. Changed on the owner's request, so this edits the locked View Member screen on purpose.
- A new discount starts at the card's first unpaid cycle. It stops at the card's last cycle, or runs on (no end) while the plan is the current one.
- Data is unchanged (`MemberDiscount` with from and to months). Discounts added per cycle earlier stay valid and show as tags on the card they fall in, with their own range.
- Discount form (2026-12-22): it is opened for a plan card and says which plan it is for (name, billing cycle, fees), not the member's current plan. There are no cycle pickers: a new discount covers the card's unpaid cycles (listed read only, paid ones shown locked) and, on the running plan, also new cycles. An existing discount keeps its range when edited. Excluding single cycles was left out; it would need one discount per run of cycles.
- Ending a discount (2026-12-22): the cycles are listed with tap-to-select. Tapping a discounted cycle stops the discount before it; tapping a full-price one extends it up to it (the first cycle always stays on). On the running plan, selecting the last listed cycle means it runs on with new cycles. So an owner can give the first few cycles off, then later open the tag and untick from a cycle to stop it. Cycles after the last one show "Full price".

## Custom plan to change the billing day (decided 2026-12-22)
- Plan sheet menu gets "Custom...": a one-off plan saved on that member only, never in the gym's plan list. Shown as "Custom · 16 Aug to 31 Aug".
- It starts the day after the last paid cycle. The owner sets an end date (free-form length) and an amount: prorated by default (plan price x days / cycle days), or fixed, 0 allowed.
- Cycles after it chain from the end of the previous plan entry, not from the joining day. This is how the billing day moves (16th to 1st). It replaces the earlier "no moving the joining-date anchor" rule.
- Locks once paid; counts in dues and reminders; reverses "no Custom chip" for Edit member only inside the plan sheet.
- Header card (2026-12-22, owner request, edits the locked View Member screen on purpose): a second small line under the plan line reads "Billing day 1st · next 1 Jan 2027", since the billing day can now differ from the joining day.
- Polish (2026-12-22, owner request for the whole screen): header card shows Joined / Billing day / Next bill as three columns under the total, replacing the grey text lines; each cycle panel has dates over the status badge at the left and the price over the struck original at the right. No behaviour changed.
- Record payment polish (2026-12-22, owner request): each pending cycle is its own tappable panel with a circle tick, accent outline when selected, a bold amount and a "Part paid" badge; a summary line shows cycles selected and the amount due; Payment has a "Paid by" label and dividers. No behaviour changed.
- Add member without plan (2026-12-22, owner request): the Plan and fees section is removed, so Add and Edit member are both details only. A new member gets no plan-history entry, so every cycle shows "No plan set" (charges 0) and the button reads "Set plan"; the owner picks the plan on the timeline. This replaces custom fees in Add member.
- Members list rows (2026-12-22, owner request): each row shows name, phone, plan line (plan, cycle, fee, or "No plan set"), joined date, "Paid X of Y" with a slim bar, and a badge (due, Inactive or Paid up). Replaces the two-line list row; no behaviour changed.
- Members list rows, revised (2026-12-22): the "Paid X of Y" text and bar are gone. A footer shows three columns: Member for (age since joining), Billing ("Every month · 1st", from the next cycle's real start so a custom period shows its new day) and Total paid. The plan line is the plan name and fee only.
- Members list polish (2026-12-22): one card per member with space between, shorter Billing text ("Monthly · 1st") so it stays on one line, smaller phone and caption text, and bottom room for the floating tab bar.
- Dues cards polish (2026-12-22): the amount shows "of X charged" under it; the paid bar and percentage appear only after a part is paid; the footer reads "Unpaid since ...", "Monthly · billed on the 1st" (one short line for every cycle length), "N days overdue", and a divider before the last-payment line.
- Dues cards, revised (2026-12-22): the clock panel text is replaced by three columns, Billing ("Monthly · 1st"), Next bill (date) and Overdue (days, tinted by lateness), with the last-payment line under a divider. "Unpaid since" is gone.
- Dues cards (2026-12-22): a small date range under the status badges shows what the unpaid cycles cover, from the first unpaid cycle's start to the last one's end. Nothing else on the card changed.
- Dues cards (2026-12-22): the one date range is replaced by one row per unpaid cycle (its first and last day, and what is still owed on it), between the header and the footer columns.
- Dues cycle rows polish (2026-12-23): the per-cycle rows sit on a soft panel with a number badge, the dates, the length ("3 months") and the amount owed, with thin dividers. The rest of the card is unchanged.
