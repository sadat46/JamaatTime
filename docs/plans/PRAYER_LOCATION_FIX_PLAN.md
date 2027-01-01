# Prayer Location vs Jamaat Location Fix Plan

## Summary

The current app couples Prayer Time location and Jamaat/Mosque location through the same city state. A user can fetch GPS/current location for prayer times, but the app still keeps Jamaat tied to `selected_city`, which defaults to `Savar Cantt` on a fresh install or when no city has been saved.

Target architecture:

- Prayer Time location can be GPS/current location or a manually selected city.
- Jamaat/Mosque location is a separate user-selected mosque/server location or Local Mosque Jamaat Time.
- Local Mosque Jamaat Time resolves from read-only bundled defaults in `assets/data/local.csv` plus user-edited local-device overrides.
- Local Mosque Jamaat Time must stay completely separate from server/admin Jamaat data.
- GPS/current location must never silently overwrite Jamaat/Mosque selection.
- Missing server Jamaat data must not silently fall back to Savar.

## Current Root Cause

- `AppConstants.defaultCity` is hardcoded as `Savar Cantt`.
- `HomeController._resolveStartupState()` uses `savedCity ?? AppConstants.defaultCity`.
- `HomeController._selectedCity` is used for both manual prayer city and server Jamaat city.
- `LocationConfig` combines prayer coordinates, calculation method, and `jamaatSource`.
- Bangladesh GPS handling stores `last_latitude` / `last_longitude` but does not enter persistent GPS mode when the current config is already Bangladesh.
- Widget background refresh also uses `savedCity ?? AppConstants.defaultCity`.
- Jamaat notification cache is keyed by date only, so stale Jamaat times can survive across source/location changes.

Observed effect:

- Fresh install defaults to Savar.
- GPS can make prayer times use Jhenaidah coordinates during the session.
- Jamaat remains tied to `_selectedCity`, commonly Savar.
- On restart, if `is_gps_mode` was not set, startup ignores saved GPS coordinates and returns to `selected_city` or Savar.

## Phase 1: Separate Prayer And Jamaat State

Introduce independent persisted state for Prayer Time location and Jamaat/Mosque location.

Prayer location storage:

- `prayer_location_mode`: `gps` or `manual_city`
- `prayer_city`: selected manual prayer city, nullable in GPS mode
- `prayer_latitude`
- `prayer_longitude`
- `prayer_location_name`
- `prayer_timezone`, if needed

Jamaat location storage:

- `jamaat_source`: `server_mosque`, `local`, or `none`
- `jamaat_city`: server Jamaat city/cantonment, nullable for local/none
- `jamaat_mosque_id`, if server data later becomes mosque-specific
- `jamaat_location_name`
- `local_jamaat_overrides`: user-edited local times keyed by `YYYY-MM-DD`, used only when `jamaat_source == local`

Implementation rules:

- Prayer calculation reads only prayer location state.
- Jamaat fetch/reminders/widgets read only Jamaat state.
- Keep existing keys as migration input only.
- Do not let GPS write `jamaat_city` or `jamaat_source`.
- Do not let server/admin Jamaat writes modify Local Mosque Jamaat data.
- Do not let Local Mosque overrides write to Firebase or server/admin Jamaat data.

## Phase 2: Remove Silent Savar Fallback

Replace user-facing `savedCity ?? AppConstants.defaultCity` fallback with an explicit unset state.

Expected behavior:

- Fresh install has no Jamaat/Mosque selected.
- Home Jamaat column shows Select Mosque or Local Jamaat Time state.
- Missing server Jamaat data shows no server data state.
- Savar is selected only if the user explicitly chooses Savar or a migration confirms it was intentional.

Keep `AppConstants.defaultCity` only for legacy/admin/test fallback where unavoidable. Do not use it to choose the user's Jamaat location.

## Phase 3: Add First-Run Setup

Add a setup path when required location state is missing.

Prayer setup:

- Ask for GPS/current location or manual city.
- GPS mode should persist for Bangladesh locations too.
- Manual prayer city should not imply Jamaat city.

Jamaat setup:

- Ask for official mosque/server location or Local Mosque Jamaat Time.
- Do not silently choose Local Mosque or Savar on fresh install.
- If the user chooses Local Mosque, activate the local source and use `assets/data/local.csv` as the bundled default schedule.
- Do not copy the full CSV into local storage; save only user-edited overrides.
- If server location has no data for today, do not fall back to Savar.
- Show a clear empty state and allow Local Mosque Jamaat Time.

## Phase 4: Add Local Mosque Jamaat Time

Add a Local Mosque Jamaat resolver independent of prayer location and independent of server/admin Jamaat data.

Suggested model:

- source: `local`
- default schedule asset: `assets/data/local.csv`, read-only
- local storage contains only user-edited overrides
- date key: `YYYY-MM-DD`
- editable times: fajr, dhuhr, asr, isha
- maghrib: calculated, not edited from the local CSV/settings page
- effective Local Mosque time: local override first, bundled CSV default second

Rules:

- `assets/data/local.csv` is bundled default data; app updates may improve defaults for dates the user has not edited.
- User-edited Local Mosque overrides are saved only on the user's device.
- User-edited Local Mosque overrides never upload to Firebase and never use the admin panel write path.
- Admin/server Jamaat updates never change Local Mosque overrides.
- Settings must allow the user to edit Local Mosque Jamaat times by selected date.
- Settings edits validate `HH:mm` or `hh:mm AM/PM`, then save as `HH:mm`.
- Settings should allow removing a date override later, returning that date to the bundled CSV default.
- Effective Local Mosque Jamaat times drive Jamaat table column, Jamaat reminders, auto vibration, and widget Jamaat epochs when `jamaat_source == local`.
- Local Mosque Jamaat time should not affect prayer start times, sunrise, sunset, forbidden times, Sahri, or Iftar.
- Missing local data means no override and no CSV default for that date; show a clear empty/edit state, not server data or Savar fallback.

## Phase 5: Update Notifications And Widget

Notifications:

- Prayer reminders use prayer times calculated from prayer location.
- Jamaat reminders use Jamaat source only.
- Local Mosque mode schedules Jamaat reminders from effective local times: local override first, bundled CSV default second.
- Server Mosque mode schedules Jamaat reminders from server/admin Jamaat data only.
- `JamaatScheduleCache` should be keyed by date plus Jamaat source/location, not date only.
- Clear or namespace stale Jamaat cache when Jamaat source/location changes.

Widget:

- Prayer display uses prayer location and prayer calculation.
- Jamaat display uses Jamaat source/location.
- Local Mosque mode writes widget Jamaat epochs from effective local times: local override first, bundled CSV default second.
- Widget location label should not imply the Jamaat mosque if the two differ.
- Background callback must not use Savar as implicit default.

## Likely Files To Modify Later

- `lib/screens/home/home_controller.dart`
- `lib/screens/home/widgets/home_header.dart`
- `lib/models/location_config.dart`
- `lib/services/location_config_service.dart`
- `lib/services/jamaat_service.dart`
- `lib/services/prayer_time_cache.dart`
- `lib/services/notifications/reminders/jamaat_schedule_cache.dart`
- `lib/screens/home/services/home_notification_scheduler.dart`
- `lib/screens/home/services/home_widget_sync.dart`
- `lib/services/widget_service.dart`
- `lib/screens/settings_screen.dart`
- New Local Mosque Jamaat storage/service/page files

## Manual Test Checklist

- Fresh install: no silent Savar Jamaat selection.
- Fresh install: user is asked to choose Server Mosque or Local Mosque Jamaat.
- GPS location Jhenaidah: prayer times use Jhenaidah.
- GPS location Jhenaidah with selected mosque Savar: prayer remains Jhenaidah, Jamaat remains Savar.
- Selected mosque Local: Jamaat uses bundled `assets/data/local.csv` defaults when no override exists.
- Local Mosque date edit saves only that date's local override.
- Local Mosque edit in Settings persists after app restart.
- Removing/resetting a Local Mosque override returns that date to the bundled CSV default.
- Local Mosque override never changes Firebase/server/admin Jamaat data.
- Server/admin Jamaat edit never changes Local Mosque overrides.
- Missing server Jamaat time: app shows no server data / select local option, not Savar.
- Missing local date: app shows no local data / edit option, not server data or Savar.
- App refresh: does not overwrite selected mosque.
- App restart: prayer location and Jamaat selection persist independently.
- Notification reschedule: prayer reminders use prayer location; Jamaat reminders use Jamaat source.
- Widget refresh: prayer values use prayer location; Jamaat values use Jamaat source.

## Acceptance Criteria

- Prayer GPS/current location never writes or replaces Jamaat/Mosque location.
- Jamaat/Mosque selection never changes prayer GPS/manual location.
- Savar appears only when explicitly selected by the user or intentionally migrated.
- Missing server Jamaat data produces an empty/select/local state, not a fallback city.
- Local Mosque mode uses `assets/data/local.csv` as bundled read-only defaults.
- Local Mosque user edits are stored as local-device overrides only.
- Effective Local Mosque times resolve local override first, then bundled CSV default.
- Local Mosque overrides remain separate from server/admin Jamaat data.
- Settings can edit Local Mosque Jamaat times by date.
- Local Mosque mode uses effective local data for home, notifications, auto vibration, and widget.
- Notifications and widgets remain reliable after source separation.
