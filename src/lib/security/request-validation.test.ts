import { describe, expect, it } from "vitest";
import { isSameOrigin, readBoundedJsonBody } from "./request-validation";

describe("student API request origin validation", () => {
  it("accepts an exact same-origin request", () => {
    expect(isSameOrigin("https://classclock.example", "https://classclock.example/api/student-workspace")).toBe(true);
  });

  it.each([
    ["http://classclock.example", "https://classclock.example/api/student-workspace"],
    ["https://attacker.example", "https://classclock.example/api/student-workspace"],
    ["https://classclock.example:444", "https://classclock.example/api/student-workspace"],
    ["https://classclock.example/path", "https://classclock.example/api/student-workspace"],
    ["null", "https://classclock.example/api/student-workspace"],
    [null, "https://classclock.example/api/student-workspace"],
    ["not-a-url", "https://classclock.example/api/student-workspace"],
  ])("rejects an origin mismatch", (origin, requestUrl) => {
    expect(isSameOrigin(origin, requestUrl)).toBe(false);
  });
});

describe("student API bounded JSON body", () => {
  it("parses a body within the configured byte limit", async () => {
    expect(await readBoundedJsonBody(new Response('{"ok":true}').body, 11)).toEqual({
      ok: true,
      value: { ok: true },
    });
  });

  it("rejects an oversized stream", async () => {
    const body = new Response(JSON.stringify({ data: "x".repeat(300_000) })).body;
    expect(await readBoundedJsonBody(body, 240 * 1024)).toEqual({
      ok: false,
      reason: "too_large",
    });
  });

  it("rejects malformed JSON", async () => {
    expect(await readBoundedJsonBody(new Response('{"broken":').body, 100)).toEqual({
      ok: false,
      reason: "invalid_json",
    });
  });

  it("rejects invalid UTF-8", async () => {
    const body = new ReadableStream<Uint8Array>({
      start(controller) {
        controller.enqueue(new Uint8Array([0xff, 0xfe]));
        controller.close();
      },
    });
    expect(await readBoundedJsonBody(body, 100)).toEqual({
      ok: false,
      reason: "invalid_json",
    });
  });
});
