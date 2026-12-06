-- Email-first Student identity and optional institution matric verification.
-- Supabase Auth UUID remains the permanent identity. Matric numbers are not
-- login credentials and are never used to resolve an email address.
-- This replaces the superseded roster/claim/matric-login prototype. The
-- historical migration is not live-applied; production still has six baselines.

alter table public.institution_memberships
  add column matric_number_normalized text,
  add column matric_verification_status text not null default 'not_provided'
    check (matric_verification_status in ('not_provided', 'pending_verification', 'verified', 'rejected')),
  add column matric_verified_at timestamptz,
  add column matric_verified_by uuid references auth.users(id) on delete restrict,
  add column matric_verification_method text
    check (matric_verification_method is null or matric_verification_method in ('admin_roster_review'));

update public.institution_memberships
set matric_number_normalized = upper(nullif(btrim(matric_number), '')),
    matric_verification_status = case
      when nullif(btrim(matric_number), '') is null then 'not_provided'
      else 'pending_verification'
    end;

alter table public.institution_memberships
  add constraint institution_memberships_matric_nonempty
    check (matric_number is null or length(btrim(matric_number)) between 2 and 64),
  add constraint institution_memberships_matric_verification_consistent
    check (
      (matric_verification_status = 'verified'
        and matric_number is not null
        and matric_number_normalized is not null
        and matric_verified_at is not null
        and matric_verified_by is not null
        and matric_verification_method is not null)
      or
      (matric_verification_status <> 'verified'
        and matric_verified_at is null
        and matric_verified_by is null)
    );

create unique index institution_memberships_matric_normalized_unique
  on public.institution_memberships(institution_id, matric_number_normalized)
  where matric_number_normalized is not null;

create index institution_memberships_matric_verification_idx
  on public.institution_memberships(institution_id, matric_verification_status, created_at);

-- A user can only add/update their own Student membership through this RPC.
-- Email verification is required before an institution membership is created.
create or replace function public.register_student_membership(
  p_institution_id uuid,
  p_matric_number text default null
)
returns uuid
language plpgsql
security definer
set search_path = ''
as $function$
declare
  actor uuid := (select auth.uid());
  clean_matric text := nullif(btrim(p_matric_number), '');
  membership_id uuid;
begin
  if actor is null then
    raise exception 'Authentication is required' using errcode = '42501';
  end if;

  if not exists (
    select 1 from auth.users u
    where u.id = actor and u.email_confirmed_at is not null
  ) then
    raise exception 'Verified email is required before institution onboarding' using errcode = '42501';
  end if;

  if not exists (
    select 1 from public.institutions i
    where i.id = p_institution_id and i.status = 'active'
  ) then
    raise exception 'Institution is unavailable' using errcode = '42501';
  end if;

  if clean_matric is not null and length(clean_matric) not between 2 and 64 then
    raise exception 'Matric number must be between 2 and 64 characters' using errcode = '22023';
  end if;

  insert into public.institution_memberships (
    institution_id, user_id, role, status, matric_number,
    matric_number_normalized, matric_verification_status
  ) values (
    p_institution_id, actor, 'student', 'active', clean_matric,
    upper(clean_matric), case when clean_matric is null then 'not_provided' else 'pending_verification' end
  )
  on conflict (institution_id, user_id) do update
    set matric_number = coalesce(excluded.matric_number, public.institution_memberships.matric_number),
        matric_number_normalized = coalesce(excluded.matric_number_normalized, public.institution_memberships.matric_number_normalized),
        matric_verification_status = case
          when excluded.matric_number is null then public.institution_memberships.matric_verification_status
          else 'pending_verification'
        end,
        matric_verified_at = case
          when excluded.matric_number is null then public.institution_memberships.matric_verified_at
          else null
        end,
        matric_verified_by = case
          when excluded.matric_number is null then public.institution_memberships.matric_verified_by
          else null
        end,
        matric_verification_method = case
          when excluded.matric_number is null then public.institution_memberships.matric_verification_method
          else null
        end,
        updated_at = now()
    where public.institution_memberships.role = 'student'
      and public.institution_memberships.status = 'active'
      and public.institution_memberships.matric_verification_status <> 'verified'
  returning id into membership_id;

  if membership_id is null then
    raise exception 'Existing membership cannot be changed through Student onboarding' using errcode = '42501';
  end if;

  insert into public.audit_logs (
    institution_id, actor_id, action, entity_type, entity_id, details
  ) values (
    p_institution_id, actor, 'student_onboarding.saved',
    'institution_membership', membership_id::text,
    jsonb_build_object('matric_number_provided', clean_matric is not null)
  );

  return membership_id;
end;
$function$;

revoke all on function public.register_student_membership(uuid, text) from public, anon;
grant execute on function public.register_student_membership(uuid, text) to authenticated;

-- Verification is an Admin-only, institution-scoped, AAL2 operation.
-- An administrator cannot verify their own membership.
create or replace function public.verify_student_matric_number(
  p_membership_id uuid,
  p_verified boolean,
  p_method text,
  p_evidence_reference text
)
returns boolean
language plpgsql
security definer
set search_path = ''
as $function$
declare
  actor uuid := (select auth.uid());
  target public.institution_memberships%rowtype;
begin
  if actor is null or (select auth.jwt() ->> 'aal') <> 'aal2' then
    raise exception 'Administrator MFA is required' using errcode = '42501';
  end if;

  if p_verified is null or p_method is null
    or p_method <> 'admin_roster_review'
    or p_evidence_reference is null
    or length(btrim(p_evidence_reference)) < 8
    or length(btrim(p_evidence_reference)) > 500 then
    raise exception 'A valid decision, Admin review method, and evidence reference are required' using errcode = '22023';
  end if;

  select * into target
  from public.institution_memberships im
  where im.id = p_membership_id
  for update;

  if target.id is null
    or target.role <> 'student'
    or target.status <> 'active'
    or target.matric_number_normalized is null
    or target.user_id = actor
    or target.matric_verification_status <> 'pending_verification'
    or not private.is_institution_admin(target.institution_id) then
    raise exception 'Membership is unavailable for verification' using errcode = '42501';
  end if;

  update public.institution_memberships
  set matric_verification_status = case when p_verified then 'verified' else 'rejected' end,
      matric_verified_at = case when p_verified then now() else null end,
      matric_verified_by = case when p_verified then actor else null end,
      matric_verification_method = p_method,
      updated_at = now()
  where id = target.id;

  insert into public.audit_logs (
    institution_id, actor_id, action, entity_type, entity_id, details
  ) values (
    target.institution_id, actor,
    case when p_verified then 'student_matric.verified' else 'student_matric.rejected' end,
    'institution_membership', target.id::text,
    jsonb_build_object('method', p_method, 'subject_user_id', target.user_id, 'evidence_reference', btrim(p_evidence_reference))
  );

  return true;
end;
$function$;

revoke all on function public.verify_student_matric_number(uuid, boolean, text, text) from public, anon;
grant execute on function public.verify_student_matric_number(uuid, boolean, text, text) to authenticated;

-- Trusted security-definer onboarding may update the caller's own matric
-- fields. Direct authenticated self-edits remain denied; identity/scope fields
-- remain immutable for every caller.
create or replace function private.guard_membership_identity_and_self_change()
returns trigger
language plpgsql
security invoker
set search_path = ''
as $function$
begin
  if tg_op = 'UPDATE' then
    if new.id is distinct from old.id
      or new.institution_id is distinct from old.institution_id
      or new.user_id is distinct from old.user_id
      or new.created_at is distinct from old.created_at then
      raise exception 'Membership identity and institution scope are immutable'
        using errcode = '42501';
    end if;

    if old.user_id = (select auth.uid())
      and not private.is_super_admin()
      and current_user not in ('postgres', 'service_role') then
      raise exception 'Administrators cannot change their own membership'
        using errcode = '42501';
    end if;
    return new;
  end if;

  if tg_op = 'DELETE' then
    if old.user_id = (select auth.uid())
      and not private.is_super_admin()
      and current_user not in ('postgres', 'service_role') then
      raise exception 'Administrators cannot delete their own membership'
        using errcode = '42501';
    end if;
    return old;
  end if;

  return new;
end;
$function$;

revoke all on function private.guard_membership_identity_and_self_change() from public, anon, authenticated;

-- Matric and verification fields may only be changed by the trusted RPCs above.
create or replace function private.guard_matric_verification_fields()
returns trigger
language plpgsql
security invoker
set search_path = ''
as $function$
begin
  if tg_op = 'INSERT' then
    if new.matric_verification_status = 'verified'
      or new.matric_verified_at is not null
      or new.matric_verified_by is not null
      or new.matric_verification_method is not null then
      raise exception 'Matric verification must use the trusted verification workflow'
        using errcode = '42501';
    end if;

    if new.matric_number is not null then
      new.matric_number := btrim(new.matric_number);
      new.matric_number_normalized := upper(new.matric_number);
      new.matric_verification_status := 'pending_verification';
    else
      new.matric_number_normalized := null;
      new.matric_verification_status := 'not_provided';
    end if;
    return new;
  end if;

  if (
    new.matric_number is distinct from old.matric_number
    or new.matric_number_normalized is distinct from old.matric_number_normalized
    or new.matric_verification_status is distinct from old.matric_verification_status
    or new.matric_verified_at is distinct from old.matric_verified_at
    or new.matric_verified_by is distinct from old.matric_verified_by
    or new.matric_verification_method is distinct from old.matric_verification_method
  ) and current_user not in ('postgres', 'service_role') then
    raise exception 'Matric identity and verification metadata require trusted server operations'
      using errcode = '42501';
  end if;

  return new;
end;
$function$;

revoke all on function private.guard_matric_verification_fields() from public, anon, authenticated;
drop trigger if exists guard_matric_verification_fields on public.institution_memberships;
create trigger guard_matric_verification_fields
before insert or update on public.institution_memberships
for each row execute function private.guard_matric_verification_fields();

-- Remove broad table-level UPDATE so clients cannot alter role, matric, or
-- verification fields directly. Admin suspension remains available via status.
revoke update on public.institution_memberships from authenticated;
grant update (status) on public.institution_memberships to authenticated;

comment on column public.institution_memberships.matric_verification_status is
  'Institution-controlled matric verification state. Only the trusted registration and AAL2 Admin verification RPCs may change it.';
comment on function public.register_student_membership(uuid, text) is
  'Creates or updates only the caller own Student membership after email verification. Matric remains pending until Admin verification.';
comment on function public.verify_student_matric_number(uuid, boolean, text, text) is
  'AAL2 institution Admin/Super Admin verification with self-verification denied and immutable audit attribution.';
