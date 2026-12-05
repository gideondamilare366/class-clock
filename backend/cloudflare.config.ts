import { bindings, defineConfig } from "cf/config";
import * as entrypoint from "./src/index.ts" with { type: "cf-worker" };

export default defineConfig(({ isPreview }) => {
  // Resource IDs are deployment configuration, not credentials. Keep separate
  // preview and production Hyperdrive IDs in Cloudflare Workers Builds.
  const hyperdriveId = isPreview
    ? process.env.CF_HYPERDRIVE_PREVIEW_ID
    : process.env.CF_HYPERDRIVE_PRODUCTION_ID;

  return {
    worker: {
      name: "class-clock-api",
      entrypoint,
      compatibilityDate: "2026-12-05",
      compatibilityFlags: ["nodejs_compat"],
      env: hyperdriveId
        ? {
            HYPERDRIVE: bindings.hyperdrive({ id: hyperdriveId }),
          }
        : {},
      observability: {
        enabled: true,
        headSamplingRate: 1,
        redactQueryString: true,
        logs: {
          enabled: true,
          headSamplingRate: 1,
          invocationLogs: true,
          persist: true,
        },
        traces: {
          enabled: true,
          headSamplingRate: 0.05,
          persist: true,
        },
      },
    },
  };
});
