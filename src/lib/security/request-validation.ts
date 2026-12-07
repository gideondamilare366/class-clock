export type BoundedJsonResult =
  | { ok: true; value: unknown }
  | { ok: false; reason: "too_large" | "invalid_json" };

export function isSameOrigin(originHeader: string | null, requestUrl: string): boolean {
  if (!originHeader) return false;
  try {
    const parsedOrigin = new URL(originHeader);
    return parsedOrigin.origin === originHeader && parsedOrigin.origin === new URL(requestUrl).origin;
  } catch {
    return false;
  }
}

export async function readBoundedJsonBody(
  body: ReadableStream<Uint8Array> | null,
  maxBytes: number,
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

    try {
      return { ok: true, value: JSON.parse(raw) as unknown };
    } catch {
      return { ok: false, reason: "invalid_json" };
    }
  } catch {
    try { await reader.cancel(); } catch { /* Stream is already closed. */ }
    return { ok: false, reason: "invalid_json" };
  } finally {
    reader.releaseLock();
  }
}
