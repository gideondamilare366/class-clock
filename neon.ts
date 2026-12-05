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
        NEON_STORAGE_BUCKET_PRIVATE: "student-private-files",
      },
    },
  },
  preview: {
    realtime: true,
  },
  branch: (branch) => {
    if (branch.isDefault) return {};
    if (!branch.exists) {
      return {
        ttl: "7d",
        postgres: {
          computeSettings: {
            autoscalingLimitMinCu: 0.25,
            autoscalingLimitMaxCu: 0.25,
          },
        },
      };
    }
    return {};
  },
});
