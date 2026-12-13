-- Deadline reminders: an hourly job pushes one notice to a section when a
-- published activity is due within 24 hours, then stamps the row so it never
-- repeats.
--
-- Setup after applying: the job authenticates as the service role, so the key
-- must exist in Vault before the first run:
--   select vault.create_secret('<service_role_key>', 'service_role_key');

ALTER TABLE activities ADD COLUMN IF NOT EXISTS reminder_sent_at TIMESTAMPTZ;

CREATE EXTENSION IF NOT EXISTS pg_net;
CREATE EXTENSION IF NOT EXISTS pg_cron;

SELECT cron.unschedule('activity-reminders')
WHERE EXISTS (SELECT 1 FROM cron.job WHERE jobname = 'activity-reminders');

-- shortcut: the project URL is hardcoded, and the key is read from Vault on
-- every run. Upgrade by generating this job per environment if the project is
-- ever duplicated.
SELECT cron.schedule('activity-reminders', '0 * * * *', $cron$
  SELECT net.http_post(
    url := 'https://budluwipjzeswwmsduet.supabase.co/functions/v1/send-push',
    headers := jsonb_build_object(
      'Content-Type', 'application/json',
      'Authorization', 'Bearer ' || coalesce(
        (SELECT decrypted_secret FROM vault.decrypted_secrets WHERE name = 'service_role_key'),
        ''
      )
    ),
    body := '{"mode": "reminders"}'::jsonb,
    timeout_milliseconds := 20000
  );
$cron$);
