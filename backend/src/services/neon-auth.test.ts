import { describe, expect, it } from "vitest";
import { verifyNeonAuthToken } from "./neon-auth";

describe("verifyNeonAuthToken", () => {
  it("rejects an empty token before attempting remote key lookup", async () => {
    await expect(
      verifyNeonAuthToken("", "https://auth.example.test/.well-known/jwks.json"),
    ).rejects.toThrow("A bearer token is required.");
  });

  it("rejects a non-HTTPS JWKS URL", async () => {
    await expect(
      verifyNeonAuthToken("not-a-jwt", "http://auth.example.test/jwks.json"),
    ).rejects.toThrow("must use HTTPS");
  });

  it("rejects a malformed token", async () => {
    await expect(
      verifyNeonAuthToken("not-a-jwt", "https://auth.example.test/.well-known/jwks.json"),
    ).rejects.toThrow();
  });
});
