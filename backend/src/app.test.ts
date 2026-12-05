import { describe, expect, it } from "vitest";
import { createApp } from "./app";

describe("Class Clock API", () => {
  it("returns a machine-readable health response", async () => {
    const app = createApp();
    const response = await app.request("/health");

    expect(response.status).toBe(200);
    expect(response.headers.get("content-type")).toContain("application/json");
    expect(response.headers.get("x-content-type-options")).toBe("nosniff");
    await expect(response.json()).resolves.toEqual({
      status: "ok",
      service: "class-clock-api",
      version: "v1",
    });
  });

  it("returns ready when Hyperdrive answers a database query", async () => {
    let receivedConnectionString = "";
    const app = createApp({
      checkDatabase: async (connectionString) => {
        receivedConnectionString = connectionString;
      },
    });

    const response = await app.request(
      "/ready",
      {},
      { HYPERDRIVE: { connectionString: "postgresql://test.invalid/db" } },
    );

    expect(receivedConnectionString).toBe("postgresql://test.invalid/db");
    expect(response.status).toBe(200);
    await expect(response.json()).resolves.toEqual({
      status: "ready",
      service: "class-clock-api",
      version: "v1",
    });
  });

  it("returns not-ready when the Hyperdrive binding is missing", async () => {
    const app = createApp();
    const response = await app.request("/ready");

    expect(response.status).toBe(503);
    await expect(response.json()).resolves.toMatchObject({
      status: "not_ready",
      error: { code: "DATABASE_BINDING_MISSING" },
    });
  });

  it("does not expose database driver errors from the readiness endpoint", async () => {
    const app = createApp({
      checkDatabase: async () => {
        throw new Error("private database hostname and password must not leak");
      },
    });

    const response = await app.request(
      "/ready",
      {},
      { HYPERDRIVE: { connectionString: "postgresql://test.invalid/db" } },
    );
    const body = await response.text();

    expect(response.status).toBe(503);
    expect(body).toContain("DATABASE_UNAVAILABLE");
    expect(body).not.toContain("private database hostname");
    expect(body).not.toContain("password");
  });

  it("returns a JSON 404 for unknown routes", async () => {
    const app = createApp();
    const response = await app.request("/not-a-real-route");

    expect(response.status).toBe(404);
    await expect(response.json()).resolves.toMatchObject({
      error: { code: "NOT_FOUND" },
    });
  });
});
