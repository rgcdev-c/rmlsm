-- GradeCraft migration 008
-- Adds the columns and tables required by the completed feature set:
--   * activity instructions, online-submission flag, draft/publish state, type
--   * per-course student grade visibility
--   * before/after values and change source on the audit trail
--   * the editable equivalent-grade (transmutation) table
--
-- Safe to run more than once: every statement is guarded.

-- 1. Activities ------------------------------------------------------------
ALTER TABLE activities
    ADD COLUMN IF NOT EXISTS instructions TEXT DEFAULT '',
    ADD COLUMN IF NOT EXISTS allow_online_submission BOOLEAN DEFAULT FALSE,
    ADD COLUMN IF NOT EXISTS is_published BOOLEAN DEFAULT TRUE,
    ADD COLUMN IF NOT EXISTS activity_type TEXT DEFAULT '';

-- Existing rows predate the draft workflow and are all live work.
UPDATE activities SET is_published = TRUE WHERE is_published IS NULL;

-- 2. Courses ---------------------------------------------------------------
ALTER TABLE courses
    ADD COLUMN IF NOT EXISTS show_grades_to_students BOOLEAN DEFAULT TRUE;

UPDATE courses SET show_grades_to_students = TRUE WHERE show_grades_to_students IS NULL;

-- 3. Audit trail -----------------------------------------------------------
ALTER TABLE audit_logs
    ADD COLUMN IF NOT EXISTS previous_value TEXT DEFAULT '',
    ADD COLUMN IF NOT EXISTS new_value      TEXT DEFAULT '',
    ADD COLUMN IF NOT EXISTS source_id      TEXT DEFAULT '',
    ADD COLUMN IF NOT EXISTS source_label   TEXT DEFAULT '',
    ADD COLUMN IF NOT EXISTS target_student TEXT DEFAULT '';

-- 4. Equivalent grade / remarks transmutation table ------------------------
CREATE TABLE IF NOT EXISTS equivalent_grade_rules (
    id             BIGSERIAL PRIMARY KEY,
    min_percentage DOUBLE PRECISION NOT NULL,
    max_percentage DOUBLE PRECISION NOT NULL,
    numeric_grade  DOUBLE PRECISION NOT NULL,
    remarks        TEXT NOT NULL DEFAULT ''
);

-- Seed the standard institutional scale only when the table is still empty,
-- so a teacher's customised bands are never overwritten by a re-run.
INSERT INTO equivalent_grade_rules (min_percentage, max_percentage, numeric_grade, remarks)
SELECT * FROM (VALUES
    (97.5, 100.0, 1.00, 'PASSED'),
    (94.5,  97.49, 1.25, 'PASSED'),
    (91.5,  94.49, 1.50, 'PASSED'),
    (88.5,  91.49, 1.75, 'PASSED'),
    (85.5,  88.49, 2.00, 'PASSED'),
    (81.5,  85.49, 2.25, 'PASSED'),
    (77.5,  81.49, 2.50, 'PASSED'),
    (74.5,  77.49, 2.75, 'PASSED'),
    (70.0,  74.49, 3.00, 'PASSED'),
    (0.0,   69.99, 5.00, 'FAILED')
) AS seed(min_percentage, max_percentage, numeric_grade, remarks)
WHERE NOT EXISTS (SELECT 1 FROM equivalent_grade_rules);

-- 5. Grading categories ----------------------------------------------------
-- One row per (name, period). The app upserts on this pair, so enforce it.
CREATE UNIQUE INDEX IF NOT EXISTS idx_grading_categories_name_period
    ON grading_categories (name, period);

-- 6. Data correction -------------------------------------------------------
-- Activities created before the mapping fix could be filed under the wrong
-- examination category (Final and Prelim exams were both written as
-- 'Midterm Exam'). Repair rows whose title makes the intent unambiguous.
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
