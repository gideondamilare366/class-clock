import { describe, expect, it } from "vitest";
import { calculateAttendanceSummary } from "./attendance";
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
      present: 2,
      absent: 1,
      cancelled: 1,
      counted: 3,
      percentage: 67,
    });
  });

  it("calculates safe absences at the selected target", () => {
    expect(calculateAttendanceSummary(records, 75).safeAbsences).toBe(0);
    const highAttendance: AttendanceRecord[] = [
      ...Array.from({ length: 6 }, (_, index) => ({
        id: `present-${index}`,
        sessionId: "s1",
        courseId: "c1",
        date: `2026-12-${String(index + 1).padStart(2, "0")}`,
        status: "present" as const,
      })),
      { id: "one-absence", sessionId: "s1", courseId: "c1", date: "2026-12-07", status: "absent" },
    ];
    expect(calculateAttendanceSummary(highAttendance, 75).safeAbsences).toBe(1);
  });

  it("calculates how many consecutive classes are needed to recover", () => {
    const belowTarget = records.filter((record) => record.status !== "cancelled");
    expect(calculateAttendanceSummary(belowTarget, 75).classesToAttend).toBe(1);
  });

  it("handles an empty attendance history without dividing by zero", () => {
    expect(calculateAttendanceSummary([], 75)).toMatchObject({
      counted: 0,
      percentage: 0,
      safeAbsences: 0,
      classesToAttend: null,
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
