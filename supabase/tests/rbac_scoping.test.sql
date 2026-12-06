begin;

create extension if not exists pgtap with schema extensions;

select plan(37);

insert into auth.users (
  id, aud, role, email, encrypted_password, email_confirmed_at,
  raw_app_meta_data, raw_user_meta_data, created_at, updated_at
) values
  ('10000000-0000-4000-8000-000000000001', 'authenticated', 'authenticated', 'rep-a@class-clock.test', '', now(), '{}'::jsonb, '{}'::jsonb, now(), now()),
  ('10000000-0000-4000-8000-000000000002', 'authenticated', 'authenticated', 'student-a@class-clock.test', '', now(), '{}'::jsonb, '{}'::jsonb, now(), now()),
  ('10000000-0000-4000-8000-000000000003', 'authenticated', 'authenticated', 'admin-a@class-clock.test', '', now(), '{}'::jsonb, '{}'::jsonb, now(), now()),
  ('10000000-0000-4000-8000-000000000004', 'authenticated', 'authenticated', 'rep-b@class-clock.test', '', now(), '{}'::jsonb, '{}'::jsonb, now(), now()),
  ('10000000-0000-4000-8000-000000000005', 'authenticated', 'authenticated', 'student-b@class-clock.test', '', now(), '{}'::jsonb, '{}'::jsonb, now(), now()),
  ('10000000-0000-4000-8000-000000000006', 'authenticated', 'authenticated', 'rep-suspended@class-clock.test', '', now(), '{}'::jsonb, '{}'::jsonb, now(), now()),
  ('10000000-0000-4000-8000-000000000007', 'authenticated', 'authenticated', 'super-admin@class-clock.test', '', now(), '{}'::jsonb, '{}'::jsonb, now(), now());

insert into public.institutions (id, name, slug) values
  ('20000000-0000-4000-8000-000000000001', 'Test Institution A', 'test-institution-a'),
  ('20000000-0000-4000-8000-000000000002', 'Test Institution B', 'test-institution-b');

insert into public.platform_roles (user_id, role, granted_by) values
  ('10000000-0000-4000-8000-000000000007', 'super_admin', '10000000-0000-4000-8000-000000000003');

insert into public.institution_memberships (id, institution_id, user_id, role, status) values
  ('30000000-0000-4000-8000-000000000001', '20000000-0000-4000-8000-000000000001', '10000000-0000-4000-8000-000000000001', 'course_rep', 'active'),
  ('30000000-0000-4000-8000-000000000002', '20000000-0000-4000-8000-000000000001', '10000000-0000-4000-8000-000000000002', 'student', 'active'),
  ('30000000-0000-4000-8000-000000000003', '20000000-0000-4000-8000-000000000001', '10000000-0000-4000-8000-000000000003', 'admin', 'active'),
  ('30000000-0000-4000-8000-000000000004', '20000000-0000-4000-8000-000000000002', '10000000-0000-4000-8000-000000000004', 'course_rep', 'active'),
  ('30000000-0000-4000-8000-000000000005', '20000000-0000-4000-8000-000000000002', '10000000-0000-4000-8000-000000000005', 'student', 'active'),
  ('30000000-0000-4000-8000-000000000006', '20000000-0000-4000-8000-000000000001', '10000000-0000-4000-8000-000000000006', 'course_rep', 'suspended');

-- Institutional Student fixtures are marked verified by the test owner.
-- Unverified Student memberships are intentionally denied academic access.
update public.institution_memberships
set matric_number = case user_id
      when '10000000-0000-4000-8000-000000000002'::uuid then 'TEST-STUDENT-A'
      when '10000000-0000-4000-8000-000000000005'::uuid then 'TEST-STUDENT-B'
    end,
    matric_number_normalized = case user_id
      when '10000000-0000-4000-8000-000000000002'::uuid then 'TEST-STUDENT-A'
      when '10000000-0000-4000-8000-000000000005'::uuid then 'TEST-STUDENT-B'
    end,
    matric_verification_status = 'verified',
    matric_verified_at = now(),
    matric_verified_by = '10000000-0000-4000-8000-000000000003',
    matric_verification_method = 'institution_registry'
where user_id in (
  '10000000-0000-4000-8000-000000000002',
  '10000000-0000-4000-8000-000000000005'
);

insert into public.courses (id, institution_id, code, title, credit_units) values
  ('40000000-0000-4000-8000-000000000001', '20000000-0000-4000-8000-000000000001', 'CSC201', 'Data Structures', 3),
  ('40000000-0000-4000-8000-000000000002', '20000000-0000-4000-8000-000000000001', 'MTH201', 'Discrete Mathematics', 2),
  ('40000000-0000-4000-8000-000000000003', '20000000-0000-4000-8000-000000000002', 'CSC202', 'Algorithms', 3);

insert into public.classes (id, institution_id, course_id, name) values
  ('50000000-0000-4000-8000-000000000001', '20000000-0000-4000-8000-000000000001', '40000000-0000-4000-8000-000000000001', 'CSC201 A'),
  ('50000000-0000-4000-8000-000000000002', '20000000-0000-4000-8000-000000000001', '40000000-0000-4000-8000-000000000002', 'MTH201 A'),
  ('50000000-0000-4000-8000-000000000003', '20000000-0000-4000-8000-000000000002', '40000000-0000-4000-8000-000000000003', 'CSC202 B');

insert into public.enrollments (class_id, institution_id, student_id) values
  ('50000000-0000-4000-8000-000000000001', '20000000-0000-4000-8000-000000000001', '10000000-0000-4000-8000-000000000002'),
  ('50000000-0000-4000-8000-000000000003', '20000000-0000-4000-8000-000000000002', '10000000-0000-4000-8000-000000000005');

insert into public.course_rep_assignments (
  institution_id, class_id, course_rep_user_id, assigned_by
) values
  ('20000000-0000-4000-8000-000000000001', '50000000-0000-4000-8000-000000000001', '10000000-0000-4000-8000-000000000001', '10000000-0000-4000-8000-000000000003'),
  ('20000000-0000-4000-8000-000000000002', '50000000-0000-4000-8000-000000000003', '10000000-0000-4000-8000-000000000004', '10000000-0000-4000-8000-000000000004'),
  ('20000000-0000-4000-8000-000000000001', '50000000-0000-4000-8000-000000000002', '10000000-0000-4000-8000-000000000006', '10000000-0000-4000-8000-000000000003');

insert into public.timetables (id, institution_id, title, status) values
  ('60000000-0000-4000-8000-000000000001', '20000000-0000-4000-8000-000000000001', 'Published A', 'published');
insert into public.timetable_entries (
  timetable_id, class_id, institution_id, day_of_week, starts_at, ends_at
) values
  ('60000000-0000-4000-8000-000000000001', '50000000-0000-4000-8000-000000000001', '20000000-0000-4000-8000-000000000001', 1, '08:00', '10:00'),
  ('60000000-0000-4000-8000-000000000001', '50000000-0000-4000-8000-000000000002', '20000000-0000-4000-8000-000000000001', 2, '10:00', '12:00');

insert into public.student_workspace_data (user_id, workspace_data)
values (
  '10000000-0000-4000-8000-000000000002',
  '{"courses":[],"sessions":[],"tasks":[],"attendance":[],"exams":[],"habits":[]}'::jsonb
);

set local role authenticated;
set local request.jwt.claim.sub = '10000000-0000-4000-8000-000000000001';

select is((select count(*)::int from public.courses), 1, 'Course Representative sees only the assigned course');
select is((select count(*)::int from public.classes), 1, 'Course Representative sees only the assigned class');
select is((select count(*)::int from public.timetable_entries), 1, 'Course Representative sees only timetable entries for assigned classes');
select is((select count(*)::int from public.courses where institution_id = '20000000-0000-4000-8000-000000000002'), 0, 'Course Representative cannot read another institution');
select is((select count(*)::int from public.student_workspace_data), 0, 'Course Representative cannot read another user workspace');
select lives_ok(
  $$insert into public.student_workspace_data (user_id, workspace_data)
    values ('10000000-0000-4000-8000-000000000001', '{"courses":[],"sessions":[],"tasks":[],"attendance":[],"exams":[],"habits":[]}'::jsonb)$$,
  'Course Representative can create their own private workspace'
);
select throws_ok(
  $test$insert into public.student_workspace_data (user_id, workspace_data)
    values ('10000000-0000-4000-8000-000000000005', '{"courses":[],"sessions":[],"tasks":[],"attendance":[],"exams":[],"habits":[]}'::jsonb)$test$,
  '42501', null, 'Course Representative cannot create another user workspace'
);
select throws_ok(
  $test$insert into public.course_rep_assignments (institution_id, class_id, course_rep_user_id, assigned_by)
    values ('20000000-0000-4000-8000-000000000001', '50000000-0000-4000-8000-000000000001', '10000000-0000-4000-8000-000000000001', '10000000-0000-4000-8000-000000000001')$test$,
  '42501', null, 'Course Representative cannot assign themselves to another class'
);

set local request.jwt.claim.sub = '10000000-0000-4000-8000-000000000002';
select is((select count(*)::int from public.courses), 1, 'Student sees only the course for their active enrollment');
select is((select count(*)::int from public.classes), 1, 'Student sees only their enrolled class');
select is((select count(*)::int from public.course_rep_assignments), 0, 'Student cannot inspect Course Representative assignments');
select is((select count(*)::int from public.student_workspace_data), 1, 'Student sees only their own workspace row');

set local request.jwt.claim.sub = '10000000-0000-4000-8000-000000000003';
set local request.jwt.claims = '{"sub":"10000000-0000-4000-8000-000000000003","role":"authenticated","aal":"aal2"}';
select lives_ok(
  $dup$insert into public.course_rep_assignments (institution_id, class_id, course_rep_user_id, assigned_by)
    values ('20000000-0000-4000-8000-000000000001', '50000000-0000-4000-8000-000000000002', '10000000-0000-4000-8000-000000000001', '10000000-0000-4000-8000-000000000003')$dup$,
  'Institution Admin can assign an active Course Representative within their institution'
);
select is(
  (select count(*)::int from public.audit_logs
    where action = 'course_rep_assignment.created'
      and actor_id = '10000000-0000-4000-8000-000000000003'
      and details->>'class_id' = '50000000-0000-4000-8000-000000000002'),
  1,
  'Course Representative assignment creation is audit-logged with the verified actor'
);
select throws_ok(
  $test$insert into public.institution_memberships (institution_id, user_id, role)
    values ('20000000-0000-4000-8000-000000000001', '10000000-0000-4000-8000-000000000005', 'admin')$test$,
  '42501', null, 'Institution Admin cannot grant another Admin role'
);
select throws_ok(
  $test$insert into public.platform_roles (user_id, role, granted_by)
    values ('10000000-0000-4000-8000-000000000005', 'super_admin', '10000000-0000-4000-8000-000000000003')$test$,
  '42501', null, 'Institution Admin cannot grant Super Admin privileges'
);
select lives_ok(
  $test$do $block$
  declare affected_rows integer;
  begin
    update public.institution_memberships set status = 'suspended'
    where institution_id = '20000000-0000-4000-8000-000000000002'
      and user_id = '10000000-0000-4000-8000-000000000004';
    get diagnostics affected_rows = row_count;
    if affected_rows <> 0 then
      raise exception 'cross-institution membership update unexpectedly changed rows';
    end if;
  end;
  $block$;$test$,
  'Institution Admin cannot modify a membership in another institution'
);
select throws_ok(
  $$update public.institution_memberships set status = 'suspended'
    where institution_id = '20000000-0000-4000-8000-000000000001'
      and user_id = '10000000-0000-4000-8000-000000000003'$$,
  '42501', null, 'Institution Admin cannot modify their own membership'
);
select throws_ok(
  $$update public.institution_memberships set user_id = '10000000-0000-4000-8000-000000000005'
    where institution_id = '20000000-0000-4000-8000-000000000001'
      and user_id = '10000000-0000-4000-8000-000000000002'$$,
  '42501', null, 'Institution Admin cannot reassign another user membership identity'
);
select throws_ok(
  $dup$insert into public.course_rep_assignments (institution_id, class_id, course_rep_user_id, assigned_by)
    values ('20000000-0000-4000-8000-000000000001', '50000000-0000-4000-8000-000000000001', '10000000-0000-4000-8000-000000000005', '10000000-0000-4000-8000-000000000003')$dup$,
  '42501', null, 'Institution Admin cannot assign a Student as Course Representative'
);
select throws_ok(
  $dup$insert into public.course_rep_assignments (institution_id, class_id, course_rep_user_id, assigned_by)
    values ('20000000-0000-4000-8000-000000000002', '50000000-0000-4000-8000-000000000003', '10000000-0000-4000-8000-000000000004', '10000000-0000-4000-8000-000000000003')$dup$,
  '42501', null, 'Institution Admin cannot assign a Course Representative across institutions'
);


-- Revocation is a timestamped update. It works even if the representative
-- membership has already been suspended, and it removes the former class scope.
set local request.jwt.claim.sub = '10000000-0000-4000-8000-000000000003';
set local request.jwt.claims = '{"sub":"10000000-0000-4000-8000-000000000003","role":"authenticated","aal":"aal2"}';
select lives_ok(
  $revoke$update public.course_rep_assignments
    set revoked_at = now()
    where institution_id = '20000000-0000-4000-8000-000000000001'
      and class_id = '50000000-0000-4000-8000-000000000001'
      and course_rep_user_id = '10000000-0000-4000-8000-000000000001'
      and revoked_at is null$revoke$,
  'Institution Admin can revoke an active Course Representative assignment'
);
select is(
  (select count(*)::int from public.audit_logs
    where action = 'course_rep_assignment.revoked'
      and actor_id = '10000000-0000-4000-8000-000000000003'
      and details->>'class_id' = '50000000-0000-4000-8000-000000000001'),
  1,
  'Course Representative revocation is audit-logged with the verified actor'
);

select is(
  (select revoked_by::text from public.course_rep_assignments
    where institution_id = '20000000-0000-4000-8000-000000000001'
      and class_id = '50000000-0000-4000-8000-000000000001'
      and course_rep_user_id = '10000000-0000-4000-8000-000000000001'),
  '10000000-0000-4000-8000-000000000003',
  'Revocation records the verified administrator actor'
);

set local request.jwt.claim.sub = '10000000-0000-4000-8000-000000000001';
select is(
  (select count(*)::int from public.classes where id = '50000000-0000-4000-8000-000000000001'),
  0,
  'Revoked Course Representative loses access to the former class'
);

set local request.jwt.claim.sub = '10000000-0000-4000-8000-000000000003';
set local request.jwt.claims = '{"sub":"10000000-0000-4000-8000-000000000003","role":"authenticated","aal":"aal2"}';
select lives_ok(
  $revoke$update public.course_rep_assignments
    set revoked_at = now()
    where institution_id = '20000000-0000-4000-8000-000000000001'
      and class_id = '50000000-0000-4000-8000-000000000002'
      and course_rep_user_id = '10000000-0000-4000-8000-000000000006'
      and revoked_at is null$revoke$,
  'Institution Admin can revoke an assignment after the representative membership is suspended'
);
select throws_ok(
  $delete$delete from public.course_rep_assignments
    where institution_id = '20000000-0000-4000-8000-000000000002'
      and class_id = '50000000-0000-4000-8000-000000000003'
      and course_rep_user_id = '10000000-0000-4000-8000-000000000004'$delete$,
  '42501', null, 'Authenticated administrator cannot delete assignment history'
);

set local request.jwt.claim.sub = '10000000-0000-4000-8000-000000000006';
select is((select count(*)::int from public.classes), 0, 'Suspended Course Representative has no assigned class access');


set local request.jwt.claim.sub = '10000000-0000-4000-8000-000000000007';
set local request.jwt.claims = '{"sub":"10000000-0000-4000-8000-000000000007","role":"authenticated","aal":"aal1"}';
select ok(not private.is_super_admin(), 'Super Admin cannot exercise platform privileges at AAL1');
select is((select count(*)::int from public.platform_roles where user_id = '10000000-0000-4000-8000-000000000007'), 1, 'Super Admin can inspect only their own role row before MFA enrollment');
select is((select count(*)::int from public.platform_roles where user_id = '10000000-0000-4000-8000-000000000003'), 0, 'Super Admin at AAL1 cannot inspect another user platform role');

set local request.jwt.claims = '{"sub":"10000000-0000-4000-8000-000000000007","role":"authenticated","aal":"aal2"}';
select ok(private.is_super_admin(), 'Existing Super Admin role retains platform privileges at AAL2');
select is((select count(*)::int from public.institutions), 2,
  'Super Admin at AAL2 retains platform-wide institution visibility');

set local request.jwt.claim.sub = '10000000-0000-4000-8000-000000000003';
set local request.jwt.claims = '{"sub":"10000000-0000-4000-8000-000000000003","role":"authenticated","aal":"aal2"}';
select throws_ok(
  $dup$insert into public.course_rep_assignments (institution_id, class_id, course_rep_user_id, assigned_by)
    values ('20000000-0000-4000-8000-000000000001', '50000000-0000-4000-8000-000000000002', '10000000-0000-4000-8000-000000000001', '10000000-0000-4000-8000-000000000003')$dup$,
  '23505', null, 'Admin cannot create a duplicate active assignment'
);
select throws_ok(
  $$update public.course_rep_assignments
    set course_rep_user_id = '10000000-0000-4000-8000-000000000004'
    where institution_id = '20000000-0000-4000-8000-000000000001'
      and class_id = '50000000-0000-4000-8000-000000000001'
      and course_rep_user_id = '10000000-0000-4000-8000-000000000001'$$,
  '42501', null, 'Admin cannot rewrite the identity or class of an assignment after creation'
);
select ok(
  not has_table_privilege('authenticated', 'public.audit_logs', 'UPDATE'),
  'Authenticated administrators have no direct UPDATE privilege on audit history'
);
select ok(
  not has_table_privilege('authenticated', 'public.audit_logs', 'DELETE'),
  'Authenticated administrators have no direct DELETE privilege on audit history'
);


select * from finish();
rollback;
