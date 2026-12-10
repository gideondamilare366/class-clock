-- Prevent duplicate scheduled class reminders when a student enables push
-- notifications on multiple devices or refreshes the timetable workspace.
with ranked_reminders as (
  select
    id,
    row_number() over (
      partition by user_id, timetable_entry_id, remind_at
      order by (status = 'sent') desc, created_at desc, id
    ) as duplicate_rank
  from public.reminders
  where timetable_entry_id is not null
)
delete from public.reminders r
using ranked_reminders ranked
where r.id = ranked.id
  and ranked.duplicate_rank > 1;

create unique index if not exists reminders_user_entry_time_unique
  on public.reminders(user_id, timetable_entry_id, remind_at);
