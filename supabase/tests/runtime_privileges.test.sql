begin;
create extension if not exists pgtap with schema extensions;
select plan(37);

select ok(not has_schema_privilege('anon', 'public', 'CREATE'),
  'anon cannot create objects in the public schema');
select ok(not has_schema_privilege('authenticated', 'public', 'CREATE'),
  'authenticated cannot create objects in the public schema');
select ok(not has_schema_privilege('service_role', 'public', 'CREATE'),
  'service_role cannot create arbitrary objects in the public application schema');
select ok(
  not exists (
    select 1 from pg_class c
    join pg_namespace n on n.oid = c.relnamespace
    where n.nspname = 'public' and c.relkind in ('r', 'p')
      and has_table_privilege('authenticated', c.oid, 'MAINTAIN')
  ),
  'authenticated cannot run maintenance operations on public application tables'
);
select ok(not has_schema_privilege('authenticated', 'private', 'CREATE'),
  'authenticated cannot create objects in the private authorization schema');
select ok(not has_schema_privilege('anon', 'private', 'USAGE'),
  'anon cannot access the private authorization schema');
select ok(has_schema_privilege('authenticated', 'private', 'USAGE'),
  'authenticated retains private schema usage for policy helpers');

select ok(
  not exists (
    select 1 from pg_class c
    join pg_namespace n on n.oid = c.relnamespace
    where n.nspname = 'public' and c.relkind in ('r', 'p')
      and (
        has_table_privilege('anon', c.oid, 'SELECT')
        or has_table_privilege('anon', c.oid, 'INSERT')
        or has_table_privilege('anon', c.oid, 'UPDATE')
        or has_table_privilege('anon', c.oid, 'DELETE')
        or has_table_privilege('anon', c.oid, 'TRUNCATE')
        or has_table_privilege('anon', c.oid, 'REFERENCES')
        or has_table_privilege('anon', c.oid, 'TRIGGER')
      )
  ),
  'anon has no direct privileges on public application tables'
);

select ok(
  not exists (
    select 1 from pg_class c
    join pg_namespace n on n.oid = c.relnamespace
    where n.nspname = 'public' and c.relkind in ('r', 'p')
      and has_table_privilege('authenticated', c.oid, 'TRUNCATE')
  ),
  'authenticated cannot TRUNCATE public application tables'
);

select ok(
  not exists (
    select 1 from pg_class c
    join pg_namespace n on n.oid = c.relnamespace
    where n.nspname = 'public' and c.relkind in ('r', 'p')
      and has_table_privilege('authenticated', c.oid, 'REFERENCES')
  ),
  'authenticated cannot create REFERENCES constraints on public application tables'
);

select ok(
  not exists (
    select 1 from pg_class c
    join pg_namespace n on n.oid = c.relnamespace
    where n.nspname = 'public' and c.relkind in ('r', 'p')
      and has_table_privilege('authenticated', c.oid, 'TRIGGER')
  ),
  'authenticated cannot create triggers on public application tables'
);
select ok(
  not exists (
    select 1 from pg_class c
    join pg_namespace n on n.oid = c.relnamespace
    where n.nspname = 'public' and c.relkind in ('r', 'p')
      and has_table_privilege('authenticated', c.oid, 'MAINTAIN')
  ),
  'authenticated cannot run maintenance operations on application tables'
);

select ok(
  not exists (
    select 1 from pg_default_acl d
    cross join lateral aclexplode(d.defaclacl) a
    where d.defaclnamespace in (0::oid, 'public'::regnamespace::oid)
      and d.defaclrole = 'postgres'::regrole
      and d.defaclobjtype = 'r'
      and (a.grantee = 0 or pg_get_userbyid(a.grantee) in ('anon', 'authenticated'))
  ),
  'future public tables created by postgres have no implicit runtime grants'
);

select ok(
  not exists (
    select 1 from pg_default_acl d
    cross join lateral aclexplode(d.defaclacl) a
    where d.defaclnamespace in (0::oid, 'public'::regnamespace::oid)
      and d.defaclrole = 'postgres'::regrole
      and d.defaclobjtype = 'S'
      and (a.grantee = 0 or pg_get_userbyid(a.grantee) in ('anon', 'authenticated'))
  ),
  'future public sequences created by postgres have no implicit runtime grants'
);

select ok(
  not exists (
    select 1 from pg_default_acl d
    cross join lateral aclexplode(d.defaclacl) a
    where d.defaclnamespace in (0::oid, 'public'::regnamespace::oid)
      and d.defaclrole = 'postgres'::regrole
      and d.defaclobjtype = 'f'
      and (a.grantee = 0 or pg_get_userbyid(a.grantee) in ('anon', 'authenticated'))
  ),
  'future public functions created by postgres have no implicit execute grants'
);

select ok(
  not exists (
    select 1 from pg_default_acl d
    cross join lateral aclexplode(d.defaclacl) a
    where d.defaclnamespace in (0::oid, 'private'::regnamespace::oid)
      and d.defaclrole = 'postgres'::regrole
      and d.defaclobjtype in ('r', 'S', 'f')
      and (a.grantee = 0 or pg_get_userbyid(a.grantee) in ('anon', 'authenticated'))
  ),
  'future private tables, sequences and functions created by postgres have no implicit runtime grants'
);

select ok(
  not exists (
    select 1 from pg_class c
    join pg_namespace n on n.oid = c.relnamespace
    where n.nspname = 'public'
      and c.relname in ('student_roster', 'student_claim_codes', 'auth_rate_limits')
  ),
  'superseded roster, claim and custom rate-limit tables are absent'
);

select ok(
  has_table_privilege('authenticated', 'public.profiles', 'SELECT')
  and has_table_privilege('authenticated', 'public.institution_memberships', 'SELECT'),
  'authenticated retains required RLS-protected reads'
);

select ok(
  has_function_privilege('authenticated', 'public.register_student_membership(uuid,text)', 'EXECUTE')
  and has_function_privilege('authenticated', 'public.verify_student_matric_number(uuid,boolean,text,text)', 'EXECUTE'),
  'authenticated can execute only the explicit Student onboarding and Admin verification RPCs'
);

select ok(
  not has_function_privilege('anon', 'public.register_student_membership(uuid,text)', 'EXECUTE')
  and not has_function_privilege('anon', 'public.verify_student_matric_number(uuid,boolean,text,text)', 'EXECUTE'),
  'anon cannot execute Student onboarding or Admin verification RPCs'
);

select ok(
  not has_function_privilege('authenticated', 'public.handle_new_user()', 'EXECUTE')
  and not has_function_privilege('authenticated', 'public.set_updated_at()', 'EXECUTE'),
  'trigger-only public functions cannot be invoked directly by authenticated clients'
);
select ok(
  not exists (
    select 1 from pg_proc p
    join pg_namespace n on n.oid = p.pronamespace
    where n.nspname = 'public'
      and has_function_privilege('authenticated', p.oid, 'EXECUTE')
      and p.proname not in ('register_student_membership', 'verify_student_matric_number', 'admin_create_timetable_draft', 'admin_publish_timetable', 'student_select_department', 'admin_verify_student_and_assign_cohort', 'admin_confirm_timetable_conflicts')
  ),
  'authenticated can execute no unapproved public function'
);
select ok(
  not exists (
    select 1 from pg_proc p
    join pg_namespace n on n.oid = p.pronamespace
    where n.nspname = 'public'
      and has_function_privilege('anon', p.oid, 'EXECUTE')
  ),
  'anon cannot execute public application functions'
);
select ok(
  not has_function_privilege('authenticated', 'private.guard_course_rep_assignment_identity()', 'EXECUTE')
  and not has_function_privilege('authenticated', 'private.guard_membership_identity_and_self_change()', 'EXECUTE')
  and not has_function_privilege('authenticated', 'private.audit_course_rep_assignment()', 'EXECUTE')
  and not has_function_privilege('authenticated', 'private.guard_matric_verification_fields()', 'EXECUTE')
  and not has_function_privilege('authenticated', 'private.audit_timetable_mutation()', 'EXECUTE')
  and not has_function_privilege('authenticated', 'private.reset_timetable_conflict_review()', 'EXECUTE'),
  'authenticated cannot execute trigger-only private functions'
);
select ok(
  not exists (
    select 1 from pg_proc p
    join pg_namespace n on n.oid = p.pronamespace
    where n.nspname = 'private'
      and has_function_privilege('anon', p.oid, 'EXECUTE')
  ),
  'anon cannot execute private authorization functions'
);
select ok(
  not exists (
    select 1 from pg_proc p
    join pg_namespace n on n.oid = p.pronamespace
    where n.nspname in ('public', 'private')
      and p.prosecdef
      and not (coalesce(p.proconfig, array[]::text[]) @> array['search_path=""']::text[])
  ),
  'every public/private SECURITY DEFINER function pins an empty search_path'
);
select ok(
  not exists (
    select 1 from pg_proc p
    join pg_namespace n on n.oid = p.pronamespace
    where n.nspname in ('public', 'private')
      and p.proowner <> 'postgres'::regrole
  ),
  'all public/private functions remain owned by postgres'
);

select ok(
  not has_table_privilege('authenticated', 'public.audit_logs', 'INSERT'),
  'Authenticated clients cannot append fabricated audit events directly'
);
select ok(
  not has_table_privilege('authenticated', 'public.audit_logs', 'UPDATE'),
  'Authenticated clients cannot rewrite audit history'
);
select ok(
  not has_table_privilege('authenticated', 'public.audit_logs', 'DELETE'),
  'Authenticated clients cannot delete audit history'
);

select ok(
  has_table_privilege('authenticated', 'public.notifications', 'SELECT')
  and has_column_privilege('authenticated', 'public.notifications', 'read_at', 'UPDATE')
  and not has_column_privilege('authenticated', 'public.notifications', 'title', 'UPDATE')
  and not has_table_privilege('authenticated', 'public.notifications', 'INSERT')
  and not has_table_privilege('authenticated', 'public.notifications', 'DELETE'),
  'notification clients can read their own inbox and update only the read timestamp'
);

select ok(
  has_table_privilege('authenticated', 'public.classes', 'INSERT')
  and not has_table_privilege('authenticated', 'public.classes', 'UPDATE')
  and not has_table_privilege('authenticated', 'public.classes', 'DELETE')
  and not has_table_privilege('authenticated', 'public.courses', 'INSERT')
  and not has_table_privilege('authenticated', 'public.courses', 'UPDATE')
  and not has_table_privilege('authenticated', 'public.courses', 'DELETE')
  and not has_table_privilege('authenticated', 'public.timetables', 'INSERT')
  and not has_table_privilege('authenticated', 'public.timetables', 'UPDATE')
  and not has_table_privilege('authenticated', 'public.timetables', 'DELETE')
  and not has_table_privilege('authenticated', 'public.timetable_entries', 'INSERT')
  and not has_table_privilege('authenticated', 'public.timetable_entries', 'UPDATE')
  and not has_table_privilege('authenticated', 'public.timetable_entries', 'DELETE'),
  'timetable and course mutations are restricted to protected Admin workflows'
);
select ok(
  not exists (
    select 1 from pg_policies
    where schemaname = 'public'
      and policyname in (
        'classes_manage_admin',
        'courses_manage_admin',
        'timetables_manage_admin',
        'timetable_entries_manage_admin'
      )
  ),
  'legacy broad Admin manage policies cannot bypass protected timetable RPCs'
);
select ok(
  has_table_privilege('authenticated', 'public.reminders', 'SELECT')
  and has_table_privilege('authenticated', 'public.reminders', 'DELETE')
  and has_column_privilege('authenticated', 'public.reminders', 'user_id', 'INSERT')
  and has_column_privilege('authenticated', 'public.reminders', 'remind_at', 'INSERT')
  and not has_column_privilege('authenticated', 'public.reminders', 'status', 'INSERT')
  and has_column_privilege('authenticated', 'public.reminders', 'status', 'UPDATE')
  and not has_column_privilege('authenticated', 'public.reminders', 'remind_at', 'UPDATE')
  and not has_column_privilege('authenticated', 'public.reminders', 'user_id', 'UPDATE'),
  'reminder clients can create scoped pending reminders and update only lifecycle status'
);
select ok(
  has_column_privilege('authenticated', 'public.user_push_subscriptions', 'user_id', 'INSERT')
  and has_column_privilege('authenticated', 'public.user_push_subscriptions', 'endpoint', 'INSERT')
  and has_table_privilege('authenticated', 'public.user_push_subscriptions', 'DELETE')
  and not has_column_privilege('authenticated', 'public.user_push_subscriptions', 'endpoint', 'UPDATE')
  and not has_column_privilege('authenticated', 'public.user_push_subscriptions', 'auth_secret', 'UPDATE'),
  'push subscription clients can register/remove devices but cannot rewrite stored endpoint secrets'
);
select ok(
  has_function_privilege('authenticated', 'private.can_schedule_class_reminder(uuid,uuid)', 'EXECUTE')
  and not has_function_privilege('anon', 'private.can_schedule_class_reminder(uuid,uuid)', 'EXECUTE')
  and not has_function_privilege('authenticated', 'private.guard_user_reminder_status_change()', 'EXECUTE'),
  'reminder scheduling authorization is private to authenticated policy evaluation and trigger code'
);

select ok(
  not exists (
    select 1 from pg_tables
    where schemaname = 'public' and tableowner <> 'postgres'
  ),
  'public application tables remain owned by the postgres migration role'
);

select * from finish();
rollback;
