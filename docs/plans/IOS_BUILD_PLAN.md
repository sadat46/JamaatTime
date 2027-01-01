# iOS Build + Sideload Readiness — Jamaat Time

> Planning document only. Nothing here has been implemented yet.

## Context

Question: can the iOS app be built now, sideloaded onto an iPhone, and shared —
and is it build-ready? Short answer: **not from this Windows PC, and the iOS side
is not yet build-ready.** iOS builds require macOS + Xcode (Flutter's
`build ios`/`build ipa` refuse to run on Windows), and the repo has several
iOS-only gaps that must be closed first.

Constraints for this plan: a **rented Mac** will be used, there is **no Apple
Developer account yet** (one will be borrowed), and the goal is to **share with a
few people** (ad-hoc distribution). Because Mac time is rented/short, the strategy
front-loads every fix that can be done now on Windows so the Mac session is minimal.

### Current iOS state (verified)
- `ios/` has a Runner Xcode project but **no `Podfile`** (auto-generated on first Mac build).
- Bundle ID is the placeholder **`com.example.jamaatTime`** in `ios/Runner.xcodeproj/project.pbxproj` (lines ~371, 550, 572) and in `lib/firebase_options.dart` (iOS block). Android is `com.sadat.jamaattime`.
- **No `ios/Runner/GoogleService-Info.plist`** — native Firebase iOS config missing.
- `firebase_options.dart` iOS `apiKey` = `REPLACE_WITH_FIREBASE_IOS_API_KEY` (placeholder from the key-leak cleanup) → Firebase iOS is **not really configured**.
- `ios/Runner/Info.plist` has **no `NSLocationWhenInUseUsageDescription`**, but the app uses `geolocator` → iOS will **crash** the moment location is requested.
- No push entitlement, no `UIBackgroundModes: remote-notification`, no `.entitlements` file → `firebase_messaging` (notice board) won't work; push needs a **paid** account + APNs key.
- `IPHONEOS_DEPLOYMENT_TARGET = 12.0` — below the iOS 13 minimum required by `firebase_core 3.14` / `firebase_messaging 15.x` → `pod install` will fail.
- No iOS widget-extension target exists (only Android `*Widget.kt`) → the home widget won't appear on iOS regardless. Out of scope here.

### The hard gate
To **share with a few people**, a **paid Apple Developer Program membership
($99/yr)** is effectively required — it's what lets you register recipient device
UDIDs and produce an ad-hoc IPA. A free Apple ID only sideloads to a device you
physically plug in, expires every 7 days, caps at 3 apps, and blocks push + App
Groups. Borrowing someone's **paid** account (they add you to their team) is fine;
borrowing a free Apple ID does not enable sharing.

### Recommended scope decision
Ship the **first** iOS share build **without FCM push** (notice board). Local
prayer/jamaat reminders use `flutter_local_notifications` and work on any signing —
no APNs, no paid-account push capability needed. FCM push is the most involved iOS
setup (APNs key, entitlements, capabilities) and can be added in a follow-up build.
So: **Phase 2 (push) is optional / deferrable.** Without it, local reminders + prayer
times + calendar all work; only the FCM broadcast notice board is inert on iOS.

---

## Part A — Repo prep (do NOW on Windows, before renting the Mac)

These are ordinary edits to files already in the repo; none require a Mac.

1. **`ios/Runner/Info.plist`** — add permission + (Phase 2) push keys:
   - `NSLocationWhenInUseUsageDescription` — e.g. *"Jamaat Time uses your location to calculate accurate prayer and jamaat times for your area."*
   - `NSLocationAlwaysAndWhenInUseUsageDescription` — same text (only if any background/always usage; otherwise omit).
   - *(Phase 2 only)* `UIBackgroundModes` array → `remote-notification`.
   - Optional bilingual: add `ios/Runner/en.lproj/InfoPlist.strings` + `bn.lproj/InfoPlist.strings` for a localized permission string (app is EN/BN). Nice-to-have, not blocking.

2. **Bundle identifier** → `com.sadat.jamaattime` (match Android) in `ios/Runner.xcodeproj/project.pbxproj` (the 3 `Runner` occurrences; leave the `.RunnerTests` variants as `com.sadat.jamaattime.RunnerTests`). This can also be set in Xcode on the Mac, but doing it now saves Mac time.

3. **Bump deployment target** `IPHONEOS_DEPLOYMENT_TARGET` `12.0` → `13.0` at all 3 occurrences in `project.pbxproj`. (When the `Podfile` is generated on the Mac, also set its `platform :ios, '13.0'` line.)

> Note: `firebase_options.dart` iOS `apiKey`/`appId`/`iosBundleId` are **not** hand-edited here — they get regenerated correctly by `flutterfire configure` in Part B, which also writes `GoogleService-Info.plist`. Editing them by hand risks drift.

After Part A: `flutter analyze lib/ test/` should still pass (these are iOS-native/plist edits; no Dart impact).

---

## Part B — Firebase + Apple account setup (on the Mac / web)

4. **Get paid-account access**: own $99/yr membership or be added to a
   borrowed team in App Store Connect (role: Developer/App Manager).

5. **Regenerate Firebase iOS config** with FlutterFire CLI, logged into the
   `jaamattime` project:
   ```sh
   dart pub global activate flutterfire_cli
   flutterfire configure --project=jaamattime --platforms=ios --ios-bundle-id=com.sadat.jamaattime
   ```
   This rewrites `lib/firebase_options.dart` (real iOS `apiKey`/`appId`) **and**
   drops `ios/Runner/GoogleService-Info.plist`. Confirm the plist is added to the
   Runner target in Xcode. (Do not commit any old leaked keys — see project memory.)

6. *(Phase 2 push only)* In the Apple Developer portal create an **APNs Auth Key
   (.p8)**, then upload it under Firebase Console → Project settings → Cloud
   Messaging → Apple app configuration.

---

## Part C — Build, sign, and share (on the Mac)

7. Install deps + pods:
   ```sh
   flutter pub get
   cd ios && pod install && cd ..
   ```
8. Open `ios/Runner.xcworkspace` in Xcode → **Signing & Capabilities**:
   - Select the (paid) Team; keep **Automatic** signing.
   - *(Phase 2)* Add **Push Notifications** + **Background Modes → Remote
     notifications** capabilities (this generates `Runner.entitlements` with
     `aps-environment`).
9. **Register each recipient's device UDID** in the developer portal (needed for
   ad-hoc). Collect UDIDs from testers (Finder/Settings → General → About, or via
   an OTA service).
10. Build the ad-hoc IPA:
    ```sh
    flutter build ipa --export-method ad-hoc
    ```
    Output: `build/ios/ipa/Jamaat Time.ipa`. (Or Xcode: Product → Archive →
    Distribute App → Ad Hoc.)
11. **Distribute** the `.ipa` to the few testers:
    - Apple Configurator 2 or Finder (drag `.ipa` onto a plugged-in device), **or**
    - an OTA link service (Diawi / InstallOnAir) — testers install over the air.
    - Ad-hoc builds last **1 year**; only registered UDIDs can install.

> **Easier alternative for "share with a few people":** once the paid account
> exists, **TestFlight** (App Store Connect → upload build → invite testers by
> email) avoids UDID collection entirely — internal testers are instant, external
> testers need a brief beta review. Builds expire every 90 days. Consider this if
> UDID wrangling is annoying; it does **not** mean a public App Store release.

---

## Verification

- **On Windows after Part A:** `flutter analyze lib/ test/` clean; Info.plist is valid XML (plist opens without error).
- **On the Mac:** `pod install` succeeds (proves deployment-target bump); `flutter build ipa --export-method ad-hoc` produces the IPA.
- **On one test device first (before mass-sharing):**
  - App launches; requesting location shows the iOS permission prompt and **does not crash** (proves the Info.plist fix).
  - Prayer/jamaat times compute for the device location; hijri/bangla calendar renders.
  - Schedule a near-future jamaat/prayer reminder → local notification fires (works without push).
  - *(Phase 2)* App obtains an FCM token; send a test notice board push → arrives.
- Then register the remaining tester UDIDs, rebuild, and distribute.

## Risks / notes
- Renting the Mac is the throughput bottleneck — Part A done first keeps the Mac session to Parts B–C only.
- If the borrowed account is **free** (not paid), sharing with others is impractical (7-day expiry, per-device plug-in signing, no OTA). Confirm it's a paid team.
- iOS home widget is absent (no extension target); not addressed in this plan.
- Keep `GoogleService-Info.plist` handling consistent with the repo's Firebase-key hygiene (project memory: keys rotated post-leak).
