-- Class Clock Supabase hardening and realtime publication
alter table public.institutions force row level security;
alter table public.departments force row level security;
alter table public.profiles force row level security;
alter table public.platform_roles force row level security;
alter table public.institution_memberships force row level security;
alter table public.academic_sessions force row level security;
alter table public.courses force row level security;
alter table public.classes force row level security;
alter table public.enrollments force row level security;
alter table public.timetables force row level security;
alter table public.timetable_entries force row level security;
alter table public.keynotes force row level security;
alter table public.reminders force row level security;
alter table public.notifications force row level security;
alter table public.user_push_subscriptions force row level security;
alter table public.audit_logs force row level security;
alter table public.system_settings force row level security;

revoke all on function public.handle_new_user() from public, anon, authenticated;
revoke all on function public.set_updated_at() from public, anon, authenticated;

alter publication supabase_realtime add table
  public.timetables,
  public.timetable_entries,
  public.keynotes,
  public.notifications;

drop policy if exists enrollments_manage_admin on public.enrollments;
create policy enrollments_manage_admin on public.enrollments
for all to authenticated using (
  exists (
    select 1 from public.classes c
    where c.id = class_id and private.is_institution_admin(c.institution_id)
  )
  or private.is_super_admin()
) with check (
  exists (
    select 1 from public.classes c
    join public.institution_memberships im
      on im.institution_id = c.institution_id
     and im.user_id = student_id
     and im.role = 'student'
     and im.status = 'active'
    where c.id = class_id
      and private.is_institution_admin(c.institution_id)
  )
  or private.is_super_admin()
);
