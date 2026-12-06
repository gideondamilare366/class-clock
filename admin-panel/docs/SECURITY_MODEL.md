# Current enforcement platform
The active backend is Supabase, not the legacy Cloudflare Worker/Neon design referenced in the original baseline. All browser data access uses the Supabase publishable key and authenticated sessions. PostgreSQL RLS is enabled and forced on every application table. Service/secret keys must never be sent to browser clients. See [../../docs/SUPABASE_ARCHITECTURE.md](../../docs/SUPABASE_ARCHITECTURE.md) for the active role model and database policy inventory.

# Admin Security Model

## Non-negotiable rule

Frontend visibility is not authorization. Every privileged action must be authenticated and authorized at a trusted server/database boundary.

## Permission matrix (initial proposal)

| Capability | Super Admin | Admin | Course Representative | Student |
|---|---:|---:|---:|---:|
| Platform configuration | Yes | No | No | No |
| Institution provisioning | Yes | No | No | No |
| Admin identity and role provisioning | Yes | No | No | No |
| Department operations | Policy-defined | Assigned institution | No | No |
| Student directory | Policy-defined | Assigned institution | No | Own profile only |
| Course catalogue | Policy-defined | Assigned institution | Assigned courses only | Own enrolment view |
| Timetable publication | Policy-defined | Assigned institution | Proposed/assigned scope only | Read published schedule |
| Official announcements | Policy-defined | Assigned institution | Assigned scope if granted | Read eligible audience |
| Audit records | Platform privileged scope | Own institution, limited | Own actions if approved | No |

This matrix is a design baseline, not a live authorization policy. The product owner must approve it before implementation.

## Required enforcement

1. Authenticate the actor and validate the session server-side.
2. Resolve the actor's role and institution scope from trusted claims or protected database records.
3. Authorize the requested action against both role and resource scope.
4. Apply Supabase PostgreSQL Row-Level Security (RLS) as a second enforcement boundary. Resolve institution and role scope from trusted authenticated identity and protected membership records; never trust client-supplied role or tenant identifiers.
5. Validate and normalize all input on the server.
6. Record privileged changes with actor, action, target, scope, timestamp and outcome.
7. Require explicit confirmation for destructive changes and additional approval where the risk warrants it.

## Secrets

- Browser applications receive only the Supabase project URL and publishable/anon key.
- Supabase service-role keys and other privileged credentials remain server-side only.
- Database access is enforced through Supabase RLS. Never expose privileged credentials in browser code or public repositories.
- Never commit real credentials or production environment files.

## Unresolved decisions

- Supabase Auth provider configuration, account recovery and first Super Admin provisioning.
- Existing user identity and role mapping.
- Single-institution versus multi-institution deployment.
- Exact Admin and Course Representative delegation rules.
- Audit retention, export and review policy.
- Account invitation, recovery, suspension and emergency access process.
