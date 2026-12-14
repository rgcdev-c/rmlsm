-- Migration 021: Versioned Course Syllabus table matching the GRC CCS official template.

CREATE TABLE IF NOT EXISTS public.course_syllabi (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  subject_code TEXT NOT NULL,
  course_id TEXT,
  version_number INT NOT NULL,
  data JSONB NOT NULL,
  change_note TEXT NOT NULL DEFAULT '',
  updated_by TEXT NOT NULL DEFAULT '',
  updated_by_role TEXT NOT NULL DEFAULT 'program_head',
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  UNIQUE(subject_code, version_number)
);

CREATE INDEX IF NOT EXISTS idx_course_syllabi_subject
  ON public.course_syllabi (subject_code, version_number DESC);

ALTER TABLE public.course_syllabi ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "course_syllabi_select_authenticated" ON public.course_syllabi;
CREATE POLICY "course_syllabi_select_authenticated"
  ON public.course_syllabi
  FOR SELECT
  TO authenticated
  USING (true);

DROP POLICY IF EXISTS "course_syllabi_write_staff" ON public.course_syllabi;
CREATE POLICY "course_syllabi_write_staff"
  ON public.course_syllabi
  FOR ALL
  TO authenticated
  USING (public.is_staff())
  WITH CHECK (public.is_staff());
