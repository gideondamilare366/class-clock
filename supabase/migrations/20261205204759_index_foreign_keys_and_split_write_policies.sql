-- Index all foreign-key paths flagged by Supabase performance advisors.
create index if not exists audit_logs_actor_idx on public.audit_logs(actor_id);
create index if not exists classes_session_scope_idx on public.classes(academic_session_id, institution_id);
create index if not exists classes_course_scope_idx on public.classes(course_id, institution_id);
create index if not exists classes_created_by_idx on public.classes(created_by);
create index if not exists classes_department_scope_idx on public.classes(department_id, institution_id);
create index if not exists courses_department_scope_idx on public.courses(department_id, institution_id);
create index if not exists enrollments_class_scope_idx on public.enrollments(class_id, institution_id);
create index if not exists enrollments_institution_student_idx on public.enrollments(institution_id, student_id);
create index if not exists memberships_department_scope_idx on public.institution_memberships(department_id, institution_id);
create index if not exists keynotes_author_idx on public.keynotes(author_id);
create index if not exists keynotes_class_scope_idx on public.keynotes(class_id, institution_id);
create index if not exists platform_roles_granted_by_idx on public.platform_roles(granted_by);
create index if not exists reminders_class_idx on public.reminders(class_id);
create index if not exists reminders_timetable_entry_idx on public.reminders(timetable_entry_id);
create index if not exists reminders_user_idx on public.reminders(user_id);
create index if not exists system_settings_updated_by_idx on public.system_settings(updated_by);
create index if not exists timetable_entries_class_scope_idx on public.timetable_entries(class_id, institution_id);
create index if not exists timetable_entries_timetable_scope_idx on public.timetable_entries(timetable_id, institution_id);
create index if not exists timetables_session_scope_idx on public.timetables(academic_session_id, institution_id);
create index if not exists timetables_department_scope_idx on public.timetables(department_id, institution_id);
create index if not exists timetables_published_by_idx on public.timetables(published_by);
create index if not exists timetables_uploaded_by_idx on public.timetables(uploaded_by);
create index if not exists push_subscriptions_user_idx on public.user_push_subscriptions(user_id);

drop policy if exists institutions_manage_super_admin on public.institutions;
create policy institutions_insert_super_admin on public.institutions for insert to authenticated with check (private.is_super_admin());
create policy institutions_update_super_admin on public.institutions for update to authenticated using (private.is_super_admin()) with check (private.is_super_admin());
create policy institutions_delete_super_admin on public.institutions for delete to authenticated using (private.is_super_admin());

drop policy if exists departments_manage_admin on public.departments;
create policy departments_insert_admin on public.departments for insert to authenticated with check (private.is_institution_admin(institution_id));
create policy departments_update_admin on public.departments for update to authenticated using (private.is_institution_admin(institution_id)) with check (private.is_institution_admin(institution_id));
create policy departments_delete_admin on public.departments for delete to authenticated using (private.is_institution_admin(institution_id));

drop policy if exists sessions_manage_admin on public.academic_sessions;
create policy sessions_insert_admin on public.academic_sessions for insert to authenticated with check (private.is_institution_admin(institution_id));
create policy sessions_update_admin on public.academic_sessions for update to authenticated using (private.is_institution_admin(institution_id)) with check (private.is_institution_admin(institution_id));
create policy sessions_delete_admin on public.academic_sessions for delete to authenticated using (private.is_institution_admin(institution_id));

drop policy if exists courses_manage_admin on public.courses;
create policy courses_insert_admin on public.courses for insert to authenticated with check (private.is_institution_admin(institution_id));
create policy courses_update_admin on public.courses for update to authenticated using (private.is_institution_admin(institution_id)) with check (private.is_institution_admin(institution_id));
create policy courses_delete_admin on public.courses for delete to authenticated using (private.is_institution_admin(institution_id));

drop policy if exists classes_manage_admin on public.classes;
create policy classes_insert_admin on public.classes for insert to authenticated with check (private.is_institution_admin(institution_id));
create policy classes_update_admin on public.classes for update to authenticated using (private.is_institution_admin(institution_id)) with check (private.is_institution_admin(institution_id));
create policy classes_delete_admin on public.classes for delete to authenticated using (private.is_institution_admin(institution_id));

drop policy if exists enrollments_manage_admin on public.enrollments;
create policy enrollments_insert_admin on public.enrollments for insert to authenticated
with check (
  exists (
    select 1 from public.classes c
    join public.institution_memberships im
      on im.institution_id = c.institution_id
     and im.user_id = student_id
     and im.role = 'student'
     and im.status = 'active'
    where c.id = class_id
      and private.is_institution_admin(c.institution_id)
  ) or private.is_super_admin()
);
create policy enrollments_update_admin on public.enrollments for update to authenticated
using (
  exists (select 1 from public.classes c where c.id = class_id and private.is_institution_admin(c.institution_id))
  or private.is_super_admin()
)
with check (
  exists (
    select 1 from public.classes c
    join public.institution_memberships im
      on im.institution_id = c.institution_id
     and im.user_id = student_id
     and im.role = 'student'
     and im.status = 'active'
    where c.id = class_id
      and private.is_institution_admin(c.institution_id)
  ) or private.is_super_admin()
);
create policy enrollments_delete_admin on public.enrollments for delete to authenticated
using (
  exists (select 1 from public.classes c where c.id = class_id and private.is_institution_admin(c.institution_id))
  or private.is_super_admin()
);

drop policy if exists timetables_manage_admin on public.timetables;
create policy timetables_insert_admin on public.timetables for insert to authenticated with check (private.is_institution_admin(institution_id));
create policy timetables_update_admin on public.timetables for update to authenticated using (private.is_institution_admin(institution_id)) with check (private.is_institution_admin(institution_id));
create policy timetables_delete_admin on public.timetables for delete to authenticated using (private.is_institution_admin(institution_id));

drop policy if exists timetable_entries_manage_admin on public.timetable_entries;
create policy timetable_entries_insert_admin on public.timetable_entries for insert to authenticated
with check (exists (select 1 from public.timetables t where t.id = timetable_id and private.is_institution_admin(t.institution_id)));
create policy timetable_entries_update_admin on public.timetable_entries for update to authenticated
using (exists (select 1 from public.timetables t where t.id = timetable_id and private.is_institution_admin(t.institution_id)))
with check (exists (select 1 from public.timetables t where t.id = timetable_id and private.is_institution_admin(t.institution_id)));
create policy timetable_entries_delete_admin on public.timetable_entries for delete to authenticated
using (exists (select 1 from public.timetables t where t.id = timetable_id and private.is_institution_admin(t.institution_id)));

drop policy if exists keynotes_manage_admin on public.keynotes;
create policy keynotes_insert_admin on public.keynotes for insert to authenticated with check (private.is_institution_admin(institution_id));
create policy keynotes_update_admin on public.keynotes for update to authenticated using (private.is_institution_admin(institution_id)) with check (private.is_institution_admin(institution_id));
create policy keynotes_delete_admin on public.keynotes for delete to authenticated using (private.is_institution_admin(institution_id));
