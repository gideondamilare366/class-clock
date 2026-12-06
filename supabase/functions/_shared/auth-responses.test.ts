import { assertEquals } from "jsr:@std/assert@1";
import { shapeStudentLoginResponse } from "./auth-responses.ts";

Deno.test("unknown matric and existing account with wrong password have identical failure responses", () => {
  const unknown = shapeStudentLoginResponse({
    resolvedUserId: null,
    authenticatedUserId: null,
    session: null,
    passwordResetRequired: false,
  });
  const existingWrongPassword = shapeStudentLoginResponse({
    resolvedUserId: "synthetic-user-id",
    authenticatedUserId: null,
    session: null,
    passwordResetRequired: false,
  });
  const suspended = shapeStudentLoginResponse({
    resolvedUserId: null,
    authenticatedUserId: null,
    session: null,
    passwordResetRequired: false,
  });

  assertEquals(unknown, existingWrongPassword);
  assertEquals(unknown, suspended);
  assertEquals(unknown.status, 401);
});

Deno.test("a mismatched Auth identity never receives a session", () => {
  const result = shapeStudentLoginResponse({
    resolvedUserId: "synthetic-roster-user",
    authenticatedUserId: "different-synthetic-user",
    session: {
      access_token: "synthetic-access-token",
      refresh_token: "synthetic-refresh-token",
      expires_at: 1,
      expires_in: 3600,
      token_type: "bearer",
    },
    passwordResetRequired: false,
  });

  assertEquals(result, {
    status: 401,
    body: { error: "Unable to sign in with those details." },
  });
});

Deno.test("successful login returns session material and reset requirement only", () => {
  const result = shapeStudentLoginResponse({
    resolvedUserId: "synthetic-user-id",
    authenticatedUserId: "synthetic-user-id",
    session: {
      access_token: "synthetic-access-token",
      refresh_token: "synthetic-refresh-token",
      expires_at: 1,
      expires_in: 3600,
      token_type: "bearer",
    },
    passwordResetRequired: true,
  });

  if (result.status !== 200) throw new Error("Expected a successful login response.");
  assertEquals(result.body.password_reset_required, true);
  assertEquals("email" in result.body, false);
});
