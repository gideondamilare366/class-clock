import { describe, expect, it } from "vitest";
import {
  isSameOrigin,
  isUuid,
  parseBoundedJson,
  readBoundedJsonBody,
} from "../../admin-panel/src/lib/security/request-validation";
import {
  parseMatricVerificationDecision,
} from "../../admin-panel/src/lib/matric-verification-validation";

describe("Admin API request boundary validation", () => {
  it("accepts a well-formed UUID", () => {
    expect(isUuid("a12f1000-1234-4234-8234-123456789abc")).toBe(true);
  });

  it.each([
    null,
    undefined,
    "",
    "not-a-uuid",
    "a12f1000-1234-4234-7234-123456789abc",
    "a12f1000-1234-4234-8234-123456789abcz",
  ])("rejects invalid UUID input: %s", (value) => {
    expect(isUuid(value)).toBe(false);
  });

  it("accepts the exact same origin despite URL path and default-port normalization", () => {
    expect(isSameOrigin("https://classclock.example/path", "https://classclock.example:443")).toBe(true);
  });

  it.each([
    ["https://attacker.example", "https://classclock.example"],
    ["http://classclock.example", "https://classclock.example"],
    ["null", "https://classclock.example"],
    ["not a URL", "https://classclock.example"],
    [null, "https://classclock.example"],
  ])("rejects cross-origin or missing Origin headers", (origin, requestOrigin) => {
    expect(isSameOrigin(origin, requestOrigin)).toBe(false);
  });

  it("parses a bounded JSON object", () => {
    expect(parseBoundedJson('{"membershipId":"x"}')).toEqual({
      ok: true,
      value: { membershipId: "x" },
    });
  });

  it("rejects malformed JSON", () => {
    expect(parseBoundedJson('{"membershipId":')).toEqual({
      ok: false,
      reason: "invalid_json",
    });
  });

  it("rejects payloads above the byte limit", () => {
    expect(parseBoundedJson(JSON.stringify({ data: "x".repeat(4096) }), 4096)).toEqual({
      ok: false,
      reason: "too_large",
    });
  });

  it("measures UTF-8 bytes rather than JavaScript character count", () => {
    expect(parseBoundedJson('"éé"', 6)).toEqual({ ok: true, value: "éé" });
    expect(parseBoundedJson('"ééé"', 6)).toEqual({ ok: false, reason: "too_large" });
  });

  it("streams a JSON body within the byte limit", async () => {
    const body = new Response('{"ok":true}').body;
    expect(await readBoundedJsonBody(body, 11)).toEqual({
      ok: true,
      value: { ok: true },
    });
  });

  it("rejects an oversized streamed body before buffering the full payload", async () => {
    const body = new Response(JSON.stringify({ data: "x".repeat(5000) })).body;
    expect(await readBoundedJsonBody(body, 4096)).toEqual({
      ok: false,
      reason: "too_large",
    });
  });

  it("decodes UTF-8 correctly when a character spans stream chunks", async () => {
    const bytes = new TextEncoder().encode('"éé"');
    const body = new ReadableStream<Uint8Array>({
      start(controller) {
        controller.enqueue(bytes.slice(0, 3));
        controller.enqueue(bytes.slice(3));
        controller.close();
      },
    });
    expect(await readBoundedJsonBody(body, 6)).toEqual({
      ok: true,
      value: "éé",
    });
  });

  it("rejects a missing or malformed request stream", async () => {
    expect(await readBoundedJsonBody(null)).toEqual({
      ok: false,
      reason: "invalid_json",
    });
    const body = new ReadableStream<Uint8Array>({
      start(controller) {
        controller.enqueue(new Uint8Array([0xff, 0xfe]));
        controller.close();
      },
    });
    expect(await readBoundedJsonBody(body)).toEqual({
      ok: false,
      reason: "invalid_json",
    });
  });

  it("accepts a valid matric verification decision", () => {
    expect(parseMatricVerificationDecision({
      membershipId: "a12f1000-1234-4234-8234-123456789abc",
      verified: false,
      method: "admin_roster_review",
      evidenceReference: "FUADSI registry ref 2026-001",
    })).toEqual({
      membershipId: "a12f1000-1234-4234-8234-123456789abc",
      verified: false,
      method: "admin_roster_review",
      evidenceReference: "FUADSI registry ref 2026-001",
    });
  });

  it.each([
    null,
    [],
    {},
    { membershipId: "bad", verified: true, method: "institution_registry" },
    { membershipId: "a12f1000-1234-4234-8234-123456789abc", verified: "true", method: "institution_registry" },
    { membershipId: "a12f1000-1234-4234-8234-123456789abc", verified: true, method: "admin_roster_review", evidenceReference: "short" },
    { membershipId: "a12f1000-1234-4234-8234-123456789abc", verified: true, method: "institution_registry", evidenceReference: "FUADSI registry ref 2026-001" },
  ])("rejects malformed matric verification decisions", (value) => {
    expect(parseMatricVerificationDecision(value)).toBeNull();
  });
});
