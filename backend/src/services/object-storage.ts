import {
  GetObjectCommand,
  PutObjectCommand,
  S3Client,
} from "@aws-sdk/client-s3";
import { getSignedUrl } from "@aws-sdk/s3-request-presigner";

export type NeonStorageEnvironment = {
  AWS_ENDPOINT_URL_S3: string;
  AWS_REGION: string;
  AWS_ACCESS_KEY_ID: string;
  AWS_SECRET_ACCESS_KEY: string;
  NEON_STORAGE_BUCKET_PRIVATE: string;
};

function assertSafeObjectKey(key: string): void {
  if (
    !key ||
    key.startsWith("/") ||
    key.split("/").some((segment) => segment === ".." || segment === ".") ||
    /[\u0000-\u001f]/.test(key)
  ) {
    throw new Error("A safe, relative object key is required.");
  }
}

/** Creates a private-bucket client. Never use the public uploads bucket for student records. */
export function createPrivateObjectStorage(environment: NeonStorageEnvironment) {
  if (!environment.AWS_ENDPOINT_URL_S3.startsWith("https://")) {
    throw new Error("Neon Object Storage must use HTTPS.");
  }

  const client = new S3Client({
    region: environment.AWS_REGION,
    endpoint: environment.AWS_ENDPOINT_URL_S3,
    forcePathStyle: true,
    requestChecksumCalculation: "WHEN_REQUIRED",
    credentials: {
      accessKeyId: environment.AWS_ACCESS_KEY_ID,
      secretAccessKey: environment.AWS_SECRET_ACCESS_KEY,
    },
  });

  return {
    createUploadUrl(key: string, contentType: string, expiresInSeconds = 300) {
      assertSafeObjectKey(key);
      const expiresIn = Math.min(Math.max(expiresInSeconds, 60), 900);
      return getSignedUrl(
        client,
        new PutObjectCommand({
          Bucket: environment.NEON_STORAGE_BUCKET_PRIVATE,
          Key: key,
          ContentType: contentType,
        }),
        { expiresIn },
      );
    },

    createDownloadUrl(key: string, expiresInSeconds = 300) {
      assertSafeObjectKey(key);
      const expiresIn = Math.min(Math.max(expiresInSeconds, 60), 900);
      return getSignedUrl(
        client,
        new GetObjectCommand({
          Bucket: environment.NEON_STORAGE_BUCKET_PRIVATE,
          Key: key,
        }),
        { expiresIn },
      );
    },

    close() {
      client.destroy();
    },
  };
}
