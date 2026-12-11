-- Owner-run bootstrap for the first FUADSI Institution Admin and Super Admin.
-- Run only after both people have created Auth accounts and confirmed their email.
-- Replace both email placeholders before executing. Never put passwords in this file.
-- Supabase Auth owns password hashing; the Admin app requires each privileged
-- account to enroll an authenticator and reach AAL2 before privileged access.

begin;

do $bootstrap$
declare
  admin_email text := lower(btrim('REPLACE_WITH_FUADSI_ADMIN_EMAIL'));
  super_admin_email text := lower(btrim('REPLACE_WITH_SUPER_ADMIN_EMAIL'));
  admin_user_id uuid;
  super_admin_user_id uuid;
  fuadsi_id uuid;
begin
  if admin_email like 'replace_with_%'
     or super_admin_email like 'replace_with_%'
     or admin_email = ''
     or super_admin_email = '' then
    raise exception 'Replace both privileged account email placeholders before running this script';
  end if;

  if admin_email = super_admin_email then
    raise exception 'Use separate Auth accounts for Institution Admin and Super Admin';
  end if;

  select id into admin_user_id
  from auth.users
  where lower(email) = admin_email
    and email_confirmed_at is not null;

  if admin_user_id is null then
    raise exception 'No email-confirmed Auth user exists for the configured Institution Admin email';
  end if;

  select id into super_admin_user_id
  from auth.users
  where lower(email) = super_admin_email
    and email_confirmed_at is not null;

  if super_admin_user_id is null then
    raise exception 'No email-confirmed Auth user exists for the configured Super Admin email';
  end if;

  select id into fuadsi_id
  from public.institutions
  where slug = 'fuadsi'
    and status = 'active';

  if fuadsi_id is null then
    raise exception 'Provision the approved FUADSI institution (slug fuadsi) before granting roles';
  end if;

  insert into public.institution_memberships (
    institution_id, user_id, role, status
  ) values (
    fuadsi_id, admin_user_id, 'admin', 'active'
  )
  on conflict (institution_id, user_id)
  do update set
    role = 'admin',
    status = 'active',
    department_id = null,
    academic_level = null,
    updated_at = now();

  insert into public.platform_roles (
    user_id, role, granted_by
  ) values (
    super_admin_user_id, 'super_admin', null
  )
  on conflict (user_id, role)
  do update set
    revoked_at = null,
    granted_at = now(),
    granted_by = null;
end;
$bootstrap$;

commit;
