export const UUID_PATTERN = /^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i;

export type MatricVerificationMethod = "admin_roster_review";
export type MatricVerificationDecision = {
  membershipId: string;
  verified: boolean;
  method: MatricVerificationMethod;
  evidenceReference: string;
};

export function isUuid(value: unknown): value is string {
  return typeof value === "string" && UUID_PATTERN.test(value);
}

export function parseMatricVerificationDecision(value: unknown): MatricVerificationDecision | null {
  if (typeof value !== "object" || value === null || Array.isArray(value)) return null;
  const body = value as Record<string, unknown>;
  if (
    !isUuid(body.membershipId) ||
    typeof body.verified !== "boolean" ||
    body.method !== "admin_roster_review" ||
    typeof body.evidenceReference !== "string" ||
    body.evidenceReference.trim().length < 8 ||
    body.evidenceReference.trim().length > 500
  ) return null;

  return {
    membershipId: body.membershipId,
    verified: body.verified,
    method: body.method,
    evidenceReference: body.evidenceReference.trim(),
  };
}

export function isSameOrigin(origin: string | null, requestOrigin: string): boolean {
  if (!origin) return false;
  try {
    const parsedOrigin = new URL(origin);
    return parsedOrigin.origin === origin && parsedOrigin.origin === new URL(requestOrigin).origin;
  } catch {
    return false;
  }
}
