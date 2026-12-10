import { describe, expect, it } from "vitest";
import type { PublishedTimetableEntry } from "../types";
import { buildNativeAlarmPlans } from "./native-alarm-bridge";

const entry = (overrides: Partial<PublishedTimetableEntry> = {}): PublishedTimetableEntry => ({
  id: "11111111-1111-4111-8111-111111111111",
  classId: "22222222-2222-4222-8222-222222222222",
  courseId: "33333333-3333-4333-8333-333333333333",
  courseCode: "COS 201",
  courseTitle: "Computer Science",
  academicLevel: "200",
  dayOfWeek: 1,
  startsAt: "10:00:00",
  endsAt: "12:00:00",
  venue: "LT 1",
  lecturerName: null,
  timetableTitle: "Current timetable",
  academicSession: "2026/2027",
  ...overrides,
});

describe("buildNativeAlarmPlans", () => {
  it("creates only future 30-minute reminders in the next 14 days", () => {
    const now = new Date(2026, 11, 7, 8, 0, 0);
    const plans = buildNativeAlarmPlans([entry()], now, "Africa/Lagos");
    expect(plans.length).toBe(2);
    expect(plans.every((plan) =>
      plan.startsAtEpochMillis - plan.remindAtEpochMillis === 30 * 60_000
    )).toBe(true);
    expect(plans.every((plan) => plan.remindAtEpochMillis > now.getTime())).toBe(true);
  });

  it("does not schedule reminders whose 30-minute lead time has passed", () => {
    const now = new Date(2026, 11, 7, 9, 45, 0);
    const plans = buildNativeAlarmPlans([entry()], now, "Africa/Lagos");
    expect(plans.every((plan) => plan.localDate !== "2026-12-07")).toBe(true);
  });

  it("ignores malformed weekdays and start times", () => {
    const now = new Date(2026, 11, 7, 8, 0, 0);
    const plans = buildNativeAlarmPlans([
      entry({ dayOfWeek: 8 }),
      entry({ id: "44444444-4444-4444-8444-444444444444", startsAt: "25:70" }),
    ], now, "Africa/Lagos");
    expect(plans).toEqual([]);
  });

  it("returns no plans for an invalid timezone", () => {
    expect(buildNativeAlarmPlans([entry()], new Date(), "Mars/Olympus")).toEqual([]);
  });
});
