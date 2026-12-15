import {
  EMPTY_WORKSPACE,
  type AttendanceRecord,
  type Exam,
  type Habit,
  type StudentWorkspaceData,
} from "../types";

export const WORKSPACE_STORAGE_KEY = "class-clock.student-workspace.v3";
export const LEGACY_V2_STORAGE_KEY = "class-clock.student-workspace.v2";
export const LEGACY_WORKSPACE_STORAGE_KEY = "class-clock.student-workspace.v1";

type StorageLike = Pick<Storage, "getItem" | "setItem"> & Partial<Pick<Storage, "removeItem">>;

export function readWorkspace(storage: StorageLike): StudentWorkspaceData {
  try {
    const currentValue = storage.getItem(WORKSPACE_STORAGE_KEY);
    if (currentValue) {
      const parsed: unknown = JSON.parse(currentValue);
      if (isWorkspaceData(parsed)) {
        return {
          courses: parsed.courses,
          sessions: parsed.sessions,
          tasks: parsed.tasks,
          attendance: parsed.attendance,
          attendanceTarget: parsed.attendanceTarget ?? 75,
          courseAttendanceTargets: parsed.courseAttendanceTargets ?? {},
          exams: parsed.exams,
          habits: parsed.habits,
        };
      }
    }
  } catch {
    // A damaged v3 value should not prevent recovery from an earlier version.
  }

  try {
    const v2Value = storage.getItem(LEGACY_V2_STORAGE_KEY);
    if (v2Value) {
      const parsed: unknown = JSON.parse(v2Value);
      if (isV2WorkspaceData(parsed)) {
        return {
          courses: parsed.courses,
          sessions: parsed.sessions,
          tasks: parsed.tasks,
          attendance: parsed.attendance,
          attendanceTarget: 75,
          courseAttendanceTargets: {},
          exams: [],
          habits: [],
        };
      }
    }
  } catch {
    // Continue to v1 recovery.
  }

  try {
    const v1Value = storage.getItem(LEGACY_WORKSPACE_STORAGE_KEY);
    if (v1Value) {
      const parsed: unknown = JSON.parse(v1Value);
      if (isV1WorkspaceData(parsed)) {
        return {
          courses: parsed.courses,
          sessions: parsed.sessions,
          tasks: parsed.tasks,
          attendance: [],
          attendanceTarget: 75,
          courseAttendanceTargets: {},
          exams: [],
          habits: [],
        };
      }
    }
  } catch {
    // Fall through to an empty workspace when all stored versions are unusable.
  }

  return cloneEmptyWorkspace();
}

export function writeWorkspace(
  storage: StorageLike,
  workspace: StudentWorkspaceData,
): boolean {
  try {
    storage.setItem(WORKSPACE_STORAGE_KEY, JSON.stringify(workspace));
    for (const legacyKey of [LEGACY_V2_STORAGE_KEY, LEGACY_WORKSPACE_STORAGE_KEY]) {
      try {
        storage.removeItem?.(legacyKey);
      } catch {
        // A successful v3 write remains authoritative if legacy cleanup fails.
      }
    }
    return true;
  } catch {
    return false;
  }
}

function cloneEmptyWorkspace(): StudentWorkspaceData {
  return {
    courses: [...EMPTY_WORKSPACE.courses],
    sessions: [...EMPTY_WORKSPACE.sessions],
    tasks: [...EMPTY_WORKSPACE.tasks],
    attendance: [...EMPTY_WORKSPACE.attendance],
    attendanceTarget: EMPTY_WORKSPACE.attendanceTarget,
    courseAttendanceTargets: { ...EMPTY_WORKSPACE.courseAttendanceTargets },
    exams: [...EMPTY_WORKSPACE.exams],
    habits: [...EMPTY_WORKSPACE.habits],
  };
}

function isV1WorkspaceData(
  value: unknown,
): value is Pick<StudentWorkspaceData, "courses" | "sessions" | "tasks"> {
  return isBaseWorkspaceData(value);
}

function isV2WorkspaceData(
  value: unknown,
): value is Pick<StudentWorkspaceData, "courses" | "sessions" | "tasks" | "attendance"> {
  if (!isBaseWorkspaceData(value)) {
    return false;
  }

  const candidate = value as Record<string, unknown>;
  return (
    Array.isArray(candidate.attendance) &&
    candidate.attendance.length <= 500 &&
    candidate.attendance.every(isAttendanceRecord)
  );
}

export function isWorkspaceData(value: unknown): value is StudentWorkspaceData {
  if (!isV2WorkspaceData(value)) {
    return false;
  }

  const candidate = value as Record<string, unknown>;
  return (
    Array.isArray(candidate.exams) &&
    candidate.exams.length <= 500 &&
    candidate.exams.every(isExam) &&
    Array.isArray(candidate.habits) &&
    candidate.habits.length <= 500 &&
    candidate.habits.every(isHabit) &&
    (candidate.attendanceTarget === undefined || isValidAttendanceTarget(candidate.attendanceTarget)) &&
    (candidate.courseAttendanceTargets === undefined || isCourseAttendanceTargets(candidate.courseAttendanceTargets))
  );
}

function isBaseWorkspaceData(
  value: unknown,
): value is Pick<StudentWorkspaceData, "courses" | "sessions" | "tasks"> {
  if (typeof value !== "object" || value === null) {
    return false;
  }

  const candidate = value as Record<string, unknown>;
  return (
    Array.isArray(candidate.courses) &&
    candidate.courses.length <= 200 &&
    candidate.courses.every(isCourse) &&
    Array.isArray(candidate.sessions) &&
    candidate.sessions.length <= 500 &&
    candidate.sessions.every(isSession) &&
    Array.isArray(candidate.tasks) &&
    candidate.tasks.length <= 500 &&
    candidate.tasks.every(isTask)
  );
}

function isValidAttendanceTarget(value: unknown): value is number {
  return typeof value === "number" && Number.isInteger(value) && value >= 1 && value <= 100;
}

function isCourseAttendanceTargets(value: unknown): value is Record<string, number> {
  if (typeof value !== "object" || value === null || Array.isArray(value)) return false;
  const entries = Object.entries(value);
  return entries.length <= 200 &&
    entries.every(([courseId, target]) => courseId.length <= 128 && isValidAttendanceTarget(target));
}

function isCourse(value: unknown): boolean {
  if (typeof value !== "object" || value === null) {
    return false;
  }

  const course = value as Record<string, unknown>;
  return (
    typeof course.id === "string" &&
    typeof course.code === "string" &&
    typeof course.title === "string" &&
    typeof course.units === "number" &&
    Number.isInteger(course.units) &&
    course.units > 0
  );
}

function isSession(value: unknown): boolean {
  if (typeof value !== "object" || value === null) {
    return false;
  }

  const session = value as Record<string, unknown>;
  return (
    typeof session.id === "string" &&
    typeof session.courseId === "string" &&
    typeof session.weekday === "number" &&
    Number.isInteger(session.weekday) &&
    session.weekday >= 1 &&
    session.weekday <= 7 &&
    typeof session.startTime === "string" &&
    typeof session.endTime === "string" &&
    typeof session.room === "string" &&
    (session.classId === undefined || (typeof session.classId === "string" && session.classId.length <= 128)) &&
    (session.source === undefined || session.source === "official" || session.source === "personal") &&
    (session.occurrenceKey === undefined || (typeof session.occurrenceKey === "string" && session.occurrenceKey.length <= 256))
  );
}

function isTask(value: unknown): boolean {
  if (typeof value !== "object" || value === null) {
    return false;
  }

  const task = value as Record<string, unknown>;
  return (
    typeof task.id === "string" &&
    typeof task.title === "string" &&
    typeof task.dueDate === "string" &&
    typeof task.completed === "boolean"
  );
}

function isAttendanceRecord(value: unknown): value is AttendanceRecord {
  if (typeof value !== "object" || value === null) {
    return false;
  }

  const record = value as Record<string, unknown>;
  return (
    typeof record.id === "string" &&
    typeof record.sessionId === "string" &&
    typeof record.courseId === "string" &&
    typeof record.date === "string" &&
    isValidDateString(record.date) &&
    (record.status === "present" ||
      record.status === "late" ||
      record.status === "absent" ||
      record.status === "excused" ||
      record.status === "cancelled") &&
    (record.classId === undefined || (typeof record.classId === "string" && record.classId.length <= 128)) &&
    (record.source === undefined || record.source === "official" || record.source === "personal") &&
    (record.occurrenceKey === undefined || (typeof record.occurrenceKey === "string" && record.occurrenceKey.length <= 256))
  );
}

function isExam(value: unknown): value is Exam {
  if (typeof value !== "object" || value === null) {
    return false;
  }

  const exam = value as Record<string, unknown>;
  return (
    typeof exam.id === "string" &&
    typeof exam.courseId === "string" &&
    typeof exam.title === "string" &&
    typeof exam.startsAt === "string" &&
    !Number.isNaN(Date.parse(exam.startsAt)) &&
    typeof exam.venue === "string" &&
    typeof exam.notes === "string"
  );
}

function isHabit(value: unknown): value is Habit {
  if (typeof value !== "object" || value === null) {
    return false;
  }

  const habit = value as Record<string, unknown>;
  return (
    typeof habit.id === "string" &&
    typeof habit.title === "string" &&
    typeof habit.createdAt === "string" &&
    !Number.isNaN(Date.parse(habit.createdAt)) &&
    Array.isArray(habit.completedDates) &&
    habit.completedDates.every(
      (date) => typeof date === "string" && isValidDateString(date),
    )
  );
}

function isValidDateString(value: string): boolean {
  if (!/^\d{4}-\d{2}-\d{2}$/.test(value)) {
    return false;
  }

  const [year, month, day] = value.split("-").map(Number);
  const date = new Date(year, month - 1, day);
  return (
    date.getFullYear() === year &&
    date.getMonth() === month - 1 &&
    date.getDate() === day
  );
}
