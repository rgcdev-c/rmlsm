# Obsidian Docs Sync

`docs/` is the project's Obsidian vault. Whenever you add, rename, or remove:
- a view or widget (`lib/views/`, `lib/widgets/`) → update `docs/Views.md`
- a service (`lib/services/`) → update `docs/Services.md`
- a table, storage script, or migration (`supabase_schema.sql`, `supabase_migrations/`) → update `docs/Database.md`
- a test (`test/`) or major architectural layer (`lib/state/`, `lib/models/`) → update `docs/Architecture.md`
- a new doc note in `docs/` → link it from `docs/Home.md` using `[[WikiLinks]]`

Keep entries short (one line per item) and preserve `[[WikiLinks]]` so the Obsidian graph stays connected.
