begin;

create extension if not exists pgtap with schema extensions;
select plan(49);

insert into auth.users (
  id, aud, role, email, encrypted_password, email_confirmed_at,
  raw_app_meta_data, raw_user_meta_data, created_at, updated_at
) values
  ('71000000-0000-4000-8000-000000000001', 'authenticated', 'authenticated', 'auth-admin-a@class-clock.test', '', now(), '{}'::jsonb, '{}'::jsonb, now(), now()),
  ('71000000-0000-4000-8000-000000000002', 'authenticated', 'authenticated', 'auth-admin-b@class-clock.test', '', now(), '{}'::jsonb, '{}'::jsonb, now(), now()),
  ('71000000-0000-4000-8000-000000000003', 'authenticated', 'authenticated', 'auth-student-a@class-clock.test', '', now(), '{}'::jsonb, '{}'::jsonb, now(), now()),
  ('71000000-0000-4000-8000-000000000004', 'authenticated', 'authenticated', 'auth-claim-target@class-clock.test', '', now(), '{}'::jsonb, '{}'::jsonb, now(), now());

insert into public.institutions (id, name, slug) values
  ('72000000-0000-4000-8000-000000000001', 'Auth Test Institution A', 'auth-test-a'),
  ('72000000-0000-4000-8000-000000000002', 'Auth Test Institution B', 'auth-test-b');

insert into public.departments (id, institution_id, name, code) values
  ('73000000-0000-4000-8000-000000000001', '72000000-0000-4000-8000-000000000001', 'Test Department A', 'TDA'),
  ('73000000-0000-4000-8000-000000000002', '72000000-0000-4000-8000-000000000002', 'Test Department B', 'TDB');

insert into public.institution_memberships (institution_id, user_id, department_id, role, status) values
  ('72000000-0000-4000-8000-000000000001', '71000000-0000-4000-8000-000000000001', '73000000-0000-4000-8000-000000000001', 'admin', 'active'),
  ('72000000-0000-4000-8000-000000000002', '71000000-0000-4000-8000-000000000002', '73000000-0000-4000-8000-000000000002', 'admin', 'active'),
  ('72000000-0000-4000-8000-000000000001', '71000000-0000-4000-8000-000000000003', '73000000-0000-4000-8000-000000000001', 'student', 'active');

insert into public.student_roster (
  id, institution_id, department_id, matric_number, matric_number_normalized,
  display_name, status, imported_by
) values
  ('74000000-0000-4000-8000-000000000001', '72000000-0000-4000-8000-000000000001',
   '73000000-0000-4000-8000-000000000001', 'TEST-MATRIC-A', 'TEST-MATRIC-A',
   'Synthetic Fixture A', 'pending_claim', '71000000-0000-4000-8000-000000000001'),
  ('74000000-0000-4000-8000-000000000002', '72000000-0000-4000-8000-000000000002',
   '73000000-0000-4000-8000-000000000002', 'TEST-MATRIC-B', 'TEST-MATRIC-B',
   'Synthetic Fixture B', 'pending_claim', '71000000-0000-4000-8000-000000000002'),
  ('74000000-0000-4000-8000-000000000003', '72000000-0000-4000-8000-000000000001',
   '73000000-0000-4000-8000-000000000001', 'TEST-MATRIC-RECLAIM', 'TEST-MATRIC-RECLAIM',
   'Synthetic Re-claim Fixture', 'pending_claim', '71000000-0000-4000-8000-000000000001');

set local role authenticated;
set local request.jwt.claim.sub = '71000000-0000-4000-8000-000000000001';
set local request.jwt.claims = '{"sub":"71000000-0000-4000-8000-000000000001","role":"authenticated","aal":"aal2"}';

select is((select count(*)::int from public.student_roster), 2, 'Admin reads only roster rows in their institution');
select is((select count(*)::int from public.student_roster where institution_id = '72000000-0000-4000-8000-000000000002'), 0, 'Admin cannot read another institution roster');

select lives_ok(
  $$insert into public.student_roster (
    institution_id, department_id, matric_number, matric_number_normalized,
    display_name, imported_by
  ) values (
    '72000000-0000-4000-8000-000000000001',
    '73000000-0000-4000-8000-000000000001',
    'TEST-MATRIC-NEW', 'TEST-MATRIC-NEW', 'Synthetic Import Fixture',
    '71000000-0000-4000-8000-000000000001'
  )$$,
  'Admin can add a roster row inside their institution'
);

select throws_ok(
  $$insert into public.student_roster (
    institution_id, department_id, matric_number, matric_number_normalized,
    display_name, imported_by
  ) values (
    '72000000-0000-4000-8000-000000000002',
    '73000000-0000-4000-8000-000000000002',
    'TEST-MATRIC-CROSS', 'TEST-MATRIC-CROSS', 'Synthetic Cross Tenant Fixture',
    '71000000-0000-4000-8000-000000000001'
  )$$,
  '42501', null, 'Admin cannot import a roster row into another institution'
);

set local request.jwt.claim.sub = '71000000-0000-4000-8000-000000000003';
set local request.jwt.claims = '{"sub":"71000000-0000-4000-8000-000000000003","role":"authenticated","aal":"aal1"}';
select is((select count(*)::int from public.student_roster), 0, 'Student cannot enumerate the institution roster');
select throws_ok(
  $$insert into public.student_roster (
    institution_id, department_id, matric_number, matric_number_normalized, imported_by
  ) values (
    '72000000-0000-4000-8000-000000000001',
    '73000000-0000-4000-8000-000000000001',
    'TEST-MATRIC-STUDENT', 'TEST-MATRIC-STUDENT',
    '71000000-0000-4000-8000-000000000003'
  )$$,
  '42501', null, 'Student cannot add or self-provision a roster row'
);
select ok(not has_table_privilege('authenticated', 'public.student_claim_codes', 'select'), 'Authenticated clients cannot read claim-code digests');
select ok(not has_table_privilege('authenticated', 'public.student_claim_codes', 'insert'), 'Authenticated clients cannot insert claim-code records');

select throws_ok(
  $$select public.issue_student_claim(
    '74000000-0000-4000-8000-000000000001',
    repeat('a', 64),
    now() + interval '1 hour'
  )$$,
  '42501', null, 'Claim issuance requires Admin MFA AAL2'
);

set local request.jwt.claim.sub = '71000000-0000-4000-8000-000000000001';
set local request.jwt.claims = '{"sub":"71000000-0000-4000-8000-000000000001","role":"authenticated","aal":"aal2"}';
select lives_ok(
  $$select public.issue_student_claim(
    '74000000-0000-4000-8000-000000000001',
    repeat('a', 64),
    now() + interval '1 hour'
  )$$,
  'AAL2 Institution Admin can issue a claim code for a pending roster row'
);
select is(
  (select claim_status from public.get_student_roster_claim_status(array['74000000-0000-4000-8000-000000000001'::uuid])),
  'active',
  'Admin can inspect claim state without reading the claim digest'
);

set local role service_role;
select is(
  (select count(*)::int from public.reserve_student_claim(
    '72000000-0000-4000-8000-000000000001',
    'WRONG-MATRIC',
    repeat('a', 64),
    '75000000-0000-4000-8000-000000000001'
  )),
  0,
  'A claim code cannot be used against another matric number'
);
select is(
  (select count(*)::int from public.reserve_student_claim(
    '72000000-0000-4000-8000-000000000001',
    'TEST-MATRIC-A',
    repeat('a', 64),
    '75000000-0000-4000-8000-000000000001'
  )),
  1,
  'Correct institution, matric and claim digest reserve the roster entry'
);
select is(
  (select count(*)::int from public.reserve_student_claim(
    '72000000-0000-4000-8000-000000000001',
    'TEST-MATRIC-A',
    repeat('a', 64),
    '75000000-0000-4000-8000-000000000002'
  )),
  0,
  'A live claim reservation blocks concurrent reuse'
);
select is(
  public.complete_student_claim(
    '75000000-0000-4000-8000-000000000001',
    '71000000-0000-4000-8000-000000000004',
    'student-test-opaque@students.classclock.invalid'
  )::text,
  '74000000-0000-4000-8000-000000000001',
  'Claim completion links the Auth user to the roster entry'
);
select is(
  (select count(*)::int from public.institution_memberships
    where institution_id = '72000000-0000-4000-8000-000000000001'
      and user_id = '71000000-0000-4000-8000-000000000004'
      and role = 'student' and status = 'active'
      and matric_number = 'TEST-MATRIC-A'),
  1,
  'Claim completion creates the linked Student membership'
);
select is(
  (select auth_login_email from public.student_roster where id = '74000000-0000-4000-8000-000000000001'),
  'student-test-opaque@students.classclock.invalid',
  'Roster stores a non-correlatable internal Auth alias for server-side matric resolution'
);
select is(
  (select count(*)::int from public.reserve_student_claim(
    '72000000-0000-4000-8000-000000000001',
    'TEST-MATRIC-A',
    repeat('a', 64),
    '75000000-0000-4000-8000-000000000003'
  )),
  0,
  'Consumed claim code cannot be reused'
);

select ok((select allowed from public.consume_auth_rate_limit('ip', repeat('b', 64), 2, 3600, 30)), 'First IP rate-limit attempt is allowed');
select ok((select allowed from public.consume_auth_rate_limit('ip', repeat('b', 64), 2, 3600, 30)), 'Second IP rate-limit attempt is allowed');
select ok(not (select allowed from public.consume_auth_rate_limit('ip', repeat('b', 64), 2, 3600, 30)), 'Excess IP rate-limit attempt is blocked');

select ok((select allowed from public.consume_auth_rate_limit('matric', repeat('c', 64), 2, 3600, 30)), 'First matric rate-limit attempt is allowed');
select ok((select allowed from public.consume_auth_rate_limit('matric', repeat('c', 64), 2, 3600, 30)), 'Second matric rate-limit attempt is allowed');
select ok(not (select allowed from public.consume_auth_rate_limit('matric', repeat('c', 64), 2, 3600, 30)), 'Excess matric rate-limit attempt is blocked');

insert into public.student_workspace_data (user_id, workspace_data)
values ('71000000-0000-4000-8000-000000000004', '{"fixture":true}'::jsonb);

reset role;
set local role authenticated;
set local request.jwt.claim.sub = '71000000-0000-4000-8000-000000000001';
set local request.jwt.claims = '{"sub":"71000000-0000-4000-8000-000000000001","role":"authenticated","aal":"aal2"}';

select lives_ok(
  $$update public.student_roster set status = 'suspended'
    where id = '74000000-0000-4000-8000-000000000001'$$,
  'Admin can suspend a claimed roster account'
);
select is(
  (select status from public.institution_memberships
    where institution_id = '72000000-0000-4000-8000-000000000001'
      and user_id = '71000000-0000-4000-8000-000000000004'
      and role = 'student'),
  'suspended',
  'Roster suspension propagates to the linked membership'
);

reset role;
set local role authenticated;
set local request.jwt.claim.sub = '71000000-0000-4000-8000-000000000004';
set local request.jwt.claims = '{"sub":"71000000-0000-4000-8000-000000000004","role":"authenticated","aal":"aal1"}';
select is(
  (select count(*)::int from public.student_workspace_data where user_id = '71000000-0000-4000-8000-000000000004'),
  0,
  'Existing Student session loses workspace read access immediately after suspension'
);
select throws_ok(
  $stmt$insert into public.student_workspace_data (user_id, workspace_data)
    values ('71000000-0000-4000-8000-000000000004', '{"attempt":"suspended"}'::jsonb)$stmt$,
  '42501', null, 'Existing Student session cannot write workspace data after suspension'
);

reset role;
set local role service_role;
select is(
  (select count(*)::int from public.resolve_student_login(
    '72000000-0000-4000-8000-000000000001', 'TEST-MATRIC-A'
  )),
  0,
  'Suspended roster account is excluded from matric login resolution'
);

reset role;

reset role;
set local role authenticated;
set local request.jwt.claim.sub = '71000000-0000-4000-8000-000000000001';
set local request.jwt.claims = '{"sub":"71000000-0000-4000-8000-000000000001","role":"authenticated","aal":"aal2"}';
select lives_ok(
  $stmt$update public.student_roster set status = 'claimed'
    where id = '74000000-0000-4000-8000-000000000001'$stmt$,
  'Admin can reactivate a previously suspended claimed account'
);

reset role;
set local role authenticated;
set local request.jwt.claim.sub = '71000000-0000-4000-8000-000000000004';
set local request.jwt.claims = '{"sub":"71000000-0000-4000-8000-000000000004","role":"authenticated","aal":"aal1"}';
select is(
  (select count(*)::int from public.student_workspace_data where user_id = '71000000-0000-4000-8000-000000000004'),
  1,
  'Reactivated Student session regains only its own workspace access'
);


reset role;
set local role authenticated;
set local request.jwt.claim.sub = '71000000-0000-4000-8000-000000000003';
set local request.jwt.claims = '{"sub":"71000000-0000-4000-8000-000000000003","role":"authenticated","aal":"aal1"}';
select throws_ok(
  $stmt$select public.mark_student_password_reset('74000000-0000-4000-8000-000000000001')$stmt$,
  '42501', null, 'Student cannot invoke Admin-assisted password recovery'
);

set local request.jwt.claim.sub = '71000000-0000-4000-8000-000000000001';
set local request.jwt.claims = '{"sub":"71000000-0000-4000-8000-000000000001","role":"authenticated","aal":"aal2"}';
select is(
  public.mark_student_password_reset('74000000-0000-4000-8000-000000000001')::text,
  '71000000-0000-4000-8000-000000000004',
  'AAL2 Admin can initiate recovery for an institution-scoped Student'
);

reset role;
set local role authenticated;
set local request.jwt.claim.sub = '71000000-0000-4000-8000-000000000004';
set local request.jwt.claims = '{"sub":"71000000-0000-4000-8000-000000000004","role":"authenticated","aal":"aal1"}';
select ok((select public.get_my_password_reset_status()), 'Student can inspect only their own password-reset requirement');
select throws_ok(
  $stmt$select public.complete_student_password_reset(
    '74000000-0000-4000-8000-000000000001',
    '71000000-0000-4000-8000-000000000004'
  )$stmt$,
  '42501', null, 'Student cannot execute the trusted password reset completion RPC'
);
select is(
  (select count(*)::int from public.student_workspace_data where user_id = '71000000-0000-4000-8000-000000000004'),
  0,
  'Student data access is blocked while password reset is required'
);

reset role;
set local role service_role;
set local request.jwt.claims = '{"role":"service_role"}';
select ok(
  public.record_student_password_reset_proof(
    '74000000-0000-4000-8000-000000000001',
    encode(extensions.digest('synthetic-temporary-password-for-test-only', 'sha256'), 'hex')
  ),
  'Trusted Auth service records a one-way hash of the temporary password'
);
select ok(
  not public.validate_student_password_reset(
    '74000000-0000-4000-8000-000000000001',
    encode(extensions.digest('synthetic-temporary-password-for-test-only', 'sha256'), 'hex')
  ),
  'The temporary password itself is rejected as the new password'
);
select ok(
  public.validate_student_password_reset(
    '74000000-0000-4000-8000-000000000001',
    encode(extensions.digest('synthetic-new-password-for-test-only', 'sha256'), 'hex')
  ),
  'A different new password passes the server-side non-reuse check'
);
select ok(
  public.complete_student_password_reset(
    '74000000-0000-4000-8000-000000000001',
    '71000000-0000-4000-8000-000000000004'
  ),
  'Trusted Auth service completes the reset after validating the different password'
);

reset role;
set local role authenticated;
set local request.jwt.claim.sub = '71000000-0000-4000-8000-000000000004';
set local request.jwt.claims = '{"sub":"71000000-0000-4000-8000-000000000004","role":"authenticated","aal":"aal1"}';
select ok(not (select public.get_my_password_reset_status()), 'Password-reset requirement clears after trusted completion');
select is(
  (select count(*)::int from public.student_workspace_data where user_id = '71000000-0000-4000-8000-000000000004'),
  1,
  'Student data access resumes only after trusted password reset completion'
);



reset role;
set local role authenticated;
set local request.jwt.claim.sub = '71000000-0000-4000-8000-000000000003';
set local request.jwt.claims = '{"sub":"71000000-0000-4000-8000-000000000003","role":"authenticated","aal":"aal1"}';
select throws_ok(
  $stmt$select public.revoke_student_claim('74000000-0000-4000-8000-000000000003')$stmt$,
  '42501', null, 'Claim revocation requires Admin MFA AAL2'
);

set local request.jwt.claim.sub = '71000000-0000-4000-8000-000000000001';
set local request.jwt.claims = '{"sub":"71000000-0000-4000-8000-000000000001","role":"authenticated","aal":"aal2"}';
select lives_ok(
  $stmt$select public.issue_student_claim(
    '74000000-0000-4000-8000-000000000003',
    repeat('c', 64),
    now() + interval '1 hour'
  )$stmt$,
  'Admin can issue a new claim for a pending roster entry'
);
select ok(
  public.revoke_student_claim('74000000-0000-4000-8000-000000000003'),
  'Admin can explicitly revoke a pending claim before re-issue'
);
select is(
  (select claim_status from public.get_student_roster_claim_status(array['74000000-0000-4000-8000-000000000003'::uuid])),
  'revoked',
  'Admin sees the revoked claim state without access to its digest'
);
select is(
  (select count(*)::int from public.audit_logs
    where action = 'student_claim.revoked'
      and actor_id = '71000000-0000-4000-8000-000000000001'
      and entity_id is not null),
  1,
  'Claim revocation is recorded in the audit log'
);

reset role;
set local role service_role;
select is(
  (select count(*)::int from public.reserve_student_claim(
    '72000000-0000-4000-8000-000000000001',
    'TEST-MATRIC-RECLAIM',
    repeat('c', 64),
    '75000000-0000-4000-8000-000000000004'
  )),
  0,
  'Revoked claim code cannot be reserved'
);

reset role;
set local role authenticated;
set local request.jwt.claim.sub = '71000000-0000-4000-8000-000000000001';
set local request.jwt.claims = '{"sub":"71000000-0000-4000-8000-000000000001","role":"authenticated","aal":"aal2"}';
select lives_ok(
  $stmt$select public.issue_student_claim(
    '74000000-0000-4000-8000-000000000003',
    repeat('d', 64),
    now() + interval '1 hour'
  )$stmt$,
  'A new claim may be issued only after the prior claim is revoked'
);

select * from finish();
rollback;
