# Class Clock Android

The Android app is a native shell for the existing Student PWA. Students keep the same Class Clock interface and authenticate through the existing web application. A narrowly scoped AndroidX WebKit message bridge adds native local alarms without exposing Supabase credentials or accepting arbitrary native commands.

## Architecture

- The Student PWA remains the UI and authentication surface.
- The PWA loads its verified, published timetable through the existing authenticated `/api/student-timetable` route.
- When the student enables reminders inside the PWA, it sends only the next 14 days of verified timetable occurrences to the Android bridge.
- The bridge is available only to the configured HTTPS app origin and main frame. External navigation is blocked by default. The bridge accepts only typed schedule/disable/exact-alarm commands.
- Android validates every plan, stores it locally in Room and schedules it with AlarmManager. The app does not trust a client-supplied role, institution, class scope or arbitrary URL.
- Exact access uses `AlarmManager.setAlarmClock()`. If the student has not granted Alarms & reminders access, the app falls back to an inexact idle-allowed alarm and reports that limitation.
- A native media-playback foreground service plays the alarm sound until Snooze or Dismiss. Reboot, time and timezone changes restore locally stored alarms.
- Timetable changes are synchronized when the student opens or returns to Class Clock. A background refresh cannot rely on an expired WebView session, so this implementation does not pretend it can silently refresh authenticated data while the app is closed.

## Build configuration

Use Android Studio, JDK 17 and Android SDK 36. Build with:

    gradle :app:testDebugUnitTest :app:assembleDebug

Set the following Gradle property in an untracked user-level `~/.gradle/gradle.properties` file or local build configuration:

    CLASS_CLOCK_WEB_URL=https://<verified-student-app-domain>
    CLASS_CLOCK_SUPABASE_URL=https://<existing-project-ref>.supabase.co

The URL must be the real HTTPS Student PWA origin. Do not guess a production domain. The app refuses to load HTTP, file URLs, credentials in URLs or unconfigured origins. The CI build intentionally compiles with an empty URL and displays a setup message; it does not invent a deployment address.

The Supabase URL is used only to allow the exact OAuth callback host; the Android shell does not receive a Supabase publishable key, service-role key, database password, VAPID private key or other privileged credential. The secure bridge remains exposed only to the Student PWA origin, not to Google or Supabase pages.

## Permissions and platform limits

- Android 13+ notification permission is requested when the student enables native alarms.
- Exact-alarm access is optional but strongly recommended for reliable timing. The PWA exposes a direct Android settings action when access is missing.
- Notifications, alarm volume, Do Not Disturb, manufacturer battery controls and force-stop behaviour remain controlled by Android. No app can guarantee delivery after the user force-stops it or disables notifications.
- The app does not request `USE_FULL_SCREEN_INTENT`; Google Play restricts that permission to qualifying alarm/calling apps.
- Google OAuth redirects and all alarm behaviour still require physical-device verification with the actual Student PWA domain and Android System WebView version.

## Verification still required before release

1. Set `CLASS_CLOCK_WEB_URL` to the verified Student PWA domain.
2. Build and install the APK on a real Android device.
3. Verify email/password and Google sign-in, notification permission, exact-alarm settings, screen-off playback, Snooze, Dismiss, reboot recovery, timezone changes and manufacturer battery restrictions.
4. Confirm timetable updates replace old alarms and disabling reminders cancels every pending alarm.

A green CI build verifies compilation and unit tests. It is not a substitute for these device checks.
