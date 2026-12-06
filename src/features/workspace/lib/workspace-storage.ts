import {
  EMPTY_WORKSPACE,
  type AttendanceRecord,
  type StudentWorkspaceData,
} from "../types";

export const WORKSPACE_STORAGE_KEY = "class-clock.student-workspace.v2";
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
        };
      }
    }
  } catch {
    // A damaged v2 value should not prevent recovery from the previous version.
  }

  try {
    const legacyValue = storage.getItem(LEGACY_WORKSPACE_STORAGE_KEY);
    if (legacyValue) {
      const parsed: unknown = JSON.parse(legacyValue);
      if (isLegacyWorkspaceData(parsed)) {
        return {
          courses: parsed.courses,
          sessions: parsed.sessions,
          tasks: parsed.tasks,
          attendance: [],
        };
      }
    }
  } catch {
    // Fall through to an empty workspace when both stored versions are unusable.
  }

  return cloneEmptyWorkspace();
}
export function writeWorkspace(
  storage: StorageLike,
  workspace: StudentWorkspaceData,
): boolean {
  try {
    storage.setItem(WORKSPACE_STORAGE_KEY, JSON.stringify(workspace));
    try {
      storage.removeItem?.(LEGACY_WORKSPACE_STORAGE_KEY);
    } catch {
      // The v2 write succeeded; a stale legacy key must never invalidate it.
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
  };
}

function isLegacyWorkspaceData(
  value: unknown,
): value is Omit<StudentWorkspaceData, "attendance"> {
  return isBaseWorkspaceData(value);
}

function isWorkspaceData(value: unknown): value is StudentWorkspaceData {
  if (!isBaseWorkspaceData(value)) {
    return false;
  }

  const candidate = value as Record<string, unknown>;
  return (
    Array.isArray(candidate.attendance) &&
    candidate.attendance.every(isAttendanceRecord)
  );
}

function isBaseWorkspaceData(
  value: unknown,
): value is Omit<StudentWorkspaceData, "attendance"> {
  if (typeof value !== "object" || value === null) {
    return false;
  }

  const candidate = value as Record<string, unknown>;
  return (
    Array.isArray(candidate.courses) &&
    candidate.courses.every(isCourse) &&
    Array.isArray(candidate.sessions) &&
    candidate.sessions.every(isSession) &&
    Array.isArray(candidate.tasks) &&
    candidate.tasks.every(isTask)
  );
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
    typeof session.room === "string"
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
      record.status === "absent" ||
      record.status === "cancelled")
  );
}

function isValidDateString(value: string): boolean {
  if (!/^\\d{4}-\\d{2}-\\d{2}$/.test(value)) {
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
