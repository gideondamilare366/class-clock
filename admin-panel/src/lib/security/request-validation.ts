export type BoundedJsonResult =
  | { ok: true; value: unknown }
  | { ok: false; reason: "too_large" | "invalid_json" };

const UUID_PATTERN = /^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i;

export function isUuid(value: unknown): value is string {
  return typeof value === "string" && UUID_PATTERN.test(value);
}

export function isSameOrigin(originHeader: string | null, requestOrigin: string): boolean {
  if (!originHeader) return false;
  try {
    const parsedOrigin = new URL(originHeader);
    return parsedOrigin.origin === originHeader && parsedOrigin.origin === new URL(requestOrigin).origin;
  } catch {
    return false;
  }
}

export function parseBoundedJson(raw: string, maxBytes = 4096): BoundedJsonResult {
  if (!Number.isSafeInteger(maxBytes) || maxBytes < 0) {
    throw new RangeError("maxBytes must be a non-negative safe integer");
  }
  if (new TextEncoder().encode(raw).byteLength > maxBytes) {
    return { ok: false, reason: "too_large" };
  }
  try {
    return { ok: true, value: JSON.parse(raw) as unknown };
  } catch {
    return { ok: false, reason: "invalid_json" };
  }
}

export async function readBoundedJsonBody(
  body: ReadableStream<Uint8Array> | null,
  maxBytes = 4096,
): Promise<BoundedJsonResult> {
  if (!body) return { ok: false, reason: "invalid_json" };
  if (!Number.isSafeInteger(maxBytes) || maxBytes < 0) {
    throw new RangeError("maxBytes must be a non-negative safe integer");
  }

  const reader = body.getReader();
  const chunks: Uint8Array[] = [];
  let totalBytes = 0;
  try {
    while (true) {
      const { done, value } = await reader.read();
      if (done) break;
      totalBytes += value.byteLength;
      if (totalBytes > maxBytes) {
        await reader.cancel();
        return { ok: false, reason: "too_large" };
      }
      chunks.push(value);
    }

    const combined = new Uint8Array(totalBytes);
    let offset = 0;
    for (const chunk of chunks) {
      combined.set(chunk, offset);
      offset += chunk.byteLength;
    }

    let raw: string;
    try {
      raw = new TextDecoder("utf-8", { fatal: true }).decode(combined);
    } catch {
      return { ok: false, reason: "invalid_json" };
    }
    return parseBoundedJson(raw, maxBytes);
  } catch {
    try { await reader.cancel(); } catch { /* Stream is already closed. */ }
    return { ok: false, reason: "invalid_json" };
  } finally {
    reader.releaseLock();
  }
}
