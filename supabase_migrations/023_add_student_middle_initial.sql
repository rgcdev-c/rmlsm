-- Student names render as "LASTNAME, FIRSTNAME, M." with a captured middle initial.
ALTER TABLE students ADD COLUMN IF NOT EXISTS middle_initial TEXT DEFAULT '';
