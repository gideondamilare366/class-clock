-- Restrict runtime database roles to row-scoped operations.
-- RLS does not protect TRUNCATE, REFERENCES, or TRIGGER privileges.
-- Keep authenticated SELECT/INSERT/UPDATE/DELETE grants where policies authorize
-- them, but remove non-row privileges and all direct anonymous table access.
-- Also stop broad default grants from being inherited by future public objects.

revoke all privileges on all tables in schema public from anon;
revoke truncate, references, trigger on all tables in schema public from authenticated;

revoke all privileges on all sequences in schema public from anon, authenticated;

-- Migrations may create public objects as either postgres or supabase_admin.
-- Require each future migration to grant only the exact privileges it needs.
alter default privileges for role postgres in schema public
  revoke all on tables from anon, authenticated;
alter default privileges for role supabase_admin in schema public
  revoke all on tables from anon, authenticated;

alter default privileges for role postgres in schema public
  revoke all on sequences from anon, authenticated;
alter default privileges for role supabase_admin in schema public
  revoke all on sequences from anon, authenticated;

alter default privileges for role postgres in schema public
  revoke all on functions from anon, authenticated;
alter default privileges for role supabase_admin in schema public
  revoke all on functions from anon, authenticated;

comment on schema public is
  'Runtime grants are least-privilege by default. New tables, sequences, and functions require explicit grants in their migration.';
