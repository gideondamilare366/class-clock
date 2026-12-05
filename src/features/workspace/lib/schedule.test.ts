import { describe, expect, it } from "vitest";
import { hasTimeConflict, sortSessions, toWeekday } from "./schedule";
import type { ClassSession } from "../types";

const sessions: ClassSession[] = [
  {
    id: "one",
    courseId: "course-one",
    weekday: 1,
    startTime: "09:00",
    endTime: "10:00",
    room: "A1",
  },
  {
    id: "two",
    courseId: "course-two",
    weekday: 2,
    startTime: "13:00",
    endTime: "14:00",
    room: "B2",
  },
];

describe("hasTimeConflict", () => {
  it("detects overlapping classes on the same day", () => {
    expect(
      hasTimeConflict(sessions, {
        weekday: 1,
        startTime: "09:30",
        endTime: "10:30",
      }),
    ).toBe(true);
  });

  it("allows classes that start when another class ends", () => {
    expect(
      hasTimeConflict(sessions, {
        weekday: 1,
        startTime: "10:00",
        endTime: "11:00",
      }),
    ).toBe(false);
  });

  it("does not treat another weekday as a conflict", () => {
    expect(
      hasTimeConflict(sessions, {
        weekday: 3,
        startTime: "09:30",
        endTime: "10:30",
      }),
    ).toBe(false);
  });

  it("does not report invalid or reversed time ranges as conflicts", () => {
    expect(
      hasTimeConflict(sessions, {
        weekday: 1,
        startTime: "11:00",
        endTime: "10:00",
      }),
    ).toBe(false);
  });
});

describe("sortSessions", () => {
  it("sorts by weekday and then start time without mutating the source", () => {
    const unsorted = [sessions[1], sessions[0]];
    const sorted = sortSessions(unsorted);

    expect(sorted.map((session) => session.id)).toEqual(["one", "two"]);
    expect(unsorted.map((session) => session.id)).toEqual(["two", "one"]);
  });
});

describe("toWeekday", () => {
  it("uses Monday as 1 and Sunday as 7", () => {
    expect(toWeekday(new Date(2026, 11, 7))).toBe(1);
    expect(toWeekday(new Date(2026, 11, 6))).toBe(7);
  });
});
