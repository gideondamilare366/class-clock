import { describe, expect, it, vi } from "vitest";
import { requestAiCompletion } from "./ai-gateway";

describe("requestAiCompletion", () => {
  it("sends an authenticated OpenAI-compatible request to the branch gateway", async () => {
    const fetcher = vi.fn<typeof fetch>().mockResolvedValue(
      new Response(JSON.stringify({ choices: [] }), { status: 200 }),
    );

    await requestAiCompletion(
      {
        NEON_AI_GATEWAY_BASE_URL: "https://gateway.example.test/",
        NEON_AI_GATEWAY_TOKEN: "test-token",
      },
      { model: "test-model", messages: [{ role: "user", content: "ping" }] },
      fetcher,
    );

    expect(fetcher).toHaveBeenCalledWith(
      "https://gateway.example.test/v1/chat/completions",
      expect.objectContaining({
        method: "POST",
        headers: expect.objectContaining({
          authorization: "Bearer test-token",
        }),
      }),
    );
  });

  it("does not return upstream error bodies to callers", async () => {
    const fetcher = vi.fn<typeof fetch>().mockResolvedValue(
      new Response("sensitive provider response", { status: 429 }),
    );

    await expect(
      requestAiCompletion(
        {
          NEON_AI_GATEWAY_BASE_URL: "https://gateway.example.test",
          NEON_AI_GATEWAY_TOKEN: "test-token",
        },
        { model: "test-model", messages: [] },
        fetcher,
      ),
    ).rejects.toThrow("HTTP 429");
  });
});
