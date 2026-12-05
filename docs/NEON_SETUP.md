# Class Clock Neon setup

## Linked project

- Organization: `org-shy-lab-39396509`
- Project: `plain-voice-47015904`
- Production branch: `production`
- Region: AWS US East (Ohio), `aws-us-east-2`
- PostgreSQL: 18

The repository is linked through `.neon`. The desired service configuration is declared in the root `neon.ts`.

## Services

- PostgreSQL: shared multi-institution schema with RLS.
- Managed Neon Auth: enabled. Public sign-up is disabled on production until the student identity/onboarding flow is finalized.
- AI Gateway: enabled. The application client is server-side only; do not expose its token to browser code.
- Object Storage: `student-private-files` is private. The existing `uploads` bucket remains public-read and must not store student records or other private material.
- Realtime: enabled. The shared secret is server-side only. Neon Realtime rejects queries over tables with PostgreSQL RLS enabled, so do not expose timetable, student-profile, enrollment, or other RLS-protected tables through Realtime. Use it only for non-sensitive queries over tables without RLS until a reviewed data model exists.
- Neon Functions: the protected `healthcheck` function tests PostgreSQL, Auth reachability, private storage upload/download/delete, and Realtime query sealing. It reports AI Gateway configuration without issuing a billable model request.

## Environment

Copy `.env.example` to `.env.local`. The real environment file must never be committed. Neon Function runtime variables are injected by Neon when the config is deployed.

The database URL uses the restricted `class_clock_app` role. The Worker production database connection should use Cloudflare Hyperdrive with a direct (non-pooler) Neon origin and caching disabled, because tenant context is transaction-local.

## Authentication decision still required

The current product login requirement is matric-number plus password. Neon Managed Auth currently exposes email/password sign-in. Do not replace the matric-number login with email login or invent an email alias until the product owner approves the identity mapping and account-recovery policy. The backend JWT verifier is ready for signed Neon Auth tokens, but no public signup or student login UI is enabled.

## Deployment

After installing and authenticating the Neon CLI in a terminal with access to npm:

```bash
npm i -g neon@latest
neon login
neon init -y --org-id org-shy-lab-39396509 --project-id plain-voice-47015904 --branch production --services postgres,auth,ai-gateway,object-storage,functions,realtime
neon deploy
```

The CLI should preserve the existing project link and pull the branch's Neon-managed variables into `.env.local`. Review `neon config plan` before applying any future changes to production.

## Cloudflare Hyperdrive

Cloudflare Hyperdrive is the next infrastructure step. The account currently has no Hyperdrive configurations, so the Worker cannot reach the production database through Cloudflare yet. The Cloudflare API create request requires the database password; that credential-bearing request was not submitted from this environment. Create the resource in the Cloudflare dashboard (Workers & Pages → Hyperdrive → Create configuration) or run the command below from an authenticated terminal. Use the direct Neon connection host, not the pooled hostname. Do not paste the password into GitHub, chat, or source files.

CLI alternative (run in a secure terminal; the connection string is a secret):

\`\`\`bash
npx wrangler hyperdrive create class-clock-neon-production --connection-string='postgresql://class_clock_app:<PASSWORD>@<DIRECT_NEON_HOST>:5432/neondb?sslmode=require' --caching-disabled
\`\`\`

After creation, copy the returned Hyperdrive ID into the Cloudflare deployment environment as \`CLOUDFLARE_HYPERDRIVE_ID\`. The checked-in \`backend/cloudflare.config.ts\` conditionally attaches the \`HYPERDRIVE\` binding when this value is present. Then deploy the Worker and verify \`GET /health/ready\` returns HTTP 200.

Create the Hyperdrive configuration using:
- Database: `neondb`
- Role: `class_clock_app`
- Host: the direct Neon compute host (remove `-pooler` from the connection host)
- Port: `5432`
- SSL mode: `require`
- Caching: disabled

Do not paste the database password into GitHub or source code. Add the resulting Hyperdrive ID as the Worker binding after it is created.

## Health check function

The `healthcheck` Neon Function is protected by the `NEON_HEALTHCHECK_TOKEN` secret. Its full check performs a database query, verifies that Managed Auth responds, writes/reads/deletes a temporary object in the private bucket, and seals a harmless Realtime query. It reports AI Gateway configuration without sending a billable inference request.

Call it with:

```bash
curl -H "Authorization: Bearer $NEON_HEALTHCHECK_TOKEN" \
  "https://$NEON_BRANCH_ID-healthcheck$NEON_FUNCTION_HOST_SUFFIX/health"
```

Do not expose the health-check token in browser code or logs.
