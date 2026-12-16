begin;
create extension if not exists pgtap with schema extensions;
select plan(31);

insert into auth.users (
  id, aud, role, email, encrypted_password, email_confirmed_at,
  raw_app_meta_data, raw_user_meta_data, created_at, updated_at
) values
  ('81000000-0000-4000-8000-000000000001', 'authenticated', 'authenticated', 'admin-a@class-clock.test', '', now(), '{}'::jsonb, '{}'::jsonb, now(), now()),
  ('81000000-0000-4000-8000-000000000002', 'authenticated', 'authenticated', 'admin-b@class-clock.test', '', now(), '{}'::jsonb, '{}'::jsonb, now(), now()),
  ('81000000-0000-4000-8000-000000000003', 'authenticated', 'authenticated', 'student-a@class-clock.test', '', now(), '{}'::jsonb, '{}'::jsonb, now(), now()),
  ('81000000-0000-4000-8000-000000000004', 'authenticated', 'authenticated', 'student-b@class-clock.test', '', now(), '{}'::jsonb, '{}'::jsonb, now(), now()),
  ('81000000-0000-4000-8000-000000000005', 'authenticated', 'authenticated', 'student-c@class-clock.test', '', now(), '{}'::jsonb, '{}'::jsonb, now(), now()),
  ('81000000-0000-4000-8000-000000000006', 'authenticated', 'authenticated', 'unverified@class-clock.test', '', null, '{}'::jsonb, '{}'::jsonb, now(), now()),
  ('81000000-0000-4000-8000-000000000007', 'authenticated', 'authenticated', 'super-admin-student@class-clock.test', '', now(), '{}'::jsonb, '{}'::jsonb, now(), now());

insert into public.institutions (id, name, slug) values
  ('82000000-0000-4000-8000-000000000001', 'Email Auth Institution A', 'email-auth-a'),
  ('82000000-0000-4000-8000-000000000002', 'Email Auth Institution B', 'email-auth-b');

insert into public.departments (id, institution_id, name, code) values
  ('83000000-0000-4000-8000-000000000001', '82000000-0000-4000-8000-000000000001', 'Computer Science A', 'CSA'),
  ('83000000-0000-4000-8000-000000000002', '82000000-0000-4000-8000-000000000002', 'Computer Science B', 'CSB');

insert into public.institution_memberships (institution_id, user_id, department_id, role, status) values
  ('82000000-0000-4000-8000-000000000001', '81000000-0000-4000-8000-000000000001', '83000000-0000-4000-8000-000000000001', 'admin', 'active'),
  ('82000000-0000-4000-8000-000000000002', '81000000-0000-4000-8000-000000000002', '83000000-0000-4000-8000-000000000002', 'admin', 'active');

insert into public.platform_roles (user_id, role, granted_by) values
  ('81000000-0000-4000-8000-000000000007', 'super_admin', '81000000-0000-4000-8000-000000000001');

insert into public.institution_memberships (
  institution_id, user_id, department_id, role, status, matric_number
) values (
  '82000000-0000-4000-8000-000000000001',
  '81000000-0000-4000-8000-000000000007',
  '83000000-0000-4000-8000-000000000001',
  'student',
  'active',
  'SELF-VERIFY-001'
);

set local role authenticated;
set local request.jwt.claim.sub = '81000000-0000-4000-8000-000000000003';
set local request.jwt.claims = '{"sub":"81000000-0000-4000-8000-000000000003","role":"authenticated","aal":"aal1","email":"student-a@class-clock.test","email_verified":true}';

select lives_ok(
  $$select public.register_student_membership('82000000-0000-4000-8000-000000000001', null)$$,
  'Verified-email Student can create an account membership without a matric number'
);
select is(
  (select matric_verification_status from public.institution_memberships
    where institution_id = '82000000-0000-4000-8000-000000000001'
      and user_id = '81000000-0000-4000-8000-000000000003'),
  'not_provided',
  'Missing matric remains not_provided'
);
select ok(
  not private.is_institution_member('82000000-0000-4000-8000-000000000001'),
  'Student with no matric cannot access institution academic data'
);
select is(
  (select count(*)::int from public.institution_memberships
    where institution_id = '82000000-0000-4000-8000-000000000001'
      and user_id = '81000000-0000-4000-8000-000000000003'),
  1,
  'Registration creates exactly one membership for the Auth UUID'
);

select lives_ok(
  $$select public.register_student_membership('82000000-0000-4000-8000-000000000001', 'FUADSI/CS/2026/001')$$,
  'Student can add a matric number later through the same trusted onboarding RPC'
);
select is(
  (select matric_verification_status from public.institution_memberships
    where institution_id = '82000000-0000-4000-8000-000000000001'
      and user_id = '81000000-0000-4000-8000-000000000003'),
  'pending_verification',
  'A supplied matric number is pending and never self-verified'
);
select ok(
  not private.is_institution_member('82000000-0000-4000-8000-000000000001'),
  'Pending matric verification does not unlock institution academic data'
);
select lives_ok(
  $$select public.register_student_membership('82000000-0000-4000-8000-000000000001', null)$$,
  'A blank onboarding save does not erase an existing matric submission'
);
select is(
  (select matric_number from public.institution_memberships
    where institution_id = '82000000-0000-4000-8000-000000000001'
      and user_id = '81000000-0000-4000-8000-000000000003'),
  'FUADSI/CS/2026/001',
  'Existing pending matric value is preserved when onboarding is saved blank'
);
select is(
  (select matric_number_normalized from public.institution_memberships
    where institution_id = '82000000-0000-4000-8000-000000000001'
      and user_id = '81000000-0000-4000-8000-000000000003'),
  'FUADSI/CS/2026/001',
  'Matric normalization is trim-only and preserves institution formatting'
);
select lives_ok(
  $$select public.register_student_membership('82000000-0000-4000-8000-000000000001', 'FUADSI/CS/2026/001')$$,
  'Retrying the same matric value is idempotent'
);
select throws_ok(
  $$select public.register_student_membership('82000000-0000-4000-8000-000000000001', 'FUADSI/CS/2026/999')$$,
  '42501', null,
  'Student cannot replace a matric number after its first submission'
);

reset role;
set local role authenticated;
set local request.jwt.claim.sub = '81000000-0000-4000-8000-000000000005';
set local request.jwt.claims = '{"sub":"81000000-0000-4000-8000-000000000005","role":"authenticated","aal":"aal1","email":"student-c@class-clock.test","email_verified":true}';
select throws_ok(
  $$select public.register_student_membership('82000000-0000-4000-8000-000000000001', 'FUADSI/CS/2026/001')$$,
  '23505', null,
  'A different Auth UUID cannot claim an already-submitted matric in the same institution'
);

reset role;
set local role authenticated;
set local request.jwt.claim.sub = '81000000-0000-4000-8000-000000000003';
set local request.jwt.claims = '{"sub":"81000000-0000-4000-8000-000000000003","role":"authenticated","aal":"aal1","email":"student-a@class-clock.test","email_verified":true}';

select throws_ok(
  $$update public.institution_memberships
      set matric_verification_status = 'verified',
          matric_verified_at = now(),
          matric_verified_by = '81000000-0000-4000-8000-000000000003',
          matric_verification_method = 'admin_roster_review'
    where institution_id = '82000000-0000-4000-8000-000000000001'
      and user_id = '81000000-0000-4000-8000-000000000003'$$,
  '42501', null,
  'Student cannot self-verify matric ownership through direct SQL'
);
select throws_ok(
  $$select public.verify_student_matric_number(
      (select id from public.institution_memberships
        where institution_id = '82000000-0000-4000-8000-000000000001'
          and user_id = '81000000-0000-4000-8000-000000000003'),
      true, 'admin_roster_review', 'FUADSI registry record ref 2026-001')$$,
  '42501', null,
  'Student cannot call the privileged verification operation'
);

reset role;
set local role authenticated;
set local request.jwt.claim.sub = '81000000-0000-4000-8000-000000000001';
set local request.jwt.claims = '{"sub":"81000000-0000-4000-8000-000000000001","role":"authenticated","aal":"aal1","email":"admin-a@class-clock.test","email_verified":true}';
select throws_ok(
  $$select public.verify_student_matric_number(
      (select id from public.institution_memberships
        where institution_id = '82000000-0000-4000-8000-000000000001'
          and user_id = '81000000-0000-4000-8000-000000000003'),
      true, 'admin_roster_review', 'FUADSI registry record ref 2026-001')$$,
  '42501', null,
  'Institution Admin cannot verify matric without AAL2 MFA'
);

set local request.jwt.claims = '{"sub":"81000000-0000-4000-8000-000000000001","role":"authenticated","aal":"aal2","email":"admin-a@class-clock.test","email_verified":true}';

select throws_ok(
  $unsupported$select public.verify_student_matric_number(
      (select id from public.institution_memberships
        where institution_id = '82000000-0000-4000-8000-000000000001'
          and user_id = '81000000-0000-4000-8000-000000000003'),
      true, 'institution_registry', 'FUADSI registry record ref 2026-001')$unsupported$,
  '22023', null,
  'Admin cannot claim external registry verification without a trusted integration'
);
select throws_ok(
  $evidence$select public.verify_student_matric_number(
      (select id from public.institution_memberships
        where institution_id = '82000000-0000-4000-8000-000000000001'
          and user_id = '81000000-0000-4000-8000-000000000003'),
      true, 'admin_roster_review', '   ')$evidence$,
  '22023', null,
  'Admin cannot record a verification decision without a meaningful evidence reference'
);
select is(
  public.verify_student_matric_number(
    (select id from public.institution_memberships
      where institution_id = '82000000-0000-4000-8000-000000000001'
        and user_id = '81000000-0000-4000-8000-000000000003'),
    true, 'admin_roster_review', 'FUADSI registry record ref 2026-001'
  ),
  true,
  'AAL2 Institution Admin can verify a Student matric in their institution'
);
select is(
  (select matric_verification_status from public.institution_memberships
    where institution_id = '82000000-0000-4000-8000-000000000001'
      and user_id = '81000000-0000-4000-8000-000000000003'),
  'verified',
  'Verified status is written by the trusted Admin operation'
);
select ok(
  exists (
    select 1 from public.audit_logs
    where action = 'student_matric.verified'
      and actor_id = '81000000-0000-4000-8000-000000000001'
      and details ->> 'evidence_reference' = 'FUADSI registry record ref 2026-001'
  ),
  'Matric verification audit records the Admin actor and evidence reference'
);
select throws_ok(
  $$select public.verify_student_matric_number(
      (select id from public.institution_memberships
        where institution_id = '82000000-0000-4000-8000-000000000001'
          and user_id = '81000000-0000-4000-8000-000000000003'),
      true, 'admin_roster_review', 'FUADSI registry record ref 2026-001')$$,
  '42501', null,
  'A verified matric request cannot be reprocessed as a pending request'
);



set local request.jwt.claim.sub = '81000000-0000-4000-8000-000000000004';
set local request.jwt.claims = '{"sub":"81000000-0000-4000-8000-000000000004","role":"authenticated","aal":"aal1","email":"student-b@class-clock.test","email_verified":true}';
reset role;
set local role authenticated;
set local request.jwt.claim.sub = '81000000-0000-4000-8000-000000000005';
set local request.jwt.claims = '{"sub":"81000000-0000-4000-8000-000000000005","role":"authenticated","aal":"aal1","email":"student-c@class-clock.test","email_verified":true}';
select throws_ok(
  $dup$select public.register_student_membership('82000000-0000-4000-8000-000000000001', 'fuadsi/cs/2026/001')$dup$,
  '23505', null,
  'A different Auth UUID cannot claim an already-submitted matric in the same institution'
);

reset role;
set local role authenticated;
set local request.jwt.claim.sub = '81000000-0000-4000-8000-000000000006';
set local request.jwt.claims = '{"sub":"81000000-0000-4000-8000-000000000006","role":"authenticated","aal":"aal1","email":"unverified@class-clock.test","email_verified":false}';
select throws_ok(
  $unverified$select public.register_student_membership('82000000-0000-4000-8000-000000000001', null)$unverified$,
  '42501', null,
  'Unverified email cannot create an institution membership'
);

reset role;
set local role authenticated;
set local request.jwt.claim.sub = '81000000-0000-4000-8000-000000000004';
set local request.jwt.claims = '{"sub":"81000000-0000-4000-8000-000000000004","role":"authenticated","aal":"aal1","email":"student-b@class-clock.test","email_verified":true}';
select lives_ok(
  $crossinst$select public.register_student_membership('82000000-0000-4000-8000-000000000002', 'FUADSI/CS/2026/001')$crossinst$,
  'The same matric text may exist in a different institution scope'
);
reset role;
set local role authenticated;
set local request.jwt.claim.sub = '81000000-0000-4000-8000-000000000001';
set local request.jwt.claims = '{"sub":"81000000-0000-4000-8000-000000000001","role":"authenticated","aal":"aal2","email":"admin-a@class-clock.test","email_verified":true}';
select throws_ok(
  $$select public.verify_student_matric_number(
      (select id from public.institution_memberships
        where institution_id = '82000000-0000-4000-8000-000000000002'
          and user_id = '81000000-0000-4000-8000-000000000004'),
      true, 'admin_roster_review', 'FUADSI registry record ref 2026-001')$$,
  '42501', null,
  'Institution Admin cannot verify a matric in another institution'
);

reset role;
select is(
  (select count(*)::int from public.institution_memberships
    where matric_number_normalized = 'FUADSI/CS/2026/001'),
  2,
  'Matric uniqueness is institution-scoped rather than globally keyed'
);

reset role;
set local role authenticated;
set local request.jwt.claim.sub = '81000000-0000-4000-8000-000000000003';
set local request.jwt.claims = '{"sub":"81000000-0000-4000-8000-000000000003","role":"authenticated","aal":"aal1","email":"student-a@class-clock.test","email_verified":true}';
select ok(
  private.is_institution_member('82000000-0000-4000-8000-000000000001'),
  'Verified Student membership is recognized by the institutional access helper'
);

reset role;
set local role authenticated;
set local request.jwt.claim.sub = '81000000-0000-4000-8000-000000000007';
set local request.jwt.claims = '{"sub":"81000000-0000-4000-8000-000000000007","role":"authenticated","aal":"aal2","email":"super-admin-student@class-clock.test","email_verified":true}';
select throws_ok(
  $$select public.verify_student_matric_number(
      (select id from public.institution_memberships
        where institution_id = '82000000-0000-4000-8000-000000000001'
          and user_id = '81000000-0000-4000-8000-000000000007'),
      true, 'admin_roster_review', 'FUADSI registry record ref 2026-001')$$,
  '42501', null,
  'Super Admin cannot verify their own Student membership'
);

select ok(
  not has_table_privilege('authenticated', 'public.institution_memberships', 'UPDATE'),
  'Authenticated clients do not receive table-wide membership UPDATE'
);
select ok(
  has_column_privilege('authenticated', 'public.institution_memberships', 'status', 'UPDATE'),
  'Authenticated Admin workflows retain only the membership status update grant'
);

select * from finish();
rollback;
