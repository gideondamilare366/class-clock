-- Complete the department timetable conflict-review contract.
-- This is additive: the earlier timetable/RPC migrations are already part of
-- the candidate history and must not be rewritten.

alter table public.timetables
  add column if not exists conflict_reviewed_at timestamptz,
  add column if not exists conflict_reviewed_by uuid references auth.users(id) on delete restrict,
  add column if not exists conflict_review_note text;

alter table public.timetables
  drop constraint if exists timetables_conflict_review_complete_check,
  add constraint timetables_conflict_review_complete_check
    check (
      (conflict_reviewed_at is null and conflict_reviewed_by is null and conflict_review_note is null)
      or (
        conflict_reviewed_at is not null
        and conflict_reviewed_by is not null
        and conflict_review_note is not null
        and length(btrim(conflict_review_note)) between 10 and 500
      )
    );

-- Students in archived departments must not retain access through either the
-- cohort timetable path or the legacy explicit-enrollment path. Admin and
-- assigned Course Representative access remains governed by their own checks.
create or replace function private.can_view_class_for_timetable(target_class_id uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $function$
  select exists (
    select 1
    from public.classes c
    where c.id = target_class_id
      and c.status = 'active'
      and (
        private.is_super_admin()
        or private.is_institution_admin(c.institution_id)
        or private.is_assigned_course_rep(c.institution_id, c.id)
        or exists (
          select 1
          from public.institution_memberships im
          join public.academic_sessions s
            on s.id = c.academic_session_id
           and s.institution_id = c.institution_id
           and s.is_current = true
          where im.institution_id = c.institution_id
            and im.user_id = (select auth.uid())
            and im.role = 'student'
            and im.status = 'active'
            and im.matric_verification_status = 'verified'
            and im.department_id = c.department_id
            and im.academic_level = c.academic_level
            and c.department_id is not null
            and c.academic_level is not null
            and exists (
              select 1
              from public.departments d
              where d.id = c.department_id
                and d.institution_id = c.institution_id
                and d.status = 'active'
            )
            and exists (
              select 1
              from public.timetable_entries te
              join public.timetables t
                on t.id = te.timetable_id
               and t.institution_id = te.institution_id
              where te.class_id = c.id
                and t.status = 'published'
                and t.academic_session_id = c.academic_session_id
                and t.department_id = c.department_id
            )
        )
        or exists (
          select 1
          from public.enrollments e
          join public.institution_memberships im
            on im.institution_id = e.institution_id
           and im.user_id = e.student_id
          where e.institution_id = c.institution_id
            and e.class_id = c.id
            and e.student_id = (select auth.uid())
            and e.status = 'active'
            and im.role = 'student'
            and im.status = 'active'
            and im.matric_verification_status = 'verified'
            and (
              c.department_id is null
              or exists (
                select 1
                from public.departments d
                where d.id = c.department_id
                  and d.institution_id = c.institution_id
                  and d.status = 'active'
              )
            )
            and (
              (
                c.department_id is null
                and c.academic_level is null
                and im.department_id is null
                and im.academic_level is null
              )
              or (
                c.department_id is not null
                and c.academic_level is not null
                and im.department_id = c.department_id
                and im.academic_level = c.academic_level
              )
            )
        )
      )
  );
$function$;

revoke all on function private.can_view_class_for_timetable(uuid) from public, anon;
grant execute on function private.can_view_class_for_timetable(uuid) to authenticated;

-- Any change to a draft's entries invalidates its previous department review.
-- The trigger function is not an RPC and is not executable by client roles.
create or replace function private.reset_timetable_conflict_review()
returns trigger
language plpgsql
security definer
set search_path = ''
as $function$
begin
  if tg_op in ('UPDATE', 'DELETE') then
    update public.timetables
    set conflict_reviewed_at = null,
        conflict_reviewed_by = null,
        conflict_review_note = null
    where id = old.timetable_id
      and status = 'draft'
      and conflict_reviewed_at is not null;
  end if;

  if tg_op in ('INSERT', 'UPDATE') then
    update public.timetables
    set conflict_reviewed_at = null,
        conflict_reviewed_by = null,
        conflict_review_note = null
    where id = new.timetable_id
      and status = 'draft'
      and conflict_reviewed_at is not null;
  end if;

  return null;
end;
$function$;

revoke all on function private.reset_timetable_conflict_review() from public, anon, authenticated;
drop trigger if exists reset_timetable_conflict_review on public.timetable_entries;
create trigger reset_timetable_conflict_review
after insert or update or delete on public.timetable_entries
for each row execute function private.reset_timetable_conflict_review();

-- Extend the existing audit trigger so department confirmation is immutable
-- audit evidence, while clearing a stale review does not create a false approval.
create or replace function private.audit_timetable_mutation()
returns trigger
language plpgsql
security definer
set search_path = ''
as $function$
declare
  actor uuid := (select auth.uid());
  event_name text;
begin
  if actor is null then
    return new;
  end if;

  if tg_op = 'INSERT' and new.status = 'draft' then
    event_name := 'timetable.draft_created';
  elsif tg_op = 'UPDATE' and old.status is distinct from new.status then
    event_name := case new.status
      when 'published' then 'timetable.published'
      when 'archived' then 'timetable.archived'
      else null
    end;
  elsif tg_op = 'UPDATE'
    and old.conflict_reviewed_at is distinct from new.conflict_reviewed_at
    and new.conflict_reviewed_at is not null then
    event_name := 'timetable.conflicts_confirmed';
  end if;

  if event_name is not null then
    insert into public.audit_logs (
      institution_id, actor_id, action, entity_type, entity_id, details
    ) values (
      new.institution_id,
      actor,
      event_name,
      'timetable',
      new.id::text,
      jsonb_build_object(
        'department_id', new.department_id,
        'academic_session_id', new.academic_session_id,
        'title', new.title,
        'status', new.status,
        'conflict_review_note', case
          when event_name = 'timetable.conflicts_confirmed' then new.conflict_review_note
          else null
        end
      )
    );
  end if;

  return new;
end;
$function$;

revoke all on function private.audit_timetable_mutation() from public, anon, authenticated;
drop trigger if exists audit_timetable_mutation on public.timetables;
create trigger audit_timetable_mutation
after insert or update of status, conflict_reviewed_at on public.timetables
for each row execute function private.audit_timetable_mutation();

comment on column public.timetables.conflict_reviewed_at is
  'Timestamp of the most recent AAL2 Admin confirmation of same-level timetable overlaps. Any draft entry mutation clears this review.';
comment on column public.timetables.conflict_reviewed_by is
  'Auth user ID of the Admin who confirmed same-level timetable overlaps.';
comment on column public.timetables.conflict_review_note is
  'Required 10–500 character reason recorded with an Admin timetable conflict confirmation.';
