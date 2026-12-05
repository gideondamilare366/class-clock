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
4. Apply PostgreSQL Row-Level Security (RLS) as a second enforcement boundary. The Worker must set actor and institution context transaction-locally; do not persist tenant context on pooled connections.
5. Validate and normalize all input on the server.
6. Record privileged changes with actor, action, target, scope, timestamp and outcome.
7. Require explicit confirmation for destructive changes and additional approval where the risk warrants it.

## Secrets

- Browser applications receive only the public API base URL.
- Neon database credentials, Hyperdrive connection details, authentication signing secrets and other privileged values remain server-side in Cloudflare secrets or the approved database secret manager.
- The runtime database role must not own protected tables or have BYPASSRLS; migrations use a separate privileged role.
- Never commit real credentials or production environment files.

## Unresolved decisions

- Cloudflare and Neon environment ownership and deployment layout.
- Existing user identity and role tables/claims.
- Single-institution versus multi-institution deployment.
- Exact Admin and Course Representative delegation rules.
- Audit retention, export and review policy.
- Account invitation, recovery, suspension and emergency access process.
