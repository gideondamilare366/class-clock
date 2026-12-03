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
4. Apply PostgreSQL RLS as a second enforcement boundary.
5. Validate and normalize all input on the server.
6. Record privileged changes with actor, action, target, scope, timestamp and outcome.
7. Require explicit confirmation for destructive changes and additional approval where the risk warrants it.

## Secrets

- Public browser configuration may contain only the approved Supabase project URL and anon/publishable key.
- Service-role keys, database passwords and signing secrets must remain in trusted server-side secret storage.
- Never commit real credentials or production environment files.

## Unresolved decisions

- Actual Supabase project owner and environment layout.
- Existing user identity and role tables/claims.
- Single-institution versus multi-institution deployment.
- Exact Admin and Course Representative delegation rules.
- Audit retention, export and review policy.
- Account invitation, recovery, suspension and emergency access process.
