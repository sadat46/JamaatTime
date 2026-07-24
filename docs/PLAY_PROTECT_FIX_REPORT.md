# Play Protect Fix Report

## Status: partially superseded (2026-07-24)

The product-flavor split described below was a **quarantine**, not a removal. On
2026-07-24 the quarantined features were deleted outright:

- Focus Guard (the YouTube Shorts blocker, `FocusGuardAccessibilityService`)
- Advanced Website Protection (`FamilySafetyVpnService`)
- Parent Control (PIN)
- Activity Summary

With them went the `prayerOnly` / `familySafetyFull` flavors, the `appMode`
dimension, the `kFamilySafetyFull` Dart flag, the blocklist assets, and the
`familySafetyFull` source set. There is now a single unflavoured build, so the
sensitive capabilities cannot re-enter any APK.

**Still current below:** the Root Cause analysis, the Verification Commands
(minus the flavor-specific paths), the Release Checklist, and the Future Rules.
**No longer current:** the flavor-based Fix Implemented section and its build
commands — both are kept as history.

## Summary

Jamaat Time release APKs were being warned or blocked by Google Play Protect during fresh install/update because the public APK shipped sensitive Family Safety capabilities even when those features were optional and off by default.

The debug install did not show the Play Protect warning in the observed test, but the release APK initially did. After Android build separation was implemented and the release APK was rebuilt as the `prayerOnly` flavor, Play Protect allowed installation.

Play Protect evaluates APK contents, manifest declarations, and sensitive capabilities at install time. It does not only evaluate whether a feature is currently enabled in the app UI.

## Root Cause

The public/default APK included Family Safety / Focus Guard components that are high-risk when combined:

- `FocusGuardAccessibilityService`
- `BIND_ACCESSIBILITY_SERVICE`
- YouTube-scoped Accessibility monitoring
- Accessibility window-content retrieval
- Accessibility overlay/blocking screen behavior
- YouTube navigation automation and global back fallback
- `FamilySafetyVpnService`
- `BIND_VPN_SERVICE`
- `FOREGROUND_SERVICE_SYSTEM_EXEMPTED`
- `foregroundServiceType="systemExempted"`

The feature being optional was not enough because the services and permissions were still declared in the production APK manifest.

## Fix Implemented

Android product flavors were added:

- `prayerOnly`
- `familySafetyFull`

`prayerOnly` is the production/default public APK:

- `applicationId = com.sadat.jamaattime`
- Does not include `BIND_ACCESSIBILITY_SERVICE`
- Does not include `BIND_VPN_SERVICE`
- Does not include `FOREGROUND_SERVICE_SYSTEM_EXEMPTED`
- Does not include `FocusGuardAccessibilityService`
- Does not include `FamilySafetyVpnService`
- Keeps only safe Family Safety guide pages that do not require sensitive services

`familySafetyFull` is internal/diagnostic only:

- `applicationId = com.sadat.jamaattime.safety`
- May include Focus Guard and VPN components
- Keeps disclosure screens
- Must not be distributed publicly

Sensitive native files/resources were moved into:

```text
android/app/src/familySafetyFull/...
```

Production-safe stubs were added for:

```text
FocusGuardChannel
FamilySafetyChannel
```

The Dart compile-time flag was added:

```dart
const bool kFamilySafetyFull = bool.fromEnvironment('FAMILY_SAFETY_FULL');
```

Family Safety UI is now gated:

- Safe guides remain in the public build.
- Focus Guard, VPN Website Protection, Parent Control, and Activity Summary are visible only in the full/internal build.

Release debug-signing fallback was removed so release builds require the production signing key.

The fix release version was bumped from:

```text
2.0.33+10 -> 2.0.34+11
```

Note: later local development may move `pubspec.yaml` beyond this version. The important release rule is that every production update must increase `versionCode`.

## Build Commands

Current (single unflavoured build, since 2026-07-24):

```bash
flutter build apk --release
flutter build apk --release --split-per-abi
```

Do not distribute debug APKs.

Historical (pre-2026-07-24, while the flavor split existed):

```bash
flutter build apk --release --flavor prayerOnly --dart-define=FAMILY_SAFETY_FULL=false
flutter build apk --debug --flavor familySafetyFull --dart-define=FAMILY_SAFETY_FULL=true
```

## Verification Commands

Set paths in PowerShell:

```powershell
$Aapt = "C:\Users\SADAT\AppData\Local\Android\sdk\build-tools\36.0.0\aapt.exe"
$Signer = "C:\Users\SADAT\AppData\Local\Android\sdk\build-tools\36.0.0\apksigner.bat"
$Apk = "build\app\outputs\flutter-apk\app-release.apk"
$Manifest = "build\app\intermediates\merged_manifest\release\processReleaseMainManifest\AndroidManifest.xml"
```

Confirm production package/version and no debug marker:

```powershell
& $Aapt dump badging $Apk | Select-String "package:|application-debuggable"
```

Expected:

- `package: name='com.sadat.jamaattime'`
- expected `versionCode`
- no `application-debuggable`

Confirm sensitive permissions are absent from the APK:

```powershell
& $Aapt dump permissions $Apk | Select-String "BIND_ACCESSIBILITY_SERVICE|BIND_VPN_SERVICE|FOREGROUND_SERVICE_SYSTEM_EXEMPTED|SYSTEM_ALERT_WINDOW|QUERY_ALL_PACKAGES|PACKAGE_USAGE_STATS"
```

Expected: no output.

Confirm sensitive declarations are absent from the merged production manifest:

```powershell
Select-String -Path $Manifest -Pattern "BIND_ACCESSIBILITY_SERVICE","FocusGuardAccessibilityService","BIND_VPN_SERVICE","FamilySafetyVpnService","FOREGROUND_SERVICE_SYSTEM_EXEMPTED","systemExempted"
```

Expected: no output.

Confirm production signer:

```powershell
& $Signer verify --print-certs $Apk
```

Expected production signer SHA-256:

```text
2e97208664f2dd0777633e26a626eb972e71045934c609df4111f215d68b68e1
```

Optional source-set sanity check:

```powershell
rg -n -e BIND_ACCESSIBILITY_SERVICE -e BIND_VPN_SERVICE -e FOREGROUND_SERVICE_SYSTEM_EXEMPTED -e systemExempted -e FocusGuardAccessibilityService -e FamilySafetyVpnService -e VpnService -e AccessibilityService android/app/src
```

Expected: no output.

## Release Checklist

Before sharing a production APK:

- Keep production package name as `com.sadat.jamaattime`.
- Ensure `versionCode` is higher than the previous public release.
- Verify the APK is not debuggable.
- Verify the APK is signed with the production key.
- Verify the merged release manifest has no Accessibility/VPN service declarations.
- Verify `FOREGROUND_SERVICE_SYSTEM_EXEMPTED` is absent from the public APK.
- Install the APK fresh and as an update over the previous production-signed `com.sadat.jamaattime` build.
- Confirm Play Protect allows installation.

## Future Rules

- Never declare Accessibility, VPN, overlay, device-admin, package-query-all, install-packages, or system-exempted foreground-service capabilities anywhere in `android/app/src`.
- Public UI must not link to setup screens for services that are not declared in the APK.
- Do not use release debug-signing fallback.
- Do not publish or sideload debug builds for users.
- Do not change the production package name.
- Treat merged manifest inspection as mandatory before every release.
- Reintroducing an Accessibility- or VPN-backed feature means reopening the Play Protect risk that caused this report. Do not do it inside the public package.

## Remaining Risk

The sensitive Focus Guard/VPN code no longer exists in the tree, so no build of this project can carry those capabilities.

Users who previously installed an old debug-signed APK or a different package name (including the retired `com.sadat.jamaattime.safety` diagnostic build) may still need to uninstall/reinstall, because Android update trust depends on package name and signing key continuity.
