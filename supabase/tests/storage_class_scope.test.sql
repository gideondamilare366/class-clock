begin;
create extension if not exists pgtap with schema extensions;
select plan(23);

insert into auth.users (
  id, aud, role, email, encrypted_password, email_confirmed_at,
  raw_app_meta_data, raw_user_meta_data, created_at, updated_at
) values
  ('91000000-0000-4000-8000-000000000001', 'authenticated', 'authenticated', 'storage-rep@class-clock.test', '', now(), '{}'::jsonb, '{}'::jsonb, now(), now()),
  ('91000000-0000-4000-8000-000000000002', 'authenticated', 'authenticated', 'storage-student@class-clock.test', '', now(), '{}'::jsonb, '{}'::jsonb, now(), now()),
  ('91000000-0000-4000-8000-000000000003', 'authenticated', 'authenticated', 'storage-admin@class-clock.test', '', now(), '{}'::jsonb, '{}'::jsonb, now(), now()),
  ('91000000-0000-4000-8000-000000000004', 'authenticated', 'authenticated', 'storage-other@class-clock.test', '', now(), '{}'::jsonb, '{}'::jsonb, now(), now());

insert into public.institutions (id, name, slug) values
  ('92000000-0000-4000-8000-000000000001', 'Storage Institution A', 'storage-a'),
  ('92000000-0000-4000-8000-000000000002', 'Storage Institution B', 'storage-b');

insert into public.institution_memberships (
  institution_id, user_id, role, status, matric_number
) values
  ('92000000-0000-4000-8000-000000000001', '91000000-0000-4000-8000-000000000001', 'course_rep', 'active', null),
  ('92000000-0000-4000-8000-000000000001', '91000000-0000-4000-8000-000000000002', 'student', 'active', 'STORAGE-001'),
  ('92000000-0000-4000-8000-000000000001', '91000000-0000-4000-8000-000000000003', 'admin', 'active', null),
  ('92000000-0000-4000-8000-000000000002', '91000000-0000-4000-8000-000000000004', 'student', 'active', 'STORAGE-002');

-- Seed verified membership metadata as the migration owner, never through a client.
update public.institution_memberships
set matric_number_normalized = matric_number,
    matric_verification_status = 'verified',
    matric_verified_at = now(),
    matric_verified_by = '91000000-0000-4000-8000-000000000003',
    matric_verification_method = 'institution_registry'
where user_id in ('91000000-0000-4000-8000-000000000002', '91000000-0000-4000-8000-000000000004');

insert into public.courses (id, institution_id, code, title) values
  ('93000000-0000-4000-8000-000000000001', '92000000-0000-4000-8000-000000000001', 'CSC101', 'Intro A'),
  ('93000000-0000-4000-8000-000000000002', '92000000-0000-4000-8000-000000000001', 'CSC102', 'Intro B'),
  ('93000000-0000-4000-8000-000000000003', '92000000-0000-4000-8000-000000000002', 'CSC103', 'Intro C');

insert into public.classes (id, institution_id, course_id, name) values
  ('94000000-0000-4000-8000-000000000001', '92000000-0000-4000-8000-000000000001', '93000000-0000-4000-8000-000000000001', 'Class A1'),
  ('94000000-0000-4000-8000-000000000002', '92000000-0000-4000-8000-000000000001', '93000000-0000-4000-8000-000000000002', 'Class A2'),
  ('94000000-0000-4000-8000-000000000003', '92000000-0000-4000-8000-000000000002', '93000000-0000-4000-8000-000000000003', 'Class B1');

insert into public.enrollments (class_id, institution_id, student_id) values
  ('94000000-0000-4000-8000-000000000001', '92000000-0000-4000-8000-000000000001', '91000000-0000-4000-8000-000000000002'),
  ('94000000-0000-4000-8000-000000000003', '92000000-0000-4000-8000-000000000002', '91000000-0000-4000-8000-000000000004');

insert into public.course_rep_assignments (
  institution_id, class_id, course_rep_user_id, assigned_by
) values (
  '92000000-0000-4000-8000-000000000001',
  '94000000-0000-4000-8000-000000000001',
  '91000000-0000-4000-8000-000000000001',
  '91000000-0000-4000-8000-000000000003'
);

insert into storage.objects (bucket_id, name) values
  ('timetable-files', '92000000-0000-4000-8000-000000000001/94000000-0000-4000-8000-000000000001/class-a1.pdf'),
  ('timetable-files', '92000000-0000-4000-8000-000000000001/94000000-0000-4000-8000-000000000002/class-a2.pdf'),
  ('timetable-files', '92000000-0000-4000-8000-000000000002/94000000-0000-4000-8000-000000000003/class-b1.pdf'),
  ('keynote-attachments', '92000000-0000-4000-8000-000000000001/94000000-0000-4000-8000-000000000001/keynote-a1.pdf'),
  ('keynote-attachments', '92000000-0000-4000-8000-000000000001/public/institution-note.pdf');

set local role authenticated;
set local request.jwt.claim.sub = '91000000-0000-4000-8000-000000000001';
set local request.jwt.claims = '{"sub":"91000000-0000-4000-8000-000000000001","role":"authenticated","aal":"aal1"}';
select is((select count(*)::int from storage.objects where bucket_id = 'timetable-files'), 1,
  'Course Representative reads only timetable objects for explicitly assigned classes');
select is((select count(*)::int from storage.objects where bucket_id = 'keynote-attachments'), 2,
  'Course Representative reads class-scoped and published institution-wide keynote attachments');

set local request.jwt.claim.sub = '91000000-0000-4000-8000-000000000002';
set local request.jwt.claims = '{"sub":"91000000-0000-4000-8000-000000000002","role":"authenticated","aal":"aal1"}';
select is((select count(*)::int from storage.objects where bucket_id = 'timetable-files'), 1,
  'Verified Student reads only timetable objects for enrolled classes');
select is((select count(*)::int from storage.objects where bucket_id = 'keynote-attachments'), 2,
  'Verified Student reads class and institution-wide published keynote attachment paths');

set local request.jwt.claim.sub = '91000000-0000-4000-8000-000000000003';
set local request.jwt.claims = '{"sub":"91000000-0000-4000-8000-000000000003","role":"authenticated","aal":"aal2"}';
select is((select count(*)::int from storage.objects where bucket_id = 'timetable-files'), 2,
  'AAL2 Institution Admin reads all timetable objects inside their institution only');
select is((select count(*)::int from storage.objects where bucket_id = 'keynote-attachments'), 2,
  'AAL2 Institution Admin reads all keynote objects inside their institution only');
select ok(
  private.is_valid_admin_storage_write_path(
    'timetable-files',
    '92000000-0000-4000-8000-000000000001/94000000-0000-4000-8000-000000000001/new-timetable.pdf'
  ),
  'AAL2 Admin may write to an existing class inside their institution'
);
select ok(
  not private.is_valid_admin_storage_write_path(
    'timetable-files',
    '92000000-0000-4000-8000-000000000001/94000000-0000-4000-8000-000000000003/foreign-class.pdf'
  ),
  'AAL2 Admin cannot write a class object under the wrong institution path'
);
select ok(
  not private.is_valid_admin_storage_write_path(
    'timetable-files',
    '92000000-0000-4000-8000-000000000001/94000000-0000-4000-8000-000000000099/missing-class.pdf'
  ),
  'AAL2 Admin cannot write to a nonexistent class path'
);
select ok(
  private.is_valid_admin_storage_write_path(
    'keynote-attachments',
    '92000000-0000-4000-8000-000000000001/public/institution-note.pdf'
  ),
  'AAL2 Admin may write institution-wide keynote attachments'
);
select ok(
  not private.is_valid_admin_storage_write_path(
    'timetable-files',
    '92000000-0000-4000-8000-000000000001/public/invalid-timetable.pdf'
  ),
  'Timetable files cannot use the institution-wide keynote path'
);

select ok(
  not private.is_valid_admin_storage_write_path(
    'timetable-files',
    '92000000-0000-4000-8000-000000000001/94000000-0000-4000-8000-000000000001/folder/file.pdf'
  )
  and not private.is_valid_admin_storage_write_path(
    'timetable-files',
    '92000000-0000-4000-8000-000000000001/94000000-0000-4000-8000-000000000001/../file.pdf'
  ),
  'AAL2 Admin upload paths reject nested and traversal filename segments'
);

set local request.jwt.claim.sub = '91000000-0000-4000-8000-000000000001';
set local request.jwt.claims = '{"sub":"91000000-0000-4000-8000-000000000001","role":"authenticated","aal":"aal1"}';
select ok(
  not private.is_valid_admin_storage_write_path(
    'timetable-files',
    '92000000-0000-4000-8000-000000000001/94000000-0000-4000-8000-000000000001/rep-upload.pdf'
  ),
  'Course Representative cannot write timetable objects even for an assigned class'
);

set local request.jwt.claim.sub = '91000000-0000-4000-8000-000000000004';
set local request.jwt.claims = '{"sub":"91000000-0000-4000-8000-000000000004","role":"authenticated","aal":"aal1"}';
select is((select count(*)::int from storage.objects where bucket_id = 'timetable-files'), 1,
  'A Student in another institution cannot read first-institution objects');

reset role;
select ok(
  not exists (
    select 1 from storage.buckets
    where id in ('avatars', 'timetable-files', 'keynote-attachments')
      and public is distinct from false
  ),
  'All Class Clock Storage buckets remain private'
);
select is(
  (select allowed_mime_types from storage.buckets where id = 'avatars'),
  array['image/jpeg', 'image/png', 'image/webp']::text[],
  'Avatar bucket accepts only JPEG, PNG and WebP images'
);
select is(
  (select allowed_mime_types from storage.buckets where id = 'timetable-files'),
  array[
    'application/pdf', 'image/jpeg', 'image/png', 'image/webp',
    'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet', 'text/csv'
  ]::text[],
  'Timetable bucket accepts only PDF and supported raster images'
);
select is(
  (select allowed_mime_types from storage.buckets where id = 'keynote-attachments'),
  array[
    'application/pdf', 'image/jpeg', 'image/png', 'image/webp',
    'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
    'application/vnd.openxmlformats-officedocument.presentationml.presentation',
    'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
    'text/csv', 'text/plain'
  ]::text[],
  'Keynote bucket accepts only supported documents and raster images'
);
select ok(
  (select file_size_limit = 5242880 from storage.buckets where id = 'avatars')
  and (select file_size_limit = 10485760 from storage.buckets where id = 'timetable-files')
  and (select file_size_limit = 20971520 from storage.buckets where id = 'keynote-attachments'),
  'Storage bucket size limits remain bounded at 5, 10 and 20 MiB'
);

select ok(
  not private.can_access_class_storage_object(
    'timetable-files',
    'not-a-uuid/94000000-0000-4000-8000-000000000001/forged.pdf'
  ),
  'Malformed object paths fail closed'
);
select ok(
  not private.can_access_class_storage_object(
    'timetable-files',
    '92000000-0000-4000-8000-000000000001/94000000-0000-4000-8000-000000000001/folder/file.pdf'
  )
  and not private.can_access_class_storage_object(
    'timetable-files',
    '92000000-0000-4000-8000-000000000001/94000000-0000-4000-8000-000000000001/..'
  ),
  'Storage reads reject nested and traversal filename segments'
);

reset role;
set local role authenticated;
set local request.jwt.claim.sub = '91000000-0000-4000-8000-000000000001';
set local request.jwt.claims = '{"sub":"91000000-0000-4000-8000-000000000001","role":"authenticated","aal":"aal1"}';
select ok(
  not private.can_access_class_storage_object(
    'timetable-files',
    '92000000-0000-4000-8000-000000000001/94000000-0000-4000-8000-000000000002/forged.pdf'
  ),
  'Course Representative cannot resolve an unassigned class object'
);

reset role;
set local role anon;
select is((select count(*)::int from storage.objects), 0,
  'Anonymous users cannot read objects in private Storage buckets');

select * from finish();
rollback;
