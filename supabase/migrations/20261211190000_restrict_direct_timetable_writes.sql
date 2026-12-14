-- Timetable mutations must go through the validated, AAL2 Admin RPCs.
-- Remove legacy broad policies and direct table writes that bypass conflict review.

drop policy if exists classes_manage_admin on public.classes;
drop policy if exists courses_manage_admin on public.courses;
drop policy if exists timetables_manage_admin on public.timetables;
drop policy if exists timetable_entries_manage_admin on public.timetable_entries;

-- The current Admin workflow intentionally permits scoped class INSERT under
-- classes_insert_admin. Class UPDATE/DELETE and all direct course/timetable
-- mutations are reserved for the protected SECURITY DEFINER RPCs.
revoke update, delete on public.classes from authenticated;
revoke update, delete on public.courses from authenticated;
grant insert on public.courses to authenticated;

drop policy if exists courses_insert_admin on public.courses;
create policy courses_insert_admin on public.courses
for insert to authenticated
with check (private.is_institution_admin(institution_id));
revoke insert, update, delete on public.timetables from authenticated;
revoke insert, update, delete on public.timetable_entries from authenticated;

comment on table public.timetables is
  'Timetable writes are performed through the AAL2 admin_create_timetable_draft, admin_confirm_timetable_conflicts and admin_publish_timetable RPCs; direct authenticated DML is revoked.';
comment on table public.timetable_entries is
  'Timetable entry writes are performed through the validated Admin draft RPC; direct authenticated DML is revoked.';
