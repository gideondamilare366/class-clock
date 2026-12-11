-- Limit client writes to the exact reminder lifecycle fields the Student app uses.
-- Scheduling authorization is enforced here as well as in the Next.js API.

create or replace function private.can_schedule_class_reminder(
  p_class_id uuid,
  p_timetable_entry_id uuid
)
returns boolean
language sql
stable
security definer
set search_path = ''
as $function$
  select exists (
    select 1
    from public.institution_memberships membership
    join public.classes class_record
      on class_record.id = p_class_id
     and class_record.institution_id = membership.institution_id
     and class_record.department_id = membership.department_id
     and class_record.academic_level = membership.academic_level
    join public.courses course
      on course.id = class_record.course_id
     and course.institution_id = class_record.institution_id
    join public.timetable_entries timetable_entry
      on timetable_entry.id = p_timetable_entry_id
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
    where membership.user_id = (select auth.uid())
      and membership.role = 'student'
      and membership.status = 'active'
      and membership.matric_verification_status = 'verified'
      and membership.matric_verified_at is not null
      and membership.matric_verified_by is not null
      and membership.matric_verification_method = 'admin_roster_review'
      and class_record.status = 'active'
      and class_record.academic_session_id = timetable.academic_session_id
      and class_record.department_id = timetable.department_id
      and course.status = 'active'
      and (course.department_id is null or course.department_id = class_record.department_id)
      and timetable.status = 'published'
      and academic_session.is_current = true
      and department.status = 'active'
  );
$function$;

revoke all on function private.can_schedule_class_reminder(uuid, uuid)
  from public, anon;
grant execute on function private.can_schedule_class_reminder(uuid, uuid)
  to authenticated;

drop policy if exists reminders_owner_insert on public.reminders;
create policy reminders_owner_insert on public.reminders
for insert to authenticated
with check (
  user_id = (select auth.uid())
  and class_id is not null
  and timetable_entry_id is not null
  and status = 'pending'
  and remind_at > now()
  and remind_at <= now() + interval '15 days'
  and private.can_schedule_class_reminder(class_id, timetable_entry_id)
);

create or replace function private.guard_user_reminder_status_change()
returns trigger
language plpgsql
security invoker
set search_path = ''
as $function$
begin
  if coalesce((select auth.jwt() ->> 'role'), '') = 'authenticated' then
    if new.status is not distinct from old.status then
      return new;
    end if;

    if new.status = 'cancelled' and old.status in ('pending', 'failed') then
      return new;
    end if;

    if new.status = 'pending' and old.status in ('cancelled', 'failed') then
      return new;
    end if;

    raise exception 'Clients may only cancel or reactivate their own pending reminders'
      using errcode = '42501';
  end if;

  return new;
end;
$function$;

revoke all on function private.guard_user_reminder_status_change()
  from public, anon, authenticated, service_role;

drop trigger if exists guard_user_reminder_status_change on public.reminders;
create trigger guard_user_reminder_status_change
before update of status on public.reminders
for each row
execute function private.guard_user_reminder_status_change();

-- Notifications are server-created; users may only mark their own item read/unread.
revoke insert, update, delete on public.notifications from authenticated;
grant update (read_at) on public.notifications to authenticated;

-- A reminder's identity, schedule, recipient and delivery channel are immutable
-- to clients. The database supplies the pending status and timestamp defaults.
revoke insert, update on public.reminders from authenticated;
grant insert (user_id, class_id, timetable_entry_id, title, remind_at, channel)
  on public.reminders to authenticated;
grant update (status) on public.reminders to authenticated;

-- Device registrations use delete+insert from the API; no client-side update is needed.
revoke update on public.user_push_subscriptions from authenticated;
drop policy if exists push_subscriptions_owner_update on public.user_push_subscriptions;

comment on function private.can_schedule_class_reminder(uuid, uuid) is
  'Allows reminder creation only for the authenticated active verified student and their matching published current timetable.';
comment on function private.guard_user_reminder_status_change() is
  'Restricts authenticated reminder status transitions to pending/cancelled lifecycle actions; service-role dispatch remains trusted.';
