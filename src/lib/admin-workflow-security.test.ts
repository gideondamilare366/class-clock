import { describe, expect, it } from "vitest";
import {
  isSameOrigin,
  isUuid,
  parseBoundedJson,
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

  it("accepts a valid matric verification decision", () => {
    expect(parseMatricVerificationDecision({
      membershipId: "a12f1000-1234-4234-8234-123456789abc",
      verified: false,
      method: "institution_registry",
    })).toEqual({
      membershipId: "a12f1000-1234-4234-8234-123456789abc",
      verified: false,
      method: "institution_registry",
    });
  });

  it.each([
    null,
    [],
    {},
    { membershipId: "bad", verified: true, method: "institution_registry" },
    { membershipId: "a12f1000-1234-4234-8234-123456789abc", verified: "true", method: "institution_registry" },
    { membershipId: "a12f1000-1234-4234-8234-123456789abc", verified: true, method: "admin" },
  ])("rejects malformed matric verification decisions", (value) => {
    expect(parseMatricVerificationDecision(value)).toBeNull();
  });
});
