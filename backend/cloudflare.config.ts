import { bindings, defineConfig } from "cf/config";
import * as entrypoint from "./src/index.ts" with { type: "cf-worker" };

const hyperdriveId = process.env.CLOUDFLARE_HYPERDRIVE_ID;

export default defineConfig({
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
});
