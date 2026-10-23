-- GradeCraft — access policies for the two tables added by 008 / 009.
--
-- Run this AFTER apply_pending_008_009.sql.
--
-- Migrations 008 and 009 create equivalent_grade_rules and app_settings but
-- never grant access to them, unlike migration 003 which pairs every new table
-- with "ENABLE ROW LEVEL SECURITY" plus a permissive policy. With RLS active
-- and no policy, PostgREST returns an empty array on read and 42501 on write,
-- so the app silently falls back to its built-in scale and settings.
--
-- Verified against the live database on 2026-08-16: an insert into app_settings
-- with the app's own publishable key returned
--   42501: new row violates row-level security policy for table "app_settings"
--
-- Safe to run more than once.

-- 1. Equivalent grade / remarks table ----------------------------------------
ALTER TABLE public.equivalent_grade_rules ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "Allow full access to equivalent_grade_rules"
    ON public.equivalent_grade_rules;

CREATE POLICY "Allow full access to equivalent_grade_rules"
    ON public.equivalent_grade_rules
    FOR ALL
    USING (true)
    WITH CHECK (true);

-- 2. Institution-wide computation settings ------------------------------------
ALTER TABLE public.app_settings ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "Allow full access to app_settings"
    ON public.app_settings;

CREATE POLICY "Allow full access to app_settings"
    ON public.app_settings
    FOR ALL
    USING (true)
    WITH CHECK (true);

-- 3. Re-seed, in case the earlier inserts did not land -------------------------
INSERT INTO app_settings (key, value) VALUES
    ('transmutation_base', '50'),
    ('midterm_share', '0.5')
ON CONFLICT (key) DO NOTHING;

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

-- 4. Verification --------------------------------------------------------------
SELECT 'equivalent_grade_rules' AS object, COUNT(*)::text AS rows FROM equivalent_grade_rules
UNION ALL
SELECT 'app_settings',           COUNT(*)::text FROM app_settings;

-- NOTE ON SCOPE: "USING (true) WITH CHECK (true)" is the convention this project
-- already uses for lessons, announcements and discussion_replies — it lets any
-- holder of the publishable key read and write these rows. That is consistent
-- with how the rest of the schema is set up, not a tightening of it. If the
-- grading scale should ever be teacher-only, these two policies are the place
-- to narrow it.
