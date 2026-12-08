# Security

Part of [[Home]]. Covers [[Database]], [[Services]], and [[Views]].

## Installed Agent Skills (`.agents/skills/`)
Pulled from `rmyndharis/antigravity-skills`:
- `auth-implementation-patterns` — login, roles, and session checks
- `security-auditor` — security review and risk checklist
- `backend-security-coder` — API and input safety

## Current Security Checklist
- [x] **Turn on Supabase RLS:** Applied `010_enable_rls_and_lock_storage.sql` — all 16 tables in [[Database]] require sign-in, with staff-only writes and student-only own grades.
- [x] **Lock down Storage (`lesson_attachments`):** Replaced public upload/delete policies with authenticated-only writes (`010_enable_rls_and_lock_storage.sql`).
- [x] **Check roles in Postgres, not only in Flutter:** Added `is_staff()` and `is_admin()` RLS helpers in Postgres alongside `app_state.dart` ([[Architecture]]).
- [ ] **Change temporary Super Admin password:** Update the initial password for `romarkcacho@grc.edu.ph`.
- [ ] **Configure Auth redirect URLs & SMTP:** Add production/local URLs in Supabase Auth and disable or set up custom SMTP before full class sign-ups.
