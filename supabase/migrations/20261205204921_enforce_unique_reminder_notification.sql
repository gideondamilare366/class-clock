alter table public.notifications
  add constraint notifications_reminder_id_key unique (reminder_id);
drop index if exists public.notifications_reminder_unique;
