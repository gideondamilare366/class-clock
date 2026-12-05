# Class Clock authentication compatibility review

**Date:** 2026-12-05  
**Status:** Research only. No authentication provider, identity flow, or auth schema has been approved by this document.

## Context

The selected backend remains Cloudflare Workers + Hono + Hyperdrive + Neon PostgreSQL. The student and Admin/Super Admin applications consume one versioned API. The domain schema already separates identity (public.user_profiles) from institution memberships and platform roles. Do not move application data to Supabase or introduce a second database.

## Better Auth compatibility findings

### Hono and Workers integration

Better Auth supports a standard Web Request/Response handler and documents direct Hono mounting at /api/auth/*. Cloudflare Workers require Node.js compatibility for Better Auth's Node APIs. Better Auth's Cloudflare guide also calls out using CF-Connecting-IP for client IP detection rather than assuming X-Forwarded-For.

References:
- https://better-auth.com/docs/guides/cloudflare
- https://better-auth.com/docs/installation
- https://github.com/better-auth/better-auth/blob/main/docs/content/docs/integrations/hono.mdx

### Database connection lifecycle is a design gate

Better Auth's PostgreSQL adapter examples use a pg.Pool. Cloudflare's Workers guidance says not to create database clients or pools in module-global scope; create them inside request handlers. Better Auth's Cloudflare guide specifically warns that an auth instance at module scope must not retain a client that keeps connections open, even through Hyperdrive.

The existing Class Clock API uses a new pg.Client per Worker invocation and lets Hyperdrive own the origin pool. Before adopting Better Auth, build a validation-only prototype that:
1. Creates the auth database adapter/client within the request lifecycle.
2. Handles the auth request and any session lookup within that lifecycle.
3. Closes the request-scoped database client/pool in finally.
4. Proves multiple sequential Worker requests work without stale connections.
5. Keeps all tenant-scoped domain queries on the existing cache-disabled Hyperdrive binding.

Do not use a module-global pg.Pool or a module-global Better Auth instance backed by a persistent pool. An HTTP-based Neon driver is another possible option, but it must be evaluated for Better Auth's transaction and adapter requirements before changing the selected Hyperdrive architecture.

References:
- https://better-auth.com/docs/adapters/postgresql
- https://better-auth.com/docs/guides/cloudflare
- https://developers.cloudflare.com/workers/best-practices/
- https://developers.cloudflare.com/hyperdrive/concepts/connection-lifecycle/

## Matric-number sign-in implications

Better Auth's Username plugin supports username/password sign-in. Its documented sign-up flow still requires an email address, a name, and a password. The username can be a matric-number-based identifier, but the email is still needed by the standard sign-up flow and may be used for verification and account recovery.

Matric numbers are unique per institution in the Class Clock domain schema, not globally. A raw matric number therefore cannot safely be treated as a globally unique username for a multi-institution product. A possible design is an institution-qualified canonical username derived server-side from the selected institution and matric number. The server must validate the institution membership before creating a session or granting access.

The Username plugin defaults to lowercase normalization and a conservative character validator. If actual matric-number formats contain hyphens or other characters, the validator and canonicalization rules must be explicitly tested. Disable username-availability endpoints if they would allow account enumeration.

References:
- https://better-auth.com/docs/plugins/username
- https://better-auth.com/docs/concepts/plugins

## Proposed separation of responsibilities

- Better Auth, if approved, owns password verification, account credentials, verification tokens, and sessions.
- public.user_profiles remains the Class Clock domain profile keyed by the authentication provider's immutable user ID.
- public.institution_memberships remains the source of institution-scoped Student, Course Representative, and Admin roles.
- public.platform_roles remains the source of platform-level Super Admin authority.
- Never authorize from browser-supplied roles, username fields, or editable user metadata.
- Do not use Better Auth's generic Admin plugin as a substitute for Class Clock's domain role and institution-scope checks.
- Synchronization between the auth user and public.user_profiles must be atomic or reliably recoverable and covered by integration tests.
- Place Better Auth's tables in a dedicated, non-exposed schema (for example, auth) using a reviewed migration. Do not mix auth tables with the public domain schema.
- The migration role creates auth tables. The runtime role receives only the exact operations required on those tables. Any session cleanup/delete permission must not grant delete access to public domain tables or append-only audit events.

## Decisions still required from the product owner

1. **Enrollment identity:** Will every student provide a verified email address for verification and account recovery, or is another recovery channel required?
2. **Login form:** Should students choose their institution and enter matric number + password, with the server deriving the institution-qualified username?
3. **Provisioning:** Will Admins import/invite students, or will students request accounts that an Admin approves?
4. **First Super Admin:** Who provisions the first platform-level Super Admin, and through what auditable process?

Until these decisions are confirmed, do not enable public sign-up, create real student accounts, or issue Super Admin privileges.

## Implementation gates

- Prototype Better Auth + Hono + Workers + Hyperdrive on the validation branch only.
- Test missing, expired, revoked, and valid sessions; cookie flags; CSRF/origin protection; rate limits; and account recovery.
- Test role and institution scoping independently of authentication.
- Test that Admin cannot grant Super Admin and that cross-institution identifiers are denied.
- Generate and review the auth schema migration; apply it to validation only first.
- Run the existing migration, RLS, unit, typecheck, and Worker build checks before opening a PR.
- No production auth schema, production Hyperdrive, public deployment, custom domain, or real student data until the design and validation are approved.
