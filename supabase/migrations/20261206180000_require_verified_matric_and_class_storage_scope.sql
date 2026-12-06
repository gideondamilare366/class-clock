-- Enforce approved email-first Student access and class-scoped Storage reads.
-- Missing, pending or rejected matric identity never unlocks academic data.

create or replace function private.is_institution_member(target_institution uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $function$
  select exists (
    select 1
    from public.institution_memberships im
    where im.institution_id = target_institution
      and im.user_id = (select auth.uid())
      and im.status = 'active'
      and (
        im.role <> 'student'
        or im.matric_verification_status = 'verified'
      )
  );
$function$;

create or replace function private.is_institution_member_text(target_institution text)
returns boolean
language sql
stable
security definer
set search_path = ''
as $function$
  select exists (
    select 1
    from public.institution_memberships im
    where im.institution_id::text = target_institution
      and im.user_id = (select auth.uid())
      and im.status = 'active'
      and (
        im.role <> 'student'
        or im.matric_verification_status = 'verified'
      )
  );
$function$;

create or replace function private.is_enrolled_in_class(
  target_institution uuid,
  target_class uuid
)
returns boolean
language sql
stable
security definer
set search_path = ''
as $function$
  select exists (
    select 1
    from public.enrollments e
    join public.institution_memberships im
      on im.institution_id = e.institution_id
     and im.user_id = e.student_id
    where e.institution_id = target_institution
      and e.class_id = target_class
      and e.student_id = (select auth.uid())
      and e.status = 'active'
      and im.role = 'student'
      and im.status = 'active'
      and im.matric_verification_status = 'verified'
  );
$function$;

create or replace function private.can_use_student_workspace()
returns boolean
language sql
stable
security definer
set search_path = ''
as $function$
  select exists (
    select 1
    from public.institution_memberships im
    where im.user_id = (select auth.uid())
      and im.status = 'active'
      and (
        (im.role = 'student' and im.matric_verification_status = 'verified')
        or im.role = 'course_rep'
      )
  );
$function$;

-- Object path contract:
--   <institution-uuid>/<class-uuid>/<filename>
--   <institution-uuid>/public/<filename>  (published institution-wide keynote only)
-- Institution-wide timetable source files are Admin-only; class consumers read
-- their scoped timetable entries rather than the original bulk upload.
create or replace function private.can_access_class_storage_object(
  target_bucket text,
  target_name text
)
returns boolean
language plpgsql
stable
security definer
set search_path = ''
as $function$
declare
  institution_part text := split_part(target_name, '/', 1);
  scope_part text := split_part(target_name, '/', 2);
  filename_part text := split_part(target_name, '/', 3);
  institution_uuid uuid;
  class_uuid uuid;
begin
  if target_bucket not in ('timetable-files', 'keynote-attachments')
    or target_name is null
    or array_length(string_to_array(target_name, '/'), 1) <> 3
    or length(institution_part) <> 36
    or institution_part !~* '^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}
    or scope_part = ''
    or filename_part in ('', '.', '..') then
    return false;
  end if;

  institution_uuid := institution_part::uuid;

  if target_bucket = 'keynote-attachments' and scope_part = 'public' then
    return private.is_institution_member(institution_uuid);
  end if;

  if length(scope_part) <> 36
    or scope_part !~* '^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12} then
    return false;
  end if;

  class_uuid := scope_part::uuid;

  return exists (
    select 1
    from public.classes c
    where c.id = class_uuid
      and c.institution_id = institution_uuid
      and (
        private.is_institution_admin(institution_uuid)
        or private.is_assigned_course_rep(institution_uuid, class_uuid)
        or private.is_enrolled_in_class(institution_uuid, class_uuid)
      )
  );
end;
$function$;

comment on function private.can_access_class_storage_object(text, text) is
  'Restricts private Storage reads to institution members, exact class scope, and exactly three safe path segments.';

create or replace function private.is_valid_admin_storage_write_path(
  target_bucket text,
  target_name text
)
returns boolean
language plpgsql
stable
security definer
set search_path = ''
as $function$
declare
  institution_part text := split_part(target_name, '/', 1);
  scope_part text := split_part(target_name, '/', 2);
  filename_part text := split_part(target_name, '/', 3);
  institution_uuid uuid;
  class_uuid uuid;
begin
  if target_bucket not in ('timetable-files', 'keynote-attachments')
    or target_name is null
    or array_length(string_to_array(target_name, '/'), 1) <> 3
    or length(institution_part) <> 36
    or institution_part !~* '^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}'
    or scope_part = ''
    or filename_part in ('', '.', '..') then
    return false;
  end if;

  institution_uuid := institution_part::uuid;
  if not private.is_institution_admin(institution_uuid) then
    return false;
  end if;

  if target_bucket = 'keynote-attachments' and scope_part = 'public' then
    return true;
  end if;

  if length(scope_part) <> 36
    or scope_part !~* '^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}' then
    return false;
  end if;

  class_uuid := scope_part::uuid;
  return exists (
    select 1 from public.classes c
    where c.id = class_uuid
      and c.institution_id = institution_uuid
  );
end;
$function$;

revoke all on function private.is_valid_admin_storage_write_path(text, text) from public, anon;
grant execute on function private.is_valid_admin_storage_write_path(text, text) to authenticated;

comment on function private.is_valid_admin_storage_write_path(text, text) is
  'Allows AAL2 institution Admin writes only under an existing class path, or the institution-wide public keynote path.';

drop policy if exists timetable_files_read_member on storage.objects;
drop policy if exists keynote_files_read_member on storage.objects;

create policy timetable_files_read_class_scope
on storage.objects for select to authenticated
using (
  bucket_id = 'timetable-files'
  and private.can_access_class_storage_object(bucket_id, name)
);

create policy keynote_files_read_class_scope
on storage.objects for select to authenticated
using (
  bucket_id = 'keynote-attachments'
  and private.can_access_class_storage_object(bucket_id, name)
);

-- Keep writes Admin-only. Validate the institution, exact class (or keynote public path), and filename.
drop policy if exists timetable_files_admin_insert on storage.objects;
create policy timetable_files_admin_insert
on storage.objects for insert to authenticated
with check (
  bucket_id = 'timetable-files'
  and private.is_valid_admin_storage_write_path(bucket_id, name)
);

drop policy if exists timetable_files_admin_update on storage.objects;
create policy timetable_files_admin_update
on storage.objects for update to authenticated
using (
  bucket_id = 'timetable-files'
  and private.is_valid_admin_storage_write_path(bucket_id, name)
)
with check (
  bucket_id = 'timetable-files'
  and private.is_valid_admin_storage_write_path(bucket_id, name)
);

drop policy if exists timetable_files_admin_delete on storage.objects;
create policy timetable_files_admin_delete
on storage.objects for delete to authenticated
using (
  bucket_id = 'timetable-files'
  and private.is_valid_admin_storage_write_path(bucket_id, name)
);

drop policy if exists keynote_files_admin_insert on storage.objects;
create policy keynote_files_admin_insert
on storage.objects for insert to authenticated
with check (
  bucket_id = 'keynote-attachments'
  and private.is_valid_admin_storage_write_path(bucket_id, name)
);

drop policy if exists keynote_files_admin_update on storage.objects;
create policy keynote_files_admin_update
on storage.objects for update to authenticated
using (
  bucket_id = 'keynote-attachments'
  and private.is_valid_admin_storage_write_path(bucket_id, name)
)
with check (
  bucket_id = 'keynote-attachments'
  and private.is_valid_admin_storage_write_path(bucket_id, name)
);

drop policy if exists keynote_files_admin_delete on storage.objects;
create policy keynote_files_admin_delete
on storage.objects for delete to authenticated
using (
  bucket_id = 'keynote-attachments'
  and private.is_valid_admin_storage_write_path(bucket_id, name)
);

comment on function private.can_access_class_storage_object(text, text) is
  'Authorizes private Storage reads only for a verified institution member enrolled in the exact class, an explicitly assigned Course Representative, or an AAL2 institution Admin. Institution-wide keynote objects use the public path segment.';

    or scope_part = ''
    or split_part(target_name, '/', 3) in ('', '.', '..')
    or split_part(target_name, '/', 4) <> '' then
    return false;
  end if;

  institution_uuid := institution_part::uuid;

  if target_bucket = 'keynote-attachments' and scope_part = 'public' then
    return private.is_institution_member(institution_uuid);
  end if;

  if scope_part !~* '^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$' then
    return false;
  end if;

  class_uuid := scope_part::uuid;

  return exists (
    select 1
    from public.classes c
    where c.id = class_uuid
      and c.institution_id = institution_uuid
      and (
        private.is_institution_admin(institution_uuid)
        or private.is_assigned_course_rep(institution_uuid, class_uuid)
        or private.is_enrolled_in_class(institution_uuid, class_uuid)
      )
  );
end;
$function$;

revoke all on function private.is_institution_member(uuid) from public, anon;
revoke all on function private.is_institution_member_text(text) from public, anon;
revoke all on function private.is_enrolled_in_class(uuid, uuid) from public, anon;
revoke all on function private.can_use_student_workspace() from public, anon;
revoke all on function private.can_access_class_storage_object(text, text) from public, anon;
grant execute on function private.is_institution_member(uuid) to authenticated;
grant execute on function private.is_institution_member_text(text) to authenticated;
grant execute on function private.is_enrolled_in_class(uuid, uuid) to authenticated;
grant execute on function private.can_use_student_workspace() to authenticated;
grant execute on function private.can_access_class_storage_object(text, text) to authenticated;

create or replace function private.is_valid_admin_storage_write_path(
  target_bucket text,
  target_name text
)
returns boolean
language plpgsql
stable
security definer
set search_path = ''
as $function$
declare
  institution_part text := split_part(target_name, '/', 1);
  scope_part text := split_part(target_name, '/', 2);
  institution_uuid uuid;
  class_uuid uuid;
begin
  if target_bucket not in ('timetable-files', 'keynote-attachments')
    or length(institution_part) <> 36
    or institution_part !~* '^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}'
    or scope_part = ''
    or split_part(target_name, '/', 3) = '' then
    return false;
  end if;

  institution_uuid := institution_part::uuid;
  if not private.is_institution_admin(institution_uuid) then
    return false;
  end if;

  if target_bucket = 'keynote-attachments' and scope_part = 'public' then
    return true;
  end if;

  if length(scope_part) <> 36
    or scope_part !~* '^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}' then
    return false;
  end if;

  class_uuid := scope_part::uuid;
  return exists (
    select 1 from public.classes c
    where c.id = class_uuid
      and c.institution_id = institution_uuid
  );
end;
$function$;

revoke all on function private.is_valid_admin_storage_write_path(text, text) from public, anon;
grant execute on function private.is_valid_admin_storage_write_path(text, text) to authenticated;

comment on function private.is_valid_admin_storage_write_path(text, text) is
  'Allows AAL2 institution Admin writes only under an existing class path, or the institution-wide public keynote path.';

drop policy if exists timetable_files_read_member on storage.objects;
drop policy if exists keynote_files_read_member on storage.objects;

create policy timetable_files_read_class_scope
on storage.objects for select to authenticated
using (
  bucket_id = 'timetable-files'
  and private.can_access_class_storage_object(bucket_id, name)
);

create policy keynote_files_read_class_scope
on storage.objects for select to authenticated
using (
  bucket_id = 'keynote-attachments'
  and private.can_access_class_storage_object(bucket_id, name)
);

-- Keep writes Admin-only. Validate the institution, exact class (or keynote public path), and filename.
drop policy if exists timetable_files_admin_insert on storage.objects;
create policy timetable_files_admin_insert
on storage.objects for insert to authenticated
with check (
  bucket_id = 'timetable-files'
  and private.is_valid_admin_storage_write_path(bucket_id, name)
);

drop policy if exists timetable_files_admin_update on storage.objects;
create policy timetable_files_admin_update
on storage.objects for update to authenticated
using (
  bucket_id = 'timetable-files'
  and private.is_valid_admin_storage_write_path(bucket_id, name)
)
with check (
  bucket_id = 'timetable-files'
  and private.is_valid_admin_storage_write_path(bucket_id, name)
);

drop policy if exists timetable_files_admin_delete on storage.objects;
create policy timetable_files_admin_delete
on storage.objects for delete to authenticated
using (
  bucket_id = 'timetable-files'
  and private.is_valid_admin_storage_write_path(bucket_id, name)
);

drop policy if exists keynote_files_admin_insert on storage.objects;
create policy keynote_files_admin_insert
on storage.objects for insert to authenticated
with check (
  bucket_id = 'keynote-attachments'
  and private.is_valid_admin_storage_write_path(bucket_id, name)
);

drop policy if exists keynote_files_admin_update on storage.objects;
create policy keynote_files_admin_update
on storage.objects for update to authenticated
using (
  bucket_id = 'keynote-attachments'
  and private.is_valid_admin_storage_write_path(bucket_id, name)
)
with check (
  bucket_id = 'keynote-attachments'
  and private.is_valid_admin_storage_write_path(bucket_id, name)
);

drop policy if exists keynote_files_admin_delete on storage.objects;
create policy keynote_files_admin_delete
on storage.objects for delete to authenticated
using (
  bucket_id = 'keynote-attachments'
  and private.is_valid_admin_storage_write_path(bucket_id, name)
);

comment on function private.can_access_class_storage_object(text, text) is
  'Authorizes private Storage reads only for a verified institution member enrolled in the exact class, an explicitly assigned Course Representative, or an AAL2 institution Admin. Institution-wide keynote objects use the public path segment.';

    or scope_part = ''
    or split_part(target_name, '/', 3) in ('', '.', '..')
    or split_part(target_name, '/', 4) <> '' then
    return false;
  end if;

  institution_uuid := institution_part::uuid;
  if not private.is_institution_admin(institution_uuid) then
    return false;
  end if;

  if target_bucket = 'keynote-attachments' and scope_part = 'public' then
    return true;
  end if;

  if length(scope_part) <> 36
    or scope_part !~* '^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}' then
    return false;
  end if;

  class_uuid := scope_part::uuid;
  return exists (
    select 1 from public.classes c
    where c.id = class_uuid
      and c.institution_id = institution_uuid
  );
end;
$function$;

revoke all on function private.is_valid_admin_storage_write_path(text, text) from public, anon;
grant execute on function private.is_valid_admin_storage_write_path(text, text) to authenticated;

comment on function private.is_valid_admin_storage_write_path(text, text) is
  'Allows AAL2 institution Admin writes only under an existing class path, or the institution-wide public keynote path.';

drop policy if exists timetable_files_read_member on storage.objects;
drop policy if exists keynote_files_read_member on storage.objects;

create policy timetable_files_read_class_scope
on storage.objects for select to authenticated
using (
  bucket_id = 'timetable-files'
  and private.can_access_class_storage_object(bucket_id, name)
);

create policy keynote_files_read_class_scope
on storage.objects for select to authenticated
using (
  bucket_id = 'keynote-attachments'
  and private.can_access_class_storage_object(bucket_id, name)
);

-- Keep writes Admin-only. Validate the institution, exact class (or keynote public path), and filename.
drop policy if exists timetable_files_admin_insert on storage.objects;
create policy timetable_files_admin_insert
on storage.objects for insert to authenticated
with check (
  bucket_id = 'timetable-files'
  and private.is_valid_admin_storage_write_path(bucket_id, name)
);

drop policy if exists timetable_files_admin_update on storage.objects;
create policy timetable_files_admin_update
on storage.objects for update to authenticated
using (
  bucket_id = 'timetable-files'
  and private.is_valid_admin_storage_write_path(bucket_id, name)
)
with check (
  bucket_id = 'timetable-files'
  and private.is_valid_admin_storage_write_path(bucket_id, name)
);

drop policy if exists timetable_files_admin_delete on storage.objects;
create policy timetable_files_admin_delete
on storage.objects for delete to authenticated
using (
  bucket_id = 'timetable-files'
  and private.is_valid_admin_storage_write_path(bucket_id, name)
);

drop policy if exists keynote_files_admin_insert on storage.objects;
create policy keynote_files_admin_insert
on storage.objects for insert to authenticated
with check (
  bucket_id = 'keynote-attachments'
  and private.is_valid_admin_storage_write_path(bucket_id, name)
);

drop policy if exists keynote_files_admin_update on storage.objects;
create policy keynote_files_admin_update
on storage.objects for update to authenticated
using (
  bucket_id = 'keynote-attachments'
  and private.is_valid_admin_storage_write_path(bucket_id, name)
)
with check (
  bucket_id = 'keynote-attachments'
  and private.is_valid_admin_storage_write_path(bucket_id, name)
);

drop policy if exists keynote_files_admin_delete on storage.objects;
create policy keynote_files_admin_delete
on storage.objects for delete to authenticated
using (
  bucket_id = 'keynote-attachments'
  and private.is_valid_admin_storage_write_path(bucket_id, name)
);

comment on function private.can_access_class_storage_object(text, text) is
  'Authorizes private Storage reads only for a verified institution member enrolled in the exact class, an explicitly assigned Course Representative, or an AAL2 institution Admin. Institution-wide keynote objects use the public path segment.';

    or scope_part = ''
    or split_part(target_name, '/', 3) in ('', '.', '..')
    or split_part(target_name, '/', 4) <> '' then
    return false;
  end if;

  institution_uuid := institution_part::uuid;

  if target_bucket = 'keynote-attachments' and scope_part = 'public' then
    return private.is_institution_member(institution_uuid);
  end if;

  if scope_part !~* '^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$' then
    return false;
  end if;

  class_uuid := scope_part::uuid;

  return exists (
    select 1
    from public.classes c
    where c.id = class_uuid
      and c.institution_id = institution_uuid
      and (
        private.is_institution_admin(institution_uuid)
        or private.is_assigned_course_rep(institution_uuid, class_uuid)
        or private.is_enrolled_in_class(institution_uuid, class_uuid)
      )
  );
end;
$function$;

revoke all on function private.is_institution_member(uuid) from public, anon;
revoke all on function private.is_institution_member_text(text) from public, anon;
revoke all on function private.is_enrolled_in_class(uuid, uuid) from public, anon;
revoke all on function private.can_use_student_workspace() from public, anon;
revoke all on function private.can_access_class_storage_object(text, text) from public, anon;
grant execute on function private.is_institution_member(uuid) to authenticated;
grant execute on function private.is_institution_member_text(text) to authenticated;
grant execute on function private.is_enrolled_in_class(uuid, uuid) to authenticated;
grant execute on function private.can_use_student_workspace() to authenticated;
grant execute on function private.can_access_class_storage_object(text, text) to authenticated;

create or replace function private.is_valid_admin_storage_write_path(
  target_bucket text,
  target_name text
)
returns boolean
language plpgsql
stable
security definer
set search_path = ''
as $function$
declare
  institution_part text := split_part(target_name, '/', 1);
  scope_part text := split_part(target_name, '/', 2);
  institution_uuid uuid;
  class_uuid uuid;
begin
  if target_bucket not in ('timetable-files', 'keynote-attachments')
    or length(institution_part) <> 36
    or institution_part !~* '^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}'
    or scope_part = ''
    or split_part(target_name, '/', 3) = '' then
    return false;
  end if;

  institution_uuid := institution_part::uuid;
  if not private.is_institution_admin(institution_uuid) then
    return false;
  end if;

  if target_bucket = 'keynote-attachments' and scope_part = 'public' then
    return true;
  end if;

  if length(scope_part) <> 36
    or scope_part !~* '^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}' then
    return false;
  end if;

  class_uuid := scope_part::uuid;
  return exists (
    select 1 from public.classes c
    where c.id = class_uuid
      and c.institution_id = institution_uuid
  );
end;
$function$;

revoke all on function private.is_valid_admin_storage_write_path(text, text) from public, anon;
grant execute on function private.is_valid_admin_storage_write_path(text, text) to authenticated;

comment on function private.is_valid_admin_storage_write_path(text, text) is
  'Allows AAL2 institution Admin writes only under an existing class path, or the institution-wide public keynote path.';

drop policy if exists timetable_files_read_member on storage.objects;
drop policy if exists keynote_files_read_member on storage.objects;

create policy timetable_files_read_class_scope
on storage.objects for select to authenticated
using (
  bucket_id = 'timetable-files'
  and private.can_access_class_storage_object(bucket_id, name)
);

create policy keynote_files_read_class_scope
on storage.objects for select to authenticated
using (
  bucket_id = 'keynote-attachments'
  and private.can_access_class_storage_object(bucket_id, name)
);

-- Keep writes Admin-only. Validate the institution, exact class (or keynote public path), and filename.
drop policy if exists timetable_files_admin_insert on storage.objects;
create policy timetable_files_admin_insert
on storage.objects for insert to authenticated
with check (
  bucket_id = 'timetable-files'
  and private.is_valid_admin_storage_write_path(bucket_id, name)
);

drop policy if exists timetable_files_admin_update on storage.objects;
create policy timetable_files_admin_update
on storage.objects for update to authenticated
using (
  bucket_id = 'timetable-files'
  and private.is_valid_admin_storage_write_path(bucket_id, name)
)
with check (
  bucket_id = 'timetable-files'
  and private.is_valid_admin_storage_write_path(bucket_id, name)
);

drop policy if exists timetable_files_admin_delete on storage.objects;
create policy timetable_files_admin_delete
on storage.objects for delete to authenticated
using (
  bucket_id = 'timetable-files'
  and private.is_valid_admin_storage_write_path(bucket_id, name)
);

drop policy if exists keynote_files_admin_insert on storage.objects;
create policy keynote_files_admin_insert
on storage.objects for insert to authenticated
with check (
  bucket_id = 'keynote-attachments'
  and private.is_valid_admin_storage_write_path(bucket_id, name)
);

drop policy if exists keynote_files_admin_update on storage.objects;
create policy keynote_files_admin_update
on storage.objects for update to authenticated
using (
  bucket_id = 'keynote-attachments'
  and private.is_valid_admin_storage_write_path(bucket_id, name)
)
with check (
  bucket_id = 'keynote-attachments'
  and private.is_valid_admin_storage_write_path(bucket_id, name)
);

drop policy if exists keynote_files_admin_delete on storage.objects;
create policy keynote_files_admin_delete
on storage.objects for delete to authenticated
using (
  bucket_id = 'keynote-attachments'
  and private.is_valid_admin_storage_write_path(bucket_id, name)
);

comment on function private.can_access_class_storage_object(text, text) is
  'Authorizes private Storage reads only for a verified institution member enrolled in the exact class, an explicitly assigned Course Representative, or an AAL2 institution Admin. Institution-wide keynote objects use the public path segment.';

    or scope_part = ''
    or filename_part in ('', '.', '..') then
    return false;
  end if;

  institution_uuid := institution_part::uuid;

  if target_bucket = 'keynote-attachments' and scope_part = 'public' then
    return private.is_institution_member(institution_uuid);
  end if;

  if length(scope_part) <> 36
    or scope_part !~* '^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}' then
    return false;
  end if;

  class_uuid := scope_part::uuid;

  return exists (
    select 1
    from public.classes c
    where c.id = class_uuid
      and c.institution_id = institution_uuid
      and (
        private.is_institution_admin(institution_uuid)
        or private.is_assigned_course_rep(institution_uuid, class_uuid)
        or private.is_enrolled_in_class(institution_uuid, class_uuid)
      )
  );
end;
$function$;

comment on function private.can_access_class_storage_object(text, text) is
  'Restricts private Storage reads to institution members, exact class scope, and exactly three safe path segments.';

create or replace function private.is_valid_admin_storage_write_path(
  target_bucket text,
  target_name text
)
returns boolean
language plpgsql
stable
security definer
set search_path = ''
as $function$
declare
  institution_part text := split_part(target_name, '/', 1);
  scope_part text := split_part(target_name, '/', 2);
  filename_part text := split_part(target_name, '/', 3);
  institution_uuid uuid;
  class_uuid uuid;
begin
  if target_bucket not in ('timetable-files', 'keynote-attachments')
    or target_name is null
    or array_length(string_to_array(target_name, '/'), 1) <> 3
    or length(institution_part) <> 36
    or institution_part !~* '^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}'
    or scope_part = ''
    or filename_part in ('', '.', '..') then
    return false;
  end if;

  institution_uuid := institution_part::uuid;
  if not private.is_institution_admin(institution_uuid) then
    return false;
  end if;

  if target_bucket = 'keynote-attachments' and scope_part = 'public' then
    return true;
  end if;

  if length(scope_part) <> 36
    or scope_part !~* '^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}' then
    return false;
  end if;

  class_uuid := scope_part::uuid;
  return exists (
    select 1 from public.classes c
    where c.id = class_uuid
      and c.institution_id = institution_uuid
  );
end;
$function$;

revoke all on function private.is_valid_admin_storage_write_path(text, text) from public, anon;
grant execute on function private.is_valid_admin_storage_write_path(text, text) to authenticated;

comment on function private.is_valid_admin_storage_write_path(text, text) is
  'Allows AAL2 institution Admin writes only under an existing class path, or the institution-wide public keynote path.';

drop policy if exists timetable_files_read_member on storage.objects;
drop policy if exists keynote_files_read_member on storage.objects;

create policy timetable_files_read_class_scope
on storage.objects for select to authenticated
using (
  bucket_id = 'timetable-files'
  and private.can_access_class_storage_object(bucket_id, name)
);

create policy keynote_files_read_class_scope
on storage.objects for select to authenticated
using (
  bucket_id = 'keynote-attachments'
  and private.can_access_class_storage_object(bucket_id, name)
);

-- Keep writes Admin-only. Validate the institution, exact class (or keynote public path), and filename.
drop policy if exists timetable_files_admin_insert on storage.objects;
create policy timetable_files_admin_insert
on storage.objects for insert to authenticated
with check (
  bucket_id = 'timetable-files'
  and private.is_valid_admin_storage_write_path(bucket_id, name)
);

drop policy if exists timetable_files_admin_update on storage.objects;
create policy timetable_files_admin_update
on storage.objects for update to authenticated
using (
  bucket_id = 'timetable-files'
  and private.is_valid_admin_storage_write_path(bucket_id, name)
)
with check (
  bucket_id = 'timetable-files'
  and private.is_valid_admin_storage_write_path(bucket_id, name)
);

drop policy if exists timetable_files_admin_delete on storage.objects;
create policy timetable_files_admin_delete
on storage.objects for delete to authenticated
using (
  bucket_id = 'timetable-files'
  and private.is_valid_admin_storage_write_path(bucket_id, name)
);

drop policy if exists keynote_files_admin_insert on storage.objects;
create policy keynote_files_admin_insert
on storage.objects for insert to authenticated
with check (
  bucket_id = 'keynote-attachments'
  and private.is_valid_admin_storage_write_path(bucket_id, name)
);

drop policy if exists keynote_files_admin_update on storage.objects;
create policy keynote_files_admin_update
on storage.objects for update to authenticated
using (
  bucket_id = 'keynote-attachments'
  and private.is_valid_admin_storage_write_path(bucket_id, name)
)
with check (
  bucket_id = 'keynote-attachments'
  and private.is_valid_admin_storage_write_path(bucket_id, name)
);

drop policy if exists keynote_files_admin_delete on storage.objects;
create policy keynote_files_admin_delete
on storage.objects for delete to authenticated
using (
  bucket_id = 'keynote-attachments'
  and private.is_valid_admin_storage_write_path(bucket_id, name)
);

comment on function private.can_access_class_storage_object(text, text) is
  'Authorizes private Storage reads only for a verified institution member enrolled in the exact class, an explicitly assigned Course Representative, or an AAL2 institution Admin. Institution-wide keynote objects use the public path segment.';

    or scope_part = ''
    or split_part(target_name, '/', 3) in ('', '.', '..')
    or split_part(target_name, '/', 4) <> '' then
    return false;
  end if;

  institution_uuid := institution_part::uuid;

  if target_bucket = 'keynote-attachments' and scope_part = 'public' then
    return private.is_institution_member(institution_uuid);
  end if;

  if scope_part !~* '^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$' then
    return false;
  end if;

  class_uuid := scope_part::uuid;

  return exists (
    select 1
    from public.classes c
    where c.id = class_uuid
      and c.institution_id = institution_uuid
      and (
        private.is_institution_admin(institution_uuid)
        or private.is_assigned_course_rep(institution_uuid, class_uuid)
        or private.is_enrolled_in_class(institution_uuid, class_uuid)
      )
  );
end;
$function$;

revoke all on function private.is_institution_member(uuid) from public, anon;
revoke all on function private.is_institution_member_text(text) from public, anon;
revoke all on function private.is_enrolled_in_class(uuid, uuid) from public, anon;
revoke all on function private.can_use_student_workspace() from public, anon;
revoke all on function private.can_access_class_storage_object(text, text) from public, anon;
grant execute on function private.is_institution_member(uuid) to authenticated;
grant execute on function private.is_institution_member_text(text) to authenticated;
grant execute on function private.is_enrolled_in_class(uuid, uuid) to authenticated;
grant execute on function private.can_use_student_workspace() to authenticated;
grant execute on function private.can_access_class_storage_object(text, text) to authenticated;

create or replace function private.is_valid_admin_storage_write_path(
  target_bucket text,
  target_name text
)
returns boolean
language plpgsql
stable
security definer
set search_path = ''
as $function$
declare
  institution_part text := split_part(target_name, '/', 1);
  scope_part text := split_part(target_name, '/', 2);
  institution_uuid uuid;
  class_uuid uuid;
begin
  if target_bucket not in ('timetable-files', 'keynote-attachments')
    or length(institution_part) <> 36
    or institution_part !~* '^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}'
    or scope_part = ''
    or split_part(target_name, '/', 3) = '' then
    return false;
  end if;

  institution_uuid := institution_part::uuid;
  if not private.is_institution_admin(institution_uuid) then
    return false;
  end if;

  if target_bucket = 'keynote-attachments' and scope_part = 'public' then
    return true;
  end if;

  if length(scope_part) <> 36
    or scope_part !~* '^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}' then
    return false;
  end if;

  class_uuid := scope_part::uuid;
  return exists (
    select 1 from public.classes c
    where c.id = class_uuid
      and c.institution_id = institution_uuid
  );
end;
$function$;

revoke all on function private.is_valid_admin_storage_write_path(text, text) from public, anon;
grant execute on function private.is_valid_admin_storage_write_path(text, text) to authenticated;

comment on function private.is_valid_admin_storage_write_path(text, text) is
  'Allows AAL2 institution Admin writes only under an existing class path, or the institution-wide public keynote path.';

drop policy if exists timetable_files_read_member on storage.objects;
drop policy if exists keynote_files_read_member on storage.objects;

create policy timetable_files_read_class_scope
on storage.objects for select to authenticated
using (
  bucket_id = 'timetable-files'
  and private.can_access_class_storage_object(bucket_id, name)
);

create policy keynote_files_read_class_scope
on storage.objects for select to authenticated
using (
  bucket_id = 'keynote-attachments'
  and private.can_access_class_storage_object(bucket_id, name)
);

-- Keep writes Admin-only. Validate the institution, exact class (or keynote public path), and filename.
drop policy if exists timetable_files_admin_insert on storage.objects;
create policy timetable_files_admin_insert
on storage.objects for insert to authenticated
with check (
  bucket_id = 'timetable-files'
  and private.is_valid_admin_storage_write_path(bucket_id, name)
);

drop policy if exists timetable_files_admin_update on storage.objects;
create policy timetable_files_admin_update
on storage.objects for update to authenticated
using (
  bucket_id = 'timetable-files'
  and private.is_valid_admin_storage_write_path(bucket_id, name)
)
with check (
  bucket_id = 'timetable-files'
  and private.is_valid_admin_storage_write_path(bucket_id, name)
);

drop policy if exists timetable_files_admin_delete on storage.objects;
create policy timetable_files_admin_delete
on storage.objects for delete to authenticated
using (
  bucket_id = 'timetable-files'
  and private.is_valid_admin_storage_write_path(bucket_id, name)
);

drop policy if exists keynote_files_admin_insert on storage.objects;
create policy keynote_files_admin_insert
on storage.objects for insert to authenticated
with check (
  bucket_id = 'keynote-attachments'
  and private.is_valid_admin_storage_write_path(bucket_id, name)
);

drop policy if exists keynote_files_admin_update on storage.objects;
create policy keynote_files_admin_update
on storage.objects for update to authenticated
using (
  bucket_id = 'keynote-attachments'
  and private.is_valid_admin_storage_write_path(bucket_id, name)
)
with check (
  bucket_id = 'keynote-attachments'
  and private.is_valid_admin_storage_write_path(bucket_id, name)
);

drop policy if exists keynote_files_admin_delete on storage.objects;
create policy keynote_files_admin_delete
on storage.objects for delete to authenticated
using (
  bucket_id = 'keynote-attachments'
  and private.is_valid_admin_storage_write_path(bucket_id, name)
);

comment on function private.can_access_class_storage_object(text, text) is
  'Authorizes private Storage reads only for a verified institution member enrolled in the exact class, an explicitly assigned Course Representative, or an AAL2 institution Admin. Institution-wide keynote objects use the public path segment.';

    or scope_part = ''
    or split_part(target_name, '/', 3) in ('', '.', '..')
    or split_part(target_name, '/', 4) <> '' then
    return false;
  end if;

  institution_uuid := institution_part::uuid;
  if not private.is_institution_admin(institution_uuid) then
    return false;
  end if;

  if target_bucket = 'keynote-attachments' and scope_part = 'public' then
    return true;
  end if;

  if length(scope_part) <> 36
    or scope_part !~* '^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}' then
    return false;
  end if;

  class_uuid := scope_part::uuid;
  return exists (
    select 1 from public.classes c
    where c.id = class_uuid
      and c.institution_id = institution_uuid
  );
end;
$function$;

revoke all on function private.is_valid_admin_storage_write_path(text, text) from public, anon;
grant execute on function private.is_valid_admin_storage_write_path(text, text) to authenticated;

comment on function private.is_valid_admin_storage_write_path(text, text) is
  'Allows AAL2 institution Admin writes only under an existing class path, or the institution-wide public keynote path.';

drop policy if exists timetable_files_read_member on storage.objects;
drop policy if exists keynote_files_read_member on storage.objects;

create policy timetable_files_read_class_scope
on storage.objects for select to authenticated
using (
  bucket_id = 'timetable-files'
  and private.can_access_class_storage_object(bucket_id, name)
);

create policy keynote_files_read_class_scope
on storage.objects for select to authenticated
using (
  bucket_id = 'keynote-attachments'
  and private.can_access_class_storage_object(bucket_id, name)
);

-- Keep writes Admin-only. Validate the institution, exact class (or keynote public path), and filename.
drop policy if exists timetable_files_admin_insert on storage.objects;
create policy timetable_files_admin_insert
on storage.objects for insert to authenticated
with check (
  bucket_id = 'timetable-files'
  and private.is_valid_admin_storage_write_path(bucket_id, name)
);

drop policy if exists timetable_files_admin_update on storage.objects;
create policy timetable_files_admin_update
on storage.objects for update to authenticated
using (
  bucket_id = 'timetable-files'
  and private.is_valid_admin_storage_write_path(bucket_id, name)
)
with check (
  bucket_id = 'timetable-files'
  and private.is_valid_admin_storage_write_path(bucket_id, name)
);

drop policy if exists timetable_files_admin_delete on storage.objects;
create policy timetable_files_admin_delete
on storage.objects for delete to authenticated
using (
  bucket_id = 'timetable-files'
  and private.is_valid_admin_storage_write_path(bucket_id, name)
);

drop policy if exists keynote_files_admin_insert on storage.objects;
create policy keynote_files_admin_insert
on storage.objects for insert to authenticated
with check (
  bucket_id = 'keynote-attachments'
  and private.is_valid_admin_storage_write_path(bucket_id, name)
);

drop policy if exists keynote_files_admin_update on storage.objects;
create policy keynote_files_admin_update
on storage.objects for update to authenticated
using (
  bucket_id = 'keynote-attachments'
  and private.is_valid_admin_storage_write_path(bucket_id, name)
)
with check (
  bucket_id = 'keynote-attachments'
  and private.is_valid_admin_storage_write_path(bucket_id, name)
);

drop policy if exists keynote_files_admin_delete on storage.objects;
create policy keynote_files_admin_delete
on storage.objects for delete to authenticated
using (
  bucket_id = 'keynote-attachments'
  and private.is_valid_admin_storage_write_path(bucket_id, name)
);

comment on function private.can_access_class_storage_object(text, text) is
  'Authorizes private Storage reads only for a verified institution member enrolled in the exact class, an explicitly assigned Course Representative, or an AAL2 institution Admin. Institution-wide keynote objects use the public path segment.';

    or scope_part = ''
    or split_part(target_name, '/', 3) in ('', '.', '..')
    or split_part(target_name, '/', 4) <> '' then
    return false;
  end if;

  institution_uuid := institution_part::uuid;

  if target_bucket = 'keynote-attachments' and scope_part = 'public' then
    return private.is_institution_member(institution_uuid);
  end if;

  if scope_part !~* '^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$' then
    return false;
  end if;

  class_uuid := scope_part::uuid;

  return exists (
    select 1
    from public.classes c
    where c.id = class_uuid
      and c.institution_id = institution_uuid
      and (
        private.is_institution_admin(institution_uuid)
        or private.is_assigned_course_rep(institution_uuid, class_uuid)
        or private.is_enrolled_in_class(institution_uuid, class_uuid)
      )
  );
end;
$function$;

revoke all on function private.is_institution_member(uuid) from public, anon;
revoke all on function private.is_institution_member_text(text) from public, anon;
revoke all on function private.is_enrolled_in_class(uuid, uuid) from public, anon;
revoke all on function private.can_use_student_workspace() from public, anon;
revoke all on function private.can_access_class_storage_object(text, text) from public, anon;
grant execute on function private.is_institution_member(uuid) to authenticated;
grant execute on function private.is_institution_member_text(text) to authenticated;
grant execute on function private.is_enrolled_in_class(uuid, uuid) to authenticated;
grant execute on function private.can_use_student_workspace() to authenticated;
grant execute on function private.can_access_class_storage_object(text, text) to authenticated;

create or replace function private.is_valid_admin_storage_write_path(
  target_bucket text,
  target_name text
)
returns boolean
language plpgsql
stable
security definer
set search_path = ''
as $function$
declare
  institution_part text := split_part(target_name, '/', 1);
  scope_part text := split_part(target_name, '/', 2);
  institution_uuid uuid;
  class_uuid uuid;
begin
  if target_bucket not in ('timetable-files', 'keynote-attachments')
    or length(institution_part) <> 36
    or institution_part !~* '^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}'
    or scope_part = ''
    or split_part(target_name, '/', 3) = '' then
    return false;
  end if;

  institution_uuid := institution_part::uuid;
  if not private.is_institution_admin(institution_uuid) then
    return false;
  end if;

  if target_bucket = 'keynote-attachments' and scope_part = 'public' then
    return true;
  end if;

  if length(scope_part) <> 36
    or scope_part !~* '^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}' then
    return false;
  end if;

  class_uuid := scope_part::uuid;
  return exists (
    select 1 from public.classes c
    where c.id = class_uuid
      and c.institution_id = institution_uuid
  );
end;
$function$;

revoke all on function private.is_valid_admin_storage_write_path(text, text) from public, anon;
grant execute on function private.is_valid_admin_storage_write_path(text, text) to authenticated;

comment on function private.is_valid_admin_storage_write_path(text, text) is
  'Allows AAL2 institution Admin writes only under an existing class path, or the institution-wide public keynote path.';

drop policy if exists timetable_files_read_member on storage.objects;
drop policy if exists keynote_files_read_member on storage.objects;

create policy timetable_files_read_class_scope
on storage.objects for select to authenticated
using (
  bucket_id = 'timetable-files'
  and private.can_access_class_storage_object(bucket_id, name)
);

create policy keynote_files_read_class_scope
on storage.objects for select to authenticated
using (
  bucket_id = 'keynote-attachments'
  and private.can_access_class_storage_object(bucket_id, name)
);

-- Keep writes Admin-only. Validate the institution, exact class (or keynote public path), and filename.
drop policy if exists timetable_files_admin_insert on storage.objects;
create policy timetable_files_admin_insert
on storage.objects for insert to authenticated
with check (
  bucket_id = 'timetable-files'
  and private.is_valid_admin_storage_write_path(bucket_id, name)
);

drop policy if exists timetable_files_admin_update on storage.objects;
create policy timetable_files_admin_update
on storage.objects for update to authenticated
using (
  bucket_id = 'timetable-files'
  and private.is_valid_admin_storage_write_path(bucket_id, name)
)
with check (
  bucket_id = 'timetable-files'
  and private.is_valid_admin_storage_write_path(bucket_id, name)
);

drop policy if exists timetable_files_admin_delete on storage.objects;
create policy timetable_files_admin_delete
on storage.objects for delete to authenticated
using (
  bucket_id = 'timetable-files'
  and private.is_valid_admin_storage_write_path(bucket_id, name)
);

drop policy if exists keynote_files_admin_insert on storage.objects;
create policy keynote_files_admin_insert
on storage.objects for insert to authenticated
with check (
  bucket_id = 'keynote-attachments'
  and private.is_valid_admin_storage_write_path(bucket_id, name)
);

drop policy if exists keynote_files_admin_update on storage.objects;
create policy keynote_files_admin_update
on storage.objects for update to authenticated
using (
  bucket_id = 'keynote-attachments'
  and private.is_valid_admin_storage_write_path(bucket_id, name)
)
with check (
  bucket_id = 'keynote-attachments'
  and private.is_valid_admin_storage_write_path(bucket_id, name)
);

drop policy if exists keynote_files_admin_delete on storage.objects;
create policy keynote_files_admin_delete
on storage.objects for delete to authenticated
using (
  bucket_id = 'keynote-attachments'
  and private.is_valid_admin_storage_write_path(bucket_id, name)
);

comment on function private.can_access_class_storage_object(text, text) is
  'Authorizes private Storage reads only for a verified institution member enrolled in the exact class, an explicitly assigned Course Representative, or an AAL2 institution Admin. Institution-wide keynote objects use the public path segment.';
 then
    return false;
  end if;

  class_uuid := scope_part::uuid;

  return exists (
    select 1
    from public.classes c
    where c.id = class_uuid
      and c.institution_id = institution_uuid
      and (
        private.is_institution_admin(institution_uuid)
        or private.is_assigned_course_rep(institution_uuid, class_uuid)
        or private.is_enrolled_in_class(institution_uuid, class_uuid)
      )
  );
end;
$function$;

comment on function private.can_access_class_storage_object(text, text) is
  'Restricts private Storage reads to institution members, exact class scope, and exactly three safe path segments.';

create or replace function private.is_valid_admin_storage_write_path(
  target_bucket text,
  target_name text
)
returns boolean
language plpgsql
stable
security definer
set search_path = ''
as $function$
declare
  institution_part text := split_part(target_name, '/', 1);
  scope_part text := split_part(target_name, '/', 2);
  filename_part text := split_part(target_name, '/', 3);
  institution_uuid uuid;
  class_uuid uuid;
begin
  if target_bucket not in ('timetable-files', 'keynote-attachments')
    or target_name is null
    or array_length(string_to_array(target_name, '/'), 1) <> 3
    or length(institution_part) <> 36
    or institution_part !~* '^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}'
    or scope_part = ''
    or filename_part in ('', '.', '..') then
    return false;
  end if;

  institution_uuid := institution_part::uuid;
  if not private.is_institution_admin(institution_uuid) then
    return false;
  end if;

  if target_bucket = 'keynote-attachments' and scope_part = 'public' then
    return true;
  end if;

  if length(scope_part) <> 36
    or scope_part !~* '^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}' then
    return false;
  end if;

  class_uuid := scope_part::uuid;
  return exists (
    select 1 from public.classes c
    where c.id = class_uuid
      and c.institution_id = institution_uuid
  );
end;
$function$;

revoke all on function private.is_valid_admin_storage_write_path(text, text) from public, anon;
grant execute on function private.is_valid_admin_storage_write_path(text, text) to authenticated;

comment on function private.is_valid_admin_storage_write_path(text, text) is
  'Allows AAL2 institution Admin writes only under an existing class path, or the institution-wide public keynote path.';

drop policy if exists timetable_files_read_member on storage.objects;
drop policy if exists keynote_files_read_member on storage.objects;

create policy timetable_files_read_class_scope
on storage.objects for select to authenticated
using (
  bucket_id = 'timetable-files'
  and private.can_access_class_storage_object(bucket_id, name)
);

create policy keynote_files_read_class_scope
on storage.objects for select to authenticated
using (
  bucket_id = 'keynote-attachments'
  and private.can_access_class_storage_object(bucket_id, name)
);

-- Keep writes Admin-only. Validate the institution, exact class (or keynote public path), and filename.
drop policy if exists timetable_files_admin_insert on storage.objects;
create policy timetable_files_admin_insert
on storage.objects for insert to authenticated
with check (
  bucket_id = 'timetable-files'
  and private.is_valid_admin_storage_write_path(bucket_id, name)
);

drop policy if exists timetable_files_admin_update on storage.objects;
create policy timetable_files_admin_update
on storage.objects for update to authenticated
using (
  bucket_id = 'timetable-files'
  and private.is_valid_admin_storage_write_path(bucket_id, name)
)
with check (
  bucket_id = 'timetable-files'
  and private.is_valid_admin_storage_write_path(bucket_id, name)
);

drop policy if exists timetable_files_admin_delete on storage.objects;
create policy timetable_files_admin_delete
on storage.objects for delete to authenticated
using (
  bucket_id = 'timetable-files'
  and private.is_valid_admin_storage_write_path(bucket_id, name)
);

drop policy if exists keynote_files_admin_insert on storage.objects;
create policy keynote_files_admin_insert
on storage.objects for insert to authenticated
with check (
  bucket_id = 'keynote-attachments'
  and private.is_valid_admin_storage_write_path(bucket_id, name)
);

drop policy if exists keynote_files_admin_update on storage.objects;
create policy keynote_files_admin_update
on storage.objects for update to authenticated
using (
  bucket_id = 'keynote-attachments'
  and private.is_valid_admin_storage_write_path(bucket_id, name)
)
with check (
  bucket_id = 'keynote-attachments'
  and private.is_valid_admin_storage_write_path(bucket_id, name)
);

drop policy if exists keynote_files_admin_delete on storage.objects;
create policy keynote_files_admin_delete
on storage.objects for delete to authenticated
using (
  bucket_id = 'keynote-attachments'
  and private.is_valid_admin_storage_write_path(bucket_id, name)
);

comment on function private.can_access_class_storage_object(text, text) is
  'Authorizes private Storage reads only for a verified institution member enrolled in the exact class, an explicitly assigned Course Representative, or an AAL2 institution Admin. Institution-wide keynote objects use the public path segment.';

    or scope_part = ''
    or split_part(target_name, '/', 3) in ('', '.', '..')
    or split_part(target_name, '/', 4) <> '' then
    return false;
  end if;

  institution_uuid := institution_part::uuid;

  if target_bucket = 'keynote-attachments' and scope_part = 'public' then
    return private.is_institution_member(institution_uuid);
  end if;

  if scope_part !~* '^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$' then
    return false;
  end if;

  class_uuid := scope_part::uuid;

  return exists (
    select 1
    from public.classes c
    where c.id = class_uuid
      and c.institution_id = institution_uuid
      and (
        private.is_institution_admin(institution_uuid)
        or private.is_assigned_course_rep(institution_uuid, class_uuid)
        or private.is_enrolled_in_class(institution_uuid, class_uuid)
      )
  );
end;
$function$;

revoke all on function private.is_institution_member(uuid) from public, anon;
revoke all on function private.is_institution_member_text(text) from public, anon;
revoke all on function private.is_enrolled_in_class(uuid, uuid) from public, anon;
revoke all on function private.can_use_student_workspace() from public, anon;
revoke all on function private.can_access_class_storage_object(text, text) from public, anon;
grant execute on function private.is_institution_member(uuid) to authenticated;
grant execute on function private.is_institution_member_text(text) to authenticated;
grant execute on function private.is_enrolled_in_class(uuid, uuid) to authenticated;
grant execute on function private.can_use_student_workspace() to authenticated;
grant execute on function private.can_access_class_storage_object(text, text) to authenticated;

create or replace function private.is_valid_admin_storage_write_path(
  target_bucket text,
  target_name text
)
returns boolean
language plpgsql
stable
security definer
set search_path = ''
as $function$
declare
  institution_part text := split_part(target_name, '/', 1);
  scope_part text := split_part(target_name, '/', 2);
  institution_uuid uuid;
  class_uuid uuid;
begin
  if target_bucket not in ('timetable-files', 'keynote-attachments')
    or length(institution_part) <> 36
    or institution_part !~* '^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}'
    or scope_part = ''
    or split_part(target_name, '/', 3) = '' then
    return false;
  end if;

  institution_uuid := institution_part::uuid;
  if not private.is_institution_admin(institution_uuid) then
    return false;
  end if;

  if target_bucket = 'keynote-attachments' and scope_part = 'public' then
    return true;
  end if;

  if length(scope_part) <> 36
    or scope_part !~* '^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}' then
    return false;
  end if;

  class_uuid := scope_part::uuid;
  return exists (
    select 1 from public.classes c
    where c.id = class_uuid
      and c.institution_id = institution_uuid
  );
end;
$function$;

revoke all on function private.is_valid_admin_storage_write_path(text, text) from public, anon;
grant execute on function private.is_valid_admin_storage_write_path(text, text) to authenticated;

comment on function private.is_valid_admin_storage_write_path(text, text) is
  'Allows AAL2 institution Admin writes only under an existing class path, or the institution-wide public keynote path.';

drop policy if exists timetable_files_read_member on storage.objects;
drop policy if exists keynote_files_read_member on storage.objects;

create policy timetable_files_read_class_scope
on storage.objects for select to authenticated
using (
  bucket_id = 'timetable-files'
  and private.can_access_class_storage_object(bucket_id, name)
);

create policy keynote_files_read_class_scope
on storage.objects for select to authenticated
using (
  bucket_id = 'keynote-attachments'
  and private.can_access_class_storage_object(bucket_id, name)
);

-- Keep writes Admin-only. Validate the institution, exact class (or keynote public path), and filename.
drop policy if exists timetable_files_admin_insert on storage.objects;
create policy timetable_files_admin_insert
on storage.objects for insert to authenticated
with check (
  bucket_id = 'timetable-files'
  and private.is_valid_admin_storage_write_path(bucket_id, name)
);

drop policy if exists timetable_files_admin_update on storage.objects;
create policy timetable_files_admin_update
on storage.objects for update to authenticated
using (
  bucket_id = 'timetable-files'
  and private.is_valid_admin_storage_write_path(bucket_id, name)
)
with check (
  bucket_id = 'timetable-files'
  and private.is_valid_admin_storage_write_path(bucket_id, name)
);

drop policy if exists timetable_files_admin_delete on storage.objects;
create policy timetable_files_admin_delete
on storage.objects for delete to authenticated
using (
  bucket_id = 'timetable-files'
  and private.is_valid_admin_storage_write_path(bucket_id, name)
);

drop policy if exists keynote_files_admin_insert on storage.objects;
create policy keynote_files_admin_insert
on storage.objects for insert to authenticated
with check (
  bucket_id = 'keynote-attachments'
  and private.is_valid_admin_storage_write_path(bucket_id, name)
);

drop policy if exists keynote_files_admin_update on storage.objects;
create policy keynote_files_admin_update
on storage.objects for update to authenticated
using (
  bucket_id = 'keynote-attachments'
  and private.is_valid_admin_storage_write_path(bucket_id, name)
)
with check (
  bucket_id = 'keynote-attachments'
  and private.is_valid_admin_storage_write_path(bucket_id, name)
);

drop policy if exists keynote_files_admin_delete on storage.objects;
create policy keynote_files_admin_delete
on storage.objects for delete to authenticated
using (
  bucket_id = 'keynote-attachments'
  and private.is_valid_admin_storage_write_path(bucket_id, name)
);

comment on function private.can_access_class_storage_object(text, text) is
  'Authorizes private Storage reads only for a verified institution member enrolled in the exact class, an explicitly assigned Course Representative, or an AAL2 institution Admin. Institution-wide keynote objects use the public path segment.';

    or scope_part = ''
    or split_part(target_name, '/', 3) in ('', '.', '..')
    or split_part(target_name, '/', 4) <> '' then
    return false;
  end if;

  institution_uuid := institution_part::uuid;
  if not private.is_institution_admin(institution_uuid) then
    return false;
  end if;

  if target_bucket = 'keynote-attachments' and scope_part = 'public' then
    return true;
  end if;

  if length(scope_part) <> 36
    or scope_part !~* '^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}' then
    return false;
  end if;

  class_uuid := scope_part::uuid;
  return exists (
    select 1 from public.classes c
    where c.id = class_uuid
      and c.institution_id = institution_uuid
  );
end;
$function$;

revoke all on function private.is_valid_admin_storage_write_path(text, text) from public, anon;
grant execute on function private.is_valid_admin_storage_write_path(text, text) to authenticated;

comment on function private.is_valid_admin_storage_write_path(text, text) is
  'Allows AAL2 institution Admin writes only under an existing class path, or the institution-wide public keynote path.';

drop policy if exists timetable_files_read_member on storage.objects;
drop policy if exists keynote_files_read_member on storage.objects;

create policy timetable_files_read_class_scope
on storage.objects for select to authenticated
using (
  bucket_id = 'timetable-files'
  and private.can_access_class_storage_object(bucket_id, name)
);

create policy keynote_files_read_class_scope
on storage.objects for select to authenticated
using (
  bucket_id = 'keynote-attachments'
  and private.can_access_class_storage_object(bucket_id, name)
);

-- Keep writes Admin-only. Validate the institution, exact class (or keynote public path), and filename.
drop policy if exists timetable_files_admin_insert on storage.objects;
create policy timetable_files_admin_insert
on storage.objects for insert to authenticated
with check (
  bucket_id = 'timetable-files'
  and private.is_valid_admin_storage_write_path(bucket_id, name)
);

drop policy if exists timetable_files_admin_update on storage.objects;
create policy timetable_files_admin_update
on storage.objects for update to authenticated
using (
  bucket_id = 'timetable-files'
  and private.is_valid_admin_storage_write_path(bucket_id, name)
)
with check (
  bucket_id = 'timetable-files'
  and private.is_valid_admin_storage_write_path(bucket_id, name)
);

drop policy if exists timetable_files_admin_delete on storage.objects;
create policy timetable_files_admin_delete
on storage.objects for delete to authenticated
using (
  bucket_id = 'timetable-files'
  and private.is_valid_admin_storage_write_path(bucket_id, name)
);

drop policy if exists keynote_files_admin_insert on storage.objects;
create policy keynote_files_admin_insert
on storage.objects for insert to authenticated
with check (
  bucket_id = 'keynote-attachments'
  and private.is_valid_admin_storage_write_path(bucket_id, name)
);

drop policy if exists keynote_files_admin_update on storage.objects;
create policy keynote_files_admin_update
on storage.objects for update to authenticated
using (
  bucket_id = 'keynote-attachments'
  and private.is_valid_admin_storage_write_path(bucket_id, name)
)
with check (
  bucket_id = 'keynote-attachments'
  and private.is_valid_admin_storage_write_path(bucket_id, name)
);

drop policy if exists keynote_files_admin_delete on storage.objects;
create policy keynote_files_admin_delete
on storage.objects for delete to authenticated
using (
  bucket_id = 'keynote-attachments'
  and private.is_valid_admin_storage_write_path(bucket_id, name)
);

comment on function private.can_access_class_storage_object(text, text) is
  'Authorizes private Storage reads only for a verified institution member enrolled in the exact class, an explicitly assigned Course Representative, or an AAL2 institution Admin. Institution-wide keynote objects use the public path segment.';

    or scope_part = ''
    or split_part(target_name, '/', 3) in ('', '.', '..')
    or split_part(target_name, '/', 4) <> '' then
    return false;
  end if;

  institution_uuid := institution_part::uuid;

  if target_bucket = 'keynote-attachments' and scope_part = 'public' then
    return private.is_institution_member(institution_uuid);
  end if;

  if scope_part !~* '^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$' then
    return false;
  end if;

  class_uuid := scope_part::uuid;

  return exists (
    select 1
    from public.classes c
    where c.id = class_uuid
      and c.institution_id = institution_uuid
      and (
        private.is_institution_admin(institution_uuid)
        or private.is_assigned_course_rep(institution_uuid, class_uuid)
        or private.is_enrolled_in_class(institution_uuid, class_uuid)
      )
  );
end;
$function$;

revoke all on function private.is_institution_member(uuid) from public, anon;
revoke all on function private.is_institution_member_text(text) from public, anon;
revoke all on function private.is_enrolled_in_class(uuid, uuid) from public, anon;
revoke all on function private.can_use_student_workspace() from public, anon;
revoke all on function private.can_access_class_storage_object(text, text) from public, anon;
grant execute on function private.is_institution_member(uuid) to authenticated;
grant execute on function private.is_institution_member_text(text) to authenticated;
grant execute on function private.is_enrolled_in_class(uuid, uuid) to authenticated;
grant execute on function private.can_use_student_workspace() to authenticated;
grant execute on function private.can_access_class_storage_object(text, text) to authenticated;

create or replace function private.is_valid_admin_storage_write_path(
  target_bucket text,
  target_name text
)
returns boolean
language plpgsql
stable
security definer
set search_path = ''
as $function$
declare
  institution_part text := split_part(target_name, '/', 1);
  scope_part text := split_part(target_name, '/', 2);
  institution_uuid uuid;
  class_uuid uuid;
begin
  if target_bucket not in ('timetable-files', 'keynote-attachments')
    or length(institution_part) <> 36
    or institution_part !~* '^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}'
    or scope_part = ''
    or split_part(target_name, '/', 3) = '' then
    return false;
  end if;

  institution_uuid := institution_part::uuid;
  if not private.is_institution_admin(institution_uuid) then
    return false;
  end if;

  if target_bucket = 'keynote-attachments' and scope_part = 'public' then
    return true;
  end if;

  if length(scope_part) <> 36
    or scope_part !~* '^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}' then
    return false;
  end if;

  class_uuid := scope_part::uuid;
  return exists (
    select 1 from public.classes c
    where c.id = class_uuid
      and c.institution_id = institution_uuid
  );
end;
$function$;

revoke all on function private.is_valid_admin_storage_write_path(text, text) from public, anon;
grant execute on function private.is_valid_admin_storage_write_path(text, text) to authenticated;

comment on function private.is_valid_admin_storage_write_path(text, text) is
  'Allows AAL2 institution Admin writes only under an existing class path, or the institution-wide public keynote path.';

drop policy if exists timetable_files_read_member on storage.objects;
drop policy if exists keynote_files_read_member on storage.objects;

create policy timetable_files_read_class_scope
on storage.objects for select to authenticated
using (
  bucket_id = 'timetable-files'
  and private.can_access_class_storage_object(bucket_id, name)
);

create policy keynote_files_read_class_scope
on storage.objects for select to authenticated
using (
  bucket_id = 'keynote-attachments'
  and private.can_access_class_storage_object(bucket_id, name)
);

-- Keep writes Admin-only. Validate the institution, exact class (or keynote public path), and filename.
drop policy if exists timetable_files_admin_insert on storage.objects;
create policy timetable_files_admin_insert
on storage.objects for insert to authenticated
with check (
  bucket_id = 'timetable-files'
  and private.is_valid_admin_storage_write_path(bucket_id, name)
);

drop policy if exists timetable_files_admin_update on storage.objects;
create policy timetable_files_admin_update
on storage.objects for update to authenticated
using (
  bucket_id = 'timetable-files'
  and private.is_valid_admin_storage_write_path(bucket_id, name)
)
with check (
  bucket_id = 'timetable-files'
  and private.is_valid_admin_storage_write_path(bucket_id, name)
);

drop policy if exists timetable_files_admin_delete on storage.objects;
create policy timetable_files_admin_delete
on storage.objects for delete to authenticated
using (
  bucket_id = 'timetable-files'
  and private.is_valid_admin_storage_write_path(bucket_id, name)
);

drop policy if exists keynote_files_admin_insert on storage.objects;
create policy keynote_files_admin_insert
on storage.objects for insert to authenticated
with check (
  bucket_id = 'keynote-attachments'
  and private.is_valid_admin_storage_write_path(bucket_id, name)
);

drop policy if exists keynote_files_admin_update on storage.objects;
create policy keynote_files_admin_update
on storage.objects for update to authenticated
using (
  bucket_id = 'keynote-attachments'
  and private.is_valid_admin_storage_write_path(bucket_id, name)
)
with check (
  bucket_id = 'keynote-attachments'
  and private.is_valid_admin_storage_write_path(bucket_id, name)
);

drop policy if exists keynote_files_admin_delete on storage.objects;
create policy keynote_files_admin_delete
on storage.objects for delete to authenticated
using (
  bucket_id = 'keynote-attachments'
  and private.is_valid_admin_storage_write_path(bucket_id, name)
);

comment on function private.can_access_class_storage_object(text, text) is
  'Authorizes private Storage reads only for a verified institution member enrolled in the exact class, an explicitly assigned Course Representative, or an AAL2 institution Admin. Institution-wide keynote objects use the public path segment.';

    or scope_part = ''
    or filename_part in ('', '.', '..') then
    return false;
  end if;

  institution_uuid := institution_part::uuid;

  if target_bucket = 'keynote-attachments' and scope_part = 'public' then
    return private.is_institution_member(institution_uuid);
  end if;

  if length(scope_part) <> 36
    or scope_part !~* '^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}' then
    return false;
  end if;

  class_uuid := scope_part::uuid;

  return exists (
    select 1
    from public.classes c
    where c.id = class_uuid
      and c.institution_id = institution_uuid
      and (
        private.is_institution_admin(institution_uuid)
        or private.is_assigned_course_rep(institution_uuid, class_uuid)
        or private.is_enrolled_in_class(institution_uuid, class_uuid)
      )
  );
end;
$function$;

comment on function private.can_access_class_storage_object(text, text) is
  'Restricts private Storage reads to institution members, exact class scope, and exactly three safe path segments.';

create or replace function private.is_valid_admin_storage_write_path(
  target_bucket text,
  target_name text
)
returns boolean
language plpgsql
stable
security definer
set search_path = ''
as $function$
declare
  institution_part text := split_part(target_name, '/', 1);
  scope_part text := split_part(target_name, '/', 2);
  filename_part text := split_part(target_name, '/', 3);
  institution_uuid uuid;
  class_uuid uuid;
begin
  if target_bucket not in ('timetable-files', 'keynote-attachments')
    or target_name is null
    or array_length(string_to_array(target_name, '/'), 1) <> 3
    or length(institution_part) <> 36
    or institution_part !~* '^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}'
    or scope_part = ''
    or filename_part in ('', '.', '..') then
    return false;
  end if;

  institution_uuid := institution_part::uuid;
  if not private.is_institution_admin(institution_uuid) then
    return false;
  end if;

  if target_bucket = 'keynote-attachments' and scope_part = 'public' then
    return true;
  end if;

  if length(scope_part) <> 36
    or scope_part !~* '^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}' then
    return false;
  end if;

  class_uuid := scope_part::uuid;
  return exists (
    select 1 from public.classes c
    where c.id = class_uuid
      and c.institution_id = institution_uuid
  );
end;
$function$;

revoke all on function private.is_valid_admin_storage_write_path(text, text) from public, anon;
grant execute on function private.is_valid_admin_storage_write_path(text, text) to authenticated;

comment on function private.is_valid_admin_storage_write_path(text, text) is
  'Allows AAL2 institution Admin writes only under an existing class path, or the institution-wide public keynote path.';

drop policy if exists timetable_files_read_member on storage.objects;
drop policy if exists keynote_files_read_member on storage.objects;

create policy timetable_files_read_class_scope
on storage.objects for select to authenticated
using (
  bucket_id = 'timetable-files'
  and private.can_access_class_storage_object(bucket_id, name)
);

create policy keynote_files_read_class_scope
on storage.objects for select to authenticated
using (
  bucket_id = 'keynote-attachments'
  and private.can_access_class_storage_object(bucket_id, name)
);

-- Keep writes Admin-only. Validate the institution, exact class (or keynote public path), and filename.
drop policy if exists timetable_files_admin_insert on storage.objects;
create policy timetable_files_admin_insert
on storage.objects for insert to authenticated
with check (
  bucket_id = 'timetable-files'
  and private.is_valid_admin_storage_write_path(bucket_id, name)
);

drop policy if exists timetable_files_admin_update on storage.objects;
create policy timetable_files_admin_update
on storage.objects for update to authenticated
using (
  bucket_id = 'timetable-files'
  and private.is_valid_admin_storage_write_path(bucket_id, name)
)
with check (
  bucket_id = 'timetable-files'
  and private.is_valid_admin_storage_write_path(bucket_id, name)
);

drop policy if exists timetable_files_admin_delete on storage.objects;
create policy timetable_files_admin_delete
on storage.objects for delete to authenticated
using (
  bucket_id = 'timetable-files'
  and private.is_valid_admin_storage_write_path(bucket_id, name)
);

drop policy if exists keynote_files_admin_insert on storage.objects;
create policy keynote_files_admin_insert
on storage.objects for insert to authenticated
with check (
  bucket_id = 'keynote-attachments'
  and private.is_valid_admin_storage_write_path(bucket_id, name)
);

drop policy if exists keynote_files_admin_update on storage.objects;
create policy keynote_files_admin_update
on storage.objects for update to authenticated
using (
  bucket_id = 'keynote-attachments'
  and private.is_valid_admin_storage_write_path(bucket_id, name)
)
with check (
  bucket_id = 'keynote-attachments'
  and private.is_valid_admin_storage_write_path(bucket_id, name)
);

drop policy if exists keynote_files_admin_delete on storage.objects;
create policy keynote_files_admin_delete
on storage.objects for delete to authenticated
using (
  bucket_id = 'keynote-attachments'
  and private.is_valid_admin_storage_write_path(bucket_id, name)
);

comment on function private.can_access_class_storage_object(text, text) is
  'Authorizes private Storage reads only for a verified institution member enrolled in the exact class, an explicitly assigned Course Representative, or an AAL2 institution Admin. Institution-wide keynote objects use the public path segment.';

    or scope_part = ''
    or split_part(target_name, '/', 3) in ('', '.', '..')
    or split_part(target_name, '/', 4) <> '' then
    return false;
  end if;

  institution_uuid := institution_part::uuid;

  if target_bucket = 'keynote-attachments' and scope_part = 'public' then
    return private.is_institution_member(institution_uuid);
  end if;

  if scope_part !~* '^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$' then
    return false;
  end if;

  class_uuid := scope_part::uuid;

  return exists (
    select 1
    from public.classes c
    where c.id = class_uuid
      and c.institution_id = institution_uuid
      and (
        private.is_institution_admin(institution_uuid)
        or private.is_assigned_course_rep(institution_uuid, class_uuid)
        or private.is_enrolled_in_class(institution_uuid, class_uuid)
      )
  );
end;
$function$;

revoke all on function private.is_institution_member(uuid) from public, anon;
revoke all on function private.is_institution_member_text(text) from public, anon;
revoke all on function private.is_enrolled_in_class(uuid, uuid) from public, anon;
revoke all on function private.can_use_student_workspace() from public, anon;
revoke all on function private.can_access_class_storage_object(text, text) from public, anon;
grant execute on function private.is_institution_member(uuid) to authenticated;
grant execute on function private.is_institution_member_text(text) to authenticated;
grant execute on function private.is_enrolled_in_class(uuid, uuid) to authenticated;
grant execute on function private.can_use_student_workspace() to authenticated;
grant execute on function private.can_access_class_storage_object(text, text) to authenticated;

create or replace function private.is_valid_admin_storage_write_path(
  target_bucket text,
  target_name text
)
returns boolean
language plpgsql
stable
security definer
set search_path = ''
as $function$
declare
  institution_part text := split_part(target_name, '/', 1);
  scope_part text := split_part(target_name, '/', 2);
  institution_uuid uuid;
  class_uuid uuid;
begin
  if target_bucket not in ('timetable-files', 'keynote-attachments')
    or length(institution_part) <> 36
    or institution_part !~* '^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}'
    or scope_part = ''
    or split_part(target_name, '/', 3) = '' then
    return false;
  end if;

  institution_uuid := institution_part::uuid;
  if not private.is_institution_admin(institution_uuid) then
    return false;
  end if;

  if target_bucket = 'keynote-attachments' and scope_part = 'public' then
    return true;
  end if;

  if length(scope_part) <> 36
    or scope_part !~* '^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}' then
    return false;
  end if;

  class_uuid := scope_part::uuid;
  return exists (
    select 1 from public.classes c
    where c.id = class_uuid
      and c.institution_id = institution_uuid
  );
end;
$function$;

revoke all on function private.is_valid_admin_storage_write_path(text, text) from public, anon;
grant execute on function private.is_valid_admin_storage_write_path(text, text) to authenticated;

comment on function private.is_valid_admin_storage_write_path(text, text) is
  'Allows AAL2 institution Admin writes only under an existing class path, or the institution-wide public keynote path.';

drop policy if exists timetable_files_read_member on storage.objects;
drop policy if exists keynote_files_read_member on storage.objects;

create policy timetable_files_read_class_scope
on storage.objects for select to authenticated
using (
  bucket_id = 'timetable-files'
  and private.can_access_class_storage_object(bucket_id, name)
);

create policy keynote_files_read_class_scope
on storage.objects for select to authenticated
using (
  bucket_id = 'keynote-attachments'
  and private.can_access_class_storage_object(bucket_id, name)
);

-- Keep writes Admin-only. Validate the institution, exact class (or keynote public path), and filename.
drop policy if exists timetable_files_admin_insert on storage.objects;
create policy timetable_files_admin_insert
on storage.objects for insert to authenticated
with check (
  bucket_id = 'timetable-files'
  and private.is_valid_admin_storage_write_path(bucket_id, name)
);

drop policy if exists timetable_files_admin_update on storage.objects;
create policy timetable_files_admin_update
on storage.objects for update to authenticated
using (
  bucket_id = 'timetable-files'
  and private.is_valid_admin_storage_write_path(bucket_id, name)
)
with check (
  bucket_id = 'timetable-files'
  and private.is_valid_admin_storage_write_path(bucket_id, name)
);

drop policy if exists timetable_files_admin_delete on storage.objects;
create policy timetable_files_admin_delete
on storage.objects for delete to authenticated
using (
  bucket_id = 'timetable-files'
  and private.is_valid_admin_storage_write_path(bucket_id, name)
);

drop policy if exists keynote_files_admin_insert on storage.objects;
create policy keynote_files_admin_insert
on storage.objects for insert to authenticated
with check (
  bucket_id = 'keynote-attachments'
  and private.is_valid_admin_storage_write_path(bucket_id, name)
);

drop policy if exists keynote_files_admin_update on storage.objects;
create policy keynote_files_admin_update
on storage.objects for update to authenticated
using (
  bucket_id = 'keynote-attachments'
  and private.is_valid_admin_storage_write_path(bucket_id, name)
)
with check (
  bucket_id = 'keynote-attachments'
  and private.is_valid_admin_storage_write_path(bucket_id, name)
);

drop policy if exists keynote_files_admin_delete on storage.objects;
create policy keynote_files_admin_delete
on storage.objects for delete to authenticated
using (
  bucket_id = 'keynote-attachments'
  and private.is_valid_admin_storage_write_path(bucket_id, name)
);

comment on function private.can_access_class_storage_object(text, text) is
  'Authorizes private Storage reads only for a verified institution member enrolled in the exact class, an explicitly assigned Course Representative, or an AAL2 institution Admin. Institution-wide keynote objects use the public path segment.';

    or scope_part = ''
    or split_part(target_name, '/', 3) in ('', '.', '..')
    or split_part(target_name, '/', 4) <> '' then
    return false;
  end if;

  institution_uuid := institution_part::uuid;
  if not private.is_institution_admin(institution_uuid) then
    return false;
  end if;

  if target_bucket = 'keynote-attachments' and scope_part = 'public' then
    return true;
  end if;

  if length(scope_part) <> 36
    or scope_part !~* '^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}' then
    return false;
  end if;

  class_uuid := scope_part::uuid;
  return exists (
    select 1 from public.classes c
    where c.id = class_uuid
      and c.institution_id = institution_uuid
  );
end;
$function$;

revoke all on function private.is_valid_admin_storage_write_path(text, text) from public, anon;
grant execute on function private.is_valid_admin_storage_write_path(text, text) to authenticated;

comment on function private.is_valid_admin_storage_write_path(text, text) is
  'Allows AAL2 institution Admin writes only under an existing class path, or the institution-wide public keynote path.';

drop policy if exists timetable_files_read_member on storage.objects;
drop policy if exists keynote_files_read_member on storage.objects;

create policy timetable_files_read_class_scope
on storage.objects for select to authenticated
using (
  bucket_id = 'timetable-files'
  and private.can_access_class_storage_object(bucket_id, name)
);

create policy keynote_files_read_class_scope
on storage.objects for select to authenticated
using (
  bucket_id = 'keynote-attachments'
  and private.can_access_class_storage_object(bucket_id, name)
);

-- Keep writes Admin-only. Validate the institution, exact class (or keynote public path), and filename.
drop policy if exists timetable_files_admin_insert on storage.objects;
create policy timetable_files_admin_insert
on storage.objects for insert to authenticated
with check (
  bucket_id = 'timetable-files'
  and private.is_valid_admin_storage_write_path(bucket_id, name)
);

drop policy if exists timetable_files_admin_update on storage.objects;
create policy timetable_files_admin_update
on storage.objects for update to authenticated
using (
  bucket_id = 'timetable-files'
  and private.is_valid_admin_storage_write_path(bucket_id, name)
)
with check (
  bucket_id = 'timetable-files'
  and private.is_valid_admin_storage_write_path(bucket_id, name)
);

drop policy if exists timetable_files_admin_delete on storage.objects;
create policy timetable_files_admin_delete
on storage.objects for delete to authenticated
using (
  bucket_id = 'timetable-files'
  and private.is_valid_admin_storage_write_path(bucket_id, name)
);

drop policy if exists keynote_files_admin_insert on storage.objects;
create policy keynote_files_admin_insert
on storage.objects for insert to authenticated
with check (
  bucket_id = 'keynote-attachments'
  and private.is_valid_admin_storage_write_path(bucket_id, name)
);

drop policy if exists keynote_files_admin_update on storage.objects;
create policy keynote_files_admin_update
on storage.objects for update to authenticated
using (
  bucket_id = 'keynote-attachments'
  and private.is_valid_admin_storage_write_path(bucket_id, name)
)
with check (
  bucket_id = 'keynote-attachments'
  and private.is_valid_admin_storage_write_path(bucket_id, name)
);

drop policy if exists keynote_files_admin_delete on storage.objects;
create policy keynote_files_admin_delete
on storage.objects for delete to authenticated
using (
  bucket_id = 'keynote-attachments'
  and private.is_valid_admin_storage_write_path(bucket_id, name)
);

comment on function private.can_access_class_storage_object(text, text) is
  'Authorizes private Storage reads only for a verified institution member enrolled in the exact class, an explicitly assigned Course Representative, or an AAL2 institution Admin. Institution-wide keynote objects use the public path segment.';

    or scope_part = ''
    or split_part(target_name, '/', 3) in ('', '.', '..')
    or split_part(target_name, '/', 4) <> '' then
    return false;
  end if;

  institution_uuid := institution_part::uuid;

  if target_bucket = 'keynote-attachments' and scope_part = 'public' then
    return private.is_institution_member(institution_uuid);
  end if;

  if scope_part !~* '^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$' then
    return false;
  end if;

  class_uuid := scope_part::uuid;

  return exists (
    select 1
    from public.classes c
    where c.id = class_uuid
      and c.institution_id = institution_uuid
      and (
        private.is_institution_admin(institution_uuid)
        or private.is_assigned_course_rep(institution_uuid, class_uuid)
        or private.is_enrolled_in_class(institution_uuid, class_uuid)
      )
  );
end;
$function$;

revoke all on function private.is_institution_member(uuid) from public, anon;
revoke all on function private.is_institution_member_text(text) from public, anon;
revoke all on function private.is_enrolled_in_class(uuid, uuid) from public, anon;
revoke all on function private.can_use_student_workspace() from public, anon;
revoke all on function private.can_access_class_storage_object(text, text) from public, anon;
grant execute on function private.is_institution_member(uuid) to authenticated;
grant execute on function private.is_institution_member_text(text) to authenticated;
grant execute on function private.is_enrolled_in_class(uuid, uuid) to authenticated;
grant execute on function private.can_use_student_workspace() to authenticated;
grant execute on function private.can_access_class_storage_object(text, text) to authenticated;

create or replace function private.is_valid_admin_storage_write_path(
  target_bucket text,
  target_name text
)
returns boolean
language plpgsql
stable
security definer
set search_path = ''
as $function$
declare
  institution_part text := split_part(target_name, '/', 1);
  scope_part text := split_part(target_name, '/', 2);
  institution_uuid uuid;
  class_uuid uuid;
begin
  if target_bucket not in ('timetable-files', 'keynote-attachments')
    or length(institution_part) <> 36
    or institution_part !~* '^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}'
    or scope_part = ''
    or split_part(target_name, '/', 3) = '' then
    return false;
  end if;

  institution_uuid := institution_part::uuid;
  if not private.is_institution_admin(institution_uuid) then
    return false;
  end if;

  if target_bucket = 'keynote-attachments' and scope_part = 'public' then
    return true;
  end if;

  if length(scope_part) <> 36
    or scope_part !~* '^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}' then
    return false;
  end if;

  class_uuid := scope_part::uuid;
  return exists (
    select 1 from public.classes c
    where c.id = class_uuid
      and c.institution_id = institution_uuid
  );
end;
$function$;

revoke all on function private.is_valid_admin_storage_write_path(text, text) from public, anon;
grant execute on function private.is_valid_admin_storage_write_path(text, text) to authenticated;

comment on function private.is_valid_admin_storage_write_path(text, text) is
  'Allows AAL2 institution Admin writes only under an existing class path, or the institution-wide public keynote path.';

drop policy if exists timetable_files_read_member on storage.objects;
drop policy if exists keynote_files_read_member on storage.objects;

create policy timetable_files_read_class_scope
on storage.objects for select to authenticated
using (
  bucket_id = 'timetable-files'
  and private.can_access_class_storage_object(bucket_id, name)
);

create policy keynote_files_read_class_scope
on storage.objects for select to authenticated
using (
  bucket_id = 'keynote-attachments'
  and private.can_access_class_storage_object(bucket_id, name)
);

-- Keep writes Admin-only. Validate the institution, exact class (or keynote public path), and filename.
drop policy if exists timetable_files_admin_insert on storage.objects;
create policy timetable_files_admin_insert
on storage.objects for insert to authenticated
with check (
  bucket_id = 'timetable-files'
  and private.is_valid_admin_storage_write_path(bucket_id, name)
);

drop policy if exists timetable_files_admin_update on storage.objects;
create policy timetable_files_admin_update
on storage.objects for update to authenticated
using (
  bucket_id = 'timetable-files'
  and private.is_valid_admin_storage_write_path(bucket_id, name)
)
with check (
  bucket_id = 'timetable-files'
  and private.is_valid_admin_storage_write_path(bucket_id, name)
);

drop policy if exists timetable_files_admin_delete on storage.objects;
create policy timetable_files_admin_delete
on storage.objects for delete to authenticated
using (
  bucket_id = 'timetable-files'
  and private.is_valid_admin_storage_write_path(bucket_id, name)
);

drop policy if exists keynote_files_admin_insert on storage.objects;
create policy keynote_files_admin_insert
on storage.objects for insert to authenticated
with check (
  bucket_id = 'keynote-attachments'
  and private.is_valid_admin_storage_write_path(bucket_id, name)
);

drop policy if exists keynote_files_admin_update on storage.objects;
create policy keynote_files_admin_update
on storage.objects for update to authenticated
using (
  bucket_id = 'keynote-attachments'
  and private.is_valid_admin_storage_write_path(bucket_id, name)
)
with check (
  bucket_id = 'keynote-attachments'
  and private.is_valid_admin_storage_write_path(bucket_id, name)
);

drop policy if exists keynote_files_admin_delete on storage.objects;
create policy keynote_files_admin_delete
on storage.objects for delete to authenticated
using (
  bucket_id = 'keynote-attachments'
  and private.is_valid_admin_storage_write_path(bucket_id, name)
);

comment on function private.can_access_class_storage_object(text, text) is
  'Authorizes private Storage reads only for a verified institution member enrolled in the exact class, an explicitly assigned Course Representative, or an AAL2 institution Admin. Institution-wide keynote objects use the public path segment.';
