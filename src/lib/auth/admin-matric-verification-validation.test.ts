import { describe, expect, it } from "vitest";
import {
  isSameOrigin,
  isUuid,
  parseMatricVerificationDecision,
} from "../../../admin-panel/src/lib/matric-verification-validation";

describe("Admin matric verification request validation", () => {
  it("accepts a valid verify decision", () => {
    expect(parseMatricVerificationDecision({
      membershipId: "81000000-0000-4000-8000-000000000001",
      verified: true,
      method: "admin_roster_review",
      evidenceReference: "FUADSI registry ref 2026-001",
    })).toEqual({
      membershipId: "81000000-0000-4000-8000-000000000001",
      verified: true,
      method: "admin_roster_review",
      evidenceReference: "FUADSI registry ref 2026-001",
    });
  });

  it("accepts a valid reject decision", () => {
    expect(parseMatricVerificationDecision({
      membershipId: "81000000-0000-4000-8000-000000000001",
      verified: false,
      method: "admin_roster_review",
      evidenceReference: "FUADSI registry ref 2026-001",
    })?.verified).toBe(false);
  });

  it("rejects malformed membership IDs", () => {
    expect(parseMatricVerificationDecision({
      membershipId: "not-a-uuid",
      verified: true,
      method: "admin_roster_review",
    })).toBeNull();
  });

  it("rejects missing or non-boolean decisions", () => {
    expect(parseMatricVerificationDecision({
      membershipId: "81000000-0000-4000-8000-000000000001",
      verified: "true",
      method: "admin_roster_review",
    })).toBeNull();
  });

  it("rejects unapproved verification methods", () => {
    expect(parseMatricVerificationDecision({
      membershipId: "81000000-0000-4000-8000-000000000001",
      verified: true,
      method: "institution_registry",
      evidenceReference: "FUADSI registry ref 2026-001",
    })).toBeNull();
  });

  it("rejects null, arrays and primitive request bodies", () => {
    expect(parseMatricVerificationDecision(null)).toBeNull();
    expect(parseMatricVerificationDecision([])).toBeNull();
    expect(parseMatricVerificationDecision("decision")).toBeNull();
  });

  it("recognizes valid UUIDs only", () => {
    expect(isUuid("81000000-0000-4000-8000-000000000001")).toBe(true);
    expect(isUuid("bad-id")).toBe(false);
  });
});

describe("Admin same-origin request guard", () => {
  it("accepts the same origin", () => {
    expect(isSameOrigin("https://admin.classclock.example", "https://admin.classclock.example")).toBe(true);
  });

  it("rejects a different origin and missing Origin header", () => {
    expect(isSameOrigin("https://attacker.example", "https://admin.classclock.example")).toBe(false);
    expect(isSameOrigin(null, "https://admin.classclock.example")).toBe(false);
  });

  it("rejects malformed origin headers", () => {
    expect(isSameOrigin("not a URL", "https://admin.classclock.example")).toBe(false);
    expect(isSameOrigin("https://admin.classclock.example/path", "https://admin.classclock.example")).toBe(false);
  });
});
