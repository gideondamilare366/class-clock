-- Owner-reviewed pilot provisioning for the FUADSI Computer Science rollout.
-- This script is intentionally NOT part of an automatic migration: the project
-- owner must approve the institution/session seed before running it in production.
--
-- It creates only the agreed pilot scope:
--   Institution: FUADSI
--   Department: Computer Science
--   Current academic session: 2026/2027
--
-- No students, Admins, Super Admins, matric numbers or timetable records are
-- created here. Start/end dates are left NULL until the institution confirms
-- the official academic calendar.

begin;

insert into public.institutions (name, slug, country_code, status)
values ('FUADSI', 'fuadsi', 'NG', 'active')
on conflict (slug) do update
set name = excluded.name,
    country_code = excluded.country_code,
    status = 'active',
    updated_at = now();

insert into public.departments (institution_id, name, code, status)
select i.id, 'Computer Science', null, 'active'
from public.institutions i
where i.slug = 'fuadsi'
on conflict (institution_id, name) do update
set status = 'active';

insert into public.academic_sessions (
  institution_id, name, starts_on, ends_on, is_current
)
select i.id, '2026/2027', null, null, true
from public.institutions i
where i.slug = 'fuadsi'
on conflict (institution_id, name) do update
set is_current = true;

select
  i.id as institution_id,
  i.name as institution_name,
  i.slug as institution_slug,
  d.id as department_id,
  d.name as department_name,
  s.id as academic_session_id,
  s.name as academic_session,
  s.starts_on,
  s.ends_on,
  s.is_current
from public.institutions i
join public.departments d on d.institution_id = i.id
join public.academic_sessions s on s.institution_id = i.id
where i.slug = 'fuadsi'
  and d.name = 'Computer Science'
  and s.name = '2026/2027';

commit;
