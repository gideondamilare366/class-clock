"use client";

import { useEffect, useMemo, useState, useSyncExternalStore } from "react";
import type { ClassSession, Course, PublishedTimetableEntry } from "../types";
import { isPushSubscriptionSupported, urlBase64ToUint8Array } from "../lib/push-subscription";
import {
  buildNativeAlarmPlans,
  hasNativeAlarmBridge,
  sendNativeAlarmCommand,
} from "../lib/native-alarm-bridge";
import {
  getClassReminderOccurrenceKey,
  getNextClassOccurrence,
  isClassReminderDue,
  type ReminderClass,
} from "../lib/class-reminders";

function subscribeToNativeBridge(): () => void {
  return () => undefined;
}

function getNativeBridgeSnapshot(): boolean {
  return hasNativeAlarmBridge();
}

function getServerNativeBridgeSnapshot(): boolean {
  return false;
}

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
  const [nativeExactAlarmAccess, setNativeExactAlarmAccess] = useState<boolean | null>(null);
  const [nativePlatform, setNativePlatform] = useState<"android" | "ios" | null>(null);
  const nativeAlarms = useSyncExternalStore(
    subscribeToNativeBridge,
    getNativeBridgeSnapshot,
    getServerNativeBridgeSnapshot,
  );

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
    if (!enabled || !hasNativeAlarmBridge()) return;
    if (entries.length === 0) return;
    let active = true;
    const syncNativeAlarms = () => {
      const plans = buildNativeAlarmPlans(entries, new Date(), Intl.DateTimeFormat().resolvedOptions().timeZone);
      void sendNativeAlarmCommand("schedule", plans)
        .then((result) => {
          if (!active) return;
          const platform = result.platform ?? "android";
          setNativePlatform(platform);
          setNativeExactAlarmAccess(result.exactAlarmAccess ?? false);
          setMessage(`${platform === "ios" ? "iPhone" : "Android"} has scheduled ${result.scheduled ?? plans.length} upcoming class reminders. ${platform === "ios" ? "Delivery follows iOS notification settings." : result.exactAlarmAccess ? "Precise alarm access is enabled." : "Android may delay alarms until precise alarm access is enabled."}`);
        })
        .catch((error: unknown) => {
          if (active) setMessage(error instanceof Error ? error.message : "The device could not refresh your class reminders.");
        });
    };
    syncNativeAlarms();
    window.addEventListener("focus", syncNativeAlarms);
    return () => {
      active = false;
      window.removeEventListener("focus", syncNativeAlarms);
    };
  }, [enabled, entries]);

  useEffect(() => {
    if (!enabled || hasNativeAlarmBridge() || permission !== "granted" || !("serviceWorker" in navigator)) return;
    let active = true;
    void navigator.serviceWorker.ready.then(async (registration) => {
      if (!active || !("pushManager" in registration)) return;
      const subscription = await registration.pushManager.getSubscription();
      if (!subscription || !active) return;
      await fetch("/api/class-reminders", {
        method: "POST",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify({ timeZone: Intl.DateTimeFormat().resolvedOptions().timeZone }),
      });
    }).catch(() => undefined);
    return () => { active = false; };
  }, [enabled, permission]);

  useEffect(() => {
    if (!enabled || hasNativeAlarmBridge() || permission !== "granted" || reminderClasses.length === 0) return;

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
            requireInteraction: true,
            silent: false,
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
    if (enabled && hasNativeAlarmBridge()) {
      try {
        await sendNativeAlarmCommand("disable");
        window.localStorage.removeItem(PREFERENCE_KEY);
        window.dispatchEvent(new Event(PREFERENCE_CHANGE_EVENT));
        setMessage("Native class reminders are disabled and all scheduled notifications were cancelled.");
      } catch (error) {
        setMessage(error instanceof Error ? error.message : "The device could not disable class reminders.");
      }
      return;
    }

    if (enabled) {
      try {
        if ("serviceWorker" in navigator) {
          const registration = await navigator.serviceWorker.ready;
          if ("pushManager" in registration) {
            const subscription = await registration.pushManager.getSubscription();
            if (subscription) {
              const response = await fetch("/api/push-subscriptions", {
                method: "DELETE",
                headers: { "Content-Type": "application/json" },
                body: JSON.stringify({ endpoint: subscription.endpoint }),
              });
              if (!response.ok) throw new Error("Subscription removal failed.");
              await subscription.unsubscribe();
            }
          }
        }
        window.localStorage.removeItem(PREFERENCE_KEY);
        window.dispatchEvent(new Event(PREFERENCE_CHANGE_EVENT));
        setMessage("Class reminders are turned off on this device.");
      } catch {
        setMessage("The device reminder could not be fully disabled. Check your connection and try again.");
      }
      return;
    }

    if (hasNativeAlarmBridge()) {
      if (entries.length === 0) {
        setMessage("Your published, verified timetable is required before native class reminders can be enabled.");
        return;
      }
      try {
        const plans = buildNativeAlarmPlans(entries, new Date(), Intl.DateTimeFormat().resolvedOptions().timeZone);
        const result = await sendNativeAlarmCommand("schedule", plans);
        window.localStorage.setItem(PREFERENCE_KEY, "true");
        window.dispatchEvent(new Event(PREFERENCE_CHANGE_EVENT));
        const platform = result.platform ?? "android";
        setNativePlatform(platform);
        setNativeExactAlarmAccess(result.exactAlarmAccess ?? false);
        setMessage(`${platform === "ios" ? "iPhone" : "Android"} scheduled ${result.scheduled ?? plans.length} upcoming class reminders. ${platform === "ios" ? "Delivery follows iOS notification settings." : result.exactAlarmAccess ? "Precise alarms are enabled." : "Enable precise alarm access in Android settings for the most reliable delivery."}`);
      } catch (error) {
        setMessage(error instanceof Error ? error.message : "The device could not enable class reminders.");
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

      const publicKey = process.env.NEXT_PUBLIC_VAPID_PUBLIC_KEY;
      if (publicKey && isPushSubscriptionSupported()) {
        const registration = await navigator.serviceWorker.ready;
        const subscription = await registration.pushManager.getSubscription() ??
          await registration.pushManager.subscribe({
            userVisibleOnly: true,
            applicationServerKey: urlBase64ToUint8Array(publicKey) as BufferSource,
          });
        const response = await fetch("/api/push-subscriptions", {
          method: "POST",
          headers: { "Content-Type": "application/json" },
          body: JSON.stringify(subscription.toJSON()),
        });
        if (!response.ok) throw new Error("Device subscription could not be saved.");
        const scheduleResponse = await fetch("/api/class-reminders", {
          method: "POST",
          headers: { "Content-Type": "application/json" },
          body: JSON.stringify({ timeZone: Intl.DateTimeFormat().resolvedOptions().timeZone }),
        });
        if (!scheduleResponse.ok) throw new Error("The timetable reminders could not be scheduled.");
        const scheduleResult = await scheduleResponse.json() as { scheduled?: number };
        setMessage(`This device is registered. ${scheduleResult.scheduled ?? 0} upcoming class reminders were queued; the server scheduler must be active for closed-app delivery.`);
      } else {
        setMessage("Only while-open reminders are available on this deployment. Background push is not configured yet.");
      }

      window.localStorage.setItem(PREFERENCE_KEY, "true");
      window.dispatchEvent(new Event(PREFERENCE_CHANGE_EVENT));
    } catch {
      setMessage("Notifications could not be enabled. Check browser permission and try again.");
    }
  }

  const unavailable = !nativeAlarms && (permission === "unsupported" || permission === "denied");
  const nextLabel = nextClass ? formatDateTime(nextClass.startAt) : "No classes found in your timetable.";

  return (
    <section className="class-reminder-panel" aria-labelledby="class-reminder-title" hidden={hidden}>
      <div className="class-reminder-copy">
        <p className="eyebrow">30-MINUTE CLASS ALERT</p>
        <h2 id="class-reminder-title">Class reminders</h2>
        <p>Get a notification 30 minutes before your next scheduled class.</p>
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
        {nativeAlarms && enabled && nativePlatform !== "ios" && nativeExactAlarmAccess === false ? (
          <button
            className="button button-secondary"
            type="button"
            onClick={() => {
              void sendNativeAlarmCommand("request_exact_alarm")
                .then((result) => {
                  setNativeExactAlarmAccess(result.exactAlarmAccess ?? false);
                  setMessage("Return to Class Clock after enabling Alarms & reminders. Your schedule will then be refreshed.");
                })
                .catch((error: unknown) => setMessage(error instanceof Error ? error.message : "Android settings could not be opened."));
            }}
          >
            Enable precise alarms
          </button>
        ) : null}
        <p className="class-reminder-limit">
          {nativeAlarms
            ? nativePlatform === "ios"
              ? "iPhone schedules local notifications for upcoming verified classes. iOS queues up to 64 at a time; notifications follow Focus, sound and permission settings. Timetable changes sync when Class Clock is opened."
              : nativePlatform === "android"
                ? "Android stores the next 14 days of verified classes on this device and uses native alarms when the app is closed. Timetable changes sync when Class Clock is opened; Android battery settings and alarm permissions still apply."
                : "Class Clock is checking native reminder support on this device."
            : "While-open reminders are checked by Class Clock. Closed-app alerts require device push registration and an active server scheduler; browser and device power settings can still affect delivery."}
        </p>
        {message || (nativeAlarms && enabled && entries.length === 0) ? (
          <p className="class-reminder-message" role="status" aria-live="polite">
            {message || "Native class alarms need your published, verified timetable. Personal timetable entries are not used for academic alarms."}
          </p>
        ) : null}
      </div>
    </section>
  );
}
