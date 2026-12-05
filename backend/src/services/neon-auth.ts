import { createRemoteJWKSet, jwtVerify, type JWTPayload } from "jose";
import type { MiddlewareHandler } from "hono";

type AuthVariables = {
  Variables: {
    userId: string;
    authClaims: JWTPayload;
  };
};

const keySets = new Map<string, ReturnType<typeof createRemoteJWKSet>>();

function getKeySet(jwksUrl: string): ReturnType<typeof createRemoteJWKSet> {
  const existing = keySets.get(jwksUrl);
  if (existing) return existing;

  const keySet = createRemoteJWKSet(new URL(jwksUrl));
  keySets.set(jwksUrl, keySet);
  return keySet;
}

/**
 * Verifies a Neon Auth access token against the branch's server-side JWKS URL.
 * Institution membership and role checks remain separate database responsibilities.
 */
export async function verifyNeonAuthToken(
  token: string,
  jwksUrl: string,
): Promise<JWTPayload & { sub: string }> {
  if (!token.trim()) throw new Error("A bearer token is required.");
  if (!jwksUrl.startsWith("https://")) {
    throw new Error("The Neon Auth JWKS URL must use HTTPS.");
  }

  const { payload } = await jwtVerify(token, getKeySet(jwksUrl));
  if (typeof payload.sub !== "string" || payload.sub.length === 0) {
    throw new Error("The access token does not contain a valid subject.");
  }

  return payload as JWTPayload & { sub: string };
}

/** Hono middleware that derives identity only from a verified bearer token. */
export function requireNeonAuth(
  jwksUrl: string,
): MiddlewareHandler<AuthVariables> {
  return async (context, next) => {
    const header = context.req.header("authorization");
    const match = header?.match(/^Bearer\s+(.+)$/i);
    if (!match?.[1]) {
      return context.json(
        { error: { code: "UNAUTHENTICATED", message: "A valid session is required." } },
        401,
      );
    }

    try {
      const claims = await verifyNeonAuthToken(match[1], jwksUrl);
      context.set("userId", claims.sub);
      context.set("authClaims", claims);
      await next();
    } catch {
      return context.json(
        { error: { code: "UNAUTHENTICATED", message: "The session is invalid or expired." } },
        401,
      );
    }
  };
}
