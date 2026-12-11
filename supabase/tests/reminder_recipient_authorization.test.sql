begin;
create extension if not exists pgtap with schema extensions;
select plan(36);

insert into auth.users (
  id, aud, role, email, encrypted_password, email_confirmed_at,
  raw_app_meta_data, raw_user_meta_data, created_at, updated_at
) values
  ('a1000000-0000-4000-8000-000000000001', 'authenticated', 'authenticated', 'reminder-admin@class-clock.test', '', now(), '{}'::jsonb, '{}'::jsonb, now(), now()),
  ('a1000000-0000-4000-8000-000000000002', 'authenticated', 'authenticated', 'reminder-student@class-clock.test', '', now(), '{}'::jsonb, '{}'::jsonb, now(), now()),
  ('a1000000-0000-4000-8000-000000000003', 'authenticated', 'authenticated', 'reminder-device@class-clock.test', '', now(), '{}'::jsonb, '{}'::jsonb, now(), now());

insert into public.institutions (id, name, slug)
values ('a2000000-0000-4000-8000-000000000001', 'Reminder Authorization Institution', 'reminder-auth-test');

insert into public.departments (id, institution_id, name, code)
values ('a3000000-0000-4000-8000-000000000001', 'a2000000-0000-4000-8000-000000000001', 'Computer Science', 'CSC');

insert into public.departments (id, institution_id, name, code)
values ('a3000000-0000-4000-8000-000000000002', 'a2000000-0000-4000-8000-000000000001', 'Mathematics', 'MTH');

insert into public.academic_sessions (id, institution_id, name, is_current)
values ('a4000000-0000-4000-8000-000000000001', 'a2000000-0000-4000-8000-000000000001', '2026/2027', true);

insert into public.institution_memberships (
  id, institution_id, user_id, role, status, matric_number
) values (
  'a4500000-0000-4000-8000-000000000001',
  'a2000000-0000-4000-8000-000000000001',
  'a1000000-0000-4000-8000-000000000002',
  'student', 'active', 'REMINDER-200'
);

insert into public.institution_memberships (
  id, institution_id, user_id, role, status
) values (
  'a4510000-0000-4000-8000-000000000001',
  'a2000000-0000-4000-8000-000000000001',
  'a1000000-0000-4000-8000-000000000001',
  'admin', 'active'
);

set local role authenticated;
set local request.jwt.claim.sub = 'a1000000-0000-4000-8000-000000000001';
set local request.jwt.claims = '{"sub":"a1000000-0000-4000-8000-000000000001","role":"authenticated","aal":"aal2"}';
select lives_ok(
  $verify$select public.admin_verify_student_and_assign_cohort(
    'a4500000-0000-4000-8000-000000000001',
    true,
    'admin_roster_review',
    'roster-evidence-2026-001',
    'a3000000-0000-4000-8000-000000000001',
    '200'
  )$verify$,
  'fixture student is verified through the trusted AAL2 Admin workflow'
);
reset role;

insert into public.courses (id, institution_id, department_id, code, title)
values (
  'a5000000-0000-4000-8000-000000000001',
  'a2000000-0000-4000-8000-000000000001',
  'a3000000-0000-4000-8000-000000000001',
  'CSC201', 'Data Structures'
);

insert into public.classes (
  id, institution_id, course_id, academic_session_id, department_id, academic_level, name
) values (
  'a6000000-0000-4000-8000-000000000001',
  'a2000000-0000-4000-8000-000000000001',
  'a5000000-0000-4000-8000-000000000001',
  'a4000000-0000-4000-8000-000000000001',
  'a3000000-0000-4000-8000-000000000001',
  '200', 'CSC201 - 200 Level'
);

insert into public.timetables (
  id, institution_id, title, academic_session_id, department_id,
  status, uploaded_by, published_by, published_at
) values (
  'a7000000-0000-4000-8000-000000000001',
  'a2000000-0000-4000-8000-000000000001',
  'Computer Science 2026/2027',
  'a4000000-0000-4000-8000-000000000001',
  'a3000000-0000-4000-8000-000000000001',
  'published', 'a1000000-0000-4000-8000-000000000001',
  'a1000000-0000-4000-8000-000000000001', now()
);

insert into public.timetable_entries (
  id, timetable_id, class_id, institution_id, day_of_week, starts_at, ends_at
) values (
  'a8000000-0000-4000-8000-000000000001',
  'a7000000-0000-4000-8000-000000000001',
  'a6000000-0000-4000-8000-000000000001',
  'a2000000-0000-4000-8000-000000000001',
  1, '10:00', '11:00'
);

insert into public.reminders (
  id, user_id, class_id, timetable_entry_id, title, remind_at, channel, status, dispatch_claimed_at
) values (
  'a9000000-0000-4000-8000-000000000001',
  'a1000000-0000-4000-8000-000000000002',
  'a6000000-0000-4000-8000-000000000001',
  'a8000000-0000-4000-8000-000000000001',
  'Class in 30 minutes: CSC201', now() - interval '1 minute',
  'push', 'processing', now()
);

set local role authenticated;
set local request.jwt.claim.sub = 'a1000000-0000-4000-8000-000000000002';
set local request.jwt.claims = '{"sub":"a1000000-0000-4000-8000-000000000002","role":"authenticated","aal":"aal1"}';
select lives_ok(
  $insert$insert into public.reminders (
    user_id, class_id, timetable_entry_id, title, remind_at, channel
  ) values (
    'a1000000-0000-4000-8000-000000000002',
    'a6000000-0000-4000-8000-000000000001',
    'a8000000-0000-4000-8000-000000000001',
    'Class in one hour: CSC201', now() + interval '1 hour', 'push'
  )$insert$,
  'verified student can create a reminder for their current published timetable'
);
select is(
  (select status from public.reminders
   where user_id = 'a1000000-0000-4000-8000-000000000002'
     and title = 'Class in one hour: CSC201'),
  'pending',
  'new reminder status is assigned by the database, not the client'
);
select throws_ok(
  $insert$insert into public.reminders (
    user_id, class_id, timetable_entry_id, title, remind_at, channel, status
  ) values (
    'a1000000-0000-4000-8000-000000000002',
    'a6000000-0000-4000-8000-000000000001',
    'a8000000-0000-4000-8000-000000000001',
    'Forged sent reminder', now() + interval '2 hours', 'push', 'sent'
  )$insert$,
  '42501', null,
  'clients cannot choose the initial reminder delivery status'
);
select throws_ok(
  $update$update public.reminders set remind_at = now() + interval '2 hours'
    where user_id = 'a1000000-0000-4000-8000-000000000002'
      and title = 'Class in one hour: CSC201'$update$,
  '42501', null,
  'clients cannot rewrite reminder delivery times directly'
);
select throws_ok(
  $update$update public.reminders set status = 'sent'
    where user_id = 'a1000000-0000-4000-8000-000000000002'
      and title = 'Class in one hour: CSC201'$update$,
  '42501', null,
  'clients cannot mark their own reminders as delivered'
);
select lives_ok(
  $update$update public.reminders set status = 'cancelled'
    where user_id = 'a1000000-0000-4000-8000-000000000002'
      and title = 'Class in one hour: CSC201'$update$,
  'students can cancel their own pending reminders'
);
select lives_ok(
  $update$update public.reminders set status = 'pending'
    where user_id = 'a1000000-0000-4000-8000-000000000002'
      and title = 'Class in one hour: CSC201'$update$,
  'students can reactivate a cancelled reminder for a valid timetable'
);
reset role;

select ok(
  to_regprocedure('public.can_dispatch_reminder(uuid)') is not null
  and exists (
    select 1 from pg_proc p
    where p.oid = 'public.can_dispatch_reminder(uuid)'::regprocedure
      and not p.prosecdef
      and coalesce(p.proconfig, array[]::text[]) @> array['search_path=""']::text[]
  ),
  'reminder authorization RPC is invoker-secured with a pinned empty search_path'
);
select ok(has_function_privilege('service_role', 'public.can_dispatch_reminder(uuid)', 'EXECUTE'),
  'service_role can validate a queued reminder');
select ok(not has_function_privilege('authenticated', 'public.can_dispatch_reminder(uuid)', 'EXECUTE'),
  'authenticated users cannot validate or probe queued reminders');
select ok(not has_function_privilege('anon', 'public.can_dispatch_reminder(uuid)', 'EXECUTE'),
  'anonymous users cannot validate or probe queued reminders');

set local role authenticated;
set local request.jwt.claim.sub = 'a1000000-0000-4000-8000-000000000002';
set local request.jwt.claims = '{"sub":"a1000000-0000-4000-8000-000000000002","role":"authenticated","aal":"aal1"}';
select throws_ok(
  $$select public.can_dispatch_reminder('a9000000-0000-4000-8000-000000000001')$$,
  '42501', null,
  'authenticated users cannot invoke the reminder authorization RPC'
);

reset role;
set local request.jwt.claims = '{"role":"service_role"}';
set local role service_role;
set local request.jwt.claims = '{"role":"service_role"}';
select is(
  public.can_dispatch_reminder('a9000000-0000-4000-8000-000000000001'),
  true,
  'active verified student receives a reminder for their current published cohort timetable'
);

reset role;
update public.institution_memberships set status = 'suspended'
where id = 'a4500000-0000-4000-8000-000000000001';
set local request.jwt.claims = '{"role":"service_role"}';
set local role service_role;
select is(public.can_dispatch_reminder('a9000000-0000-4000-8000-000000000001'), false,
  'suspended membership cannot receive a queued class reminder');

reset role;
update public.institution_memberships
set status = 'active',
    matric_verification_status = 'pending_verification',
    matric_verified_at = null,
    matric_verified_by = null,
    matric_verification_method = null
where id = 'a4500000-0000-4000-8000-000000000001';
set local request.jwt.claims = '{"role":"service_role"}';
set local role service_role;
select is(public.can_dispatch_reminder('a9000000-0000-4000-8000-000000000001'), false,
  'pending matric verification cannot receive a queued class reminder');

reset role;
set local role authenticated;
set local request.jwt.claim.sub = 'a1000000-0000-4000-8000-000000000002';
set local request.jwt.claims = '{"sub":"a1000000-0000-4000-8000-000000000002","role":"authenticated","aal":"aal1"}';
select throws_ok(
  $insert$insert into public.reminders (
    user_id, class_id, timetable_entry_id, title, remind_at, channel
  ) values (
    'a1000000-0000-4000-8000-000000000002',
    'a6000000-0000-4000-8000-000000000001',
    'a8000000-0000-4000-8000-000000000001',
    'Unverified reminder', now() + interval '1 hour', 'push'
  )$insert$,
  '42501', null,
  'unverified students cannot bypass the API and insert reminders directly'
);
reset role;
set local role authenticated;
set local request.jwt.claim.sub = 'a1000000-0000-4000-8000-000000000001';
set local request.jwt.claims = '{"sub":"a1000000-0000-4000-8000-000000000001","role":"authenticated","aal":"aal2"}';
select lives_ok(
  $reverify$select public.admin_verify_student_and_assign_cohort(
    'a4500000-0000-4000-8000-000000000001',
    true,
    'admin_roster_review',
    'roster-evidence-2026-003',
    'a3000000-0000-4000-8000-000000000001',
    '200'
  )$reverify$,
  'verified status is restored only through the trusted AAL2 Admin workflow'
);
reset role;
set local request.jwt.claims = '{"role":"service_role"}';
update public.departments set status = 'archived'
where id = 'a3000000-0000-4000-8000-000000000001';
set local request.jwt.claims = '{"role":"service_role"}';
set local role service_role;
select is(public.can_dispatch_reminder('a9000000-0000-4000-8000-000000000001'), false,
  'students cannot receive reminders from an archived department');

reset role;
update public.departments set status = 'active'
where id = 'a3000000-0000-4000-8000-000000000001';
update public.timetables set status = 'draft'
where id = 'a7000000-0000-4000-8000-000000000001';
set local request.jwt.claims = '{"role":"service_role"}';
set local role service_role;
select is(public.can_dispatch_reminder('a9000000-0000-4000-8000-000000000001'), false,
  'unpublished timetables cannot produce push reminders');

reset role;
update public.timetables set status = 'published'
where id = 'a7000000-0000-4000-8000-000000000001';
update public.classes set academic_level = '300'
where id = 'a6000000-0000-4000-8000-000000000001';
set local request.jwt.claims = '{"role":"service_role"}';
set local role service_role;
select is(public.can_dispatch_reminder('a9000000-0000-4000-8000-000000000001'), false,
  'a student cannot receive reminders for a different academic level');

reset role;
update public.classes set academic_level = '200'
where id = 'a6000000-0000-4000-8000-000000000001';
update public.academic_sessions set is_current = false
where id = 'a4000000-0000-4000-8000-000000000001';
set local request.jwt.claims = '{"role":"service_role"}';
set local role service_role;
select is(public.can_dispatch_reminder('a9000000-0000-4000-8000-000000000001'), false,
  'past academic sessions cannot produce push reminders');

reset role;
update public.academic_sessions set is_current = true
where id = 'a4000000-0000-4000-8000-000000000001';
update public.courses set status = 'archived'
where id = 'a5000000-0000-4000-8000-000000000001';
set local request.jwt.claims = '{"role":"service_role"}';
set local role service_role;
select is(public.can_dispatch_reminder('a9000000-0000-4000-8000-000000000001'), false,
  'archived courses cannot produce push reminders');

reset role;
update public.courses
set status = 'active', department_id = 'a3000000-0000-4000-8000-000000000002'
where id = 'a5000000-0000-4000-8000-000000000001';
set local request.jwt.claims = '{"role":"service_role"}';
set local role service_role;
select is(public.can_dispatch_reminder('a9000000-0000-4000-8000-000000000001'), false,
  'a course assigned to another department cannot be used for this cohort reminder');

reset role;
update public.courses set department_id = 'a3000000-0000-4000-8000-000000000001'
where id = 'a5000000-0000-4000-8000-000000000001';
update public.reminders set status = 'cancelled'
where id = 'a9000000-0000-4000-8000-000000000001';
set local request.jwt.claims = '{"role":"service_role"}';
set local role service_role;
select is(public.can_dispatch_reminder('a9000000-0000-4000-8000-000000000001'), false,
  'cancelled reminders cannot be dispatched');

reset role;
select ok(
  exists (
    select 1 from pg_trigger
    where tgrelid = 'public.user_push_subscriptions'::regclass
      and tgname = 'enforce_user_push_subscription_limit'
      and not tgisinternal
  ),
  'push subscription writes are guarded by a database trigger'
);
select ok(
  exists (
    select 1 from pg_proc p
    where p.oid = 'private.enforce_user_push_subscription_limit()'::regprocedure
      and p.prosecdef
      and coalesce(p.proconfig, array[]::text[]) @> array['search_path=""']::text[]
  ),
  'subscription limit trigger uses SECURITY DEFINER with a pinned empty search_path'
);
select ok(not has_function_privilege('authenticated', 'private.enforce_user_push_subscription_limit()', 'EXECUTE'),
  'authenticated users cannot directly execute the subscription limit trigger');

set local role authenticated;
set local request.jwt.claim.sub = 'a1000000-0000-4000-8000-000000000002';
set local request.jwt.claims = '{"sub":"a1000000-0000-4000-8000-000000000002","role":"authenticated","aal":"aal1"}';
select lives_ok(
  $$insert into public.user_push_subscriptions (user_id, endpoint, p256dh, auth_secret, user_agent)
    select 'a1000000-0000-4000-8000-000000000002',
      'https://fcm.googleapis.com/fcm/send/device-' || n,
      repeat('A', 87), repeat('B', 22), 'test-device'
    from generate_series(1, 10) n$$,
  'an account can register up to ten push devices'
);
select throws_ok(
  $$insert into public.user_push_subscriptions (user_id, endpoint, p256dh, auth_secret, user_agent)
    values ('a1000000-0000-4000-8000-000000000002',
      'https://fcm.googleapis.com/fcm/send/device-11',
      repeat('A', 87), repeat('B', 22), 'test-device')$$,
  '23514', 'Maximum of 10 push subscriptions per account is allowed',
  'the eleventh push device is rejected by the database'
);

set local request.jwt.claim.sub = 'a1000000-0000-4000-8000-000000000003';
set local request.jwt.claims = '{"sub":"a1000000-0000-4000-8000-000000000003","role":"authenticated","aal":"aal1"}';
select throws_ok(
  $$insert into public.user_push_subscriptions (user_id, endpoint, p256dh, auth_secret, user_agent)
    values ('a1000000-0000-4000-8000-000000000002',
      'https://fcm.googleapis.com/fcm/send/cross-account',
      repeat('A', 87), repeat('B', 22), 'test-device')$$,
  '42501', null,
  'a user cannot create a push subscription for another account'
);
select throws_ok(
  $$insert into public.user_push_subscriptions (user_id, endpoint, p256dh, auth_secret, user_agent)
    values ('a1000000-0000-4000-8000-000000000003',
      repeat('x', 2049), repeat('A', 87), repeat('B', 22), 'test-device')$$,
  '23514', null,
  'push endpoints have a strict database length limit'
);
select throws_ok(
  $$insert into public.user_push_subscriptions (user_id, endpoint, p256dh, auth_secret, user_agent)
    values ('a1000000-0000-4000-8000-000000000003',
      'https://fcm.googleapis.com/fcm/send/invalid-p256dh', 'short', repeat('B', 22), 'test-device')$$,
  '23514', null,
  'push public keys must have the expected base64url length and format'
);
select throws_ok(
  $$insert into public.user_push_subscriptions (user_id, endpoint, p256dh, auth_secret, user_agent)
    values ('a1000000-0000-4000-8000-000000000003',
      'https://fcm.googleapis.com/fcm/send/invalid-auth', repeat('A', 87), 'short', 'test-device')$$,
  '23514', null,
  'push authentication secrets must have the expected base64url length and format'
);
select throws_ok(
  $query$insert into public.user_push_subscriptions (user_id, endpoint, p256dh, auth_secret, user_agent)
    values ('a1000000-0000-4000-8000-000000000003',
      'https://fcm.googleapis.com/fcm/send/invalid-agent', repeat('A', 87), repeat('B', 22), repeat('x', 513))$query$,
  '23514', null,
  'push user-agent metadata is bounded at the database layer'
);

reset role;
set local request.jwt.claims = '{"role":"service_role"}';
set local role service_role;
select lives_ok(
  $update$update public.reminders set status = 'processing'
    where id = 'a9000000-0000-4000-8000-000000000001'$update$,
  'trusted service-role dispatcher can advance reminder delivery state'
);

select * from finish();
rollback;
