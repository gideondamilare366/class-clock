begin;

select plan(95);

insert into auth.users (
  id, aud, role, email, encrypted_password, email_confirmed_at, raw_user_meta_data
) values
  ('b1000000-0000-4000-8000-000000000001', 'authenticated', 'authenticated', 'superadmin-scope@classclock.test', crypt('test-password', gen_salt('bf')), now(), '{"full_name":"Platform Super Admin"}'),
  ('b1000000-0000-4000-8000-000000000002', 'authenticated', 'authenticated', 'admin-a@classclock.test', crypt('test-password', gen_salt('bf')), now(), '{"full_name":"Institution Admin A"}'),
  ('b1000000-0000-4000-8000-000000000003', 'authenticated', 'authenticated', 'student-a@classclock.test', crypt('test-password', gen_salt('bf')), now(), '{"full_name":"Student A"}'),
  ('b1000000-0000-4000-8000-000000000004', 'authenticated', 'authenticated', 'course-rep-a@classclock.test', crypt('test-password', gen_salt('bf')), now(), '{"full_name":"Course Rep A"}'),
  ('b1000000-0000-4000-8000-000000000005', 'authenticated', 'authenticated', 'admin-b@classclock.test', crypt('test-password', gen_salt('bf')), now(), '{"full_name":"Institution Admin B"}'),
  ('b1000000-0000-4000-8000-000000000006', 'authenticated', 'authenticated', 'student-b@classclock.test', crypt('test-password', gen_salt('bf')), now(), '{"full_name":"Student B"}'),
  ('b1000000-0000-4000-8000-000000000007', 'authenticated', 'authenticated', 'new-admin@classclock.test', crypt('test-password', gen_salt('bf')), now(), '{"full_name":"New Institution Admin"}'),
  ('b1000000-0000-4000-8000-000000000008', 'authenticated', 'authenticated', 'new-student@classclock.test', crypt('test-password', gen_salt('bf')), now(), '{"full_name":"New Student"}');

insert into public.institutions (id, name, slug)
values
  ('b2000000-0000-4000-8000-000000000001', 'Scope Test Institution A', 'scope-test-a'),
  ('b2000000-0000-4000-8000-000000000002', 'Scope Test Institution B', 'scope-test-b');

insert into public.departments (id, institution_id, name, code)
values
  ('b3000000-0000-4000-8000-000000000001', 'b2000000-0000-4000-8000-000000000001', 'Computer Science A', 'CSA'),
  ('b3000000-0000-4000-8000-000000000002', 'b2000000-0000-4000-8000-000000000002', 'Computer Science B', 'CSB');

insert into public.academic_sessions (id, institution_id, name, starts_on, ends_on, is_current)
values
  ('b4000000-0000-4000-8000-000000000001', 'b2000000-0000-4000-8000-000000000001', '2026/2027', '2026-09-01', '2027-06-30', true),
  ('b4000000-0000-4000-8000-000000000002', 'b2000000-0000-4000-8000-000000000002', '2026/2027', '2026-09-01', '2027-06-30', true);

insert into public.institution_memberships (
  institution_id, user_id, role, status, department_id, academic_level
) values
  ('b2000000-0000-4000-8000-000000000001', 'b1000000-0000-4000-8000-000000000002', 'admin', 'active', null, null),
  ('b2000000-0000-4000-8000-000000000001', 'b1000000-0000-4000-8000-000000000003', 'student', 'active', 'b3000000-0000-4000-8000-000000000001', '200'),
  ('b2000000-0000-4000-8000-000000000001', 'b1000000-0000-4000-8000-000000000004', 'course_rep', 'active', 'b3000000-0000-4000-8000-000000000001', '200'),
  ('b2000000-0000-4000-8000-000000000002', 'b1000000-0000-4000-8000-000000000005', 'admin', 'active', null, null),
  ('b2000000-0000-4000-8000-000000000002', 'b1000000-0000-4000-8000-000000000006', 'student', 'active', 'b3000000-0000-4000-8000-000000000002', '100'),
  ('b2000000-0000-4000-8000-000000000002', 'b1000000-0000-4000-8000-000000000002', 'student', 'active', 'b3000000-0000-4000-8000-000000000002', '100');

insert into public.platform_roles (user_id, role, granted_by)
values ('b1000000-0000-4000-8000-000000000001', 'super_admin', 'b1000000-0000-4000-8000-000000000002');

-- Simulate a legacy/misconfigured overlapping membership: the platform role
-- must still never inherit institution-operational authority.
insert into public.institution_memberships (institution_id, user_id, role, status)
values ('b2000000-0000-4000-8000-000000000001', 'b1000000-0000-4000-8000-000000000001', 'admin', 'active');

insert into public.institution_memberships (
  id, institution_id, user_id, role, status, department_id, academic_level,
  matric_number
) values (
  'b4500000-0000-4000-8000-000000000001',
  'b2000000-0000-4000-8000-000000000002',
  'b1000000-0000-4000-8000-000000000001',
  'student',
  'active',
  'b3000000-0000-4000-8000-000000000002',
  '100',
  'SUPERADMIN-SCOPE'
);

insert into public.courses (id, institution_id, department_id, code, title, status)
values
  ('b5000000-0000-4000-8000-000000000001', 'b2000000-0000-4000-8000-000000000001', 'b3000000-0000-4000-8000-000000000001', 'CSC201', 'Computer Science A', 'active'),
  ('b5000000-0000-4000-8000-000000000002', 'b2000000-0000-4000-8000-000000000002', 'b3000000-0000-4000-8000-000000000002', 'CSC101', 'Computer Science B', 'active');

insert into public.classes (
  id, institution_id, course_id, academic_session_id, department_id,
  name, academic_level, status, created_by
) values
  ('b6000000-0000-4000-8000-000000000001', 'b2000000-0000-4000-8000-000000000001', 'b5000000-0000-4000-8000-000000000001', 'b4000000-0000-4000-8000-000000000001', 'b3000000-0000-4000-8000-000000000001', 'CSC201 A', '200', 'active', 'b1000000-0000-4000-8000-000000000002'),
  ('b6000000-0000-4000-8000-000000000002', 'b2000000-0000-4000-8000-000000000002', 'b5000000-0000-4000-8000-000000000002', 'b4000000-0000-4000-8000-000000000002', 'b3000000-0000-4000-8000-000000000002', 'CSC101 B', '100', 'active', 'b1000000-0000-4000-8000-000000000005');

insert into public.enrollments (id, class_id, institution_id, student_id, status)
values
  ('b7000000-0000-4000-8000-000000000001', 'b6000000-0000-4000-8000-000000000001', 'b2000000-0000-4000-8000-000000000001', 'b1000000-0000-4000-8000-000000000003', 'active'),
  ('b7000000-0000-4000-8000-000000000002', 'b6000000-0000-4000-8000-000000000002', 'b2000000-0000-4000-8000-000000000002', 'b1000000-0000-4000-8000-000000000006', 'active'),
  ('b7000000-0000-4000-8000-000000000003', 'b6000000-0000-4000-8000-000000000002', 'b2000000-0000-4000-8000-000000000002', 'b1000000-0000-4000-8000-000000000001', 'active');

insert into public.timetables (
  id, institution_id, title, academic_session_id, department_id,
  status, uploaded_by, published_by, published_at
) values
  ('b8000000-0000-4000-8000-000000000001', 'b2000000-0000-4000-8000-000000000001', 'Published timetable A', 'b4000000-0000-4000-8000-000000000001', 'b3000000-0000-4000-8000-000000000001', 'published', 'b1000000-0000-4000-8000-000000000002', 'b1000000-0000-4000-8000-000000000002', now()),
  ('b8000000-0000-4000-8000-000000000002', 'b2000000-0000-4000-8000-000000000002', 'Published timetable B', 'b4000000-0000-4000-8000-000000000002', 'b3000000-0000-4000-8000-000000000002', 'published', 'b1000000-0000-4000-8000-000000000005', 'b1000000-0000-4000-8000-000000000005', now());

insert into public.timetable_entries (
  id, timetable_id, class_id, institution_id, day_of_week, starts_at, ends_at
) values
  ('b9000000-0000-4000-8000-000000000001', 'b8000000-0000-4000-8000-000000000001', 'b6000000-0000-4000-8000-000000000001', 'b2000000-0000-4000-8000-000000000001', 1, '09:00', '10:00'),
  ('b9000000-0000-4000-8000-000000000002', 'b8000000-0000-4000-8000-000000000002', 'b6000000-0000-4000-8000-000000000002', 'b2000000-0000-4000-8000-000000000002', 1, '10:00', '11:00');

insert into public.course_rep_assignments (
  id, institution_id, class_id, course_rep_user_id, assigned_by
) values (
  'ba000000-0000-4000-8000-000000000001',
  'b2000000-0000-4000-8000-000000000001',
  'b6000000-0000-4000-8000-000000000001',
  'b1000000-0000-4000-8000-000000000004',
  'b1000000-0000-4000-8000-000000000002'
);

insert into public.keynotes (
  id, institution_id, class_id, title, content, status, author_id, published_at
) values (
  'bb000000-0000-4000-8000-000000000001',
  'b2000000-0000-4000-8000-000000000001',
  'b6000000-0000-4000-8000-000000000001',
  'Test class keynote',
  'Test keynote content',
  'published',
  'b1000000-0000-4000-8000-000000000002',
  now()
);

insert into public.keynotes (
  id, institution_id, class_id, title, content, status, author_id, published_at
) values (
  'bb000000-0000-4000-8000-000000000002',
  'b2000000-0000-4000-8000-000000000001',
  null,
  'Test institution-wide keynote',
  'Institution-wide test content',
  'published',
  'b1000000-0000-4000-8000-000000000002',
  now()
);

insert into public.student_workspace_data (user_id, workspace_data)
values
  ('b1000000-0000-4000-8000-000000000003', '{"courses":[{"title":"Private Student A data"}]}'::jsonb),
  ('b1000000-0000-4000-8000-000000000001', '{"courses":[{"title":"Private overlapping Super Admin data"}]}'::jsonb);

insert into public.audit_logs (institution_id, actor_id, action, entity_type, entity_id, details)
values
  ('b2000000-0000-4000-8000-000000000001', 'b1000000-0000-4000-8000-000000000002', 'student_matric_verified', 'institution_membership', 'b1000000-0000-4000-8000-000000000003', '{"student_email":"student-a@classclock.test","matric_number":"PRIVATE-MATRIC-001"}'::jsonb),
  ('b2000000-0000-4000-8000-000000000001', 'b1000000-0000-4000-8000-000000000003', 'student_workspace_updated', 'student_workspace', 'b1000000-0000-4000-8000-000000000003', '{"private_note":"Student private payload"}'::jsonb),
  ('b2000000-0000-4000-8000-000000000002', 'b1000000-0000-4000-8000-000000000002', 'student_workspace_updated', 'student_workspace', 'b1000000-0000-4000-8000-000000000002', '{"private_note":"Cross-institution Student payload"}'::jsonb),
  (null, null, 'reminder_dispatch_completed', 'scheduled_job', null, '{"job":"class-reminders"}'::jsonb);

-- Super Admin: platform governance only, not institution operational access.
set local role authenticated;
set local request.jwt.claim.sub = 'b1000000-0000-4000-8000-000000000001';
set local request.jwt.claims = '{"sub":"b1000000-0000-4000-8000-000000000001","role":"authenticated","aal":"aal2"}';

select ok(private.is_super_admin(), 'Super Admin platform role is recognized at AAL2');
select ok(not private.is_institution_admin('b2000000-0000-4000-8000-000000000001'), 'Super Admin does not inherit Institution Admin authority');
select ok(not private.is_institution_admin_text('b2000000-0000-4000-8000-000000000001'), 'Super Admin does not inherit storage Admin authority');
select is((select count(*)::int from public.institution_memberships where user_id = 'b1000000-0000-4000-8000-000000000001'), 2, 'Super Admin can see their own memberships without gaining operational authority');
select is((select count(*)::int from public.institution_memberships where user_id = 'b1000000-0000-4000-8000-000000000006'), 0, 'Super Admin cannot read another Student membership even in a second institution');
select is((select count(*)::int from public.profiles where id = 'b1000000-0000-4000-8000-000000000006'), 0, 'Super Admin cannot read a Student profile in a second institution');
select ok(not private.is_institution_member('b2000000-0000-4000-8000-000000000001'), 'Super Admin is not an institution member for operational content');
select ok(not private.is_institution_member_text('b2000000-0000-4000-8000-000000000001'), 'Super Admin cannot access institution-wide private storage');
select ok(not private.is_enrolled_in_class('b2000000-0000-4000-8000-000000000002', 'b6000000-0000-4000-8000-000000000002'), 'Super Admin student membership cannot unlock class enrolment access');
select ok(not private.is_assigned_course_rep('b2000000-0000-4000-8000-000000000001', 'b6000000-0000-4000-8000-000000000001'), 'Super Admin cannot act through Course Representative access');
select ok(not private.can_use_student_workspace(), 'Super Admin cannot enter the Student workspace through overlapping memberships');
select ok(not private.can_view_timetable('b8000000-0000-4000-8000-000000000002', 'b2000000-0000-4000-8000-000000000002'), 'Super Admin cannot view timetable through overlapping Student membership');
select ok(not private.can_view_class_for_timetable('b6000000-0000-4000-8000-000000000001'), 'Overlapping Super Admin membership still cannot expose classes');
select ok(not private.can_view_timetable_entry('b8000000-0000-4000-8000-000000000001', 'b6000000-0000-4000-8000-000000000001', 'b2000000-0000-4000-8000-000000000001'), 'Overlapping Super Admin membership still cannot expose timetable entries');

select is((select count(*)::int from public.institution_memberships where user_id = 'b1000000-0000-4000-8000-000000000003'), 0, 'Super Admin cannot read Student membership records');
select is((select count(*)::int from public.institution_memberships where user_id = 'b1000000-0000-4000-8000-000000000002'), 1, 'Super Admin can read an Institution Admin membership');
select is((select count(*)::int from public.profiles where id = 'b1000000-0000-4000-8000-000000000003'), 0, 'Super Admin cannot read Student profiles');
select is((select count(*)::int from public.profiles where id = 'b1000000-0000-4000-8000-000000000002'), 1, 'Super Admin can read Institution Admin profiles');

select is((select count(*)::int from public.institutions), 2, 'Super Admin can read the institution registry');
select is((select count(*)::int from public.departments), 2, 'Super Admin can read non-private department registry metadata');
select is((select count(*)::int from public.courses), 0, 'Super Admin cannot read institution course catalogues');
select is((select count(*)::int from public.classes), 0, 'Super Admin cannot read institution classes');
select is((select count(*)::int from public.timetables), 0, 'Super Admin cannot read operational timetables');
select is((select count(*)::int from public.timetable_entries), 0, 'Super Admin cannot read timetable entries');
select is((select count(*)::int from public.enrollments), 0, 'Super Admin cannot read Student enrolments');
select is((select count(*)::int from public.course_rep_assignments), 0, 'Super Admin cannot read Course Representative assignments');
select is((select count(*)::int from public.keynotes), 0, 'Super Admin cannot read class-specific or institution-wide academic materials');
select is((select count(*)::int from public.student_workspace_data), 0, 'Super Admin cannot read private Student workspace data');
select is((select count(*)::int from public.platform_roles where user_id = 'b1000000-0000-4000-8000-000000000001'), 1, 'Super Admin can read their own platform role for MFA');
select is((select count(*)::int from public.audit_logs), 0, 'Super Admin cannot read raw audit events containing Student identifiers');
select is((select count(*)::int from public.super_admin_audit_summary), 2, 'Super Admin receives only redacted Admin and system audit events');
select is((select count(*)::int from public.super_admin_audit_summary where action = 'student_matric_verified' and actor_name = 'Institution Admin A'), 1, 'Super Admin can audit Admin verification actions without Student details');
select is((select count(*)::int from public.super_admin_audit_summary where actor_name = 'Student A'), 0, 'Super Admin audit summary excludes Student actor identities');
select is((select count(*)::int from public.super_admin_audit_summary where institution_id = 'b2000000-0000-4000-8000-000000000002' and actor_name = 'Institution Admin A'), 0, 'Admin privileges in Institution A do not expose Student activity in Institution B');
select is((select count(*)::int from information_schema.columns where table_schema = 'public' and table_name = 'super_admin_audit_summary' and column_name in ('entity_id', 'details')), 0, 'Super Admin audit view exposes neither entity IDs nor details payloads');
select ok(
  exists (
    select 1
    from pg_class c
    join pg_namespace n on n.oid = c.relnamespace
    where n.nspname = 'public'
      and c.relname = 'super_admin_audit_summary'
      and coalesce(c.reloptions, array[]::text[]) @> array['security_invoker=true']
  ),
  'Super Admin audit summary view uses invoker security'
);
select ok(
  exists (
    select 1
    from pg_proc p
    join pg_namespace n on n.oid = p.pronamespace
    where n.nspname = 'private'
      and p.proname = 'get_super_admin_audit_summary'
      and p.prosecdef
      and coalesce(p.proconfig, array[]::text[]) @> array['search_path=""']
  )
  and has_function_privilege('authenticated', 'private.get_super_admin_audit_summary()', 'EXECUTE')
  and not has_function_privilege('anon', 'private.get_super_admin_audit_summary()', 'EXECUTE'),
  'redacted audit helper is pinned, non-public and restricted to authenticated callers'
);

select lives_ok(
  $sql$update public.institution_memberships set status = 'suspended' where user_id = 'b1000000-0000-4000-8000-000000000001' and institution_id = 'b2000000-0000-4000-8000-000000000001'$sql$,
  'Super Admin self-update is blocked by row-level security'
);
select is((select status from public.institution_memberships where user_id = 'b1000000-0000-4000-8000-000000000001' and institution_id = 'b2000000-0000-4000-8000-000000000001'), 'active', 'Super Admin overlapping membership remains unchanged');

select lives_ok(
  $sql$update public.institution_memberships set status = 'suspended' where user_id = 'b1000000-0000-4000-8000-000000000003' and institution_id = 'b2000000-0000-4000-8000-000000000001'$sql$,
  'Super Admin update against a Student membership affects no rows'
);
reset role;
select is((select status from public.institution_memberships where user_id = 'b1000000-0000-4000-8000-000000000003' and institution_id = 'b2000000-0000-4000-8000-000000000001'), 'active', 'Student membership remains unchanged after Super Admin update attempt');
set local role authenticated;
set local request.jwt.claim.sub = 'b1000000-0000-4000-8000-000000000001';
set local request.jwt.claims = '{"sub":"b1000000-0000-4000-8000-000000000001","role":"authenticated","aal":"aal2"}';

select lives_ok(
  $sql$update public.institution_memberships set status = 'suspended' where user_id = 'b1000000-0000-4000-8000-000000000005' and institution_id = 'b2000000-0000-4000-8000-000000000002'$sql$,
  'Super Admin can suspend an Institution Admin account'
);
select is((select count(*)::int from public.institution_memberships where user_id = 'b1000000-0000-4000-8000-000000000005'), 1, 'Suspended Admin membership remains visible for governance history');
select is((select count(*)::int from public.profiles where id = 'b1000000-0000-4000-8000-000000000005'), 1, 'Suspended Admin profile remains visible for account management');

select throws_ok(
  $sql$delete from public.institution_memberships where user_id = 'b1000000-0000-4000-8000-000000000002' and institution_id = 'b2000000-0000-4000-8000-000000000001'$sql$,
  '42501', null, 'Super Admin cannot hard-delete membership history'
);

select throws_ok(
  $sql$insert into public.course_rep_assignments (institution_id, class_id, course_rep_user_id, assigned_by) values ('b2000000-0000-4000-8000-000000000001', 'b6000000-0000-4000-8000-000000000001', 'b1000000-0000-4000-8000-000000000004', 'b1000000-0000-4000-8000-000000000001')$sql$,
  '42501', null, 'Super Admin cannot assign Course Representatives'
);

select lives_ok(
  $sql$insert into public.institution_memberships (institution_id, user_id, role, status) values ('b2000000-0000-4000-8000-000000000001', 'b1000000-0000-4000-8000-000000000007', 'admin', 'active')$sql$,
  'Super Admin can create an Institution Admin membership for another user'
);
select is((select count(*)::int from public.institution_memberships where user_id = 'b1000000-0000-4000-8000-000000000007'), 1, 'New Admin membership is visible to governance');

select throws_ok(
  $sql$insert into public.institution_memberships (institution_id, user_id, role, status) values ('b2000000-0000-4000-8000-000000000001', 'b1000000-0000-4000-8000-000000000008', 'student', 'active')$sql$,
  '42501', null, 'Super Admin cannot create Student memberships'
);

-- A Super Admin account without an AAL2 session must still be excluded from
-- operational data, while retaining access to its own platform role for MFA.
set local request.jwt.claims = '{"sub":"b1000000-0000-4000-8000-000000000001","role":"authenticated","aal":"aal1"}';
select ok(private.has_super_admin_role(), 'Super Admin identity is recognized independently of AAL');
select ok(not private.is_super_admin(), 'Governance operations require AAL2');
select is((select count(*)::int from public.institution_memberships where user_id = 'b1000000-0000-4000-8000-000000000002'), 0, 'Super Admin without AAL2 cannot inspect Admin memberships');
select is((select count(*)::int from public.profiles where id = 'b1000000-0000-4000-8000-000000000002'), 0, 'Super Admin without AAL2 cannot inspect Admin profiles');
select is((select count(*)::int from public.institutions), 0, 'Super Admin without AAL2 cannot access governance registry');
select is((select count(*)::int from public.courses), 0, 'Super Admin without AAL2 cannot access academic operations');
select is((select count(*)::int from public.student_workspace_data), 0, 'Super Admin without AAL2 cannot access private Student workspaces');
select is((select count(*)::int from public.platform_roles where user_id = 'b1000000-0000-4000-8000-000000000001'), 1, 'Super Admin can still read their own platform role to complete MFA');
select is((select count(*)::int from public.super_admin_audit_summary), 0, 'Super Admin audit summary is unavailable without AAL2');

reset role;

-- Institution Admin: access is limited to the institution with an active Admin membership.
set local role authenticated;
set local request.jwt.claim.sub = 'b1000000-0000-4000-8000-000000000002';
set local request.jwt.claims = '{"sub":"b1000000-0000-4000-8000-000000000002","role":"authenticated","aal":"aal2"}';

select ok(private.is_institution_admin('b2000000-0000-4000-8000-000000000001'), 'Institution Admin has AAL2 access to their own institution');
select ok(not private.is_institution_admin('b2000000-0000-4000-8000-000000000002'), 'Institution Admin cannot cross institution boundaries');
select ok(private.is_institution_admin_text('b2000000-0000-4000-8000-000000000001'), 'Institution Admin storage scope is institution-bound');

select is((select count(*)::int from public.institution_memberships where user_id = 'b1000000-0000-4000-8000-000000000003'), 1, 'Institution Admin can read Student membership in their institution');
select is((select count(*)::int from public.institution_memberships where user_id = 'b1000000-0000-4000-8000-000000000006'), 0, 'Institution Admin cannot read Student membership in another institution');
select is((select count(*)::int from public.profiles where id = 'b1000000-0000-4000-8000-000000000003'), 1, 'Institution Admin can read Student profile in their institution');
select is((select count(*)::int from public.profiles where id = 'b1000000-0000-4000-8000-000000000006'), 0, 'Institution Admin cannot read Student profile in another institution');

select is((select count(*)::int from public.courses), 1, 'Institution Admin can read their own course catalogue');
select is((select count(*)::int from public.classes), 1, 'Institution Admin can read their own classes');
select is((select count(*)::int from public.timetables), 1, 'Institution Admin can read their own timetables');
select is((select count(*)::int from public.timetable_entries), 1, 'Institution Admin can read their own timetable entries');
select is((select count(*)::int from public.enrollments), 1, 'Institution Admin can read enrolments in their institution');
select is((select count(*)::int from public.course_rep_assignments), 1, 'Institution Admin can read Course Representative assignments');
select is((select count(*)::int from public.keynotes), 2, 'Institution Admin can read class and institution-wide academic materials');
select is((select count(*)::int from public.audit_logs where institution_id = 'b2000000-0000-4000-8000-000000000001'), 2, 'Institution Admin can read full audit events for their own institution');
select is((select count(*)::int from public.super_admin_audit_summary), 0, 'Institution Admin cannot access the Super Admin governance audit view');

reset role;

-- Unverified Student: own identity only; no institution academic data.
set local role authenticated;
set local request.jwt.claim.sub = 'b1000000-0000-4000-8000-000000000003';
set local request.jwt.claims = '{"sub":"b1000000-0000-4000-8000-000000000003","role":"authenticated","aal":"aal1"}';

select is((select count(*)::int from public.institution_memberships where user_id = 'b1000000-0000-4000-8000-000000000003'), 1, 'Student can read their own membership status');
select is((select count(*)::int from public.institution_memberships where user_id = 'b1000000-0000-4000-8000-000000000006'), 0, 'Student cannot read another Student membership');
select is((select count(*)::int from public.profiles where id = 'b1000000-0000-4000-8000-000000000003'), 1, 'Student can read their own profile');
select is((select count(*)::int from public.profiles where id = 'b1000000-0000-4000-8000-000000000002'), 0, 'Student cannot read Institution Admin profile');

select is((select count(*)::int from public.courses), 0, 'Unverified Student cannot read course catalogue');
select is((select count(*)::int from public.classes), 0, 'Unverified Student cannot read class records');
select is((select count(*)::int from public.timetables), 0, 'Unverified Student cannot read published timetables');
select is((select count(*)::int from public.timetable_entries), 0, 'Unverified Student cannot read timetable entries');
select is((select count(*)::int from public.enrollments), 0, 'Unverified Student cannot read even their own enrolment records');
select is((select count(*)::int from public.keynotes), 0, 'Unverified Student cannot read institution academic materials');
select is((select count(*)::int from public.student_workspace_data where user_id = 'b1000000-0000-4000-8000-000000000003'), 1, 'Student retains access to their own private workspace');
select is((select count(*)::int from public.student_workspace_data where user_id = 'b1000000-0000-4000-8000-000000000001'), 0, 'Student cannot read another user workspace');
select is((select count(*)::int from public.audit_logs), 0, 'Student cannot read institution audit events');

reset role;

-- Assigned Course Representative: exact class operations only, not Student identity records.
set local role authenticated;
set local request.jwt.claim.sub = 'b1000000-0000-4000-8000-000000000004';
set local request.jwt.claims = '{"sub":"b1000000-0000-4000-8000-000000000004","role":"authenticated","aal":"aal1"}';

select is((select count(*)::int from public.course_rep_assignments), 1, 'Course Representative can read their own active assignment');
select is((select count(*)::int from public.classes), 1, 'Course Representative can read their assigned class');
select is((select count(*)::int from public.courses), 1, 'Course Representative can read the course for their assigned class');
select is((select count(*)::int from public.timetable_entries), 1, 'Course Representative can read timetable entries for their assigned class');
select is((select count(*)::int from public.enrollments), 1, 'Course Representative can read enrolments for their assigned class');
select is((select count(*)::int from public.keynotes), 2, 'Course Representative can read published class and institution-wide materials');
select is((select count(*)::int from public.profiles where id = 'b1000000-0000-4000-8000-000000000003'), 0, 'Course Representative cannot read Student profiles');
select is((select count(*)::int from public.institution_memberships where user_id = 'b1000000-0000-4000-8000-000000000003'), 0, 'Course Representative cannot read Student membership records');

select * from finish();
rollback;
