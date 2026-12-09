import type { PublishedTimetableEntry } from "../types";

export type NativeAlarmPlan = {
  id: string;
  entryId: string;
  courseCode: string;
  courseTitle: string;
  venue: string | null;
  startsAtEpochMillis: number;
  remindAtEpochMillis: number;
  localDate: string;
  localStartTime: string;
  timeZone: string;
};

type NativeAlarmReply = {
  requestId: string;
  ok: boolean;
  message: string;
  scheduled?: number;
  exactAlarmAccess?: boolean;
};

type NativeAlarmBridge = {
  postMessage(message: string): void;
  onmessage: ((event: MessageEvent<string>) => void) | null;
};

declare global {
  interface Window {
    ClassClockNative?: NativeAlarmBridge;
  }
}

const LEAD_TIME_MS = 30 * 60_000;
const MAX_HORIZON_DAYS = 14;

export function buildNativeAlarmPlans(
  entries: readonly PublishedTimetableEntry[],
  now: Date,
  timeZone = Intl.DateTimeFormat().resolvedOptions().timeZone,
): NativeAlarmPlan[] {
  if (!Number.isFinite(now.getTime())) return [];
  const zone = (() => {
    try {
      return new Intl.DateTimeFormat("en", { timeZone }).resolvedOptions().timeZone;
    } catch {
      return null;
    }
  })();
  if (!zone) return [];

  const plans: NativeAlarmPlan[] = [];
  const firstDay = new Date(now);
  firstDay.setHours(0, 0, 0, 0);

  for (const entry of entries) {
    if (!Number.isInteger(entry.dayOfWeek) || entry.dayOfWeek < 0 || entry.dayOfWeek > 6) continue;
    const match = /^(?:([01]\\d|2[0-3])):([0-5]\\d)(?::[0-5]\\d)?$/.exec(entry.startsAt);
    if (!match) continue;

    for (let offset = 0; offset < MAX_HORIZON_DAYS; offset += 1) {
      const classDate = new Date(firstDay);
      classDate.setDate(firstDay.getDate() + offset);
      if (classDate.getDay() !== entry.dayOfWeek) continue;
      classDate.setHours(Number(match[1]), Number(match[2]), 0, 0);
      const startsAtEpochMillis = classDate.getTime();
      const remindAtEpochMillis = startsAtEpochMillis - LEAD_TIME_MS;
      if (startsAtEpochMillis <= now.getTime() || remindAtEpochMillis <= now.getTime()) continue;

      plans.push({
        id: `${entry.id}:${startsAtEpochMillis}`,
        entryId: entry.id,
        courseCode: entry.courseCode.slice(0, 32),
        courseTitle: entry.courseTitle.slice(0, 120),
        venue: entry.venue?.slice(0, 120) ?? null,
        startsAtEpochMillis,
        remindAtEpochMillis,
        localDate: classDate.getFullYear() + "-" +
          String(classDate.getMonth() + 1).padStart(2, "0") + "-" +
          String(classDate.getDate()).padStart(2, "0"),
        localStartTime: String(classDate.getHours()).padStart(2, "0") + ":" +
          String(classDate.getMinutes()).padStart(2, "0"),
        timeZone: zone,
      });
    }
  }

  return plans.sort((a, b) => a.remindAtEpochMillis - b.remindAtEpochMillis);
}

export function hasNativeAlarmBridge(): boolean {
  return typeof window !== "undefined" &&
    typeof window.ClassClockNative?.postMessage === "function";
}

export function sendNativeAlarmCommand(
  action: "schedule" | "disable" | "request_exact_alarm",
  plans: NativeAlarmPlan[] = [],
): Promise<NativeAlarmReply> {
  if (!hasNativeAlarmBridge()) {
    return Promise.reject(new Error("Native Android alarm support is not available in this app."));
  }

  const bridge = window.ClassClockNative!;
  const requestId = globalThis.crypto.randomUUID();

  return new Promise((resolve, reject) => {
    const timeout = window.setTimeout(() => {
      bridge.onmessage = previousHandler;
      reject(new Error("Android did not respond. Reopen Class Clock and try again."));
    }, 15_000);
    const previousHandler = bridge.onmessage;

    bridge.onmessage = (event) => {
      previousHandler?.(event);
      let reply: NativeAlarmReply;
      try {
        reply = JSON.parse(event.data) as NativeAlarmReply;
      } catch {
        return;
      }
      if (reply.requestId !== requestId) return;
      window.clearTimeout(timeout);
      bridge.onmessage = previousHandler;
      if (reply.ok) resolve(reply);
      else reject(new Error(reply.message || "Android could not update class alarms."));
    };

    try {
      bridge.postMessage(JSON.stringify({ requestId, action, plans }));
    } catch {
      window.clearTimeout(timeout);
      bridge.onmessage = previousHandler;
      reject(new Error("Android could not receive the reminder schedule."));
    }
  });
}
