-- Enforce MFA at the database authorization boundary for every Admin and Super Admin policy.
-- This preserves the existing Super Admin role and its platform-wide scope; it adds
-- the AAL2 requirement rather than removing or demoting the role.

create or replace function private.is_super_admin()
returns boolean
language sql
stable
security definer
set search_path = ''
as $function$
  select (select auth.jwt() ->> 'aal') = 'aal2'
    and exists (
      select 1 from public.platform_roles pr
      where pr.user_id = (select auth.uid())
        and pr.role = 'super_admin'
        and pr.revoked_at is null
    );
$function$;

create or replace function private.is_institution_admin(target_institution uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $function$
  select (select auth.jwt() ->> 'aal') = 'aal2'
    and (
      private.is_super_admin()
      or exists (
        select 1 from public.institution_memberships im
        where im.institution_id = target_institution
          and im.user_id = (select auth.uid())
          and im.role = 'admin'
          and im.status = 'active'
      )
    );
$function$;

create or replace function private.is_institution_admin_text(target_institution text)
returns boolean
language sql
stable
security definer
set search_path = ''
as $function$
  select (select auth.jwt() ->> 'aal') = 'aal2'
    and (
      private.is_super_admin()
      or exists (
        select 1 from public.institution_memberships im
        where im.institution_id::text = target_institution
          and im.user_id = (select auth.uid())
          and im.role = 'admin'
          and im.status = 'active'
      )
    );
$function$;

create or replace function private.can_view_profile(target_user uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $function$
  select target_user = (select auth.uid())
    or private.is_super_admin()
    or (
      (select auth.jwt() ->> 'aal') = 'aal2'
      and exists (
        select 1
        from public.institution_memberships mine
        join public.institution_memberships theirs
          on theirs.institution_id = mine.institution_id
        where mine.user_id = (select auth.uid())
          and mine.role = 'admin'
          and mine.status = 'active'
          and theirs.user_id = target_user
          and theirs.status = 'active'
      )
    );
$function$;

revoke all on function private.is_super_admin() from public, anon;
revoke all on function private.is_institution_admin(uuid) from public, anon;
revoke all on function private.is_institution_admin_text(text) from public, anon;
revoke all on function private.can_view_profile(uuid) from public, anon;
grant execute on function private.is_super_admin() to authenticated;
grant execute on function private.is_institution_admin(uuid) to authenticated;
grant execute on function private.is_institution_admin_text(text) to authenticated;
grant execute on function private.can_view_profile(uuid) to authenticated;

comment on function private.is_super_admin() is
  'Returns true only for an active Super Admin session at AAL2. The role and platform scope are preserved.';
comment on function private.is_institution_admin(uuid) is
  'Returns true only for an active institution Admin or Super Admin session at AAL2.';

-- Users may inspect only their own platform-role row before MFA so the
-- dedicated MFA setup page can determine whether they are an Admin/Super Admin.
-- This grants no platform privileges and exposes no other user's role.
drop policy if exists platform_roles_read_self_for_mfa on public.platform_roles;
create policy platform_roles_read_self_for_mfa
on public.platform_roles for select to authenticated
using (user_id = (select auth.uid()));

