begin;

create extension if not exists pgtap with schema extensions;
select plan(51);

insert into auth.users (
  id, aud, role, email, encrypted_password, email_confirmed_at,
  raw_app_meta_data, raw_user_meta_data, created_at, updated_at
) values
  ('71000000-0000-4000-8000-000000000001', 'authenticated', 'authenticated', 'timetable-admin@class-clock.test', '', now(), '{}'::jsonb, '{}'::jsonb, now(), now()),
  ('71000000-0000-4000-8000-000000000002', 'authenticated', 'authenticated', 'student-100@class-clock.test', '', now(), '{}'::jsonb, '{}'::jsonb, now(), now()),
  ('71000000-0000-4000-8000-000000000003', 'authenticated', 'authenticated', 'student-200@class-clock.test', '', now(), '{}'::jsonb, '{}'::jsonb, now(), now()),
  ('71000000-0000-4000-8000-000000000004', 'authenticated', 'authenticated', 'student-unverified@class-clock.test', '', now(), '{}'::jsonb, '{}'::jsonb, now(), now()),
  ('71000000-0000-4000-8000-000000000005', 'authenticated', 'authenticated', 'student-archived-department@class-clock.test', '', now(), '{}'::jsonb, '{}'::jsonb, now(), now());

insert into public.institutions (id, name, slug) values
  ('72000000-0000-4000-8000-000000000001', 'Timetable Test Institution', 'timetable-test'),
  ('72000000-0000-4000-8000-000000000002', 'Other Test Institution', 'other-timetable-test');

insert into public.departments (id, institution_id, name, code) values
  ('73000000-0000-4000-8000-000000000001', '72000000-0000-4000-8000-000000000001', 'Computer Science', 'CSC'),
  ('73000000-0000-4000-8000-000000000002', '72000000-0000-4000-8000-000000000002', 'Mathematics', 'MAT'),
  ('73000000-0000-4000-8000-000000000003', '72000000-0000-4000-8000-000000000001', 'Biology', 'BIO');

insert into public.academic_sessions (id, institution_id, name, is_current) values
  ('74000000-0000-4000-8000-000000000001', '72000000-0000-4000-8000-000000000001', '2026/2027', true),
  ('74000000-0000-4000-8000-000000000002', '72000000-0000-4000-8000-000000000002', '2026/2027', true);

insert into public.institution_memberships (
  id, institution_id, user_id, role, status, matric_number,
  department_id, academic_level, matric_verification_status
) values
  ('75000000-0000-4000-8000-000000000001', '72000000-0000-4000-8000-000000000001', '71000000-0000-4000-8000-000000000001', 'admin', 'active', null, null, null, 'pending'),
  ('75000000-0000-4000-8000-000000000002', '72000000-0000-4000-8000-000000000001', '71000000-0000-4000-8000-000000000002', 'student', 'active', 'TEST-100', null, null, 'pending'),
  ('75000000-0000-4000-8000-000000000003', '72000000-0000-4000-8000-000000000001', '71000000-0000-4000-8000-000000000003', 'student', 'active', 'TEST-200', null, null, 'pending'),
  ('75000000-0000-4000-8000-000000000004', '72000000-0000-4000-8000-000000000001', '71000000-0000-4000-8000-000000000004', 'student', 'active', 'TEST-PENDING', null, null, 'pending'),
  ('75000000-0000-4000-8000-000000000005', '72000000-0000-4000-8000-000000000001', '71000000-0000-4000-8000-000000000005', 'student', 'active', 'TEST-ARCHIVED', null, null, 'pending');

insert into public.courses (id, institution_id, department_id, code, title)
values
  ('76000000-0000-4000-8000-000000000001', '72000000-0000-4000-8000-000000000001', '73000000-0000-4000-8000-000000000001', 'CSC101', 'Introduction to Computing'),
  ('76000000-0000-4000-8000-000000000002', '72000000-0000-4000-8000-000000000001', '73000000-0000-4000-8000-000000000001', 'CSC201', 'Data Structures'),
  ('76000000-0000-4000-8000-000000000003', '72000000-0000-4000-8000-000000000002', '73000000-0000-4000-8000-000000000002', 'MAT101', 'Foundation Mathematics'),
  ('76000000-0000-4000-8000-000000000004', '72000000-0000-4000-8000-000000000001', '73000000-0000-4000-8000-000000000003', 'BIO101', 'Biology');

insert into public.classes (
  id, institution_id, course_id, academic_session_id, department_id, academic_level, name
) values
  ('77000000-0000-4000-8000-000000000001', '72000000-0000-4000-8000-000000000001', '76000000-0000-4000-8000-000000000001', '74000000-0000-4000-8000-000000000001', '73000000-0000-4000-8000-000000000001', '100', 'CSC101 - 100 Level'),
  ('77000000-0000-4000-8000-000000000002', '72000000-0000-4000-8000-000000000001', '76000000-0000-4000-8000-000000000002', '74000000-0000-4000-8000-000000000001', '73000000-0000-4000-8000-000000000001', '200', 'CSC201 - 200 Level'),
  ('77000000-0000-4000-8000-000000000003', '72000000-0000-4000-8000-000000000002', '76000000-0000-4000-8000-000000000003', '74000000-0000-4000-8000-000000000002', '73000000-0000-4000-8000-000000000002', '100', 'MAT101 - 100 Level'),
  ('77000000-0000-4000-8000-000000000004', '72000000-0000-4000-8000-000000000001', '76000000-0000-4000-8000-000000000004', '74000000-0000-4000-8000-000000000001', '73000000-0000-4000-8000-000000000003', '100', 'BIO101 - 100 Level');

insert into public.enrollments (institution_id, class_id, student_id, status)
values ('72000000-0000-4000-8000-000000000001', '77000000-0000-4000-8000-000000000002', '71000000-0000-4000-8000-000000000002', 'active');

insert into public.timetables (
  id, institution_id, title, academic_session_id, department_id, status, uploaded_by, published_by, published_at
) values
  ('78000000-0000-4000-8000-000000000001', '72000000-0000-4000-8000-000000000001', 'Computer Science 2026/2027', '74000000-0000-4000-8000-000000000001', '73000000-0000-4000-8000-000000000001', 'published', '71000000-0000-4000-8000-000000000001', '71000000-0000-4000-8000-000000000001', now()),
  ('78000000-0000-4000-8000-000000000002', '72000000-0000-4000-8000-000000000001', 'Draft update', '74000000-0000-4000-8000-000000000001', '73000000-0000-4000-8000-000000000001', 'draft', '71000000-0000-4000-8000-000000000001', null, null),
  ('78000000-0000-4000-8000-000000000003', '72000000-0000-4000-8000-000000000002', 'Other institution timetable', '74000000-0000-4000-8000-000000000002', '73000000-0000-4000-8000-000000000002', 'published', '71000000-0000-4000-8000-000000000001', '71000000-0000-4000-8000-000000000001', now()),
  ('78000000-0000-4000-8000-000000000004', '72000000-0000-4000-8000-000000000001', 'Archived department timetable', '74000000-0000-4000-8000-000000000001', '73000000-0000-4000-8000-000000000003', 'published', '71000000-0000-4000-8000-000000000001', '71000000-0000-4000-8000-000000000001', now());

insert into public.timetable_entries (
  timetable_id, class_id, institution_id, day_of_week, starts_at, ends_at, venue
) values
  ('78000000-0000-4000-8000-000000000001', '77000000-0000-4000-8000-000000000001', '72000000-0000-4000-8000-000000000001', 1, '08:00', '09:00', 'Hall 1'),
  ('78000000-0000-4000-8000-000000000001', '77000000-0000-4000-8000-000000000002', '72000000-0000-4000-8000-000000000001', 1, '09:00', '10:00', 'Hall 2'),
  ('78000000-0000-4000-8000-000000000002', '77000000-0000-4000-8000-000000000001', '72000000-0000-4000-8000-000000000001', 2, '08:00', '09:00', 'Hall 1'),
  ('78000000-0000-4000-8000-000000000003', '77000000-0000-4000-8000-000000000003', '72000000-0000-4000-8000-000000000002', 1, '10:00', '11:00', 'Hall 7'),
  ('78000000-0000-4000-8000-000000000004', '77000000-0000-4000-8000-000000000004', '72000000-0000-4000-8000-000000000001', 1, '11:00', '12:00', 'Hall 8');

set local role authenticated;
set local request.jwt.claim.sub = '71000000-0000-4000-8000-000000000001';
set local request.jwt.claims = '{"sub":"71000000-0000-4000-8000-000000000001","role":"authenticated","aal":"aal2"}';
select public.admin_verify_student_and_assign_cohort(
  '75000000-0000-4000-8000-000000000002', true, 'admin_roster_review',
  'Approved roster record TEST-100', '73000000-0000-4000-8000-000000000001', '100'
);
select public.admin_verify_student_and_assign_cohort(
  '75000000-0000-4000-8000-000000000003', true, 'admin_roster_review',
  'Approved roster record TEST-200', '73000000-0000-4000-8000-000000000001', '200'
);
select public.admin_verify_student_and_assign_cohort(
  '75000000-0000-4000-8000-000000000005', true, 'admin_roster_review',
  'Approved roster record TEST-ARCHIVED', '73000000-0000-4000-8000-000000000003', '100'
);
update public.departments set status = 'archived' where id = '73000000-0000-4000-8000-000000000003';

-- Diagnose the exact class INSERT authorization path before exercising the RPC.
select ok(
  private.is_institution_admin('72000000-0000-4000-8000-000000000001'),
  'AAL2 Admin session passes the institution Admin predicate'
);
select ok(
  has_table_privilege('authenticated', 'public.classes', 'INSERT'),
  'authenticated has the SQL INSERT privilege on classes'
);
select ok(
  exists (
    select 1 from pg_policies
    where schemaname = 'public'
      and tablename = 'classes'
      and policyname = 'classes_insert_admin'
      and cmd = 'INSERT'
  ),
  'classes_insert_admin RLS policy is installed'
);
select lives_ok(
  $direct_class_test$insert into public.classes (
    institution_id, course_id, academic_session_id, department_id,
    academic_level, name, status, created_by
  ) values (
    '72000000-0000-4000-8000-000000000001',
    '76000000-0000-4000-8000-000000000001',
    '74000000-0000-4000-8000-000000000001',
    '73000000-0000-4000-8000-000000000001',
    '600',
    'RLS policy diagnostic class',
    'active',
    '71000000-0000-4000-8000-000000000001'
  )$direct_class_test$,
  'AAL2 institution Admin can insert a class directly under RLS'
);

select throws_ok(
  $query$update public.timetables set status = 'published'
    where id = '78000000-0000-4000-8000-000000000002'$query$,
  '42501', null,
  'Admin cannot publish a timetable by directly updating its status'
);
select throws_ok(
  $query$insert into public.timetable_entries (
    timetable_id, class_id, institution_id, day_of_week, starts_at, ends_at
  ) values (
    '78000000-0000-4000-8000-000000000002',
    '77000000-0000-4000-8000-000000000001',
    '72000000-0000-4000-8000-000000000001',
    3, '13:00', '14:00'
  )$query$,
  '42501', null,
  'Admin cannot bypass timetable draft validation with direct entry inserts'
);
select throws_ok(
  $query$update public.classes set academic_level = '200'
    where id = '77000000-0000-4000-8000-000000000001'$query$,
  '42501', null,
  'Admin cannot change a published class cohort outside the protected workflow'
);
select throws_ok(
  $query$update public.courses set title = 'Altered course title'
    where id = '76000000-0000-4000-8000-000000000001'$query$,
  '42501', null,
  'Admin cannot rewrite course metadata outside the protected workflow'
);


set local request.jwt.claim.sub = '71000000-0000-4000-8000-000000000002';
set local request.jwt.claims = '{"sub":"71000000-0000-4000-8000-000000000002","role":"authenticated","aal":"aal1"}';

select is((select count(*)::int from public.classes), 1, '100 Level student sees only their level class');
select is((select count(*)::int from public.classes where id = '77000000-0000-4000-8000-000000000002'), 0, '100 Level student cannot read a 200 Level class');
select is((select count(*)::int from public.courses), 1, '100 Level student sees only their level course');
select is((select count(*)::int from public.timetable_entries), 1, '100 Level student sees only their published timetable entry');
select is((select count(*)::int from public.timetables), 1, '100 Level student sees the matching published timetable only');
select is((select count(*)::int from public.timetables where id = '78000000-0000-4000-8000-000000000003'), 0, 'Student cannot read another institution timetable');
select is((select count(*)::int from public.timetable_entries where timetable_id = '78000000-0000-4000-8000-000000000002'), 0, 'Draft timetable entries remain invisible to students');

set local request.jwt.claim.sub = '71000000-0000-4000-8000-000000000003';
set local request.jwt.claims = '{"sub":"71000000-0000-4000-8000-000000000003","role":"authenticated","aal":"aal1"}';
select is((select count(*)::int from public.classes), 1, '200 Level student sees only their level class');
select is((select count(*)::int from public.timetable_entries), 1, '200 Level student sees only their level timetable entry');

set local request.jwt.claim.sub = '71000000-0000-4000-8000-000000000004';
set local request.jwt.claims = '{"sub":"71000000-0000-4000-8000-000000000004","role":"authenticated","aal":"aal1"}';
select is((select count(*)::int from public.classes), 0, 'Unverified student cannot see timetable classes');
select lives_ok(
  $$select public.student_select_department('73000000-0000-4000-8000-000000000001')$$,
  'Pending student can select an active department during onboarding'
);
select throws_ok(
  $$select public.student_select_department('73000000-0000-4000-8000-000000000003')$$,
  '22023',
  'Choose an active department in your institution',
  'Pending student cannot select a department disabled for timetable rollout'
);

set local request.jwt.claim.sub = '71000000-0000-4000-8000-000000000005';
set local request.jwt.claims = '{"sub":"71000000-0000-4000-8000-000000000005","role":"authenticated","aal":"aal1"}';
select is((select count(*)::int from public.classes), 0, 'Student assigned to an archived department cannot read timetable classes');
select is((select count(*)::int from public.timetable_entries), 0, 'Student assigned to an archived department cannot read timetable entries');

set local request.jwt.claim.sub = '71000000-0000-4000-8000-000000000001';
set local request.jwt.claims = '{"sub":"71000000-0000-4000-8000-000000000001","role":"authenticated","aal":"aal2"}';

set local request.jwt.claims = '{"sub":"71000000-0000-4000-8000-000000000001","role":"authenticated","aal":"aal1"}';
select throws_ok(
  $$select public.admin_verify_student_and_assign_cohort(
    '75000000-0000-4000-8000-000000000004',
    true,
    'admin_roster_review',
    'Approved roster record TEST-2026-001',
    '73000000-0000-4000-8000-000000000001',
    '100'
  )$$,
  '42501',
  'Administrator MFA is required',
  'Admin cohort assignment is denied without AAL2'
);
set local request.jwt.claims = '{"sub":"71000000-0000-4000-8000-000000000001","role":"authenticated","aal":"aal2"}';

select ok(
  private.is_institution_admin('72000000-0000-4000-8000-000000000001'),
  'AAL2 Admin predicate remains valid after student cohort verification'
);
select ok(
  exists (
    select 1 from public.classes
    where id = '77000000-0000-4000-8000-000000000001'
      and institution_id = '72000000-0000-4000-8000-000000000001'
      and department_id = '73000000-0000-4000-8000-000000000001'
      and academic_level = '100'
  ),
  'AAL2 Admin can read the existing cohort class row used by timetable drafting'
);
select lives_ok(
  $test_class_insert$
    with new_course as (
      insert into public.courses (institution_id, department_id, code, title)
      values (
        '72000000-0000-4000-8000-000000000001',
        '73000000-0000-4000-8000-000000000001',
        'CSC999',
        'RLS diagnostic course'
      )
      returning id
    )
    insert into public.classes (
      institution_id, course_id, academic_session_id, department_id,
      academic_level, name, status, created_by
    )
    select
      '72000000-0000-4000-8000-000000000001',
      new_course.id,
      '74000000-0000-4000-8000-000000000001',
      '73000000-0000-4000-8000-000000000001',
      '200',
      'CSC999 - 200 Level',
      'active',
      '71000000-0000-4000-8000-000000000001'
    from new_course
  $test_class_insert$,
  'AAL2 Admin can create a new course and its cohort class under RLS'
);
select throws_ok(
  $$delete from public.classes where name = 'CSC999 - 200 Level'$$,
  '42501', null,
  'Authenticated Admin cannot directly delete a class'
);
-- The Admin API deliberately revokes direct UPDATE/DELETE. Clean up the
-- synthetic fixture as the database owner, then restore the tested role.
reset role;
delete from public.classes where name = 'CSC999 - 200 Level';
delete from public.courses where code = 'CSC999';
set local role authenticated;

select throws_ok(
  $timetable_test$select public.admin_create_timetable_draft(
    '72000000-0000-4000-8000-000000000002',
    '73000000-0000-4000-8000-000000000002',
    '74000000-0000-4000-8000-000000000002',
    'Cross institution draft',
    '[{"course_code":"MAT102","course_title":"Calculus","academic_level":"100","day_of_week":4,"starts_at":"10:00","ends_at":"11:00"}]'::jsonb
  )$timetable_test$,
  '42501',
  'A verified institution Admin session and complete timetable scope are required',
  'Institution Admin cannot create a timetable for another institution'
);

select lives_ok(
  $$select public.admin_create_timetable_draft(
    '72000000-0000-4000-8000-000000000001',
    '73000000-0000-4000-8000-000000000001',
    '74000000-0000-4000-8000-000000000001',
    'Existing course draft',
    '[{"course_code":"CSC101","course_title":"Introduction to Computing","academic_level":"100","day_of_week":4,"starts_at":"14:00","ends_at":"15:00","venue":"Hall 9","lecturer_name":"Draft Lecturer"}]'::jsonb
  )$$,
  'Admin can draft a timetable entry for an existing course'
);
select is(
  (select lecturer_name from public.classes where id = '77000000-0000-4000-8000-000000000001'),
  null,
  'Creating a draft does not mutate the existing published class lecturer'
);
select is(
  (select title from public.courses where id = '76000000-0000-4000-8000-000000000001'),
  'Introduction to Computing',
  'Creating a draft does not mutate the existing published course title'
);
select is(
  (select count(*)::int from public.audit_logs
    where action = 'timetable.draft_created'
      and actor_id = '71000000-0000-4000-8000-000000000001'
      and entity_id = (select id::text from public.timetables where title = 'Existing course draft')),
  1,
  'Timetable draft creation is audit-logged with the authenticated Admin actor'
);

select lives_ok(
  $overlap_test$select public.admin_create_timetable_draft(
    '72000000-0000-4000-8000-000000000001',
    '73000000-0000-4000-8000-000000000001',
    '74000000-0000-4000-8000-000000000001',
    'Overlapping test draft',
    '[
      {"course_code":"CSC301","course_title":"Algorithms","academic_level":"200","day_of_week":2,"starts_at":"09:00","ends_at":"10:00","venue":"Hall 3"},
      {"course_code":"CSC302","course_title":"Operating Systems","academic_level":"200","day_of_week":2,"starts_at":"09:30","ends_at":"10:30","venue":"Hall 4"}
    ]'::jsonb
  )$overlap_test$,
  'Admin can save a draft containing a same-level overlap for group review'
);
select throws_ok(
  $$select public.admin_publish_timetable((select id from public.timetables where title = 'Overlapping test draft' limit 1))$$,
  '22023',
  'Cohort timetable conflicts require department confirmation before publication',
  'Same-level overlaps cannot be published before department confirmation'
);
select lives_ok(
  $$select public.admin_confirm_timetable_conflicts(
    (select id from public.timetables where title = 'Overlapping test draft' limit 1),
    'Department confirmed the two courses apply to separate student groups.'
  )$$,
  'AAL2 Admin can record department confirmation for a same-level overlap'
);
select is(
  (select count(*)::int from public.audit_logs
    where action = 'timetable.conflicts_confirmed'
      and actor_id = '71000000-0000-4000-8000-000000000001'
      and entity_id = (select id::text from public.timetables where title = 'Overlapping test draft')),
  1,
  'Department conflict confirmation is recorded in the audit log'
);
-- A privileged entry mutation invalidates a previous conflict review.
reset role;
insert into public.timetable_entries (
  timetable_id, class_id, institution_id, day_of_week, starts_at, ends_at, venue
) values (
  (select id from public.timetables where title = 'Overlapping test draft' limit 1),
  '77000000-0000-4000-8000-000000000002',
  '72000000-0000-4000-8000-000000000001',
  2, '09:15', '09:45', 'Hall 6'
);
set local role authenticated;
select is(
  (select conflict_reviewed_at is null from public.timetables where title = 'Overlapping test draft'),
  true,
  'Changing draft entries clears the previous department conflict confirmation'
);
select throws_ok(
  $$select public.admin_publish_timetable((select id from public.timetables where title = 'Overlapping test draft' limit 1))$$,
  '22023',
  'Cohort timetable conflicts require department confirmation before publication',
  'A changed timetable cannot use a stale conflict confirmation'
);
reset role;
delete from public.timetable_entries
where timetable_id = (select id from public.timetables where title = 'Overlapping test draft' limit 1)
  and starts_at = '09:15'
  and venue = 'Hall 6';
set local role authenticated;
select lives_ok(
  $$select public.admin_confirm_timetable_conflicts(
    (select id from public.timetables where title = 'Overlapping test draft' limit 1),
    'Department rechecked the final schedule and confirmed separate course groups.'
  )$$,
  'Admin can reconfirm overlaps after the timetable entries change'
);
select lives_ok(
  $$select public.admin_publish_timetable((select id from public.timetables where title = 'Overlapping test draft' limit 1))$$,
  'Confirmed same-level overlap can be published for the approved student groups'
);

select lives_ok(
  $$select public.admin_verify_student_and_assign_cohort(
    '75000000-0000-4000-8000-000000000004',
    true,
    'admin_roster_review',
    'Approved roster record TEST-2026-001',
    '73000000-0000-4000-8000-000000000001',
    '100'
  )$$,
  'Admin verifies matric identity and assigns the cohort atomically'
);
select is(
  (select academic_level from public.institution_memberships where id = '75000000-0000-4000-8000-000000000004'),
  '100',
  'Verified student receives the Admin-assigned academic level'
);

set local request.jwt.claim.sub = '71000000-0000-4000-8000-000000000004';
set local request.jwt.claims = '{"sub":"71000000-0000-4000-8000-000000000004","role":"authenticated","aal":"aal1"}';
select throws_ok(
  $$select public.student_select_department('73000000-0000-4000-8000-000000000001')$$,
  '42501',
  'Department selection is unavailable for this membership',
  'Verified student cannot change their department without Admin review'
);

set local request.jwt.claim.sub = '71000000-0000-4000-8000-000000000001';
set local request.jwt.claims = '{"sub":"71000000-0000-4000-8000-000000000001","role":"authenticated","aal":"aal2"}';

select lives_ok(
  $$select public.admin_create_timetable_draft(
    '72000000-0000-4000-8000-000000000001',
    '73000000-0000-4000-8000-000000000001',
    '74000000-0000-4000-8000-000000000001',
    'Valid test draft',
    '[
      {"course_code":"CSC399","course_title":"Project Seminar","academic_level":"200","day_of_week":3,"starts_at":"12:00","ends_at":"13:00","venue":"Hall 5"}
    ]'::jsonb
  )$$,
  'Admin can create a draft using the approved department, level and session'
);
-- Simulate a privileged direct row edit after draft creation. Publication
-- must recheck the final database state instead of trusting the draft builder.
reset role;
insert into public.timetable_entries (
  timetable_id, class_id, institution_id, day_of_week, starts_at, ends_at, venue
) values (
  (select id from public.timetables where title = 'Valid test draft' limit 1),
  '77000000-0000-4000-8000-000000000002',
  '72000000-0000-4000-8000-000000000001',
  3, '12:30', '13:30', 'Hall 6'
);
set local role authenticated;
select throws_ok(
  $$select public.admin_publish_timetable((select id from public.timetables where title = 'Valid test draft' limit 1))$$,
  '22023',
  'Cohort timetable conflicts require department confirmation before publication',
  'Publication rechecks cohort overlaps after draft creation'
);
reset role;
delete from public.timetable_entries
where timetable_id = (select id from public.timetables where title = 'Valid test draft' limit 1)
  and starts_at = '12:30'
  and venue = 'Hall 6';
set local role authenticated;

reset role;
update public.departments
set status = 'archived'
where id = '73000000-0000-4000-8000-000000000001';
set local role authenticated;
select throws_ok(
  $$select public.admin_publish_timetable((select id from public.timetables where title = 'Valid test draft' limit 1))$$,
  '22023',
  'Only an active department timetable can be published',
  'Admin cannot publish a draft after its department is archived'
);
reset role;
update public.departments
set status = 'active'
where id = '73000000-0000-4000-8000-000000000001';
set local role authenticated;
select lives_ok(
  $$select public.admin_publish_timetable((select id from public.timetables where title = 'Valid test draft' limit 1))$$,
  'Admin can publish the reviewed draft'
);
select is(
  (select status from public.timetables where id = '78000000-0000-4000-8000-000000000001'),
  'archived',
  'Publishing a replacement archives the previous published timetable'
);
select is(
  (select status from public.timetables where title = 'Valid test draft' limit 1),
  'published',
  'New timetable becomes the published version'
);
select is(
  (select count(*)::int from public.audit_logs
    where action = 'timetable.published'
      and actor_id = '71000000-0000-4000-8000-000000000001'
      and entity_id = (select id::text from public.timetables where title = 'Valid test draft')),
  1,
  'Timetable publication is audit-logged with the authenticated Admin actor'
);
select is(
  (select count(*)::int from public.audit_logs
    where action = 'timetable.archived'
      and actor_id = '71000000-0000-4000-8000-000000000001'
      and entity_id = '78000000-0000-4000-8000-000000000001'),
  1,
  'Replacing a published timetable records the archived version in the audit log'
);

select * from finish();
rollback;

-- Keep the focused RLS diagnostics in the active CI test run.
