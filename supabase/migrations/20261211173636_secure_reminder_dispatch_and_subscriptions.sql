-- Revalidate queued class reminders at dispatch time and constrain push endpoints.
-- This migration is additive. Apply to production only through the approved
-- owner-controlled release procedure after the isolated pgTAP suite passes.

alter table public.user_push_subscriptions
  add constraint user_push_subscriptions_endpoint_length_check
    check (pg_catalog.char_length(endpoint) between 1 and 2048),
  add constraint user_push_subscriptions_p256dh_check
    check (
      pg_catalog.char_length(p256dh) between 80 and 100
      and p256dh ~ '^[A-Za-z0-9_-]+$'
    ),
  add constraint user_push_subscriptions_auth_secret_check
    check (
      pg_catalog.char_length(auth_secret) between 16 and 32
      and auth_secret ~ '^[A-Za-z0-9_-]+$'
    ),
  add constraint user_push_subscriptions_user_agent_length_check
    check (user_agent is null or pg_catalog.char_length(user_agent) <= 512);

-- Enforce a per-account device cap in the database, including direct Data API
-- inserts that bypass the Next.js validation layer. The advisory lock prevents
-- concurrent inserts from racing past the limit.
create or replace function private.enforce_user_push_subscription_limit()
returns trigger
language plpgsql
security definer
set search_path = ''
as $function$
declare
  existing_count bigint;
  authenticated_user_id uuid;
begin
  if new.user_id is null then
    raise exception 'A push subscription owner is required' using errcode = '23514';
  end if;

  authenticated_user_id := auth.uid();
  if authenticated_user_id is not null
     and authenticated_user_id is distinct from new.user_id then
    raise exception 'A push subscription must belong to the authenticated account'
      using errcode = '42501';
  end if;

  perform pg_catalog.pg_advisory_xact_lock(
    pg_catalog.hashtextextended(new.user_id::text, 0)
  );

  select count(*)
    into existing_count
  from public.user_push_subscriptions subscription
  where subscription.user_id = new.user_id
    and subscription.id <> new.id;

  if existing_count >= 10 then
    raise exception 'Maximum of 10 push subscriptions per account is allowed'
      using errcode = '23514';
  end if;

  return new;
end;
$function$;

revoke all on function private.enforce_user_push_subscription_limit()
  from public, anon, authenticated, service_role;

drop trigger if exists enforce_user_push_subscription_limit
  on public.user_push_subscriptions;
create trigger enforce_user_push_subscription_limit
before insert or update of user_id on public.user_push_subscriptions
for each row
execute function private.enforce_user_push_subscription_limit();

comment on function private.enforce_user_push_subscription_limit() is
  'Serializes per-user push subscription writes and enforces a maximum of ten devices without exposing the trigger function to API roles.';

-- The dispatcher uses this read-only RPC immediately before creating an
-- in-app notification or sending a push. It deliberately runs as the caller:
-- service_role already bypasses RLS and has table access, while no elevated
-- database privileges are needed by this function.
create or replace function public.can_dispatch_reminder(p_reminder_id uuid)
returns boolean
language plpgsql
stable
security invoker
set search_path = ''
as $function$
begin
  if coalesce(auth.jwt() ->> 'role', '') <> 'service_role' then
    raise exception 'Service role is required to validate reminder delivery'
      using errcode = '42501';
  end if;

  return exists (
    select 1
    from public.reminders reminder
    join public.classes class_record
      on class_record.id = reminder.class_id
    join public.courses course
      on course.id = class_record.course_id
     and course.institution_id = class_record.institution_id
    join public.timetable_entries timetable_entry
      on timetable_entry.id = reminder.timetable_entry_id
     and timetable_entry.class_id = class_record.id
     and timetable_entry.institution_id = class_record.institution_id
    join public.timetables timetable
      on timetable.id = timetable_entry.timetable_id
     and timetable.institution_id = class_record.institution_id
    join public.academic_sessions academic_session
      on academic_session.id = timetable.academic_session_id
     and academic_session.institution_id = class_record.institution_id
    join public.departments department
      on department.id = class_record.department_id
     and department.institution_id = class_record.institution_id
    join public.institution_memberships membership
      on membership.institution_id = class_record.institution_id
     and membership.user_id = reminder.user_id
    where reminder.id = p_reminder_id
      and reminder.class_id is not null
      and reminder.timetable_entry_id is not null
      and reminder.status = 'processing'
      and reminder.channel in ('push', 'in_app')
      and reminder.remind_at <= now()
      and class_record.status = 'active'
      and class_record.academic_session_id = timetable.academic_session_id
      and class_record.department_id = timetable.department_id
      and course.status = 'active'
      and (course.department_id is null or course.department_id = class_record.department_id)
      and timetable.status = 'published'
      and academic_session.is_current = true
      and department.status = 'active'
      and membership.role = 'student'
      and membership.status = 'active'
      and membership.matric_verification_status = 'verified'
      and membership.matric_verified_at is not null
      and membership.matric_verified_by is not null
      and membership.matric_verification_method = 'admin_roster_review'
      and membership.department_id = class_record.department_id
      and membership.academic_level = class_record.academic_level
  );
end;
$function$;

revoke all on function public.can_dispatch_reminder(uuid)
  from public, anon, authenticated;
grant execute on function public.can_dispatch_reminder(uuid) to service_role;

comment on function public.can_dispatch_reminder(uuid) is
  'Returns true only for a due, claimed class reminder whose recipient still has an active verified membership matching the active department, level, class and published current timetable. Service-role only.';
