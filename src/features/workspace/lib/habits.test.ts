import { describe, expect, it } from "vitest";
import { getCurrentHabitStreak, isHabitCompletedOn } from "./habits";

describe("habit tracking", () => {
  it("recognizes whether a habit was completed on a date", () => {
    expect(isHabitCompletedOn(["2026-12-05"], "2026-12-05")).toBe(true);
    expect(isHabitCompletedOn(["2026-12-05"], "2026-12-06")).toBe(false);
  });

  it("counts a streak that includes today", () => {
    expect(
      getCurrentHabitStreak(
        ["2026-12-04", "2026-12-05", "2026-12-06"],
        "2026-12-06",
      ),
    ).toBe(3);
  });

  it("keeps yesterday's streak alive until today is completed", () => {
    expect(
      getCurrentHabitStreak(["2026-12-04", "2026-12-05"], "2026-12-06"),
    ).toBe(2);
  });

  it("breaks a streak when yesterday was missed", () => {
    expect(
      getCurrentHabitStreak(["2026-12-03", "2026-12-05"], "2026-12-06"),
    ).toBe(1);
  });

  it("returns zero for invalid current dates", () => {
    expect(getCurrentHabitStreak(["2026-12-05"], "2026-02-31")).toBe(0);
  });
});
