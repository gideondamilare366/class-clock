import { describe, expect, it, vi } from "vitest";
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

  it("reports database readiness as unavailable until Hyperdrive is bound", async () => {
    const app = createApp();
    const response = await app.request("/health/ready");

    expect(response.status).toBe(503);
    await expect(response.json()).resolves.toEqual({
      status: "not_ready",
      service: "class-clock-api",
      dependencies: { postgres: "not_configured" },
    });
  });

  it("checks PostgreSQL through the Hyperdrive binding without exposing connection details", async () => {
    const verifyDatabase = vi.fn().mockResolvedValue(undefined);
    const app = createApp({ verifyDatabase });
    const response = await app.request(
      "/health/ready",
      {},
      { HYPERDRIVE: { connectionString: "postgres://test-only" } },
    );

    expect(response.status).toBe(200);
    expect(verifyDatabase).toHaveBeenCalledWith("postgres://test-only");
    await expect(response.json()).resolves.toEqual({
      status: "ready",
      service: "class-clock-api",
      dependencies: { postgres: "ok" },
    });
  });

  it("does not leak database errors or connection details", async () => {
    const verifyDatabase = vi.fn().mockRejectedValue(
      new Error("sensitive database connection string and password"),
    );
    const app = createApp({ verifyDatabase });
    const response = await app.request(
      "/health/ready",
      {},
      { HYPERDRIVE: { connectionString: "postgres://test-only" } },
    );

    expect(response.status).toBe(503);
    const body = await response.text();
    expect(body).not.toContain("sensitive");
    expect(body).not.toContain("test-only");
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
