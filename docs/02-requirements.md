# Requirements

## Functional

| ID | Requirement | Module |
|---|---|---|
| FR-1 | Create and edit gym members with contact details | Members |
| FR-2 | Define membership plans with duration and price | Plans |
| FR-3 | Assign a plan to a member, with a price snapshot and optional discount | Memberships |
| FR-4 | Record several payments against one membership (partial payments) | Payments |
| FR-5 | Show each member's balance and status (paid, partial, unpaid, overdue) | Dues |
| FR-6 | Remind staff about dues and expiring memberships, using promised dates | Reminders |
| FR-7 | Revenue report by period, counted from payments received | Reports |
| FR-8 | Track machines and log services, with a next-service date | Machines |
| FR-9 | Sell training packages, enroll members and track sessions | Personal training |
| FR-10 | Staff register with email and join a gym by invite | Auth |
| FR-11 | The owner defines roles and per-feature permissions (none, view, edit) | Staff |
| FR-12 | Record which staff member took each payment | Payments |
| FR-13 | Export member and payment lists | Data |

## Non-functional

| ID | Requirement | How it is met |
|---|---|---|
| NFR-1 | Works offline | Local SQLite is the source of truth |
| NFR-2 | Staff phones share the same data | Background sync to Firestore |
| NFR-3 | Access enforced per role | Firestore security rules, with the UI only hiding screens |
| NFR-4 | Money is exact | Whole rupees as integers, with a currency code where it matters |
| NFR-5 | Payments can't be silently altered | Append-only, soft delete only |
| NFR-6 | No personal data in analytics | Events carry no names, phones or amounts |
| NFR-7 | iOS and Android from one codebase | Swift and SwiftUI through Skip |
