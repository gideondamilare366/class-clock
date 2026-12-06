import { describe, expect, it } from "vitest";
import { getDaysUntilExam, getExamCountdownLabel } from "./exams";

describe("exam countdown", () => {
  const now = new Date(2026, 11, 6, 13, 30);

  it("recognizes an exam later today", () => {
    expect(getDaysUntilExam("2026-12-06T16:00", now)).toBe(0);
    expect(getExamCountdownLabel("2026-12-06T16:00", now)).toBe("Today");
  });

  it("recognizes tomorrow and future days", () => {
    expect(getExamCountdownLabel("2026-12-07T09:00", now)).toBe("Tomorrow");
    expect(getExamCountdownLabel("2026-12-11T09:00", now)).toBe("In 5 days");
  });

  it("marks past exams as completed", () => {
    expect(getDaysUntilExam("2026-12-05T09:00", now)).toBe(-1);
    expect(getExamCountdownLabel("2026-12-05T09:00", now)).toBe("Completed");
  });

  it("marks an exam earlier today as completed", () => {
    expect(getDaysUntilExam("2026-12-06T09:00", now)).toBe(-1);
    expect(getExamCountdownLabel("2026-12-06T09:00", now)).toBe("Completed");
  });

  it("returns a safe fallback for invalid dates", () => {
    expect(getDaysUntilExam("not-a-date", now)).toBeNull();
    expect(getExamCountdownLabel("not-a-date", now)).toBe("Date unavailable");
  });
});
