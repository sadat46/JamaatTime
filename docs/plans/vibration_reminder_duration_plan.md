# Optional Vibration Reminder Duration Plan

## Summary

Add an optional notification setting for users who keep their phone in vibration mode. The feature stays off by default and, when enabled, lets the user choose a predefined vibration duration: 3 seconds, 5 seconds, or 7 seconds.

## Key Changes

- Add settings storage in `SettingsService`:
  - `vibration_reminder_enabled`, default `false`.
  - `vibration_reminder_duration_seconds`, default `3`.
  - Clamp duration to allowed values: `3`, `5`, `7`.
- Add a `Vibration reminders` row under the Notifications settings page.
- Tapping the row opens a dedicated vibration control page.
- The page contains a main toggle and duration selector.
- The duration selector is disabled while the feature is off.
- Apply the setting only to:
  - Prayer reminder notifications.
  - Jamaat reminder notifications.
  - Tahajjud end / Fajr start notification.
- Preserve existing notification behavior when the feature is off.

## Notification Implementation

- Do not modify or delete existing notification channels.
- Add duration-specific Android notification channel IDs instead of mutating existing channels, because Android channel behavior is user-controlled after creation.
- Keep silent mode silent:
  - If prayer or Jamaat sound mode is silent, do not enable vibration through this feature.
- Keep Fajr voice controlled by its existing toggle:
  - If Fajr voice notification is off, no Fajr notification should be scheduled.
  - If it is on and vibration reminders are enabled, use the selected vibration duration with the Fajr voice channel variant.
- After the vibration setting changes, trigger the existing notification reschedule path so pending notifications use the correct channel going forward.

## Test Plan

- Add or update `SettingsService` tests:
  - Default vibration reminder is off.
  - Default duration is 3 seconds.
  - Only 3, 5, or 7 seconds are persisted or returned.
- Add or update notification channel tests:
  - Existing channel IDs remain unchanged.
  - Vibration channels map correctly for 3, 5, and 7 seconds.
  - Silent sound mode still disables vibration.
- Add scheduler or gateway tests where practical:
  - Prayer reminder uses the normal channel when the feature is off.
  - Prayer and Jamaat reminders use a duration channel when enabled.
  - Fajr voice remains canceled when its toggle is off.
- Run after implementation:
  - `flutter analyze`.
  - `flutter test`.
  - `flutter build apk --release`.

## Assumptions

- Maximum vibration duration is 7 seconds; no 10-12 second option.
- The setting affects Android notification vibration only.
- The setting does not change the existing Auto vibration mode that switches the phone ringer around Jamaat time.
- No new dependency is needed.
- No prayer time, Jamaat sync, widget, Firebase, or admin logic should be changed.
