import { describe, expect, it } from "vitest";
import { createPrivateObjectStorage } from "./object-storage";

const environment = {
  AWS_ENDPOINT_URL_S3: "https://storage.example.test",
  AWS_REGION: "us-east-2",
  AWS_ACCESS_KEY_ID: "test-access-key",
  AWS_SECRET_ACCESS_KEY: "test-secret",
  NEON_STORAGE_BUCKET_PRIVATE: "student-private-files",
};

describe("createPrivateObjectStorage", () => {
  it("rejects unsafe object keys before signing", () => {
    const storage = createPrivateObjectStorage(environment);
    expect(() => storage.createUploadUrl("../private.txt", "text/plain")).toThrow(
      "safe, relative object key",
    );
    expect(() => storage.createDownloadUrl("/absolute.txt")).toThrow(
      "safe, relative object key",
    );
    storage.close();
  });

  it("rejects non-HTTPS endpoints", () => {
    expect(() =>
      createPrivateObjectStorage({
        ...environment,
        AWS_ENDPOINT_URL_S3: "http://storage.example.test",
      }),
    ).toThrow("must use HTTPS");
  });
});
