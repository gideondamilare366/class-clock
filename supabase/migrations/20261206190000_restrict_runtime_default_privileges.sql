-- Restrict runtime roles to policy-scoped row operations and explicit RPCs.
-- The migration owner is postgres, which owns all current public app tables.
-- supabase_admin defaults are separately handled by the owner-run operations script.

revoke all privileges on all tables in schema public from anon;
revoke truncate, references, trigger on all tables in schema public from authenticated;
revoke all privileges on all sequences in schema public from anon, authenticated;
revoke all privileges on all functions in schema public from public, anon, authenticated;

-- Keep only the two authenticated RPC entry points needed by the approved
-- Student onboarding and institution verification flows.
grant execute on function public.register_student_membership(uuid, text) to authenticated;
grant execute on function public.verify_student_matric_number(uuid, boolean, text) to authenticated;

-- Existing private helpers have explicit grants in their owning migrations.
revoke all privileges on all functions in schema private from public, anon;

-- Future objects created by the postgres migration owner receive no implicit
-- runtime privileges. Each migration must explicitly grant its exact needs.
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
