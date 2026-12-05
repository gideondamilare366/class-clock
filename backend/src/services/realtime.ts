import { createRealtime, rawSql } from "@neon/realtime/server";

export type NeonRealtimeEnvironment = {
  NEON_REALTIME_SECRET: string;
};

/** Server-side Realtime client. Never expose the shared secret to browser code. */
export function createNeonRealtime(environment: NeonRealtimeEnvironment) {
  if (!environment.NEON_REALTIME_SECRET.trim()) {
    throw new Error("Neon Realtime secret is missing.");
  }

  return createRealtime({
    secret: environment.NEON_REALTIME_SECRET,
    db: "neondb",
  });
}

/** A non-sensitive query used only to verify the Realtime service during health checks. */
export function createRealtimeHealthQuery() {
  return rawSql("SELECT 1 AS ok");
}
