import { describe, expect, it } from "vitest";
import { getZonedDateParts, isValidTimeZone, localDateTimeToUtc } from "./reminder-timezone";

describe("reminder timezone conversion", () => {
  it("converts Lagos class time to UTC without changing the local hour", () => {
    const result = localDateTimeToUtc(2026, 12, 9, 10, 0, "Africa/Lagos");
    expect(result.toISOString()).toBe("2026-12-09T09:00:00.000Z");
    expect(getZonedDateParts(result, "Africa/Lagos")).toMatchObject({
      year: 2026, month: 12, day: 9, hour: 10, minute: 0,
    });
  });

  it("rejects invalid timezone identifiers", () => {
    expect(isValidTimeZone("Africa/Lagos")).toBe(true);
    expect(isValidTimeZone("Not/A_Timezone")).toBe(false);
    expect(isValidTimeZone({})).toBe(false);
  });
});
