import { Client } from "pg";
import { Hono } from "hono";
import { secureHeaders } from "hono/secure-headers";

type WorkerBindings = {
  HYPERDRIVE?: {
    connectionString: string;
  };
};

type AppOptions = {
  /** Injected in tests; production uses a short-lived pg.Client over Hyperdrive. */
  verifyDatabase?: (connectionString: string) => Promise<void>;
};

async function verifyPostgres(connectionString: string): Promise<void> {
  const client = new Client({ connectionString });
  let connected = false;

  try {
    await client.connect();
    connected = true;
    await client.query("SELECT 1 AS ok");
  } finally {
    if (connected) await client.end();
  }
}

export function createApp(options: AppOptions = {}) {
  const app = new Hono<{ Bindings: WorkerBindings }>();

  app.use("*", secureHeaders());

  app.get("/health", (context) =>
    context.json({
      status: "ok",
      service: "class-clock-api",
      version: "v1",
    }),
  );

  app.get("/health/ready", async (context) => {
    const connectionString = context.env.HYPERDRIVE?.connectionString;

    if (!connectionString) {
      return context.json(
        {
          status: "not_ready",
          service: "class-clock-api",
          dependencies: { postgres: "not_configured" },
        },
        503,
      );
    }

    try {
      await (options.verifyDatabase ?? verifyPostgres)(connectionString);
      return context.json({
        status: "ready",
        service: "class-clock-api",
        dependencies: { postgres: "ok" },
      });
    } catch {
      return context.json(
        {
          status: "not_ready",
          service: "class-clock-api",
          dependencies: { postgres: "unavailable" },
        },
        503,
      );
    }
  });

  app.notFound((context) =>
    context.json(
      {
        error: {
          code: "NOT_FOUND",
          message: "The requested resource was not found.",
        },
      },
      404,
    ),
  );

  app.onError((error, context) => {
    console.error(
      JSON.stringify({
        event: "api.unhandled_error",
        errorName: error.name,
      }),
    );

    return context.json(
      {
        error: {
          code: "INTERNAL_SERVER_ERROR",
          message: "An unexpected error occurred.",
        },
      },
      500,
    );
  });

  return app;
}
