-- Atomically claim due reminders so overlapping scheduled dispatches cannot
-- send the same pending reminder concurrently. Stale claims are retried after
-- ten minutes if a worker exits before finalizing the reminder.

alter table public.reminders
  add column dispatch_claimed_at timestamptz;

alter table public.reminders
  drop constraint reminders_status_check;

alter table public.reminders
  add constraint reminders_status_check
  check (status = any (array['pending'::text, 'processing'::text, 'sent'::text, 'cancelled'::text, 'failed'::text]));

create index reminders_processing_claimed_at_idx
  on public.reminders (dispatch_claimed_at)
  where status = 'processing';

create or replace function public.claim_due_reminders(p_limit integer default 100)
returns table (
  id uuid,
  user_id uuid,
  title text,
  remind_at timestamptz,
  channel text,
  timetable_entry_id uuid,
  class_id uuid
)
language plpgsql
security definer
set search_path = ''
as $function$
begin
  if coalesce((select auth.jwt() ->> 'role'), '') <> 'service_role' then
    raise exception 'Service role is required to claim reminders'
      using errcode = '42501';
  end if;

  -- Recover work abandoned by a crashed or timed-out dispatcher.
  update public.reminders r
  set status = 'pending',
      dispatch_claimed_at = null
  where r.status = 'processing'
    and (
      r.dispatch_claimed_at is null
      or r.dispatch_claimed_at < now() - interval '10 minutes'
    );

  -- Row locks and SKIP LOCKED make claiming safe across concurrent invocations.
  return query
  with candidates as (
    select r.id
    from public.reminders r
    where r.status = 'pending'
      and r.channel in ('in_app', 'push')
      and r.remind_at <= now()
    order by r.remind_at asc, r.created_at asc
    limit greatest(1, least(coalesce(p_limit, 100), 100))
    for update skip locked
  )
  update public.reminders r
  set status = 'processing',
      dispatch_claimed_at = now()
  from candidates c
  where r.id = c.id
    and r.status = 'pending'
  returning
    r.id,
    r.user_id,
    r.title,
    r.remind_at,
    r.channel,
    r.timetable_entry_id,
    r.class_id;
end;
$function$;

revoke all on function public.claim_due_reminders(integer) from public, anon, authenticated;
grant execute on function public.claim_due_reminders(integer) to service_role;

comment on column public.reminders.dispatch_claimed_at is
  'Timestamp when the reminder dispatcher atomically claimed this row; stale processing claims are retried after ten minutes.';
comment on function public.claim_due_reminders(integer) is
  'Atomically claims due pending reminders for the service-role dispatcher using row locks and SKIP LOCKED. Only service_role may execute it.';
