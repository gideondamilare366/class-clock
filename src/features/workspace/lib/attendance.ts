import type { AttendanceRecord } from "../types";

export type AttendanceSummary = {
  present: number;
  absent: number;
  cancelled: number;
  counted: number;
  percentage: number;
  safeAbsences: number;
  classesToAttend: number | null;
};

export function calculateAttendanceSummary(
  records: readonly AttendanceRecord[],
  targetPercentage = 75,
): AttendanceSummary {
  const target = Math.min(100, Math.max(1, targetPercentage));
  const present = records.filter((record) => record.status === "present").length;
  const absent = records.filter((record) => record.status === "absent").length;
  const cancelled = records.filter((record) => record.status === "cancelled").length;
  const counted = present + absent;
  const percentage = counted === 0 ? 0 : Math.round((present / counted) * 100);

  const safeAbsences =
    target === 100
      ? 0
      : Math.max(0, Math.floor((present * (100 - target)) / target - absent));

  const classesToAttend =
    counted === 0
      ? null
      : target === 100
        ? (absent === 0 ? 0 : null)
        : Math.max(
          0,
          Math.ceil((target * counted - present * 100) / (100 - target)),
        );

  return {
    present,
    absent,
    cancelled,
    counted,
    percentage,
    safeAbsences,
    classesToAttend,
  };
}
