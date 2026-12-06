# Class Clock Authentication Design

**Status:** Design baseline; implementation not yet authorized by a production migration.
**Pilot:** FUADSI, Computer Science.
**Applications:** Separate Student and Admin Next.js applications sharing Supabase project `mcpaofxjxtardiqiajvr` (eu-west-2).
**Security posture:** Deny by default. Matric number identifies a roster entry; it is never a credential.

## 1. Goals and non-goals

The pilot must support verified students who already exist in an Admin-imported institutional roster. A student cannot create an account merely by knowing a matric number. The first account activation requires a one-time claim code issued by an authorized Admin through an out-of-band channel. The student then sets a password and subsequently signs in with matric number plus password.

The design retains the existing multi-institution schema and the Super Admin role, platform-level policies, separate Super Admin routes and controlled provisioning model. Super Admin is not removed or weakened. The FUADSI pilot does not require institution-management UI or a Super Admin dashboard redesign.

No roster, student, matric number, Auth account, claim code or production credential may be fabricated. Test identities are synthetic fixtures in isolated automated tests only.

## 2. Identity and data model

### Roster-first invariant

A roster row must exist before an Auth account can be created or claimed. The roster is imported only from an institution-approved source by an Admin. The import is validated, previewed, deduplicated and audited before it is committed. A matric number is unique within an institution, not globally.

The current `institution_memberships` table requires a `user_id` referencing `auth.users`, so it cannot safely represent an unclaimed student. Add a separate institution-scoped `student_roster` relation rather than inserting placeholder Auth users or weakening the existing membership foreign key.

Proposed fields:
- `id` UUID primary key.
- `institution_id`, `department_id` with composite institution-scoped foreign key.
- `matric_number_normalized` and a unique constraint on `(institution_id, matric_number_normalized)`.
- `display_name` only if supplied by the approved roster source.
- `status`: `pending_claim`, `claimed`, `suspended`, `revoked`.
- `auth_user_id` nullable until claim; unique when non-null and FK to `auth.users`.
- created/updated timestamps and import batch/audit reference.

The existing `institution_memberships` row is created only as part of a successful claim, linked to the claimed Auth user and roster row. The role must be assigned by a trusted workflow and constrained to the pilot's Student role. A Course Representative role is a separate, audited Admin assignment, never self-selected by the student.

### Claim-code storage

Generate a cryptographically random, high-entropy one-time code on the trusted server. Store only a SHA-256 digest of the random code (or a keyed digest if a separately managed server secret is available), never the plaintext. Because the code has at least 256 bits of entropy, a fast cryptographic digest is appropriate; rate limits still apply.

The claim record binds to exactly one roster row and contains:
- digest, issued timestamp, expiry timestamp, consumed timestamp;
- issuer Auth user ID and institution scope;
- revoked timestamp/actor where applicable;
- attempt counters or a reference to the rate-limit bucket.

Plaintext is shown once to the authorized Admin for delivery in person or through the institution's approved class group. It is never sent by the app, logged, written to audit details, or recoverable from the database. A consumed code cannot be reused. Re-claim requires Admin revocation of the prior claim/identity and a new audited issuance. Do not silently overwrite an active claim.

## 3. Claim and sign-in flows

### Initial claim

1. Admin imports an approved roster file and reviews a validation report. Invalid rows, duplicate matric numbers and unknown department/course references are rejected; no partial silent acceptance.
2. Admin selects an eligible unclaimed roster entry and requests a claim code.
3. A trusted Edge Function verifies the Admin's authenticated identity, active Admin membership, institution scope and elevated assurance (AAL2). It generates the code, stores only its digest and expiry, writes an audit event, and returns the plaintext once.
4. Admin delivers the code out-of-band. The application does not send it.
5. Student submits institution context, matric number and claim code. The Edge Function normalizes the matric number, applies IP and matric rate limits, finds the roster row, verifies status/expiry/digest in a transaction, and consumes the code exactly once.
6. Only after successful claim does the trusted workflow create the Supabase Auth identity, link `auth_user_id`, create the Student membership/profile, and record the audit event. The student sets a password through the trusted activation flow. A partial failure must be recoverable without creating a second account or consuming the code irreversibly before the transaction's required state is committed.

### Matric-number login

1. The browser sends matric number, institution context and password to a same-origin server endpoint; it does not resolve matric-to-user mappings.
2. The server resolves the matric number to an internal Auth login identifier through a narrowly granted private database function or trusted server query.
3. The server verifies the password through Supabase Auth and returns the session only on success.
4. Existing, unknown, suspended, revoked and wrong-password matric submissions receive the same outward status and response body. Do not return "matric not found", "account suspended" or "wrong password" as distinguishable responses.
5. Rate limits are enforced per trusted client IP and per normalized institution+matric digest, with progressive backoff and bounded lockout. Do not trust arbitrary client-supplied forwarding headers. Confirm the actual trusted ingress IP header before implementing IP throttling.
6. Use no-store response headers. Never log matric numbers, claim codes, passwords, tokens or full request bodies.

The internal login identifier must be an opaque, non-user-facing address/identifier generated at claim time, not a fabricated personal email address. It must not be returned to the browser. A server-side Auth call is required so the mapping and Supabase Auth credentials are not exposed.

### Recovery and re-claim

There is no name, date-of-birth, phone-number guessing or other knowledge-based recovery. Recovery is Admin-assisted only: verify the student's identity through the institution's approved offline process, revoke the existing credential/claim as appropriate, issue a new single-use recovery/claim path, invalidate active sessions where supported, and write an immutable audit event. The response to a student's unauthenticated recovery request must not reveal whether a matric number exists.

## 4. Authorization and suspension

- Verify Auth sessions server-side on every protected request. Never authorize from client state, local storage, editable user metadata or an unverified matric field.
- Student access requires a verified Auth user, a linked roster entry, an active Student membership and an active institution.
- Course Representative access additionally requires an active `course_rep` membership and an explicit, non-revoked class assignment. The role and assignment are distinct checks.
- Admin access requires an active Admin membership for the requested institution and AAL2 for sensitive mutations.
- Super Admin remains a separate platform role with its existing controlled provisioning and elevated audit boundary. Do not grant it through an ordinary Admin workflow.
- Suspension/revocation must block new login and all data access through server guards and RLS. Session refresh/expiry behavior must be tested; do not rely only on UI redirects. If a JWT remains valid until expiry, sensitive RLS helper checks must consult current database membership status rather than trusting a long-lived role claim.
- Fail closed on lookup errors, missing configuration, missing institution scope or ambiguous identity mapping.

## 5. Admin MFA and first-Admin provisioning

Require Supabase MFA with AAL2 for Admin console access and all privileged mutations. The server must verify the current Auth assurance level, not merely the presence of an MFA factor in the UI. Enrollment, challenge, verification, step-up expiry and recovery are separate test cases.

The first FUADSI Admin must be provisioned by a documented, controlled operator process outside public registration and outside self-service UI. The operator verifies the owner-approved identity, creates or links the Auth user through the Supabase administrative process, grants the institution Admin membership using a restricted server-side operation, requires MFA enrollment, and records actor, approver, timestamp and evidence reference in the audit log. No hardcoded UUID, email, password, secret or bootstrap token is permitted. The process must include a break-glass revocation/recovery path and must not provide ordinary Admins with Super Admin privileges.

## 6. Rate limiting and abuse controls

Use atomic server-side buckets keyed by HMAC/digest of (a) trusted source IP and (b) normalized institution+matric. Apply a short initial window, progressive backoff, and a bounded lockout with Admin-assisted recovery. The exact thresholds are configuration values selected after abuse review, not constants in browser code. Return generic errors and a consistent response shape. Record only privacy-minimized event metadata. Add automated tests for concurrent attempts and reset-window behavior.

Supabase Auth's built-in endpoint rate limits are an additional layer, not a substitute for application-specific matric/IP limits. The production IP forwarding configuration must be inspected before trusting forwarded IP headers.

## 7. Audit requirements

Audit every privileged mutation, including roster import, claim issuance, claim revocation/reissue, account creation/linking, password reset/recovery, suspension/reactivation, membership/role changes, Course Representative assignment/revocation, and Admin provisioning. Audit rows include institution scope, verified actor, action, target entity, timestamp, outcome and non-sensitive details. Never store plaintext claim codes, passwords, tokens, raw matric numbers or full imported roster rows in audit details.

Audit logs are append-only to application roles. If a mutation and audit insert cannot commit atomically, the mutation must fail closed or use a transactional database function that performs both.

## 8. Required schema and API work before implementation is considered complete

1. Add roster, claim-code and rate-limit structures with tenant-safe constraints and private schemas/grants.
2. Add transaction-safe claim, re-claim, suspension/reactivation and account-resolution operations.
3. Add Edge Functions for roster import, claim issuance/consumption, matric login and Admin-assisted recovery. Functions must verify JWTs and enforce role, institution and AAL2 checks server-side.
4. Add Admin UI for validated roster import, one-time claim-code display, reset/revoke, suspend/reactivate and audit history. Do not expose the claim code again after initial display.
5. Add Student UI for claim and matric/password login with generic error handling.
6. Configure only approved redirect URLs after the product domain and local development URLs are known. Do not invent a production domain.
7. Add Vitest and pgTAP attack tests before enabling the workflow.

## 9. Mandatory attack tests

- Claim-code brute force, including parallel/concurrent attempts and per-IP/per-matric throttling.
- Claiming another student's matric number with a stolen/guessed code.
- Existing vs non-existing matric response/body/status equivalence.
- Claim-code reuse, expiry, revocation and race conditions.
- Recovery abuse and unauthorized reset attempts.
- Suspended/revoked student login, refresh and existing-session access.
- Student self-promotion, role tampering, institution ID tampering and account-link takeover.
- Admin without AAL2 attempting each privileged mutation.
- Admin attempting cross-institution roster access and mutation.
- Admin attempting to grant Admin or Super Admin through roster/role APIs.
- Super Admin separation and preserved platform permissions.
- Audit event attribution and failure atomicity.

## 10. Operational gates and unresolved decisions

- The institution must provide the verified roster source and approve its columns, normalization rules and data-retention policy. No sample student records will be imported to production.
- The institution must define the out-of-band claim-code delivery process and identity-check standard for Admin-assisted recovery.
- The project owner must confirm the Admin's MFA enrollment and first-Admin provisioning operator.
- The actual trusted client-IP header and ingress behavior must be verified before IP-based throttling is enabled. Supabase's current public API guidance demonstrates reading X-Forwarded-For in database pre-request hooks, but the first X-Forwarded-For value is not safe to trust without a verified proxy contract. The Edge Functions currently require cf-connecting-ip and fail closed if it is missing; a controlled forged-header probe is still required before enabling them.
- Local and CI tests must use clearly labelled synthetic fixtures only.
- Any migration applying these schema changes to the live Supabase project is a Hard Stop requiring separate explicit approval.
- Creating or changing production secrets is a Hard Stop. This document does not create or rotate any secret.
- No Vercel operation, production deployment, real account creation or real student import is authorized by this design.

## 11. Acceptance rule

Authentication is not complete until every mandatory attack test passes in isolated CI, both applications pass lint/typecheck/build/tests/dependency audit/frontend secret scan, Admin AAL2 enforcement is verified server-side, and the institution's roster and recovery operating procedures are approved. A passing happy-path login test is insufficient.


## 12. Implementation progress — 6 December 2026

The first authentication foundation has been added to the feature branch after this design was written:

- Migration `20261206160000_roster_claim_authentication.sql` adds institution-scoped roster rows, claim-code digests, claim reservations, hashed rate-limit buckets, RLS, Admin AAL2 requirements, status propagation, and audit events.
- `supabase/functions/issue-student-claim/index.ts` issues a 256-bit random claim code and returns plaintext once after verified Admin AAL2. The database stores only its SHA-256 digest.
- `supabase/functions/claim-student-account/index.ts` reserves a matching institution+matric+code tuple, creates an internal non-user-facing Auth alias, completes the claim and creates the Student membership. Failed completion attempts best-effort delete the orphan Auth user and release the reservation.
- `supabase/functions/student-matric-login/index.ts` resolves matric server-side, applies IP+matric HMAC buckets, calls Supabase Auth and returns generic failed-login responses without returning the internal alias.
- The database pgTAP file `supabase/tests/auth_roster_claim.test.sql` contains 22 synthetic-fixture assertions covering roster isolation, AAL2 claim issuance, cross-matric claim denial, concurrent reservation denial, claim consumption/reuse, rate limiting, and suspension propagation.

**Verification status:** pending isolated CI result for the new migration and pgTAP file. No Edge Function has been deployed and no production secret has been created or changed. The existing deployed reminder function is untouched.

### Activation blockers before any real use

1. The Student login and claim forms, same-origin session-cookie handoff, Admin roster-import UI/API, claim display/revocation UI, and Admin-assisted recovery UI/API are not yet implemented.
2. The new Edge Functions require `AUTH_RATE_LIMIT_HMAC_SECRET`. This is a production secret and cannot be created or changed without the owner's separate approval. No fallback bypass is permitted.
3. The code currently expects `cf-connecting-ip`. Before enabling the function, verify the actual hosted ingress contract using a controlled echo test with a forged header. Do not use client-supplied `x-forwarded-for` as a fallback. Supabase's API security guide documents request IP extraction examples, while the exact hosted Edge Function header trust contract still needs a project-specific forged-header probe.
4. The functions `claim-student-account` and `student-matric-login` are unauthenticated at the Supabase gateway because the student has no session yet. Their eventual function configuration must explicitly disable gateway JWT verification for those two functions only; their internal code must retain the claim-code/rate-limit checks. `issue-student-claim` must keep JWT verification enabled.
5. FUADSI must approve matric normalization rules and provide the real roster source and out-of-band delivery/recovery procedure. The implementation currently expects an already normalized matric identifier; it does not guess the institution's normalization rules.
6. Verify Supabase Auth accepts the reserved internal alias domain `students.classclock.invalid` for Admin-created users in the isolated Auth stack before use. No email is sent or used for recovery.
7. Verify session refresh, access-token expiry, logout, password change and suspended-account behavior in both Next.js applications. Existing sessions must lose RLS access immediately after membership suspension, even if a JWT remains unexpired.

The implementation is a foundation, not a completed authentication release. Do not enable registration, import real roster rows, create real accounts or distribute claim codes.


## 13. Admin-assisted recovery and password-reset lockout

The roster migration now includes `password_reset_required` and three RPCs:

- `mark_student_password_reset(roster_id)`: AAL2 institution Admin/Super Admin only; sets the reset flag and writes `student_password_reset.requested` to the audit log.
- `get_my_password_reset_status()`: authenticated user can inspect only their own reset requirement.
- `record_student_password_reset_proof(roster_id, temporary_password_hash)` and `validate_student_password_reset(roster_id, new_password_hash)`: service-role-only RPCs. They store a one-way hash of the random temporary password and reject reuse of that same password.
- `complete_student_password_reset(roster_id, auth_user_id)`: service-role-only RPC. It clears the flag and writes the completion audit event only after the trusted Edge Function has verified a different new password and updated Supabase Auth.

The Admin Edge Function `admin-reset-student-password` verifies the Admin JWT and AAL2, verifies the target roster row through the caller's RLS context, marks the reset required, then uses the existing Supabase service-role environment variable to set a cryptographically random temporary password. It returns that temporary password once to the Admin UI. The Admin must deliver it through the institution-approved out-of-band channel. It is never emailed or logged.

The Student login response includes a reset-required flag. The Student app establishes the Auth session and routes the user to `/change-password`. The Student submits the new password to the authenticated `complete-student-password-reset` Edge Function. That function verifies the user's session, rejects the temporary password itself using the stored one-way hash, updates Auth through the service role, and invokes the service-role-only completion RPC. The Student data RLS helpers deny normal Student data access until that entire flow succeeds.

If the Auth password update or trusted completion fails after the reset flag is set, the account remains restricted. The Admin can reissue a temporary password, and the Student can retry the completion flow. The temporary password itself is never stored in the database or logs.

## 14. Suspension and session behavior

Suspension changes the roster status and the linked `institution_memberships.status` in one database transaction path. The same active-membership checks are used by Student RLS, class enrollment and Storage membership helpers. A Student's already-issued JWT may remain cryptographically valid until expiry, and the browser may still refresh its Auth session; however, the database re-evaluates membership on every query and denies Student data reads/writes immediately while suspended. Matric login resolution excludes suspended roster rows. Reactivation restores membership access only after the Admin changes the roster status back to `claimed`.

The pgTAP suite exercises the same authenticated Student identity before suspension, during suspension and after reactivation. It proves that an existing session loses workspace read/write access and regains only its own row after reactivation. It does **not** yet prove real Auth refresh-token rotation, access-token expiry or forced logout against the isolated Auth service. Those remain explicit integration-test items; do not claim that suspension revokes the JWT itself.

## 15. Remaining activation and integration gates

- First-Admin provisioning remains a controlled owner-operated procedure. No Admin user is hardcoded or created by migrations. Before provisioning, the owner must verify the account identity, assign the Admin membership/role through a documented trusted operator process, enroll TOTP, and confirm AAL2. A second person should review the first privileged grant where operationally possible.
- The two unauthenticated Student Edge Functions have gateway JWT verification disabled in `supabase/config.toml`; the functions themselves enforce strict configured Origin allowlists, high-entropy one-time codes, HMAC rate buckets and generic login failures. `issue-student-claim` and `admin-reset-student-password` retain JWT verification.
- `APP_ALLOWED_ORIGINS` is a non-secret Edge Function configuration and is currently unset. The Student app cannot activate until the exact app origin is approved and configured.
- `AUTH_RATE_LIMIT_HMAC_SECRET` is a new production secret. It is deliberately not created or changed in this work. Both Student login and claim endpoints fail closed without it.
- `cf-connecting-ip` is required by the Edge Functions. Verify that the managed Supabase ingress overwrites this header and that a caller cannot spoof it. Until that forged-header test is complete, the endpoints are not ready to enable.
- `students.classclock.invalid` is a reserved, non-routable internal alias domain. Confirm the isolated Supabase Auth service accepts it for Admin-created users before enabling claims. The JWT may contain the opaque random alias, but it does not encode the roster ID or matric number.
- Matric normalization currently uses trim-only exact matching. FUADSI must approve this rule or supply a documented canonicalization rule before roster import and student activation.
- Add only the approved local and production callback URLs to Supabase Auth redirect configuration. The production domains have not been supplied, so no production redirect URL has been configured.
- The temporary password and claim code must be delivered out-of-band. Neither value is persisted in the Admin UI, browser storage, application logs or audit details.
