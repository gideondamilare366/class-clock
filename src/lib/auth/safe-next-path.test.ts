import { describe, expect, it } from "vitest";
import { safeNextPath } from "./safe-next-path";

describe("safeNextPath", () => {
  it("preserves a relative in-app route", () => {
    expect(safeNextPath("/onboarding")).toBe("/onboarding");
  });

  it("preserves an in-app route with a query string", () => {
    expect(safeNextPath("/onboarding?source=google")).toBe("/onboarding?source=google");
  });

  it("rejects absolute external URLs", () => {
    expect(safeNextPath("https://attacker.example")).toBe("/onboarding");
  });

  it("rejects protocol-relative redirects", () => {
    expect(safeNextPath("//attacker.example")).toBe("/onboarding");
  });

  it("rejects backslash-based redirect confusion", () => {
    expect(safeNextPath("/\\\\attacker.example")).toBe("/onboarding");
  });

  it("rejects missing destinations", () => {
    expect(safeNextPath(null)).toBe("/onboarding");
    expect(safeNextPath("")).toBe("/onboarding");
  });
});
