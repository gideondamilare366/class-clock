export type StudentSessionMaterial = {
  access_token: string;
  refresh_token: string;
  expires_at: number | null;
  expires_in: number;
  token_type: string;
};

type LoginShapeInput = {
  resolvedUserId: string | null;
  authenticatedUserId: string | null;
  session: StudentSessionMaterial | null;
  passwordResetRequired: boolean;
};

const failure = {
  error: "Unable to sign in with those details.",
} as const;

export function shapeStudentLoginResponse(input: LoginShapeInput) {
  if (
    !input.resolvedUserId ||
    !input.authenticatedUserId ||
    input.authenticatedUserId !== input.resolvedUserId ||
    !input.session
  ) {
    return { status: 401 as const, body: failure };
  }

  return {
    status: 200 as const,
    body: {
      ...input.session,
      password_reset_required: input.passwordResetRequired,
    },
  };
}
