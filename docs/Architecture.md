# Architecture

Part of [[Home]].

## Stack
- **Frontend:** Flutter Web (`pubspec.yaml` — `supabase_flutter`, `file_picker`, `google_fonts`, `url_launcher`, `web`)
- **Backend:** Supabase (Postgres, Auth, Storage, RLS) — see [[Database]]

## Layers
- **Entry:** `lib/main.dart`
- **State:** `lib/state/app_state.dart` — central app state connecting [[Views]] and [[Services]]
- **Models:** `lib/models/gradebook_models.dart` (submission payloads ride in `grade_records.answers` under pseudo-ids `__attachment__`, `__turned_in__`, `__comment__`), `lib/models/syllabus_model.dart` (versioned GRC CCS Course Syllabus model)
- **Services:** `lib/services/` — see [[Services]]
- **Trust boundary:** students never write grades or read activity rows directly. `get_student_activities`, `submit_student_quiz`, `submit_student_work`, `append_submission_comment`, and `claim_student_profile` are `SECURITY DEFINER` RPCs; answer keys are stripped until a quiz's `until` passes — see [[Database]]
- **Push:** `web/sw.js` + `web/manifest.json` make the app installable; a new activity/lesson/announcement POSTs to the `send-push` Edge Function, which holds the VAPID private key and pushes to `push_subscriptions`. The same function reminds a section 24 h before a published activity's deadline — `pg_cron` calls it hourly with the service-role key from Vault
- **UI:** `lib/views/` and `lib/widgets/` — see [[Views]]

## Tests (`test/`)
- `grade_calculation_test.dart`
- `quiz_grading_test.dart`
- `assignment_conflict_test.dart`
- `template_view_test.dart`
- `sched_id_test.dart` — Sched ID validation, deferred sign-up Sched ID join, and additive admin section enrollment
- `student_pagination_test.dart` — student list pagination slicing and bounds clamping
- `load_assignment_test.dart` — Excel load-assignment parsing and LEC/LAB dual Sched ID enrollment
- `post_all_sections_test.dart` — Posting lessons and announcements to all or selected sections of the active course
- `attachment_submission_test.dart` — Student turn-in/unsubmit of file/link attachments and grade-calc pending state
- `date_format_test.dart` — Human-readable activity date/time rendering
- `linkified_text_test.dart` — `noteSpans` splits URLs and `==highlights==` for `LinkifiedText`
- `section_switch_activity_detail_test.dart` — Switching sections closes an activity opened from the old section
- `submission_comment_test.dart` — Teacher comments append to the turn-in without touching the score, and never count as a submission
- `rename_subject_test.dart` — An assigned teacher can rename a subject; blank titles are ignored
- `schedule_picker_test.dart` — Saved "LEC/LAB: MW 9:00 AM - 10:30 AM" schedules reopen with their own days and times
- `curriculum_view_test.dart` — Program Head master subject cards render at desktop/mobile widths
- `workspace_view_test.dart` — Teacher Class Page header card, tabs, and announcement form render at desktop/mobile widths
- `lessons_view_test.dart` — lesson rendering, multi-activity links, week drag-reorder across periods, and synced activity period
- `syllabus_view_test.dart` — CourseSyllabus JSON round-trip and SyllabusView version history tracking
- `activity_edit_and_schedule_test.dart` — Section-locked activity editing and scheduled post auto-visibility
- `student_alphabetical_roster_test.dart` — `LAST NAME, FIRST NAME, M.` formatting (with legacy name repairs) and A–Z roster sorting
- `rollout_workflow_test.dart` — Official roster import, per-sheet grade status overrides, submit/approve sheet locking, absence warnings, LEC/LAB attendance columns, late turn-in detection, and the cross-subject student to-do list
