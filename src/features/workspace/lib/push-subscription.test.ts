import { describe, expect, it } from "vitest";
import { urlBase64ToUint8Array } from "./push-subscription";

describe("urlBase64ToUint8Array", () => {
  it("decodes URL-safe base64 application server keys", () => {
    const result = urlBase64ToUint8Array("AQIDBA");
    expect(Array.from(result)).toEqual([1, 2, 3, 4]);
  });

  it("rejects malformed application server keys", () => {
    expect(() => urlBase64ToUint8Array("not a key")).toThrow("Invalid application server key.");
  });
});
