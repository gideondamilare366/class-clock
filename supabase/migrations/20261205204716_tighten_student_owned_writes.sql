-- Tighten student-owned updates and notification write surface.
drop policy if exists reminders_owner_update on public.reminders;
create policy reminders_owner_update on public.reminders
for update to authenticated
using (user_id = (select auth.uid()))
with check (
  user_id = (select auth.uid())
  and (
    (class_id is not null and exists (
      select 1 from public.classes c
      where c.id = class_id and private.is_institution_member(c.institution_id)
    ))
    or (timetable_entry_id is not null and exists (
      select 1 from public.timetable_entries te
      where te.id = timetable_entry_id and private.is_institution_member(te.institution_id)
    ))
  )
);

revoke update on public.notifications from authenticated;
grant update (read_at) on public.notifications to authenticated;
