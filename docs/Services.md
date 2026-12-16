# Services

Part of [[Home]]. Used by `app_state.dart` ([[Architecture]]) and [[Views]].

- `lib/services/supabase_service.dart` — CRUD, auth, and storage calls against [[Database]]; student-side quiz/turn-in/comment writes go through the `submit_student_quiz`, `submit_student_work`, `append_submission_comment`, and `get_student_activities` RPCs — see [[Architecture]]
- `lib/services/grade_calculation_service.dart` — weighted category & equivalent grade math
- `lib/services/export_service.dart` — CSV/report export (`export_platform_web.dart` / `export_platform_stub.dart`)
- `lib/services/load_assignment_parser.dart` — Excel (`.xlsx`) load-assignment timetable parser for LEC/LAB sections & Sched IDs
- `lib/services/push_service.dart` — Web Push enrollment; VAPID subscribe via `push_platform_web.dart`, sent by the `send-push` Edge Function (`supabase/functions/send-push`), which also runs the hourly deadline reminders
