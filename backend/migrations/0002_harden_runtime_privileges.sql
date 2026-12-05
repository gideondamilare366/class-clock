-- Harden the application login and runtime role.
-- Apply with a privileged migration role. The Worker must never connect as the
-- database owner or migration role.

BEGIN;

-- class_clock_app is provisioned separately because its login password must
-- never live in a migration. Remove any accidental direct grants when present;
-- the application continues to inherit only the reviewed runtime grants.
DO $$
BEGIN
  IF EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'class_clock_app') THEN
    EXECUTE 'REVOKE ALL PRIVILEGES ON ALL TABLES IN SCHEMA public FROM class_clock_app';
  END IF;
END
$$;

-- The API does not hard-delete domain records. Lifecycle changes must use
-- explicit status fields; audit events are append-only.
REVOKE DELETE ON ALL TABLES IN SCHEMA public FROM class_clock_runtime;

-- FORCE RLS on every public application table, including the three tables
-- omitted from FORCE in the initial migration.
DO $$
DECLARE
  table_record RECORD;
BEGIN
  FOR table_record IN
    SELECT schemaname, tablename
    FROM pg_tables
    WHERE schemaname = 'public'
  LOOP
    EXECUTE format(
      'ALTER TABLE %I.%I FORCE ROW LEVEL SECURITY',
      table_record.schemaname,
      table_record.tablename
    );
  END LOOP;
END
$$;

COMMIT;
