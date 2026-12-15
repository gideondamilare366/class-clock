import { describe, expect, it } from "vitest";
import { calculateAttendanceSummary, getAttendanceMonthGrid } from "./attendance";
import type { AttendanceRecord } from "../types";

const records: AttendanceRecord[] = [
  { id: "1", sessionId: "s1", courseId: "c1", date: "2026-12-01", status: "present" },
  { id: "2", sessionId: "s1", courseId: "c1", date: "2026-12-02", status: "present" },
  { id: "3", sessionId: "s1", courseId: "c1", date: "2026-12-03", status: "absent" },
  { id: "4", sessionId: "s1", courseId: "c1", date: "2026-12-04", status: "cancelled" },
];

describe("calculateAttendanceSummary", () => {
  it("excludes cancelled classes from the attendance percentage", () => {
    expect(calculateAttendanceSummary(records)).toMatchObject({
      present: 2, absent: 1, cancelled: 1, counted: 3, percentage: 67,
    });
  });

  it("calculates safe absences using the selected target", () => {
    const example: AttendanceRecord[] = [
      ...Array.from({ length: 42 }, (_, index) => ({
        id: String(index), sessionId: "s1", courseId: "c1",
        date: "2026-01-01", status: "present" as const,
      })),
      ...Array.from({ length: 8 }, (_, index) => ({
        id: "absent-" + index, sessionId: "s1", courseId: "c1",
        date: "2026-02-01", status: "absent" as const,
      })),
      { id: "cancelled", sessionId: "s1", courseId: "c1", date: "2026-02-10", status: "cancelled" },
    ];
    expect(calculateAttendanceSummary(example, 80).safeAbsences).toBe(2);
    expect(calculateAttendanceSummary(example, 75).safeAbsences).toBe(6);
    expect(calculateAttendanceSummary(example, 80).counted).toBe(50);
  });

  it("calculates how many consecutive classes are needed to recover", () => {
    const belowTarget = records.filter((record) => record.status !== "cancelled");
    expect(calculateAttendanceSummary(belowTarget, 75).classesToAttend).toBe(1);
    const largerDeficit = [
      ...Array.from({ length: 30 }, (_, index) => ({ ...records[0], id: "p" + index })),
      ...Array.from({ length: 20 }, (_, index) => ({ ...records[2], id: "a" + index })),
    ];
    expect(calculateAttendanceSummary(largerDeficit, 75).classesToAttend).toBe(30);
  });

  it("counts late attendance as attended and excludes excused classes from the denominator", () => {
    const mixed: AttendanceRecord[] = [
      { id: "present", sessionId: "s1", courseId: "c1", date: "2026-12-05", status: "present" },
      { id: "late", sessionId: "s1", courseId: "c1", date: "2026-12-06", status: "late" },
      { id: "absent", sessionId: "s1", courseId: "c1", date: "2026-12-07", status: "absent" },
      { id: "excused", sessionId: "s1", courseId: "c1", date: "2026-12-08", status: "excused" },
      { id: "cancelled", sessionId: "s1", courseId: "c1", date: "2026-12-09", status: "cancelled" },
    ];
    expect(calculateAttendanceSummary(mixed)).toMatchObject({
      present: 1, late: 1, absent: 1, excused: 1, cancelled: 1,
      attended: 2, counted: 3, percentage: 67,
    });
  });

  it("handles an empty attendance history without dividing by zero", () => {
    expect(calculateAttendanceSummary([], 75)).toMatchObject({
      counted: 0, percentage: 0, safeAbsences: 0, classesToAttend: null,
    });
  });

  it("reports when a 100 percent target cannot be recovered after an absence", () => {
    expect(calculateAttendanceSummary(records, 100).classesToAttend).toBeNull();
  });

  it("clamps invalid target values to the supported range", () => {
    expect(calculateAttendanceSummary(records, 0).percentage).toBe(67);
    expect(calculateAttendanceSummary(records, 120).classesToAttend).toBeNull();
  });
});

describe("getAttendanceMonthGrid", () => {
  it("builds a Monday-first calendar and groups each day's class outcomes", () => {
    const grid = getAttendanceMonthGrid("2026-12", records);
    expect(grid).toHaveLength(35);
    expect(grid[0]).toBeNull();
    expect(grid[1]).toMatchObject({
      date: "2026-12-01", present: 1, absent: 0, cancelled: 0, counted: 1, total: 1,
    });
    expect(grid[4]).toMatchObject({
      date: "2026-12-04", present: 0, late: 0, absent: 0, excused: 0, cancelled: 1, counted: 0, total: 1,
    });
  });

  it("shows late and excused records as separate calendar outcomes", () => {
    const mixed: AttendanceRecord[] = [
      { id: "late", sessionId: "s1", courseId: "c1", date: "2026-12-05", status: "late" },
      { id: "excused", sessionId: "s1", courseId: "c1", date: "2026-12-05", status: "excused" },
    ];
    expect(getAttendanceMonthGrid("2026-12", mixed)[5]).toMatchObject({
      date: "2026-12-05", late: 1, excused: 1, counted: 1, total: 2,
    });
  });

  it("rejects malformed month keys", () => {
    expect(getAttendanceMonthGrid("2026-13", records)).toEqual([]);
    expect(getAttendanceMonthGrid("December 2026", records)).toEqual([]);
  });
});
