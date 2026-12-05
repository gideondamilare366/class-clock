\set ON_ERROR_STOP on

INSERT INTO institutions (id, name, slug) VALUES
  ('inst-a', 'Institution A', 'institution-a'),
  ('inst-b', 'Institution B', 'institution-b');

INSERT INTO user_profiles (id, display_name) VALUES
  ('student-a', 'Student A'),
  ('student-b', 'Student B'),
  ('admin-a', 'Admin A');

INSERT INTO institution_memberships (id, institution_id, user_id, role) VALUES
  ('member-a', 'inst-a', 'student-a', 'student'),
  ('member-b', 'inst-b', 'student-b', 'student'),
  ('admin-member-a', 'inst-a', 'admin-a', 'admin');

INSERT INTO student_profiles (user_id, institution_id, matric_number) VALUES
  ('student-a', 'inst-a', 'FUADSI/A/001'),
  ('student-b', 'inst-b', 'OTHER/B/001');

INSERT INTO courses (id, institution_id, code, title, credit_units) VALUES
  ('course-a', 'inst-a', 'COS201', 'Computer Science A', 3),
  ('course-b', 'inst-b', 'COS201', 'Computer Science B', 3);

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
  IF profile_count <> 2 THEN
    RAISE EXCEPTION 'Admin should see two profiles in institution A, received %', profile_count;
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
