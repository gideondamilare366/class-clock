-- OWNER-LEVEL OPERATION: run only while connected as supabase_admin,
-- or as a role that is a member of supabase_admin. The postgres migration role
-- cannot change another role's default ACL without membership.
--
-- This script changes defaults for future objects only. It does not revoke
-- privileges on existing objects and does not apply any application migration.
-- Verify the current role and inspect pg_default_acl before and after execution.

do $block$
begin
  if current_user <> 'supabase_admin'
    and not pg_has_role(current_user, 'supabase_admin', 'MEMBER') then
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

-- Fail closed if any global or schema-scoped broad default ACL remains.
do $verify$
begin
  if exists (
    select 1
    from pg_default_acl d
    cross join lateral aclexplode(d.defaclacl) a
    where d.defaclrole = 'supabase_admin'::regrole
      and (
        d.defaclnamespace = 0::oid
        or d.defaclnamespace in ('public'::regnamespace::oid, 'private'::regnamespace::oid)
      )
      and (a.grantee = 0 or pg_get_userbyid(a.grantee) in ('anon', 'authenticated'))
  ) then
    raise exception 'supabase_admin still has broad default privileges; do not proceed with production rollout';
  end if;
end;
$verify$;

-- Post-operation verification query. Expected result: zero rows.
select
  d.defaclobjtype,
  coalesce(n.nspname, '<global>') as schema_name,
  pg_get_userbyid(d.defaclrole) as owner_role,
  pg_get_userbyid(a.grantee) as grantee,
  a.privilege_type
from pg_default_acl d
left join pg_namespace n on n.oid = d.defaclnamespace
cross join lateral aclexplode(d.defaclacl) a
where d.defaclrole = 'supabase_admin'::regrole
  and (
    d.defaclnamespace = 0::oid
    or d.defaclnamespace in ('public'::regnamespace::oid, 'private'::regnamespace::oid)
  )
  and (a.grantee = 0 or pg_get_userbyid(a.grantee) in ('anon', 'authenticated'))
order by d.defaclobjtype, schema_name, grantee, a.privilege_type;
