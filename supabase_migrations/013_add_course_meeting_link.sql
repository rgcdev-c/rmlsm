-- Teacher-pasted online class link (Google Meet, Zoom, ...).
ALTER TABLE courses ADD COLUMN IF NOT EXISTS meeting_link TEXT DEFAULT '';
