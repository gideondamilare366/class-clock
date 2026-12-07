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
      )
  );
$function$;

revoke all on function private.can_view_class_for_timetable(uuid) from public, anon;
grant execute on function private.can_view_class_for_timetable(uuid) to authenticated;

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
  exists (
    select 1 from public.timetables t
    where t.id = timetable_entries.timetable_id
      and t.institution_id = timetable_entries.institution_id
      and (
        private.is_super_admin()
        or private.is_institution_admin(t.institution_id)
        or (t.status = 'published' and private.can_view_class_for_timetable(timetable_entries.class_id))
      )
  )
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
  actor_id uuid := (select auth.uid());
  timetable_id uuid;
  entry jsonb;
  course_id uuid;
  class_id uuid;
  course_code text;
  course_title text;
  level_code text;
  day_code smallint;
  start_time time;
  end_time time;
  venue_name text;
  lecturer text;
begin
  if actor_id is null or not private.is_institution_admin(p_institution_id) then
    raise exception 'A verified institution Admin session is required' using errcode = '42501';
  end if;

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
       or coalesce(value->>'course_code', '') !~ '^.{2,24}  if not exists (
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

  -- Reject overlaps for the same cohort and room before writing any records.
  if exists (
    select 1
    from jsonb_array_elements(p_entries) with ordinality a(value, ord)
    join jsonb_array_elements(p_entries) with ordinality b(value, ord)
      on a.ord < b.ord
    where (a.value->>'day_of_week')::smallint = (b.value->>'day_of_week')::smallint
      and (
        a.value->>'academic_level' = b.value->>'academic_level'
        or (
          nullif(btrim(a.value->>'venue'), '') is not null
          and lower(btrim(a.value->>'venue')) = lower(btrim(b.value->>'venue'))
        )
      )
      and (a.value->>'starts_at')::time < (b.value->>'ends_at')::time
      and (b.value->>'starts_at')::time < (a.value->>'ends_at')::time
  ) then
    raise exception 'Timetable contains an overlapping cohort or venue booking' using errcode = '22023';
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
  ) returning id into timetable_id;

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

    select c.id, c.department_id into course_id, class_id
    from public.courses c
    where c.institution_id = p_institution_id
      and c.code = course_code
    for update;

    if course_id is not null and class_id is distinct from p_department_id then
      raise exception 'Course code % already belongs to another department', course_code using errcode = '22023';
    end if;

    if course_id is null then
      insert into public.courses (institution_id, department_id, code, title)
      values (p_institution_id, p_department_id, course_code, course_title)
      returning id into course_id;
    else
      update public.courses
      set title = course_title
      where id = course_id and institution_id = p_institution_id;
    end if;

    insert into public.classes (
      institution_id, course_id, academic_session_id, department_id,
      academic_level, name, lecturer_name, status, created_by
    ) values (
      p_institution_id, course_id, p_academic_session_id, p_department_id,
      level_code, course_code || ' - ' || level_code || ' Level', lecturer, 'active', actor_id
    )
    on conflict (institution_id, course_id, academic_session_id, name)
    do update set
      academic_level = excluded.academic_level,
      department_id = excluded.department_id,
      lecturer_name = excluded.lecturer_name,
      status = 'active'
    returning id into class_id;

    insert into public.timetable_entries (
      timetable_id, class_id, institution_id, day_of_week, starts_at, ends_at,
      venue, lecturer_name
    ) values (
      timetable_id, class_id, p_institution_id, day_code, start_time, end_time,
      venue_name, lecturer
    );
  end loop;

  return timetable_id;
end;
$function$;

revoke all on function public.admin_create_timetable_draft(uuid, uuid, uuid, text, jsonb) from public, anon;
grant execute on function public.admin_create_timetable_draft(uuid, uuid, uuid, text, jsonb) to authenticated;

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
    select 1 from public.timetable_entries te
    where te.timetable_id = p_timetable_id
  ) then
    raise exception 'A timetable must contain entries before publication' using errcode = '22023';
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
create or replace function public.student_select_department(p_department_id uuid)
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

revoke all on function public.student_select_department(uuid) from public, anon;
grant execute on function public.student_select_department(uuid) to authenticated;

-- Matric verification and cohort assignment are atomic. The Admin confirms
-- the department and assigns the academic level; a student cannot promote
-- their own membership into a different cohort.
create or replace function public.admin_verify_student_and_assign_cohort(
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

revoke all on function public.admin_verify_student_and_assign_cohort(uuid, boolean, text, text, uuid, text) from public, anon;

       or coalesce(value->>'course_title', '') !~ '^.{2,160}  if not exists (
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

  -- Reject overlaps for the same cohort and room before writing any records.
  if exists (
    select 1
    from jsonb_array_elements(p_entries) with ordinality a(value, ord)
    join jsonb_array_elements(p_entries) with ordinality b(value, ord)
      on a.ord < b.ord
    where (a.value->>'day_of_week')::smallint = (b.value->>'day_of_week')::smallint
      and (
        a.value->>'academic_level' = b.value->>'academic_level'
        or (
          nullif(btrim(a.value->>'venue'), '') is not null
          and lower(btrim(a.value->>'venue')) = lower(btrim(b.value->>'venue'))
        )
      )
      and (a.value->>'starts_at')::time < (b.value->>'ends_at')::time
      and (b.value->>'starts_at')::time < (a.value->>'ends_at')::time
  ) then
    raise exception 'Timetable contains an overlapping cohort or venue booking' using errcode = '22023';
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
  ) returning id into timetable_id;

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

    select c.id, c.department_id into course_id, class_id
    from public.courses c
    where c.institution_id = p_institution_id
      and c.code = course_code
    for update;

    if course_id is not null and class_id is distinct from p_department_id then
      raise exception 'Course code % already belongs to another department', course_code using errcode = '22023';
    end if;

    if course_id is null then
      insert into public.courses (institution_id, department_id, code, title)
      values (p_institution_id, p_department_id, course_code, course_title)
      returning id into course_id;
    else
      update public.courses
      set title = course_title
      where id = course_id and institution_id = p_institution_id;
    end if;

    insert into public.classes (
      institution_id, course_id, academic_session_id, department_id,
      academic_level, name, lecturer_name, status, created_by
    ) values (
      p_institution_id, course_id, p_academic_session_id, p_department_id,
      level_code, course_code || ' - ' || level_code || ' Level', lecturer, 'active', actor_id
    )
    on conflict (institution_id, course_id, academic_session_id, name)
    do update set
      academic_level = excluded.academic_level,
      department_id = excluded.department_id,
      lecturer_name = excluded.lecturer_name,
      status = 'active'
    returning id into class_id;

    insert into public.timetable_entries (
      timetable_id, class_id, institution_id, day_of_week, starts_at, ends_at,
      venue, lecturer_name
    ) values (
      timetable_id, class_id, p_institution_id, day_code, start_time, end_time,
      venue_name, lecturer
    );
  end loop;

  return timetable_id;
end;
$function$;

revoke all on function public.admin_create_timetable_draft(uuid, uuid, uuid, text, jsonb) from public, anon;
grant execute on function public.admin_create_timetable_draft(uuid, uuid, uuid, text, jsonb) to authenticated;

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
    select 1 from public.timetable_entries te
    where te.timetable_id = p_timetable_id
  ) then
    raise exception 'A timetable must contain entries before publication' using errcode = '22023';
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
create or replace function public.student_select_department(p_department_id uuid)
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

revoke all on function public.student_select_department(uuid) from public, anon;
grant execute on function public.student_select_department(uuid) to authenticated;

-- Matric verification and cohort assignment are atomic. The Admin confirms
-- the department and assigns the academic level; a student cannot promote
-- their own membership into a different cohort.
create or replace function public.admin_verify_student_and_assign_cohort(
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

revoke all on function public.admin_verify_student_and_assign_cohort(uuid, boolean, text, text, uuid, text) from public, anon;

       or coalesce(value->>'academic_level', '') not in ('100','200','300','400','500','600')
       or coalesce(value->>'day_of_week', '') !~ '^[0-6]  if not exists (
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

  -- Reject overlaps for the same cohort and room before writing any records.
  if exists (
    select 1
    from jsonb_array_elements(p_entries) with ordinality a(value, ord)
    join jsonb_array_elements(p_entries) with ordinality b(value, ord)
      on a.ord < b.ord
    where (a.value->>'day_of_week')::smallint = (b.value->>'day_of_week')::smallint
      and (
        a.value->>'academic_level' = b.value->>'academic_level'
        or (
          nullif(btrim(a.value->>'venue'), '') is not null
          and lower(btrim(a.value->>'venue')) = lower(btrim(b.value->>'venue'))
        )
      )
      and (a.value->>'starts_at')::time < (b.value->>'ends_at')::time
      and (b.value->>'starts_at')::time < (a.value->>'ends_at')::time
  ) then
    raise exception 'Timetable contains an overlapping cohort or venue booking' using errcode = '22023';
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
  ) returning id into timetable_id;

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

    select c.id, c.department_id into course_id, class_id
    from public.courses c
    where c.institution_id = p_institution_id
      and c.code = course_code
    for update;

    if course_id is not null and class_id is distinct from p_department_id then
      raise exception 'Course code % already belongs to another department', course_code using errcode = '22023';
    end if;

    if course_id is null then
      insert into public.courses (institution_id, department_id, code, title)
      values (p_institution_id, p_department_id, course_code, course_title)
      returning id into course_id;
    else
      update public.courses
      set title = course_title
      where id = course_id and institution_id = p_institution_id;
    end if;

    insert into public.classes (
      institution_id, course_id, academic_session_id, department_id,
      academic_level, name, lecturer_name, status, created_by
    ) values (
      p_institution_id, course_id, p_academic_session_id, p_department_id,
      level_code, course_code || ' - ' || level_code || ' Level', lecturer, 'active', actor_id
    )
    on conflict (institution_id, course_id, academic_session_id, name)
    do update set
      academic_level = excluded.academic_level,
      department_id = excluded.department_id,
      lecturer_name = excluded.lecturer_name,
      status = 'active'
    returning id into class_id;

    insert into public.timetable_entries (
      timetable_id, class_id, institution_id, day_of_week, starts_at, ends_at,
      venue, lecturer_name
    ) values (
      timetable_id, class_id, p_institution_id, day_code, start_time, end_time,
      venue_name, lecturer
    );
  end loop;

  return timetable_id;
end;
$function$;

revoke all on function public.admin_create_timetable_draft(uuid, uuid, uuid, text, jsonb) from public, anon;
grant execute on function public.admin_create_timetable_draft(uuid, uuid, uuid, text, jsonb) to authenticated;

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
    select 1 from public.timetable_entries te
    where te.timetable_id = p_timetable_id
  ) then
    raise exception 'A timetable must contain entries before publication' using errcode = '22023';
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
create or replace function public.student_select_department(p_department_id uuid)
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

revoke all on function public.student_select_department(uuid) from public, anon;
grant execute on function public.student_select_department(uuid) to authenticated;

-- Matric verification and cohort assignment are atomic. The Admin confirms
-- the department and assigns the academic level; a student cannot promote
-- their own membership into a different cohort.
create or replace function public.admin_verify_student_and_assign_cohort(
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

revoke all on function public.admin_verify_student_and_assign_cohort(uuid, boolean, text, text, uuid, text) from public, anon;

       or coalesce(value->>'starts_at', '') !~ '^([01][0-9]|2[0-3]):[0-5][0-9]  if not exists (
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

  -- Reject overlaps for the same cohort and room before writing any records.
  if exists (
    select 1
    from jsonb_array_elements(p_entries) with ordinality a(value, ord)
    join jsonb_array_elements(p_entries) with ordinality b(value, ord)
      on a.ord < b.ord
    where (a.value->>'day_of_week')::smallint = (b.value->>'day_of_week')::smallint
      and (
        a.value->>'academic_level' = b.value->>'academic_level'
        or (
          nullif(btrim(a.value->>'venue'), '') is not null
          and lower(btrim(a.value->>'venue')) = lower(btrim(b.value->>'venue'))
        )
      )
      and (a.value->>'starts_at')::time < (b.value->>'ends_at')::time
      and (b.value->>'starts_at')::time < (a.value->>'ends_at')::time
  ) then
    raise exception 'Timetable contains an overlapping cohort or venue booking' using errcode = '22023';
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
  ) returning id into timetable_id;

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

    select c.id, c.department_id into course_id, class_id
    from public.courses c
    where c.institution_id = p_institution_id
      and c.code = course_code
    for update;

    if course_id is not null and class_id is distinct from p_department_id then
      raise exception 'Course code % already belongs to another department', course_code using errcode = '22023';
    end if;

    if course_id is null then
      insert into public.courses (institution_id, department_id, code, title)
      values (p_institution_id, p_department_id, course_code, course_title)
      returning id into course_id;
    else
      update public.courses
      set title = course_title
      where id = course_id and institution_id = p_institution_id;
    end if;

    insert into public.classes (
      institution_id, course_id, academic_session_id, department_id,
      academic_level, name, lecturer_name, status, created_by
    ) values (
      p_institution_id, course_id, p_academic_session_id, p_department_id,
      level_code, course_code || ' - ' || level_code || ' Level', lecturer, 'active', actor_id
    )
    on conflict (institution_id, course_id, academic_session_id, name)
    do update set
      academic_level = excluded.academic_level,
      department_id = excluded.department_id,
      lecturer_name = excluded.lecturer_name,
      status = 'active'
    returning id into class_id;

    insert into public.timetable_entries (
      timetable_id, class_id, institution_id, day_of_week, starts_at, ends_at,
      venue, lecturer_name
    ) values (
      timetable_id, class_id, p_institution_id, day_code, start_time, end_time,
      venue_name, lecturer
    );
  end loop;

  return timetable_id;
end;
$function$;

revoke all on function public.admin_create_timetable_draft(uuid, uuid, uuid, text, jsonb) from public, anon;
grant execute on function public.admin_create_timetable_draft(uuid, uuid, uuid, text, jsonb) to authenticated;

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
    select 1 from public.timetable_entries te
    where te.timetable_id = p_timetable_id
  ) then
    raise exception 'A timetable must contain entries before publication' using errcode = '22023';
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
create or replace function public.student_select_department(p_department_id uuid)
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

revoke all on function public.student_select_department(uuid) from public, anon;
grant execute on function public.student_select_department(uuid) to authenticated;

-- Matric verification and cohort assignment are atomic. The Admin confirms
-- the department and assigns the academic level; a student cannot promote
-- their own membership into a different cohort.
create or replace function public.admin_verify_student_and_assign_cohort(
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

revoke all on function public.admin_verify_student_and_assign_cohort(uuid, boolean, text, text, uuid, text) from public, anon;

       or coalesce(value->>'ends_at', '') !~ '^([01][0-9]|2[0-3]):[0-5][0-9]  if not exists (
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

  -- Reject overlaps for the same cohort and room before writing any records.
  if exists (
    select 1
    from jsonb_array_elements(p_entries) with ordinality a(value, ord)
    join jsonb_array_elements(p_entries) with ordinality b(value, ord)
      on a.ord < b.ord
    where (a.value->>'day_of_week')::smallint = (b.value->>'day_of_week')::smallint
      and (
        a.value->>'academic_level' = b.value->>'academic_level'
        or (
          nullif(btrim(a.value->>'venue'), '') is not null
          and lower(btrim(a.value->>'venue')) = lower(btrim(b.value->>'venue'))
        )
      )
      and (a.value->>'starts_at')::time < (b.value->>'ends_at')::time
      and (b.value->>'starts_at')::time < (a.value->>'ends_at')::time
  ) then
    raise exception 'Timetable contains an overlapping cohort or venue booking' using errcode = '22023';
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
  ) returning id into timetable_id;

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

    select c.id, c.department_id into course_id, class_id
    from public.courses c
    where c.institution_id = p_institution_id
      and c.code = course_code
    for update;

    if course_id is not null and class_id is distinct from p_department_id then
      raise exception 'Course code % already belongs to another department', course_code using errcode = '22023';
    end if;

    if course_id is null then
      insert into public.courses (institution_id, department_id, code, title)
      values (p_institution_id, p_department_id, course_code, course_title)
      returning id into course_id;
    else
      update public.courses
      set title = course_title
      where id = course_id and institution_id = p_institution_id;
    end if;

    insert into public.classes (
      institution_id, course_id, academic_session_id, department_id,
      academic_level, name, lecturer_name, status, created_by
    ) values (
      p_institution_id, course_id, p_academic_session_id, p_department_id,
      level_code, course_code || ' - ' || level_code || ' Level', lecturer, 'active', actor_id
    )
    on conflict (institution_id, course_id, academic_session_id, name)
    do update set
      academic_level = excluded.academic_level,
      department_id = excluded.department_id,
      lecturer_name = excluded.lecturer_name,
      status = 'active'
    returning id into class_id;

    insert into public.timetable_entries (
      timetable_id, class_id, institution_id, day_of_week, starts_at, ends_at,
      venue, lecturer_name
    ) values (
      timetable_id, class_id, p_institution_id, day_code, start_time, end_time,
      venue_name, lecturer
    );
  end loop;

  return timetable_id;
end;
$function$;

revoke all on function public.admin_create_timetable_draft(uuid, uuid, uuid, text, jsonb) from public, anon;
grant execute on function public.admin_create_timetable_draft(uuid, uuid, uuid, text, jsonb) to authenticated;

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
    select 1 from public.timetable_entries te
    where te.timetable_id = p_timetable_id
  ) then
    raise exception 'A timetable must contain entries before publication' using errcode = '22023';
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
create or replace function public.student_select_department(p_department_id uuid)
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

revoke all on function public.student_select_department(uuid) from public, anon;
grant execute on function public.student_select_department(uuid) to authenticated;

-- Matric verification and cohort assignment are atomic. The Admin confirms
-- the department and assigns the academic level; a student cannot promote
-- their own membership into a different cohort.
create or replace function public.admin_verify_student_and_assign_cohort(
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

revoke all on function public.admin_verify_student_and_assign_cohort(uuid, boolean, text, text, uuid, text) from public, anon;

       or coalesce(value->>'venue', '') !~ '^.{0,120}  if not exists (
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

  -- Reject overlaps for the same cohort and room before writing any records.
  if exists (
    select 1
    from jsonb_array_elements(p_entries) with ordinality a(value, ord)
    join jsonb_array_elements(p_entries) with ordinality b(value, ord)
      on a.ord < b.ord
    where (a.value->>'day_of_week')::smallint = (b.value->>'day_of_week')::smallint
      and (
        a.value->>'academic_level' = b.value->>'academic_level'
        or (
          nullif(btrim(a.value->>'venue'), '') is not null
          and lower(btrim(a.value->>'venue')) = lower(btrim(b.value->>'venue'))
        )
      )
      and (a.value->>'starts_at')::time < (b.value->>'ends_at')::time
      and (b.value->>'starts_at')::time < (a.value->>'ends_at')::time
  ) then
    raise exception 'Timetable contains an overlapping cohort or venue booking' using errcode = '22023';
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
  ) returning id into timetable_id;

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

    select c.id, c.department_id into course_id, class_id
    from public.courses c
    where c.institution_id = p_institution_id
      and c.code = course_code
    for update;

    if course_id is not null and class_id is distinct from p_department_id then
      raise exception 'Course code % already belongs to another department', course_code using errcode = '22023';
    end if;

    if course_id is null then
      insert into public.courses (institution_id, department_id, code, title)
      values (p_institution_id, p_department_id, course_code, course_title)
      returning id into course_id;
    else
      update public.courses
      set title = course_title
      where id = course_id and institution_id = p_institution_id;
    end if;

    insert into public.classes (
      institution_id, course_id, academic_session_id, department_id,
      academic_level, name, lecturer_name, status, created_by
    ) values (
      p_institution_id, course_id, p_academic_session_id, p_department_id,
      level_code, course_code || ' - ' || level_code || ' Level', lecturer, 'active', actor_id
    )
    on conflict (institution_id, course_id, academic_session_id, name)
    do update set
      academic_level = excluded.academic_level,
      department_id = excluded.department_id,
      lecturer_name = excluded.lecturer_name,
      status = 'active'
    returning id into class_id;

    insert into public.timetable_entries (
      timetable_id, class_id, institution_id, day_of_week, starts_at, ends_at,
      venue, lecturer_name
    ) values (
      timetable_id, class_id, p_institution_id, day_code, start_time, end_time,
      venue_name, lecturer
    );
  end loop;

  return timetable_id;
end;
$function$;

revoke all on function public.admin_create_timetable_draft(uuid, uuid, uuid, text, jsonb) from public, anon;
grant execute on function public.admin_create_timetable_draft(uuid, uuid, uuid, text, jsonb) to authenticated;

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
    select 1 from public.timetable_entries te
    where te.timetable_id = p_timetable_id
  ) then
    raise exception 'A timetable must contain entries before publication' using errcode = '22023';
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
create or replace function public.student_select_department(p_department_id uuid)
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

revoke all on function public.student_select_department(uuid) from public, anon;
grant execute on function public.student_select_department(uuid) to authenticated;

-- Matric verification and cohort assignment are atomic. The Admin confirms
-- the department and assigns the academic level; a student cannot promote
-- their own membership into a different cohort.
create or replace function public.admin_verify_student_and_assign_cohort(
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

revoke all on function public.admin_verify_student_and_assign_cohort(uuid, boolean, text, text, uuid, text) from public, anon;

       or coalesce(value->>'lecturer_name', '') !~ '^.{0,120}  if not exists (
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

  -- Reject overlaps for the same cohort and room before writing any records.
  if exists (
    select 1
    from jsonb_array_elements(p_entries) with ordinality a(value, ord)
    join jsonb_array_elements(p_entries) with ordinality b(value, ord)
      on a.ord < b.ord
    where (a.value->>'day_of_week')::smallint = (b.value->>'day_of_week')::smallint
      and (
        a.value->>'academic_level' = b.value->>'academic_level'
        or (
          nullif(btrim(a.value->>'venue'), '') is not null
          and lower(btrim(a.value->>'venue')) = lower(btrim(b.value->>'venue'))
        )
      )
      and (a.value->>'starts_at')::time < (b.value->>'ends_at')::time
      and (b.value->>'starts_at')::time < (a.value->>'ends_at')::time
  ) then
    raise exception 'Timetable contains an overlapping cohort or venue booking' using errcode = '22023';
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
  ) returning id into timetable_id;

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

    select c.id, c.department_id into course_id, class_id
    from public.courses c
    where c.institution_id = p_institution_id
      and c.code = course_code
    for update;

    if course_id is not null and class_id is distinct from p_department_id then
      raise exception 'Course code % already belongs to another department', course_code using errcode = '22023';
    end if;

    if course_id is null then
      insert into public.courses (institution_id, department_id, code, title)
      values (p_institution_id, p_department_id, course_code, course_title)
      returning id into course_id;
    else
      update public.courses
      set title = course_title
      where id = course_id and institution_id = p_institution_id;
    end if;

    insert into public.classes (
      institution_id, course_id, academic_session_id, department_id,
      academic_level, name, lecturer_name, status, created_by
    ) values (
      p_institution_id, course_id, p_academic_session_id, p_department_id,
      level_code, course_code || ' - ' || level_code || ' Level', lecturer, 'active', actor_id
    )
    on conflict (institution_id, course_id, academic_session_id, name)
    do update set
      academic_level = excluded.academic_level,
      department_id = excluded.department_id,
      lecturer_name = excluded.lecturer_name,
      status = 'active'
    returning id into class_id;

    insert into public.timetable_entries (
      timetable_id, class_id, institution_id, day_of_week, starts_at, ends_at,
      venue, lecturer_name
    ) values (
      timetable_id, class_id, p_institution_id, day_code, start_time, end_time,
      venue_name, lecturer
    );
  end loop;

  return timetable_id;
end;
$function$;

revoke all on function public.admin_create_timetable_draft(uuid, uuid, uuid, text, jsonb) from public, anon;
grant execute on function public.admin_create_timetable_draft(uuid, uuid, uuid, text, jsonb) to authenticated;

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
    select 1 from public.timetable_entries te
    where te.timetable_id = p_timetable_id
  ) then
    raise exception 'A timetable must contain entries before publication' using errcode = '22023';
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
create or replace function public.student_select_department(p_department_id uuid)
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

revoke all on function public.student_select_department(uuid) from public, anon;
grant execute on function public.student_select_department(uuid) to authenticated;

-- Matric verification and cohort assignment are atomic. The Admin confirms
-- the department and assigns the academic level; a student cannot promote
-- their own membership into a different cohort.
create or replace function public.admin_verify_student_and_assign_cohort(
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

revoke all on function public.admin_verify_student_and_assign_cohort(uuid, boolean, text, text, uuid, text) from public, anon;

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

  -- Reject overlaps for the same cohort and room before writing any records.
  if exists (
    select 1
    from jsonb_array_elements(p_entries) with ordinality a(value, ord)
    join jsonb_array_elements(p_entries) with ordinality b(value, ord)
      on a.ord < b.ord
    where (a.value->>'day_of_week')::smallint = (b.value->>'day_of_week')::smallint
      and (
        a.value->>'academic_level' = b.value->>'academic_level'
        or (
          nullif(btrim(a.value->>'venue'), '') is not null
          and lower(btrim(a.value->>'venue')) = lower(btrim(b.value->>'venue'))
        )
      )
      and (a.value->>'starts_at')::time < (b.value->>'ends_at')::time
      and (b.value->>'starts_at')::time < (a.value->>'ends_at')::time
  ) then
    raise exception 'Timetable contains an overlapping cohort or venue booking' using errcode = '22023';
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
  ) returning id into timetable_id;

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

    select c.id, c.department_id into course_id, class_id
    from public.courses c
    where c.institution_id = p_institution_id
      and c.code = course_code
    for update;

    if course_id is not null and class_id is distinct from p_department_id then
      raise exception 'Course code % already belongs to another department', course_code using errcode = '22023';
    end if;

    if course_id is null then
      insert into public.courses (institution_id, department_id, code, title)
      values (p_institution_id, p_department_id, course_code, course_title)
      returning id into course_id;
    else
      update public.courses
      set title = course_title
      where id = course_id and institution_id = p_institution_id;
    end if;

    insert into public.classes (
      institution_id, course_id, academic_session_id, department_id,
      academic_level, name, lecturer_name, status, created_by
    ) values (
      p_institution_id, course_id, p_academic_session_id, p_department_id,
      level_code, course_code || ' - ' || level_code || ' Level', lecturer, 'active', actor_id
    )
    on conflict (institution_id, course_id, academic_session_id, name)
    do update set
      academic_level = excluded.academic_level,
      department_id = excluded.department_id,
      lecturer_name = excluded.lecturer_name,
      status = 'active'
    returning id into class_id;

    insert into public.timetable_entries (
      timetable_id, class_id, institution_id, day_of_week, starts_at, ends_at,
      venue, lecturer_name
    ) values (
      timetable_id, class_id, p_institution_id, day_code, start_time, end_time,
      venue_name, lecturer
    );
  end loop;

  return timetable_id;
end;
$function$;

revoke all on function public.admin_create_timetable_draft(uuid, uuid, uuid, text, jsonb) from public, anon;
grant execute on function public.admin_create_timetable_draft(uuid, uuid, uuid, text, jsonb) to authenticated;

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
    select 1 from public.timetable_entries te
    where te.timetable_id = p_timetable_id
  ) then
    raise exception 'A timetable must contain entries before publication' using errcode = '22023';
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
create or replace function public.student_select_department(p_department_id uuid)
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

revoke all on function public.student_select_department(uuid) from public, anon;
grant execute on function public.student_select_department(uuid) to authenticated;

-- Matric verification and cohort assignment are atomic. The Admin confirms
-- the department and assigns the academic level; a student cannot promote
-- their own membership into a different cohort.
create or replace function public.admin_verify_student_and_assign_cohort(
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

revoke all on function public.admin_verify_student_and_assign_cohort(uuid, boolean, text, text, uuid, text) from public, anon;
