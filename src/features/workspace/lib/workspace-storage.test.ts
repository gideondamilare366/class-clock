import { describe, expect, it } from "vitest";
import { EMPTY_WORKSPACE } from "../types";
import {
  LEGACY_V2_STORAGE_KEY,
  LEGACY_WORKSPACE_STORAGE_KEY,
  readWorkspace,
  WORKSPACE_STORAGE_KEY,
  writeWorkspace,
} from "./workspace-storage";

function createMemoryStorage(initial: Record<string, string> = {}) {
  const values = new Map(Object.entries(initial));

  return {
    getItem: (key: string) => values.get(key) ?? null,
    setItem: (key: string, nextValue: string) => {
      values.set(key, nextValue);
    },
    removeItem: (key: string) => {
      values.delete(key);
    },
  };
}

const legacyWorkspace = {
  courses: [{ id: "c1", code: "CSC 201", title: "Data Structures", units: 3 }],
  sessions: [{
    id: "s1",
    courseId: "c1",
    weekday: 1 as const,
    startTime: "09:00",
    endTime: "10:00",
    room: "Hall A",
  }],
  tasks: [{ id: "t1", title: "Read chapter one", dueDate: "2026-12-10", completed: false }],
};

const v2Workspace = {
  ...legacyWorkspace,
  attendance: [{
    id: "a1",
    sessionId: "s1",
    courseId: "c1",
    date: "2026-12-01",
    status: "present" as const,
  }],
};

const v3Workspace = {
  ...v2Workspace,
  exams: [{
    id: "e1",
    courseId: "c1",
    title: "Mid-semester test",
    startsAt: "2026-12-10T09:00",
    venue: "Hall A",
    notes: "",
  }],
  habits: [{
    id: "h1",
    title: "Review lecture notes",
    createdAt: "2026-12-01T09:00:00.000Z",
    completedDates: ["2026-12-01"],
  }],
  attendanceTarget: 80,
  courseAttendanceTargets: { c1: 85 },
};

describe("workspace storage", () => {
  it("returns an empty workspace when nothing has been saved", () => {
    expect(readWorkspace(createMemoryStorage())).toEqual(EMPTY_WORKSPACE);
  });

  it("writes and reads a valid v3 workspace", () => {
    const storage = createMemoryStorage();

    expect(writeWorkspace(storage, v3Workspace)).toBe(true);
    expect(readWorkspace(storage)).toEqual(v3Workspace);
  });

  it("migrates valid v2 workspace data without losing attendance", () => {
    const storage = createMemoryStorage({
      [LEGACY_V2_STORAGE_KEY]: JSON.stringify(v2Workspace),
    });

    expect(readWorkspace(storage)).toEqual({
      ...v2Workspace,
      attendanceTarget: 75,
      courseAttendanceTargets: {},
      exams: [],
      habits: [],
    });
  });

  it("migrates valid v1 workspace data without losing courses, classes or tasks", () => {
    const storage = createMemoryStorage({
      [LEGACY_WORKSPACE_STORAGE_KEY]: JSON.stringify(legacyWorkspace),
    });

    expect(readWorkspace(storage)).toEqual({
      ...legacyWorkspace,
      attendance: [],
      attendanceTarget: 75,
      courseAttendanceTargets: {},
      exams: [],
      habits: [],
    });
  });

  it("removes stale v1 and v2 data after a successful v3 write", () => {
    const storage = createMemoryStorage({
      [LEGACY_V2_STORAGE_KEY]: JSON.stringify(v2Workspace),
      [LEGACY_WORKSPACE_STORAGE_KEY]: JSON.stringify(legacyWorkspace),
    });

    expect(writeWorkspace(storage, v3Workspace)).toBe(true);
    expect(storage.getItem(LEGACY_V2_STORAGE_KEY)).toBeNull();
    expect(storage.getItem(LEGACY_WORKSPACE_STORAGE_KEY)).toBeNull();
    expect(readWorkspace(storage)).toEqual(v3Workspace);
  });

  it("falls back to v2 when the newer v3 value is malformed", () => {
    const storage = createMemoryStorage({
      [WORKSPACE_STORAGE_KEY]: "{not-json",
      [LEGACY_V2_STORAGE_KEY]: JSON.stringify(v2Workspace),
    });

    expect(readWorkspace(storage)).toEqual({
      ...v2Workspace,
      attendanceTarget: 75,
      courseAttendanceTargets: {},
      exams: [],
      habits: [],
    });
  });

  it("falls back to v1 when v3 and v2 values are unusable", () => {
    const storage = createMemoryStorage({
      [WORKSPACE_STORAGE_KEY]: "{not-json",
      [LEGACY_V2_STORAGE_KEY]: JSON.stringify({ attendance: "invalid" }),
      [LEGACY_WORKSPACE_STORAGE_KEY]: JSON.stringify(legacyWorkspace),
    });

    expect(readWorkspace(storage)).toEqual({
      ...legacyWorkspace,
      attendance: [],
      attendanceTarget: 75,
      courseAttendanceTargets: {},
      exams: [],
      habits: [],
    });
  });

  it("rejects data with an invalid course record", () => {
    const invalid = JSON.stringify({
      ...v3Workspace,
      courses: [{ id: "c1" }],
    });
    const storage = createMemoryStorage({ [WORKSPACE_STORAGE_KEY]: invalid });
    expect(readWorkspace(storage)).toEqual(EMPTY_WORKSPACE);
  });

  it("accepts late and excused attendance statuses", () => {
    const valid = {
      ...v3Workspace,
      attendance: [
        { ...v2Workspace.attendance[0], status: "late" as const },
        { ...v2Workspace.attendance[0], id: "a2", status: "excused" as const },
      ],
    };
    const storage = createMemoryStorage({ [WORKSPACE_STORAGE_KEY]: JSON.stringify(valid) });
    expect(readWorkspace(storage).attendance).toEqual(valid.attendance);
  });

  it("rejects attendance records with an unsupported status", () => {
    const invalid = JSON.stringify({
      ...v3Workspace,
      attendance: [{ ...v2Workspace.attendance[0], status: "unknown" }],
    });
    const storage = createMemoryStorage({ [WORKSPACE_STORAGE_KEY]: invalid });
    expect(readWorkspace(storage)).toEqual(EMPTY_WORKSPACE);
  });

  it("rejects impossible calendar dates in attendance records", () => {
    const invalid = JSON.stringify({
      ...v3Workspace,
      attendance: [{ ...v2Workspace.attendance[0], date: "2026-02-31" }],
    });
    const storage = createMemoryStorage({ [WORKSPACE_STORAGE_KEY]: invalid });
    expect(readWorkspace(storage)).toEqual(EMPTY_WORKSPACE);
  });

  it("rejects exams with invalid dates", () => {
    const invalid = JSON.stringify({
      ...v3Workspace,
      exams: [{ ...v3Workspace.exams[0], startsAt: "not-a-date" }],
    });
    const storage = createMemoryStorage({ [WORKSPACE_STORAGE_KEY]: invalid });
    expect(readWorkspace(storage)).toEqual(EMPTY_WORKSPACE);
  });

  it("rejects habits with impossible completion dates", () => {
    const invalid = JSON.stringify({
      ...v3Workspace,
      habits: [{ ...v3Workspace.habits[0], completedDates: ["2026-02-31"] }],
    });
    const storage = createMemoryStorage({ [WORKSPACE_STORAGE_KEY]: invalid });
    expect(readWorkspace(storage)).toEqual(EMPTY_WORKSPACE);
  });


  it("rejects attendance targets outside the supported range", () => {
    const invalid = JSON.stringify({ ...v3Workspace, attendanceTarget: 150 });
    const storage = createMemoryStorage({ [WORKSPACE_STORAGE_KEY]: invalid });
    expect(readWorkspace(storage)).toEqual(EMPTY_WORKSPACE);
  });

  it("rejects malformed per-course attendance target maps", () => {
    const invalid = JSON.stringify({
      ...v3Workspace,
      courseAttendanceTargets: { c1: "eighty" },
    });
    const storage = createMemoryStorage({ [WORKSPACE_STORAGE_KEY]: invalid });
    expect(readWorkspace(storage)).toEqual(EMPTY_WORKSPACE);
  });

  it("preserves official timetable attendance identity metadata", () => {
    const officialWorkspace = {
      ...v3Workspace,
      attendance: [{
        ...v2Workspace.attendance[0],
        classId: "class-1",
        source: "official",
        occurrenceKey: "class-1:1:09:00",
      }],
    };
    const storage = createMemoryStorage({ [WORKSPACE_STORAGE_KEY]: JSON.stringify(officialWorkspace) });
    expect(readWorkspace(storage).attendance[0]).toMatchObject({
      classId: "class-1",
      source: "official",
      occurrenceKey: "class-1:1:09:00",
    });
  });

  it("uses versioned storage keys", () => {
    expect(WORKSPACE_STORAGE_KEY).toBe("class-clock.student-workspace.v3");
    expect(LEGACY_V2_STORAGE_KEY).toBe("class-clock.student-workspace.v2");
    expect(LEGACY_WORKSPACE_STORAGE_KEY).toBe("class-clock.student-workspace.v1");
  });
});

describe("workspace storage write failures", () => {
  it("reports when browser storage accepts the workspace", () => {
    const storage = createMemoryStorage();
    expect(writeWorkspace(storage, EMPTY_WORKSPACE)).toBe(true);
  });

  it("returns false instead of throwing when browser storage is unavailable", () => {
    const storage = {
      getItem: () => null,
      setItem: () => {
        throw new Error("Storage quota exceeded");
      },
    };

    expect(() => writeWorkspace(storage, EMPTY_WORKSPACE)).not.toThrow();
    expect(writeWorkspace(storage, EMPTY_WORKSPACE)).toBe(false);
  });
});
