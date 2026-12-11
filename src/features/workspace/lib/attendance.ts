import type { AttendanceRecord } from "../types";

export type AttendanceSummary = {
  present: number;
  late: number;
  absent: number;
  excused: number;
  cancelled: number;
  attended: number;
  counted: number;
  percentage: number;
  safeAbsences: number;
  classesToAttend: number | null;
};

export type AttendanceCalendarDay = {
  date: string;
  present: number;
  late: number;
  absent: number;
  excused: number;
  cancelled: number;
  counted: number;
  total: number;
};

export function calculateAttendanceSummary(
  records: readonly AttendanceRecord[],
  targetPercentage = 75,
): AttendanceSummary {
  const target = Math.min(100, Math.max(1, targetPercentage));
  const present = records.filter((record) => record.status === "present").length;
  const late = records.filter((record) => record.status === "late").length;
  const absent = records.filter((record) => record.status === "absent").length;
  const excused = records.filter((record) => record.status === "excused").length;
  const cancelled = records.filter((record) => record.status === "cancelled").length;
  const attended = present + late;
  // Late attendance counts as attended. Excused and cancelled sessions are
  // excluded from the denominator; only present, late and absent are counted.
  const counted = attended + absent;
  const percentage = counted === 0 ? 0 : Math.round((attended / counted) * 100);

  const safeAbsences =
    target === 100
      ? 0
      : Math.max(0, Math.floor((attended * (100 - target)) / target - absent));

  const classesToAttend =
    counted === 0
      ? null
      : target === 100
        ? (absent === 0 ? 0 : null)
        : Math.max(
          0,
          Math.ceil((target * counted - attended * 100) / (100 - target)),
        );

  return {
    present,
    late,
    absent,
    excused,
    cancelled,
    attended,
    counted,
    percentage,
    safeAbsences,
    classesToAttend,
  };
}

export function getAttendanceMonthGrid(
  month: string,
  records: readonly AttendanceRecord[],
): Array<AttendanceCalendarDay | null> {
  if (!/^\d{4}-\d{2}$/.test(month)) return [];

  const [year, monthNumber] = month.split("-").map(Number);
  if (!year || monthNumber < 1 || monthNumber > 12) return [];

  const firstDayOffset = (new Date(year, monthNumber - 1, 1).getDay() + 6) % 7;
  const daysInMonth = new Date(year, monthNumber, 0).getDate();
  const cellCount = Math.ceil((firstDayOffset + daysInMonth) / 7) * 7;
  const recordsByDate = new Map<string, AttendanceRecord[]>();

  for (const record of records) {
    const existing = recordsByDate.get(record.date) ?? [];
    existing.push(record);
    recordsByDate.set(record.date, existing);
  }

  const cells: Array<AttendanceCalendarDay | null> = Array.from(
    { length: cellCount },
    () => null,
  );

  for (let day = 1; day <= daysInMonth; day += 1) {
    const date =
      String(year) + "-" + String(monthNumber).padStart(2, "0") + "-" + String(day).padStart(2, "0");
    const dayRecords = recordsByDate.get(date) ?? [];
    const present = dayRecords.filter((record) => record.status === "present").length;
    const late = dayRecords.filter((record) => record.status === "late").length;
    const absent = dayRecords.filter((record) => record.status === "absent").length;
    const excused = dayRecords.filter((record) => record.status === "excused").length;
    const cancelled = dayRecords.filter((record) => record.status === "cancelled").length;

    cells[firstDayOffset + day - 1] = {
      date,
      present,
      late,
      absent,
      excused,
      cancelled,
      counted: present + late + absent,
      total: present + late + absent + excused + cancelled,
    };
  }

  return cells;
}
