begin;
create extension if not exists pgtap with schema extensions;
select plan(10);

select ok(
  exists (
    select 1 from information_schema.columns
    where table_schema = 'public'
      and table_name = 'reminders'
      and column_name = 'dispatch_claimed_at'
  ),
  'reminders has a dispatch lease timestamp'
);

select ok(
  exists (
    select 1 from pg_constraint
    where conrelid = 'public.reminders'::regclass
      and contype = 'c'
      and pg_get_constraintdef(oid) like '%processing%'
  ),
  'reminder status constraint supports processing claims'
);

select ok(
  to_regprocedure('public.claim_due_reminders(integer)') is not null
  and exists (
    select 1 from pg_proc p
    where p.oid = 'public.claim_due_reminders(integer)'::regprocedure
      and p.prosecdef
      and coalesce(p.proconfig, array[]::text[]) @> array['search_path=""']::text[]
  ),
  'claim RPC exists as a SECURITY DEFINER function with a pinned empty search_path'
);

select ok(has_function_privilege('service_role', 'public.claim_due_reminders(integer)', 'EXECUTE'),
  'service_role can execute the reminder claim RPC');
select ok(not has_function_privilege('authenticated', 'public.claim_due_reminders(integer)', 'EXECUTE'),
  'authenticated users cannot claim due reminders');
select ok(not has_function_privilege('anon', 'public.claim_due_reminders(integer)', 'EXECUTE'),
  'anonymous users cannot claim due reminders');

insert into auth.users (
  id, aud, role, email, encrypted_password, email_confirmed_at,
  raw_app_meta_data, raw_user_meta_data, created_at, updated_at
) values (
  'a1000000-0000-4000-8000-000000000001',
  'authenticated', 'authenticated', 'reminder-claim@class-clock.test', '',
  now(), '{}'::jsonb, '{}'::jsonb, now(), now()
);

insert into public.institutions (id, name, slug)
values ('a2000000-0000-4000-8000-000000000001', 'Reminder Claim Test', 'reminder-claim-test');

insert into public.courses (id, institution_id, code, title)
values (
  'a3000000-0000-4000-8000-000000000001',
  'a2000000-0000-4000-8000-000000000001',
  'TST101', 'Reminder Claim Test'
);

insert into public.classes (id, institution_id, course_id, name)
values (
  'a4000000-0000-4000-8000-000000000001',
  'a2000000-0000-4000-8000-000000000001',
  'a3000000-0000-4000-8000-000000000001',
  'Reminder Claim Test Class'
);

insert into public.reminders (user_id, class_id, title, remind_at, channel)
values (
  'a1000000-0000-4000-8000-000000000001',
  'a4000000-0000-4000-8000-000000000001',
  'Claim test reminder',
  now() - interval '1 minute',
  'in_app'
);

set local role authenticated;
set local request.jwt.claim.sub = 'a1000000-0000-4000-8000-000000000001';
set local request.jwt.claims = '{"sub":"a1000000-0000-4000-8000-000000000001","role":"authenticated","aal":"aal1"}';
select throws_ok(
  $$select * from public.claim_due_reminders(100)$$,
  '42501', null,
  'authenticated callers are rejected by the claim RPC'
);

reset role;
set local role service_role;
set local request.jwt.claims = '{"role":"service_role"}';
select is(
  (select count(*)::int from public.claim_due_reminders(100)),
  1,
  'service_role atomically claims the due reminder'
);
select is(
  (select count(*)::int from public.claim_due_reminders(100)),
  0,
  'a second claim cannot claim the processing reminder again'
);

reset role;
update public.reminders
set dispatch_claimed_at = now() - interval '11 minutes'
where title = 'Claim test reminder';

set local role service_role;
set local request.jwt.claims = '{"role":"service_role"}';
select is(
  (select count(*)::int from public.claim_due_reminders(100)),
  1,
  'a stale processing lease is recovered and can be claimed again'
);

select * from finish();
rollback;
