-- =============================================
-- Migration: Create lessons, announcements, and discussion_replies tables
-- =============================================

-- 1. LESSONS TABLE
CREATE TABLE IF NOT EXISTS public.lessons (
  id TEXT PRIMARY KEY,
  title TEXT NOT NULL,
  description TEXT NOT NULL DEFAULT '',
  duration TEXT NOT NULL DEFAULT '',
  resources TEXT[] DEFAULT '{}',
  is_completed BOOLEAN DEFAULT FALSE,
  learning_objectives TEXT DEFAULT '',
  discussion_prompt TEXT DEFAULT '',
  related_activity_id TEXT DEFAULT NULL,
  section_id TEXT DEFAULT '',
  course_id TEXT DEFAULT '',
  created_at TIMESTAMPTZ DEFAULT NOW()
);

ALTER TABLE public.lessons ENABLE ROW LEVEL SECURITY;

CREATE POLICY "Allow full access to lessons"
  ON public.lessons
  FOR ALL
  USING (true)
  WITH CHECK (true);

-- 2. ANNOUNCEMENTS TABLE
CREATE TABLE IF NOT EXISTS public.announcements (
  id TEXT PRIMARY KEY,
  title TEXT NOT NULL DEFAULT '',
  content TEXT NOT NULL DEFAULT '',
  created_at TEXT DEFAULT '',
  category TEXT DEFAULT 'General',
  section_id TEXT DEFAULT '',
  course_id TEXT DEFAULT ''
);

ALTER TABLE public.announcements ENABLE ROW LEVEL SECURITY;

CREATE POLICY "Allow full access to announcements"
  ON public.announcements
  FOR ALL
  USING (true)
  WITH CHECK (true);

-- 3. DISCUSSION REPLIES TABLE
CREATE TABLE IF NOT EXISTS public.discussion_replies (
  id TEXT PRIMARY KEY,
  lesson_id TEXT DEFAULT '',
  student_id TEXT DEFAULT '',
  student_name TEXT DEFAULT '',
  content TEXT DEFAULT '',
  created_at TEXT DEFAULT ''
);

ALTER TABLE public.discussion_replies ENABLE ROW LEVEL SECURITY;

CREATE POLICY "Allow full access to discussion_replies"
  ON public.discussion_replies
  FOR ALL
  USING (true)
  WITH CHECK (true);
