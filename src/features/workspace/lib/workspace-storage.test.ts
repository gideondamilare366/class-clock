import { describe, expect, it } from "vitest";
import { EMPTY_WORKSPACE } from "../types";
import { readWorkspace, WORKSPACE_STORAGE_KEY, writeWorkspace } from "./workspace-storage";

function createMemoryStorage(initialValue: string | null = null) {
  let value = initialValue;

  return {
    getItem: () => value,
    setItem: (_key: string, nextValue: string) => {
      value = nextValue;
    },
  };
}

describe("workspace storage", () => {
  it("returns an empty workspace when nothing has been saved", () => {
    expect(readWorkspace(createMemoryStorage())).toEqual(EMPTY_WORKSPACE);
  });

  it("writes and reads a valid workspace", () => {
    const storage = createMemoryStorage();
    const workspace = {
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

    writeWorkspace(storage, workspace);
    expect(readWorkspace(storage)).toEqual(workspace);
  });

  it("falls back safely when saved JSON is malformed", () => {
    expect(readWorkspace(createMemoryStorage("{not-json"))).toEqual(EMPTY_WORKSPACE);
  });

  it("rejects data with an invalid course record", () => {
    const invalid = JSON.stringify({ courses: [{ id: "c1" }], sessions: [], tasks: [] });
    expect(readWorkspace(createMemoryStorage(invalid))).toEqual(EMPTY_WORKSPACE);
  });

  it("uses a versioned storage key", () => {
    expect(WORKSPACE_STORAGE_KEY).toBe("class-clock.student-workspace.v1");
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
