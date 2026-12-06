begin;

create extension if not exists pgtap with schema extensions;

select plan(10);

-- Anonymous clients have no direct privileges on application tables.
select ok(
  not exists (
    select 1
    from pg_class c
    join pg_namespace n on n.oid = c.relnamespace
    where n.nspname = 'public'
      and c.relkind in ('r', 'p')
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
    select 1
    from pg_class c
    join pg_namespace n on n.oid = c.relnamespace
    where n.nspname = 'public'
      and c.relkind in ('r', 'p')
      and has_table_privilege('authenticated', c.oid, 'TRUNCATE')
  ),
  'authenticated cannot TRUNCATE public application tables'
);

select ok(
  not exists (
    select 1
    from pg_class c
    join pg_namespace n on n.oid = c.relnamespace
    where n.nspname = 'public'
      and c.relkind in ('r', 'p')
      and has_table_privilege('authenticated', c.oid, 'REFERENCES')
  ),
  'authenticated cannot create REFERENCES constraints on public application tables'
);

select ok(
  not exists (
    select 1
    from pg_class c
    join pg_namespace n on n.oid = c.relnamespace
    where n.nspname = 'public'
      and c.relkind in ('r', 'p')
      and has_table_privilege('authenticated', c.oid, 'TRIGGER')
  ),
  'authenticated cannot create triggers on public application tables'
);

select ok(
  not exists (
    select 1
    from pg_default_acl d
    cross join lateral aclexplode(d.defaclacl) a
    where d.defaclnamespace = 'public'::regnamespace
      and d.defaclrole = 'postgres'::regrole
      and d.defaclobjtype = 'r'
      and pg_get_userbyid(a.grantee) in ('anon', 'authenticated')
  ),
  'future public tables have no default grants to anon or authenticated'
);

select ok(
  not exists (
    select 1
    from pg_default_acl d
    cross join lateral aclexplode(d.defaclacl) a
    where d.defaclnamespace = 'public'::regnamespace
      and d.defaclrole = 'postgres'::regrole
      and d.defaclobjtype = 'S'
      and pg_get_userbyid(a.grantee) in ('anon', 'authenticated')
  ),
  'future public sequences have no default grants to anon or authenticated'
);

select ok(
  not exists (
    select 1
    from pg_default_acl d
    cross join lateral aclexplode(d.defaclacl) a
    where d.defaclnamespace = 'public'::regnamespace
      and d.defaclrole = 'postgres'::regrole
      and d.defaclobjtype = 'f'
      and pg_get_userbyid(a.grantee) in ('anon', 'authenticated')
  ),
  'future public functions have no default EXECUTE grants to anon or authenticated'
);

select ok(
  has_table_privilege('authenticated', 'public.profiles', 'SELECT')
  and has_table_privilege('authenticated', 'public.institution_memberships', 'SELECT'),
  'authenticated retains the explicit row-operation grants needed by RLS-protected application reads'
);

select ok(
  not exists (
    select 1
    from pg_class c
    join pg_namespace n on n.oid = c.relnamespace
    where n.nspname = 'public'
      and c.relkind in ('r', 'p')
      and not has_table_privilege('authenticated', c.oid, 'SELECT')
  ),
  'authenticated retains SELECT grants on all RLS-protected public application tables'
);

select ok(
  not exists (
    select 1 from pg_tables
    where schemaname = 'public' and tableowner <> 'postgres'
  ),
  'public application tables remain owned by the migration role'
);

select * from finish();
rollback;
