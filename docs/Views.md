# Views

Part of [[Home]]. Driven by `app_state.dart` ([[Architecture]]) and [[Services]].

## Shell & Auth
- `login_view.dart`, `workspace_view.dart`, `dashboard_view.dart`
- Shared widgets: `lib/widgets/header.dart`, `lib/widgets/sidebar.dart`, `lib/widgets/schedule_picker.dart`, `lib/widgets/linkified_text.dart` (clickable URLs + `==highlight==`)

## Teaching & Grading
- `courses_view.dart`, `lessons_view.dart`, `syllabus_view.dart` — versioned GRC CCS Course Syllabus editor, version history, and A4 print
- `activities_view.dart`, `submission_checking_view.dart`, `attendance_view.dart`
- `gradebook_view.dart`, `template_view.dart`, `printable_report_view.dart`

## Students & Admin
- `student_view.dart`, `student_grade_summary_view.dart` — Student Home offers notifications once after sign-in (dialog) and keeps the "Enable notifications" card (`PushService`)
- `admin_accounts_view.dart`, `faculty_monitor_view.dart`, `curriculum_view.dart`, `audit_log_view.dart`

Original spec: [[antigravity-step1-starter-spec]]
