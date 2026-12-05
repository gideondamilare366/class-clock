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

  it("returns a JSON 404 for unknown routes", async () => {
    const app = createApp();
    const response = await app.request("/not-a-real-route");

    expect(response.status).toBe(404);
    await expect(response.json()).resolves.toMatchObject({
      error: { code: "NOT_FOUND" },
    });
  });
});
