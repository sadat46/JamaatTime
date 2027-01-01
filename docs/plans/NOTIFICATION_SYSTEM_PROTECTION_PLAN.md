# Protecting the FCM / Admin Notification System From Future Regressions

## Context

The admin broadcast system is the only channel for telling all users about anything — including an outage in the broadcast system itself. If it silently breaks (as it did on 2026-05-18: three independent regressions stacked, none caught by CI or tests), there is no way to reach users to tell them an update is coming. That is a single point of failure with no fallback today.

The 2026-05-18 incident is instructive: three separate bugs were merged and deployed without any of them being caught:
- `FieldValue.serverTimestamp()` nested inside `FieldValue.arrayUnion()` — would have been caught by a single token-write integration test.
- `subscribeToTopic` gated on `getToken` (first-token-null race) — would have been caught by a cold-start emulator test.
- `target.value: undefined` reaching the Admin SDK — would have been caught by TypeScript `exactOptionalPropertyTypes` or one dispatcher unit test.

Current safeguards are minimal:
- CI: only `build + lint` for `functions/`. No Flutter CI. No tests run anywhere on PR.
- Flutter notification tests cover `jamaat_schedule_cache` and a `notification_refactor` smoke — nothing for FCM, topic subscribe, token persistence, or the dispatcher.
- Functions: zero test files.
- Single Firebase project (`jaamattime`) — every deploy ships to all production users.
- No alerts, no dashboards, no synthetic canary.
- No out-of-band channel to reach users when the broadcast pipe is down.

The professional approach is **defense in depth**: each layer below catches a different failure class. None of them individually is sufficient; together they make a silent regression like 2026-05-18 nearly impossible.

## The 7 layers (ordered by leverage-per-effort)

### Layer 1 — Tests on the *contract surfaces* that broke

Don't write coverage for its own sake. Write tests at the three exact surfaces that failed on 2026-05-18, so the next regression of those surfaces fails CI:

- **`functions/test/scheduled/dispatchScheduledNotifications.test.ts`** (new). Uses Firebase Emulator Suite (Firestore + Auth). Seed one `scheduled_notifications` row + matching `notifications/{id}` draft with `target.kind='all_users'` and *no* `target.value` field. Stub `sendBroadcast` and assert it was called with `target.value === null` (not `undefined`). This is the test that would have caught the dispatcher bug in <100ms.
- **`functions/test/broadcast/sendBroadcast.contract.test.ts`** (new). Asserts the request shape that lands in Admin SDK never contains `undefined` anywhere. A simple recursive check on the serialized payload. Catches the entire class.
- **`test/services/notifications/fcm/fcm_token_repository_test.dart`** (new). Uses `fake_cloud_firestore`. Asserts `saveForUser` does not throw, and that the resulting doc's `tokens` array entries do not contain server-timestamp sentinels. Catches the `serverTimestamp inside arrayUnion` regression.
- **`test/services/notifications/fcm/fcm_service_topic_subscribe_test.dart`** (new). Mocks `FirebaseMessaging` with `getToken()` returning `null` on first call. Asserts `subscribeToTopic('all_users')` is still called within the cold-start path. Catches the first-token race.

These four tests together cost ~1 day to write and would have caught all three 2026-05-18 bugs.

### Layer 2 — CI gates these tests on every PR

Extend `.github/workflows/functions-build.yml`:
```yaml
- run: npm test         # add — currently absent
```
Add a sibling `.github/workflows/flutter-test.yml`:
```yaml
on: { pull_request: { paths: ['lib/**', 'test/**', 'pubspec.yaml'] }, push: { branches: [main] } }
jobs:
  test:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v4
      - uses: subosito/flutter-action@v2
        with: { flutter-version: '3.8.x', channel: 'stable' }
      - run: flutter pub get
      - run: flutter analyze lib/ test/
      - run: flutter test
```
Cost: 1 hour. Branch protection on `main` requires both green. From this point forward, no broadcast-touching PR can merge if any contract test fails.

### Layer 3 — Stricter compile-time gates

Two settings that would have caught the dispatcher bug at `tsc` time:
- `functions/tsconfig.json`: add `"exactOptionalPropertyTypes": true` and `"noUncheckedIndexedAccess": true`. The dispatcher would have failed to compile when assigning `draft.target.value` (typed `string | undefined`) into a field typed `string | null`.
- Re-run `flutter analyze` in CI (Layer 2 does this) — it would not have caught the Dart bug but it catches a lot else.

Cost: ~half a day to clean up the type errors `exactOptionalPropertyTypes` will surface in the existing functions code. Worth it.

### Layer 4 — A *staging* Firebase project + a one-command promote

Create a second Firebase project `jaamattime-staging`. Add to `.firebaserc`:
```json
{ "projects": { "default": "jaamattime", "staging": "jaamattime-staging" } }
```
A staging build of the APK (installed only on the developer's A52 + Oppo + 1–2 beta testers) talks to the staging project. Deploy flow becomes:
1. `firebase deploy --only functions,firestore --project staging` → smoke-test in staging APK.
2. Manual gate (1 day soak with no error logs).
3. `firebase deploy --only functions,firestore --project default` (production).

This is the single highest-leverage change. Today, every deploy ships straight to all users — the 2026-05-18 incident is the predictable result. Cost: ~1 day to set up; ~5 extra minutes per deploy thereafter.

### Layer 5 — Synthetic canary: continuous proof the pipe works

A scheduled function `synthBroadcastCanary` runs every 30 min:
1. Writes a `notifications/{canaryId}` doc with `triggerSource: 'canary'` and a never-displayed `publicVisible: false` flag.
2. Calls `sendBroadcast` with a custom condition `'canary' in topics`. Only a single internal canary device is subscribed to that topic.
3. The canary device (a spare phone or a Firebase-hosted Android emulator) ACKs receipt by writing `canary_receipts/{canaryId}` with its timestamp.
4. If `now - last_receipt > 90 min` → `log.error('canary_silent', …)` → Cloud Logging alert → email.

This is the layer that detects a *silent* regression in production within 90 minutes of it shipping — without waiting for a user to complain. Cost: ~2 days. Optional v2: also assert image-message delivery and scheduled-message delivery to cover all 3 paths.

### Layer 6 — Out-of-band fallback channel (the "if broadcast breaks, how do we reach users?" answer)

This is the question explicitly raised. Two complementary mechanisms:

**6a. In-app banner driven by a Firestore *read*, not an FCM *push*.** Add a small `app_status/banner` document that the app reads on every cold start (and refreshes every 6h while open). If `banner.active == true`, render a top-of-screen message with `banner.title_en/bn` + `banner.body_en/bn`. The path uses only Firestore reads — completely independent of FCM, the dispatcher, channels, topic subscriptions, and notification permissions. Wire the read into `lib/main.dart` after Firebase init, render the widget at the top of `home_screen.dart`. This is the answer to "how do we tell users about an issue when the issue *is* the notification system."

**6b. A static status page** at `status.jamaattime.app` (Firebase Hosting, free) that the in-app About / Help screen links to. Update it manually during incidents. Doesn't require app cooperation at all if the banner code is what's broken.

6a is the load-bearing one. Cost: ~half a day. Build this *before* anything else on this list, because it is also the safety net while you're building the other layers.

### Layer 7 — A short, mandatory PR checklist for FCM / dispatcher / token paths

Add `.github/PULL_REQUEST_TEMPLATE.md`. Bullets force-checked when touching `lib/services/notifications/fcm/**`, `functions/src/broadcast/**`, `functions/src/scheduled/dispatchScheduledNotifications.ts`, or `android/app/src/main/AndroidManifest.xml`:

- [ ] Manual `all_users` broadcast verified end-to-end on staging APK against a non-admin signed-in account and a fresh-install guest account.
- [ ] Scheduled broadcast verified end-to-end (6 min ahead) on staging APK; dispatcher log shows `scheduled_dispatch_summary { dispatched: 1 }`.
- [ ] `flutter test test/services/notifications/` green; `cd functions && npm test` green.
- [ ] If touching token-write code: confirmed via emulator test that no `FieldValue` sentinel is nested inside `arrayUnion`/`arrayRemove`.
- [ ] If touching dispatcher: confirmed no `undefined` field reaches `sendBroadcast` payload.

CODEOWNERS for those paths is overkill for a solo developer, but the checklist enforces the same discipline.

## Order to roll out (highest ROI first)

1. **Layer 6a (in-app status banner) — half day.** Builds the safety net so future incidents have an out-of-band channel. Do this first.
2. **Layer 1 contract tests — 1 day.** The four specific tests above.
3. **Layer 2 CI gates — 1 hour.** Wire the tests into PR checks.
4. **Layer 4 staging project — 1 day.** Stops production-as-staging.
5. **Layer 3 tsconfig strictness — half day.** Pays back forever.
6. **Layer 5 synthetic canary — 2 days.** When you have the budget for it.
7. **Layer 7 PR checklist — 15 min.** Once Layers 1-4 exist so it's actually enforceable.

Total: ~6 working days for the full stack. Layers 1, 2, 4, 6a together (3 days) would have prevented the 2026-05-18 incident.

## Critical files to be touched

- **New tests**: `functions/test/scheduled/dispatchScheduledNotifications.test.ts`, `functions/test/broadcast/sendBroadcast.contract.test.ts`, `test/services/notifications/fcm/fcm_token_repository_test.dart`, `test/services/notifications/fcm/fcm_service_topic_subscribe_test.dart`.
- **CI**: extend `.github/workflows/functions-build.yml`; new `.github/workflows/flutter-test.yml`; new `.github/PULL_REQUEST_TEMPLATE.md`.
- **TS strictness**: `functions/tsconfig.json` (add `exactOptionalPropertyTypes`, `noUncheckedIndexedAccess`).
- **Staging**: `.firebaserc` (add `staging` alias); `lib/firebase_options.dart` (a second config); a `--dart-define=ENV=staging` build flag plumbed through `core/firebase_bootstrap.dart`.
- **Canary**: new `functions/src/scheduled/synthBroadcastCanary.ts`; new tiny client subscriber gated on a build flag.
- **In-app banner (Layer 6a)**: new `lib/services/app_status_service.dart`; new `lib/widgets/app_status_banner.dart`; hook into `lib/main.dart` after Firebase init; render in `lib/screens/home/home_screen.dart` at the top of the scaffold.

## Existing code to reuse

- `functions/src/broadcast/getNotificationDiagnostics.ts` — already counts subscribed devices. Layer 5's canary can extend this pattern to also assert *delivery*, not just registration.
- `functions/src/lib/logger.ts` — structured log helper used everywhere; canary + tests should use it.
- `firebase.json` emulator config (verify present; add `firestore` + `auth` emulator entries if absent) for Layer 1 emulator-backed tests.

## Verification

- Layer 1+2: open a PR that reintroduces the `serverTimestamp`-inside-`arrayUnion` bug. CI must go red. Revert.
- Layer 3: temporarily set `target.value: undefined` somewhere; `npm run build` must fail.
- Layer 4: deploy a known-broken change to staging; production users unaffected; staging APK reproduces the bug.
- Layer 5: simulate a broken broadcast (set FCM API key to invalid in staging); within ≤90 min the canary alert fires.
- Layer 6a: with Firestore console, set `app_status/banner.active = true` with a test message; reload the app on the A52; banner appears within one cold start. Set `false`; banner disappears.
- Layer 7: try to merge a PR touching `fcm_service.dart` without ticking the checklist; reviewer (self) catches it.
