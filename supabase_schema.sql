-- GradeCraft Supabase Relational Database Schema
-- Paste this script directly into your Supabase SQL Editor.

-- Disable row level security defaults for direct prototyping (can be customized later if needed)
-- Drop tables if they already exist to start clean
DROP TABLE IF EXISTS audit_logs CASCADE;
DROP TABLE IF EXISTS discussion_replies CASCADE;
DROP TABLE IF EXISTS announcements CASCADE;
DROP TABLE IF EXISTS lessons CASCADE;
DROP TABLE IF EXISTS attendance_records CASCADE;
DROP TABLE IF EXISTS attendance_sessions CASCADE;
DROP TABLE IF EXISTS grade_records CASCADE;
DROP TABLE IF EXISTS activities CASCADE;
DROP TABLE IF EXISTS grading_categories CASCADE;
DROP TABLE IF EXISTS students CASCADE;
DROP TABLE IF EXISTS sections CASCADE;
DROP TABLE IF EXISTS courses CASCADE;
DROP TABLE IF EXISTS teachers CASCADE;

-- 1. Create Teachers Table
CREATE TABLE teachers (
    id TEXT PRIMARY KEY,
    name TEXT NOT NULL,
    email TEXT UNIQUE NOT NULL,
    avatar_url TEXT,
    course_ids TEXT[] DEFAULT '{}'::TEXT[]
);

-- 2. Create Courses Table
CREATE TABLE courses (
    id TEXT PRIMARY KEY,
    subject TEXT NOT NULL,
    section TEXT NOT NULL,
    semester TEXT NOT NULL,
    school_year TEXT NOT NULL,
    schedule TEXT NOT NULL,
    invite_code TEXT NOT NULL,
    meeting_link TEXT DEFAULT '',
    enrolled_student_ids TEXT[] DEFAULT '{}'::TEXT[],
    is_archived BOOLEAN DEFAULT FALSE,
    -- Governs whether students may see their computed standing for this course.
    show_grades_to_students BOOLEAN DEFAULT TRUE
);

-- 3. Create Sections Table
CREATE TABLE sections (
    id TEXT PRIMARY KEY,
    name TEXT NOT NULL,
    course_id TEXT REFERENCES courses(id) ON DELETE CASCADE,
    invite_code TEXT NOT NULL
);

-- 4. Create Students Table
CREATE TABLE students (
    student_id TEXT PRIMARY KEY,
    name TEXT NOT NULL,
    email TEXT,
    invite_code_used TEXT,
    section_id TEXT REFERENCES sections(id) ON DELETE CASCADE,
    first_name TEXT DEFAULT '',
    last_name TEXT DEFAULT '',
    middle_initial TEXT DEFAULT ''
);

-- 5. Create Grading Categories Table
-- Any category may be added by the teacher (Projects, Portfolio, …); the
-- computation engine reads this table rather than a hardcoded list.
CREATE TABLE grading_categories (
    id BIGSERIAL PRIMARY KEY,
    name TEXT NOT NULL,
    weight DOUBLE PRECISION NOT NULL, -- e.g., 0.35
    period TEXT NOT NULL, -- 'prelim', 'midterm', 'finalPeriod'
    UNIQUE (name, period)
);

-- 6. Create Activities Table
CREATE TABLE activities (
    id TEXT PRIMARY KEY,
    title TEXT NOT NULL,
    category_name TEXT NOT NULL,
    hps DOUBLE PRECISION NOT NULL,
    date TEXT NOT NULL,
    period TEXT NOT NULL, -- 'midterm' or 'finalPeriod' (prelim work sits on the midterm sheet)
    section_id TEXT REFERENCES sections(id) ON DELETE CASCADE,
    is_linked_to_gradebook BOOLEAN DEFAULT TRUE,
    instructions TEXT DEFAULT '',
    allow_online_submission BOOLEAN DEFAULT FALSE,
    link_only_submission BOOLEAN DEFAULT FALSE,
    links_only_submission BOOLEAN DEFAULT FALSE,
    -- Draft activities are hidden from students and excluded from computation.
    is_published BOOLEAN DEFAULT TRUE,
    activity_type TEXT DEFAULT '',
    questions JSONB DEFAULT '[]'::jsonb
);

-- 7. Create Grade Records Table (Raw Scores)
CREATE TABLE grade_records (
    student_id TEXT REFERENCES students(student_id) ON DELETE CASCADE,
    activity_id TEXT REFERENCES activities(id) ON DELETE CASCADE,
    raw_score DOUBLE PRECISION NOT NULL,
    remarks TEXT DEFAULT '',
    answers JSONB DEFAULT '[]'::jsonb,
    PRIMARY KEY (student_id, activity_id)
);

-- 8. Create Attendance Sessions Table
-- Sessions are tagged by grading period: the template keeps a separate AT
-- column per sheet, whose HPS is the number of sessions held that term.
CREATE TABLE attendance_sessions (
    id TEXT PRIMARY KEY,
    date TEXT NOT NULL,
    title TEXT NOT NULL,
    section_id TEXT REFERENCES sections(id) ON DELETE CASCADE,
    period TEXT NOT NULL DEFAULT 'midterm'
);

-- 9. Create Attendance Records Table
CREATE TABLE attendance_records (
    session_id TEXT REFERENCES attendance_sessions(id) ON DELETE CASCADE,
    student_id TEXT REFERENCES students(student_id) ON DELETE CASCADE,
    status TEXT NOT NULL, -- 'present', 'absent', 'late', 'excused'
    PRIMARY KEY (session_id, student_id)
);

-- 10. Create Audit Logs Table
-- previous_value / new_value record the before and after of each change, and
-- source_id / source_label identify the activity or session that drove it.
CREATE TABLE audit_logs (
    id BIGSERIAL PRIMARY KEY,
    timestamp TEXT NOT NULL,
    category TEXT NOT NULL,
    description TEXT NOT NULL,
    actor TEXT NOT NULL,
    status TEXT NOT NULL,
    previous_value TEXT DEFAULT '',
    new_value      TEXT DEFAULT '',
    source_id      TEXT DEFAULT '',
    source_label   TEXT DEFAULT '',
    target_student TEXT DEFAULT ''
);

-- 10b. Equivalent grade / remarks transmutation table
CREATE TABLE equivalent_grade_rules (
    id             BIGSERIAL PRIMARY KEY,
    min_percentage DOUBLE PRECISION NOT NULL,
    max_percentage DOUBLE PRECISION NOT NULL,
    numeric_grade  DOUBLE PRECISION NOT NULL,
    remarks        TEXT NOT NULL DEFAULT ''
);

-- Scale taken from the `GF` sheet of GRADESHEET TEMPLATE.xlsx (the `remarks`
-- named range). Passing starts at 75.
INSERT INTO equivalent_grade_rules (min_percentage, max_percentage, numeric_grade, remarks) VALUES
(99.0, 100.00, 1.00, 'EXCELLENT'),
(96.0,  98.99, 1.25, 'H. DISTINCTION'),
(93.0,  95.99, 1.50, 'W. DISTINCTION'),
(90.0,  92.99, 1.75, 'V. GOOD'),
(87.0,  89.99, 2.00, 'GOOD'),
(84.0,  86.99, 2.25, 'V. SATISFACTORY'),
(81.0,  83.99, 2.50, 'SATISFACTORY'),
(78.0,  80.99, 2.75, 'FAIR'),
(75.0,  77.99, 3.00, 'PASSED'),
(0.0,   74.99, 5.00, 'FAILED');

-- 10c. Institution-wide computation settings
--      transmutation_base is the "+50" in `SUM(raw)/HPS*50+50`;
--      midterm_share is MTG's half of the final grade.
CREATE TABLE app_settings (
    key   TEXT PRIMARY KEY,
    value TEXT NOT NULL
);

INSERT INTO app_settings (key, value) VALUES
('transmutation_base', '50'),
('midterm_share', '0.5');

-- Create fast indexing for performance on joins
CREATE INDEX idx_sections_course ON sections(course_id);
CREATE INDEX idx_students_section ON students(section_id);
CREATE INDEX idx_activities_section ON activities(section_id);
CREATE INDEX idx_grade_records_activity ON grade_records(activity_id);
CREATE INDEX idx_attendance_records_student ON attendance_records(student_id);

-- Seed with initial setup to verify connection and structure
INSERT INTO teachers (id, name, email, avatar_url, course_ids) VALUES
('t1', 'Prof. Margaret Christensen', 'margaret.christensen@gradecraft.edu', 'https://images.unsplash.com/photo-1494790108377-be9c29b29330?w=150', ARRAY['math201']);

INSERT INTO courses (id, subject, section, semester, school_year, schedule, invite_code, enrolled_student_ids, is_archived) VALUES
('math201', 'Discrete Mathematics', '301-307', '1st Semester', '2026-2027', 'MW 9:00 AM - 10:30 AM', 'MATH201-GLOBAL', ARRAY['2026-0001', '2026-0002', '2026-0003', '2026-0004'], false);

INSERT INTO sections (id, name, course_id, invite_code) VALUES
('math201-301', '301', 'math201', 'MATH-201-301'),
('math201-302', '302', 'math201', 'MATH-201-302'),
('math201-303', '303', 'math201', 'MATH-201-303'),
('math201-304', '304', 'math201', 'MATH-201-304'),
('math201-305', '305', 'math201', 'MATH-201-305'),
('math201-306', '306', 'math201', 'MATH-201-306'),
('math201-307', '307', 'math201', 'MATH-201-307');

INSERT INTO students (student_id, name, email, invite_code_used, section_id) VALUES
('2026-0001', 'Aldrin L. Alcantara', 'aldrin.alcantara@student.edu', 'MATH-201-301', 'math201-301'),
('2026-0002', 'Bianca M. De Castro', 'bianca.decastro@student.edu', 'MATH-201-301', 'math201-301'),
('2026-0003', 'Charles P. Francisco', 'charles.francisco@student.edu', 'MATH-201-301', 'math201-301'),
('2026-0004', 'Daniel R. Javier', 'daniel.javier@student.edu', 'MATH-201-301', 'math201-301');

-- Weights taken from the `GF` sheet: class standing totals 65%
-- (Quiz 30 + Recitation 10 + Assignment 20 + Project 0 + Attendance 5).
INSERT INTO grading_categories (name, weight, period) VALUES
('Quizzes', 0.30, 'midterm'),
('Recitations', 0.10, 'midterm'),
('Assignments', 0.20, 'midterm'),
('Projects', 0.00, 'midterm'),
('Attendance', 0.05, 'midterm'),
('Prelim Exam', 0.10, 'midterm'),
('Midterm Exam', 0.25, 'midterm'),
('Quizzes', 0.30, 'finalPeriod'),
('Recitations', 0.10, 'finalPeriod'),
('Assignments', 0.20, 'finalPeriod'),
('Projects', 0.00, 'finalPeriod'),
('Attendance', 0.05, 'finalPeriod'),
('Final Exam', 0.35, 'finalPeriod');

INSERT INTO activities (id, title, category_name, hps, date, period, section_id, is_linked_to_gradebook) VALUES
('q1', 'Quiz 1: Logic Operators', 'Quizzes', 50.0, '2026-05-02', 'midterm', 'math201-301', true),
('q2', 'Quiz 2: Boolean Algebra', 'Quizzes', 30.0, '2026-05-12', 'midterm', 'math201-301', true),
('a1', 'Assign 1: Truth Tables', 'Assignments', 50.0, '2026-05-04', 'midterm', 'math201-301', true),
('r1', 'Recit 1: Formal Proofs', 'Recitations', 20.0, '2026-05-08', 'midterm', 'math201-301', true),
('pexam', 'Prelim Exam', 'Prelim Exam', 100.0, '2026-05-10', 'midterm', 'math201-301', true),
('mexam', 'Midterm Exam', 'Midterm Exam', 100.0, '2026-05-16', 'midterm', 'math201-301', true),
('q3', 'Quiz 3: Graph Structures', 'Quizzes', 40.0, '2026-05-25', 'finalPeriod', 'math201-301', true),
('q4', 'Quiz 4: Finite Automata', 'Quizzes', 60.0, '2026-06-05', 'finalPeriod', 'math201-301', true),
('a2', 'Assign 2: Graph Colors', 'Assignments', 50.0, '2026-05-28', 'finalPeriod', 'math201-301', true),
('r2', 'Recit 2: Turing Models', 'Recitations', 30.0, '2026-06-01', 'finalPeriod', 'math201-301', true),
('fexam', 'Final Exam', 'Final Exam', 100.0, '2026-06-12', 'finalPeriod', 'math201-301', true);

INSERT INTO grade_records (student_id, activity_id, raw_score, remarks) VALUES
('2026-0001', 'q1', 44.0, ''),
('2026-0001', 'q2', 25.2, ''),
('2026-0001', 'a1', 47.5, ''),
('2026-0001', 'r1', 18.0, ''),
('2026-0001', 'pexam', 88.0, ''),
('2026-0001', 'mexam', 92.0, ''),
('2026-0001', 'q3', 36.8, ''),
('2026-0001', 'q4', 57.6, ''),
('2026-0001', 'a2', 45.0, ''),
('2026-0001', 'r2', 25.5, ''),
('2026-0001', 'fexam', 91.0, ''),

('2026-0002', 'q1', 46.0, ''),
('2026-0002', 'q2', 28.8, ''),
('2026-0002', 'a1', 49.0, ''),
('2026-0002', 'r1', 19.0, ''),
('2026-0002', 'pexam', 90.0, ''),
('2026-0002', 'mexam', 95.0, ''),
('2026-0002', 'q3', 38.0, ''),
('2026-0002', 'q4', 58.8, ''),
('2026-0002', 'a2', 47.0, ''),
('2026-0002', 'r2', 27.6, ''),
('2026-0002', 'fexam', 96.0, ''),

('2026-0003', 'q1', 39.0, ''),
('2026-0003', 'q2', 21.6, ''),
('2026-0003', 'a1', 40.0, ''),
('2026-0003', 'r1', 14.0, ''),
('2026-0003', 'pexam', 76.0, ''),
('2026-0003', 'mexam', 82.0, ''),
('2026-0003', 'q3', 32.0, ''),
('2026-0003', 'q4', 50.4, ''),
('2026-0003', 'a2', 39.0, ''),
('2026-0003', 'r2', 24.6, ''),
('2026-0003', 'fexam', 85.0, ''),

('2026-0004', 'q1', 34.0, ''),
('2026-0004', 'q2', 18.6, ''),
('2026-0004', 'a1', 36.0, ''),
('2026-0004', 'r1', 12.0, ''),
('2026-0004', 'pexam', 65.0, ''),
('2026-0004', 'mexam', 70.0, ''),
('2026-0004', 'q3', 28.0, ''),
('2026-0004', 'q4', 39.6, ''),
('2026-0004', 'a2', 37.0, ''),
('2026-0004', 'r2', 20.4, ''),
('2026-0004', 'fexam', 72.0, '');

-- 11. Create Lessons Table
CREATE TABLE IF NOT EXISTS lessons (
    id TEXT PRIMARY KEY,
    title TEXT NOT NULL,
    description TEXT NOT NULL,
    duration TEXT NOT NULL,
    resources TEXT[] DEFAULT '{}'::TEXT[],
    is_completed BOOLEAN DEFAULT FALSE,
    is_published BOOLEAN DEFAULT TRUE,
    period TEXT DEFAULT 'prelim',
    sort_order INTEGER DEFAULT 0,
    learning_objectives TEXT DEFAULT '',
    discussion_prompt TEXT DEFAULT '',
    related_activity_id TEXT REFERENCES activities(id) ON DELETE SET NULL,
    related_activity_ids TEXT[] DEFAULT '{}'::TEXT[],
    section_id TEXT REFERENCES sections(id) ON DELETE CASCADE,
    course_id TEXT REFERENCES courses(id) ON DELETE CASCADE
);

CREATE INDEX IF NOT EXISTS idx_lessons_section ON lessons(section_id);

-- Seed initial lessons for Math-201-301
INSERT INTO lessons (id, title, description, duration, resources, is_completed, learning_objectives, discussion_prompt, related_activity_id, section_id, course_id) VALUES
('l1', 'Introduction to Propositional Logic', 'Foundational concepts of logical operations, truth tables, and conditional statements.', 'Week 1', ARRAY['https://gradecraft.edu/resources/discrete-math-ch1.pdf'], true, 'Define propositions, construct truth tables, and evaluate logical equivalence.', 'Give an example of a real-life conditional statement and its converse.', 'q1', 'math201-301', 'math201'),
('l2', 'Logical Equivalence & Tautologies', 'Methods for demonstrating equivalence of statements using truth tables and rules of inference.', 'Week 2', ARRAY['https://gradecraft.edu/resources/tautologies-inference.pdf'], false, 'Identify tautologies, contradictions, and apply Morgan''s laws.', 'Why is logical inference vital in computer architecture design?', 'q2', 'math201-301', 'math201');

-- 12. Create Announcements Table
CREATE TABLE announcements (
    id TEXT PRIMARY KEY,
    title TEXT NOT NULL,
    content TEXT NOT NULL,
    created_at TEXT NOT NULL,
    category TEXT DEFAULT 'General',
    section_id TEXT REFERENCES sections(id) ON DELETE CASCADE,
    course_id TEXT REFERENCES courses(id) ON DELETE CASCADE
);

-- 13. Create Discussion Replies Table
CREATE TABLE discussion_replies (
    id TEXT PRIMARY KEY,
    lesson_id TEXT REFERENCES lessons(id) ON DELETE CASCADE,
    student_id TEXT REFERENCES students(student_id) ON DELETE CASCADE,
    student_name TEXT NOT NULL,
    content TEXT NOT NULL,
    created_at TEXT NOT NULL
);

CREATE INDEX idx_announcements_section ON announcements(section_id);
CREATE INDEX idx_discussion_replies_lesson ON discussion_replies(lesson_id);

-- Seed initial announcements
INSERT INTO announcements (id, title, content, created_at, category, section_id, course_id) VALUES
('a-1', 'Welcome to Discrete Mathematics!', 'Welcome to Math 201 Section 301. We will cover logic, set theory, functions, and graph theory. Check the Lessons Outline for course modules.', '2026-05-01T08:00:00Z', 'General', 'math201-301', 'math201'),
('a-2', 'Midterm Exam Schedule Change', 'The midterm exam schedule has been updated to MW 9:30 AM in Room 405. Please ensure all previous modules are completed before the exam.', '2026-05-10T14:30:00Z', 'Exam', 'math201-301', 'math201');

-- Seed initial discussion replies for Lesson 1 (l1)
INSERT INTO discussion_replies (id, lesson_id, student_id, student_name, content, created_at) VALUES
('dr-1', 'l1', '2026-0001', 'Aldrin L. Alcantara', 'A real-life example: "If it is raining, then the ground is wet." The converse is: "If the ground is wet, then it is raining." The converse isn''t always true since someone could have poured water on the ground!', '2026-05-03T10:15:00Z'),
('dr-2', 'l1', '2026-0002', 'Bianca M. De Castro', 'If I am sleeping, then my eyes are closed. Converse: If my eyes are closed, then I am sleeping. Not necessarily true as my eyes can be closed while awake!', '2026-05-03T11:20:00Z');

