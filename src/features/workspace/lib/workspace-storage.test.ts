import { describe, expect, it } from "vitest";
import { EMPTY_WORKSPACE } from "../types";
import {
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

describe("workspace storage", () => {
  it("returns an empty workspace when nothing has been saved", () => {
    expect(readWorkspace(createMemoryStorage())).toEqual(EMPTY_WORKSPACE);
  });

  it("writes and reads a valid v2 workspace", () => {
    const storage = createMemoryStorage();
    const workspace = {
      ...legacyWorkspace,
      attendance: [{
        id: "a1",
        sessionId: "s1",
        courseId: "c1",
        date: "2026-12-01",
        status: "present" as const,
      }],
    };

    expect(writeWorkspace(storage, workspace)).toBe(true);
    expect(readWorkspace(storage)).toEqual(workspace);
  });

  it("migrates valid v1 workspace data without losing courses, classes or tasks", () => {
    const storage = createMemoryStorage({
      [LEGACY_WORKSPACE_STORAGE_KEY]: JSON.stringify(legacyWorkspace),
    });

    expect(readWorkspace(storage)).toEqual({
      ...legacyWorkspace,
      attendance: [],
    });
  });

  it("removes stale v1 data after a successful v2 write", () => {
    const storage = createMemoryStorage({
      [LEGACY_WORKSPACE_STORAGE_KEY]: JSON.stringify(legacyWorkspace),
    });
    const migrated = { ...legacyWorkspace, attendance: [] };

    expect(writeWorkspace(storage, migrated)).toBe(true);
    expect(storage.getItem(LEGACY_WORKSPACE_STORAGE_KEY)).toBeNull();
    expect(readWorkspace(storage)).toEqual(migrated);
  });

  it("falls back safely when saved JSON is malformed", () => {
    const storage = createMemoryStorage({
      [WORKSPACE_STORAGE_KEY]: "{not-json",
    });
    expect(readWorkspace(storage)).toEqual(EMPTY_WORKSPACE);
  });

  it("recovers v1 data when the newer v2 value is malformed", () => {
    const storage = createMemoryStorage({
      [WORKSPACE_STORAGE_KEY]: "{not-json",
      [LEGACY_WORKSPACE_STORAGE_KEY]: JSON.stringify(legacyWorkspace),
    });

    expect(readWorkspace(storage)).toEqual({
      ...legacyWorkspace,
      attendance: [],
    });
  });

  it("rejects data with an invalid course record", () => {
    const invalid = JSON.stringify({
      courses: [{ id: "c1" }],
      sessions: [],
      tasks: [],
      attendance: [],
    });
    const storage = createMemoryStorage({ [WORKSPACE_STORAGE_KEY]: invalid });
    expect(readWorkspace(storage)).toEqual(EMPTY_WORKSPACE);
  });

  it("rejects attendance records with an unsupported status", () => {
    const invalid = JSON.stringify({
      ...legacyWorkspace,
      attendance: [{
        id: "a1",
        sessionId: "s1",
        courseId: "c1",
        date: "2026-12-01",
        status: "unknown",
      }],
    });
    const storage = createMemoryStorage({ [WORKSPACE_STORAGE_KEY]: invalid });
    expect(readWorkspace(storage)).toEqual(EMPTY_WORKSPACE);
  });

  it("rejects impossible calendar dates in attendance records", () => {
    const invalid = JSON.stringify({
      ...legacyWorkspace,
      attendance: [{
        id: "a1",
        sessionId: "s1",
        courseId: "c1",
        date: "2026-02-31",
        status: "present",
      }],
    });
    const storage = createMemoryStorage({ [WORKSPACE_STORAGE_KEY]: invalid });
    expect(readWorkspace(storage)).toEqual(EMPTY_WORKSPACE);
  });

  it("uses a versioned storage key and preserves the v1 migration key", () => {
    expect(WORKSPACE_STORAGE_KEY).toBe("class-clock.student-workspace.v2");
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
