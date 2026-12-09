-- Run only in Gideon's Class Clock Supabase project after owner review.
-- Prerequisites:
--   * pg_cron and pg_net extensions enabled
--   * Vault secret named class_clock_service_role_key containing the service-role JWT
--   * dispatch-reminders Edge Function deployed with VAPID secrets configured
--
-- The service-role JWT is read from Vault at execution time and is never stored
-- in this repository or exposed to the browser.

create extension if not exists pg_cron with schema pg_catalog;
create extension if not exists pg_net with schema extensions;

select cron.unschedule(jobid)
from cron.job
where jobname = 'class-clock-dispatch-reminders';

select cron.schedule(
  'class-clock-dispatch-reminders',
  '* * * * *',
  $job$
    select net.http_post(
      url := 'https://mcpaofxjxtardiqiajvr.supabase.co/functions/v1/dispatch-reminders',
      headers := jsonb_build_object(
        'Content-Type', 'application/json',
        'Authorization', 'Bearer ' || (
          select decrypted_secret
          from vault.decrypted_secrets
          where name = 'class_clock_service_role_key'
          limit 1
        )
      ),
      body := '{}'::jsonb,
      timeout_milliseconds := 10000
    );
  $job$
);
