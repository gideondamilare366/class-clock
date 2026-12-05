-- Class Clock PostgreSQL schema.
-- Applied by a privileged migration role. The Worker uses class_clock_runtime.

CREATE SCHEMA IF NOT EXISTS app;

DO $func$
BEGIN
  IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'class_clock_runtime') THEN
    CREATE ROLE class_clock_runtime NOLOGIN NOSUPERUSER NOCREATEDB NOCREATEROLE NOINHERIT NOREPLICATION;
  END IF;
END
$func$;

CREATE TABLE institutions (
  id TEXT PRIMARY KEY,
  name TEXT NOT NULL,
  slug TEXT NOT NULL UNIQUE,
  status TEXT NOT NULL DEFAULT 'active'
    CHECK (status IN ('active', 'suspended', 'archived')),
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE TABLE campuses (
  id TEXT PRIMARY KEY,
  institution_id TEXT NOT NULL REFERENCES institutions(id) ON DELETE RESTRICT,
  name TEXT NOT NULL,
  code TEXT,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  UNIQUE (id, institution_id),
  UNIQUE (institution_id, name),
  UNIQUE (institution_id, code)
);

CREATE TABLE faculties (
  id TEXT PRIMARY KEY,
  institution_id TEXT NOT NULL REFERENCES institutions(id) ON DELETE RESTRICT,
  name TEXT NOT NULL,
  code TEXT,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  UNIQUE (id, institution_id),
  UNIQUE (institution_id, name),
  UNIQUE (institution_id, code)
);

CREATE TABLE departments (
  id TEXT PRIMARY KEY,
  institution_id TEXT NOT NULL REFERENCES institutions(id) ON DELETE RESTRICT,
  faculty_id TEXT,
  name TEXT NOT NULL,
  code TEXT,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  UNIQUE (id, institution_id),
  UNIQUE (institution_id, name),
  UNIQUE (institution_id, code),
  FOREIGN KEY (faculty_id, institution_id)
    REFERENCES faculties(id, institution_id) ON DELETE RESTRICT
);

CREATE TABLE academic_sessions (
  id TEXT PRIMARY KEY,
  institution_id TEXT NOT NULL REFERENCES institutions(id) ON DELETE RESTRICT,
  label TEXT NOT NULL,
  starts_on DATE NOT NULL,
  ends_on DATE NOT NULL,
  status TEXT NOT NULL DEFAULT 'planned'
    CHECK (status IN ('planned', 'active', 'completed', 'archived')),
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  UNIQUE (id, institution_id),
  UNIQUE (institution_id, label),
  CHECK (starts_on < ends_on)
);

CREATE TABLE semesters (
  id TEXT PRIMARY KEY,
  institution_id TEXT NOT NULL REFERENCES institutions(id) ON DELETE RESTRICT,
  academic_session_id TEXT NOT NULL,
  name TEXT NOT NULL,
  starts_on DATE NOT NULL,
  ends_on DATE NOT NULL,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  UNIQUE (id, institution_id),
  UNIQUE (academic_session_id, name),
  FOREIGN KEY (academic_session_id, institution_id)
    REFERENCES academic_sessions(id, institution_id) ON DELETE RESTRICT,
  CHECK (starts_on < ends_on)
);

-- id is the verified identity-provider subject. Passwords and sessions belong
-- to the authentication provider and are never stored in this domain table.
CREATE TABLE user_profiles (
  id TEXT PRIMARY KEY,
  display_name TEXT NOT NULL,
  status TEXT NOT NULL DEFAULT 'active'
    CHECK (status IN ('active', 'suspended', 'deleted')),
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE TABLE institution_memberships (
  id TEXT PRIMARY KEY,
  institution_id TEXT NOT NULL REFERENCES institutions(id) ON DELETE RESTRICT,
  user_id TEXT NOT NULL REFERENCES user_profiles(id) ON DELETE RESTRICT,
  role TEXT NOT NULL CHECK (role IN ('student', 'course_representative', 'admin')),
  status TEXT NOT NULL DEFAULT 'active'
    CHECK (status IN ('active', 'suspended', 'revoked')),
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  UNIQUE (id, institution_id),
  UNIQUE (institution_id, user_id),
  UNIQUE (user_id, institution_id)
);

CREATE TABLE platform_roles (
  id TEXT PRIMARY KEY,
  user_id TEXT NOT NULL REFERENCES user_profiles(id) ON DELETE RESTRICT,
  role TEXT NOT NULL CHECK (role = 'super_admin'),
  granted_by_user_id TEXT REFERENCES user_profiles(id) ON DELETE RESTRICT,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  UNIQUE (user_id, role)
);

CREATE TABLE student_profiles (
  user_id TEXT NOT NULL,
  institution_id TEXT NOT NULL,
  department_id TEXT,
  matric_number TEXT NOT NULL,
  academic_level TEXT,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  PRIMARY KEY (user_id, institution_id),
  UNIQUE (institution_id, matric_number),
  FOREIGN KEY (user_id, institution_id)
    REFERENCES institution_memberships(user_id, institution_id) ON DELETE RESTRICT,
  FOREIGN KEY (department_id, institution_id)
    REFERENCES departments(id, institution_id) ON DELETE RESTRICT
);

CREATE TABLE courses (
  id TEXT PRIMARY KEY,
  institution_id TEXT NOT NULL REFERENCES institutions(id) ON DELETE RESTRICT,
  department_id TEXT,
  code TEXT NOT NULL,
  title TEXT NOT NULL,
  credit_units SMALLINT NOT NULL CHECK (credit_units BETWEEN 0 AND 30),
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  UNIQUE (id, institution_id),
  UNIQUE (institution_id, code),
  FOREIGN KEY (department_id, institution_id)
    REFERENCES departments(id, institution_id) ON DELETE RESTRICT
);

CREATE TABLE course_offerings (
  id TEXT PRIMARY KEY,
  institution_id TEXT NOT NULL REFERENCES institutions(id) ON DELETE RESTRICT,
  course_id TEXT NOT NULL,
  semester_id TEXT NOT NULL,
  lecturer_name TEXT,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  UNIQUE (id, institution_id),
  UNIQUE (course_id, semester_id),
  FOREIGN KEY (course_id, institution_id)
    REFERENCES courses(id, institution_id) ON DELETE RESTRICT,
  FOREIGN KEY (semester_id, institution_id)
    REFERENCES semesters(id, institution_id) ON DELETE RESTRICT
);

CREATE TABLE course_enrollments (
  id TEXT PRIMARY KEY,
  institution_id TEXT NOT NULL,
  course_offering_id TEXT NOT NULL,
  student_user_id TEXT NOT NULL,
  status TEXT NOT NULL DEFAULT 'enrolled'
    CHECK (status IN ('enrolled', 'dropped', 'completed')),
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  UNIQUE (course_offering_id, student_user_id),
  FOREIGN KEY (course_offering_id, institution_id)
    REFERENCES course_offerings(id, institution_id) ON DELETE RESTRICT,
  FOREIGN KEY (student_user_id, institution_id)
    REFERENCES institution_memberships(user_id, institution_id) ON DELETE RESTRICT
);

CREATE TABLE course_representative_assignments (
  id TEXT PRIMARY KEY,
  institution_id TEXT NOT NULL,
  course_offering_id TEXT NOT NULL,
  user_id TEXT NOT NULL,
  assigned_by_user_id TEXT NOT NULL REFERENCES user_profiles(id) ON DELETE RESTRICT,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  UNIQUE (course_offering_id, user_id),
  FOREIGN KEY (course_offering_id, institution_id)
    REFERENCES course_offerings(id, institution_id) ON DELETE RESTRICT,
  FOREIGN KEY (user_id, institution_id)
    REFERENCES institution_memberships(user_id, institution_id) ON DELETE RESTRICT
);

CREATE TABLE venues (
  id TEXT PRIMARY KEY,
  institution_id TEXT NOT NULL REFERENCES institutions(id) ON DELETE RESTRICT,
  campus_id TEXT,
  name TEXT NOT NULL,
  code TEXT,
  capacity INTEGER CHECK (capacity IS NULL OR capacity >= 0),
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  UNIQUE (id, institution_id),
  UNIQUE (institution_id, name),
  UNIQUE (institution_id, code),
  FOREIGN KEY (campus_id, institution_id)
    REFERENCES campuses(id, institution_id) ON DELETE RESTRICT
);

CREATE TABLE timetable_entries (
  id TEXT PRIMARY KEY,
  institution_id TEXT NOT NULL,
  course_offering_id TEXT NOT NULL,
  venue_id TEXT,
  day_of_week SMALLINT NOT NULL CHECK (day_of_week BETWEEN 0 AND 6),
  starts_at TIME NOT NULL,
  ends_at TIME NOT NULL,
  status TEXT NOT NULL DEFAULT 'draft'
    CHECK (status IN ('draft', 'published', 'cancelled')),
  created_by_user_id TEXT NOT NULL REFERENCES user_profiles(id) ON DELETE RESTRICT,
  published_by_user_id TEXT REFERENCES user_profiles(id) ON DELETE RESTRICT,
  published_at TIMESTAMPTZ,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  UNIQUE (id, institution_id),
  FOREIGN KEY (course_offering_id, institution_id)
    REFERENCES course_offerings(id, institution_id) ON DELETE RESTRICT,
  FOREIGN KEY (venue_id, institution_id)
    REFERENCES venues(id, institution_id) ON DELETE RESTRICT,
  CHECK (starts_at < ends_at),
  CHECK (
    (status = 'published' AND published_at IS NOT NULL AND published_by_user_id IS NOT NULL)
    OR (status = 'draft' AND published_at IS NULL AND published_by_user_id IS NULL)
    OR status = 'cancelled'
  )
);

CREATE TABLE announcements (
  id TEXT PRIMARY KEY,
  institution_id TEXT NOT NULL REFERENCES institutions(id) ON DELETE RESTRICT,
  department_id TEXT,
  course_offering_id TEXT,
  title TEXT NOT NULL,
  body TEXT NOT NULL,
  audience TEXT NOT NULL CHECK (audience IN ('institution', 'department', 'course')),
  status TEXT NOT NULL DEFAULT 'draft'
    CHECK (status IN ('draft', 'published', 'archived')),
  created_by_user_id TEXT NOT NULL REFERENCES user_profiles(id) ON DELETE RESTRICT,
  published_by_user_id TEXT REFERENCES user_profiles(id) ON DELETE RESTRICT,
  published_at TIMESTAMPTZ,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  UNIQUE (id, institution_id),
  FOREIGN KEY (department_id, institution_id)
    REFERENCES departments(id, institution_id) ON DELETE RESTRICT,
  FOREIGN KEY (course_offering_id, institution_id)
    REFERENCES course_offerings(id, institution_id) ON DELETE RESTRICT,
  CHECK (
    (status = 'published' AND published_at IS NOT NULL AND published_by_user_id IS NOT NULL)
    OR (status = 'draft' AND published_at IS NULL AND published_by_user_id IS NULL)
    OR status = 'archived'
  ),
  CHECK (
    (audience = 'institution' AND department_id IS NULL AND course_offering_id IS NULL)
    OR (audience = 'department' AND department_id IS NOT NULL AND course_offering_id IS NULL)
    OR (audience = 'course' AND course_offering_id IS NOT NULL)
  )
);

CREATE TABLE audit_events (
  id TEXT PRIMARY KEY,
  actor_user_id TEXT REFERENCES user_profiles(id) ON DELETE RESTRICT,
  institution_id TEXT REFERENCES institutions(id) ON DELETE RESTRICT,
  action TEXT NOT NULL,
  target_type TEXT NOT NULL,
  target_id TEXT,
  outcome TEXT NOT NULL CHECK (outcome IN ('success', 'denied', 'failure')),
  details JSONB NOT NULL DEFAULT '{}'::jsonb,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE INDEX idx_memberships_user ON institution_memberships(user_id, status);
CREATE INDEX idx_departments_faculty ON departments(faculty_id, institution_id);
CREATE INDEX idx_courses_department ON courses(institution_id, department_id);
CREATE INDEX idx_offerings_semester ON course_offerings(institution_id, semester_id);
CREATE INDEX idx_enrollments_student ON course_enrollments(institution_id, student_user_id, status);
CREATE INDEX idx_rep_assignments_user ON course_representative_assignments(institution_id, user_id);
CREATE INDEX idx_timetable_offering ON timetable_entries(institution_id, course_offering_id, day_of_week);
CREATE INDEX idx_timetable_status ON timetable_entries(institution_id, status, day_of_week);
CREATE INDEX idx_announcements_audience ON announcements(institution_id, status, audience);
CREATE INDEX idx_audit_institution_created ON audit_events(institution_id, created_at DESC);
CREATE INDEX idx_audit_actor_created ON audit_events(actor_user_id, created_at DESC);

CREATE OR REPLACE FUNCTION app.current_user_id()
RETURNS TEXT
LANGUAGE SQL
STABLE
AS $func$
  SELECT NULLIF(current_setting('app.user_id', true), '')
$func$;

CREATE OR REPLACE FUNCTION app.current_institution_id()
RETURNS TEXT
LANGUAGE SQL
STABLE
AS $func$
  SELECT NULLIF(current_setting('app.institution_id', true), '')
$func$;

CREATE OR REPLACE FUNCTION app.is_super_admin()
RETURNS BOOLEAN
LANGUAGE SQL
STABLE
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $func$
  SELECT EXISTS (
    SELECT 1 FROM public.platform_roles pr
    WHERE pr.user_id = app.current_user_id()
      AND pr.role = 'super_admin'
  )
$func$;

CREATE OR REPLACE FUNCTION app.has_institution_role(required_role TEXT)
RETURNS BOOLEAN
LANGUAGE SQL
STABLE
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $func$
  SELECT EXISTS (
    SELECT 1 FROM public.institution_memberships im
    WHERE im.user_id = app.current_user_id()
      AND im.institution_id = app.current_institution_id()
      AND im.role = required_role
      AND im.status = 'active'
  )
$func$;

CREATE OR REPLACE FUNCTION app.is_institution_member()
RETURNS BOOLEAN
LANGUAGE SQL
STABLE
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $func$
  SELECT EXISTS (
    SELECT 1 FROM public.institution_memberships im
    WHERE im.user_id = app.current_user_id()
      AND im.institution_id = app.current_institution_id()
      AND im.status = 'active'
  )
$func$;


CREATE OR REPLACE FUNCTION app.is_course_representative(offering_id TEXT)
RETURNS BOOLEAN
LANGUAGE SQL
STABLE
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $func$
  SELECT EXISTS (
    SELECT 1 FROM public.course_representative_assignments cra
    JOIN public.institution_memberships im
      ON im.user_id = cra.user_id
     AND im.institution_id = cra.institution_id
    WHERE cra.user_id = app.current_user_id()
      AND cra.institution_id = app.current_institution_id()
      AND cra.course_offering_id = offering_id
      AND im.role = 'course_representative'
      AND im.status = 'active'
  )
$func$;

CREATE OR REPLACE FUNCTION app.enforce_student_membership_role()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $func$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM public.institution_memberships im
    WHERE im.user_id = NEW.user_id
      AND im.institution_id = NEW.institution_id
      AND im.role = 'student'
      AND im.status = 'active'
  ) THEN
    RAISE EXCEPTION 'student profile requires an active student membership';
  END IF;
  RETURN NEW;
END
$func$;

CREATE TRIGGER student_profile_requires_student_membership
BEFORE INSERT OR UPDATE ON student_profiles
FOR EACH ROW EXECUTE FUNCTION app.enforce_student_membership_role();

CREATE OR REPLACE FUNCTION app.enforce_course_enrollment_student_role()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $func$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM public.institution_memberships im
    WHERE im.user_id = NEW.student_user_id
      AND im.institution_id = NEW.institution_id
      AND im.role = 'student'
      AND im.status = 'active'
  ) THEN
    RAISE EXCEPTION 'course enrollment requires an active student membership';
  END IF;
  RETURN NEW;
END
$func$;

CREATE TRIGGER course_enrollment_requires_student_membership
BEFORE INSERT OR UPDATE ON course_enrollments
FOR EACH ROW EXECUTE FUNCTION app.enforce_course_enrollment_student_role();

CREATE OR REPLACE FUNCTION app.enforce_course_representative_role()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $func$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM public.institution_memberships im
    WHERE im.user_id = NEW.user_id
      AND im.institution_id = NEW.institution_id
      AND im.role = 'course_representative'
      AND im.status = 'active'
  ) THEN
    RAISE EXCEPTION 'course representative assignment requires an active representative membership';
  END IF;
  RETURN NEW;
END
$func$;

CREATE TRIGGER assignment_requires_course_representative_membership
BEFORE INSERT OR UPDATE ON course_representative_assignments
FOR EACH ROW EXECUTE FUNCTION app.enforce_course_representative_role();

REVOKE ALL ON FUNCTION app.is_super_admin() FROM PUBLIC;
REVOKE ALL ON FUNCTION app.is_institution_member() FROM PUBLIC;
REVOKE ALL ON FUNCTION app.has_institution_role(TEXT) FROM PUBLIC;
REVOKE ALL ON FUNCTION app.is_course_representative(TEXT) FROM PUBLIC;
REVOKE ALL ON FUNCTION app.enforce_student_membership_role() FROM PUBLIC;
REVOKE ALL ON FUNCTION app.enforce_course_enrollment_student_role() FROM PUBLIC;
REVOKE ALL ON FUNCTION app.enforce_course_representative_role() FROM PUBLIC;
REVOKE ALL ON FUNCTION app.enforce_assignment_actor() FROM PUBLIC;
REVOKE ALL ON FUNCTION app.enforce_timetable_actor() FROM PUBLIC;
REVOKE ALL ON FUNCTION app.enforce_announcement_actor() FROM PUBLIC;

ALTER TABLE user_profiles ENABLE ROW LEVEL SECURITY;
ALTER TABLE user_profiles FORCE ROW LEVEL SECURITY;
ALTER TABLE institutions ENABLE ROW LEVEL SECURITY;
ALTER TABLE institutions FORCE ROW LEVEL SECURITY;
ALTER TABLE campuses ENABLE ROW LEVEL SECURITY;
ALTER TABLE campuses FORCE ROW LEVEL SECURITY;
ALTER TABLE faculties ENABLE ROW LEVEL SECURITY;
ALTER TABLE faculties FORCE ROW LEVEL SECURITY;
ALTER TABLE departments ENABLE ROW LEVEL SECURITY;
ALTER TABLE departments FORCE ROW LEVEL SECURITY;
ALTER TABLE academic_sessions ENABLE ROW LEVEL SECURITY;
ALTER TABLE academic_sessions FORCE ROW LEVEL SECURITY;
ALTER TABLE semesters ENABLE ROW LEVEL SECURITY;
ALTER TABLE semesters FORCE ROW LEVEL SECURITY;
ALTER TABLE institution_memberships ENABLE ROW LEVEL SECURITY;
ALTER TABLE platform_roles ENABLE ROW LEVEL SECURITY;
ALTER TABLE student_profiles ENABLE ROW LEVEL SECURITY;
ALTER TABLE student_profiles FORCE ROW LEVEL SECURITY;
ALTER TABLE courses ENABLE ROW LEVEL SECURITY;
ALTER TABLE courses FORCE ROW LEVEL SECURITY;
ALTER TABLE course_offerings ENABLE ROW LEVEL SECURITY;
ALTER TABLE course_offerings FORCE ROW LEVEL SECURITY;
ALTER TABLE course_enrollments ENABLE ROW LEVEL SECURITY;
ALTER TABLE course_enrollments FORCE ROW LEVEL SECURITY;
ALTER TABLE course_representative_assignments ENABLE ROW LEVEL SECURITY;
ALTER TABLE venues ENABLE ROW LEVEL SECURITY;
ALTER TABLE venues FORCE ROW LEVEL SECURITY;
ALTER TABLE timetable_entries ENABLE ROW LEVEL SECURITY;
ALTER TABLE timetable_entries FORCE ROW LEVEL SECURITY;
ALTER TABLE announcements ENABLE ROW LEVEL SECURITY;
ALTER TABLE announcements FORCE ROW LEVEL SECURITY;
ALTER TABLE audit_events ENABLE ROW LEVEL SECURITY;
ALTER TABLE audit_events FORCE ROW LEVEL SECURITY;

CREATE POLICY user_profiles_read ON user_profiles FOR SELECT
  USING (id = app.current_user_id()
    OR (
      app.current_institution_id() IS NOT NULL
      AND app.has_institution_role('admin')
      AND EXISTS (
        SELECT 1 FROM institution_memberships im
        WHERE im.user_id = user_profiles.id
          AND im.institution_id = app.current_institution_id()
          AND im.status = 'active'
      )
    )
    OR app.is_super_admin());


CREATE POLICY user_profiles_self_insert ON user_profiles FOR INSERT
  WITH CHECK (id = app.current_user_id());
CREATE POLICY user_profiles_self_update ON user_profiles FOR UPDATE
  USING (id = app.current_user_id())
  WITH CHECK (id = app.current_user_id());

CREATE POLICY institutions_read ON institutions FOR SELECT
  USING ((id = app.current_institution_id() AND app.is_institution_member()) OR app.is_super_admin());
CREATE POLICY institutions_update ON institutions FOR UPDATE
  USING (app.is_super_admin()) WITH CHECK (app.is_super_admin());

CREATE POLICY campuses_read ON campuses FOR SELECT
  USING ((institution_id = app.current_institution_id() AND app.is_institution_member()) OR app.is_super_admin());
CREATE POLICY campuses_admin_write ON campuses FOR ALL
  USING (institution_id = app.current_institution_id() AND app.has_institution_role('admin') OR app.is_super_admin())
  WITH CHECK (institution_id = app.current_institution_id() AND app.has_institution_role('admin') OR app.is_super_admin());

CREATE POLICY faculties_read ON faculties FOR SELECT
  USING ((institution_id = app.current_institution_id() AND app.is_institution_member()) OR app.is_super_admin());
CREATE POLICY faculties_admin_write ON faculties FOR ALL
  USING (institution_id = app.current_institution_id() AND app.has_institution_role('admin') OR app.is_super_admin())
  WITH CHECK (institution_id = app.current_institution_id() AND app.has_institution_role('admin') OR app.is_super_admin());

CREATE POLICY departments_read ON departments FOR SELECT
  USING ((institution_id = app.current_institution_id() AND app.is_institution_member()) OR app.is_super_admin());
CREATE POLICY departments_admin_write ON departments FOR ALL
  USING (institution_id = app.current_institution_id() AND app.has_institution_role('admin') OR app.is_super_admin())
  WITH CHECK (institution_id = app.current_institution_id() AND app.has_institution_role('admin') OR app.is_super_admin());

CREATE POLICY academic_sessions_read ON academic_sessions FOR SELECT
  USING ((institution_id = app.current_institution_id() AND app.is_institution_member()) OR app.is_super_admin());
CREATE POLICY academic_sessions_admin_write ON academic_sessions FOR ALL
  USING (institution_id = app.current_institution_id() AND app.has_institution_role('admin') OR app.is_super_admin())
  WITH CHECK (institution_id = app.current_institution_id() AND app.has_institution_role('admin') OR app.is_super_admin());

CREATE POLICY semesters_read ON semesters FOR SELECT
  USING ((institution_id = app.current_institution_id() AND app.is_institution_member()) OR app.is_super_admin());
CREATE POLICY semesters_admin_write ON semesters FOR ALL
  USING (institution_id = app.current_institution_id() AND app.has_institution_role('admin') OR app.is_super_admin())
  WITH CHECK (institution_id = app.current_institution_id() AND app.has_institution_role('admin') OR app.is_super_admin());

CREATE POLICY memberships_read ON institution_memberships FOR SELECT
  USING ((user_id = app.current_user_id() AND institution_id = app.current_institution_id())
    OR (institution_id = app.current_institution_id() AND app.has_institution_role('admin'))
    OR app.is_super_admin());
CREATE POLICY memberships_admin_write ON institution_memberships FOR ALL
  USING (
    (institution_id = app.current_institution_id()
      AND app.has_institution_role('admin')
      AND role IN ('student', 'course_representative'))
    OR app.is_super_admin()
  )
  WITH CHECK (
    (institution_id = app.current_institution_id()
      AND app.has_institution_role('admin')
      AND role IN ('student', 'course_representative'))
    OR app.is_super_admin()
  );

CREATE POLICY platform_roles_read ON platform_roles FOR SELECT
  USING (user_id = app.current_user_id() OR app.is_super_admin());

CREATE POLICY student_profiles_read ON student_profiles FOR SELECT
  USING ((user_id = app.current_user_id() AND institution_id = app.current_institution_id() AND app.is_institution_member())
    OR (institution_id = app.current_institution_id() AND app.has_institution_role('admin'))
    OR app.is_super_admin());
CREATE POLICY student_profiles_admin_write ON student_profiles FOR ALL
  USING ((institution_id = app.current_institution_id() AND app.has_institution_role('admin')) OR app.is_super_admin())
  WITH CHECK ((institution_id = app.current_institution_id() AND app.has_institution_role('admin')) OR app.is_super_admin());

CREATE POLICY courses_read ON courses FOR SELECT
  USING ((institution_id = app.current_institution_id() AND app.is_institution_member()) OR app.is_super_admin());
CREATE POLICY courses_admin_write ON courses FOR ALL
  USING ((institution_id = app.current_institution_id() AND app.has_institution_role('admin')) OR app.is_super_admin())
  WITH CHECK ((institution_id = app.current_institution_id() AND app.has_institution_role('admin')) OR app.is_super_admin());

CREATE POLICY offerings_read ON course_offerings FOR SELECT
  USING ((institution_id = app.current_institution_id() AND app.is_institution_member()) OR app.is_super_admin());
CREATE POLICY offerings_admin_write ON course_offerings FOR ALL
  USING ((institution_id = app.current_institution_id() AND app.has_institution_role('admin')) OR app.is_super_admin())
  WITH CHECK ((institution_id = app.current_institution_id() AND app.has_institution_role('admin')) OR app.is_super_admin());

CREATE POLICY enrollments_read ON course_enrollments FOR SELECT
  USING ((student_user_id = app.current_user_id() AND institution_id = app.current_institution_id() AND app.is_institution_member())
    OR (institution_id = app.current_institution_id() AND app.has_institution_role('admin'))
    OR (institution_id = app.current_institution_id() AND app.is_course_representative(course_offering_id))
    OR app.is_super_admin());
CREATE POLICY enrollments_admin_write ON course_enrollments FOR ALL
  USING ((institution_id = app.current_institution_id() AND app.has_institution_role('admin')) OR app.is_super_admin())
  WITH CHECK ((institution_id = app.current_institution_id() AND app.has_institution_role('admin')) OR app.is_super_admin());

CREATE POLICY rep_assignments_read ON course_representative_assignments FOR SELECT
  USING ((user_id = app.current_user_id() AND institution_id = app.current_institution_id() AND app.is_institution_member())
    OR (institution_id = app.current_institution_id() AND app.has_institution_role('admin'))
    OR app.is_super_admin());
CREATE POLICY rep_assignments_admin_write ON course_representative_assignments FOR ALL
  USING ((institution_id = app.current_institution_id() AND app.has_institution_role('admin')) OR app.is_super_admin())
  WITH CHECK ((institution_id = app.current_institution_id() AND app.has_institution_role('admin')) OR app.is_super_admin());

CREATE POLICY venues_read ON venues FOR SELECT
  USING ((institution_id = app.current_institution_id() AND app.is_institution_member()) OR app.is_super_admin());
CREATE POLICY venues_admin_write ON venues FOR ALL
  USING ((institution_id = app.current_institution_id() AND app.has_institution_role('admin')) OR app.is_super_admin())
  WITH CHECK ((institution_id = app.current_institution_id() AND app.has_institution_role('admin')) OR app.is_super_admin());

CREATE POLICY timetable_read ON timetable_entries FOR SELECT
  USING (
    (institution_id = app.current_institution_id() AND app.is_institution_member() AND status = 'published')
    OR (institution_id = app.current_institution_id() AND app.has_institution_role('admin'))
    OR (institution_id = app.current_institution_id() AND app.is_course_representative(course_offering_id))
    OR app.is_super_admin()
  );
CREATE POLICY timetable_admin_or_rep_write ON timetable_entries FOR ALL
  USING (
    (institution_id = app.current_institution_id() AND app.has_institution_role('admin'))
    OR (institution_id = app.current_institution_id() AND app.is_course_representative(course_offering_id) AND status = 'draft')
    OR app.is_super_admin()
  )
  WITH CHECK (
    (institution_id = app.current_institution_id() AND app.has_institution_role('admin'))
    OR (institution_id = app.current_institution_id() AND app.is_course_representative(course_offering_id) AND status = 'draft')
    OR app.is_super_admin()
  );

CREATE POLICY announcements_read ON announcements FOR SELECT
  USING (
    (
      institution_id = app.current_institution_id()
      AND app.is_institution_member()
      AND status = 'published'
      AND (
        audience = 'institution'
        OR (
          audience = 'department'
          AND EXISTS (
            SELECT 1 FROM student_profiles sp
            WHERE sp.user_id = app.current_user_id()
              AND sp.institution_id = announcements.institution_id
              AND sp.department_id = announcements.department_id
          )
        )
        OR (
          audience = 'course'
          AND (
            EXISTS (
              SELECT 1 FROM course_enrollments ce
              WHERE ce.student_user_id = app.current_user_id()
                AND ce.institution_id = announcements.institution_id
                AND ce.course_offering_id = announcements.course_offering_id
                AND ce.status = 'enrolled'
            )
            OR app.is_course_representative(announcements.course_offering_id)
          )
        )
      )
    )
    OR (institution_id = app.current_institution_id() AND app.has_institution_role('admin'))
    OR app.is_super_admin()
  );
CREATE POLICY announcements_admin_write ON announcements FOR ALL
  USING ((institution_id = app.current_institution_id() AND app.has_institution_role('admin')) OR app.is_super_admin())
  WITH CHECK ((institution_id = app.current_institution_id() AND app.has_institution_role('admin')) OR app.is_super_admin());


CREATE OR REPLACE FUNCTION app.enforce_assignment_actor()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $func$
BEGIN
  IF TG_OP = 'INSERT' THEN
    IF NEW.assigned_by_user_id IS DISTINCT FROM app.current_user_id() THEN
      RAISE EXCEPTION 'assigned_by_user_id must match the authenticated actor';
    END IF;
  ELSIF NEW.assigned_by_user_id IS DISTINCT FROM OLD.assigned_by_user_id THEN
    RAISE EXCEPTION 'assigned_by_user_id is immutable';
  END IF;
  RETURN NEW;
END
$func$;

CREATE TRIGGER course_representative_assignment_actor
BEFORE INSERT OR UPDATE ON course_representative_assignments
FOR EACH ROW EXECUTE FUNCTION app.enforce_assignment_actor();

CREATE OR REPLACE FUNCTION app.enforce_timetable_actor()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $func$
BEGIN
  IF TG_OP = 'INSERT' THEN
    IF NEW.created_by_user_id IS DISTINCT FROM app.current_user_id() THEN
      RAISE EXCEPTION 'created_by_user_id must match the authenticated actor';
    END IF;

    IF NEW.status = 'published'
       AND NEW.published_by_user_id IS DISTINCT FROM app.current_user_id() THEN
      RAISE EXCEPTION 'published_by_user_id must match the publishing actor';
    END IF;
  ELSE
    IF NEW.created_by_user_id IS DISTINCT FROM OLD.created_by_user_id THEN
      RAISE EXCEPTION 'created_by_user_id is immutable';
    END IF;

    IF NEW.status = 'published' AND OLD.status <> 'published'
       AND NEW.published_by_user_id IS DISTINCT FROM app.current_user_id() THEN
      RAISE EXCEPTION 'published_by_user_id must match the publishing actor';
    END IF;

    IF OLD.status = 'published' AND NEW.status = 'published'
       AND NEW.published_by_user_id IS DISTINCT FROM OLD.published_by_user_id THEN
      RAISE EXCEPTION 'published_by_user_id is immutable after publication';
    END IF;
  END IF;

  RETURN NEW;
END
$func$;

CREATE TRIGGER timetable_entry_actor
BEFORE INSERT OR UPDATE ON timetable_entries
FOR EACH ROW EXECUTE FUNCTION app.enforce_timetable_actor();

CREATE OR REPLACE FUNCTION app.enforce_announcement_actor()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $func$
BEGIN
  IF TG_OP = 'INSERT' THEN
    IF NEW.created_by_user_id IS DISTINCT FROM app.current_user_id() THEN
      RAISE EXCEPTION 'created_by_user_id must match the authenticated actor';
    END IF;

    IF NEW.status = 'published'
       AND NEW.published_by_user_id IS DISTINCT FROM app.current_user_id() THEN
      RAISE EXCEPTION 'published_by_user_id must match the publishing actor';
    END IF;
  ELSE
    IF NEW.created_by_user_id IS DISTINCT FROM OLD.created_by_user_id THEN
      RAISE EXCEPTION 'created_by_user_id is immutable';
    END IF;

    IF NEW.status = 'published' AND OLD.status <> 'published'
       AND NEW.published_by_user_id IS DISTINCT FROM app.current_user_id() THEN
      RAISE EXCEPTION 'published_by_user_id must match the publishing actor';
    END IF;

    IF OLD.status = 'published' AND NEW.status = 'published'
       AND NEW.published_by_user_id IS DISTINCT FROM OLD.published_by_user_id THEN
      RAISE EXCEPTION 'published_by_user_id is immutable after publication';
    END IF;
  END IF;

  RETURN NEW;
END
$func$;

CREATE TRIGGER announcement_actor
BEFORE INSERT OR UPDATE ON announcements
FOR EACH ROW EXECUTE FUNCTION app.enforce_announcement_actor();

CREATE POLICY audit_events_read ON audit_events FOR SELECT
  USING ((institution_id = app.current_institution_id() AND app.has_institution_role('admin')) OR app.is_super_admin());
CREATE POLICY audit_events_insert ON audit_events FOR INSERT
  WITH CHECK (actor_user_id = app.current_user_id()
    AND (institution_id = app.current_institution_id() OR app.is_super_admin()));

CREATE OR REPLACE FUNCTION app.reject_audit_event_mutation()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $func$
BEGIN
  RAISE EXCEPTION 'audit_events are append-only';
END
$func$;

CREATE TRIGGER audit_events_no_update
BEFORE UPDATE OR DELETE ON audit_events
FOR EACH ROW EXECUTE FUNCTION app.reject_audit_event_mutation();

GRANT USAGE ON SCHEMA public, app TO class_clock_runtime;
GRANT SELECT ON institutions, campuses, faculties, departments, academic_sessions, semesters,
  user_profiles, institution_memberships, platform_roles, student_profiles, courses,
  course_offerings, course_enrollments, course_representative_assignments, venues,
  timetable_entries, announcements, audit_events TO class_clock_runtime;
GRANT INSERT ON user_profiles TO class_clock_runtime;
GRANT UPDATE (display_name) ON user_profiles TO class_clock_runtime;
GRANT INSERT, UPDATE, DELETE ON campuses, faculties, departments, academic_sessions, semesters,
  institution_memberships, student_profiles, courses, course_offerings, course_enrollments,
  course_representative_assignments, venues, timetable_entries, announcements TO class_clock_runtime;
GRANT INSERT ON audit_events TO class_clock_runtime;
GRANT EXECUTE ON FUNCTION app.current_user_id(), app.current_institution_id(),
  app.is_super_admin(), app.is_institution_member(), app.has_institution_role(TEXT), app.is_course_representative(TEXT)
  TO class_clock_runtime;
