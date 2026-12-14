-- Migration 020: Track student last login timestamp and cumulative login duration.

ALTER TABLE students
  ADD COLUMN IF NOT EXISTS last_login_at TIMESTAMPTZ,
  ADD COLUMN IF NOT EXISTS total_login_seconds BIGINT NOT NULL DEFAULT 0;

CREATE OR REPLACE FUNCTION record_student_session_seconds(
  p_student_id TEXT,
  p_delta_seconds BIGINT,
  p_update_last_login BOOLEAN DEFAULT FALSE
) RETURNS VOID
LANGUAGE sql
SECURITY DEFINER
SET search_path = public
AS $$
  UPDATE students
  SET
    total_login_seconds = COALESCE(total_login_seconds, 0) + GREATEST(p_delta_seconds, 0),
    last_login_at = CASE WHEN p_update_last_login THEN NOW() ELSE last_login_at END
  WHERE student_id = p_student_id;
$$;

GRANT EXECUTE ON FUNCTION record_student_session_seconds(TEXT, BIGINT, BOOLEAN) TO anon, authenticated;
