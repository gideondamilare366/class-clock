# Clerk authentication migration

**Status:** Design and implementation preparation; not production activated.  
**Owner decision:** 15 December 2026 — replace Supabase Auth as the user-facing identity provider with Clerk.  
**Applications:** Student app at repository root and the separately deployed Admin/Super Admin app in `admin-panel/`.  
**Database:** Retain the existing Supabase PostgreSQL project, RLS, Storage, Realtime and Edge Functions.

## Goals

- Use Clerk for email/password, Google sign-in, sessions, email verification and MFA.
- Keep the Student and Admin/Super Admin applications separate.
- Keep all roles and institution/class permissions in trusted database records. Never grant a role from Clerk client metadata.
- Keep the matric number optional at registration and optional during initial onboarding.
- A student may submit a matric number once. After submission, the student cannot change or remove it. An authorized institution administrator may correct it only through a separate audited correction workflow.
- A matric number remains pending until an authorized administrator verifies it. Google or email verification is not proof of matric ownership.
- Do not unlock protected academic data until the membership is verified.
- Preserve existing UUID-based database relations and existing academic data.

## Current repository findings

- Both Next.js applications currently use Supabase Auth and separate Supabase session proxies.
- Student sign-up already presents matric number as optional and supports Google sign-up.
- Student onboarding currently calls `register_student_membership`; the candidate RPC permits a student to replace an unverified matric value. This must be tightened to one-time submission.
- The database uses `auth.users.id` UUID references for profile, membership, audit and related identity records.
- Read-only inspection of the connected database found 21 public RLS policies and 21 application functions that refer to `auth.uid()`, plus nine UUID identity columns. Clerk subject IDs are strings, so a superficial switch to Clerk sessions would break existing identity checks.
- Admin and Super Admin authorization is currently separate from Student access and includes Supabase AAL2 MFA checks. Those checks must be migrated to Clerk's verified second-factor claims without weakening role checks.
- Existing PR #42 is an open draft release candidate; PR #58 is an open draft Supabase Google OAuth callback fix. Neither is merged. This Clerk work is isolated on its own feature branch and must not silently merge or close either PR.

## Target architecture

### Clerk identity and Supabase database identity

Use Clerk as the only interactive login/session provider. Configure Clerk as a native Supabase third-party authentication provider and pass the Clerk session token to the Supabase client through its `accessToken` callback.

The existing database stores UUID identities and has foreign keys to `auth.users`. Do not cast Clerk IDs such as `user_...` to UUIDs and do not use email addresses as database identity.

Introduce a private, non-exposed identity-link table that maps a verified Clerk subject to an internal Supabase Auth UUID. A signed Clerk webhook is the only path that creates or revokes these mappings. The webhook must:

1. Verify the Clerk webhook signature and reject unsigned requests.
2. Process `user.created`, `user.updated` and `user.deleted` idempotently.
3. Use the Clerk user's verified primary email only; do not trust unverified or client-supplied email values.
4. Provision a shadow Supabase Auth user record for the internal UUID when needed, so existing foreign keys and profile bootstrap remain valid. This record is a database identity anchor, not a second login method.
5. Refuse ambiguous email collisions. Existing Supabase users must be linked only through an explicit, verified owner-controlled reconciliation process; never auto-link accounts from matching client-supplied email text.
6. Mark deleted/revoked Clerk identities inactive rather than deleting historical identity records or referenced database users.

Add a narrow database helper that resolves the Clerk JWT subject to the internal UUID only when the JWT issuer and authenticated role match the configured Clerk instance and the mapping is active. Replace every authorization-sensitive `auth.uid()` use in policies and application functions with this helper, preserving fail-closed behaviour. Review column defaults, triggers, Storage policies, Realtime policies and Edge Function authorization as part of the same migration.

Do not use a Clerk ID directly in UUID columns, and do not bypass RLS with a service-role client for ordinary student or administrator requests.

### Roles and MFA

- Student, Course Representative, institution Admin and platform Super Admin roles remain in the existing database role/membership tables.
- Clerk public/unsafe metadata must never grant roles, institution membership, verification state or administrative permissions.
- Admin and Super Admin operations continue to require a verified second factor. Replace Supabase AAL2 assumptions with a tested Clerk second-factor claim check, backed by Clerk MFA configuration and database-side authorization.
- Super Admin provisioning remains owner-controlled. Public sign-up never creates privileged roles.

### Matric number flow

1. Clerk sign-up collects identity credentials and can complete with email/password or Google. Matric number is not a Clerk-required field.
2. After authentication, the Class Clock onboarding page asks for an optional matric number.
3. If left blank, the account can continue through permitted onboarding and may add the number later.
4. The first successful matric submission is stored in the existing institution membership with `pending_verification`.
5. A database constraint/trigger and trusted RPC make the submitted matric value immutable to the student, including while pending or rejected. The student cannot clear it or replace it through a second request.
6. A separate AAL2/Clerk-MFA-protected administrator correction workflow may correct a mistaken number, with reason/evidence and before/after audit data. It must return the value to pending verification.
7. Verified status can only be set by the existing institution-scoped verification workflow. A missing, pending or rejected number never unlocks protected academic data.

The matric number belongs in the Supabase membership record, not Clerk unsafe metadata. It is institution-scoped, normalized consistently, and not used as a password or login identifier.

## Multi-application domain decision

The Student and Admin apps currently use different Vercel hostnames. A single Clerk instance can share sessions across unrelated domains by using a primary domain and satellite domain, but Clerk documents this as an advanced workflow and states that production multi-domain use requires a paid plan. Do not assume the free development instance proves production cross-domain behaviour.

Before production, choose one of:
- Use one Clerk instance with the Student app as primary and Admin app as a satellite, after confirming the required Clerk plan and domain configuration.
- Move both apps under the same owned root domain using separate subdomains, if the owner later provides such a domain.

Do not create two independent Clerk instances and silently assume they share identities or sessions.

## Environment and owner setup

Expected server/client configuration (values are supplied through the hosting provider, never committed):

- `NEXT_PUBLIC_CLERK_PUBLISHABLE_KEY`
- `CLERK_SECRET_KEY`
- `CLERK_WEBHOOK_SIGNING_SECRET`
- Existing Supabase URL and publishable key.
- Clerk issuer/domain configuration used by the Supabase third-party provider and database helper.

Enable Google as a social connection in Clerk. Development instances can use Clerk's shared development OAuth credentials. Production Google sign-in requires production OAuth credentials configured in Clerk. Keep all secret keys in Clerk/Supabase/Vercel secret settings, never in chat, source files or browser-visible variables.

Configure the Clerk-to-Supabase third-party provider in the Supabase dashboard only after the Clerk instance exists. No live Supabase or Vercel settings are changed by this document.

## Implementation sequence

1. Add Clerk dependencies and provider setup to the Student app and Admin/Super Admin app, preserving the separate app boundary.
2. Add Clerk sign-in/sign-up routes and a custom Student onboarding step with optional, one-time matric submission.
3. Add the signed Clerk webhook and private identity mapping/provisioning.
4. Add a tested SQL migration for identity mapping, current-user resolution, RLS/function replacement and Clerk MFA claim enforcement.
5. Add an immutable matric-submission migration, audited administrator correction RPC, and pgTAP tests.
6. Update all server authorization helpers, API routes, Supabase clients, Storage/Realtime access and Edge Function checks.
7. Add tests for forged/missing Clerk claims, unknown/revoked mappings, duplicate webhook delivery, unverified email, email collision, cross-user access, role escalation, missing MFA, matric replay/change attempts, admin correction audit and verified/pending/rejected access.
8. Run Student and Admin lint, TypeScript, unit tests, database/RLS tests, dependency audit, secret scan and production builds. Test real sign-in and Google OAuth in a non-production Clerk instance.
9. Obtain owner approval for exact production provider settings, migrations and release. No merge, production migration, or deployment is implied by this work.

## Explicit non-goals and safety boundaries

- No production database migration or data write.
- No deletion of Supabase Auth users or existing tables.
- No production deployment, Vercel project/environment change, or domain change.
- No automatic linking of old accounts by email.
- No weakening of institution, class, Admin or Super Admin authorization.
- No use of Clerk client metadata as authoritative student identity or authorization.
- No hard-coded secrets or shared default passwords.
