-- Turn-in-only activities: students complete an external linked form, then press Turn in.
ALTER TABLE activities ADD COLUMN IF NOT EXISTS link_only_submission BOOLEAN DEFAULT FALSE;
