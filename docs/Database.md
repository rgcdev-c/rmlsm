# Database

Part of [[Home]]. Accessed via [[Services]] (`supabase_service.dart`).

## Core Tables (`supabase_schema.sql`)
- **People & Access:** `teachers`, `students`, `app_settings`, `audit_logs`
- **Courses:** `courses`, `sections`, `lessons`, `announcements`, `discussion_replies`
- **Grading:** `grading_categories`, `activities`, `grade_records`, `equivalent_grade_rules`
- **Attendance:** `attendance_sessions`, `attendance_records`
- **Push:** `push_subscriptions` — one Web Push endpoint per browser a student enabled (`lib/services/push_service.dart`)

## Migrations & Storage
- Root SQL: `004_create_storage_bucket.sql`, `005_fix_storage_permissions.sql`
- `supabase_migrations/`:
  - `003_create_lessons_announcements_discussions.sql`
  - `006_add_course_archive.sql`
  - `007_add_quiz_fields.sql`
  - `008_activity_audit_and_grade_scale.sql`
  - `009_template_alignment.sql`
  - `010_enable_rls_and_lock_storage.sql` — role-based RLS on all tables + auth-only storage writes
  - `011_dual_sched_id_and_lec_lab_enrollment.sql` — `sections.lab_invite_code` and `student_enrollments` `has_lec`/`has_lab` flags + update RLS policy
  - `012_enable_realtime_publication.sql` — enables `supabase_realtime` publication on live LMS tables for teacher/program-head sync
  - `013_add_course_meeting_link.sql` — `courses.meeting_link` for the teacher-pasted online class link
  - `014_add_link_only_submission.sql` — `activities.link_only_submission` for Turn-in-only linked forms
  - `015_add_links_only_submission.sql` — `activities.links_only_submission` for link-only student submissions
  - `023_add_student_middle_initial.sql` — `students.middle_initial` for `LASTNAME, FIRSTNAME, M.` names
  - `024_add_lesson_related_activity_ids.sql` — `lessons.related_activity_ids` for multiple linked activities
  - `015_push_subscriptions.sql` — `push_subscriptions` (Web Push endpoints) with per-user RLS
  - `016_activity_reminders.sql` — `activities.reminder_sent_at` + an hourly `pg_cron` job calling the `send-push` Edge Function (service-role key read from Vault)
  - `017_reset_activity_reminder.sql` — moving an activity's `date` clears `reminder_sent_at` so the new deadline reminds again
  - `018_add_lesson_is_published.sql` — `lessons.is_published` for draft lessons hidden from students
  - `019_add_lesson_period_and_sort_order.sql` — `lessons.period` and `lessons.sort_order` for PRELIM/MIDTERM/FINALS week grouping and drag reorder
  - `020_student_login_tracking.sql` — `students.last_login_at`, `students.total_login_seconds`, and `record_student_session_seconds` RPC for login tracking
  - `021_course_syllabi.sql` — `course_syllabi` versioned JSONB snapshots keyed by `subject_code` with staff-only write RLS
  - `022_rollout_security_and_grading.sql` — `attendance_sessions.is_lab`, `sections.join_locked`, drops dead `discussion_replies`, and the RPCs `claim_student_profile`, `get_student_activities`, `submit_student_quiz`, `submit_student_work`, `append_submission_comment`; students lose direct `activities` SELECT and `grade_records` writes (answer keys are stripped until a quiz's `until` passes)
  - `apply_pending_008_009.sql`
  - `apply_pending_rls_policies.sql`

Related: [[Architecture]]
