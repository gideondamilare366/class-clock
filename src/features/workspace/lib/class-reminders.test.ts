import { describe, expect, it } from "vitest";
import {
  getClassReminderOccurrenceKey,
  getNextClassOccurrence,
  isClassReminderDue,
  type ReminderClass,
} from "./class-reminders";

const mondayClass: ReminderClass = {
  id: "class-1",
  courseCode: "CSC201",
  courseTitle: "Data Structures",
  weekday: 1,
  startsAt: "10:00:00",
  venue: "Hall 2",
};

describe("class reminders", () => {
  it("finds the next class later on the current weekday", () => {
    const next = getNextClassOccurrence([mondayClass], new Date(2026, 11, 7, 8, 0));
    expect(next?.startAt).toEqual(new Date(2026, 11, 7, 10, 0));
    expect(next?.reminderAt).toEqual(new Date(2026, 11, 7, 9, 30));
  });

  it("moves a class that has already started to the following week", () => {
    const next = getNextClassOccurrence([mondayClass], new Date(2026, 11, 7, 10, 0));
    expect(next?.startAt).toEqual(new Date(2026, 11, 14, 10, 0));
  });

  it("wraps correctly from Sunday to the next Monday", () => {
    const next = getNextClassOccurrence([mondayClass], new Date(2026, 11, 6, 18, 0));
    expect(next?.startAt).toEqual(new Date(2026, 11, 7, 10, 0));
  });

  it("selects the earliest upcoming class", () => {
    const earlier = { ...mondayClass, id: "early", startsAt: "09:00" };
    const next = getNextClassOccurrence([mondayClass, earlier], new Date(2026, 11, 7, 8, 0));
    expect(next?.id).toBe("early");
  });

  it("ignores invalid weekday and time values", () => {
    const invalid = [
      { ...mondayClass, id: "bad-day", weekday: 9 },
      { ...mondayClass, id: "bad-time", startsAt: "29:80" },
    ];
    expect(getNextClassOccurrence(invalid, new Date(2026, 11, 7, 8, 0))).toBeNull();
  });

  it("only sends within the 30-minute reminder window", () => {
    const next = getNextClassOccurrence([mondayClass], new Date(2026, 11, 7, 8, 0));
    expect(next).not.toBeNull();
    expect(isClassReminderDue(next!, new Date(2026, 11, 7, 9, 29))).toBe(false);
    expect(isClassReminderDue(next!, new Date(2026, 11, 7, 9, 30))).toBe(true);
    expect(isClassReminderDue(next!, new Date(2026, 11, 7, 9, 59))).toBe(true);
    expect(isClassReminderDue(next!, new Date(2026, 11, 7, 10, 0))).toBe(false);
  });

  it("creates a stable per-class, per-date notification key", () => {
    const next = getNextClassOccurrence([mondayClass], new Date(2026, 11, 7, 8, 0));
    expect(getClassReminderOccurrenceKey(next!)).toBe("class-clock.reminder.sent.class-1.2026-12-07");
  });
});
