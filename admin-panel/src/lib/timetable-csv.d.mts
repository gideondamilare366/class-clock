export type ImportedTimetableEntry = {
  course_code: string;
  course_title: string;
  academic_level: string;
  day_of_week: number;
  starts_at: string;
  ends_at: string;
  venue: string;
  lecturer_name: string;
};
export function parseTimetableCsv(input: string):
  | { ok: true; entries: ImportedTimetableEntry[] }
  | { ok: false; error: string };
