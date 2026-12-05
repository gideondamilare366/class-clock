-- Class Clock Supabase foundation
-- Multi-institution schema shared by the Student, Admin and Super Admin frontends.
-- No real users or institution seed records are created by this migration.

create extension if not exists pgcrypto;

create schema if not exists private;
revoke all on schema private from public;
grant usage on schema private to authenticated;

create table public.institutions (
  id uuid primary key default gen_random_uuid(),
  name text not null,
  slug text not null unique,
  country_code char(2) not null default 'NG',
  status text not null default 'active' check (status in ('active','suspended','archived')),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table public.departments (
  id uuid primary key default gen_random_uuid(),
  institution_id uuid not null references public.institutions(id) on delete restrict,
  name text not null,
  code text,
  status text not null default 'active' check (status in ('active','archived')),
  created_at timestamptz not null default now(),
  unique (institution_id, name),
  unique (institution_id, code),
  unique (id, institution_id)
);

create table public.profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  full_name text not null default '',
  phone text,
  avatar_path text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table public.platform_roles (
  user_id uuid not null references auth.users(id) on delete cascade,
  role text not null check (role in ('super_admin')),
  granted_by uuid references auth.users(id) on delete set null,
  granted_at timestamptz not null default now(),
  revoked_at timestamptz,
  primary key (user_id, role)
);

create table public.institution_memberships (
  id uuid primary key default gen_random_uuid(),
  institution_id uuid not null references public.institutions(id) on delete restrict,
  user_id uuid not null references auth.users(id) on delete cascade,
  department_id uuid,
  role text not null check (role in ('admin','course_rep','student')),
  matric_number text,
  staff_number text,
  status text not null default 'active' check (status in ('invited','active','suspended','left')),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (institution_id, user_id),
  unique (institution_id, matric_number),
  unique (institution_id, staff_number),
  foreign key (department_id, institution_id) references public.departments(id, institution_id) on delete restrict
);

create table public.academic_sessions (
  id uuid primary key default gen_random_uuid(),
  institution_id uuid not null references public.institutions(id) on delete restrict,
  name text not null,
  starts_on date,
  ends_on date,
  is_current boolean not null default false,
  created_at timestamptz not null default now(),
  check (ends_on is null or starts_on is null or ends_on >= starts_on),
  unique (institution_id, name),
  unique (id, institution_id)
);

create table public.courses (
  id uuid primary key default gen_random_uuid(),
  institution_id uuid not null references public.institutions(id) on delete restrict,
  department_id uuid,
  code text not null,
  title text not null,
  credit_units smallint check (credit_units is null or credit_units > 0),
  description text,
  status text not null default 'active' check (status in ('active','archived')),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (institution_id, code),
  unique (id, institution_id),
  foreign key (department_id, institution_id) references public.departments(id, institution_id) on delete restrict
);

create table public.classes (
  id uuid primary key default gen_random_uuid(),
  institution_id uuid not null references public.institutions(id) on delete restrict,
  course_id uuid not null,
  academic_session_id uuid,
  department_id uuid,
  name text not null,
  lecturer_name text,
  capacity integer check (capacity is null or capacity > 0),
  status text not null default 'active' check (status in ('active','archived')),
  created_by uuid references auth.users(id) on delete set null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (institution_id, course_id, academic_session_id, name),
  unique (id, institution_id),
  foreign key (course_id, institution_id) references public.courses(id, institution_id) on delete restrict,
  foreign key (academic_session_id, institution_id) references public.academic_sessions(id, institution_id) on delete restrict,
  foreign key (department_id, institution_id) references public.departments(id, institution_id) on delete restrict
);

create table public.enrollments (
  id uuid primary key default gen_random_uuid(),
  class_id uuid not null,
  institution_id uuid not null,
  student_id uuid not null references auth.users(id) on delete cascade,
  status text not null default 'active' check (status in ('active','withdrawn','completed')),
  enrolled_at timestamptz not null default now(),
  unique (class_id, student_id),
  foreign key (class_id, institution_id) references public.classes(id, institution_id) on delete cascade,
  foreign key (institution_id, student_id) references public.institution_memberships(institution_id, user_id) on delete cascade
);

create table public.timetables (
  id uuid primary key default gen_random_uuid(),
  institution_id uuid not null references public.institutions(id) on delete restrict,
  title text not null,
  academic_session_id uuid,
  department_id uuid,
  status text not null default 'draft' check (status in ('draft','published','archived')),
  source_file_path text,
  uploaded_by uuid references auth.users(id) on delete set null,
  published_by uuid references auth.users(id) on delete set null,
  published_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (id, institution_id),
  foreign key (academic_session_id, institution_id) references public.academic_sessions(id, institution_id) on delete restrict,
  foreign key (department_id, institution_id) references public.departments(id, institution_id) on delete restrict
);

create table public.timetable_entries (
  id uuid primary key default gen_random_uuid(),
  timetable_id uuid not null,
  class_id uuid not null,
  institution_id uuid not null,
  day_of_week smallint not null check (day_of_week between 0 and 6),
  starts_at time not null,
  ends_at time not null,
  venue text,
  lecturer_name text,
  notes text,
  created_at timestamptz not null default now(),
  check (ends_at > starts_at),
  foreign key (timetable_id, institution_id) references public.timetables(id, institution_id) on delete cascade,
  foreign key (class_id, institution_id) references public.classes(id, institution_id) on delete restrict
);

create table public.keynotes (
  id uuid primary key default gen_random_uuid(),
  institution_id uuid not null references public.institutions(id) on delete restrict,
  class_id uuid,
  title text not null,
  content text not null,
  attachment_path text,
  status text not null default 'draft' check (status in ('draft','published','archived')),
  author_id uuid not null references auth.users(id) on delete restrict,
  published_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  foreign key (class_id, institution_id) references public.classes(id, institution_id) on delete cascade
);

create table public.reminders (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  class_id uuid references public.classes(id) on delete cascade,
  timetable_entry_id uuid references public.timetable_entries(id) on delete cascade,
  title text not null,
  remind_at timestamptz not null,
  channel text not null default 'in_app' check (channel in ('in_app','push')),
  status text not null default 'pending' check (status in ('pending','sent','cancelled','failed')),
  created_at timestamptz not null default now(),
  check (class_id is not null or timetable_entry_id is not null)
);

create table public.notifications (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  title text not null,
  body text not null,
  category text not null default 'general',
  data jsonb not null default '{}'::jsonb,
  read_at timestamptz,
  created_at timestamptz not null default now()
);

create table public.user_push_subscriptions (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  endpoint text not null unique,
  p256dh text not null,
  auth_secret text not null,
  user_agent text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table public.audit_logs (
  id bigint generated always as identity primary key,
  institution_id uuid references public.institutions(id) on delete set null,
  actor_id uuid references auth.users(id) on delete set null,
  action text not null,
  entity_type text not null,
  entity_id text,
  details jsonb not null default '{}'::jsonb,
  created_at timestamptz not null default now()
);

create table public.system_settings (
  key text primary key,
  value jsonb not null default '{}'::jsonb,
  updated_by uuid references auth.users(id) on delete set null,
  updated_at timestamptz not null default now()
);

create index institution_memberships_user_idx on public.institution_memberships(user_id, status);
create index institution_memberships_scope_idx on public.institution_memberships(institution_id, role, status);
create index classes_institution_idx on public.classes(institution_id, status);
create index enrollments_student_idx on public.enrollments(student_id, status);
create index timetable_entries_class_idx on public.timetable_entries(class_id, day_of_week, starts_at);
create index timetables_publication_idx on public.timetables(institution_id, status, published_at desc);
create index keynotes_audience_idx on public.keynotes(institution_id, status, published_at desc);
create index reminders_due_idx on public.reminders(status, remind_at);
create index notifications_user_idx on public.notifications(user_id, created_at desc);
create index audit_logs_scope_idx on public.audit_logs(institution_id, created_at desc);

create or replace function private.is_super_admin()
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1 from public.platform_roles pr
    where pr.user_id = (select auth.uid())
      and pr.role = 'super_admin'
      and pr.revoked_at is null
  );
$$;

create or replace function private.is_institution_member(target_institution uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1 from public.institution_memberships im
    where im.institution_id = target_institution
      and im.user_id = (select auth.uid())
      and im.status = 'active'
  );
$$;

create or replace function private.is_institution_admin(target_institution uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select private.is_super_admin() or exists (
    select 1 from public.institution_memberships im
    where im.institution_id = target_institution
      and im.user_id = (select auth.uid())
      and im.role = 'admin'
      and im.status = 'active'
  );
$$;

create or replace function private.can_view_profile(target_user uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select target_user = (select auth.uid())
    or private.is_super_admin()
    or exists (
      select 1
      from public.institution_memberships mine
      join public.institution_memberships theirs
        on theirs.institution_id = mine.institution_id
      where mine.user_id = (select auth.uid())
        and mine.role = 'admin' and mine.status = 'active'
        and theirs.user_id = target_user and theirs.status = 'active'
    );
$$;


create or replace function private.is_institution_member_text(target_institution text)
returns boolean language sql stable security definer set search_path = ''
as $$ select exists (
  select 1 from public.institution_memberships im
  where im.institution_id::text = target_institution
    and im.user_id = (select auth.uid()) and im.status = 'active'
 ); $$;

create or replace function private.is_institution_admin_text(target_institution text)
returns boolean language sql stable security definer set search_path = ''
as $$ select private.is_super_admin() or exists (
  select 1 from public.institution_memberships im
  where im.institution_id::text = target_institution
    and im.user_id = (select auth.uid()) and im.role = 'admin' and im.status = 'active'
 ); $$;

revoke all on function private.is_institution_member_text(text) from public;
revoke all on function private.is_institution_admin_text(text) from public;
grant execute on function private.is_institution_member_text(text) to authenticated;
grant execute on function private.is_institution_admin_text(text) to authenticated;

revoke all on function private.is_super_admin() from public;
revoke all on function private.is_institution_member(uuid) from public;
revoke all on function private.is_institution_admin(uuid) from public;
revoke all on function private.can_view_profile(uuid) from public;
grant execute on function private.is_super_admin() to authenticated;
grant execute on function private.is_institution_member(uuid) to authenticated;
grant execute on function private.is_institution_admin(uuid) to authenticated;
grant execute on function private.can_view_profile(uuid) to authenticated;

create or replace function public.handle_new_user()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  insert into public.profiles (id, full_name)
  values (new.id, coalesce(new.raw_user_meta_data ->> 'full_name', ''))
  on conflict (id) do nothing;
  return new;
end;
$$;

drop trigger if exists on_auth_user_created on auth.users;
create trigger on_auth_user_created
after insert on auth.users
for each row execute procedure public.handle_new_user();

create or replace function public.set_updated_at()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  new.updated_at = now();
  return new;
end;
$$;

do $$
declare t text;
begin
  foreach t in array array['institutions','profiles','institution_memberships','courses','classes','timetables','keynotes','user_push_subscriptions'] loop
    execute format('drop trigger if exists set_updated_at on public.%I', t);
    execute format('create trigger set_updated_at before update on public.%I for each row execute procedure public.set_updated_at()', t);
  end loop;
end;
$$;

alter table public.institutions enable row level security;
alter table public.departments enable row level security;
alter table public.profiles enable row level security;
alter table public.platform_roles enable row level security;
alter table public.institution_memberships enable row level security;
alter table public.academic_sessions enable row level security;
alter table public.courses enable row level security;
alter table public.classes enable row level security;
alter table public.enrollments enable row level security;
alter table public.timetables enable row level security;
alter table public.timetable_entries enable row level security;
alter table public.keynotes enable row level security;
alter table public.reminders enable row level security;
alter table public.notifications enable row level security;
alter table public.user_push_subscriptions enable row level security;
alter table public.audit_logs enable row level security;
alter table public.system_settings enable row level security;

grant select, insert, update, delete on
  public.institutions, public.departments, public.profiles,
  public.institution_memberships, public.academic_sessions, public.courses,
  public.classes, public.enrollments, public.timetables, public.timetable_entries,
  public.keynotes, public.reminders, public.notifications,
  public.user_push_subscriptions, public.audit_logs, public.system_settings
to authenticated;
grant select on public.platform_roles to authenticated;
grant usage, select on sequence public.audit_logs_id_seq to authenticated;

create policy "institutions_read_member" on public.institutions
for select to authenticated using (private.is_institution_member(id) or private.is_super_admin());
create policy "institutions_manage_super_admin" on public.institutions
for all to authenticated using (private.is_super_admin()) with check (private.is_super_admin());

create policy "departments_read_member" on public.departments
for select to authenticated using (private.is_institution_member(institution_id) or private.is_super_admin());
create policy "departments_manage_admin" on public.departments
for all to authenticated using (private.is_institution_admin(institution_id)) with check (private.is_institution_admin(institution_id));

create policy "profiles_read_scoped" on public.profiles
for select to authenticated using (private.can_view_profile(id));
create policy "profiles_update_self" on public.profiles
for update to authenticated using (id = (select auth.uid())) with check (id = (select auth.uid()));

create policy "platform_roles_read_super_admin" on public.platform_roles
for select to authenticated using (private.is_super_admin());

create policy "memberships_read_scoped" on public.institution_memberships
for select to authenticated using (
  user_id = (select auth.uid())
  or private.is_institution_admin(institution_id)
  or private.is_super_admin()
);
create policy "memberships_insert_scoped" on public.institution_memberships
for insert to authenticated with check (
  private.is_super_admin()
  or (private.is_institution_admin(institution_id) and role in ('student','course_rep'))
);
create policy "memberships_update_scoped" on public.institution_memberships
for update to authenticated
using (private.is_super_admin() or private.is_institution_admin(institution_id))
with check (
  private.is_super_admin()
  or (private.is_institution_admin(institution_id) and role in ('student','course_rep'))
);
create policy "memberships_delete_scoped" on public.institution_memberships
for delete to authenticated using (private.is_super_admin() or private.is_institution_admin(institution_id));

create policy "sessions_read_member" on public.academic_sessions
for select to authenticated using (private.is_institution_member(institution_id) or private.is_super_admin());
create policy "sessions_manage_admin" on public.academic_sessions
for all to authenticated using (private.is_institution_admin(institution_id)) with check (private.is_institution_admin(institution_id));

create policy "courses_read_member" on public.courses
for select to authenticated using (private.is_institution_member(institution_id) or private.is_super_admin());
create policy "courses_manage_admin" on public.courses
for all to authenticated using (private.is_institution_admin(institution_id)) with check (private.is_institution_admin(institution_id));

create policy "classes_read_member" on public.classes
for select to authenticated using (private.is_institution_member(institution_id) or private.is_super_admin());
create policy "classes_manage_admin" on public.classes
for all to authenticated using (private.is_institution_admin(institution_id)) with check (private.is_institution_admin(institution_id));

create policy "enrollments_read_scoped" on public.enrollments
for select to authenticated using (
  student_id = (select auth.uid())
  or exists (select 1 from public.classes c where c.id = class_id and private.is_institution_admin(c.institution_id))
  or private.is_super_admin()
);
create policy "enrollments_manage_admin" on public.enrollments
for all to authenticated using (
  exists (select 1 from public.classes c where c.id = class_id and private.is_institution_admin(c.institution_id))
  or private.is_super_admin()
) with check (
  exists (select 1 from public.classes c where c.id = class_id and private.is_institution_admin(c.institution_id))
  or private.is_super_admin()
);

create policy "timetables_read_published_or_admin" on public.timetables
for select to authenticated using (
  (status = 'published' and private.is_institution_member(institution_id))
  or private.is_institution_admin(institution_id)
  or private.is_super_admin()
);
create policy "timetables_manage_admin" on public.timetables
for all to authenticated using (private.is_institution_admin(institution_id)) with check (private.is_institution_admin(institution_id));

create policy "timetable_entries_read_published_or_admin" on public.timetable_entries
for select to authenticated using (
  exists (
    select 1 from public.timetables t
    where t.id = timetable_id
      and t.status = 'published'
      and private.is_institution_member(t.institution_id)
  )
  or exists (
    select 1 from public.timetables t
    where t.id = timetable_id and private.is_institution_admin(t.institution_id)
  )
  or private.is_super_admin()
);
create policy "timetable_entries_manage_admin" on public.timetable_entries
for all to authenticated using (
  exists (select 1 from public.timetables t where t.id = timetable_id and private.is_institution_admin(t.institution_id))
) with check (
  exists (select 1 from public.timetables t where t.id = timetable_id and private.is_institution_admin(t.institution_id))
);

create policy "keynotes_read_published_or_admin" on public.keynotes
for select to authenticated using (
  (status = 'published' and private.is_institution_member(institution_id))
  or private.is_institution_admin(institution_id)
  or private.is_super_admin()
);
create policy "keynotes_manage_admin" on public.keynotes
for all to authenticated using (private.is_institution_admin(institution_id)) with check (private.is_institution_admin(institution_id));

create policy "reminders_owner_read" on public.reminders
for select to authenticated using (user_id = (select auth.uid()));
create policy "reminders_owner_insert" on public.reminders
for insert to authenticated with check (
  user_id = (select auth.uid())
  and (
    (class_id is not null and exists (
      select 1 from public.classes c where c.id = class_id
        and private.is_institution_member(c.institution_id)
    ))
    or (timetable_entry_id is not null and exists (
      select 1 from public.timetable_entries te where te.id = timetable_entry_id
        and private.is_institution_member(te.institution_id)
    ))
  )
);
create policy "reminders_owner_update" on public.reminders
for update to authenticated using (user_id = (select auth.uid()))
with check (user_id = (select auth.uid()));
create policy "reminders_owner_delete" on public.reminders
for delete to authenticated using (user_id = (select auth.uid()));
create policy "notifications_owner_read" on public.notifications
for select to authenticated using (user_id = (select auth.uid()));
create policy "notifications_owner_update" on public.notifications
for update to authenticated using (user_id = (select auth.uid())) with check (user_id = (select auth.uid()));
create policy "push_subscriptions_owner_insert" on public.user_push_subscriptions
for insert to authenticated with check (user_id = (select auth.uid()));
create policy "push_subscriptions_owner_update" on public.user_push_subscriptions
for update to authenticated using (user_id = (select auth.uid())) with check (user_id = (select auth.uid()));
create policy "push_subscriptions_owner_delete" on public.user_push_subscriptions
for delete to authenticated using (user_id = (select auth.uid()));

create policy "audit_logs_read_admin_scope" on public.audit_logs
for select to authenticated using (
  private.is_super_admin()
  or (institution_id is not null and private.is_institution_admin(institution_id))
);
create policy "system_settings_super_admin_all" on public.system_settings
for all to authenticated using (private.is_super_admin()) with check (private.is_super_admin());

insert into storage.buckets (id, name, public, file_size_limit)
values
  ('timetable-files','timetable-files',false,10485760),
  ('keynote-attachments','keynote-attachments',false,20971520),
  ('avatars','avatars',false,5242880)
on conflict (id) do nothing;

create policy "timetable_files_read_member" on storage.objects
for select to authenticated using (
  bucket_id = 'timetable-files'
  and private.is_institution_member_text((storage.foldername(name))[1])
);
create policy "timetable_files_admin_insert" on storage.objects
for insert to authenticated with check (
  bucket_id = 'timetable-files'
  and private.is_institution_admin_text((storage.foldername(name))[1])
);
create policy "timetable_files_admin_update" on storage.objects
for update to authenticated using (
  bucket_id = 'timetable-files'
  and private.is_institution_admin_text((storage.foldername(name))[1])
) with check (
  bucket_id = 'timetable-files'
  and private.is_institution_admin_text((storage.foldername(name))[1])
);
create policy "timetable_files_admin_delete" on storage.objects
for delete to authenticated using (
  bucket_id = 'timetable-files'
  and private.is_institution_admin_text((storage.foldername(name))[1])
);

create policy "keynote_files_read_member" on storage.objects
for select to authenticated using (
  bucket_id = 'keynote-attachments'
  and private.is_institution_member_text((storage.foldername(name))[1])
);
create policy "keynote_files_admin_insert" on storage.objects
for insert to authenticated with check (
  bucket_id = 'keynote-attachments'
  and private.is_institution_admin_text((storage.foldername(name))[1])
);
create policy "keynote_files_admin_update" on storage.objects
for update to authenticated using (
  bucket_id = 'keynote-attachments'
  and private.is_institution_admin_text((storage.foldername(name))[1])
) with check (
  bucket_id = 'keynote-attachments'
  and private.is_institution_admin_text((storage.foldername(name))[1])
);
create policy "keynote_files_admin_delete" on storage.objects
for delete to authenticated using (
  bucket_id = 'keynote-attachments'
  and private.is_institution_admin_text((storage.foldername(name))[1])
);

create policy "avatars_owner_read" on storage.objects
for select to authenticated using (
  bucket_id = 'avatars' and (storage.foldername(name))[1] = (select auth.uid())::text
);
create policy "avatars_owner_insert" on storage.objects
for insert to authenticated with check (
  bucket_id = 'avatars' and (storage.foldername(name))[1] = (select auth.uid())::text
);
create policy "avatars_owner_update" on storage.objects
for update to authenticated using (
  bucket_id = 'avatars' and (storage.foldername(name))[1] = (select auth.uid())::text
) with check (
  bucket_id = 'avatars' and (storage.foldername(name))[1] = (select auth.uid())::text
);
create policy "avatars_owner_delete" on storage.objects
for delete to authenticated using (
  bucket_id = 'avatars' and (storage.foldername(name))[1] = (select auth.uid())::text
);
