-- 011_dual_sched_id_and_lec_lab_enrollment.sql
-- Adds separate LAB Sched ID on sections and LEC/LAB enrollment flags on student_enrollments.

ALTER TABLE public.sections
  ADD COLUMN IF NOT EXISTS lab_invite_code TEXT NOT NULL DEFAULT '';

ALTER TABLE public.student_enrollments
  ADD COLUMN IF NOT EXISTS has_lec BOOLEAN NOT NULL DEFAULT true,
  ADD COLUMN IF NOT EXISTS has_lab BOOLEAN NOT NULL DEFAULT true;

-- Allow students to update their own enrollment row when joining the second half (LEC + LAB) of a section.
DROP POLICY IF EXISTS "enrollments_update_own_or_staff" ON public.student_enrollments;
CREATE POLICY "enrollments_update_own_or_staff" ON public.student_enrollments
  FOR UPDATE USING (
    public.is_staff()
    OR EXISTS (
      SELECT 1 FROM public.students s
      WHERE s.student_id = student_enrollments.student_id
        AND lower(coalesce(s.email, '')) = lower(coalesce(auth.jwt() ->> 'email', ''))
    )
  )
  WITH CHECK (
    public.is_staff()
    OR EXISTS (
      SELECT 1 FROM public.students s
      WHERE s.student_id = student_enrollments.student_id
        AND lower(coalesce(s.email, '')) = lower(coalesce(auth.jwt() ->> 'email', ''))
    )
  );
