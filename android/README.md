# Class Clock Android

A native Android companion for the Student application. It uses the existing Gideon-owned Supabase project and authenticated student session. It does not create a backend, use service-role credentials, or replace either Next.js application.

## Alarm behaviour

- Email/password sign-in uses Supabase Auth. Session tokens are encrypted with an AES-GCM key held by Android Keystore.
- The build must be configured with the already-provisioned FUADSI institution UUID. Membership lookup is explicitly institution-scoped; the app never guesses which institution a multi-institution user intends to use.
- Reminder sync is rejected unless the signed-in user has an active Student membership, verified matric status, department and academic level.
- Only active classes/courses in the student's department and level, from published timetables in the current academic session, are scheduled.
- The app calculates the next 14 days in the phone's IANA timezone, 30 minutes before class.
- Reminder plans are stored in Room. Android AlarmManager owns the scheduled events, so a synced reminder does not depend on the app process, browser, push provider or an internet connection at delivery time.
- With Android "Alarms & reminders" special access, the app uses exact-and-idle-allowed alarms. Without it, the app falls back to inexact idle-allowed alarms and tells the student that timing is weaker.
- A high-importance notification channel uses the device's default alarm sound and a vibration pattern. Students can change or mute that channel in Android settings. Notifications offer Snooze (10 minutes) and Dismiss.
- A 12-hour WorkManager task refreshes the timetable when network access is available. A reboot/time/timezone/exact-permission receiver re-registers stored alarms and requests a refresh when needed.

## Build

Use Android Studio, JDK 17 and Android SDK 36. Generate a Gradle wrapper with the Android Studio/Gradle installation, then run:

    gradle :app:assembleDebug

Pass these Gradle properties from an untracked user-level gradle.properties file or local build configuration:

    CLASS_CLOCK_SUPABASE_URL=https://mcpaofxjxtardiqiajvr.supabase.co
    CLASS_CLOCK_SUPABASE_PUBLISHABLE_KEY=<project publishable key>
    CLASS_CLOCK_INSTITUTION_ID=<provisioned FUADSI institution UUID>

The institution UUID must be the verified, owner-provisioned FUADSI institution row. Do not invent it. The publishable key is safe to embed in a mobile app. Never embed a Supabase secret key, legacy service-role JWT, database password or VAPID private key.

## Deliberate platform limits

- Native sign-in currently supports email/password. Google sign-in and account registration remain in the existing Student web app.
- The app does not request USE_FULL_SCREEN_INTENT. Android 14+ and Google Play limit full-screen intents to apps whose qualifying core function is alarms or calls. Class Clock reminders use high-priority alarm-category notifications instead of bypassing the lock screen.
- Android still controls exact-alarm special access, notification permission, channel sound, volume, Do Not Disturb and battery restrictions. Delivery cannot be guaranteed after a force-stop, notification disablement or restrictive OEM battery management.
- The current implementation schedules locally and complements rather than replaces the existing Web Push system.

## Privacy

The app stores the minimum timetable details needed for offline alarms and an encrypted Auth session. It does not collect location, contacts, usage statistics, message contents or device activity.
