# Roadmap and risks

## Roadmap (proposed, not scheduled)

1. Scaffold the Skip project and the Gym packages, and create the new Firebase project.
2. Auth and organizations: sign-up, register a gym, email invites, roles.
3. Members, plans, memberships and partial payments, with derived dues.
4. Reminders and revenue reports.
5. Machines and service log.
6. Personal training.
7. Pilot with one gym, then collect feedback.

## Risks

| Risk | Impact | Mitigation |
|---|---|---|
| Firestore rules are complex (roles, self-edit) | Data exposure | Emulator tests before release |
| Sync conflicts between staff phones | Wrong data | Append-only payments, derived dues |
| Crowded market of gym apps | Low adoption | Focus on dues and simplicity, pilot early |
| Small gyms pay little | Low revenue | Treat recognition as the goal, keep costs low |
| `ManiSwiftUIComponents` has no date picker | Extra work | Build one in the app |
| Free Firebase limits | Cost surprises | Incremental pulls, monitor usage |

## Open questions

- Per-staff permission overrides, or role permissions only?
- In-app data export as a backup?
- Per-payment promised date: on Payment or on Membership?
