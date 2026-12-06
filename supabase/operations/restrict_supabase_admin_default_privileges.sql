-- OWNER-LEVEL OPERATION: run only while connected as supabase_admin,
-- or as a role that is a member of supabase_admin. The postgres migration role
-- cannot change another role's default ACL without membership.
--
-- This script changes defaults for future objects only. It does not revoke
-- privileges on existing objects and does not apply any application migration.
-- Verify the current role and inspect pg_default_acl before and after execution.

do $block$
begin
  if not pg_has_role(current_user, 'supabase_admin', 'MEMBER') then
    raise exception 'Connect as supabase_admin or a member of supabase_admin to run this owner-level ACL operation';
  end if;
end;
$block$;

alter default privileges for role supabase_admin
  revoke all on tables from public, anon, authenticated;
alter default privileges for role supabase_admin
  revoke all on sequences from public, anon, authenticated;
alter default privileges for role supabase_admin
  revoke all on functions from public, anon, authenticated;

alter default privileges for role supabase_admin in schema public
  revoke all on tables from public, anon, authenticated;
alter default privileges for role supabase_admin in schema public
  revoke all on sequences from public, anon, authenticated;
alter default privileges for role supabase_admin in schema public
  revoke all on functions from public, anon, authenticated;

alter default privileges for role supabase_admin in schema private
  revoke all on tables from public, anon, authenticated;
alter default privileges for role supabase_admin in schema private
  revoke all on sequences from public, anon, authenticated;
alter default privileges for role supabase_admin in schema private
  revoke all on functions from public, anon, authenticated;

-- Post-operation verification query:
select
  d.defaclobjtype,
  n.nspname as schema_name,
  pg_get_userbyid(d.defaclrole) as owner_role,
  pg_get_userbyid(a.grantee) as grantee,
  a.privilege_type
from pg_default_acl d
join pg_namespace n on n.oid = d.defaclnamespace
cross join lateral aclexplode(d.defaclacl) a
where n.nspname in ('public', 'private')
  and d.defaclrole = 'supabase_admin'::regrole
  and (a.grantee = 0 or pg_get_userbyid(a.grantee) in ('anon', 'authenticated'))
order by d.defaclobjtype, n.nspname, grantee, a.privilege_type;
