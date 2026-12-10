import type { PublishedTimetableEntry } from "../types";
import { getZonedDateParts, localDateTimeToUtc } from "./reminder-timezone";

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
  platform?: "android" | "ios";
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
let nativeCommandQueue: Promise<void> = Promise.resolve();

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
  const today = getZonedDateParts(now, zone);
  const firstDay = new Date(Date.UTC(today.year, today.month - 1, today.day));

  for (const entry of entries) {
    if (!Number.isInteger(entry.dayOfWeek) || entry.dayOfWeek < 0 || entry.dayOfWeek > 6) continue;
    const match = /^(?:([01]\d|2[0-3])):([0-5]\d)(?::[0-5]\d)?$/.exec(entry.startsAt);
    if (!match) continue;

    for (let offset = 0; offset < MAX_HORIZON_DAYS; offset += 1) {
      const classDate = new Date(firstDay);
      classDate.setUTCDate(firstDay.getUTCDate() + offset);
      if (classDate.getUTCDay() !== entry.dayOfWeek) continue;
      const year = classDate.getUTCFullYear();
      const month = classDate.getUTCMonth() + 1;
      const day = classDate.getUTCDate();
      const startsAtEpochMillis = localDateTimeToUtc(
        year, month, day, Number(match[1]), Number(match[2]), zone,
      ).getTime();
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
        localDate: `${year}-${String(month).padStart(2, "0")}-${String(day).padStart(2, "0")}`,
        localStartTime: `${String(Number(match[1])).padStart(2, "0")}:${match[2]}`,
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
    return Promise.reject(new Error("Native class reminder support is not available in this app."));
  }

  const run = () => new Promise<NativeAlarmReply>((resolve, reject) => {
    const bridge = window.ClassClockNative!;
    const requestId = globalThis.crypto.randomUUID();
    const previousHandler = bridge.onmessage;
    const timeout = window.setTimeout(() => {
      bridge.onmessage = previousHandler;
      reject(new Error("The device did not respond. Reopen Class Clock and try again."));
    }, 15_000);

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
      else reject(new Error(reply.message || "The device could not update class reminders."));
    };

    try {
      bridge.postMessage(JSON.stringify({ requestId, action, plans }));
    } catch {
      window.clearTimeout(timeout);
      bridge.onmessage = previousHandler;
      reject(new Error("The device could not receive the reminder schedule."));
    }
  });

  const result = nativeCommandQueue.then(run, run);
  nativeCommandQueue = result.then(() => undefined, () => undefined);
  return result;
}
