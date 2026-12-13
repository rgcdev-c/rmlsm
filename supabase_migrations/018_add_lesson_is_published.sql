-- Lesson draft visibility: unpublished lessons are hidden from students.
ALTER TABLE lessons ADD COLUMN IF NOT EXISTS is_published BOOLEAN DEFAULT TRUE;
