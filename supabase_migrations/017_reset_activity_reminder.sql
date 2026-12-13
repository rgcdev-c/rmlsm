-- Moving a deadline must re-arm its reminder, otherwise a class that gets an
-- extension never hears about the new date.

CREATE OR REPLACE FUNCTION reset_activity_reminder() RETURNS TRIGGER AS $$
BEGIN
  IF NEW.date IS DISTINCT FROM OLD.date THEN
    NEW.reminder_sent_at := NULL;
  END IF;
  RETURN NEW;
END $$ LANGUAGE plpgsql;

DROP TRIGGER IF EXISTS trg_activity_reminder_reset ON activities;
CREATE TRIGGER trg_activity_reminder_reset
  BEFORE UPDATE ON activities
  FOR EACH ROW EXECUTE FUNCTION reset_activity_reminder();
