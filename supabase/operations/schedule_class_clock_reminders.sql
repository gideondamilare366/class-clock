-- Owner-run production operation. This is intentionally not an automatic migration.
-- Prerequisites:
--   1. Add Vault secrets named class_clock_project_url and
--      class_clock_service_role_key using the Supabase Dashboard Vault UI.
--   2. class_clock_service_role_key must be the legacy service_role JWT because
--      dispatch-reminders validates the JWT role claim and verify_jwt is enabled.
--   3. Configure VAPID_PUBLIC_KEY, VAPID_PRIVATE_KEY and VAPID_SUBJECT as
--      Supabase Edge Function secrets for dispatch-reminders.
--
-- Never put a real service-role key or VAPID private key in this file, GitHub,
-- Vercel frontend variables, or a ChatGPT message. pg_net temporarily queues
-- the decrypted request headers while it sends the HTTP request.

create extension if not exists pg_cron with schema pg_catalog;
create extension if not exists pg_net with schema extensions;

do $preflight$
begin
  if not exists (select 1 from vault.secrets where name = 'class_clock_project_url') then
    raise exception 'Add the class_clock_project_url secret to Supabase Vault before scheduling reminders';
  end if;
  if not exists (select 1 from vault.secrets where name = 'class_clock_service_role_key') then
    raise exception 'Add the class_clock_service_role_key secret to Supabase Vault before scheduling reminders';
  end if;
end;
$preflight$;

-- cron.schedule upserts a job with the same case-sensitive name.
select cron.schedule(
  'class-clock-dispatch-reminders',
  '* * * * *',
  $job$
    select net.http_post(
      url := (
        select decrypted_secret
        from vault.decrypted_secrets
        where name = 'class_clock_project_url'
      ) || '/functions/v1/dispatch-reminders',
      headers := jsonb_build_object(
        'Content-Type', 'application/json',
        'Authorization', 'Bearer ' || (
          select decrypted_secret
          from vault.decrypted_secrets
          where name = 'class_clock_service_role_key'
        ),
        'apikey', (
          select decrypted_secret
          from vault.decrypted_secrets
          where name = 'class_clock_service_role_key'
        )
      ),
      body := '{}'::jsonb,
      timeout_milliseconds := 10000
    ) as request_id;
  $job$
);
