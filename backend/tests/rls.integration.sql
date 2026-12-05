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

INSERT INTO courses (id, institution_id, code, title, credit_units) VALUES
  ('course-a', 'inst-a', 'COS201', 'Computer Science A', 3),
  ('course-b', 'inst-b', 'COS201', 'Computer Science B', 3);

-- A student must see only the course records in their active institution.
BEGIN;
SET LOCAL ROLE class_clock_runtime;
SELECT set_config('app.user_id', 'student-a', true);
SELECT set_config('app.institution_id', 'inst-a', true);
DO $$
DECLARE visible_count INTEGER;
BEGIN
  SELECT count(*) INTO visible_count FROM courses;
  IF visible_count <> 1 THEN
    RAISE EXCEPTION 'expected 1 institution-scoped course, received %', visible_count;
  END IF;
END
$$;
ROLLBACK;

-- An Admin may create records in their own institution, not another institution.
BEGIN;
SET LOCAL ROLE class_clock_runtime;
SELECT set_config('app.user_id', 'admin-a', true);
SELECT set_config('app.institution_id', 'inst-a', true);
INSERT INTO courses (id, institution_id, code, title, credit_units)
VALUES ('course-a2', 'inst-a', 'COS202', 'Computer Science A2', 2);
DO $$
DECLARE visible_count INTEGER;
BEGIN
  SELECT count(*) INTO visible_count FROM courses WHERE institution_id = 'inst-b';
  IF visible_count <> 0 THEN
    RAISE EXCEPTION 'Admin accessed a different institution';
  END IF;
END
$$;
ROLLBACK;

-- Missing tenant context must deny access by default.
BEGIN;
SET LOCAL ROLE class_clock_runtime;
SELECT set_config('app.user_id', 'student-a', true);
DO $$
DECLARE visible_count INTEGER;
BEGIN
  SELECT count(*) INTO visible_count FROM courses;
  IF visible_count <> 0 THEN
    RAISE EXCEPTION 'missing institution context must return no rows';
  END IF;
END
$$;
ROLLBACK;
