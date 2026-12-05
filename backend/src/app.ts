import { Client } from "pg";
import { Hono } from "hono";
import { secureHeaders } from "hono/secure-headers";
import type { AppEnvironment } from "./env";

type AppDependencies = {
  checkDatabase?: (connectionString: string) => Promise<void>;
};

async function checkDatabaseConnection(connectionString: string): Promise<void> {
  const client = new Client({ connectionString });
  let connected = false;

  try {
    await client.connect();
    connected = true;
    await client.query("SELECT 1");
  } finally {
    if (connected) {
      await client.end();
    }
  }
}

export function createApp(dependencies: AppDependencies = {}) {
  const app = new Hono<AppEnvironment>();
  const verifyDatabase = dependencies.checkDatabase ?? checkDatabaseConnection;

  app.use("*", secureHeaders());

  // Liveness: confirms that the Worker process is responding.
  app.get("/health", (context) =>
    context.json({
      status: "ok",
      service: "class-clock-api",
      version: "v1",
    }),
  );

  // Readiness: confirms the configured Hyperdrive origin can answer a query.
  // Never return connection strings, hostnames, or driver error details.
  app.get("/ready", async (context) => {
    const connectionString = context.env?.HYPERDRIVE?.connectionString;

    if (!connectionString) {
      return context.json(
        {
          status: "not_ready",
          service: "class-clock-api",
          version: "v1",
          error: { code: "DATABASE_BINDING_MISSING" },
        },
        503,
      );
    }

    try {
      await verifyDatabase(connectionString);
      return context.json({
        status: "ready",
        service: "class-clock-api",
        version: "v1",
      });
    } catch (error) {
      console.error(
        JSON.stringify({
          event: "api.database_readiness_failed",
          errorName: error instanceof Error ? error.name : "UnknownError",
        }),
      );

      return context.json(
        {
          status: "not_ready",
          service: "class-clock-api",
          version: "v1",
          error: {
            code: "DATABASE_UNAVAILABLE",
            message: "The database is temporarily unavailable.",
          },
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
