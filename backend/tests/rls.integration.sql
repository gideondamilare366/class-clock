\set ON_ERROR_STOP on

-- The runtime role must never hard-delete domain records, and every public
-- application table must force row-level security.
DO $hardening$
DECLARE
  unsafe_table_count INTEGER;
  app_direct_grant_count INTEGER;
BEGIN
  SELECT count(*) INTO unsafe_table_count
  FROM pg_class c
  JOIN pg_namespace n ON n.oid = c.relnamespace
  WHERE n.nspname = 'public'
    AND c.relkind = 'r'
    AND (NOT c.relrowsecurity OR NOT c.relforcerowsecurity);

  IF unsafe_table_count <> 0 THEN
    RAISE EXCEPTION 'expected FORCE RLS on every public table; found % unsafe tables', unsafe_table_count;
  END IF;

  SELECT count(*) INTO unsafe_table_count
  FROM pg_class c
  JOIN pg_namespace n ON n.oid = c.relnamespace
  WHERE n.nspname = 'public'
    AND c.relkind = 'r'
    AND has_table_privilege('class_clock_runtime', c.oid, 'DELETE');

  IF unsafe_table_count <> 0 THEN
    RAISE EXCEPTION 'runtime role unexpectedly has DELETE on % public tables', unsafe_table_count;
  END IF;

  IF EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'class_clock_app') THEN
    SELECT count(*) INTO app_direct_grant_count
    FROM information_schema.role_table_grants
    WHERE table_schema = 'public'
      AND grantee = 'class_clock_app';

    IF app_direct_grant_count <> 0 THEN
      RAISE EXCEPTION 'application login has % direct table grants; it must inherit reviewed grants only', app_direct_grant_count;
    END IF;

    SELECT count(*) INTO unsafe_table_count
    FROM pg_class c
    JOIN pg_namespace n ON n.oid = c.relnamespace
    WHERE n.nspname = 'public'
      AND c.relkind = 'r'
      AND has_table_privilege('class_clock_app', c.oid, 'DELETE');

    IF unsafe_table_count <> 0 THEN
      RAISE EXCEPTION 'application login unexpectedly has DELETE on % public tables', unsafe_table_count;
    END IF;
  END IF;
END
$hardening$;
INSERT INTO institutions (id, name, slug) VALUES
  ('inst-a', 'Institution A', 'institution-a'),
  ('inst-b', 'Institution B', 'institution-b');

INSERT INTO user_profiles (id, display_name) VALUES
  ('student-a', 'Student A'),
  ('student-b', 'Student B'),
  ('admin-a', 'Admin A'),
  ('rep-a', 'Representative A');

INSERT INTO institution_memberships (id, institution_id, user_id, role) VALUES
  ('member-a', 'inst-a', 'student-a', 'student'),
  ('member-b', 'inst-b', 'student-b', 'student'),
  ('admin-member-a', 'inst-a', 'admin-a', 'admin'),
  ('rep-member-a', 'inst-a', 'rep-a', 'course_representative');

INSERT INTO student_profiles (user_id, institution_id, matric_number) VALUES
  ('student-a', 'inst-a', 'FUADSI/A/001'),
  ('student-b', 'inst-b', 'OTHER/B/001');

INSERT INTO courses (id, institution_id, code, title, credit_units) VALUES
  ('course-a', 'inst-a', 'COS201', 'Computer Science A', 3),
  ('course-b', 'inst-b', 'COS201', 'Computer Science B', 3);

INSERT INTO academic_sessions (id, institution_id, label, starts_on, ends_on)
VALUES ('session-a', 'inst-a', '2026/2027', '2026-09-01', '2027-08-31');

INSERT INTO semesters (id, institution_id, academic_session_id, name, starts_on, ends_on)
VALUES ('semester-a', 'inst-a', 'session-a', 'First Semester', '2026-09-01', '2027-01-31');

INSERT INTO course_offerings (id, institution_id, course_id, semester_id)
VALUES ('offering-a', 'inst-a', 'course-a', 'semester-a');

-- A student sees only records in their institution and their own user profile.
BEGIN;
SET LOCAL ROLE class_clock_runtime;
SELECT set_config('app.user_id', 'student-a', true);
SELECT set_config('app.institution_id', 'inst-a', true);
DO $test$
DECLARE visible_count INTEGER;
DECLARE profile_count INTEGER;
BEGIN
  SELECT count(*) INTO visible_count FROM courses;
  IF visible_count <> 1 THEN
    RAISE EXCEPTION 'expected 1 institution-scoped course, received %', visible_count;
  END IF;

  SELECT count(*) INTO profile_count FROM user_profiles;
  IF profile_count <> 1 THEN
    RAISE EXCEPTION 'student should see only their own user profile, received % profiles', profile_count;
  END IF;

  SELECT count(*) INTO profile_count FROM student_profiles;
  IF profile_count <> 1 THEN
    RAISE EXCEPTION 'student should see only their institution profile, received % profiles', profile_count;
  END IF;

  SELECT count(*) INTO visible_count FROM institution_memberships;
  IF visible_count <> 1 THEN
    RAISE EXCEPTION 'student should see only their active institution membership, received % memberships', visible_count;
  END IF;
END
$test$;
ROLLBACK;

-- An Admin can read profiles in their institution, but not another institution.
BEGIN;
SET LOCAL ROLE class_clock_runtime;
SELECT set_config('app.user_id', 'admin-a', true);
SELECT set_config('app.institution_id', 'inst-a', true);
DO $test$
DECLARE profile_count INTEGER;
BEGIN
  SELECT count(*) INTO profile_count FROM user_profiles;
  IF profile_count <> 3 THEN
    RAISE EXCEPTION 'Admin should see three profiles in institution A, received %', profile_count;
  END IF;
END
$test$;
ROLLBACK;

-- An Admin may create records in their own institution.
BEGIN;
SET LOCAL ROLE class_clock_runtime;
SELECT set_config('app.user_id', 'admin-a', true);
SELECT set_config('app.institution_id', 'inst-a', true);
INSERT INTO courses (id, institution_id, code, title, credit_units)
VALUES ('course-a2', 'inst-a', 'COS202', 'Computer Science A2', 2);
DO $test$
DECLARE visible_count INTEGER;
BEGIN
  SELECT count(*) INTO visible_count FROM courses WHERE institution_id = 'inst-b';
  IF visible_count <> 0 THEN
    RAISE EXCEPTION 'Admin accessed a different institution';
  END IF;
END
$test$;
ROLLBACK;

-- An Admin cannot insert a course into another institution.
BEGIN;
SET LOCAL ROLE class_clock_runtime;
SELECT set_config('app.user_id', 'admin-a', true);
SELECT set_config('app.institution_id', 'inst-a', true);
DO $test$
BEGIN
  BEGIN
    INSERT INTO courses (id, institution_id, code, title, credit_units)
    VALUES ('course-b-denied', 'inst-b', 'COS299', 'Forbidden Course', 2);
    RAISE EXCEPTION 'cross-institution insert unexpectedly succeeded';
  EXCEPTION
    WHEN insufficient_privilege THEN NULL;
  END;
END
$test$;
ROLLBACK;

-- An Admin cannot grant another Admin role. Only Super Admin may do that.
BEGIN;
SET LOCAL ROLE class_clock_runtime;
SELECT set_config('app.user_id', 'admin-a', true);
SELECT set_config('app.institution_id', 'inst-a', true);
DO $test$
BEGIN
  BEGIN
    INSERT INTO institution_memberships (id, institution_id, user_id, role)
    VALUES ('admin-grant-denied', 'inst-a', 'student-b', 'admin');
    RAISE EXCEPTION 'Admin role grant unexpectedly succeeded';
  EXCEPTION
    WHEN insufficient_privilege THEN NULL;
  END;
END
$test$;
ROLLBACK;

-- A valid user cannot switch to another institution by changing only the tenant context.
BEGIN;
SET LOCAL ROLE class_clock_runtime;
SELECT set_config('app.user_id', 'student-a', true);
SELECT set_config('app.institution_id', 'inst-b', true);
DO $test$
DECLARE visible_count INTEGER;
BEGIN
  SELECT count(*) INTO visible_count FROM courses;
  IF visible_count <> 0 THEN
    RAISE EXCEPTION 'user without membership accessed another institution';
  END IF;
END
$test$;
ROLLBACK;

 
-- Audit attribution fields cannot be forged by an Admin acting for another user.
BEGIN;
SET LOCAL ROLE class_clock_runtime;
SELECT set_config('app.user_id', 'admin-a', true);
SELECT set_config('app.institution_id', 'inst-a', true);
DO $test$
BEGIN
  BEGIN
    INSERT INTO timetable_entries (
      id, institution_id, course_offering_id, day_of_week, starts_at, ends_at,
      status, created_by_user_id
    ) VALUES (
      'spoofed-entry', 'inst-a', 'offering-a', 1, '09:00', '10:00',
      'draft', 'student-a'
    );
    RAISE EXCEPTION 'spoofed timetable author unexpectedly succeeded';
  EXCEPTION WHEN raise_exception THEN
    IF SQLERRM = 'spoofed timetable author unexpectedly succeeded' THEN
      RAISE;
    END IF;
  END;

  BEGIN
    INSERT INTO announcements (
      id, institution_id, title, body, audience, status, created_by_user_id
    ) VALUES (
      'spoofed-announcement', 'inst-a', 'Test', 'Test body',
      'institution', 'draft', 'student-a'
    );
    RAISE EXCEPTION 'spoofed announcement author unexpectedly succeeded';
  EXCEPTION WHEN raise_exception THEN
    IF SQLERRM = 'spoofed announcement author unexpectedly succeeded' THEN
      RAISE;
    END IF;
  END;

  BEGIN
    INSERT INTO course_representative_assignments (
      id, institution_id, course_offering_id, user_id, assigned_by_user_id
    ) VALUES (
      'spoofed-assignment', 'inst-a', 'offering-a', 'rep-a', 'student-a'
    );
    RAISE EXCEPTION 'spoofed assignment actor unexpectedly succeeded';
  EXCEPTION WHEN raise_exception THEN
    IF SQLERRM = 'spoofed assignment actor unexpectedly succeeded' THEN
      RAISE;
    END IF;
  END;
END
$test$;
ROLLBACK;

-- Missing tenant context must deny access by default.
BEGIN;
SET LOCAL ROLE class_clock_runtime;
SELECT set_config('app.user_id', 'student-a', true);
DO $test$
DECLARE visible_count INTEGER;
BEGIN
  SELECT count(*) INTO visible_count FROM courses;
  IF visible_count <> 0 THEN
    RAISE EXCEPTION 'missing institution context must return no rows';
  END IF;
END
$test$;
ROLLBACK;
