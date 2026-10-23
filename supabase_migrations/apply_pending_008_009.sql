-- GradeCraft — bring a 007-era database up to 009 in one paste.
--
-- Verified against the live database on 2026-08-16: every column and table
-- below was missing, which is why grade bands, formula settings, the audit
-- trail, draft/publish state and per-course grade visibility all failed to
-- persist while the category weights loaded fine.
--
-- Safe to run more than once — every statement is guarded.
--
-- ONE DELIBERATE OMISSION: migration 009 reseeds grading_categories with
-- "ON CONFLICT (name, period) DO UPDATE SET weight = EXCLUDED.weight", which
-- would overwrite the weights already saved in this database
--   (midterm QUIZ 45 / RECITATION 0 / ASSIGNMENT 15, final 35 / 10 / 15)
-- with the stock 30 / 10 / 20. That block is reproduced, commented out, at the
-- bottom of this file. Leave it commented unless you want the stock template.

-- ===========================================================================
-- Migration 008 — activity workflow, audit values, transmutation table
-- ===========================================================================

-- 1. Activities --------------------------------------------------------------
ALTER TABLE activities
    ADD COLUMN IF NOT EXISTS instructions TEXT DEFAULT '',
    ADD COLUMN IF NOT EXISTS allow_online_submission BOOLEAN DEFAULT FALSE,
    ADD COLUMN IF NOT EXISTS is_published BOOLEAN DEFAULT TRUE,
    ADD COLUMN IF NOT EXISTS activity_type TEXT DEFAULT '';

-- Existing rows predate the draft workflow and are all live work.
UPDATE activities SET is_published = TRUE WHERE is_published IS NULL;

-- 2. Courses -----------------------------------------------------------------
ALTER TABLE courses
    ADD COLUMN IF NOT EXISTS show_grades_to_students BOOLEAN DEFAULT TRUE;

UPDATE courses SET show_grades_to_students = TRUE WHERE show_grades_to_students IS NULL;

-- 3. Audit trail -------------------------------------------------------------
-- Without these the app logs "Could not find the 'new_value' column" and every
-- audit entry is silently dropped.
ALTER TABLE audit_logs
    ADD COLUMN IF NOT EXISTS previous_value TEXT DEFAULT '',
    ADD COLUMN IF NOT EXISTS new_value      TEXT DEFAULT '',
    ADD COLUMN IF NOT EXISTS source_id      TEXT DEFAULT '',
    ADD COLUMN IF NOT EXISTS source_label   TEXT DEFAULT '',
    ADD COLUMN IF NOT EXISTS target_student TEXT DEFAULT '';

-- 4. Equivalent grade / remarks transmutation table --------------------------
CREATE TABLE IF NOT EXISTS equivalent_grade_rules (
    id             BIGSERIAL PRIMARY KEY,
    min_percentage DOUBLE PRECISION NOT NULL,
    max_percentage DOUBLE PRECISION NOT NULL,
    numeric_grade  DOUBLE PRECISION NOT NULL,
    remarks        TEXT NOT NULL DEFAULT ''
);

-- 4b. Access policy for that table -------------------------------------------
-- 008 omits this. Without it RLS is active with no policy, so the app reads an
-- empty array and every write fails with 42501. Convention comes from 003.
ALTER TABLE public.equivalent_grade_rules ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "Allow full access to equivalent_grade_rules"
    ON public.equivalent_grade_rules;

CREATE POLICY "Allow full access to equivalent_grade_rules"
    ON public.equivalent_grade_rules
    FOR ALL
    USING (true)
    WITH CHECK (true);

-- 5. Grading categories ------------------------------------------------------
-- One row per (name, period). The app upserts on this pair, so enforce it.
CREATE UNIQUE INDEX IF NOT EXISTS idx_grading_categories_name_period
    ON grading_categories (name, period);

-- 6. Data correction ---------------------------------------------------------
-- Activities filed under the wrong examination category before the mapping fix.
UPDATE activities
   SET category_name = 'Final Exam', period = 'finalPeriod'
 WHERE category_name = 'Midterm Exam'
   AND title ILIKE '%final exam%';

UPDATE activities
   SET category_name = 'Prelim Exam', period = 'midterm'
 WHERE category_name = 'Midterm Exam'
   AND title ILIKE '%prelim exam%';

-- Prelim work is a column of the Midterm sheet, never a sheet of its own.
UPDATE activities SET period = 'midterm' WHERE period = 'prelim';

-- ===========================================================================
-- Migration 009 — alignment with GRADESHEET TEMPLATE.xlsx
-- ===========================================================================

-- 1. Attendance sessions belong to a grading period --------------------------
ALTER TABLE attendance_sessions
    ADD COLUMN IF NOT EXISTS period TEXT NOT NULL DEFAULT 'midterm';

-- 2. Institution-wide computation settings -----------------------------------
-- The transmutation base ("+50" in raw/HPS*50+50) and the MTG/FTG split.
CREATE TABLE IF NOT EXISTS app_settings (
    key   TEXT PRIMARY KEY,
    value TEXT NOT NULL
);

-- 009 omits the policy here too, with the same consequence.
ALTER TABLE public.app_settings ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "Allow full access to app_settings" ON public.app_settings;

CREATE POLICY "Allow full access to app_settings"
    ON public.app_settings
    FOR ALL
    USING (true)
    WITH CHECK (true);

INSERT INTO app_settings (key, value) VALUES
    ('transmutation_base', '50'),
    ('midterm_share', '0.5')
ON CONFLICT (key) DO NOTHING;

-- 3. Equivalent grade scale from the GF sheet --------------------------------
-- Passing starts at 75 with descriptive remarks, matching the workbook. Seeded
-- only while the table is empty, so customised bands are never overwritten.
INSERT INTO equivalent_grade_rules (min_percentage, max_percentage, numeric_grade, remarks)
SELECT * FROM (VALUES
    (99.0, 100.00, 1.00, 'EXCELLENT'),
    (96.0,  98.99, 1.25, 'H. DISTINCTION'),
    (93.0,  95.99, 1.50, 'W. DISTINCTION'),
    (90.0,  92.99, 1.75, 'V. GOOD'),
    (87.0,  89.99, 2.00, 'GOOD'),
    (84.0,  86.99, 2.25, 'V. SATISFACTORY'),
    (81.0,  83.99, 2.50, 'SATISFACTORY'),
    (78.0,  80.99, 2.75, 'FAIR'),
    (75.0,  77.99, 3.00, 'PASSED'),
    (0.0,   74.99, 5.00, 'FAILED')
) AS seed(min_percentage, max_percentage, numeric_grade, remarks)
WHERE NOT EXISTS (SELECT 1 FROM equivalent_grade_rules);

-- 4. Retire the old fixed-HPS attendance activity ----------------------------
-- Attendance HPS is now the number of sessions held and the id carries the
-- period. A no-op on this database (the activities table is empty).
DELETE FROM grade_records
 WHERE activity_id IN (SELECT id FROM activities WHERE id LIKE 'att!_%' ESCAPE '!'
                         AND id NOT LIKE '%!_midterm' ESCAPE '!'
                         AND id NOT LIKE '%!_finalPeriod' ESCAPE '!');
DELETE FROM activities
 WHERE id LIKE 'att!_%' ESCAPE '!'
   AND id NOT LIKE '%!_midterm' ESCAPE '!'
   AND id NOT LIKE '%!_finalPeriod' ESCAPE '!';

-- ===========================================================================
-- Verification — run this after the statements above
-- ===========================================================================
SELECT 'equivalent_grade_rules' AS object, COUNT(*)::text AS rows FROM equivalent_grade_rules
UNION ALL
SELECT 'app_settings',           COUNT(*)::text FROM app_settings
UNION ALL
SELECT 'grading_categories',     COUNT(*)::text FROM grading_categories;

-- ===========================================================================
-- OMITTED from migration 009 — would overwrite the weights saved here.
-- Uncomment only to reset every category to the stock template.
-- ===========================================================================
-- INSERT INTO grading_categories (name, weight, period) VALUES
--     ('Quizzes',      0.30, 'midterm'),
--     ('Recitations',  0.10, 'midterm'),
--     ('Assignments',  0.20, 'midterm'),
--     ('Projects',     0.00, 'midterm'),
--     ('Attendance',   0.05, 'midterm'),
--     ('Prelim Exam',  0.10, 'midterm'),
--     ('Midterm Exam', 0.25, 'midterm'),
--     ('Quizzes',      0.30, 'finalPeriod'),
--     ('Recitations',  0.10, 'finalPeriod'),
--     ('Assignments',  0.20, 'finalPeriod'),
--     ('Projects',     0.00, 'finalPeriod'),
--     ('Attendance',   0.05, 'finalPeriod'),
--     ('Final Exam',   0.35, 'finalPeriod')
-- ON CONFLICT (name, period) DO UPDATE SET weight = EXCLUDED.weight;

-- To add only the missing PROJECT row at 0% without touching any saved weight:
-- INSERT INTO grading_categories (name, weight, period) VALUES
--     ('Projects', 0.00, 'midterm'),
--     ('Projects', 0.00, 'finalPeriod')
-- ON CONFLICT (name, period) DO NOTHING;
