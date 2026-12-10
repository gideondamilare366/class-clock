# Class Clock iOS

The iOS application is a native Swift shell around the existing Student PWA. It keeps the same web interface, Supabase Auth session flow and shared backend. The native layer adds local notification scheduling; it does not create a second account system or connect directly to privileged Supabase APIs.

## Architecture

- ClassClockWebViewController hosts only the configured HTTPS Student PWA origin.
- A WKWebView message bridge exposes the same typed window.ClassClockNative contract used by the Android companion.
- The bridge accepts only schedule, disable and request_exact_alarm commands from the main frame at the exact configured app origin.
- Reminder plans are validated again in Swift against the timetable entry UUID, identifier, 30-minute lead time, timezone, local date/time and 14-day horizon.
- UNUserNotificationCenter schedules local notifications. The next 64 upcoming notifications are queued because iOS limits an app to 64 pending local notification requests.
- The app refreshes stored reminders when it becomes active. The Student PWA also resynchronizes the schedule when the user returns to it.
- Notifications provide Snooze (10 minutes) and Dismiss actions. Sound and presentation remain controlled by iOS notification settings.

## Build

Requires Xcode 16 or later and an iOS 16.4+ deployment target.

    swift test --package-path ios/ClassClockCore
    xcodebuild -project ios/ClassClock.xcodeproj -scheme ClassClock -sdk iphonesimulator -configuration Debug CODE_SIGNING_ALLOWED=NO build

Set these Xcode build settings in a local, untracked .xcconfig file or through the build command:

- CLASS_CLOCK_WEB_URL: the verified HTTPS Student PWA origin.
- CLASS_CLOCK_SUPABASE_URL: Gideon's existing Supabase project URL, used only to allowlist the OAuth host.

Never put Supabase secrets or service-role credentials in the iOS app. The app uses the PWA's authenticated server routes and the same backend.

## Platform limits and release checks

- iOS local notifications are not unrestricted alarm-clock APIs. They cannot override Focus, Do Not Disturb, notification settings, silent mode policies or user revocation.
- Only 64 upcoming notifications are queued at once. The app refreshes the queue when reopened; reminders beyond that window are not guaranteed while the app stays closed.
- iOS does not expose Android's exact-alarm permission. The app does not request unrelated permissions or claim second-level delivery guarantees.
- Google OAuth inside an embedded WKWebView may be restricted by Google's embedded-browser policy. Email/password and Google sign-in must both be tested on a physical iPhone; if Google blocks the embedded flow, the OAuth journey needs a dedicated ASWebAuthenticationSession integration.
- Physical-device checks remain required for permission denial/regrant, notifications while locked, Snooze/Dismiss, timetable replacement, offline operation after scheduling, timezone changes, and iOS Focus/notification settings.

A successful simulator build is not proof of App Store readiness or physical notification delivery.
