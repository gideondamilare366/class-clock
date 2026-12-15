-- Matric numbers are optional, but a student's first submission is immutable.
-- Students may save a blank onboarding record and submit a matric number later.
-- Once a non-empty value is submitted, only a trusted administrative correction
-- workflow may change it; the student RPC is idempotent for the same value.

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
  existing public.institution_memberships%rowtype;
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

  -- Create the optional membership once. The targeted conflict clause handles
  -- concurrent onboarding attempts without swallowing matric uniqueness errors.
  insert into public.institution_memberships (
    institution_id, user_id, role, status, matric_number,
    matric_number_normalized, matric_verification_status
  ) values (
    p_institution_id, actor, 'student', 'active', clean_matric,
    upper(clean_matric),
    case when clean_matric is null then 'not_provided' else 'pending_verification' end
  )
  on conflict (institution_id, user_id) do nothing
  returning id into membership_id;

  if membership_id is not null then
    insert into public.audit_logs (
      institution_id, actor_id, action, entity_type, entity_id, details
    ) values (
      p_institution_id, actor, 'student_onboarding.saved',
      'institution_membership', membership_id::text,
      jsonb_build_object('matric_number_provided', clean_matric is not null)
    );
    return membership_id;
  end if;

  select * into existing
  from public.institution_memberships im
  where im.institution_id = p_institution_id
    and im.user_id = actor
  for update;

  if existing.id is null
    or existing.role <> 'student'
    or existing.status <> 'active' then
    raise exception 'Existing membership cannot be changed through Student onboarding'
      using errcode = '42501';
  end if;

  -- An empty save is always safe and cannot erase a prior submission.
  if clean_matric is null then
    return existing.id;
  end if;

  -- Same-value retries are safe; changing or replacing the first submitted
  -- value is denied even while the value is pending or rejected.
  if existing.matric_number is not null then
    if upper(existing.matric_number) <> upper(clean_matric) then
      raise exception 'Matric number is locked after its first submission. Contact an institution administrator for a correction.'
        using errcode = '42501';
    end if;
    return existing.id;
  end if;

  update public.institution_memberships
  set matric_number = clean_matric,
      matric_number_normalized = upper(clean_matric),
      matric_verification_status = 'pending_verification',
      matric_verified_at = null,
      matric_verified_by = null,
      matric_verification_method = null,
      updated_at = now()
  where id = existing.id
    and matric_number is null
  returning id into membership_id;

  if membership_id is null then
    raise exception 'Matric number could not be submitted. Refresh and try again.'
      using errcode = '40001';
  end if;

  insert into public.audit_logs (
    institution_id, actor_id, action, entity_type, entity_id, details
  ) values (
    p_institution_id, actor, 'student_onboarding.saved',
    'institution_membership', membership_id::text,
    jsonb_build_object('matric_number_provided', true, 'first_submission', true)
  );

  return membership_id;
end;
$function$;

revoke all on function public.register_student_membership(uuid, text) from public, anon;
grant execute on function public.register_student_membership(uuid, text) to authenticated;

comment on function public.register_student_membership(uuid, text) is
  'Creates a Student membership with an optional matric number. A first non-empty matric submission is immutable to the student; same-value retries are idempotent. Corrections require a trusted, audited administrator workflow.';
