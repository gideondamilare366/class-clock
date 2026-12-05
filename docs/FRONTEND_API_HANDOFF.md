# Class Clock frontend integration handoff

This document is the integration contract for Gideon and anyone working on the Student or Admin frontend.

## One shared API

Both frontends call the same Class Clock API:

- Student frontend: uses the shared API for student-owned data.
- Admin frontend: uses the same API for institution-scoped administration.
- Super Admin frontend: uses the same API for platform-level operations, protected by a separate server-side platform permission.

Do not connect a browser directly to PostgreSQL, Cloudflare Hyperdrive, or the private Object Storage credentials. Do not put a Neon database URL, Hyperdrive connection string, AI Gateway token, storage secret, or Realtime signing secret in a `NEXT_PUBLIC_*` variable.

## API base URL

Configure the URL independently in each frontend.

Student app, root `.env.local`:

```dotenv
NEXT_PUBLIC_CLASS_CLOCK_API_URL=http://localhost:8787
```

Admin app, `admin-panel/.env.local`:

```dotenv
NEXT_PUBLIC_CLASS_CLOCK_API_URL=http://localhost:8787
```

Use the actual URL printed by the local Worker development command if it differs. Production URL will be supplied after the Worker is deployed and its API domain is configured. Do not invent or hardcode a production domain before then.

## Endpoints currently implemented

| Method | Path | Purpose | Status |
| --- | --- | --- | --- |
| GET | `/health` | Worker liveness check | Implemented |
| GET | `/health/ready` | Checks PostgreSQL through the `HYPERDRIVE` binding | Implemented; returns 503 until the binding exists |

Example:

```ts
const apiBaseUrl = process.env.NEXT_PUBLIC_CLASS_CLOCK_API_URL;

export async function checkApiHealth() {
  if (!apiBaseUrl) throw new Error("Class Clock API URL is not configured.");

  const response = await fetch(new URL("/health", apiBaseUrl), {
    headers: { Accept: "application/json" },
    cache: "no-store",
  });

  if (!response.ok) {
    throw new Error(`Class Clock API returned HTTP ${response.status}.`);
  }

  return response.json() as Promise<{
    status: "ok";
    service: "class-clock-api";
    version: string;
  }>;
}
```

## Data endpoints are not live yet

The following are planned API resources, not endpoints that the current branch claims to have implemented:

- `GET /v1/me`: verified user profile and active institution context.
- `GET /v1/institutions`: institutions available to the signed-in user.
- `GET /v1/timetable`: timetable for the active institution and student.
- `GET /v1/courses`: courses visible to the signed-in user.
- `GET /v1/admin/students`: Admin-only student directory.
- `GET /v1/admin/timetable`: Admin timetable management.
- `GET /v1/super-admin/institutions`: platform-level institution management.

Do not wire production UI to these paths until their handlers, schemas, authorization rules, and tests are merged. Until then, Gideon can build screens against typed mock data and the API health endpoint.

## Authentication and authorization

- The API derives the actor from a verified session/token. The frontend must never submit a trusted `userId`, role, or institution ID in request JSON.
- The backend checks active institution membership and role on every protected operation.
- Student, Course Representative, Admin, and Super Admin are distinct permission levels.
- Hiding a button or route is a UI convenience, not access control.
- The matric-number/password login policy and Neon Auth identity mapping are still being finalized. Do not ship a new email-based login or invent matric-number email aliases.
- The final browser auth transport and CORS allowlist will be configured once the frontend origins and sign-in flow are agreed. Do not store long-lived bearer tokens in localStorage.

## Error response shape

API errors use this structure:

```json
{
  "error": {
    "code": "NOT_FOUND",
    "message": "The requested resource was not found."
  }
}
```

Treat non-2xx responses as errors. Do not assume every response is a successful data payload.

## Cloudflare deployment handoff

The Worker is named `class-clock-api`. The code reads the Hyperdrive binding named `HYPERDRIVE`. The typed Cloudflare config attaches that binding when `CLOUDFLARE_HYPERDRIVE_ID` is configured in the deployment environment.

The Hyperdrive connection must use the restricted `class_clock_app` database role, direct Neon host (not the `-pooler` hostname), and disabled query caching. This is required because tenant identity and institution context are transaction-local and the application relies on immediate read-after-write behavior.

After the Hyperdrive ID is provisioned:
1. Add it as `CLOUDFLARE_HYPERDRIVE_ID` in the Cloudflare deployment environment.
2. Deploy the Worker.
3. Verify `GET /health/ready` returns HTTP 200.
4. Give Gideon the API base URL and this document.
5. Add the actual frontend origins to the API CORS policy before browser auth is enabled.

## What Gideon needs to do now

1. Keep the Student and Admin UIs separate as they are now.
2. Add the API base URL environment variable to each frontend.
3. Use a small shared fetch client for API calls.
4. Build screens against typed mock data until each data endpoint is implemented.
5. Do not put database/service secrets in either frontend.
6. Do not implement role switching as a substitute for server authentication.
