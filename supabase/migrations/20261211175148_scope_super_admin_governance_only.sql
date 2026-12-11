-- Distinguish the Super Admin account identity from an AAL2-authorized
-- governance session. Operational access must be denied even if MFA is not
-- currently satisfied or a legacy institution membership exists.
create or replace function private.has_super_admin_role()
returns boolean
language sql
stable
security definer
set search_path = ''
as $function$
  select (select auth.uid()) is not null
    and exists (
      select 1
      from public.platform_roles pr
      where pr.user_id = (select auth.uid())
        and pr.role = 'super_admin'
        and pr.revoked_at is null
    );
$function$;

-- Restrict Super Admin to platform governance and explicit Admin-account management.
-- Institution Admin authority must come from an active membership in that institution.
-- Students and Course Representatives remain scoped to their own verified/assigned records.

create or replace function private.is_institution_admin(target_institution uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $function$
  select (select auth.uid()) is not null
    and (select auth.jwt() ->> 'aal') = 'aal2'
    and not private.has_super_admin_role()
    and exists (
      select 1
      from public.institution_memberships im
      where im.institution_id = target_institution
        and im.user_id = (select auth.uid())
        and im.role = 'admin'
        and im.status = 'active'
    );
$function$;

create or replace function private.is_institution_admin_text(target_institution text)
returns boolean
language sql
stable
security definer
set search_path = ''
as $function$
  select (select auth.uid()) is not null
    and (select auth.jwt() ->> 'aal') = 'aal2'
    and not private.has_super_admin_role()
    and exists (
      select 1
      from public.institution_memberships im
      where im.institution_id::text = target_institution
        and im.user_id = (select auth.uid())
        and im.role = 'admin'
        and im.status = 'active'
    );
$function$;

create or replace function private.is_institution_member(target_institution uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $function$
  select not private.has_super_admin_role()
    and exists (
    select 1
    from public.institution_memberships im
    where im.institution_id = target_institution
      and im.user_id = (select auth.uid())
      and im.status = 'active'
      and (
        im.role <> 'student'
        or im.matric_verification_status = 'verified'
      )
  );
$function$;

create or replace function private.is_institution_member_text(target_institution text)
returns boolean
language sql
stable
security definer
set search_path = ''
as $function$
  select not private.has_super_admin_role()
    and exists (
    select 1
    from public.institution_memberships im
    where im.institution_id::text = target_institution
      and im.user_id = (select auth.uid())
      and im.status = 'active'
      and (
        im.role <> 'student'
        or im.matric_verification_status = 'verified'
      )
  );
$function$;

create or replace function private.is_enrolled_in_class(
  target_institution uuid,
  target_class uuid
)
returns boolean
language sql
stable
security definer
set search_path = ''
as $function$
  select not private.has_super_admin_role()
    and exists (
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
      and im.matric_verification_status = 'verified'
  );
$function$;

create or replace function private.is_assigned_course_rep(
  target_institution uuid,
  target_class uuid
)
returns boolean
language sql
stable
security definer
set search_path = ''
as $function$
  select not private.has_super_admin_role()
    and exists (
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
$function$;

create or replace function private.can_use_student_workspace()
returns boolean
language sql
stable
security definer
set search_path = ''
as $function$
  select not private.has_super_admin_role()
    and exists (
    select 1
    from public.institution_memberships im
    where im.user_id = (select auth.uid())
      and im.role in ('student', 'course_rep')
      and im.status = 'active'
  );
$function$;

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
  select not private.has_super_admin_role()
    and exists (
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

create or replace function private.can_view_profile(target_user uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $function$
  select target_user = (select auth.uid())
    or (
      (select auth.jwt() ->> 'aal') = 'aal2'
      and not private.has_super_admin_role()
      and exists (
        select 1
        from public.institution_memberships mine
        join public.institution_memberships theirs
          on theirs.institution_id = mine.institution_id
        where mine.user_id = (select auth.uid())
          and mine.role = 'admin'
          and mine.status = 'active'
          and theirs.user_id = target_user
          and theirs.status = 'active'
      )
    )
    or (
      private.is_super_admin()
      and exists (
        select 1
        from public.institution_memberships target_membership
        where target_membership.user_id = target_user
          and target_membership.role = 'admin'
      )
    );
$function$;

create or replace function private.can_view_class_for_timetable(target_class_id uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $function$
  select (select auth.uid()) is not null
    and not private.has_super_admin_role()
    and exists (
    select 1
    from public.classes c
    where c.id = target_class_id
      and c.status = 'active'
      and (
        private.is_institution_admin(c.institution_id)
        or (
          private.is_assigned_course_rep(c.institution_id, c.id)
          and (
            c.department_id is null
            or exists (
              select 1 from public.departments d
              where d.id = c.department_id
                and d.institution_id = c.institution_id
                and d.status = 'active'
            )
          )
        )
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
              select 1 from public.departments d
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
              c.department_id is null
              or exists (
                select 1 from public.departments d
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
  select (select auth.uid()) is not null
    and not private.has_super_admin_role()
    and exists (
    select 1
    from public.timetables t
    join public.timetable_entries te
      on te.timetable_id = t.id
     and te.institution_id = t.institution_id
    where t.id = target_timetable_id
      and t.institution_id = target_institution_id
      and te.class_id = target_class_id
      and (
        private.is_institution_admin(target_institution_id)
        or (t.status = 'published' and private.can_view_class_for_timetable(target_class_id))
      )
  );
$function$;

-- Preserve membership history. Runtime users may suspend/revoke, never hard-delete.
create or replace function private.guard_membership_identity_and_self_change()
returns trigger
language plpgsql
security invoker
set search_path = ''
as $function$
begin
  if current_user in ('postgres', 'service_role') then
    if tg_op = 'DELETE' then
      return old;
    end if;
    return new;
  end if;

  if tg_op = 'DELETE' then
    raise exception 'Membership records must be suspended rather than deleted'
      using errcode = '42501';
  end if;

  if new.id is distinct from old.id
    or new.institution_id is distinct from old.institution_id
    or new.user_id is distinct from old.user_id
    or new.created_at is distinct from old.created_at then
    raise exception 'Membership identity and institution scope are immutable'
      using errcode = '42501';
  end if;

  if old.user_id = (select auth.uid()) then
    raise exception 'Administrators cannot change their own membership'
      using errcode = '42501';
  end if;

  return new;
end;
$function$;

revoke all on function private.has_super_admin_role() from public, anon;
grant execute on function private.has_super_admin_role() to authenticated, service_role;
revoke all on function private.is_institution_admin(uuid) from public, anon;
revoke all on function private.is_institution_admin_text(text) from public, anon;
revoke all on function private.can_view_profile(uuid) from public, anon;
revoke all on function private.can_view_class_for_timetable(uuid) from public, anon;
revoke all on function private.can_view_timetable_entry(uuid, uuid, uuid) from public, anon;
grant execute on function private.is_institution_admin(uuid) to authenticated, service_role;
grant execute on function private.is_institution_admin_text(text) to authenticated, service_role;
grant execute on function private.can_view_profile(uuid) to authenticated;
grant execute on function private.can_view_class_for_timetable(uuid) to authenticated;
grant execute on function private.can_view_timetable_entry(uuid, uuid, uuid) to authenticated;
revoke all on function private.guard_membership_identity_and_self_change() from public, anon, authenticated, service_role;

-- Super Admin can see their own platform role for MFA and all platform roles
-- only while using the governance role. These conditions live in one policy.
drop policy if exists platform_roles_read_super_admin on public.platform_roles;
drop policy if exists platform_roles_read_self_for_mfa on public.platform_roles;
create policy platform_roles_read_scoped
on public.platform_roles for select to authenticated
using (
  user_id = (select auth.uid())
  or private.is_super_admin()
);

-- Institution membership visibility is limited to self, institution Admins,
-- and Super Admins managing Admin accounts only.
drop policy if exists memberships_read_scoped on public.institution_memberships;
create policy memberships_read_scoped
on public.institution_memberships for select to authenticated
using (
  user_id = (select auth.uid())
  or private.is_institution_admin(institution_id)
  or (private.is_super_admin() and role = 'admin')
);

drop policy if exists memberships_insert_scoped on public.institution_memberships;
create policy memberships_insert_scoped
on public.institution_memberships for insert to authenticated
with check (
  (
    private.is_super_admin()
    and role = 'admin'
    and user_id <> (select auth.uid())
  )
  or (
    private.is_institution_admin(institution_id)
    and role in ('student', 'course_rep')
  )
);

drop policy if exists memberships_update_scoped on public.institution_memberships;
create policy memberships_update_scoped
on public.institution_memberships for update to authenticated
using (
  (
    private.is_super_admin()
    and role = 'admin'
    and user_id <> (select auth.uid())
  )
  or (
    private.is_institution_admin(institution_id)
    and role in ('student', 'course_rep')
  )
  or (
    private.is_institution_admin(institution_id)
    and role = 'admin'
    and user_id = (select auth.uid())
  )
)
with check (
  (
    private.is_super_admin()
    and role = 'admin'
    and user_id <> (select auth.uid())
  )
  or (
    private.is_institution_admin(institution_id)
    and role in ('student', 'course_rep')
  )
  or (
    private.is_institution_admin(institution_id)
    and role = 'admin'
    and user_id = (select auth.uid())
  )
);

drop policy if exists memberships_delete_scoped on public.institution_memberships;
revoke delete on public.institution_memberships from authenticated;

-- Course Representative assignments are operational institution data.
-- Super Admin does not inherit the ability to inspect or change them.
drop policy if exists course_rep_assignments_read_scoped on public.course_rep_assignments;
create policy course_rep_assignments_read_scoped
on public.course_rep_assignments for select to authenticated
using (
  (
    not private.has_super_admin_role()
    and course_rep_user_id = (select auth.uid())
    and revoked_at is null
    and exists (
      select 1
      from public.institution_memberships im
      where im.institution_id = course_rep_assignments.institution_id
        and im.user_id = (select auth.uid())
        and im.role = 'course_rep'
        and im.status = 'active'
    )
  )
  or private.is_institution_admin(institution_id)
);

drop policy if exists course_rep_assignments_insert_admin on public.course_rep_assignments;
create policy course_rep_assignments_insert_admin
on public.course_rep_assignments for insert to authenticated
with check (
  private.is_institution_admin(institution_id)
  and assigned_by = (select auth.uid())
  and exists (
    select 1
    from public.institution_memberships im
    where im.institution_id = course_rep_assignments.institution_id
      and im.user_id = course_rep_assignments.course_rep_user_id
      and im.role = 'course_rep'
      and im.status = 'active'
  )
  and exists (
    select 1
    from public.classes c
    where c.id = course_rep_assignments.class_id
      and c.institution_id = course_rep_assignments.institution_id
      and c.status = 'active'
  )
);

drop policy if exists course_rep_assignments_update_admin on public.course_rep_assignments;
create policy course_rep_assignments_update_admin
on public.course_rep_assignments for update to authenticated
using (private.is_institution_admin(institution_id))
with check (private.is_institution_admin(institution_id));

-- Class, course, timetable, and keynote visibility remains scoped to an
-- institution Admin, a verified Student cohort, or an explicitly assigned CR.
drop policy if exists classes_read_scoped_timetable on public.classes;
create policy classes_read_scoped_timetable
on public.classes for select to authenticated
using (
  private.is_institution_admin(institution_id)
  or private.can_view_class_for_timetable(id)
);

drop policy if exists classes_insert_admin on public.classes;
create policy classes_insert_admin
on public.classes for insert to authenticated
with check (
  private.is_institution_admin(institution_id)
  and created_by = (select auth.uid())
);

drop policy if exists courses_read_scoped_timetable on public.courses;
create policy courses_read_scoped_timetable
on public.courses for select to authenticated
using (
  private.is_institution_admin(institution_id)
  or exists (
    select 1
    from public.classes c
    where c.course_id = courses.id
      and private.can_view_class_for_timetable(c.id)
  )
);

drop policy if exists timetables_read_scoped_timetable on public.timetables;
create policy timetables_read_scoped_timetable
on public.timetables for select to authenticated
using (
  private.is_institution_admin(institution_id)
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

drop policy if exists timetable_entries_read_scoped_timetable on public.timetable_entries;
create policy timetable_entries_read_scoped_timetable
on public.timetable_entries for select to authenticated
using (
  private.can_view_timetable_entry(timetable_id, class_id, institution_id)
);

drop policy if exists keynotes_read_scoped on public.keynotes;
create policy keynotes_read_scoped
on public.keynotes for select to authenticated
using (
  private.is_institution_admin(institution_id)
  or (
    status = 'published'
    and (
      (class_id is null and private.is_institution_member(institution_id))
      or private.is_enrolled_in_class(institution_id, class_id)
      or private.is_assigned_course_rep(institution_id, class_id)
    )
  )
);

-- Student self-access to enrollment records is granted only after verified
-- matric status. Institution Admins and assigned Course Reps retain their
-- exact class-scoped operational access.
drop policy if exists enrollments_read_scoped on public.enrollments;
drop policy if exists enrollments_manage_admin on public.enrollments;
drop policy if exists enrollments_insert_admin on public.enrollments;
drop policy if exists enrollments_update_admin on public.enrollments;
drop policy if exists enrollments_delete_admin on public.enrollments;

create policy enrollments_read_scoped
on public.enrollments for select to authenticated
using (
  (
    student_id = (select auth.uid())
    and not private.has_super_admin_role()
    and exists (
      select 1
      from public.institution_memberships im
      where im.institution_id = enrollments.institution_id
        and im.user_id = (select auth.uid())
        and im.role = 'student'
        and im.status = 'active'
        and im.matric_verification_status = 'verified'
    )
  )
  or exists (
    select 1
    from public.classes c
    where c.id = enrollments.class_id
      and c.institution_id = enrollments.institution_id
      and private.is_institution_admin(c.institution_id)
  )
  or exists (
    select 1
    from public.classes c
    where c.id = enrollments.class_id
      and c.institution_id = enrollments.institution_id
      and private.is_assigned_course_rep(c.institution_id, c.id)
  )
);

create policy enrollments_insert_admin
on public.enrollments for insert to authenticated
with check (
  exists (
    select 1
    from public.classes c
    join public.institution_memberships im
      on im.institution_id = c.institution_id
     and im.user_id = enrollments.student_id
     and im.role = 'student'
     and im.status = 'active'
    where c.id = enrollments.class_id
      and c.institution_id = enrollments.institution_id
      and c.status = 'active'
      and private.is_institution_admin(c.institution_id)
  )
);

create policy enrollments_update_admin
on public.enrollments for update to authenticated
using (
  exists (
    select 1
    from public.classes c
    where c.id = enrollments.class_id
      and c.institution_id = enrollments.institution_id
      and c.status = 'active'
      and private.is_institution_admin(c.institution_id)
  )
)
with check (
  exists (
    select 1
    from public.classes c
    join public.institution_memberships im
      on im.institution_id = c.institution_id
     and im.user_id = enrollments.student_id
     and im.role = 'student'
     and im.status = 'active'
    where c.id = enrollments.class_id
      and c.institution_id = enrollments.institution_id
      and c.status = 'active'
      and private.is_institution_admin(c.institution_id)
  )
);

drop policy if exists enrollments_delete_admin on public.enrollments;
revoke delete on public.enrollments from authenticated;

comment on function private.is_institution_admin(uuid) is
  'AAL2 Institution Admin check. Super Admin platform role never implies institution operational access.';
comment on function private.can_view_profile(uuid) is
  'Profile visibility: self, active institution Admin peers, or Super Admins managing Admin accounts only.';
comment on policy memberships_read_scoped on public.institution_memberships is
  'Super Admins can read Admin memberships only; student and Course Representative memberships remain institution-scoped.';


-- Audit history can contain Student identifiers in entity_id/details. Institution
-- Admins retain full audit access for their own institution. Super Admin receives
-- a redacted governance view containing only Admin/System actions and no Student
-- identifiers or details payloads.
drop policy if exists audit_logs_read_admin_scope on public.audit_logs;
create policy audit_logs_read_admin_scope
on public.audit_logs for select to authenticated
using (
  institution_id is not null
  and private.is_institution_admin(institution_id)
);

-- Keep the exposed view invoker-secured. The private helper is the only
-- privileged boundary: it verifies the caller's AAL2 Super Admin session and
-- returns a deliberately redacted projection, never raw audit payloads.
create or replace function private.get_super_admin_audit_summary()
returns table (
  id bigint,
  institution_id uuid,
  institution_name text,
  action text,
  entity_type text,
  actor_role text,
  actor_name text,
  created_at timestamptz
)
language sql
stable
security definer
set search_path = ''
as $function$
  select
    a.id,
    a.institution_id,
    i.name as institution_name,
    a.action,
    a.entity_type,
    case
      when exists (
        select 1
        from public.platform_roles pr
        where pr.user_id = a.actor_id
          and pr.role = 'super_admin'
          and pr.revoked_at is null
      ) then 'super_admin'
      when exists (
        select 1
        from public.institution_memberships im
        where im.user_id = a.actor_id
          and im.institution_id = a.institution_id
          and im.role = 'admin'
      ) then 'institution_admin'
      else 'system'
    end as actor_role,
    case
      when a.actor_id is null then 'System'
      when exists (
        select 1
        from public.platform_roles pr
        where pr.user_id = a.actor_id
          and pr.role = 'super_admin'
          and pr.revoked_at is null
      ) then 'Platform Super Admin'
      when exists (
        select 1
        from public.institution_memberships im
        where im.user_id = a.actor_id
          and im.institution_id = a.institution_id
          and im.role = 'admin'
      ) then p.full_name
      else null
    end as actor_name,
    a.created_at
  from public.audit_logs a
  left join public.institutions i on i.id = a.institution_id
  left join public.profiles p on p.id = a.actor_id
  where private.is_super_admin()
    and (
      a.actor_id is null
      or exists (
        select 1
        from public.platform_roles pr
        where pr.user_id = a.actor_id
          and pr.role = 'super_admin'
          and pr.revoked_at is null
      )
      or exists (
        select 1
        from public.institution_memberships im
        where im.user_id = a.actor_id
          and im.institution_id = a.institution_id
          and im.role = 'admin'
      )
    );
$function$;

revoke all on function private.get_super_admin_audit_summary() from public, anon;
grant execute on function private.get_super_admin_audit_summary() to authenticated;

create or replace view public.super_admin_audit_summary
with (security_barrier = true, security_invoker = true)
as
select * from private.get_super_admin_audit_summary();

alter view public.super_admin_audit_summary owner to postgres;
revoke all on public.super_admin_audit_summary from public, anon, authenticated;
grant select on public.super_admin_audit_summary to authenticated;

comment on view public.super_admin_audit_summary is
  'AAL2 Super Admin governance audit view. Excludes Student/Course Rep actor events, entity IDs and details payloads.';
