export type AiGatewayMessage = {
  role: "system" | "user" | "assistant";
  content: string;
};

export type AiGatewayEnvironment = {
  NEON_AI_GATEWAY_BASE_URL: string;
  NEON_AI_GATEWAY_TOKEN: string;
};

export type ChatCompletionInput = {
  model: string;
  messages: AiGatewayMessage[];
  temperature?: number;
  max_tokens?: number;
};

/** Server-side OpenAI-compatible client for Neon AI Gateway. */
export async function requestAiCompletion(
  environment: AiGatewayEnvironment,
  input: ChatCompletionInput,
  fetcher: typeof fetch = fetch,
): Promise<unknown> {
  const baseUrl = environment.NEON_AI_GATEWAY_BASE_URL.replace(/\/+$/, "");
  if (!baseUrl.startsWith("https://")) {
    throw new Error("Neon AI Gateway must use HTTPS.");
  }
  if (!environment.NEON_AI_GATEWAY_TOKEN.trim()) {
    throw new Error("Neon AI Gateway token is missing.");
  }

  const response = await fetcher(`${baseUrl}/v1/chat/completions`, {
    method: "POST",
    headers: {
      authorization: `Bearer ${environment.NEON_AI_GATEWAY_TOKEN}`,
      "content-type": "application/json",
    },
    body: JSON.stringify(input),
  });

  if (!response.ok) {
    throw new Error(`Neon AI Gateway returned HTTP ${response.status}.`);
  }

  return response.json();
}
