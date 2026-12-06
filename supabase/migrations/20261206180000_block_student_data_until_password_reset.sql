-- A pending Admin-assisted password reset blocks Student data access until
-- the student has authenticated and set a new password. Course Representatives
-- and Admin/Super Admin sessions are unaffected.

create or replace function private.is_institution_member(target_institution uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $function$
  select exists (
    select 1
    from public.institution_memberships im
    where im.institution_id = target_institution
      and im.user_id = (select auth.uid())
      and im.status = 'active'
      and (
        im.role <> 'student'
        or not exists (
          select 1
          from public.student_roster sr
          where sr.auth_user_id = im.user_id
            and sr.password_reset_required = true
        )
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
  select exists (
    select 1
    from public.institution_memberships im
    where im.institution_id::text = target_institution
      and im.user_id = (select auth.uid())
      and im.status = 'active'
      and (
        im.role <> 'student'
        or not exists (
          select 1
          from public.student_roster sr
          where sr.auth_user_id = im.user_id
            and sr.password_reset_required = true
        )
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
      and not exists (
        select 1 from public.student_roster sr
        where sr.auth_user_id = im.user_id
          and sr.password_reset_required = true
      )
  );
$function$;

create or replace function private.can_use_student_workspace()
returns boolean
language sql
stable
security definer
set search_path = ''
as $function$
  select exists (
    select 1
    from public.institution_memberships im
    where im.user_id = (select auth.uid())
      and im.role in ('student', 'course_rep')
      and im.status = 'active'
      and (
        im.role <> 'student'
        or not exists (
          select 1 from public.student_roster sr
          where sr.auth_user_id = im.user_id
            and sr.password_reset_required = true
        )
      )
  );
$function$;

revoke all on function private.is_institution_member(uuid) from public, anon;
revoke all on function private.is_institution_member_text(text) from public, anon;
revoke all on function private.is_enrolled_in_class(uuid, uuid) from public, anon;
revoke all on function private.can_use_student_workspace() from public, anon;
grant execute on function private.is_institution_member(uuid) to authenticated;
grant execute on function private.is_institution_member_text(text) to authenticated;
grant execute on function private.is_enrolled_in_class(uuid, uuid) to authenticated;
grant execute on function private.can_use_student_workspace() to authenticated;
