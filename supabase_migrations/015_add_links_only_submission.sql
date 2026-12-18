-- Links-only activities: students paste a link instead of uploading files.
ALTER TABLE activities ADD COLUMN IF NOT EXISTS links_only_submission BOOLEAN DEFAULT FALSE;
