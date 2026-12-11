import { describe, expect, it } from "vitest";
import { getZonedDateParts, isValidTimeZone, localDateTimeToUtc, parseClockTime } from "./reminder-timezone";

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


describe("class timetable start-time parsing", () => {
  it("parses zero-padded hours and minutes with or without seconds", () => {
    expect(parseClockTime("08:30")).toEqual({ hour: 8, minute: 30 });
    expect(parseClockTime("23:59:45")).toEqual({ hour: 23, minute: 59 });
    expect(parseClockTime("00:00:00")).toEqual({ hour: 0, minute: 0 });
  });

  it("rejects malformed or out-of-range class times", () => {
    expect(parseClockTime("24:00")).toBeNull();
    expect(parseClockTime("12:60")).toBeNull();
    expect(parseClockTime("8:30")).toBeNull();
    expect(parseClockTime("not-a-time")).toBeNull();
    expect(parseClockTime(null)).toBeNull();
  });
});
