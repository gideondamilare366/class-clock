"use client";

import { useEffect, useMemo, useState, useSyncExternalStore } from "react";
import type { ClassSession, Course, PublishedTimetableEntry } from "../types";
import {
  getClassReminderOccurrenceKey,
  getNextClassOccurrence,
  isClassReminderDue,
  type ReminderClass,
} from "../lib/class-reminders";

const PREFERENCE_KEY = "class-clock.class-reminders.enabled.v1";
const PREFERENCE_CHANGE_EVENT = "class-clock:reminder-preference-change";

function subscribeToReminderPreference(onChange: () => void): () => void {
  window.addEventListener("storage", onChange);
  window.addEventListener(PREFERENCE_CHANGE_EVENT, onChange);
  return () => {
    window.removeEventListener("storage", onChange);
    window.removeEventListener(PREFERENCE_CHANGE_EVENT, onChange);
  };
}

function getReminderPreferenceSnapshot(): boolean {
  try {
    return window.localStorage.getItem(PREFERENCE_KEY) === "true";
  } catch {
    return false;
  }
}

function getServerReminderPreferenceSnapshot(): boolean {
  return false;
}

function subscribeToNotificationPermission(onChange: () => void): () => void {
  if (!("Notification" in window) || !navigator.permissions?.query) return () => undefined;

  let active = true;
  let permissionStatus: PermissionStatus | null = null;
  void navigator.permissions.query({ name: "notifications" as PermissionName }).then((status) => {
    if (!active) return;
    permissionStatus = status;
    permissionStatus.addEventListener("change", onChange);
    onChange();
  }).catch(() => undefined);

  return () => {
    active = false;
    permissionStatus?.removeEventListener("change", onChange);
  };
}

function getNotificationPermissionSnapshot(): NotificationPermission | "unsupported" {
  return "Notification" in window ? Notification.permission : "unsupported";
}

function getServerNotificationPermissionSnapshot(): NotificationPermission | "unsupported" {
  return "default";
}

function formatTime(date: Date): string {
  return new Intl.DateTimeFormat("en-NG", {
    hour: "numeric",
    minute: "2-digit",
  }).format(date);
}

function formatDateTime(date: Date): string {
  return new Intl.DateTimeFormat("en-NG", {
    weekday: "long",
    day: "numeric",
    month: "short",
    hour: "numeric",
    minute: "2-digit",
  }).format(date);
}

export function ClassReminderPanel({
  entries,
  sessions,
  courses,
  now,
  hidden = false,
}: {
  entries: PublishedTimetableEntry[];
  sessions: ClassSession[];
  courses: Course[];
  now: number;
  hidden?: boolean;
}) {
  const enabled = useSyncExternalStore(
    subscribeToReminderPreference,
    getReminderPreferenceSnapshot,
    getServerReminderPreferenceSnapshot,
  );
  const permission = useSyncExternalStore(
    subscribeToNotificationPermission,
    getNotificationPermissionSnapshot,
    getServerNotificationPermissionSnapshot,
  );
  const [message, setMessage] = useState("");

  const reminderClasses = useMemo<ReminderClass[]>(() => {
    if (entries.length > 0) {
      return entries.map((entry) => ({
        id: entry.id,
        courseCode: entry.courseCode,
        courseTitle: entry.courseTitle,
        weekday: entry.dayOfWeek,
        startsAt: entry.startsAt,
        venue: entry.venue,
      }));
    }

    const courseById = new Map(courses.map((course) => [course.id, course]));
    return sessions.map((session) => {
      const course = courseById.get(session.courseId);
      return {
        id: session.id,
        courseCode: course?.code ?? "Class",
        courseTitle: course?.title ?? "Scheduled class",
        weekday: session.weekday === 7 ? 0 : session.weekday,
        startsAt: session.startTime,
        venue: session.room,
      };
    });
  }, [courses, entries, sessions]);

  const nextClass = useMemo(
    () => getNextClassOccurrence(reminderClasses, new Date(now)),
    [now, reminderClasses],
  );

  useEffect(() => {
    if (!enabled || permission !== "granted" || reminderClasses.length === 0) return;

    let checking = false;
    async function checkForReminder() {
      if (checking) return;
      checking = true;

      try {
        const current = new Date();
        const occurrence = getNextClassOccurrence(reminderClasses, current);
        if (!occurrence || !isClassReminderDue(occurrence, current)) return;

        const occurrenceKey = getClassReminderOccurrenceKey(occurrence);
        if (window.localStorage.getItem(occurrenceKey) === "sent") return;
        if (!("serviceWorker" in navigator)) {
          setMessage("This browser cannot display persistent class notifications.");
          return;
        }

        const registration = await navigator.serviceWorker.ready;
        await registration.showNotification(
          `Class in 30 minutes: ${occurrence.courseCode}`,
          {
            body: `${occurrence.courseTitle} starts at ${formatTime(occurrence.startAt)}${occurrence.venue ? ` · ${occurrence.venue}` : ""}.`,
            icon: "/icons/class-clock-192.png",
            badge: "/icons/class-clock-192.png",
            tag: occurrenceKey,
            data: { url: "/" },
          },
        );
        window.localStorage.setItem(occurrenceKey, "sent");
      } catch {
        setMessage("A class reminder could not be displayed. Check the browser's notification settings.");
      } finally {
        checking = false;
      }
    }

    void checkForReminder();
    const intervalId = window.setInterval(() => void checkForReminder(), 30_000);
    return () => window.clearInterval(intervalId);
  }, [enabled, permission, reminderClasses]);

  async function toggleReminders() {
    if (enabled) {
      try {
        window.localStorage.removeItem(PREFERENCE_KEY);
        window.dispatchEvent(new Event(PREFERENCE_CHANGE_EVENT));
        setMessage("Class reminders are turned off.");
      } catch {
        setMessage("The reminder preference could not be updated in this browser.");
      }
      return;
    }

    if (!window.isSecureContext) {
      setMessage("Browser notifications require a secure HTTPS connection.");
      return;
    }

    if (!("Notification" in window)) {
      setMessage("This browser does not support system notifications.");
      return;
    }

    try {
      const nextPermission = await Notification.requestPermission();
      if (nextPermission !== "granted") {
        setMessage(nextPermission === "denied"
          ? "Notifications are blocked. Allow them for Class Clock in your browser settings."
          : "Notification permission was not granted.");
        return;
      }

      window.localStorage.setItem(PREFERENCE_KEY, "true");
      window.dispatchEvent(new Event(PREFERENCE_CHANGE_EVENT));
      setMessage("Class reminders are enabled on this device.");
    } catch {
      setMessage("Notification permission could not be requested in this browser.");
    }
  }

  const unavailable = permission === "unsupported" || permission === "denied";
  const nextLabel = nextClass ? formatDateTime(nextClass.startAt) : "No classes found in your timetable.";

  return (
    <section className="class-reminder-panel" aria-labelledby="class-reminder-title" hidden={hidden}>
      <div className="class-reminder-copy">
        <p className="eyebrow">30-MINUTE CLASS ALERT</p>
        <h2 id="class-reminder-title">Class reminders</h2>
        <p>Get a notification before your next scheduled class.</p>
        <div className="class-reminder-next">
          <span>Next class</span>
          <strong>{nextClass ? `${nextClass.courseCode} · ${nextLabel}` : nextLabel}</strong>
        </div>
      </div>
      <div className="class-reminder-actions">
        <button
          className={enabled ? "button button-secondary" : "button button-primary"}
          type="button"
          onClick={() => void toggleReminders()}
          disabled={unavailable && !enabled}
        >
          {enabled ? "Turn reminders off" : "Enable reminders"}
        </button>
        <p className="class-reminder-limit">
          Reminders are checked while Class Clock is open. Closing the app stops checks; reliable closed-app alarms need push delivery, which is not enabled yet.
        </p>
        {message ? <p className="class-reminder-message" role="status" aria-live="polite">{message}</p> : null}
      </div>
    </section>
  );
}
