# Antigravity Starter Spec

## Platform
Build this as a Flutter Web app first, optimized for desktop browser use, with responsive support for tablet and mobile later.

## Project summary
Build a personal teacher web app for managing courses, lessons, attendance, activities, and grades privately. This is not a school-wide LMS and it is not connected to the school system. It is a private academic web app used by one teacher to manage classes, post lessons, track attendance, create graded work, and automatically compute grades using the grading logic from the uploaded grading sheet. C:\Users\RM\Documents\PROJ\GradeCraft\GRADESHEET TEMPLATE.xlsx

## Core principle
The app must preserve the grading-sheet workflow while replacing manual spreadsheet chaos with a cleaner, modern, teacher-friendly interface. The gradebook is the central record, and activities are the source inputs that feed it automatically. C:\Users\RM\Documents\PROJ\GradeCraft\GRADESHEET TEMPLATE.xlsx

## Design tone
- Academic.
- Clean.
- Professional.
- Structured.
- Efficient.
- Trustworthy.
- Practical.
- Utility-focused.
- Modern but conservative.

## Visual style
- Desktop-first web application.
- Neutral palette.
- White, off-white, light gray, slate, charcoal.
- Subtle teal or blue accent color.
- Compact but readable tables.
- Clear cards and panels.
- Minimal clutter.
- Strong table hierarchy.
- More personal teacher workspace than enterprise dashboard.

## Users
### Main user
- One teacher.

### Student role
- Students can join a teacher-created course.
- Students can check lessons, attendance, assignments, quizzes, exams, and discussions.
- Students can view their own standing and submitted work.

## Must-have modules
1. Teacher dashboard.
2. Courses screen.
3. Course workspace.
4. Lessons screen.
5. Attendance screen.
6. Create activity screen.
7. Discussions screen.
8. Submission and checking screen.
9. Gradebook screen.
10. Grading template setup screen.
11. Student course view.
12. Student grade summary.
13. Printable report screen.
14. Grade history or audit screen.

## Grading-sheet alignment
The uploaded grading sheet includes raw scores, HPS rows, date rows, Midterm grading, Final grading, Prelim-related grading, weighted categories, computed grades, equivalent grades, and remarks. [file:107]

The app should support:
- customizable HPS for every assessment item;
- raw score entry and automatic percentage computation;
- date row per activity;
- Midterm grading period;
- Final grading period;
- Prelim included in the grading flow;
- weighted categories such as Quiz, Assignment, Attendance, Recitation, Project, Prelim, Midterm, and Final Exam;
- automatic computation of Midterm Grade, Final Term Grade, Final Grade, Numeric Grade, Equivalent Grade, and Remarks. [file:107]

## Workflow rules
- Teacher creates a course.
- Students join the course.
- Teacher posts lessons.
- Teacher creates attendance and graded activities.
- Each activity has a customizable HPS.
- The teacher grades activities once only.
- Scores automatically populate the connected gradebook columns.
- The gradebook becomes the central computed academic record.
- The app clearly shows which activities feed which grading categories.

## Screen requirements
### Teacher dashboard
- Overview of active courses.
- Quick actions for create course, post lesson, create quiz, create assignment, open gradebook, and export grades.
- Small summaries for students, pending submissions, attendance sessions, and unpublished grades.
- Recent activity feed.

### Courses screen
- List of teacher-created courses.
- Subject name, section, semester, school year, schedule, and student count.
- Join code or invite option.
- Quick actions to open course workspace, attendance, lessons, and gradebook.

### Course workspace
- Tabs for Overview, Lessons, Discussions, Activities, Attendance, Students, and Grades.
- Show lesson posts, activity deadlines, announcements, and recent submissions.
- Make it feel like a private teacher classroom hub.

### Lessons screen
- Teacher can post lessons, notes, files, and announcements.
- Students can check lessons and materials.
- Organize lessons in modules, weeks, or topics.

### Attendance screen
- Teacher can create attendance sessions.
- Mark present, absent, late, or excused.
- Attendance can optionally map into the Attendance grading category.
- Show attendance history per student.
- Allow this to feed the gradebook automatically when enabled.

### Create activity screen
- Create Quiz, Assignment, Discussion, Recitation, Project, Prelim Exam, Midterm Exam, Final Exam, Attendance-based activity, and custom activity.
- Each activity must allow customizable HPS.
- Include title, instructions, due date, grading period, category mapping, HPS, whether it is auto-linked to gradebook, and whether students can submit online.

### Discussions screen
- Teacher can post graded or non-graded discussions.
- Students can reply or respond.
- Graded discussions can optionally map to recitation, participation, or a custom category.

### Submission and checking screen
- Teacher can review student submissions.
- Encode or edit scores.
- Use customizable HPS.
- Publish grades or save draft.
- Show which gradebook column the activity maps to.

### Gradebook screen
- Student ID column.
- Student name column.
- Grouped course grading periods.
- Prelim-related component.
- Midterm grouping.
- Final grouping.
- Score columns for quizzes, assignments, recitations, attendance, projects, prelim exams, midterm exams, final exams, and custom activities.
- Customizable HPS row.
- Date row.
- Weighted category labels.
- Visible auto-computed category totals.
- Midterm Grade.
- Final Term Grade.
- Final Grade.
- Numeric Grade.
- Equivalent Grade.
- Remarks.
- Sticky first columns and sticky top rows.
- Dense but readable cells.
- Clear horizontal scrolling.
- Actions for add assessment, edit HPS, change category mapping, save, export, print, and sync from course activities.

### Grading template setup screen
- Customize grading formulas and weights.
- Category setup for quiz, assignment, attendance, recitation, project, prelim, midterm, final exam, and custom categories.
- Equivalent grade ranges and remarks mapping.
- Show which categories belong to which grading period.

### Student course view
- Students can check lessons.
- View attendance standing.
- View assignments, quizzes, exams, and discussions.
- View submission status.
- View grade standing if enabled by the teacher.

### Student grade summary
- One-student breakdown of raw scores, HPS, weighted components, Midterm result, Final result, Final Grade, Numeric Grade, Equivalent Grade, and Remarks.

### Printable report screen
- Inspired by the uploaded report sheet.
- Include subject, section, semester, school year, teacher, and tabular list of students.
- Include Midterm Grade, Final Term Grade, Final Grade, Equivalent Grade, and Remarks.
- Formal, printable, and export-friendly.

### Grade history or audit screen
- Show grade updates and source activity.
- Show previous value and new value.
- Show timestamps.
- Show which quiz, assignment, attendance, prelim, midterm, or final exam updated the gradebook.

## Build priority
1. App shell and navigation.
2. Course data model.
3. Lesson and attendance modules.
4. Activity creation module.
5. Gradebook data model and computation engine.
6. Printable report generation.
7. Student-facing view.
8. Audit trail.

## Build instruction
Start with the app shell, sidebar, top bar, routing, and placeholder pages for all major modules. Then implement the course data structures and the gradebook engine before polishing visual details.