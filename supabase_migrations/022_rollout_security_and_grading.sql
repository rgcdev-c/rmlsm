-- Migration 022: Department Rollout Security, LEC/LAB Attendance, Roster Claim Binding & Cleanup
-- Safe to run multiple times (idempotent).

-- 1. Separate LEC vs LAB Attendance & Section Join-Code Lock
ALTER TABLE public.attendance_sessions
  ADD COLUMN IF NOT EXISTS is_lab BOOLEAN NOT NULL DEFAULT FALSE;

ALTER TABLE public.sections
  ADD COLUMN IF NOT EXISTS join_locked BOOLEAN NOT NULL DEFAULT FALSE;

-- 2. Cleanup dead Discussions table (P3.3)
DROP TABLE IF EXISTS public.discussion_replies CASCADE;

-- 3. Helper: resolve the authenticated caller's student_id (NULL if not a linked student)
CREATE OR REPLACE FUNCTION public.current_student_id()
RETURNS TEXT
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT s.student_id
  FROM public.students s
  WHERE lower(coalesce(s.email, '')) = lower(coalesce(auth.jwt() ->> 'email', ''))
    AND coalesce(s.email, '') <> ''
  LIMIT 1;
$$;

-- 4. First-claim Student ID binding: prevent hijacking another student's claimed ID (P2.3)
DROP POLICY IF EXISTS "students_insert_self_or_staff" ON public.students;
CREATE POLICY "students_insert_self_or_staff" ON public.students
  FOR INSERT WITH CHECK (
    public.is_staff()
    OR (
      lower(coalesce(email, '')) = lower(coalesce(auth.jwt() ->> 'email', ''))
      AND NOT EXISTS (
        SELECT 1 FROM public.students existing
        WHERE existing.student_id = students.student_id
          AND coalesce(existing.email, '') <> ''
          AND lower(existing.email) <> lower(coalesce(auth.jwt() ->> 'email', ''))
      )
    )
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

CREATE OR REPLACE FUNCTION public.claim_student_profile(
  p_student_id TEXT,
  p_first_name TEXT,
  p_last_name TEXT,
  p_formatted_name TEXT,
  p_section_id TEXT DEFAULT NULL
) RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_email TEXT := lower(trim(coalesce(auth.jwt() ->> 'email', '')));
  v_existing public.students%ROWTYPE;
  v_sec TEXT := nullif(trim(coalesce(p_section_id, '')), '');
BEGIN
  IF v_email = '' THEN
    RAISE EXCEPTION 'Authentication required.';
  END IF;

  SELECT * INTO v_existing
  FROM public.students
  WHERE lower(student_id) = lower(trim(p_student_id))
  LIMIT 1;

  IF FOUND THEN
    IF coalesce(trim(v_existing.email), '') <> '' AND lower(trim(v_existing.email)) <> v_email THEN
      RAISE EXCEPTION 'Student ID % is already linked to another Google account. Ask your professor or Admin to reset it.', p_student_id;
    END IF;

    UPDATE public.students
    SET
      email = v_email,
      first_name = CASE WHEN trim(coalesce(p_first_name, '')) <> '' THEN trim(p_first_name) ELSE first_name END,
      last_name = CASE WHEN trim(coalesce(p_last_name, '')) <> '' THEN trim(p_last_name) ELSE last_name END,
      name = CASE WHEN trim(coalesce(p_formatted_name, '')) <> '' THEN trim(p_formatted_name) ELSE name END,
      section_id = COALESCE(section_id, v_sec)
    WHERE student_id = v_existing.student_id
    RETURNING * INTO v_existing;
  ELSE
    INSERT INTO public.students (student_id, name, first_name, last_name, email, section_id)
    VALUES (trim(p_student_id), trim(p_formatted_name), trim(p_first_name), trim(p_last_name), v_email, v_sec)
    RETURNING * INTO v_existing;
  END IF;

  RETURN to_jsonb(v_existing);
END;
$$;

GRANT EXECUTE ON FUNCTION public.claim_student_profile(TEXT, TEXT, TEXT, TEXT, TEXT) TO authenticated;

-- 5. P0.1: Restrict direct SELECT on activities to staff; serve sanitized activities to students via RPC
DROP POLICY IF EXISTS "activities_select_auth" ON public.activities;
DROP POLICY IF EXISTS "activities_select_staff" ON public.activities;
CREATE POLICY "activities_select_staff" ON public.activities
  FOR SELECT USING (public.is_staff());

CREATE OR REPLACE FUNCTION public.get_student_activities(
  p_section_id TEXT DEFAULT NULL
) RETURNS SETOF public.activities
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_student_id TEXT := public.current_student_id();
  r public.activities%ROWTYPE;
  v_until TIMESTAMPTZ;
  v_publish_at TIMESTAMPTZ;
  v_reveal_key BOOLEAN;
  v_sanitized_qs JSONB;
BEGIN
  IF public.is_staff() THEN
    RETURN QUERY
      SELECT * FROM public.activities a
      WHERE (p_section_id IS NULL OR p_section_id = '' OR a.section_id = p_section_id);
    RETURN;
  END IF;

  IF v_student_id IS NULL THEN
    RETURN;
  END IF;

  FOR r IN
    SELECT a.*
    FROM public.activities a
    WHERE a.is_published = TRUE
      AND (p_section_id IS NULL OR p_section_id = '' OR a.section_id = p_section_id)
      AND (
        EXISTS (
          SELECT 1 FROM public.student_enrollments se
          WHERE se.student_id = v_student_id AND se.section_id = a.section_id
        )
        OR EXISTS (
          SELECT 1 FROM public.students s
          WHERE s.student_id = v_student_id AND s.section_id = a.section_id
        )
      )
  LOOP
    -- Hide activities scheduled for a future publishAt timestamp
    v_publish_at := NULL;
    IF jsonb_typeof(r.questions) = 'object' AND coalesce(r.questions ->> 'publishAt', '') <> '' THEN
      BEGIN
        v_publish_at := (r.questions ->> 'publishAt')::timestamptz;
      EXCEPTION WHEN OTHERS THEN
        v_publish_at := NULL;
      END;
    END IF;
    IF v_publish_at IS NOT NULL AND v_publish_at > NOW() THEN
      CONTINUE;
    END IF;

    -- Reveal correctAnswer & explanation only after the quiz's `until` cutoff has passed
    v_until := NULL;
    IF jsonb_typeof(r.questions) = 'object' AND coalesce(r.questions ->> 'until', '') <> '' THEN
      BEGIN
        v_until := (r.questions ->> 'until')::timestamptz;
      EXCEPTION WHEN OTHERS THEN
        v_until := NULL;
      END;
    END IF;
    v_reveal_key := (v_until IS NOT NULL AND v_until <= NOW());

    IF NOT v_reveal_key AND r.questions IS NOT NULL THEN
      IF jsonb_typeof(r.questions) = 'object' AND jsonb_typeof(r.questions -> 'quizQuestions') = 'array' THEN
        SELECT coalesce(
          jsonb_agg(
            (q - 'correctAnswer' - 'explanation')
            || jsonb_build_object('correctAnswer', '', 'explanation', '')
          ),
          '[]'::jsonb
        )
        INTO v_sanitized_qs
        FROM jsonb_array_elements(r.questions -> 'quizQuestions') AS q;

        r.questions := jsonb_set(r.questions, '{quizQuestions}', v_sanitized_qs);
      ELSIF jsonb_typeof(r.questions) = 'array' THEN
        SELECT coalesce(
          jsonb_agg(
            (q - 'correctAnswer' - 'explanation')
            || jsonb_build_object('correctAnswer', '', 'explanation', '')
          ),
          '[]'::jsonb
        )
        INTO v_sanitized_qs
        FROM jsonb_array_elements(r.questions) AS q;

        r.questions := v_sanitized_qs;
      END IF;
    END IF;

    RETURN NEXT r;
  END LOOP;
END;
$$;

GRANT EXECUTE ON FUNCTION public.get_student_activities(TEXT) TO authenticated;

-- 6. P0.1: Block direct student writes to grade_records; route through server-validated RPCs
DROP POLICY IF EXISTS "grades_write_own_or_staff" ON public.grade_records;
DROP POLICY IF EXISTS "grades_update_own_or_staff" ON public.grade_records;
DROP POLICY IF EXISTS "grades_write_staff" ON public.grade_records;
CREATE POLICY "grades_write_staff" ON public.grade_records
  FOR ALL USING (public.is_staff()) WITH CHECK (public.is_staff());

-- Server-side objective question grader matching QuizQuestion.gradeAnswer in Dart
CREATE OR REPLACE FUNCTION public.grade_quiz_question(
  p_question JSONB,
  p_raw_answer TEXT
) RETURNS JSONB
LANGUAGE plpgsql
IMMUTABLE
AS $$
DECLARE
  v_type TEXT := coalesce(p_question ->> 'type', 'multiple_choice');
  v_points NUMERIC := coalesce((p_question ->> 'points')::numeric, 1.0);
  v_correct TEXT := trim(coalesce(p_question ->> 'correctAnswer', ''));
  v_ans TEXT := trim(coalesce(p_raw_answer, ''));
  v_expected TEXT[];
  v_chosen TEXT[];
  v_pair TEXT;
  v_idx INT;
  v_left TEXT;
  v_right TEXT;
  v_total_pairs INT := 0;
  v_matched INT := 0;
  v_entry TEXT;
  v_student_map JSONB := '{}'::jsonb;
  v_earned NUMERIC := 0;
BEGIN
  IF v_type IN ('essay', 'file_upload') THEN
    RETURN jsonb_build_object('score', 0, 'isGraded', false);
  END IF;

  IF v_type = 'multiple_select' THEN
    SELECT coalesce(array_agg(DISTINCT lower(trim(x))) FILTER (WHERE trim(x) <> ''), ARRAY[]::TEXT[])
      INTO v_expected FROM unnest(string_to_array(v_correct, '||')) AS x;
    SELECT coalesce(array_agg(DISTINCT lower(trim(x))) FILTER (WHERE trim(x) <> ''), ARRAY[]::TEXT[])
      INTO v_chosen FROM unnest(string_to_array(v_ans, '||')) AS x;
    IF cardinality(v_expected) > 0
       AND cardinality(v_expected) = cardinality(v_chosen)
       AND v_expected @> v_chosen THEN
      v_earned := v_points;
    END IF;
    RETURN jsonb_build_object('score', v_earned, 'isGraded', true);

  ELSIF v_type = 'fill_blank' THEN
    SELECT coalesce(array_agg(DISTINCT lower(trim(x))) FILTER (WHERE trim(x) <> ''), ARRAY[]::TEXT[])
      INTO v_expected FROM unnest(string_to_array(v_correct, '|')) AS x;
    IF lower(v_ans) = ANY(v_expected) THEN
      v_earned := v_points;
    END IF;
    RETURN jsonb_build_object('score', v_earned, 'isGraded', true);

  ELSIF v_type = 'matching' THEN
    FOR v_entry IN SELECT unnest(string_to_array(v_ans, '||')) LOOP
      v_idx := strpos(v_entry, '=>');
      IF v_idx > 0 THEN
        v_left := lower(trim(substr(v_entry, 1, v_idx - 1)));
        v_right := lower(trim(substr(v_entry, v_idx + 2)));
        v_student_map := v_student_map || jsonb_build_object(v_left, v_right);
      END IF;
    END LOOP;

    IF jsonb_typeof(p_question -> 'options') = 'array' THEN
      FOR v_pair IN SELECT jsonb_array_elements_text(p_question -> 'options') LOOP
        v_idx := strpos(v_pair, '=>');
        IF v_idx > 0 THEN
          v_total_pairs := v_total_pairs + 1;
          v_left := lower(trim(substr(v_pair, 1, v_idx - 1)));
          v_right := lower(trim(substr(v_pair, v_idx + 2)));
          IF coalesce(v_student_map ->> v_left, '') = v_right THEN
            v_matched := v_matched + 1;
          END IF;
        END IF;
      END LOOP;
    END IF;

    IF v_total_pairs > 0 THEN
      v_earned := round((v_matched::numeric / v_total_pairs::numeric) * v_points, 2);
    END IF;
    RETURN jsonb_build_object('score', v_earned, 'isGraded', true);

  ELSIF v_type = 'enumeration' THEN
    IF jsonb_typeof(p_question -> 'options') = 'array' THEN
      SELECT coalesce(array_agg(DISTINCT lower(trim(x))) FILTER (WHERE trim(x) <> ''), ARRAY[]::TEXT[])
        INTO v_expected FROM jsonb_array_elements_text(p_question -> 'options') AS x;
    ELSE
      v_expected := ARRAY[]::TEXT[];
    END IF;
    IF cardinality(v_expected) = 0 THEN
      RETURN jsonb_build_object('score', 0, 'isGraded', true);
    END IF;
    SELECT coalesce(array_agg(DISTINCT lower(trim(x))) FILTER (WHERE trim(x) <> ''), ARRAY[]::TEXT[])
      INTO v_chosen FROM regexp_split_to_table(v_ans, '[\n,|]+') AS x;
    SELECT count(*) INTO v_matched
      FROM unnest(v_chosen) AS c WHERE c = ANY(v_expected);
    v_earned := round((v_matched::numeric / cardinality(v_expected)::numeric) * v_points, 2);
    RETURN jsonb_build_object('score', v_earned, 'isGraded', true);

  ELSE
    IF v_ans <> '' AND lower(v_ans) = lower(v_correct) THEN
      v_earned := v_points;
    END IF;
    RETURN jsonb_build_object('score', v_earned, 'isGraded', true);
  END IF;
END;
$$;

CREATE OR REPLACE FUNCTION public.submit_student_quiz(
  p_activity_id TEXT,
  p_responses JSONB
) RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_student_id TEXT := public.current_student_id();
  v_act public.activities%ROWTYPE;
  v_questions JSONB;
  v_q JSONB;
  v_qid TEXT;
  v_ans TEXT;
  v_graded JSONB;
  v_total NUMERIC := 0;
  v_answers JSONB := '[]'::jsonb;
  v_existing_comments JSONB := '[]'::jsonb;
  v_existing public.grade_records%ROWTYPE;
  v_open TIMESTAMPTZ;
  v_until TIMESTAMPTZ;
  v_now TIMESTAMPTZ := NOW();
BEGIN
  IF v_student_id IS NULL THEN
    RAISE EXCEPTION 'Student profile not found for signed-in user.';
  END IF;

  SELECT * INTO v_act FROM public.activities WHERE id = p_activity_id;
  IF NOT FOUND OR NOT v_act.is_published THEN
    RAISE EXCEPTION 'Quiz not found or not available.';
  END IF;

  IF jsonb_typeof(v_act.questions) = 'object' THEN
    IF coalesce(v_act.questions ->> 'availableFrom', '') <> '' THEN
      v_open := (v_act.questions ->> 'availableFrom')::timestamptz;
      IF v_now < v_open THEN
        RAISE EXCEPTION 'This quiz is not open yet.';
      END IF;
    END IF;
    IF coalesce(v_act.questions ->> 'until', '') <> '' THEN
      v_until := (v_act.questions ->> 'until')::timestamptz;
      -- 60s grace buffer for timer auto-submit network latency
      IF v_now > (v_until + INTERVAL '60 seconds') THEN
        RAISE EXCEPTION 'The submission window for this quiz has closed.';
      END IF;
    END IF;
    v_questions := coalesce(v_act.questions -> 'quizQuestions', '[]'::jsonb);
  ELSE
    v_questions := coalesce(v_act.questions, '[]'::jsonb);
  END IF;

  SELECT * INTO v_existing
  FROM public.grade_records
  WHERE student_id = v_student_id AND activity_id = p_activity_id;

  IF FOUND THEN
    IF EXISTS (
      SELECT 1 FROM jsonb_array_elements(coalesce(v_existing.answers, '[]'::jsonb)) AS a
      WHERE coalesce(a ->> 'questionId', '') NOT IN ('__attachment__', '__turned_in__', '__comment__')
    ) THEN
      RAISE EXCEPTION 'You have already submitted an attempt for this quiz.';
    END IF;

    SELECT coalesce(jsonb_agg(a), '[]'::jsonb)
      INTO v_existing_comments
      FROM jsonb_array_elements(coalesce(v_existing.answers, '[]'::jsonb)) AS a
      WHERE a ->> 'questionId' = '__comment__';
  END IF;

  FOR v_q IN SELECT jsonb_array_elements(v_questions) LOOP
    v_qid := coalesce(v_q ->> 'id', '');
    v_ans := coalesce(p_responses ->> v_qid, '');
    v_graded := public.grade_quiz_question(v_q, v_ans);
    v_total := v_total + coalesce((v_graded ->> 'score')::numeric, 0);
    v_answers := v_answers || jsonb_build_array(
      jsonb_build_object(
        'questionId', v_qid,
        'answerText', trim(v_ans),
        'score', (v_graded ->> 'score')::numeric,
        'isGraded', (v_graded ->> 'isGraded')::boolean,
        'submittedAt', to_char(v_now AT TIME ZONE 'UTC', 'YYYY-MM-DD"T"HH24:MI:SS"Z"')
      )
    );
  END LOOP;

  v_answers := v_answers || v_existing_comments;

  INSERT INTO public.grade_records (student_id, activity_id, raw_score, remarks, answers)
  VALUES (v_student_id, p_activity_id, v_total, 'Submitted online', v_answers)
  ON CONFLICT (student_id, activity_id) DO UPDATE
    SET raw_score = EXCLUDED.raw_score,
        remarks = EXCLUDED.remarks,
        answers = EXCLUDED.answers;

  RETURN jsonb_build_object(
    'studentId', v_student_id,
    'activityId', p_activity_id,
    'rawScore', v_total,
    'remarks', 'Submitted online',
    'answers', v_answers
  );
END;
$$;

GRANT EXECUTE ON FUNCTION public.submit_student_quiz(TEXT, JSONB) TO authenticated;

-- P0.4: Student work turn-in / unsubmit RPC (allows late turn-in past due date until `until`, preserves comments & teacher score)
CREATE OR REPLACE FUNCTION public.submit_student_work(
  p_activity_id TEXT,
  p_attachments JSONB DEFAULT '[]'::jsonb,
  p_unsubmit BOOLEAN DEFAULT FALSE
) RETURNS VOID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_student_id TEXT := public.current_student_id();
  v_act public.activities%ROWTYPE;
  v_existing public.grade_records%ROWTYPE;
  v_has_existing BOOLEAN := FALSE;
  v_comments JSONB := '[]'::jsonb;
  v_new_answers JSONB := '[]'::jsonb;
  v_item TEXT;
  v_until TIMESTAMPTZ;
  v_open TIMESTAMPTZ;
  v_now TIMESTAMPTZ := NOW();
  v_iso TEXT := to_char(v_now AT TIME ZONE 'UTC', 'YYYY-MM-DD"T"HH24:MI:SS"Z"');
BEGIN
  IF v_student_id IS NULL THEN
    RAISE EXCEPTION 'Student profile not found.';
  END IF;

  SELECT * INTO v_act FROM public.activities WHERE id = p_activity_id;
  IF NOT FOUND OR NOT v_act.is_published OR NOT v_act.allow_online_submission THEN
    RAISE EXCEPTION 'Online submission is not enabled for this activity.';
  END IF;

  IF jsonb_typeof(v_act.questions) = 'object' THEN
    IF coalesce(v_act.questions ->> 'availableFrom', '') <> '' THEN
      v_open := (v_act.questions ->> 'availableFrom')::timestamptz;
      IF v_now < v_open THEN
        RAISE EXCEPTION 'This activity is not open yet.';
      END IF;
    END IF;
    IF coalesce(v_act.questions ->> 'until', '') <> '' THEN
      v_until := (v_act.questions ->> 'until')::timestamptz;
      IF v_now > v_until THEN
        RAISE EXCEPTION 'Submission cutoff has passed.';
      END IF;
    END IF;
  END IF;

  SELECT * INTO v_existing
  FROM public.grade_records
  WHERE student_id = v_student_id AND activity_id = p_activity_id;
  v_has_existing := FOUND;

  IF v_has_existing THEN
    SELECT coalesce(jsonb_agg(a), '[]'::jsonb)
      INTO v_comments
      FROM jsonb_array_elements(coalesce(v_existing.answers, '[]'::jsonb)) AS a
      WHERE a ->> 'questionId' = '__comment__';
  END IF;

  IF p_unsubmit THEN
    IF NOT v_has_existing THEN
      RETURN;
    END IF;
    IF coalesce(v_existing.raw_score, 0) = 0 AND coalesce(v_existing.remarks, '') = '' AND jsonb_array_length(v_comments) = 0 THEN
      DELETE FROM public.grade_records WHERE student_id = v_student_id AND activity_id = p_activity_id;
    ELSE
      UPDATE public.grade_records
      SET answers = v_comments
      WHERE student_id = v_student_id AND activity_id = p_activity_id;
    END IF;
    RETURN;
  END IF;

  IF jsonb_typeof(p_attachments) = 'array' AND jsonb_array_length(p_attachments) > 0 THEN
    FOR v_item IN SELECT jsonb_array_elements_text(p_attachments) LOOP
      v_new_answers := v_new_answers || jsonb_build_array(
        jsonb_build_object(
          'questionId', '__attachment__',
          'answerText', v_item,
          'isGraded', false,
          'submittedAt', v_iso
        )
      );
    END LOOP;
  ELSE
    v_new_answers := jsonb_build_array(
      jsonb_build_object(
        'questionId', '__turned_in__',
        'answerText', '',
        'isGraded', false,
        'submittedAt', v_iso
      )
    );
  END IF;

  v_new_answers := v_new_answers || v_comments;

  INSERT INTO public.grade_records (student_id, activity_id, raw_score, remarks, answers)
  VALUES (
    v_student_id,
    p_activity_id,
    CASE WHEN v_has_existing THEN v_existing.raw_score ELSE 0 END,
    CASE WHEN v_has_existing THEN v_existing.remarks ELSE '' END,
    v_new_answers
  )
  ON CONFLICT (student_id, activity_id) DO UPDATE
    SET answers = EXCLUDED.answers;
END;
$$;

GRANT EXECUTE ON FUNCTION public.submit_student_work(TEXT, JSONB, BOOLEAN) TO authenticated;

-- P2.4: Two-way private submission comment RPC (staff or owning student)
CREATE OR REPLACE FUNCTION public.append_submission_comment(
  p_student_id TEXT,
  p_activity_id TEXT,
  p_body TEXT,
  p_author_role TEXT,
  p_author_name TEXT
) RETURNS VOID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_caller_student TEXT := public.current_student_id();
  v_is_staff BOOLEAN := public.is_staff();
  v_comment JSONB;
  v_iso TEXT := to_char(NOW() AT TIME ZONE 'UTC', 'YYYY-MM-DD"T"HH24:MI:SS"Z"');
BEGIN
  IF trim(coalesce(p_body, '')) = '' THEN
    RETURN;
  END IF;
  IF NOT v_is_staff AND (v_caller_student IS NULL OR v_caller_student <> p_student_id) THEN
    RAISE EXCEPTION 'Not authorized to comment on this submission.';
  END IF;

  v_comment := jsonb_build_object(
    'questionId', '__comment__',
    'answerText', trim(p_body),
    'isGraded', false,
    'submittedAt', v_iso,
    'authorRole', CASE WHEN v_is_staff THEN coalesce(nullif(p_author_role, ''), 'teacher') ELSE 'student' END,
    'authorName', trim(coalesce(p_author_name, ''))
  );

  INSERT INTO public.grade_records (student_id, activity_id, raw_score, remarks, answers)
  VALUES (p_student_id, p_activity_id, 0, '', jsonb_build_array(v_comment))
  ON CONFLICT (student_id, activity_id) DO UPDATE
    SET answers = coalesce(public.grade_records.answers, '[]'::jsonb) || jsonb_build_array(v_comment);
END;
$$;

GRANT EXECUTE ON FUNCTION public.append_submission_comment(TEXT, TEXT, TEXT, TEXT, TEXT) TO authenticated;
