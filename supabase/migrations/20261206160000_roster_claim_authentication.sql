-- Roster-first matric authentication foundation.
-- This migration is for isolated CI/local testing only. Never apply to production
-- without the exact migration approval described in docs/MIGRATION_READINESS.md.

create table public.student_roster (
  id uuid primary key default gen_random_uuid(),
  institution_id uuid not null references public.institutions(id) on delete restrict,
  department_id uuid not null,
  matric_number text not null,
  matric_number_normalized text not null,
  display_name text,
  status text not null default 'pending_claim'
    check (status in ('pending_claim', 'claimed', 'suspended', 'revoked')),
  auth_user_id uuid unique references auth.users(id) on delete restrict,
  auth_login_email text unique,
  import_batch_id uuid,
  imported_by uuid not null references auth.users(id) on delete restrict,
  imported_at timestamptz not null default now(),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint student_roster_institution_department_fk
    foreign key (department_id, institution_id)
    references public.departments(id, institution_id) on delete restrict,
  constraint student_roster_matric_nonempty
    check (length(trim(matric_number)) > 0 and length(trim(matric_number_normalized)) > 0),
  constraint student_roster_claimed_has_user
    check (status not in ('claimed', 'suspended') or (auth_user_id is not null and auth_login_email is not null)),
  unique (institution_id, matric_number_normalized)
);

create index student_roster_institution_status_idx
  on public.student_roster(institution_id, status);
create index student_roster_auth_user_idx
  on public.student_roster(auth_user_id) where auth_user_id is not null;

create table public.student_claim_codes (
  id uuid primary key default gen_random_uuid(),
  roster_id uuid not null references public.student_roster(id) on delete restrict,
  code_hash text not null unique check (code_hash ~ '^[0-9a-f]{64}$'),
  issued_by uuid not null references auth.users(id) on delete restrict,
  expires_at timestamptz not null,
  consumed_at timestamptz,
  revoked_at timestamptz,
  reservation_id uuid unique,
  reservation_expires_at timestamptz,
  created_at timestamptz not null default now(),
  constraint student_claim_reservation_pair
    check ((reservation_id is null) = (reservation_expires_at is null)),
  constraint student_claim_terminal_state
    check (not (consumed_at is not null and revoked_at is not null))
);

create unique index student_claim_one_open_per_roster
  on public.student_claim_codes(roster_id)
  where consumed_at is null and revoked_at is null;

create table public.auth_rate_limits (
  bucket_type text not null check (bucket_type in ('ip', 'matric')),
  bucket_hash text not null check (bucket_hash ~ '^[0-9a-f]{64}$'),
  attempt_count integer not null default 0 check (attempt_count >= 0),
  window_started_at timestamptz not null default now(),
  blocked_until timestamptz,
  updated_at timestamptz not null default now(),
  primary key (bucket_type, bucket_hash)
);

alter table public.student_roster enable row level security;
alter table public.student_roster force row level security;
alter table public.student_claim_codes enable row level security;
alter table public.student_claim_codes force row level security;
alter table public.auth_rate_limits enable row level security;
alter table public.auth_rate_limits force row level security;

revoke all on public.student_roster from anon, authenticated;
grant select on public.student_roster to authenticated;
grant insert (
  institution_id, department_id, matric_number, matric_number_normalized,
  display_name, import_batch_id, imported_by
) on public.student_roster to authenticated;
grant update (status) on public.student_roster to authenticated;

revoke all on public.student_claim_codes from anon, authenticated;
revoke all on public.auth_rate_limits from anon, authenticated;
grant all on public.student_claim_codes to service_role;
grant all on public.auth_rate_limits to service_role;

create policy student_roster_admin_read
on public.student_roster for select to authenticated
using (
  (private.is_institution_admin(institution_id) or private.is_super_admin())
  and (select auth.jwt() ->> 'aal') = 'aal2'
);

create policy student_roster_admin_insert
on public.student_roster for insert to authenticated
with check (
  (private.is_institution_admin(institution_id) or private.is_super_admin())
  and (select auth.jwt() ->> 'aal') = 'aal2'
  and imported_by = (select auth.uid())
  and status = 'pending_claim'
  and auth_user_id is null
);

create policy student_roster_admin_status_update
on public.student_roster for update to authenticated
using (
  (private.is_institution_admin(institution_id) or private.is_super_admin())
  and (select auth.jwt() ->> 'aal') = 'aal2'
)
with check (
  (private.is_institution_admin(institution_id) or private.is_super_admin())
  and (select auth.jwt() ->> 'aal') = 'aal2'
  and (status in ('pending_claim', 'suspended', 'revoked', 'claimed'))
);

create or replace function private.guard_student_roster_update()
returns trigger
language plpgsql
security invoker
set search_path = ''
as $function$
begin
  if new.id <> old.id
    or new.institution_id <> old.institution_id
    or new.department_id <> old.department_id
    or new.matric_number <> old.matric_number
    or new.matric_number_normalized <> old.matric_number_normalized
    or new.display_name is distinct from old.display_name
    or new.import_batch_id is distinct from old.import_batch_id
    or new.imported_by <> old.imported_by
    or new.imported_at <> old.imported_at then
    raise exception 'Roster identity and linked account are immutable'
      using errcode = '42501';
  end if;

  if (new.auth_user_id is distinct from old.auth_user_id
      or new.auth_login_email is distinct from old.auth_login_email)
    and current_user not in ('postgres', 'service_role') then
    raise exception 'Only the trusted claim workflow may link an Auth user'
      using errcode = '42501';
  end if;

  if old.status = 'revoked' or new.status = 'pending_claim' then
    raise exception 'Roster status transition is not permitted'
      using errcode = '42501';
  end if;

  if new.status = 'claimed' and new.auth_user_id is null then
    raise exception 'A claimed roster entry must have a linked Auth user'
      using errcode = '23514';
  end if;

  new.updated_at := now();
  return new;
end;
$function$;

revoke all on function private.guard_student_roster_update() from public, anon, authenticated;
create trigger guard_student_roster_update
before update on public.student_roster
for each row execute function private.guard_student_roster_update();

create or replace function private.sync_roster_membership_status()
returns trigger
language plpgsql
security definer
set search_path = ''
as $function$
begin
  if new.auth_user_id is not null and new.status is distinct from old.status then
    update public.institution_memberships
       set status = case new.status
         when 'claimed' then 'active'
         when 'suspended' then 'suspended'
         when 'revoked' then 'left'
         else status
       end
     where institution_id = new.institution_id
       and user_id = new.auth_user_id
       and role = 'student';
  end if;
  return new;
end;
$function$;

revoke all on function private.sync_roster_membership_status() from public, anon, authenticated;
create trigger sync_roster_membership_status
after update of status on public.student_roster
for each row execute function private.sync_roster_membership_status();

create or replace function private.audit_student_roster_change()
returns trigger
language plpgsql
security definer
set search_path = ''
as $function$
declare
  actor uuid := (select auth.uid());
  event_action text;
begin
  if actor is null then
    return new;
  end if;

  if tg_op = 'INSERT' then
    event_action := 'student_roster.imported';
  elsif new.status = 'suspended' and old.status is distinct from new.status then
    event_action := 'student_roster.suspended';
  elsif new.status = 'claimed' and old.status = 'suspended' then
    event_action := 'student_roster.reactivated';
  elsif new.status = 'revoked' and old.status is distinct from new.status then
    event_action := 'student_roster.revoked';
  else
    return new;
  end if;

  insert into public.audit_logs (
    institution_id, actor_id, action, entity_type, entity_id, details
  ) values (
    new.institution_id, actor, event_action, 'student_roster', new.id::text,
    jsonb_build_object('status', new.status)
  );
  return new;
end;
$function$;

revoke all on function private.audit_student_roster_change() from public, anon, authenticated;
create trigger audit_student_roster_change
after insert or update of status on public.student_roster
for each row execute function private.audit_student_roster_change();

create or replace function public.issue_student_claim(
  p_roster_id uuid,
  p_code_hash text,
  p_expires_at timestamptz
)
returns uuid
language plpgsql
security definer
set search_path = ''
as $function$
declare
  actor uuid := (select auth.uid());
  target_institution uuid;
  claim_id uuid;
begin
  if actor is null or (select auth.jwt() ->> 'aal') <> 'aal2' then
    raise exception 'Verified administrator MFA is required'
      using errcode = '42501';
  end if;

  select institution_id into target_institution
    from public.student_roster
   where id = p_roster_id
     and status = 'pending_claim'
     and auth_user_id is null
   for update;

  if target_institution is null
    or not (private.is_institution_admin(target_institution) or private.is_super_admin()) then
    raise exception 'Roster entry is unavailable'
      using errcode = '42501';
  end if;

  if p_code_hash is null or p_code_hash !~ '^[0-9a-f]{64}$'
    or p_expires_at <= now()
    or p_expires_at > now() + interval '24 hours' then
    raise exception 'Invalid claim code parameters'
      using errcode = '22023';
  end if;

  update public.student_claim_codes
     set revoked_at = now(), reservation_id = null, reservation_expires_at = null
   where roster_id = p_roster_id
     and consumed_at is null
     and revoked_at is null
     and expires_at <= now();

  if exists (
    select 1 from public.student_claim_codes
     where roster_id = p_roster_id
       and consumed_at is null
       and revoked_at is null
       and expires_at > now()
  ) then
    raise exception 'An active claim already exists'
      using errcode = '23505';
  end if;

  insert into public.student_claim_codes(roster_id, code_hash, issued_by, expires_at)
  values (p_roster_id, p_code_hash, actor, p_expires_at)
  returning id into claim_id;

  insert into public.audit_logs (
    institution_id, actor_id, action, entity_type, entity_id, details
  ) values (
    target_institution, actor, 'student_claim.issued', 'student_roster',
    p_roster_id::text, jsonb_build_object('claim_id', claim_id, 'expires_at', p_expires_at)
  );

  return claim_id;
end;
$function$;

revoke all on function public.issue_student_claim(uuid, text, timestamptz) from public, anon;
grant execute on function public.issue_student_claim(uuid, text, timestamptz) to authenticated;


create or replace function public.revoke_student_claim(p_roster_id uuid)
returns boolean
language plpgsql
security definer
set search_path = ''
as $function$
declare
  actor uuid := (select auth.uid());
  target_institution uuid;
  claim_id uuid;
  affected integer;
begin
  if actor is null or (select auth.jwt() ->> 'aal') <> 'aal2' then
    raise exception 'Verified administrator MFA is required'
      using errcode = '42501';
  end if;

  select r.institution_id, c.id into target_institution, claim_id
    from public.student_claim_codes c
    join public.student_roster r on r.id = c.roster_id
   where c.roster_id = p_roster_id
     and c.consumed_at is null
     and c.revoked_at is null
   for update of c;

  if target_institution is null
    or not (private.is_institution_admin(target_institution) or private.is_super_admin()) then
    raise exception 'Claim code is unavailable'
      using errcode = '42501';
  end if;

  update public.student_claim_codes
     set revoked_at = now(), reservation_id = null, reservation_expires_at = null
   where id = claim_id and consumed_at is null and revoked_at is null;
  get diagnostics affected = row_count;

  if affected = 1 then
    insert into public.audit_logs (
      institution_id, actor_id, action, entity_type, entity_id, details
    ) values (
      target_institution, actor, 'student_claim.revoked',
      'student_claim_code', claim_id::text, '{}'::jsonb
    );
  end if;

  return affected = 1;
end;
$function$;

revoke all on function public.revoke_student_claim(uuid) from public, anon;
grant execute on function public.revoke_student_claim(uuid) to authenticated;


create or replace function public.get_student_roster_claim_status(p_roster_ids uuid[])
returns table (roster_id uuid, claim_status text, expires_at timestamptz)
language plpgsql
stable
security definer
set search_path = ''
as $function$
begin
  if (select auth.uid()) is null or (select auth.jwt() ->> 'aal') <> 'aal2' then
    raise exception 'Verified administrator MFA is required'
      using errcode = '42501';
  end if;

  if p_roster_ids is null or cardinality(p_roster_ids) > 500 then
    raise exception 'Invalid roster selection'
      using errcode = '22023';
  end if;

  return query
  select
    r.id,
    case
      when c.id is null then 'none'
      when c.consumed_at is not null then 'consumed'
      when c.revoked_at is not null then 'revoked'
      when c.expires_at <= now() then 'expired'
      else 'active'
    end,
    c.expires_at
  from public.student_roster r
  left join lateral (
    select sc.id, sc.consumed_at, sc.revoked_at, sc.expires_at
      from public.student_claim_codes sc
     where sc.roster_id = r.id
     order by sc.created_at desc
     limit 1
  ) c on true
  where r.id = any(p_roster_ids)
    and (private.is_institution_admin(r.institution_id) or private.is_super_admin());
end;
$function$;

revoke all on function public.get_student_roster_claim_status(uuid[]) from public, anon;
grant execute on function public.get_student_roster_claim_status(uuid[]) to authenticated;

create or replace function public.reserve_student_claim(
  p_institution_id uuid,
  p_matric_number_normalized text,
  p_code_hash text,
  p_reservation_id uuid
)
returns table (
  roster_id uuid,
  institution_id uuid,
  department_id uuid,
  matric_number text,
  display_name text
)
language plpgsql
security definer
set search_path = ''
as $function$
begin
  return query
  update public.student_claim_codes c
     set reservation_id = p_reservation_id,
         reservation_expires_at = now() + interval '5 minutes'
    from public.student_roster r
   where c.roster_id = r.id
     and r.institution_id = p_institution_id
     and r.matric_number_normalized = p_matric_number_normalized
     and r.status = 'pending_claim'
     and r.auth_user_id is null
     and c.code_hash = p_code_hash
     and c.consumed_at is null
     and c.revoked_at is null
     and c.expires_at > now()
     and (c.reservation_id is null or c.reservation_expires_at <= now())
  returning r.id, r.institution_id, r.department_id, r.matric_number, r.display_name;
end;
$function$;

revoke all on function public.reserve_student_claim(uuid, text, text, uuid) from public, anon, authenticated;
grant execute on function public.reserve_student_claim(uuid, text, text, uuid) to service_role;

create or replace function public.release_student_claim(p_reservation_id uuid)
returns boolean
language plpgsql
security definer
set search_path = ''
as $function$
declare
  affected integer;
begin
  update public.student_claim_codes
     set reservation_id = null, reservation_expires_at = null
   where reservation_id = p_reservation_id
     and consumed_at is null
     and revoked_at is null;
  get diagnostics affected = row_count;
  return affected = 1;
end;
$function$;

revoke all on function public.release_student_claim(uuid) from public, anon, authenticated;
grant execute on function public.release_student_claim(uuid) to service_role;

create or replace function public.complete_student_claim(
  p_reservation_id uuid,
  p_auth_user_id uuid,
  p_auth_login_email text
)
returns uuid
language plpgsql
security definer
set search_path = ''
as $function$
declare
  target public.student_roster%rowtype;
  claim_row public.student_claim_codes%rowtype;
begin
  select * into claim_row
    from public.student_claim_codes
   where reservation_id = p_reservation_id
     and consumed_at is null
     and revoked_at is null
     and expires_at > now()
     and reservation_expires_at > now()
   for update;

  if claim_row.id is null then
    raise exception 'Claim reservation is invalid or expired'
      using errcode = '42501';
  end if;

  select * into target
    from public.student_roster
   where id = claim_row.roster_id
     and status = 'pending_claim'
     and auth_user_id is null
   for update;

  if target.id is null
    or not exists (select 1 from auth.users where id = p_auth_user_id)
    or p_auth_login_email !~ '^student-[[:alnum:]-]+@students[.]classclock[.]invalid$' then
    raise exception 'Roster entry or Auth user is unavailable'
      using errcode = '42501';
  end if;

  update public.student_roster
     set status = 'claimed', auth_user_id = p_auth_user_id, auth_login_email = p_auth_login_email
   where id = target.id;

  insert into public.profiles(id, full_name)
  values (p_auth_user_id, coalesce(target.display_name, ''))
  on conflict (id) do update set full_name = excluded.full_name;

  insert into public.institution_memberships (
    institution_id, user_id, department_id, role, matric_number, status
  ) values (
    target.institution_id, p_auth_user_id, target.department_id,
    'student', target.matric_number, 'active'
  );

  update public.student_claim_codes
     set consumed_at = now(), reservation_id = null, reservation_expires_at = null
   where id = claim_row.id;

  insert into public.audit_logs (
    institution_id, actor_id, action, entity_type, entity_id, details
  ) values (
    target.institution_id, p_auth_user_id, 'student_claim.completed',
    'student_roster', target.id::text, jsonb_build_object('claim_id', claim_row.id)
  );

  return target.id;
end;
$function$;

revoke all on function public.complete_student_claim(uuid, uuid, text) from public, anon, authenticated;
grant execute on function public.complete_student_claim(uuid, uuid, text) to service_role;

create or replace function public.resolve_student_login(
  p_institution_id uuid,
  p_matric_number_normalized text
)
returns table (roster_id uuid, auth_user_id uuid, auth_login_email text)
language sql
stable
security definer
set search_path = ''
as $function$
  select r.id, r.auth_user_id, r.auth_login_email
    from public.student_roster r
    join public.institution_memberships m
      on m.institution_id = r.institution_id
     and m.user_id = r.auth_user_id
     and m.role = 'student'
     and m.status = 'active'
   where r.institution_id = p_institution_id
     and r.matric_number_normalized = p_matric_number_normalized
     and r.status = 'claimed'
     and r.auth_user_id is not null;
$function$;

revoke all on function public.resolve_student_login(uuid, text) from public, anon, authenticated;
grant execute on function public.resolve_student_login(uuid, text) to service_role;

create or replace function public.consume_auth_rate_limit(
  p_bucket_type text,
  p_bucket_hash text,
  p_limit integer,
  p_window_seconds integer,
  p_base_backoff_seconds integer default 30
)
returns table (allowed boolean, retry_after_seconds integer)
language plpgsql
security definer
set search_path = ''
as $function$
declare
  current_row public.auth_rate_limits%rowtype;
  next_count integer;
  backoff_seconds integer;
begin
  if p_bucket_type not in ('ip', 'matric')
    or p_bucket_hash !~ '^[0-9a-f]{64}$'
    or p_limit < 1 or p_window_seconds < 1 or p_base_backoff_seconds < 1 then
    raise exception 'Invalid rate limit parameters' using errcode = '22023';
  end if;

  insert into public.auth_rate_limits(bucket_type, bucket_hash, attempt_count, window_started_at)
  values (p_bucket_type, p_bucket_hash, 0, now())
  on conflict (bucket_type, bucket_hash) do nothing;

  select * into current_row
    from public.auth_rate_limits
   where bucket_type = p_bucket_type and bucket_hash = p_bucket_hash
   for update;

  if current_row.blocked_until is not null and current_row.blocked_until > now() then
    return query select false, greatest(1, ceil(extract(epoch from current_row.blocked_until - now()))::integer);
    return;
  end if;

  if current_row.window_started_at <= now() - make_interval(secs => p_window_seconds) then
    next_count := 1;
    update public.auth_rate_limits
       set attempt_count = 1, window_started_at = now(), blocked_until = null, updated_at = now()
     where bucket_type = p_bucket_type and bucket_hash = p_bucket_hash;
    return query select true, 0;
    return;
  end if;

  next_count := current_row.attempt_count + 1;
  if next_count > p_limit then
    backoff_seconds := p_base_backoff_seconds * (2 ^ least(next_count - p_limit - 1, 10));
    update public.auth_rate_limits
       set attempt_count = next_count,
           blocked_until = now() + make_interval(secs => backoff_seconds),
           updated_at = now()
     where bucket_type = p_bucket_type and bucket_hash = p_bucket_hash;
    return query select false, backoff_seconds;
    return;
  end if;

  update public.auth_rate_limits
     set attempt_count = next_count, updated_at = now()
   where bucket_type = p_bucket_type and bucket_hash = p_bucket_hash;

  return query select true, 0;
end;
$function$;

revoke all on function public.consume_auth_rate_limit(text, text, integer, integer, integer) from public, anon, authenticated;
grant execute on function public.consume_auth_rate_limit(text, text, integer, integer, integer) to service_role;

comment on table public.student_roster is
  'Institution-scoped source-of-truth roster. A row must exist before a Student Auth account can be claimed.';
comment on table public.student_claim_codes is
  'One-time high-entropy claim code digests. Plaintext codes are never stored or logged.';
comment on table public.auth_rate_limits is
  'Hashed IP and matric rate-limit buckets used only by trusted authentication Edge Functions.';
 then
    raise exception 'Roster entry or Auth user is unavailable'
      using errcode = '42501';
  end if;

  update public.student_roster
     set status = 'claimed', auth_user_id = p_auth_user_id
   where id = target.id;

  insert into public.profiles(id, full_name)
  values (p_auth_user_id, coalesce(target.display_name, ''))
  on conflict (id) do update set full_name = excluded.full_name;

  insert into public.institution_memberships (
    institution_id, user_id, department_id, role, matric_number, status
  ) values (
    target.institution_id, p_auth_user_id, target.department_id,
    'student', target.matric_number, 'active'
  );

  update public.student_claim_codes
     set consumed_at = now(), reservation_id = null, reservation_expires_at = null
   where id = claim_row.id;

  insert into public.audit_logs (
    institution_id, actor_id, action, entity_type, entity_id, details
  ) values (
    target.institution_id, p_auth_user_id, 'student_claim.completed',
    'student_roster', target.id::text, jsonb_build_object('claim_id', claim_row.id)
  );

  return target.id;
end;
$function$;

revoke all on function public.complete_student_claim(uuid, uuid) from public, anon, authenticated;
grant execute on function public.complete_student_claim(uuid, uuid) to service_role;

create or replace function public.resolve_student_login(
  p_institution_id uuid,
  p_matric_number_normalized text
)
returns table (roster_id uuid, auth_user_id uuid)
language sql
stable
security definer
set search_path = ''
as $function$
  select r.id, r.auth_user_id
    from public.student_roster r
    join public.institution_memberships m
      on m.institution_id = r.institution_id
     and m.user_id = r.auth_user_id
     and m.role = 'student'
     and m.status = 'active'
   where r.institution_id = p_institution_id
     and r.matric_number_normalized = p_matric_number_normalized
     and r.status = 'claimed'
     and r.auth_user_id is not null;
$function$;

revoke all on function public.resolve_student_login(uuid, text) from public, anon, authenticated;
grant execute on function public.resolve_student_login(uuid, text) to service_role;

create or replace function public.consume_auth_rate_limit(
  p_bucket_type text,
  p_bucket_hash text,
  p_limit integer,
  p_window_seconds integer,
  p_base_backoff_seconds integer default 30
)
returns table (allowed boolean, retry_after_seconds integer)
language plpgsql
security definer
set search_path = ''
as $function$
declare
  current_row public.auth_rate_limits%rowtype;
  next_count integer;
  backoff_seconds integer;
begin
  if p_bucket_type not in ('ip', 'matric')
    or p_bucket_hash !~ '^[0-9a-f]{64}$'
    or p_limit < 1 or p_window_seconds < 1 or p_base_backoff_seconds < 1 then
    raise exception 'Invalid rate limit parameters' using errcode = '22023';
  end if;

  insert into public.auth_rate_limits(bucket_type, bucket_hash, attempt_count, window_started_at)
  values (p_bucket_type, p_bucket_hash, 0, now())
  on conflict (bucket_type, bucket_hash) do nothing;

  select * into current_row
    from public.auth_rate_limits
   where bucket_type = p_bucket_type and bucket_hash = p_bucket_hash
   for update;

  if current_row.blocked_until is not null and current_row.blocked_until > now() then
    return query select false, greatest(1, ceil(extract(epoch from current_row.blocked_until - now()))::integer);
    return;
  end if;

  if current_row.window_started_at <= now() - make_interval(secs => p_window_seconds) then
    next_count := 1;
    update public.auth_rate_limits
       set attempt_count = 1, window_started_at = now(), blocked_until = null, updated_at = now()
     where bucket_type = p_bucket_type and bucket_hash = p_bucket_hash;
    return query select true, 0;
    return;
  end if;

  next_count := current_row.attempt_count + 1;
  if next_count > p_limit then
    backoff_seconds := p_base_backoff_seconds * (2 ^ least(next_count - p_limit - 1, 10));
    update public.auth_rate_limits
       set attempt_count = next_count,
           blocked_until = now() + make_interval(secs => backoff_seconds),
           updated_at = now()
     where bucket_type = p_bucket_type and bucket_hash = p_bucket_hash;
    return query select false, backoff_seconds;
    return;
  end if;

  update public.auth_rate_limits
     set attempt_count = next_count, updated_at = now()
   where bucket_type = p_bucket_type and bucket_hash = p_bucket_hash;

  return query select true, 0;
end;
$function$;

revoke all on function public.consume_auth_rate_limit(text, text, integer, integer, integer) from public, anon, authenticated;
grant execute on function public.consume_auth_rate_limit(text, text, integer, integer, integer) to service_role;

comment on table public.student_roster is
  'Institution-scoped source-of-truth roster. A row must exist before a Student Auth account can be claimed.';
comment on table public.student_claim_codes is
  'One-time high-entropy claim code digests. Plaintext codes are never stored or logged.';
comment on table public.auth_rate_limits is
  'Hashed IP and matric rate-limit buckets used only by trusted authentication Edge Functions.';
 then
    raise exception 'Roster entry or Auth user is unavailable'
      using errcode = '42501';
  end if;

  update public.student_roster
     set status = 'claimed', auth_user_id = p_auth_user_id, auth_login_email = p_auth_login_email
   where id = target.id;

  insert into public.profiles(id, full_name)
  values (p_auth_user_id, coalesce(target.display_name, ''))
  on conflict (id) do update set full_name = excluded.full_name;

  insert into public.institution_memberships (
    institution_id, user_id, department_id, role, matric_number, status
  ) values (
    target.institution_id, p_auth_user_id, target.department_id,
    'student', target.matric_number, 'active'
  );

  update public.student_claim_codes
     set consumed_at = now(), reservation_id = null, reservation_expires_at = null
   where id = claim_row.id;

  insert into public.audit_logs (
    institution_id, actor_id, action, entity_type, entity_id, details
  ) values (
    target.institution_id, p_auth_user_id, 'student_claim.completed',
    'student_roster', target.id::text, jsonb_build_object('claim_id', claim_row.id)
  );

  return target.id;
end;
$function$;

revoke all on function public.complete_student_claim(uuid, uuid, text) from public, anon, authenticated;
grant execute on function public.complete_student_claim(uuid, uuid) to service_role;

create or replace function public.resolve_student_login(
  p_institution_id uuid,
  p_matric_number_normalized text
)
returns table (roster_id uuid, auth_user_id uuid, auth_login_email text)
language sql
stable
security definer
set search_path = ''
as $function$
  select r.id, r.auth_user_id, r.auth_login_email
    from public.student_roster r
    join public.institution_memberships m
      on m.institution_id = r.institution_id
     and m.user_id = r.auth_user_id
     and m.role = 'student'
     and m.status = 'active'
   where r.institution_id = p_institution_id
     and r.matric_number_normalized = p_matric_number_normalized
     and r.status = 'claimed'
     and r.auth_user_id is not null;
$function$;

revoke all on function public.resolve_student_login(uuid, text) from public, anon, authenticated;
grant execute on function public.resolve_student_login(uuid, text) to service_role;

create or replace function public.consume_auth_rate_limit(
  p_bucket_type text,
  p_bucket_hash text,
  p_limit integer,
  p_window_seconds integer,
  p_base_backoff_seconds integer default 30
)
returns table (allowed boolean, retry_after_seconds integer)
language plpgsql
security definer
set search_path = ''
as $function$
declare
  current_row public.auth_rate_limits%rowtype;
  next_count integer;
  backoff_seconds integer;
begin
  if p_bucket_type not in ('ip', 'matric')
    or p_bucket_hash !~ '^[0-9a-f]{64}$'
    or p_limit < 1 or p_window_seconds < 1 or p_base_backoff_seconds < 1 then
    raise exception 'Invalid rate limit parameters' using errcode = '22023';
  end if;

  insert into public.auth_rate_limits(bucket_type, bucket_hash, attempt_count, window_started_at)
  values (p_bucket_type, p_bucket_hash, 0, now())
  on conflict (bucket_type, bucket_hash) do nothing;

  select * into current_row
    from public.auth_rate_limits
   where bucket_type = p_bucket_type and bucket_hash = p_bucket_hash
   for update;

  if current_row.blocked_until is not null and current_row.blocked_until > now() then
    return query select false, greatest(1, ceil(extract(epoch from current_row.blocked_until - now()))::integer);
    return;
  end if;

  if current_row.window_started_at <= now() - make_interval(secs => p_window_seconds) then
    next_count := 1;
    update public.auth_rate_limits
       set attempt_count = 1, window_started_at = now(), blocked_until = null, updated_at = now()
     where bucket_type = p_bucket_type and bucket_hash = p_bucket_hash;
    return query select true, 0;
    return;
  end if;

  next_count := current_row.attempt_count + 1;
  if next_count > p_limit then
    backoff_seconds := p_base_backoff_seconds * (2 ^ least(next_count - p_limit - 1, 10));
    update public.auth_rate_limits
       set attempt_count = next_count,
           blocked_until = now() + make_interval(secs => backoff_seconds),
           updated_at = now()
     where bucket_type = p_bucket_type and bucket_hash = p_bucket_hash;
    return query select false, backoff_seconds;
    return;
  end if;

  update public.auth_rate_limits
     set attempt_count = next_count, updated_at = now()
   where bucket_type = p_bucket_type and bucket_hash = p_bucket_hash;

  return query select true, 0;
end;
$function$;

revoke all on function public.consume_auth_rate_limit(text, text, integer, integer, integer) from public, anon, authenticated;
grant execute on function public.consume_auth_rate_limit(text, text, integer, integer, integer) to service_role;

comment on table public.student_roster is
  'Institution-scoped source-of-truth roster. A row must exist before a Student Auth account can be claimed.';
comment on table public.student_claim_codes is
  'One-time high-entropy claim code digests. Plaintext codes are never stored or logged.';
comment on table public.auth_rate_limits is
  'Hashed IP and matric rate-limit buckets used only by trusted authentication Edge Functions.';
 then
    raise exception 'Roster entry or Auth user is unavailable'
      using errcode = '42501';
  end if;

  update public.student_roster
     set status = 'claimed', auth_user_id = p_auth_user_id
   where id = target.id;

  insert into public.profiles(id, full_name)
  values (p_auth_user_id, coalesce(target.display_name, ''))
  on conflict (id) do update set full_name = excluded.full_name;

  insert into public.institution_memberships (
    institution_id, user_id, department_id, role, matric_number, status
  ) values (
    target.institution_id, p_auth_user_id, target.department_id,
    'student', target.matric_number, 'active'
  );

  update public.student_claim_codes
     set consumed_at = now(), reservation_id = null, reservation_expires_at = null
   where id = claim_row.id;

  insert into public.audit_logs (
    institution_id, actor_id, action, entity_type, entity_id, details
  ) values (
    target.institution_id, p_auth_user_id, 'student_claim.completed',
    'student_roster', target.id::text, jsonb_build_object('claim_id', claim_row.id)
  );

  return target.id;
end;
$function$;

revoke all on function public.complete_student_claim(uuid, uuid) from public, anon, authenticated;
grant execute on function public.complete_student_claim(uuid, uuid) to service_role;

create or replace function public.resolve_student_login(
  p_institution_id uuid,
  p_matric_number_normalized text
)
returns table (roster_id uuid, auth_user_id uuid)
language sql
stable
security definer
set search_path = ''
as $function$
  select r.id, r.auth_user_id
    from public.student_roster r
    join public.institution_memberships m
      on m.institution_id = r.institution_id
     and m.user_id = r.auth_user_id
     and m.role = 'student'
     and m.status = 'active'
   where r.institution_id = p_institution_id
     and r.matric_number_normalized = p_matric_number_normalized
     and r.status = 'claimed'
     and r.auth_user_id is not null;
$function$;

revoke all on function public.resolve_student_login(uuid, text) from public, anon, authenticated;
grant execute on function public.resolve_student_login(uuid, text) to service_role;

create or replace function public.consume_auth_rate_limit(
  p_bucket_type text,
  p_bucket_hash text,
  p_limit integer,
  p_window_seconds integer,
  p_base_backoff_seconds integer default 30
)
returns table (allowed boolean, retry_after_seconds integer)
language plpgsql
security definer
set search_path = ''
as $function$
declare
  current_row public.auth_rate_limits%rowtype;
  next_count integer;
  backoff_seconds integer;
begin
  if p_bucket_type not in ('ip', 'matric')
    or p_bucket_hash !~ '^[0-9a-f]{64}$'
    or p_limit < 1 or p_window_seconds < 1 or p_base_backoff_seconds < 1 then
    raise exception 'Invalid rate limit parameters' using errcode = '22023';
  end if;

  insert into public.auth_rate_limits(bucket_type, bucket_hash, attempt_count, window_started_at)
  values (p_bucket_type, p_bucket_hash, 0, now())
  on conflict (bucket_type, bucket_hash) do nothing;

  select * into current_row
    from public.auth_rate_limits
   where bucket_type = p_bucket_type and bucket_hash = p_bucket_hash
   for update;

  if current_row.blocked_until is not null and current_row.blocked_until > now() then
    return query select false, greatest(1, ceil(extract(epoch from current_row.blocked_until - now()))::integer);
    return;
  end if;

  if current_row.window_started_at <= now() - make_interval(secs => p_window_seconds) then
    next_count := 1;
    update public.auth_rate_limits
       set attempt_count = 1, window_started_at = now(), blocked_until = null, updated_at = now()
     where bucket_type = p_bucket_type and bucket_hash = p_bucket_hash;
    return query select true, 0;
    return;
  end if;

  next_count := current_row.attempt_count + 1;
  if next_count > p_limit then
    backoff_seconds := p_base_backoff_seconds * (2 ^ least(next_count - p_limit - 1, 10));
    update public.auth_rate_limits
       set attempt_count = next_count,
           blocked_until = now() + make_interval(secs => backoff_seconds),
           updated_at = now()
     where bucket_type = p_bucket_type and bucket_hash = p_bucket_hash;
    return query select false, backoff_seconds;
    return;
  end if;

  update public.auth_rate_limits
     set attempt_count = next_count, updated_at = now()
   where bucket_type = p_bucket_type and bucket_hash = p_bucket_hash;

  return query select true, 0;
end;
$function$;

revoke all on function public.consume_auth_rate_limit(text, text, integer, integer, integer) from public, anon, authenticated;
grant execute on function public.consume_auth_rate_limit(text, text, integer, integer, integer) to service_role;

comment on table public.student_roster is
  'Institution-scoped source-of-truth roster. A row must exist before a Student Auth account can be claimed.';
comment on table public.student_claim_codes is
  'One-time high-entropy claim code digests. Plaintext codes are never stored or logged.';
comment on table public.auth_rate_limits is
  'Hashed IP and matric rate-limit buckets used only by trusted authentication Edge Functions.';
 then
    raise exception 'Roster entry or Auth user is unavailable'
      using errcode = '42501';
  end if;

  update public.student_roster
     set status = 'claimed', auth_user_id = p_auth_user_id, auth_login_email = p_auth_login_email
   where id = target.id;

  insert into public.profiles(id, full_name)
  values (p_auth_user_id, coalesce(target.display_name, ''))
  on conflict (id) do update set full_name = excluded.full_name;

  insert into public.institution_memberships (
    institution_id, user_id, department_id, role, matric_number, status
  ) values (
    target.institution_id, p_auth_user_id, target.department_id,
    'student', target.matric_number, 'active'
  );

  update public.student_claim_codes
     set consumed_at = now(), reservation_id = null, reservation_expires_at = null
   where id = claim_row.id;

  insert into public.audit_logs (
    institution_id, actor_id, action, entity_type, entity_id, details
  ) values (
    target.institution_id, p_auth_user_id, 'student_claim.completed',
    'student_roster', target.id::text, jsonb_build_object('claim_id', claim_row.id)
  );

  return target.id;
end;
$function$;

revoke all on function public.complete_student_claim(uuid, uuid, text) from public, anon, authenticated;
grant execute on function public.complete_student_claim(uuid, uuid, text) to service_role;

create or replace function public.resolve_student_login(
  p_institution_id uuid,
  p_matric_number_normalized text
)
returns table (roster_id uuid, auth_user_id uuid, auth_login_email text)
language sql
stable
security definer
set search_path = ''
as $function$
  select r.id, r.auth_user_id, r.auth_login_email
    from public.student_roster r
    join public.institution_memberships m
      on m.institution_id = r.institution_id
     and m.user_id = r.auth_user_id
     and m.role = 'student'
     and m.status = 'active'
   where r.institution_id = p_institution_id
     and r.matric_number_normalized = p_matric_number_normalized
     and r.status = 'claimed'
     and r.auth_user_id is not null;
$function$;

revoke all on function public.resolve_student_login(uuid, text) from public, anon, authenticated;
grant execute on function public.resolve_student_login(uuid, text) to service_role;

create or replace function public.consume_auth_rate_limit(
  p_bucket_type text,
  p_bucket_hash text,
  p_limit integer,
  p_window_seconds integer,
  p_base_backoff_seconds integer default 30
)
returns table (allowed boolean, retry_after_seconds integer)
language plpgsql
security definer
set search_path = ''
as $function$
declare
  current_row public.auth_rate_limits%rowtype;
  next_count integer;
  backoff_seconds integer;
begin
  if p_bucket_type not in ('ip', 'matric')
    or p_bucket_hash !~ '^[0-9a-f]{64}$'
    or p_limit < 1 or p_window_seconds < 1 or p_base_backoff_seconds < 1 then
    raise exception 'Invalid rate limit parameters' using errcode = '22023';
  end if;

  insert into public.auth_rate_limits(bucket_type, bucket_hash, attempt_count, window_started_at)
  values (p_bucket_type, p_bucket_hash, 0, now())
  on conflict (bucket_type, bucket_hash) do nothing;

  select * into current_row
    from public.auth_rate_limits
   where bucket_type = p_bucket_type and bucket_hash = p_bucket_hash
   for update;

  if current_row.blocked_until is not null and current_row.blocked_until > now() then
    return query select false, greatest(1, ceil(extract(epoch from current_row.blocked_until - now()))::integer);
    return;
  end if;

  if current_row.window_started_at <= now() - make_interval(secs => p_window_seconds) then
    next_count := 1;
    update public.auth_rate_limits
       set attempt_count = 1, window_started_at = now(), blocked_until = null, updated_at = now()
     where bucket_type = p_bucket_type and bucket_hash = p_bucket_hash;
    return query select true, 0;
    return;
  end if;

  next_count := current_row.attempt_count + 1;
  if next_count > p_limit then
    backoff_seconds := p_base_backoff_seconds * (2 ^ least(next_count - p_limit - 1, 10));
    update public.auth_rate_limits
       set attempt_count = next_count,
           blocked_until = now() + make_interval(secs => backoff_seconds),
           updated_at = now()
     where bucket_type = p_bucket_type and bucket_hash = p_bucket_hash;
    return query select false, backoff_seconds;
    return;
  end if;

  update public.auth_rate_limits
     set attempt_count = next_count, updated_at = now()
   where bucket_type = p_bucket_type and bucket_hash = p_bucket_hash;

  return query select true, 0;
end;
$function$;

revoke all on function public.consume_auth_rate_limit(text, text, integer, integer, integer) from public, anon, authenticated;
grant execute on function public.consume_auth_rate_limit(text, text, integer, integer, integer) to service_role;

comment on table public.student_roster is
  'Institution-scoped source-of-truth roster. A row must exist before a Student Auth account can be claimed.';
comment on table public.student_claim_codes is
  'One-time high-entropy claim code digests. Plaintext codes are never stored or logged.';
comment on table public.auth_rate_limits is
  'Hashed IP and matric rate-limit buckets used only by trusted authentication Edge Functions.';
 then
    raise exception 'Roster entry or Auth user is unavailable'
      using errcode = '42501';
  end if;

  update public.student_roster
     set status = 'claimed', auth_user_id = p_auth_user_id
   where id = target.id;

  insert into public.profiles(id, full_name)
  values (p_auth_user_id, coalesce(target.display_name, ''))
  on conflict (id) do update set full_name = excluded.full_name;

  insert into public.institution_memberships (
    institution_id, user_id, department_id, role, matric_number, status
  ) values (
    target.institution_id, p_auth_user_id, target.department_id,
    'student', target.matric_number, 'active'
  );

  update public.student_claim_codes
     set consumed_at = now(), reservation_id = null, reservation_expires_at = null
   where id = claim_row.id;

  insert into public.audit_logs (
    institution_id, actor_id, action, entity_type, entity_id, details
  ) values (
    target.institution_id, p_auth_user_id, 'student_claim.completed',
    'student_roster', target.id::text, jsonb_build_object('claim_id', claim_row.id)
  );

  return target.id;
end;
$function$;

revoke all on function public.complete_student_claim(uuid, uuid) from public, anon, authenticated;
grant execute on function public.complete_student_claim(uuid, uuid) to service_role;

create or replace function public.resolve_student_login(
  p_institution_id uuid,
  p_matric_number_normalized text
)
returns table (roster_id uuid, auth_user_id uuid)
language sql
stable
security definer
set search_path = ''
as $function$
  select r.id, r.auth_user_id
    from public.student_roster r
    join public.institution_memberships m
      on m.institution_id = r.institution_id
     and m.user_id = r.auth_user_id
     and m.role = 'student'
     and m.status = 'active'
   where r.institution_id = p_institution_id
     and r.matric_number_normalized = p_matric_number_normalized
     and r.status = 'claimed'
     and r.auth_user_id is not null;
$function$;

revoke all on function public.resolve_student_login(uuid, text) from public, anon, authenticated;
grant execute on function public.resolve_student_login(uuid, text) to service_role;

create or replace function public.consume_auth_rate_limit(
  p_bucket_type text,
  p_bucket_hash text,
  p_limit integer,
  p_window_seconds integer,
  p_base_backoff_seconds integer default 30
)
returns table (allowed boolean, retry_after_seconds integer)
language plpgsql
security definer
set search_path = ''
as $function$
declare
  current_row public.auth_rate_limits%rowtype;
  next_count integer;
  backoff_seconds integer;
begin
  if p_bucket_type not in ('ip', 'matric')
    or p_bucket_hash !~ '^[0-9a-f]{64}$'
    or p_limit < 1 or p_window_seconds < 1 or p_base_backoff_seconds < 1 then
    raise exception 'Invalid rate limit parameters' using errcode = '22023';
  end if;

  insert into public.auth_rate_limits(bucket_type, bucket_hash, attempt_count, window_started_at)
  values (p_bucket_type, p_bucket_hash, 0, now())
  on conflict (bucket_type, bucket_hash) do nothing;

  select * into current_row
    from public.auth_rate_limits
   where bucket_type = p_bucket_type and bucket_hash = p_bucket_hash
   for update;

  if current_row.blocked_until is not null and current_row.blocked_until > now() then
    return query select false, greatest(1, ceil(extract(epoch from current_row.blocked_until - now()))::integer);
    return;
  end if;

  if current_row.window_started_at <= now() - make_interval(secs => p_window_seconds) then
    next_count := 1;
    update public.auth_rate_limits
       set attempt_count = 1, window_started_at = now(), blocked_until = null, updated_at = now()
     where bucket_type = p_bucket_type and bucket_hash = p_bucket_hash;
    return query select true, 0;
    return;
  end if;

  next_count := current_row.attempt_count + 1;
  if next_count > p_limit then
    backoff_seconds := p_base_backoff_seconds * (2 ^ least(next_count - p_limit - 1, 10));
    update public.auth_rate_limits
       set attempt_count = next_count,
           blocked_until = now() + make_interval(secs => backoff_seconds),
           updated_at = now()
     where bucket_type = p_bucket_type and bucket_hash = p_bucket_hash;
    return query select false, backoff_seconds;
    return;
  end if;

  update public.auth_rate_limits
     set attempt_count = next_count, updated_at = now()
   where bucket_type = p_bucket_type and bucket_hash = p_bucket_hash;

  return query select true, 0;
end;
$function$;

revoke all on function public.consume_auth_rate_limit(text, text, integer, integer, integer) from public, anon, authenticated;
grant execute on function public.consume_auth_rate_limit(text, text, integer, integer, integer) to service_role;

comment on table public.student_roster is
  'Institution-scoped source-of-truth roster. A row must exist before a Student Auth account can be claimed.';
comment on table public.student_claim_codes is
  'One-time high-entropy claim code digests. Plaintext codes are never stored or logged.';
comment on table public.auth_rate_limits is
  'Hashed IP and matric rate-limit buckets used only by trusted authentication Edge Functions.';
 then
    raise exception 'Roster entry or Auth user is unavailable'
      using errcode = '42501';
  end if;

  update public.student_roster
     set status = 'claimed', auth_user_id = p_auth_user_id, auth_login_email = p_auth_login_email
   where id = target.id;

  insert into public.profiles(id, full_name)
  values (p_auth_user_id, coalesce(target.display_name, ''))
  on conflict (id) do update set full_name = excluded.full_name;

  insert into public.institution_memberships (
    institution_id, user_id, department_id, role, matric_number, status
  ) values (
    target.institution_id, p_auth_user_id, target.department_id,
    'student', target.matric_number, 'active'
  );

  update public.student_claim_codes
     set consumed_at = now(), reservation_id = null, reservation_expires_at = null
   where id = claim_row.id;

  insert into public.audit_logs (
    institution_id, actor_id, action, entity_type, entity_id, details
  ) values (
    target.institution_id, p_auth_user_id, 'student_claim.completed',
    'student_roster', target.id::text, jsonb_build_object('claim_id', claim_row.id)
  );

  return target.id;
end;
$function$;

revoke all on function public.complete_student_claim(uuid, uuid, text) from public, anon, authenticated;
grant execute on function public.complete_student_claim(uuid, uuid) to service_role;

create or replace function public.resolve_student_login(
  p_institution_id uuid,
  p_matric_number_normalized text
)
returns table (roster_id uuid, auth_user_id uuid, auth_login_email text)
language sql
stable
security definer
set search_path = ''
as $function$
  select r.id, r.auth_user_id, r.auth_login_email
    from public.student_roster r
    join public.institution_memberships m
      on m.institution_id = r.institution_id
     and m.user_id = r.auth_user_id
     and m.role = 'student'
     and m.status = 'active'
   where r.institution_id = p_institution_id
     and r.matric_number_normalized = p_matric_number_normalized
     and r.status = 'claimed'
     and r.auth_user_id is not null;
$function$;

revoke all on function public.resolve_student_login(uuid, text) from public, anon, authenticated;
grant execute on function public.resolve_student_login(uuid, text) to service_role;

create or replace function public.consume_auth_rate_limit(
  p_bucket_type text,
  p_bucket_hash text,
  p_limit integer,
  p_window_seconds integer,
  p_base_backoff_seconds integer default 30
)
returns table (allowed boolean, retry_after_seconds integer)
language plpgsql
security definer
set search_path = ''
as $function$
declare
  current_row public.auth_rate_limits%rowtype;
  next_count integer;
  backoff_seconds integer;
begin
  if p_bucket_type not in ('ip', 'matric')
    or p_bucket_hash !~ '^[0-9a-f]{64}$'
    or p_limit < 1 or p_window_seconds < 1 or p_base_backoff_seconds < 1 then
    raise exception 'Invalid rate limit parameters' using errcode = '22023';
  end if;

  insert into public.auth_rate_limits(bucket_type, bucket_hash, attempt_count, window_started_at)
  values (p_bucket_type, p_bucket_hash, 0, now())
  on conflict (bucket_type, bucket_hash) do nothing;

  select * into current_row
    from public.auth_rate_limits
   where bucket_type = p_bucket_type and bucket_hash = p_bucket_hash
   for update;

  if current_row.blocked_until is not null and current_row.blocked_until > now() then
    return query select false, greatest(1, ceil(extract(epoch from current_row.blocked_until - now()))::integer);
    return;
  end if;

  if current_row.window_started_at <= now() - make_interval(secs => p_window_seconds) then
    next_count := 1;
    update public.auth_rate_limits
       set attempt_count = 1, window_started_at = now(), blocked_until = null, updated_at = now()
     where bucket_type = p_bucket_type and bucket_hash = p_bucket_hash;
    return query select true, 0;
    return;
  end if;

  next_count := current_row.attempt_count + 1;
  if next_count > p_limit then
    backoff_seconds := p_base_backoff_seconds * (2 ^ least(next_count - p_limit - 1, 10));
    update public.auth_rate_limits
       set attempt_count = next_count,
           blocked_until = now() + make_interval(secs => backoff_seconds),
           updated_at = now()
     where bucket_type = p_bucket_type and bucket_hash = p_bucket_hash;
    return query select false, backoff_seconds;
    return;
  end if;

  update public.auth_rate_limits
     set attempt_count = next_count, updated_at = now()
   where bucket_type = p_bucket_type and bucket_hash = p_bucket_hash;

  return query select true, 0;
end;
$function$;

revoke all on function public.consume_auth_rate_limit(text, text, integer, integer, integer) from public, anon, authenticated;
grant execute on function public.consume_auth_rate_limit(text, text, integer, integer, integer) to service_role;

comment on table public.student_roster is
  'Institution-scoped source-of-truth roster. A row must exist before a Student Auth account can be claimed.';
comment on table public.student_claim_codes is
  'One-time high-entropy claim code digests. Plaintext codes are never stored or logged.';
comment on table public.auth_rate_limits is
  'Hashed IP and matric rate-limit buckets used only by trusted authentication Edge Functions.';
 then
    raise exception 'Roster entry or Auth user is unavailable'
      using errcode = '42501';
  end if;

  update public.student_roster
     set status = 'claimed', auth_user_id = p_auth_user_id
   where id = target.id;

  insert into public.profiles(id, full_name)
  values (p_auth_user_id, coalesce(target.display_name, ''))
  on conflict (id) do update set full_name = excluded.full_name;

  insert into public.institution_memberships (
    institution_id, user_id, department_id, role, matric_number, status
  ) values (
    target.institution_id, p_auth_user_id, target.department_id,
    'student', target.matric_number, 'active'
  );

  update public.student_claim_codes
     set consumed_at = now(), reservation_id = null, reservation_expires_at = null
   where id = claim_row.id;

  insert into public.audit_logs (
    institution_id, actor_id, action, entity_type, entity_id, details
  ) values (
    target.institution_id, p_auth_user_id, 'student_claim.completed',
    'student_roster', target.id::text, jsonb_build_object('claim_id', claim_row.id)
  );

  return target.id;
end;
$function$;

revoke all on function public.complete_student_claim(uuid, uuid) from public, anon, authenticated;
grant execute on function public.complete_student_claim(uuid, uuid) to service_role;

create or replace function public.resolve_student_login(
  p_institution_id uuid,
  p_matric_number_normalized text
)
returns table (roster_id uuid, auth_user_id uuid)
language sql
stable
security definer
set search_path = ''
as $function$
  select r.id, r.auth_user_id
    from public.student_roster r
    join public.institution_memberships m
      on m.institution_id = r.institution_id
     and m.user_id = r.auth_user_id
     and m.role = 'student'
     and m.status = 'active'
   where r.institution_id = p_institution_id
     and r.matric_number_normalized = p_matric_number_normalized
     and r.status = 'claimed'
     and r.auth_user_id is not null;
$function$;

revoke all on function public.resolve_student_login(uuid, text) from public, anon, authenticated;
grant execute on function public.resolve_student_login(uuid, text) to service_role;

create or replace function public.consume_auth_rate_limit(
  p_bucket_type text,
  p_bucket_hash text,
  p_limit integer,
  p_window_seconds integer,
  p_base_backoff_seconds integer default 30
)
returns table (allowed boolean, retry_after_seconds integer)
language plpgsql
security definer
set search_path = ''
as $function$
declare
  current_row public.auth_rate_limits%rowtype;
  next_count integer;
  backoff_seconds integer;
begin
  if p_bucket_type not in ('ip', 'matric')
    or p_bucket_hash !~ '^[0-9a-f]{64}$'
    or p_limit < 1 or p_window_seconds < 1 or p_base_backoff_seconds < 1 then
    raise exception 'Invalid rate limit parameters' using errcode = '22023';
  end if;

  insert into public.auth_rate_limits(bucket_type, bucket_hash, attempt_count, window_started_at)
  values (p_bucket_type, p_bucket_hash, 0, now())
  on conflict (bucket_type, bucket_hash) do nothing;

  select * into current_row
    from public.auth_rate_limits
   where bucket_type = p_bucket_type and bucket_hash = p_bucket_hash
   for update;

  if current_row.blocked_until is not null and current_row.blocked_until > now() then
    return query select false, greatest(1, ceil(extract(epoch from current_row.blocked_until - now()))::integer);
    return;
  end if;

  if current_row.window_started_at <= now() - make_interval(secs => p_window_seconds) then
    next_count := 1;
    update public.auth_rate_limits
       set attempt_count = 1, window_started_at = now(), blocked_until = null, updated_at = now()
     where bucket_type = p_bucket_type and bucket_hash = p_bucket_hash;
    return query select true, 0;
    return;
  end if;

  next_count := current_row.attempt_count + 1;
  if next_count > p_limit then
    backoff_seconds := p_base_backoff_seconds * (2 ^ least(next_count - p_limit - 1, 10));
    update public.auth_rate_limits
       set attempt_count = next_count,
           blocked_until = now() + make_interval(secs => backoff_seconds),
           updated_at = now()
     where bucket_type = p_bucket_type and bucket_hash = p_bucket_hash;
    return query select false, backoff_seconds;
    return;
  end if;

  update public.auth_rate_limits
     set attempt_count = next_count, updated_at = now()
   where bucket_type = p_bucket_type and bucket_hash = p_bucket_hash;

  return query select true, 0;
end;
$function$;

revoke all on function public.consume_auth_rate_limit(text, text, integer, integer, integer) from public, anon, authenticated;
grant execute on function public.consume_auth_rate_limit(text, text, integer, integer, integer) to service_role;

comment on table public.student_roster is
  'Institution-scoped source-of-truth roster. A row must exist before a Student Auth account can be claimed.';
comment on table public.student_claim_codes is
  'One-time high-entropy claim code digests. Plaintext codes are never stored or logged.';
comment on table public.auth_rate_limits is
  'Hashed IP and matric rate-limit buckets used only by trusted authentication Edge Functions.';
