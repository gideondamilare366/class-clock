import { Hono } from "hono";
import { secureHeaders } from "hono/secure-headers";

export function createApp() {
  const app = new Hono();

  app.use("*", secureHeaders());

  app.get("/health", (context) =>
    context.json({
      status: "ok",
      service: "class-clock-api",
      version: "v1",
    }),
  );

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
