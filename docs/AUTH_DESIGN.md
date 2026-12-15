# Class Clock Authentication Design

**Decision status:** The Supabase Auth provider decision below is superseded on 15 December 2026 by [Clerk Authentication Migration](./CLERK_AUTH_MIGRATION.md). The matric verification and authorization requirements below remain product/security requirements. No Clerk migration or production change is activated.
**Decision date:** 6 December 2026.
**Pilot:** FUADSI, Computer Science.
**Supabase target:** Gideon's project `mcpaofxjxtardiqiajvr`, eu-west-2.
**Security posture:** Deny by default. Supabase Auth UUID is the permanent account identity. Matric number is an institution-scoped identifier, not a password and not an initial login credential.

## 1. Approved product behaviour

The previous roster-first, claim-code-only student authentication proposal is superseded. Do not ship it as the student registration or login experience.

### Initial registration

Students may create an account using either:
- Email address and password, followed by email verification.
- Continue with Google, followed by the Google OAuth callback.

The registration form collects a full name, email, password, and an optional matric number. **Matric number must not be a prerequisite for creating the Auth account or signing in during the initial release.** Do not require a phone number. Returning students sign in with email/password or Google only; the login form must never ask for matric number.

If a matric number is supplied during registration, carry it forward only as an untrusted onboarding prefill and submit it through the trusted registration RPC after email verification. Do not treat Auth user metadata as authoritative identity or verification data. The RPC stores it against the student's institution membership with a pending verification state. If it is not supplied at registration, the student can add it later through onboarding. Google users follow the same profile and matric-onboarding flow.

Email/password and Google must resolve to one Supabase Auth user when the email is verified and identity linking is supported by Supabase Auth. Do not merge accounts solely because a client submits matching email text. Use Supabase's supported verified identity-linking flow, or require the user to authenticate to the existing account before linking a second provider. Do not create duplicate profiles or memberships during provider linking.

### Access before matric verification

Email verification proves control of an email address. Google authentication proves control of the Google identity. Neither proves ownership of a university matric number.

A matric number entered by a student is therefore **pending verification**, not trusted identity evidence. A student with no matric number or a pending matric number may authenticate and use only the explicitly approved onboarding/account areas. Protected institution academic data must remain unavailable until the institution-approved verification process marks the membership as verified.

The first verification process may be an authorized Admin review against an institution-approved record or another documented FUADSI verification source. Do not invent roster records, accept self-attestation as verification, or let a student set their own verified flag. The institution has not yet supplied a verified roster source, so the verification procedure is an operational blocker for academic-data access, not a reason to block basic account creation.

## 2. Permanent identity and data model

Use the existing `auth.users.id` UUID as the permanent identity. Never use email, Google subject, matric number, or a client-generated identifier as the primary account key.

The existing schema already has:
- `public.profiles.id` referencing `auth.users(id)`, with `full_name`.
- `public.institution_memberships.user_id` referencing `auth.users(id)`.
- `public.institution_memberships.matric_number`, nullable and unique within an institution through `(institution_id, matric_number)`.

Keep matric data institution-scoped because one Auth user may have memberships at more than one institution. Extend the membership model with a server-controlled verification state:
- `matric_verification_status`: `not_provided`, `pending_verification`, `verified`, `rejected`.
- `matric_verified_at`: nullable timestamp.
- `matric_verified_by`: nullable Auth user ID referencing the authorized verifier.
- `matric_verification_method`: nullable controlled value identifying the approved verification process.

The candidate migrations implement a normalized institution-scoped unique index, a four-state verification constraint, a verification consistency constraint, trusted registration/verification RPCs, one-time matric submission, and immutable audit events. The client may submit a matric value once only through register_student_membership. Same-value retries are idempotent; a student cannot replace or clear a submitted value, even while pending or rejected. Any correction requires a separate trusted, audited administrator workflow. The client cannot set verified, verification timestamps/verifier, institution role, membership status, or another user's identity.

The database must enforce uniqueness for non-null normalized matric numbers within an institution. The candidate implementation preserves the trimmed matric value for display and uses uppercase(trimmed value) as the comparison key. This is provisional and must be confirmed or replaced by FUADSI's documented normalization rule before any live migration. Do not silently apply it to production without that approval.

## 3. Authentication flows

### Email and password
1. Student enters name, email, password, and optionally matric number.
2. Supabase Auth creates the account and sends its normal email-verification flow.
3. A trusted profile bootstrap creates or updates `public.profiles` for the Auth UUID. It must be idempotent.
4. If an institution and matric number are supplied, a trusted server operation creates the appropriate pending membership/identity record. The client cannot choose an elevated role.
5. Student signs in using email and password. Matric number is not used in this phase.
6. Academic data access is allowed only after the institution membership and matric verification checks succeed.

### Google
1. Student selects Continue with Google.
2. Supabase Auth performs OAuth and returns the authenticated user through the approved callback.
3. The same profile bootstrap uses the resulting Auth UUID.
4. If the student has no institution membership or matric number, the app directs them to onboarding.
5. If a matric number is supplied, it enters the same pending-verification process as email registration.
6. A Google identity must link to an existing account only through a verified Supabase identity-linking flow. Never link based only on matching, unverified user metadata.

### Login

Initial release supports email/password and Google only. Remove matric-number login and the roster claim-code login from the active Student UI and active API path. Do not silently leave a second login mechanism enabled behind an unlinked route.

## 4. Authorization and verification

- All protected routes and mutations verify the Supabase session server-side.
- RLS is the final data boundary; hiding a UI control is not authorization.
- Student access requires an active institution membership and `matric_verification_status = 'verified'` wherever the feature requires institutional student identity.
- A missing or pending matric number must not grant enrollment, attendance, class, course, timetable, exam, or other protected academic-data access.
- Course Representative access additionally requires the existing active Course Representative membership and explicit non-revoked class assignment.
- Admin access requires an active Admin membership for the requested institution and AAL2 for privileged operations.
- Super Admin remains a separate platform role with its existing scope and controlled provisioning. Do not grant Super Admin through student registration or ordinary Admin workflows.
- Suspension/revocation must block access through current database membership state and RLS, including an existing session with an unexpired JWT.
- All checks fail closed on lookup errors, missing institution scope, ambiguous identity, or missing verification evidence.

## 5. Matric verification and uniqueness

A student may enter a matric number, but cannot verify it themselves. Verification must be performed by a trusted Admin or an institution-approved integration. The verifier's identity, institution, time, method, outcome, and target membership must be audit logged.

Enforce:
- One non-null normalized matric number per institution.
- No cross-institution leakage of matric values or verification status.
- No student ability to set or alter verification metadata.
- No duplicate account creation when a matric number is added after signup.
- A safe conflict path when a matric number is already linked to another Auth UUID. Never auto-transfer it.
- Rejection/reassignment only through an audited institution-admin process with explicit identity review.

## 6. Future matric-number login

Matric-number login is a later, separately reviewed feature. It must not change the permanent Auth UUID or create new student accounts.

When explicitly introduced:
1. Student submits institution, matric number, and password to a same-origin server endpoint.
2. Server normalizes the matric using the approved institutional rule.
3. A narrowly privileged server-side resolver maps the verified institution+matric pair to the existing Auth user and verified email identity.
4. The server calls Supabase Auth without exposing the email mapping or resolver to the browser.
5. Unknown, unverified, suspended, revoked, and wrong-password cases return indistinguishable outward failures.
6. Rate limiting, no-store responses, abuse monitoring, and generic errors are mandatory.
7. Existing accounts and all foreign keys continue to use the same Auth UUID.

Do not implement a browser-side matric-to-email lookup. Do not store a fabricated `@students.classclock.invalid` email alias as the permanent login strategy. The verified email remains an Auth identity; matric is an alternative institution-scoped lookup key only if the later feature is approved.

## 7. Migration and implementation requirements

The candidate migration 20261206160000_email_first_student_identity.sql implements the approved Auth UUID-first design, optional matric onboarding, email-confirmation gating, and AAL2 Admin verification. It replaces the earlier roster/claim prototype in the candidate branch.

The dependent candidate migration 20261206180000_require_verified_matric_and_class_storage_scope.sql requires verified matric status for Student academic access and introduces class-scoped private Storage reads. The legacy roster/claim/password-reset tables and Edge Functions are removed from the candidate sequence.

Before a production migration is proposed:
1. Preserve the six recorded baseline migrations and existing data model.
2. Design a forward-only migration for membership verification metadata, constraints, indexes, trusted verification operations, RLS, and audit events.
3. Keep the unused roster/claim schema and its Edge Functions removed from the candidate branch. They were never applied to production and no real data was created, so no compatibility layer is required.
4. Add idempotent profile creation and safe email/Google identity-linking behaviour.
5. Run pgTAP and application tests for email registration, OAuth callback redirect safety, optional matric onboarding, duplicate matric denial, pending verification denial, verified access, suspension, Admin MFA, cross-institution denial, assignment history, and Storage class isolation.
6. Run all six baseline migrations plus the complete candidate sequence in a disposable Supabase environment.
7. Review rollback/forward-repair notes, grants, RLS, Storage policies, Auth redirect configuration, and frontend secret scans.
8. Obtain explicit approval for the exact migration files, commit, and Gideon-owned Supabase project before any production write.

## 8. Required tests

- Email signup with no matric number succeeds and creates one Auth UUID/profile.
- Email signup with a matric number succeeds but leaves it pending verification.
- Unverified email cannot enter protected academic data.
- Google signup creates the same profile structure and supports onboarding.
- Verified Google/email identity linking does not create a duplicate Auth account or profile.
- A client cannot link an identity by submitting another user's email.
- A student cannot set verification state or verifier metadata.
- Duplicate non-null matric values in the same institution are rejected.
- The same matric string may exist in different institutions where institution rules allow it.
- Pending/rejected/unprovided matric states cannot read or write protected academic data.
- Admin verification is institution-scoped, AAL2-protected, and audit logged.
- Student cannot verify another student or change institution/role.
- Existing sessions lose access immediately after suspension.
- Future matric login resolves only verified identities and preserves the existing Auth UUID.
- Generic failure response equivalence and rate limiting are tested before future matric login is enabled.
- Super Admin permissions and the separate Admin application remain intact.

## 9. Production and operational boundaries

- Use only Gideon's Supabase project `mcpaofxjxtardiqiajvr` in `eu-west-2`.
- Do not use the product owner's personal Supabase project.
- No real student, roster, matric, account, or claim-code data may be fabricated.
- Do not create or rotate production secrets without separate approval.
- Do not deploy or operate Vercel as part of this migration task.
- Do not merge to `main` without explicit owner approval.
- No candidate migration has been authorized for live application.


## 10. Candidate implementation snapshot

The feature branch now contains the following candidate work:

- Student signup and login use email/password, with Google OAuth available from the signup and login screens. Standard email recovery uses a generic response and a session-gated password update route.
- OAuth callback exchanges the authorization code server-side and uses a tested same-origin redirect allowlist.
- Auth UUID remains the permanent account key. Email confirmation is required before the registration RPC can create an institution membership.
- Matric number is optional. A missing value is not_provided; a submitted value is pending_verification; only an AAL2 institution Admin/Super Admin can verify or reject it.
- Verification is institution-scoped, cannot be performed by the subject, cannot be repeated once verified, and writes an audit event.
- Student academic-data helpers require an active membership and verified matric. Course Representative access continues to require active assignment scope.
- Private timetable and keynote Storage reads use institution/class object paths. Students need active enrollment; Course Representatives need an explicit active assignment; Admins need AAL2 institution scope. Institution-wide keynote objects use the public path segment and require active institution membership.
- The Admin /admin/students route is now a matric-verification queue. Its API requires same-origin POSTs, AAL2, institution-scoped membership, and the trusted database RPC.
- The old roster claim, matric-login, and temporary-password Edge Function sources and routes have been removed from the candidate branch.
- Student password recovery now uses Supabase's standard email recovery link and an authenticated password-update page; recovery responses do not disclose whether an email is registered.

### Remaining integration gates

1. Run the complete isolated Supabase migration and pgTAP suite against the exact current branch head. The current candidate suites declare 37 RBAC, 29 email-first authentication, 23 Storage, and 31 privilege assertions.
2. Run Student and Admin lint, typecheck, tests, production builds, dependency audits, and frontend secret scans on the exact current head.
3. Configure and verify Supabase email confirmation, a server-side 12-character password minimum, Google provider credentials, and the exact signup/recovery OAuth redirect allowlist in the owner-controlled project. These settings have not been changed here.
4. Verify Google identity linking/duplicate-account behavior using Supabase's supported linking flow. The UI supports Google sign-in; provider linking configuration and end-to-end verification remain open.
5. The FUADSI-approved matric source has not been supplied. Admin verification must not be used as a rubber stamp; academic access remains blocked until a real institution-approved source and review procedure exist.
6. Run supabase/operations/restrict_supabase_admin_default_privileges.sql as supabase_admin or a member of that role, then confirm its post-operation query returns no PUBLIC/anon/authenticated default grants. The normal migration role cannot perform this operation.
7. Confirm actual timetable/keynote upload clients use the documented institution-uuid/class-uuid/file path contract. Existing bulk timetable source files remain Admin-only unless they are split into class-scoped objects.
8. Review backups/restore and forward-repair steps before any live migration.

No candidate migration, owner-level ACL operation, production Auth setting, secret, account, deployment, or merge has been applied.
