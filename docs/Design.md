# Design & UI/UX Standards

Part of [[Home]]. Guides all screens in [[Views]] and global theme in [[Architecture]] (`lib/main.dart`).

## Installed Skill (`.agents/skills/ui_ux_pro_max/`)
Pulled from `krishnakanthb13/antigravity_global_skills` (includes `data/stacks/flutter.csv` and local search scripts).

## GradeCraft Material 3 System (`lib/main.dart`)
- **Brand color:** Teal `#0D9488` (primary buttons, focus rings, active chips, indicators)
- **Surfaces:** Page background `#F8FAFC`, cards & dialogs pure white `#FFFFFF` (`surfaceTintColor: Colors.transparent`), borders `#E2E8F0` / `#CBD5E1`
- **Text:** Headings `#0F172A` (`Outfit`), body `#475569` / `#64748B` (`Inter`), codes & formulas (`Roboto Mono`)
- **Corners:** `16px` dialogs & course cards, `12px` content cards, `10px` inputs & buttons, `8px` tabs & pills

## UI/UX Rules for New Features
- **Plain everyday labels:** No stiff academic jargon — use short words (`Home`, `Courses`, `Subjects`, `Teachers`, `Grade Sheet`, `Print Reports`, `Activity History`).
- **Pickers over free text:** Use chips and dropdowns for structured inputs (days, times, terms, sections) — see `lib/widgets/schedule_picker.dart`.
- **Consistent widths:** List rows and cards fill their container (`width: double.infinity`) instead of hugging text width.
- **One clear primary action:** Avoid duplicate create/deploy buttons on the same screen.
- **Safe dialogs:** Defer `TextEditingController.dispose()` after `showDialog` closes so exit animations never hit a disposed controller.
