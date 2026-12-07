-- Restrict runtime roles to policy-scoped row operations and explicit RPCs.
-- The migration owner is postgres, which owns all current public app tables.
-- supabase_admin defaults are separately handled by the owner-run operations script.

revoke all privileges on all tables in schema public from anon;
revoke truncate, references, trigger, maintain on all tables in schema public from authenticated;
revoke all privileges on all sequences in schema public from anon, authenticated;
revoke all privileges on all functions in schema public from public, anon, authenticated;

-- Runtime roles must not create arbitrary objects in application schemas.
revoke create on schema public from public, anon, authenticated, service_role;
grant usage on schema public to anon, authenticated, service_role;

-- Private authorization helpers are callable by authenticated/service roles only.
revoke all on schema private from public, anon;
revoke create on schema private from authenticated, service_role;
grant usage on schema private to authenticated, service_role;

-- Audit events are append-only from trusted server/trigger code. Runtime
-- clients may read them under RLS but cannot forge, rewrite, or delete them.
revoke insert, update, delete on public.audit_logs from authenticated;

-- Trigger-only functions are not RPC entry points and must never be callable
-- directly by anon/authenticated clients.
revoke execute on function private.guard_course_rep_assignment_identity() from public, anon, authenticated;
revoke execute on function private.guard_membership_identity_and_self_change() from public, anon, authenticated;
revoke execute on function private.audit_course_rep_assignment() from public, anon, authenticated;
revoke execute on function private.guard_matric_verification_fields() from public, anon, authenticated;

-- Keep only the two authenticated RPC entry points needed by the approved
-- Student onboarding and institution verification flows.
grant execute on function public.register_student_membership(uuid, text) to authenticated;
grant execute on function public.verify_student_matric_number(uuid, boolean, text, text) to authenticated;

-- Existing private helpers have explicit grants in their owning migrations.
revoke all privileges on all functions in schema private from public, anon;

-- Future objects created by the postgres migration owner receive no implicit
-- runtime privileges. Each migration must explicitly grant its exact needs.
-- Remove global defaults as well: schema-scoped REVOKE cannot cancel
-- privileges inherited from a role-wide default ACL.
alter default privileges for role postgres
  revoke all on tables from public, anon, authenticated;
alter default privileges for role postgres
  revoke all on sequences from public, anon, authenticated;
alter default privileges for role postgres
  revoke all on functions from public, anon, authenticated;

alter default privileges for role postgres in schema public
  revoke all on tables from public, anon, authenticated;
alter default privileges for role postgres in schema public
  revoke all on sequences from public, anon, authenticated;
alter default privileges for role postgres in schema public
  revoke all on functions from public, anon, authenticated;

alter default privileges for role postgres in schema private
  revoke all on tables from public, anon, authenticated;
alter default privileges for role postgres in schema private
  revoke all on sequences from public, anon, authenticated;
alter default privileges for role postgres in schema private
  revoke all on functions from public, anon, authenticated;

comment on schema private is
  'Internal authorization helpers. Runtime function execution is granted explicitly by each migration.';
