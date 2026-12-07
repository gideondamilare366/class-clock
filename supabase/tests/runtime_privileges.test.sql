begin;
create extension if not exists pgtap with schema extensions;
select plan(31);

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
  and has_function_privilege('authenticated', 'public.verify_student_matric_number(uuid,boolean,text,text)', 'EXECUTE')
  and has_function_privilege('authenticated', 'public.admin_verify_student_and_assign_cohort(uuid,boolean,text,text,uuid,text)', 'EXECUTE')
  and has_function_privilege('authenticated', 'public.admin_create_timetable_draft(uuid,uuid,uuid,text,jsonb)', 'EXECUTE')
  and has_function_privilege('authenticated', 'public.admin_publish_timetable(uuid)', 'EXECUTE')
  and has_function_privilege('authenticated', 'public.student_select_department(uuid)', 'EXECUTE'),
  'authenticated can execute only the approved Student, Admin and timetable RPCs'
);

select ok(
  not has_function_privilege('anon', 'public.register_student_membership(uuid,text)', 'EXECUTE')
  and not has_function_privilege('anon', 'public.verify_student_matric_number(uuid,boolean,text,text)', 'EXECUTE')
  and not has_function_privilege('anon', 'public.admin_verify_student_and_assign_cohort(uuid,boolean,text,text,uuid,text)', 'EXECUTE')
  and not has_function_privilege('anon', 'public.admin_create_timetable_draft(uuid,uuid,uuid,text,jsonb)', 'EXECUTE')
  and not has_function_privilege('anon', 'public.admin_publish_timetable(uuid)', 'EXECUTE')
  and not has_function_privilege('anon', 'public.student_select_department(uuid)', 'EXECUTE'),
  'anon cannot execute onboarding, verification or timetable RPCs'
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
      and p.proname not in ('register_student_membership', 'verify_student_matric_number', 'admin_verify_student_and_assign_cohort', 'admin_create_timetable_draft', 'admin_publish_timetable', 'student_select_department')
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
  and not has_function_privilege('authenticated', 'private.guard_matric_verification_fields()', 'EXECUTE'),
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
  not exists (
    select 1 from pg_tables
    where schemaname = 'public' and tableowner <> 'postgres'
  ),
  'public application tables remain owned by the postgres migration role'
);

select * from finish();
rollback;
