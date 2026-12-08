-- Department- and level-scoped timetable provisioning.
-- This migration is additive. It does not seed FUADSI or publish any timetable.

alter table public.institution_memberships
  add column if not exists academic_level text;

alter table public.institution_memberships
  drop constraint if exists institution_memberships_academic_level_check,
  add constraint institution_memberships_academic_level_check
    check (academic_level is null or academic_level in ('100', '200', '300', '400', '500', '600'));

alter table public.classes
  add column if not exists academic_level text;

alter table public.classes
  drop constraint if exists classes_academic_level_check,
  add constraint classes_academic_level_check
    check (academic_level is null or academic_level in ('100', '200', '300', '400', '500', '600'));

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

create index if not exists institution_memberships_department_level_idx
  on public.institution_memberships
    (institution_id, department_id, academic_level, status, matric_verification_status)
  where role = 'student';

create index if not exists classes_department_level_session_idx
  on public.classes
    (institution_id, department_id, academic_level, academic_session_id, status);

create index if not exists timetable_entries_class_day_time_idx
  on public.timetable_entries (class_id, day_of_week, starts_at, ends_at);

-- A student sees a class only when their verified, active membership matches
-- both department and level, and that class belongs to the currently published
-- academic session. Admins and explicitly assigned Course Representatives
-- retain their existing scoped access.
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
          join public.departments d
            on d.id = c.department_id
           and d.institution_id = c.institution_id
           and d.status = 'active'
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
        -- Preserve explicit legacy enrollment access, but only when both
        -- sides have no cohort metadata or the student's cohort matches.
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

-- This SECURITY DEFINER predicate breaks the timetable <-> entry RLS cycle.
-- It checks the exact timetable/class pair while bypassing policy recursion.
create or replace function private.can_view_timetable_entry(
  target_timetable_id uuid,
  target_class_id uuid,
  target_institution_id uuid
)
returns boolean
language sql
stable
security definer
set search_path = ''
as $function$
  select exists (
    select 1
    from public.timetables t
    join public.timetable_entries te
      on te.timetable_id = t.id
     and te.institution_id = t.institution_id
    where t.id = target_timetable_id
      and t.institution_id = target_institution_id
      and te.class_id = target_class_id
      and (
        private.is_super_admin()
        or private.is_institution_admin(target_institution_id)
        or (t.status = 'published' and private.can_view_class_for_timetable(target_class_id))
      )
  );
$function$;

revoke all on function private.can_view_timetable_entry(uuid, uuid, uuid) from public, anon;
grant execute on function private.can_view_timetable_entry(uuid, uuid, uuid) to authenticated;

-- Timetable lifecycle changes are recorded server-side; clients cannot write
-- audit rows directly.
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
        'status', new.status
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

drop policy if exists classes_read_member on public.classes;
drop policy if exists classes_read_scoped on public.classes;
drop policy if exists classes_read_scoped_timetable on public.classes;
create policy classes_read_scoped_timetable
on public.classes for select to authenticated
using (private.can_view_class_for_timetable(id));

drop policy if exists courses_read_member on public.courses;
drop policy if exists courses_read_scoped on public.courses;
drop policy if exists courses_read_scoped_timetable on public.courses;
create policy courses_read_scoped_timetable
on public.courses for select to authenticated
using (
  private.is_super_admin()
  or private.is_institution_admin(institution_id)
  or exists (
    select 1 from public.classes c
    where c.course_id = courses.id
      and private.can_view_class_for_timetable(c.id)
  )
);

drop policy if exists timetables_read_published_or_admin on public.timetables;
drop policy if exists timetables_read_scoped on public.timetables;
drop policy if exists timetables_read_scoped_timetable on public.timetables;
create policy timetables_read_scoped_timetable
on public.timetables for select to authenticated
using (
  private.is_super_admin()
  or private.is_institution_admin(institution_id)
  or (
    status = 'published'
    and academic_session_id is not null
    and exists (
      select 1
      from public.institution_memberships im
      join public.academic_sessions s
        on s.id = timetables.academic_session_id
       and s.institution_id = timetables.institution_id
       and s.is_current = true
      where im.institution_id = timetables.institution_id
        and im.user_id = (select auth.uid())
        and im.role = 'student'
        and im.status = 'active'
        and im.matric_verification_status = 'verified'
        and im.department_id = timetables.department_id
    )
    and exists (
      select 1 from public.departments d
      where d.id = timetables.department_id
        and d.institution_id = timetables.institution_id
        and d.status = 'active'
    )
    and exists (
      select 1
      from public.timetable_entries te
      where te.timetable_id = timetables.id
        and private.can_view_class_for_timetable(te.class_id)
    )
  )
);

drop policy if exists timetable_entries_read_published_or_admin on public.timetable_entries;
drop policy if exists timetable_entries_read_scoped on public.timetable_entries;
drop policy if exists timetable_entries_read_scoped_timetable on public.timetable_entries;
create policy timetable_entries_read_scoped_timetable
on public.timetable_entries for select to authenticated
using (
  private.can_view_timetable_entry(timetable_id, class_id, institution_id)
);

-- Draft creation is a single invoker-rights transaction. RLS and the existing
-- AAL2 Admin predicate remain authoritative; no service-role key is involved.
create or replace function public.admin_create_timetable_draft(
  p_institution_id uuid,
  p_department_id uuid,
  p_academic_session_id uuid,
  p_title text,
  p_entries jsonb
)
returns uuid
language plpgsql
security invoker
set search_path = ''
as $function$
declare
  -- Keep PL/pgSQL variables distinct from table column names used by ON CONFLICT.
  actor_id uuid := (select auth.uid());
  new_timetable_id uuid;
  entry jsonb;
  resolved_course_id uuid;
  existing_course_department_id uuid;
  resolved_class_id uuid;
  course_code text;
  course_title text;
  existing_course_title text;
  level_code text;
  day_code smallint;
  start_time time;
  end_time time;
  venue_name text;
  lecturer text;
begin
  if actor_id is null or p_institution_id is null or p_department_id is null
     or p_academic_session_id is null
     or not private.is_institution_admin(p_institution_id) then
    raise exception 'A verified institution Admin session and complete timetable scope are required' using errcode = '42501';
  end if;

  -- Serialize timetable writes per institution/session so venue checks cannot
  -- race across different departments.
  perform pg_advisory_xact_lock(hashtextextended(
    concat_ws(':', p_institution_id::text, p_academic_session_id::text), 0
  ));

  if p_title is null or length(btrim(p_title)) not between 3 and 120 then
    raise exception 'Timetable title must be between 3 and 120 characters' using errcode = '22023';
  end if;

  if p_entries is null or jsonb_typeof(p_entries) is distinct from 'array' then
    raise exception 'Timetable entries must be a JSON array' using errcode = '22023';
  end if;
  if jsonb_array_length(p_entries) < 1 or jsonb_array_length(p_entries) > 200 then
    raise exception 'Provide between 1 and 200 timetable entries' using errcode = '22023';
  end if;
  if exists (
    select 1
    from jsonb_array_elements(p_entries) item(value)
    where jsonb_typeof(value) is distinct from 'object'
       or coalesce(value->>'course_code', '') !~ '^.{2,24}$'
       or coalesce(value->>'course_title', '') !~ '^.{2,160}$'
       or coalesce(value->>'academic_level', '') not in ('100','200','300','400','500','600')
       or coalesce(value->>'day_of_week', '') !~ '^[0-6]$'
       or coalesce(value->>'starts_at', '') !~ '^([01][0-9]|2[0-3]):[0-5][0-9]$'
       or coalesce(value->>'ends_at', '') !~ '^([01][0-9]|2[0-3]):[0-5][0-9]$'
       or coalesce(value->>'venue', '') !~ '^.{0,120}$'
       or coalesce(value->>'lecturer_name', '') !~ '^.{0,120}$'
  ) then
    raise exception 'One or more timetable entries contain invalid fields' using errcode = '22023';
  end if;

  if not exists (
    select 1 from public.departments d
    where d.id = p_department_id
      and d.institution_id = p_institution_id
      and d.status = 'active'
  ) then
    raise exception 'Department is unavailable' using errcode = '22023';
  end if;

  if not exists (
    select 1 from public.academic_sessions s
    where s.id = p_academic_session_id
      and s.institution_id = p_institution_id
  ) then
    raise exception 'Academic session is unavailable' using errcode = '22023';
  end if;

  -- A room cannot host two classes at once. Same-level timetable overlaps
  -- are retained as explicit review warnings because the official schedule
  -- may contain different student groups at the same time.
  if exists (
    select 1
    from jsonb_array_elements(p_entries) with ordinality a(value, ord)
    join jsonb_array_elements(p_entries) with ordinality b(value, ord)
      on a.ord < b.ord
    where (a.value->>'day_of_week')::smallint = (b.value->>'day_of_week')::smallint
      and nullif(btrim(a.value->>'venue'), '') is not null
      and lower(btrim(a.value->>'venue')) = lower(btrim(b.value->>'venue'))
      and (a.value->>'starts_at')::time < (b.value->>'ends_at')::time
      and (b.value->>'starts_at')::time < (a.value->>'ends_at')::time
  ) then
    raise exception 'Timetable contains an overlapping venue booking' using errcode = '22023';
  end if;

  -- A venue cannot be double-booked by another department in the same
  -- institution and academic session. The previous timetable for this same
  -- department is excluded because publication replaces it atomically.
  if exists (
    select 1
    from jsonb_array_elements(p_entries) item(value)
    join public.timetable_entries existing_entry
      on existing_entry.institution_id = p_institution_id
     and existing_entry.day_of_week = (item.value->>'day_of_week')::smallint
     and existing_entry.venue is not null
     and lower(btrim(existing_entry.venue)) = lower(btrim(item.value->>'venue'))
     and existing_entry.starts_at < (item.value->>'ends_at')::time
     and (item.value->>'starts_at')::time < existing_entry.ends_at
    join public.timetables existing_timetable
      on existing_timetable.id = existing_entry.timetable_id
     and existing_timetable.institution_id = existing_entry.institution_id
     and existing_timetable.academic_session_id = p_academic_session_id
     and existing_timetable.department_id <> p_department_id
     and existing_timetable.status = 'published'
    where nullif(btrim(item.value->>'venue'), '') is not null
  ) then
    raise exception 'Venue is already booked by another department in this academic session' using errcode = '22023';
  end if;

  insert into public.timetables (
    institution_id, title, academic_session_id, department_id, status, uploaded_by
  ) values (
    p_institution_id, btrim(p_title), p_academic_session_id, p_department_id, 'draft', actor_id
  ) returning id into new_timetable_id;

  for entry in select value from jsonb_array_elements(p_entries)
  loop
    course_code := upper(btrim(entry->>'course_code'));
    course_title := btrim(entry->>'course_title');
    level_code := entry->>'academic_level';
    day_code := (entry->>'day_of_week')::smallint;
    start_time := (entry->>'starts_at')::time;
    end_time := (entry->>'ends_at')::time;
    venue_name := nullif(btrim(entry->>'venue'), '');
    lecturer := nullif(btrim(entry->>'lecturer_name'), '');

    if length(course_code) not between 2 and 24
       or course_title is null or length(course_title) not between 2 and 160
       or level_code not in ('100','200','300','400','500','600')
       or day_code not between 0 and 6
       or start_time >= end_time then
      raise exception 'One or more timetable entries contain invalid course, level, day or time data' using errcode = '22023';
    end if;

    select c.id, c.department_id into resolved_course_id, existing_course_department_id
    from public.courses c
    where c.institution_id = p_institution_id
      and c.code = course_code
    for update;

    if resolved_course_id is not null and existing_course_department_id is distinct from p_department_id then
      raise exception 'Course code % already belongs to another department', course_code using errcode = '22023';
    end if;

    if resolved_course_id is null then
      insert into public.courses (institution_id, department_id, code, title)
      values (p_institution_id, p_department_id, course_code, course_title)
      returning id into resolved_course_id;
    else
      select c.title into existing_course_title
      from public.courses c
      where c.id = resolved_course_id
        and c.institution_id = p_institution_id;

      -- A draft must not mutate course metadata used by the currently
      -- published timetable. Catalogue corrections are a separate Admin action.
      if existing_course_title is distinct from course_title then
        raise exception 'Course title differs from the approved catalogue entry for %', course_code
          using errcode = '22023';
      end if;
    end if;

    -- Reuse a matching class before attempting INSERT. ON CONFLICT DO NOTHING
    -- can still invoke INSERT RLS checks for a duplicate row, so a visible
    -- existing cohort class must be resolved with SELECT first.
    select c.id into resolved_class_id
    from public.classes c
    where c.institution_id = p_institution_id
      and c.course_id = resolved_course_id
      and c.academic_session_id = p_academic_session_id
      and c.department_id = p_department_id
      and c.academic_level = level_code
      and c.status = 'active'
      and c.name = course_code || ' - ' || level_code || ' Level';

    if resolved_class_id is null then
      if current_setting('app.test_debug_timetable_class_insert', true) = 'on' then
        raise notice 'Timetable class insert context: current_user=%, actor=%, aal=%, admin=%, institution=%, course=%, department=%, level=%',
          current_user, auth.uid(), auth.jwt() ->> 'aal',
          private.is_institution_admin(p_institution_id), p_institution_id,
          resolved_course_id, p_department_id, level_code;
      end if;
      insert into public.classes (
        institution_id, course_id, academic_session_id, department_id,
        academic_level, name, lecturer_name, status, created_by
      ) values (
        p_institution_id, resolved_course_id, p_academic_session_id, p_department_id,
        level_code, course_code || ' - ' || level_code || ' Level', lecturer, 'active', actor_id
      )
      on conflict (institution_id, course_id, academic_session_id, name)
      do nothing
      returning id into resolved_class_id;

      if resolved_class_id is null then
        -- A concurrent insert may have won the unique-key race. Re-read it
        -- under the same institution/session advisory lock before failing.
        select c.id into resolved_class_id
        from public.classes c
        where c.institution_id = p_institution_id
          and c.course_id = resolved_course_id
          and c.academic_session_id = p_academic_session_id
          and c.department_id = p_department_id
          and c.academic_level = level_code
          and c.status = 'active'
          and c.name = course_code || ' - ' || level_code || ' Level';
      end if;
    end if;

    if resolved_class_id is null then
      raise exception 'The class could not be resolved for %', course_code using errcode = '23503';
    end if;

    insert into public.timetable_entries (
      timetable_id, class_id, institution_id, day_of_week, starts_at, ends_at,
      venue, lecturer_name
    ) values (
      new_timetable_id, resolved_class_id, p_institution_id, day_code, start_time, end_time,
      venue_name, lecturer
    );
  end loop;

  return new_timetable_id;
end;
$function$;

revoke all on function public.admin_create_timetable_draft(uuid, uuid, uuid, text, jsonb) from public, anon;
grant execute on function public.admin_create_timetable_draft(uuid, uuid, uuid, text, jsonb) to authenticated;

create or replace function public.admin_confirm_timetable_conflicts(
  p_timetable_id uuid,
  p_review_note text
)
returns void
language plpgsql
security invoker
set search_path = ''
as $function$
declare
  actor_id uuid := (select auth.uid());
  target_institution uuid;
begin
  select t.institution_id into target_institution
  from public.timetables t
  where t.id = p_timetable_id
    and t.status = 'draft';

  if actor_id is null
     or target_institution is null
     or (select auth.jwt() ->> 'aal') <> 'aal2'
     or not private.is_institution_admin(target_institution) then
    raise exception 'A verified AAL2 institution Admin draft is required' using errcode = '42501';
  end if;

  if p_review_note is null or length(btrim(p_review_note)) not between 10 and 500 then
    raise exception 'Department confirmation must include a 10–500 character review note' using errcode = '22023';
  end if;

  if not exists (
    select 1
    from public.timetable_entries a
    join public.timetable_entries b
      on b.timetable_id = a.timetable_id
     and b.id > a.id
     and b.day_of_week = a.day_of_week
     and a.starts_at < b.ends_at
     and b.starts_at < a.ends_at
    join public.classes ca on ca.id = a.class_id and ca.institution_id = a.institution_id
    join public.classes cb on cb.id = b.class_id and cb.institution_id = b.institution_id
    where a.timetable_id = p_timetable_id
      and ca.academic_level = cb.academic_level
  ) then
    raise exception 'This timetable has no same-level overlap requiring confirmation' using errcode = '22023';
  end if;

  update public.timetables
  set conflict_reviewed_at = now(),
      conflict_reviewed_by = actor_id,
      conflict_review_note = btrim(p_review_note)
  where id = p_timetable_id
    and institution_id = target_institution
    and status = 'draft';
end;
$function$;

revoke all on function public.admin_confirm_timetable_conflicts(uuid, text) from public, anon;
grant execute on function public.admin_confirm_timetable_conflicts(uuid, text) to authenticated;

-- Any later entry mutation invalidates the prior conflict review. The Admin
-- must re-confirm the exact final schedule before it can be published.
create or replace function private.reset_timetable_conflict_review()
returns trigger
language plpgsql
security definer
set search_path = ''
as $function$
declare
  target_timetable_id uuid;
begin
  target_timetable_id := case when tg_op = 'DELETE' then old.timetable_id else new.timetable_id end;
  if tg_op = 'UPDATE' and old.timetable_id is distinct from new.timetable_id then
    update public.timetables
    set conflict_reviewed_at = null,
        conflict_reviewed_by = null,
        conflict_review_note = null
    where id = old.timetable_id
      and status = 'draft'
      and conflict_reviewed_at is not null;
  end if;

  update public.timetables
  set conflict_reviewed_at = null,
      conflict_reviewed_by = null,
      conflict_review_note = null
  where id = target_timetable_id
    and status = 'draft'
    and conflict_reviewed_at is not null;

  if tg_op = 'DELETE' then
    return old;
  end if;
  return new;
end;
$function$;

revoke all on function private.reset_timetable_conflict_review() from public, anon, authenticated;
drop trigger if exists reset_timetable_conflict_review on public.timetable_entries;
create trigger reset_timetable_conflict_review
after insert or update or delete on public.timetable_entries
for each row execute function private.reset_timetable_conflict_review();

create or replace function public.admin_publish_timetable(p_timetable_id uuid)
returns void
language plpgsql
security invoker
set search_path = ''
as $function$
declare
  target_institution uuid;
  target_department uuid;
  target_session uuid;
  actor_id uuid := (select auth.uid());
begin
  select t.institution_id, t.department_id, t.academic_session_id
    into target_institution, target_department, target_session
  from public.timetables t
  where t.id = p_timetable_id;

  if target_institution is null
     or actor_id is null
     or not private.is_institution_admin(target_institution) then
    raise exception 'A verified institution Admin session is required' using errcode = '42501';
  end if;

  perform pg_advisory_xact_lock(hashtextextended(
    concat_ws(':', target_institution::text, target_session::text), 0
  ));

  if not exists (
    select 1 from public.timetables t
    join public.academic_sessions s
      on s.id = t.academic_session_id
     and s.institution_id = t.institution_id
    where t.id = p_timetable_id
      and t.status = 'draft'
      and t.department_id is not null
      and t.academic_session_id is not null
      and s.is_current = true
  ) then
    raise exception 'Only a draft for the current academic session can be published' using errcode = '22023';
  end if;

  if not exists (
    select 1 from public.departments d
    where d.id = target_department
      and d.institution_id = target_institution
      and d.status = 'active'
  ) then
    raise exception 'Only an active department timetable can be published' using errcode = '22023';
  end if;

  if not exists (
    select 1 from public.timetable_entries te
    where te.timetable_id = p_timetable_id
  ) then
    raise exception 'A timetable must contain entries before publication' using errcode = '22023';
  end if;

  -- Revalidate entry ownership at publication time. This protects the release
  -- boundary even if a privileged editor changes rows after draft creation.
  if exists (
    select 1
    from public.timetable_entries te
    left join public.classes c
      on c.id = te.class_id
     and c.institution_id = te.institution_id
    where te.timetable_id = p_timetable_id
      and (
        c.id is null
        or te.institution_id <> target_institution
        or c.department_id <> target_department
        or c.academic_session_id <> target_session
        or c.status <> 'active'
        or c.academic_level is null
      )
  ) then
    raise exception 'Timetable entries do not match the department, institution and session' using errcode = '22023';
  end if;

  -- Same-level clashes may represent different course groups in the official
  -- timetable. They require a recorded department confirmation before release.
  if exists (
    select 1
    from public.timetable_entries a
    join public.timetable_entries b
      on b.timetable_id = a.timetable_id
     and b.id > a.id
     and b.day_of_week = a.day_of_week
     and a.starts_at < b.ends_at
     and b.starts_at < a.ends_at
    join public.classes ca on ca.id = a.class_id and ca.institution_id = a.institution_id
    join public.classes cb on cb.id = b.class_id and cb.institution_id = b.institution_id
    where a.timetable_id = p_timetable_id
      and ca.academic_level = cb.academic_level
  ) and not exists (
    select 1 from public.timetables t
    where t.id = p_timetable_id
      and t.conflict_reviewed_at is not null
      and length(btrim(t.conflict_review_note)) between 10 and 500
  ) then
    raise exception 'Cohort timetable conflicts require department confirmation before publication' using errcode = '22023';
  end if;

  -- Draft rows are also rechecked for internal room double-bookings.
  if exists (
    select 1
    from public.timetable_entries a
    join public.timetable_entries b
      on b.timetable_id = a.timetable_id
     and b.id > a.id
     and b.day_of_week = a.day_of_week
     and lower(btrim(a.venue)) = lower(btrim(b.venue))
     and a.starts_at < b.ends_at
     and b.starts_at < a.ends_at
    where a.timetable_id = p_timetable_id
      and nullif(btrim(a.venue), '') is not null
      and nullif(btrim(b.venue), '') is not null
  ) then
    raise exception 'Timetable contains overlapping room bookings' using errcode = '22023';
  end if;

  -- Recheck room bookings at publication time. Two departments may have
  -- prepared drafts concurrently; only the first non-conflicting publication
  -- may claim a room/time slot in this institution and academic session.
  if exists (
    select 1
    from public.timetable_entries new_entry
    join public.timetable_entries existing_entry
      on existing_entry.institution_id = target_institution
     and existing_entry.day_of_week = new_entry.day_of_week
     and existing_entry.venue is not null
     and lower(btrim(existing_entry.venue)) = lower(btrim(new_entry.venue))
     and existing_entry.starts_at < new_entry.ends_at
     and new_entry.starts_at < existing_entry.ends_at
    join public.timetables existing_timetable
      on existing_timetable.id = existing_entry.timetable_id
     and existing_timetable.institution_id = target_institution
     and existing_timetable.academic_session_id = target_session
     and existing_timetable.department_id <> target_department
     and existing_timetable.status = 'published'
    where new_entry.timetable_id = p_timetable_id
      and nullif(btrim(new_entry.venue), '') is not null
  ) then
    raise exception 'Venue is already booked by another department in this academic session' using errcode = '22023';
  end if;

  -- Publishing a revised timetable atomically archives the previous published
  -- version for this same institution, department and academic session.
  update public.timetables
  set status = 'archived'
  where institution_id = target_institution
    and department_id = target_department
    and academic_session_id = target_session
    and status = 'published'
    and id <> p_timetable_id;

  update public.timetables
  set status = 'published',
      published_by = actor_id,
      published_at = now()
  where id = p_timetable_id
    and institution_id = target_institution
    and status = 'draft';

  if not found then
    raise exception 'Timetable could not be published' using errcode = '40001';
  end if;
end;
$function$;

revoke all on function public.admin_publish_timetable(uuid) from public, anon;
grant execute on function public.admin_publish_timetable(uuid) to authenticated;

comment on column public.institution_memberships.academic_level is
  'Student cohort level code (100, 200, 300, 400, 500 or 600); set by authorized institution administration.';

comment on column public.classes.academic_level is
  'Academic level that owns this class offering; used with department and session to scope student timetable visibility.';


-- Students may choose their department during onboarding. Academic level is
-- deliberately not self-selectable: an Admin assigns it when matric identity
-- is verified against an institution-approved source.
create or replace function private.student_select_department(p_department_id uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $function$
declare
  actor_id uuid := (select auth.uid());
  target public.institution_memberships%rowtype;
begin
  if actor_id is null then
    raise exception 'Authentication is required' using errcode = '42501';
  end if;

  if (
    select count(*) from public.institution_memberships im
    where im.user_id = actor_id
      and im.role = 'student'
      and im.status = 'active'
  ) <> 1 then
    raise exception 'Department selection is unavailable for this membership' using errcode = '42501';
  end if;

  select * into target
  from public.institution_memberships im
  where im.user_id = actor_id
    and im.role = 'student'
    and im.status = 'active'
  for update;

  if target.id is null or target.matric_verification_status = 'verified' then
    raise exception 'Department selection is unavailable for this membership' using errcode = '42501';
  end if;

  if not exists (
    select 1 from public.departments d
    where d.id = p_department_id
      and d.institution_id = target.institution_id
      and d.status = 'active'
  ) then
    raise exception 'Choose an active department in your institution' using errcode = '22023';
  end if;

  update public.institution_memberships
  set department_id = p_department_id,
      academic_level = null,
      updated_at = now()
  where id = target.id;

  insert into public.audit_logs (institution_id, actor_id, action, entity_type, entity_id, details)
  values (
    target.institution_id, actor_id, 'student.department_selected',
    'institution_membership', target.id::text,
    jsonb_build_object('department_id', p_department_id)
  );
end;
$function$;

revoke all on function private.student_select_department(uuid) from public, anon;
grant execute on function private.student_select_department(uuid) to authenticated;

create or replace function public.student_select_department(p_department_id uuid)
returns void
language sql
security invoker
set search_path = ''
as $function$
  select private.student_select_department(p_department_id);
$function$;

revoke all on function public.student_select_department(uuid) from public, anon;
grant execute on function public.student_select_department(uuid) to authenticated;

-- Matric verification and cohort assignment are atomic. The Admin confirms
-- the department and assigns the academic level; a student cannot promote
-- their own membership into a different cohort.
create or replace function private.admin_verify_student_and_assign_cohort(
  p_membership_id uuid,
  p_verified boolean,
  p_method text,
  p_evidence_reference text,
  p_department_id uuid,
  p_academic_level text
)
returns boolean
language plpgsql
security definer
set search_path = ''
as $function$
declare
  actor_id uuid := (select auth.uid());
  target public.institution_memberships%rowtype;
begin
  if actor_id is null or (select auth.jwt() ->> 'aal') <> 'aal2' then
    raise exception 'Administrator MFA is required' using errcode = '42501';
  end if;

  select * into target
  from public.institution_memberships im
  where im.id = p_membership_id
  for update;

  if target.id is null
    or target.role <> 'student'
    or target.status <> 'active'
    or target.user_id = actor_id
    or not private.is_institution_admin(target.institution_id) then
    raise exception 'Membership is unavailable for cohort assignment' using errcode = '42501';
  end if;

  if p_verified then
    if p_academic_level not in ('100','200','300','400','500','600')
      or p_department_id is null
      or not exists (
        select 1 from public.departments d
        where d.id = p_department_id
          and d.institution_id = target.institution_id
          and d.status = 'active'
      ) then
      raise exception 'A valid department and academic level are required for verification' using errcode = '22023';
    end if;
  end if;

  perform public.verify_student_matric_number(
    p_membership_id, p_verified, p_method, p_evidence_reference
  );

  if p_verified then
    update public.institution_memberships
    set department_id = p_department_id,
        academic_level = p_academic_level,
        updated_at = now()
    where id = p_membership_id;

    insert into public.audit_logs (institution_id, actor_id, action, entity_type, entity_id, details)
    values (
      target.institution_id, actor_id, 'student.cohort_assigned',
      'institution_membership', target.id::text,
      jsonb_build_object('department_id', p_department_id, 'academic_level', p_academic_level)
    );
  end if;

  return true;
end;
$function$;

revoke all on function private.admin_verify_student_and_assign_cohort(uuid, boolean, text, text, uuid, text) from public, anon;
grant execute on function private.admin_verify_student_and_assign_cohort(uuid, boolean, text, text, uuid, text) to authenticated;

create or replace function public.admin_verify_student_and_assign_cohort(
  p_membership_id uuid,
  p_verified boolean,
  p_method text,
  p_evidence_reference text,
  p_department_id uuid,
  p_academic_level text
)
returns boolean
language sql
security invoker
set search_path = ''
as $function$
  select private.admin_verify_student_and_assign_cohort(
    p_membership_id, p_verified, p_method, p_evidence_reference,
    p_department_id, p_academic_level
  );
$function$;

revoke all on function public.admin_verify_student_and_assign_cohort(uuid, boolean, text, text, uuid, text) from public, anon;
grant execute on function public.admin_verify_student_and_assign_cohort(uuid, boolean, text, text, uuid, text) to authenticated;
