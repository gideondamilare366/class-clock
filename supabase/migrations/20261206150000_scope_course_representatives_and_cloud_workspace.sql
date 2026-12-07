-- Scope Course Representative access to explicitly assigned classes.
-- Add private, authenticated cloud persistence for the existing student workspace.
-- This migration is committed for isolated CI/local testing only; do not apply to production
-- until the migration and pgTAP suite have passed review.

create table public.course_rep_assignments (
  id uuid primary key default gen_random_uuid(),
  institution_id uuid not null,
  class_id uuid not null,
  course_rep_user_id uuid not null,
  assigned_by uuid not null references auth.users(id) on delete restrict,
  assigned_at timestamptz not null default now(),
  revoked_at timestamptz,
  revoked_by uuid references auth.users(id) on delete restrict,
  constraint course_rep_assignments_class_scope_fk
    foreign key (class_id, institution_id)
    references public.classes(id, institution_id) on delete restrict,
  constraint course_rep_assignments_membership_fk
    foreign key (institution_id, course_rep_user_id)
    references public.institution_memberships(institution_id, user_id) on delete restrict
);

create unique index course_rep_assignments_active_unique
  on public.course_rep_assignments(institution_id, class_id, course_rep_user_id)
  where revoked_at is null;
create index course_rep_assignments_user_scope_idx
  on public.course_rep_assignments(course_rep_user_id, institution_id)
  where revoked_at is null;
create index course_rep_assignments_class_scope_idx
  on public.course_rep_assignments(class_id, institution_id)
  where revoked_at is null;

create table public.student_workspace_data (
  user_id uuid primary key references auth.users(id) on delete cascade,
  workspace_data jsonb not null default
    '{"courses":[],"sessions":[],"tasks":[],"attendance":[],"exams":[],"habits":[]}'::jsonb,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint student_workspace_data_object_check
    check (jsonb_typeof(workspace_data) = 'object'),
  constraint student_workspace_data_size_check
    check (pg_column_size(workspace_data) <= 262144)
);

create or replace function private.is_assigned_course_rep(
  target_institution uuid,
  target_class uuid
)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1
    from public.course_rep_assignments cra
    join public.institution_memberships im
      on im.institution_id = cra.institution_id
     and im.user_id = cra.course_rep_user_id
    where cra.institution_id = target_institution
      and cra.class_id = target_class
      and cra.course_rep_user_id = (select auth.uid())
      and cra.revoked_at is null
      and im.role = 'course_rep'
      and im.status = 'active'
  );
$$;

create or replace function private.is_enrolled_in_class(
  target_institution uuid,
  target_class uuid
)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1
    from public.enrollments e
    join public.institution_memberships im
      on im.institution_id = e.institution_id
     and im.user_id = e.student_id
    where e.institution_id = target_institution
      and e.class_id = target_class
      and e.student_id = (select auth.uid())
      and e.status = 'active'
      and im.role = 'student'
      and im.status = 'active'
  );
$$;

create or replace function private.can_use_student_workspace()
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1
    from public.institution_memberships im
    where im.user_id = (select auth.uid())
      and im.role in ('student', 'course_rep')
      and im.status = 'active'
  );
$$;

create or replace function private.can_view_timetable(
  target_timetable uuid,
  target_institution uuid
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
    where t.id = target_timetable
      and t.institution_id = target_institution
      and t.status = 'published'
      and (
        private.is_enrolled_in_class(te.institution_id, te.class_id)
        or private.is_assigned_course_rep(te.institution_id, te.class_id)
      )
  );
$function$;

revoke all on function private.is_assigned_course_rep(uuid, uuid) from public, anon;
revoke all on function private.is_enrolled_in_class(uuid, uuid) from public, anon;
revoke all on function private.can_use_student_workspace() from public, anon;
revoke all on function private.can_view_timetable(uuid, uuid) from public, anon;
grant execute on function private.is_assigned_course_rep(uuid, uuid) to authenticated;
grant execute on function private.is_enrolled_in_class(uuid, uuid) to authenticated;
grant execute on function private.can_use_student_workspace() to authenticated;
grant execute on function private.can_view_timetable(uuid, uuid) to authenticated;

alter table public.course_rep_assignments enable row level security;
alter table public.course_rep_assignments force row level security;
alter table public.student_workspace_data enable row level security;
alter table public.student_workspace_data force row level security;

grant select, insert, update on public.course_rep_assignments to authenticated;
grant select, insert, update, delete on public.student_workspace_data to authenticated;

create policy course_rep_assignments_read_scoped
on public.course_rep_assignments for select to authenticated
using (
  (course_rep_user_id = (select auth.uid())
    and revoked_at is null
    and exists (
      select 1 from public.institution_memberships im
      where im.institution_id = course_rep_assignments.institution_id
        and im.user_id = (select auth.uid())
        and im.role = 'course_rep'
        and im.status = 'active'
    ))
  or private.is_institution_admin(institution_id)
  or private.is_super_admin()
);

create policy course_rep_assignments_insert_admin
on public.course_rep_assignments for insert to authenticated
with check (
  (private.is_institution_admin(institution_id) or private.is_super_admin())
  and assigned_by = (select auth.uid())
  and exists (
    select 1 from public.institution_memberships im
    where im.institution_id = course_rep_assignments.institution_id
      and im.user_id = course_rep_assignments.course_rep_user_id
      and im.role = 'course_rep'
      and im.status = 'active'
  )
  and exists (
    select 1 from public.classes c
    where c.id = course_rep_assignments.class_id
      and c.institution_id = course_rep_assignments.institution_id
      and c.status = 'active'
  )
);

create policy course_rep_assignments_update_admin
on public.course_rep_assignments for update to authenticated
using (private.is_institution_admin(institution_id) or private.is_super_admin())
with check (
  private.is_institution_admin(institution_id) or private.is_super_admin()
);

-- Assignment history is retained. Authenticated clients can revoke, but never delete.
revoke delete on public.course_rep_assignments from authenticated;

create or replace function private.guard_course_rep_assignment_identity()
returns trigger
language plpgsql
security invoker
set search_path = ''
as $function$
begin
  if tg_op = 'DELETE' then
    raise exception 'Course Representative assignment history cannot be deleted'
      using errcode = '42501';
  end if;

  if new.id <> old.id
    or new.institution_id <> old.institution_id
    or new.class_id <> old.class_id
    or new.course_rep_user_id <> old.course_rep_user_id
    or new.assigned_by <> old.assigned_by
    or new.assigned_at <> old.assigned_at then
    raise exception 'Course Representative assignment identity is immutable'
      using errcode = '42501';
  end if;

  if old.revoked_at is not null or new.revoked_at is null then
    raise exception 'An assignment may only be revoked once'
      using errcode = '42501';
  end if;

  if (select auth.uid()) is null then
    raise exception 'A verified actor is required to revoke an assignment'
      using errcode = '42501';
  end if;

  new.revoked_at := now();
  new.revoked_by := (select auth.uid());
  return new;
end;
$function$;

revoke all on function private.guard_course_rep_assignment_identity() from public, anon, authenticated;
drop trigger if exists guard_course_rep_assignment_identity on public.course_rep_assignments;
create trigger guard_course_rep_assignment_identity
before update or delete on public.course_rep_assignments
for each row execute function private.guard_course_rep_assignment_identity();



-- Audit records are append-only. Authenticated clients may read scoped
-- history, but only trusted SECURITY DEFINER workflows may append events.
revoke insert, update, delete on public.audit_logs from anon, authenticated;

create policy student_workspace_data_select_own
on public.student_workspace_data for select to authenticated
using (user_id = (select auth.uid()) and private.can_use_student_workspace());

create policy student_workspace_data_insert_own
on public.student_workspace_data for insert to authenticated
with check (user_id = (select auth.uid()) and private.can_use_student_workspace());

create policy student_workspace_data_update_own
on public.student_workspace_data for update to authenticated
using (user_id = (select auth.uid()) and private.can_use_student_workspace())
with check (user_id = (select auth.uid()) and private.can_use_student_workspace());

create policy student_workspace_data_delete_own
on public.student_workspace_data for delete to authenticated
using (user_id = (select auth.uid()) and private.can_use_student_workspace());

drop policy if exists courses_read_member on public.courses;
create policy courses_read_scoped
on public.courses for select to authenticated
using (
  private.is_institution_admin(institution_id)
  or private.is_super_admin()
  or exists (
    select 1 from public.classes c
    where c.institution_id = courses.institution_id
      and c.course_id = courses.id
      and private.is_enrolled_in_class(c.institution_id, c.id)
  )
  or exists (
    select 1 from public.classes c
    where c.institution_id = courses.institution_id
      and c.course_id = courses.id
      and private.is_assigned_course_rep(c.institution_id, c.id)
  )
);

drop policy if exists classes_read_member on public.classes;
create policy classes_read_scoped
on public.classes for select to authenticated
using (
  private.is_institution_admin(institution_id)
  or private.is_super_admin()
  or private.is_enrolled_in_class(institution_id, id)
  or private.is_assigned_course_rep(institution_id, id)
);

drop policy if exists timetables_read_published_or_admin on public.timetables;
create policy timetables_read_scoped
on public.timetables for select to authenticated
using (
  private.is_institution_admin(institution_id)
  or private.is_super_admin()
  or private.can_view_timetable(id, institution_id)
);

drop policy if exists timetable_entries_read_published_or_admin on public.timetable_entries;
create policy timetable_entries_read_scoped
on public.timetable_entries for select to authenticated
using (
  private.is_institution_admin(institution_id)
  or private.is_super_admin()
  or (
    private.can_view_timetable(timetable_id, institution_id)
    and (
      private.is_enrolled_in_class(institution_id, class_id)
      or private.is_assigned_course_rep(institution_id, class_id)
    )
  )
);

drop policy if exists keynotes_read_published_or_admin on public.keynotes;
create policy keynotes_read_scoped
on public.keynotes for select to authenticated
using (
  private.is_institution_admin(institution_id)
  or private.is_super_admin()
  or (
    status = 'published'
    and (
      (class_id is null and private.is_institution_member(institution_id))
      or private.is_enrolled_in_class(institution_id, class_id)
      or private.is_assigned_course_rep(institution_id, class_id)
    )
  )
);

-- Prevent an Institution Admin from changing their own membership, changing
-- membership identity/scope, or deleting their own access. Super Admin retains
-- the controlled platform-level exception, while RLS still limits admin role grants.
create or replace function private.guard_membership_identity_and_self_change()
returns trigger
language plpgsql
security invoker
set search_path = ''
as $$
begin
  if tg_op = 'UPDATE' then
    if new.id <> old.id
      or new.institution_id <> old.institution_id
      or new.user_id <> old.user_id
      or new.created_at <> old.created_at then
      raise exception 'Membership identity and institution scope are immutable'
        using errcode = '42501';
    end if;

    if old.user_id = (select auth.uid())
      and not private.is_super_admin() then
      raise exception 'Administrators cannot change their own membership'
        using errcode = '42501';
    end if;
    return new;
  end if;

  if tg_op = 'DELETE' then
    if old.user_id = (select auth.uid())
      and not private.is_super_admin() then
      raise exception 'Administrators cannot delete their own membership'
        using errcode = '42501';
    end if;
    return old;
  end if;

  return new;
end;
$$;

revoke all on function private.guard_membership_identity_and_self_change() from public, anon, authenticated;
drop trigger if exists guard_membership_identity_and_self_change on public.institution_memberships;
create trigger guard_membership_identity_and_self_change
before update or delete on public.institution_memberships
for each row execute function private.guard_membership_identity_and_self_change();

drop trigger if exists set_updated_at on public.student_workspace_data;
create trigger set_updated_at
before update on public.student_workspace_data
for each row execute function public.set_updated_at();

comment on table public.course_rep_assignments is
  'Explicit class-level Course Representative assignments. Revocation timestamp and actor are recorded; history cannot be deleted.';
comment on table public.student_workspace_data is
  'Private per-user workspace snapshot. RLS restricts all operations to the authenticated owner with an active student/course_rep membership.';


-- Audit every authenticated Course Representative assignment and revocation.
-- Fixture/bootstrap writes with no authenticated actor are not application mutations.
create or replace function private.audit_course_rep_assignment()
returns trigger
language plpgsql
security definer
set search_path = ''
as $function$
declare
  actor uuid := (select auth.uid());
begin
  if actor is null then
    return new;
  end if;

  if tg_op = 'INSERT' then
    insert into public.audit_logs (
      institution_id, actor_id, action, entity_type, entity_id, details
    ) values (
      new.institution_id, actor, 'course_rep_assignment.created',
      'course_rep_assignment', new.id::text,
      jsonb_build_object('class_id', new.class_id, 'representative_user_id', new.course_rep_user_id)
    );
    return new;
  end if;

  if tg_op = 'UPDATE' and old.revoked_at is null and new.revoked_at is not null then
    insert into public.audit_logs (
      institution_id, actor_id, action, entity_type, entity_id, details
    ) values (
      new.institution_id, actor, 'course_rep_assignment.revoked',
      'course_rep_assignment', new.id::text,
      jsonb_build_object('class_id', new.class_id, 'representative_user_id', new.course_rep_user_id)
    );
  end if;

  return new;
end;
$function$;

revoke all on function private.audit_course_rep_assignment() from public, anon, authenticated;
drop trigger if exists audit_course_rep_assignment on public.course_rep_assignments;
create trigger audit_course_rep_assignment
after insert or update on public.course_rep_assignments
for each row execute function private.audit_course_rep_assignment();
