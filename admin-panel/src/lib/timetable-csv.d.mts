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

export type CourseCatalogueEntry = {
  course_code: string;
  course_title: string;
  academic_level: string;
  schedule_code: string;
};
export type MasterScheduleEntry = {
  course_code: string;
  day_of_week: number;
  starts_at: string;
  ends_at: string;
  venue: string;
  lecturer_name: string;
};
export function parseCourseCatalogueCsv(input: string):
  | { ok: true; courses: CourseCatalogueEntry[] }
  | { ok: false; error: string };
export function parseMasterScheduleCsv(input: string):
  | { ok: true; schedule: MasterScheduleEntry[] }
  | { ok: false; error: string };
export function matchCourseCatalogueToSchedule(
  courses: CourseCatalogueEntry[],
  schedule: MasterScheduleEntry[],
): {
  entries: ImportedTimetableEntry[];
  coursesWithoutSchedule: string[];
  scheduleCodesNotInCatalogue: string[];
};
