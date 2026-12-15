-- Owner-run bootstrap for the first FUADSI Institution Admin and the two
-- named Class Clock Super Admins.
-- Run only after all three people have created Auth accounts and confirmed email.
-- Never place passwords in this file. Supabase Auth owns password hashing.
-- Both Super Admins must enroll an authenticator and reach AAL2 before access.

begin;

do $bootstrap$
declare
  admin_email text := lower(btrim('REPLACE_WITH_FUADSI_ADMIN_EMAIL'));
  super_admin_emails text[] := array[
    'gideondamilare36@gmail.com',
    'adeoladaniel2906@gmail.com'
  ];
  admin_user_id uuid;
  super_admin_user_ids uuid[];
  fuadsi_id uuid;
begin
  if admin_email like 'replace_with_%' or admin_email = '' then
    raise exception 'Replace the FUADSI Institution Admin email placeholder before running this script';
  end if;

  if admin_email = any(super_admin_emails) then
    raise exception 'Use a separate Auth account for the FUADSI Institution Admin';
  end if;

  select id into admin_user_id
  from auth.users
  where lower(email) = admin_email
    and email_confirmed_at is not null;

  if admin_user_id is null then
    raise exception 'No email-confirmed Auth user exists for the configured Institution Admin email';
  end if;

  select array_agg(u.id order by lower(u.email))
  into super_admin_user_ids
  from auth.users u
  where lower(u.email) = any(super_admin_emails)
    and u.email_confirmed_at is not null;

  if coalesce(array_length(super_admin_user_ids, 1), 0) <> cardinality(super_admin_emails) then
    raise exception 'Both named Super Admin email accounts must exist in Supabase Auth and be email-confirmed before provisioning';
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

  insert into public.platform_roles (user_id, role, granted_by)
  select user_id, 'super_admin', null
  from unnest(super_admin_user_ids) as ids(user_id)
  on conflict (user_id, role)
  do update set
    revoked_at = null,
    granted_at = now(),
    granted_by = null;
end;
$bootstrap$;

commit;
