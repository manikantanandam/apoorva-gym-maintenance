# Observability and sign-in (decided 2026-12-22)

## Decision

- Sign-in: email and password, plus Google (native sheet on iOS, Firebase OAuth provider on Android).
- Crashlytics: warnings ride along on reports; error logs in the ui, storage, app, auth and network categories become non-fatals. `SyncEngine` records sync failures itself, so the sync category is excluded from the sink.
- Analytics events: sign-in method, member added, payment recorded (mode and months), reminder sent, sync completed or failed, app hang. No names, phone numbers or amounts.
- Analytics collection is on only in the production environment. Crashlytics user id is the uid; the gym id is hashed.
- iOS hang monitor runs in release builds only. Android reports ANRs itself.
- Release builds upload dSYMs to Crashlytics (Xcode build phase). Android uses the Crashlytics Gradle plugin.
- Two Firebase projects, under manikantanandam1996: `gym-maintenance-debug` and `gym-maintenance-prod`. Google Analytics is enabled on both.

## Open

- Re-download the plist and `google-services.json` files so Analytics collection turns on (the plists still say off).
- Confirm Crashlytics receives a first report on iOS and Android.
