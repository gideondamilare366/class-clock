alter table public.notifications
  add column if not exists reminder_id uuid references public.reminders(id) on delete cascade;

create unique index if not exists notifications_reminder_unique
  on public.notifications(reminder_id)
  where reminder_id is not null;

create index if not exists notifications_reminder_lookup_idx
  on public.notifications(reminder_id);
