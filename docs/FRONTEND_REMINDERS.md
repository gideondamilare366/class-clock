# Class Clock frontend reminders

## User behavior

- Students can explicitly enable or disable class reminders from the Student overview.
- Permission is requested only after the student selects **Enable reminders**.
- The next reminder is calculated from the published timetable. If no published timetable entries are available, the personal timetable is used.
- A notification is due 30 minutes before the next class start, using the device's local timezone.
- A per-class, per-date key prevents the same reminder from being displayed repeatedly after rerenders or route changes.
- Selecting a notification returns the user to Class Clock.

## Browser and delivery boundary

The Student app checks the schedule while the authenticated workspace is open. The existing service worker displays a persistent system notification, which is suitable for supported mobile browsers.

This is not a guaranteed background alarm. Closing the app stops the page-side schedule checks, and browser/device power management may delay checks while backgrounded. Reliable closed-app reminders require a separately configured push-delivery path and server-side scheduling. The frontend must not describe this implementation as a guaranteed alarm.

## Privacy and security

- No new student profile fields, database tables, migrations, API routes, or privileged credentials are introduced.
- The reminder preference and duplicate-suppression keys are stored locally on the student's device.
- Timetable details are derived from the same authenticated timetable data already returned to the Student app.
- Notification permission is opt-in and controlled by the browser.
- No notification is sent to an external provider by this frontend feature.

## Verification

Pure scheduling logic is covered by Vitest for weekday rollover, same-day upcoming classes, past classes, invalid timetable values, reminder-window boundaries, and stable occurrence keys.
