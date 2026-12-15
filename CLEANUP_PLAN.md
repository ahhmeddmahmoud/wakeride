# WakeRide cleanup plan (for Claude Code)

Flutter app, Android only. This is a graduation project: the app works, so the
goal is a cleaner codebase with **no change in behaviour or design**, except
where Phase 3 says so.

## Rules

- Commit any uncommitted work first, so each phase can be undone.
- Work one phase at a time. After each: `flutter analyze` and `flutter test`
  must pass, then commit. No `Co-Authored-By` or AI attribution in messages.
- Never open or print `env.json` or any API key.
- Confirm each finding in the code before changing it. If something is not as
  described here, say so and skip it.
- Do not delete `debugPrint` error logs, tests, or comments that explain *why*.

## Phase 1 - dead code

- `lib/data/services/geofence_service.dart`: `rearm()` is never called.
- `lib/core/theme/app_colors.dart`: `accent` and `alertRed` are never used.
- `EtaEstimate` in `lib/data/services/app_services.dart`: `trainingTripCount`
  and `usesStarterData` are not read by the app (`usesStarterData` is always
  false). Remove them and update `test/eta_prediction_test.dart`.
  Keep `usesPersonalHistory`, which is used.
- `geoapify_key.example.json`: the app reads `env.json` (see
  `env.example.json`). Check that nothing references it, then delete it.
- Keep `isStarterData` and the `source == 'starter'` filters: old documents may
  still exist in Firestore.

## Phase 2 - comments

- In `EtaPredictionService.estimate`, the comment saying old starter samples are
  "being deleted from Firestore by the profile cleanup" is wrong: there is no
  such cleanup. Fix it.
- Remove comments that only repeat the code (for example `// Live stats`,
  `// Bottom sheet`) and references to a "mockup".
- Translate the remaining Arabic comments to short English. Keep their meaning,
  especially the reasons behind the alarm, GPS and snooze logic.

## Phase 3 - made-up fallback values

Missing data is currently replaced by values that look real.

- `lib/data/models/trip_model.dart`, `fromFirestore`: missing coordinates become
  points in Alexandria (31.2001, 29.9187 and 31.2156, 29.9553) and a missing
  radius becomes 300. Skip documents without coordinates instead, and use the
  app's normal default radius (500).
- `trip_in_progress_screen.dart`: the same coordinates and the destination name
  `'University'` are used when there is no trip. Show an empty state with a way
  back to Home instead.
- `trip_in_progress_screen.dart` and `smart_wakeup_alert_screen.dart`:
  `?? 300` for the radius; use one shared default (500).

## Phase 4 - duplication

- `_dropPlusCode` is copied in `select_destination_screen.dart` and
  `trip_setup_screen.dart`. Move it to one shared file.
- The location permission check is written three times (`LocationService`,
  `GeofenceService.ensureLocationPermission`, `select_destination_screen.dart`).
  Use `LocationService` for all, keeping the messages the user sees.

## Phase 5 - optional, only after the project discussion

- `app_services.dart` (about 960 lines) holds location, notifications, ETA and
  the trip repository. Split it into one file per class, moving code without
  rewriting it.
- The alarm decision is shared by `GeofenceService` and `TripRepository`, each
  with its own "already alerted" flag. Do not change this without tests for
  first ring, snooze, last-call ring and GPS loss.

## Report at the end

List what changed per phase, what was skipped and why, and the output of
`flutter analyze` and `flutter test`.
