import { defineConfig } from "@neon/config/v1";

export default defineConfig({
  auth: true,
  aiGateway: true,
  buckets: {
    uploads: { access: "public_read" },
    "student-private-files": { access: "private" },
  },
  functions: {
    healthcheck: {
      name: "Class Clock service health check",
      source: "backend/neon-functions/health.ts",
      env: {
        NEON_HEALTHCHECK_TOKEN: {
          value: process.env.NEON_HEALTHCHECK_TOKEN,
          required: true,
        },
        NEON_REALTIME_SECRET: {
          value: process.env.NEON_REALTIME_SECRET,
          required: true,
        },
        NEON_STORAGE_BUCKET_PRIVATE: {
          value: "student-private-files",
          required: true,
        },
      },
    },
  },
  preview: {
    realtime: true,
  },
});
