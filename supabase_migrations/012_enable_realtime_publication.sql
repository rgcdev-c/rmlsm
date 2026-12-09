-- 012_enable_realtime_publication.sql
-- Enables Supabase Realtime Postgres changes on LMS tables so teachers and
-- program heads receive live updates without manual page reloads.

DO $$
DECLARE
  t TEXT;
  tables TEXT[] := ARRAY[
    'student_enrollments',
    'students',
    'grade_records',
    'activities',
    'lessons',
    'announcements',
    'attendance_sessions',
    'attendance_records',
    'courses',
    'sections',
    'discussion_replies',
    'audit_logs'
  ];
BEGIN
  FOREACH t IN ARRAY tables LOOP
    IF NOT EXISTS (
      SELECT 1 FROM pg_publication_tables
      WHERE pubname = 'supabase_realtime' AND schemaname = 'public' AND tablename = t
    ) THEN
      EXECUTE format('ALTER PUBLICATION supabase_realtime ADD TABLE public.%I', t);
    END IF;
  END LOOP;
END $$;
