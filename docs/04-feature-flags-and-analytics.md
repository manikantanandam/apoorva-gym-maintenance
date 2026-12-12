# Feature flags and analytics

Firebase Remote Config provides flags, and Firebase Analytics and Crashlytics provide observability. Write gym-specific versions of the patterns in Apoorva's `ApoorvaFeatureFlags` and `ApoorvaServices/Observability`. Put them behind protocols so the UI never touches Firebase directly.

## Feature flags

Flags decide whether a feature exists. Role permissions decide who can use it (see [Security](05-security-and-roles.md)).

| Flag | Purpose |
|---|---|
| `remindersEnabled` | Turn due reminders on or off |
| `machineMaintenanceEnabled` | Machines and service log |
| `revenueChartsEnabled` | Charts in reports |
| `minimumSupportedVersion` | Force-update screen for old builds |

This list is a starting point and will change.

## Analytics events

| Event | Notes |
|---|---|
| `member_added` | |
| `payment_recorded` | Partial or full flag only |
| `reminder_sent` | |
| `report_viewed` | |

Rule: events never carry member names, phone numbers or amounts.

## Crash reporting

Crashlytics from the first release, with the same no-personal-data rule for custom keys.
