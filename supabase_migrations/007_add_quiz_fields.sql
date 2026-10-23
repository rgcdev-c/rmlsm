-- Add quiz questions JSONB column to activities and answers JSONB column to grade_records
ALTER TABLE activities ADD COLUMN IF NOT EXISTS questions JSONB DEFAULT '[]'::jsonb;
ALTER TABLE grade_records ADD COLUMN IF NOT EXISTS answers JSONB DEFAULT '[]'::jsonb;
