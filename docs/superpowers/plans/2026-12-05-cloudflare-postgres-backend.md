# Cloudflare PostgreSQL Backend Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox syntax for tracking.

**Goal:** Build a shared, secure Class Clock API on Cloudflare Workers backed by PostgreSQL.

**Architecture:** Hono runs as a Cloudflare Worker. Hyperdrive connects it to Neon PostgreSQL. Both existing Next.js applications remain separate clients of the same API. Protected database operations use transaction-local actor/tenant context and PostgreSQL RLS.

**Tech Stack:** TypeScript, Hono, Cloudflare Workers, Hyperdrive, Neon PostgreSQL, node-postgres (`pg`), SQL migrations, Better Auth (after compatibility verification), Vitest.

**Spec:** `docs/superpowers/specs/2026-12-05-cloudflare-postgres-backend-design.md`

## Global Constraints

- Never commit secrets, database URLs, or real student data.
- Do not change student or admin UI ownership.
- Do not deploy production resources from a feature branch.
- Do not trust client-supplied roles or institution IDs.
- Runtime database role must not own tables or bypass RLS.
- All tenant context must be transaction-local.
- Authentication/session/permission reads must bypass Hyperdrive query caching.
- Every change must pass relevant CI before PR merge.

## Review Focus

- Cross-institution ID substitution must not expose another institution's data.
- Course Representatives must not access offerings outside their assignments.
- Admins must not grant or impersonate Super Admin.
- Missing or malformed session context must deny access by default.
- Hyperdrive transaction pooling must not leak actor/tenant context between requests.

---

### Task 1: Establish API contract

**Files:**
- Create: `backend/src/app.ts`
- Create: `backend/src/app.test.ts`
- Create: `backend/src/index.ts`

**Interfaces:**
- `createApp(): Hono`
- `GET /health` returns the service name and API version.
- Unknown routes return a safe JSON 404.

- [ ] Add the health and not-found tests first.
- [ ] Confirm tests fail because the app implementation is absent.
- [ ] Implement Hono routes and secure response headers.
- [ ] Run tests and typecheck.

### Task 2: PostgreSQL connectivity and migration harness

**Files:**
- Create: `backend/src/db/client.ts`
- Create: `backend/migrations/0001_initial.sql`
- Create: `backend/tests/database.integration.test.ts`
- Modify: `backend/package.json`
- Modify: `.github/workflows/backend-ci.yml`

**Interfaces:**
- Create a request-scoped PostgreSQL client from the Hyperdrive connection string.
- Use Drizzle over the supported PostgreSQL driver.
- Keep migration credentials separate from the runtime credential.

- [x] Run the initial migration against a disposable PostgreSQL service in CI.
- [x] Add and pass RLS tests for isolated institutions and roles.
- [x] Implement the Hyperdrive `pg.Client` connection helper and transaction-local tenant context.
- [x] Add tests for client lifecycle, transaction rollback, and context isolation.
- [ ] Verify the helper against a provisioned Hyperdrive binding.
- [ ] Run migration, integration tests, and typecheck.

### Task 3: Authentication and request identity

**Files:**
- Create: `backend/src/auth/auth.ts`
- Create: `backend/src/auth/session-middleware.ts`
- Create: `backend/src/auth/auth.test.ts`
- Modify: `backend/package.json`

- [ ] Verify Better Auth's current Cloudflare Workers + PostgreSQL integration and matric-number sign-in requirements.
- [ ] Add tests for missing, expired, and valid sessions.
- [ ] Implement the approved auth adapter and server-side session resolution.
- [ ] Test cookie flags, CSRF/origin protections, and account recovery.

### Task 4: Authorization and tenant context

**Files:**
- Create: `backend/src/auth/authorization.ts`
- Create: `backend/src/db/tenant-transaction.ts`
- Create: `backend/src/auth/authorization.test.ts`
- Modify: `backend/migrations/0001_initial.sql`

- [ ] Add tests for each role and institution/resource boundary.
- [ ] Add transaction-local actor and institution context.
- [ ] Add RLS policies and force RLS on tenant-owned tables.
- [ ] Verify context is cleared at transaction end and cannot leak across requests.

### Task 5: Domain API modules

**Files:**
- Create: `backend/src/modules/institutions/`
- Create: `backend/src/modules/academics/`
- Create: `backend/src/modules/timetable/`
- Create: `backend/src/modules/announcements/`
- Create: `backend/src/modules/audit/`

- [ ] Implement scoped read APIs first.
- [ ] Add tests for cross-tenant denial and pagination.
- [ ] Implement student writes.
- [ ] Implement Admin operational writes and publication.
- [ ] Implement controlled Super Admin provisioning.

### Task 6: Frontend integration and release gates

**Files:**
- Modify: student app API client only after backend contract is stable.
- Modify: `admin-panel/` API client only after backend contract is stable.
- Create: staging environment and deployment configuration.

- [ ] Keep the student and admin builds independent.
- [ ] Run end-to-end tests against staging with synthetic accounts.
- [ ] Verify access-denied cases for all roles.
- [ ] Review logs, rate limits, backups, recovery, and usage limits.
- [ ] Merge to main only after review and all required checks pass.
