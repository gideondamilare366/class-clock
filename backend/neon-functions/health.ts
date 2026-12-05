import { randomUUID } from "node:crypto";
import {
  DeleteObjectCommand,
  GetObjectCommand,
  PutObjectCommand,
  S3Client,
} from "@aws-sdk/client-s3";
import { attachDatabasePool } from "@neon/functions";
import { createRealtime } from "@neon/realtime/server";
import { rawSql } from "@neon/realtime/server";
import { Pool } from "pg";

const databaseUrl = process.env.DATABASE_URL;
const pool = databaseUrl ? new Pool({ connectionString: databaseUrl, max: 2 }) : null;
if (pool) attachDatabasePool(pool);

function failure(error: unknown) {
  return error instanceof Error ? error.message : "unknown_error";
}

export default {
  async fetch(request: Request): Promise<Response> {
    if (request.method !== "GET" || new URL(request.url).pathname !== "/health") {
      return Response.json({ error: "not_found" }, { status: 404 });
    }

    const expectedToken = process.env.NEON_HEALTHCHECK_TOKEN;
    if (
      !expectedToken ||
      request.headers.get("authorization") !== `Bearer ${expectedToken}`
    ) {
      return Response.json({ error: "unauthorized" }, { status: 401 });
    }

    const checks: Record<string, { status: string; [key: string]: unknown }> = {};

    try {
      if (!pool) throw new Error("DATABASE_URL is missing.");
      const result = await pool.query(
        "SELECT current_database() AS database, current_user AS role, 1 AS ok",
      );
      checks.postgres = {
        status: "passed",
        database: result.rows[0]?.database,
        role: result.rows[0]?.role,
      };
    } catch (error) {
      checks.postgres = { status: "failed", error: failure(error) };
    }

    try {
      const authBaseUrl = process.env.NEON_AUTH_BASE_URL;
      if (!authBaseUrl) throw new Error("NEON_AUTH_BASE_URL is missing.");
      const response = await fetch(`${authBaseUrl.replace(/\/$/, "")}/get-session`);
      if (!response.ok) throw new Error(`Neon Auth returned HTTP ${response.status}.`);
      checks.auth = { status: "passed", unauthenticatedSessionCheck: true };
    } catch (error) {
      checks.auth = { status: "failed", error: failure(error) };
    }

    try {
      const endpoint = process.env.AWS_ENDPOINT_URL_S3;
      const region = process.env.AWS_REGION;
      const accessKeyId = process.env.AWS_ACCESS_KEY_ID;
      const secretAccessKey = process.env.AWS_SECRET_ACCESS_KEY;
      const bucket = process.env.NEON_STORAGE_BUCKET_PRIVATE;
      if (!endpoint || !region || !accessKeyId || !secretAccessKey || !bucket) {
        throw new Error("Neon Object Storage environment variables are incomplete.");
      }

      const s3 = new S3Client({
        region,
        endpoint,
        forcePathStyle: true,
        requestChecksumCalculation: "WHEN_REQUIRED",
        credentials: { accessKeyId, secretAccessKey },
      });
      const key = `_healthcheck/${randomUUID()}.txt`;
      const payload = "class-clock-neon-storage-check";
      try {
        await s3.send(
          new PutObjectCommand({
            Bucket: bucket,
            Key: key,
            Body: payload,
            ContentType: "text/plain",
          }),
        );
        const downloaded = await s3.send(
          new GetObjectCommand({ Bucket: bucket, Key: key }),
        );
        const body = await downloaded.Body?.transformToString();
        if (body !== payload) throw new Error("Stored object did not match uploaded content.");
        await s3.send(new DeleteObjectCommand({ Bucket: bucket, Key: key }));
        checks.objectStorage = {
          status: "passed",
          bucket,
          upload: true,
          download: true,
          delete: true,
        };
      } finally {
        s3.destroy();
      }
    } catch (error) {
      checks.objectStorage = { status: "failed", error: failure(error) };
    }

    try {
      const secret = process.env.NEON_REALTIME_SECRET;
      if (!secret) throw new Error("NEON_REALTIME_SECRET is missing.");
      const realtime = createRealtime({ secret, db: "neondb" });
      const sealed = await realtime.seal({ query: rawSql("SELECT 1 AS ok") });
      if (!sealed) throw new Error("Realtime did not return a sealed query.");
      checks.realtime = { status: "passed", sealedQueryCreated: true };
    } catch (error) {
      checks.realtime = { status: "failed", error: failure(error) };
    }

    const aiConfigured = Boolean(
      process.env.NEON_AI_GATEWAY_BASE_URL && process.env.NEON_AI_GATEWAY_TOKEN,
    );
    checks.aiGateway = aiConfigured
      ? { status: "configured", inferenceTest: "skipped_to_avoid_billable_model_usage" }
      : { status: "failed", error: "Neon AI Gateway environment variables are missing." };

    const failures = Object.values(checks).filter((check) => check.status === "failed").length;
    return Response.json(
      { status: failures === 0 ? "ok" : "degraded", checks },
      { status: failures === 0 ? 200 : 503 },
    );
  },
};
