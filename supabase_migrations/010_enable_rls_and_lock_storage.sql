-- Migration 010: Enable Row Level Security (RLS) on all tables and lock down storage writes.
-- Safe to run multiple times (idempotent).

-- 1. Role helper functions (SECURITY DEFINER avoids RLS recursion on teachers)
CREATE OR REPLACE FUNCTION public.is_staff()
RETURNS BOOLEAN
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT lower(coalesce(auth.jwt() ->> 'email', '')) = 'romarkcacho@grc.edu.ph'
      OR EXISTS (
        SELECT 1 FROM public.teachers
        WHERE lower(email) = lower(coalesce(auth.jwt() ->> 'email', ''))
      );
$$;

CREATE OR REPLACE FUNCTION public.is_admin()
RETURNS BOOLEAN
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT lower(coalesce(auth.jwt() ->> 'email', '')) = 'romarkcacho@grc.edu.ph'
      OR EXISTS (
        SELECT 1 FROM public.teachers
        WHERE lower(email) = lower(coalesce(auth.jwt() ->> 'email', ''))
          AND role IN ('super_admin', 'program_head')
      );
$$;

-- 2. Enable RLS on all 16 application tables
ALTER TABLE public.teachers ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.courses ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.sections ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.students ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.student_enrollments ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.grading_categories ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.activities ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.grade_records ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.attendance_sessions ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.attendance_records ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.audit_logs ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.equivalent_grade_rules ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.app_settings ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.lessons ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.announcements ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.discussion_replies ENABLE ROW LEVEL SECURITY;

-- 3. Drop any legacy wide-open policies
DROP POLICY IF EXISTS "Allow full access to equivalent_grade_rules" ON public.equivalent_grade_rules;
DROP POLICY IF EXISTS "Allow full access to app_settings" ON public.app_settings;
DROP POLICY IF EXISTS "Allow full access to lessons" ON public.lessons;
DROP POLICY IF EXISTS "Allow full access to announcements" ON public.announcements;
DROP POLICY IF EXISTS "Allow full access to discussion_replies" ON public.discussion_replies;

-- 4. teachers
DROP POLICY IF EXISTS "teachers_select_auth" ON public.teachers;
CREATE POLICY "teachers_select_auth" ON public.teachers
  FOR SELECT USING (auth.role() = 'authenticated');

DROP POLICY IF EXISTS "teachers_insert_self_or_admin" ON public.teachers;
CREATE POLICY "teachers_insert_self_or_admin" ON public.teachers
  FOR INSERT WITH CHECK (
    auth.role() = 'authenticated' AND (
      public.is_admin()
      OR (lower(email) = lower(coalesce(auth.jwt() ->> 'email', '')) AND role = 'teacher')
    )
  );

DROP POLICY IF EXISTS "teachers_update_self_or_admin" ON public.teachers;
CREATE POLICY "teachers_update_self_or_admin" ON public.teachers
  FOR UPDATE USING (
    public.is_admin()
    OR lower(email) = lower(coalesce(auth.jwt() ->> 'email', ''))
  ) WITH CHECK (
    public.is_admin()
    OR (lower(email) = lower(coalesce(auth.jwt() ->> 'email', '')) AND role = 'teacher')
  );

DROP POLICY IF EXISTS "teachers_delete_admin" ON public.teachers;
CREATE POLICY "teachers_delete_admin" ON public.teachers
  FOR DELETE USING (public.is_admin());

-- 5. Staff-managed tables (authenticated read, staff write)
DO $$
DECLARE
  tbl TEXT;
BEGIN
  FOREACH tbl IN ARRAY ARRAY[
    'courses', 'sections', 'grading_categories', 'activities',
    'attendance_sessions', 'attendance_records', 'equivalent_grade_rules',
    'app_settings', 'lessons', 'announcements'
  ] LOOP
    EXECUTE format('DROP POLICY IF EXISTS "%s_select_auth" ON public.%I', tbl, tbl);
    EXECUTE format('CREATE POLICY "%s_select_auth" ON public.%I FOR SELECT USING (auth.role() = ''authenticated'')', tbl, tbl);
    EXECUTE format('DROP POLICY IF EXISTS "%s_write_staff" ON public.%I', tbl, tbl);
    EXECUTE format('CREATE POLICY "%s_write_staff" ON public.%I FOR ALL USING (public.is_staff()) WITH CHECK (public.is_staff())', tbl, tbl);
  END LOOP;
END $$;

-- 6. students & student_enrollments
DROP POLICY IF EXISTS "students_select_auth" ON public.students;
CREATE POLICY "students_select_auth" ON public.students
  FOR SELECT USING (
    public.is_staff()
    OR lower(coalesce(email, '')) = lower(coalesce(auth.jwt() ->> 'email', ''))
  );

DROP POLICY IF EXISTS "students_insert_self_or_staff" ON public.students;
CREATE POLICY "students_insert_self_or_staff" ON public.students
  FOR INSERT WITH CHECK (
    public.is_staff()
    OR lower(coalesce(email, '')) = lower(coalesce(auth.jwt() ->> 'email', ''))
  );

DROP POLICY IF EXISTS "students_update_self_or_staff" ON public.students;
CREATE POLICY "students_update_self_or_staff" ON public.students
  FOR UPDATE USING (
    public.is_staff()
    OR lower(coalesce(email, '')) = lower(coalesce(auth.jwt() ->> 'email', ''))
  ) WITH CHECK (
    public.is_staff()
    OR lower(coalesce(email, '')) = lower(coalesce(auth.jwt() ->> 'email', ''))
  );

DROP POLICY IF EXISTS "students_delete_staff" ON public.students;
CREATE POLICY "students_delete_staff" ON public.students
  FOR DELETE USING (public.is_staff());

DROP POLICY IF EXISTS "enrollments_select_own_or_staff" ON public.student_enrollments;
CREATE POLICY "enrollments_select_own_or_staff" ON public.student_enrollments
  FOR SELECT USING (
    public.is_staff()
    OR EXISTS (
      SELECT 1 FROM public.students s
      WHERE s.student_id = student_enrollments.student_id
        AND lower(coalesce(s.email, '')) = lower(coalesce(auth.jwt() ->> 'email', ''))
    )
  );

DROP POLICY IF EXISTS "enrollments_insert_own_or_staff" ON public.student_enrollments;
CREATE POLICY "enrollments_insert_own_or_staff" ON public.student_enrollments
  FOR INSERT WITH CHECK (
    public.is_staff()
    OR EXISTS (
      SELECT 1 FROM public.students s
      WHERE s.student_id = student_enrollments.student_id
        AND lower(coalesce(s.email, '')) = lower(coalesce(auth.jwt() ->> 'email', ''))
    )
  );

DROP POLICY IF EXISTS "enrollments_delete_staff" ON public.student_enrollments;
CREATE POLICY "enrollments_delete_staff" ON public.student_enrollments
  FOR DELETE USING (public.is_staff());

-- 7. grade_records (staff full access; students only their own rows)
DROP POLICY IF EXISTS "grades_select_own_or_staff" ON public.grade_records;
CREATE POLICY "grades_select_own_or_staff" ON public.grade_records
  FOR SELECT USING (
    public.is_staff()
    OR EXISTS (
      SELECT 1 FROM public.students s
      WHERE s.student_id = grade_records.student_id
        AND lower(coalesce(s.email, '')) = lower(coalesce(auth.jwt() ->> 'email', ''))
    )
  );

DROP POLICY IF EXISTS "grades_write_own_or_staff" ON public.grade_records;
CREATE POLICY "grades_write_own_or_staff" ON public.grade_records
  FOR INSERT WITH CHECK (
    public.is_staff()
    OR EXISTS (
      SELECT 1 FROM public.students s
      WHERE s.student_id = grade_records.student_id
        AND lower(coalesce(s.email, '')) = lower(coalesce(auth.jwt() ->> 'email', ''))
    )
  );

DROP POLICY IF EXISTS "grades_update_own_or_staff" ON public.grade_records;
CREATE POLICY "grades_update_own_or_staff" ON public.grade_records
  FOR UPDATE USING (
    public.is_staff()
    OR EXISTS (
      SELECT 1 FROM public.students s
      WHERE s.student_id = grade_records.student_id
        AND lower(coalesce(s.email, '')) = lower(coalesce(auth.jwt() ->> 'email', ''))
    )
  ) WITH CHECK (
    public.is_staff()
    OR EXISTS (
      SELECT 1 FROM public.students s
      WHERE s.student_id = grade_records.student_id
        AND lower(coalesce(s.email, '')) = lower(coalesce(auth.jwt() ->> 'email', ''))
    )
  );

DROP POLICY IF EXISTS "grades_delete_staff" ON public.grade_records;
CREATE POLICY "grades_delete_staff" ON public.grade_records
  FOR DELETE USING (public.is_staff());

-- 8. discussion_replies
DROP POLICY IF EXISTS "replies_select_auth" ON public.discussion_replies;
CREATE POLICY "replies_select_auth" ON public.discussion_replies
  FOR SELECT USING (auth.role() = 'authenticated');

DROP POLICY IF EXISTS "replies_insert_auth" ON public.discussion_replies;
CREATE POLICY "replies_insert_auth" ON public.discussion_replies
  FOR INSERT WITH CHECK (auth.role() = 'authenticated');

DROP POLICY IF EXISTS "replies_delete_own_or_staff" ON public.discussion_replies;
CREATE POLICY "replies_delete_own_or_staff" ON public.discussion_replies
  FOR DELETE USING (
    public.is_staff()
    OR EXISTS (
      SELECT 1 FROM public.students s
      WHERE s.student_id = discussion_replies.student_id
        AND lower(coalesce(s.email, '')) = lower(coalesce(auth.jwt() ->> 'email', ''))
    )
  );

-- 9. audit_logs (staff read, authenticated insert, admin delete)
DROP POLICY IF EXISTS "audit_select_staff" ON public.audit_logs;
CREATE POLICY "audit_select_staff" ON public.audit_logs
  FOR SELECT USING (public.is_staff());

DROP POLICY IF EXISTS "audit_insert_auth" ON public.audit_logs;
CREATE POLICY "audit_insert_auth" ON public.audit_logs
  FOR INSERT WITH CHECK (auth.role() = 'authenticated');

DROP POLICY IF EXISTS "audit_delete_admin" ON public.audit_logs;
CREATE POLICY "audit_delete_admin" ON public.audit_logs
  FOR DELETE USING (public.is_admin());

-- 10. Lock down lesson_attachments storage bucket (authenticated uploads/deletes only)
DROP POLICY IF EXISTS "Public Upload" ON storage.objects;
DROP POLICY IF EXISTS "Public Update/Delete" ON storage.objects;
DROP POLICY IF EXISTS "Auth Upload" ON storage.objects;
DROP POLICY IF EXISTS "Auth Update/Delete" ON storage.objects;

CREATE POLICY "Auth Upload" ON storage.objects
  FOR INSERT WITH CHECK (
    bucket_id = 'lesson_attachments' AND auth.role() = 'authenticated'
  );

CREATE POLICY "Auth Update/Delete" ON storage.objects
  FOR ALL USING (
    bucket_id = 'lesson_attachments' AND auth.role() = 'authenticated'
  ) WITH CHECK (
    bucket_id = 'lesson_attachments' AND auth.role() = 'authenticated'
  );
