-- GradeCraft migration 009 — alignment with GRADESHEET TEMPLATE.xlsx
--
--   * attendance sessions are tagged with the grading period they count toward,
--     so each sheet gets its own AT column and HPS (11 midterm / 5 final in the
--     sample workbook)
--   * institution-wide computation settings (the "+50" transmutation base and
--     the MTG/TFG split) become editable and persisted
--   * the equivalent-grade table is replaced with the scale on the GF sheet,
--     where passing starts at 75 and remarks are descriptive
--   * grading categories are reseeded to the GF sheet weights, adding Projects
--
-- Safe to run more than once.

-- 1. Attendance sessions belong to a grading period --------------------------
ALTER TABLE attendance_sessions
    ADD COLUMN IF NOT EXISTS period TEXT NOT NULL DEFAULT 'midterm';

-- 2. Institution-wide computation settings -----------------------------------
CREATE TABLE IF NOT EXISTS app_settings (
    key   TEXT PRIMARY KEY,
    value TEXT NOT NULL
);

INSERT INTO app_settings (key, value) VALUES
    ('transmutation_base', '50'),
    ('midterm_share', '0.5')
ON CONFLICT (key) DO NOTHING;

-- 3. Equivalent grade scale from the GF sheet --------------------------------
-- The previous seed used a 70% passing mark and PASSED/FAILED only. The
-- template passes at 75 and carries descriptive remarks.
DELETE FROM equivalent_grade_rules
 WHERE remarks IN ('PASSED', 'FAILED')
   AND NOT EXISTS (
        SELECT 1 FROM equivalent_grade_rules WHERE remarks = 'W. DISTINCTION'
   );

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

-- 4. Grading category weights from the GF sheet ------------------------------
--    Class standing .65  =  Quiz .30 + Recitation .10 + Assignment .20
--                           + Project .00 + Attendance .05
--    Midterm sheet       =  class standing + Prelim .10 + Midterm .25
--    Final sheet         =  class standing + Final Exam .35
INSERT INTO grading_categories (name, weight, period) VALUES
    ('Quizzes',      0.30, 'midterm'),
    ('Recitations',  0.10, 'midterm'),
    ('Assignments',  0.20, 'midterm'),
    ('Projects',     0.00, 'midterm'),
    ('Attendance',   0.05, 'midterm'),
    ('Prelim Exam',  0.10, 'midterm'),
    ('Midterm Exam', 0.25, 'midterm'),
    ('Quizzes',      0.30, 'finalPeriod'),
    ('Recitations',  0.10, 'finalPeriod'),
    ('Assignments',  0.20, 'finalPeriod'),
    ('Projects',     0.00, 'finalPeriod'),
    ('Attendance',   0.05, 'finalPeriod'),
    ('Final Exam',   0.35, 'finalPeriod')
ON CONFLICT (name, period) DO UPDATE SET weight = EXCLUDED.weight;

-- 5. Retire the old fixed-HPS attendance activity ----------------------------
-- Its HPS is now the number of sessions held, and its id carries the period.
-- Scores are rebuilt from the register the next time attendance is synced.
DELETE FROM grade_records
 WHERE activity_id IN (SELECT id FROM activities WHERE id LIKE 'att!_%' ESCAPE '!'
                         AND id NOT LIKE '%!_midterm' ESCAPE '!'
                         AND id NOT LIKE '%!_finalPeriod' ESCAPE '!');
DELETE FROM activities
 WHERE id LIKE 'att!_%' ESCAPE '!'
   AND id NOT LIKE '%!_midterm' ESCAPE '!'
   AND id NOT LIKE '%!_finalPeriod' ESCAPE '!';
