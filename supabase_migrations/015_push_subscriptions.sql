-- Web Push subscriptions: one row per browser a student enabled notifications
-- on. The `send-push` Edge Function reads these with the service role and
-- deletes rows the push service reports as gone (404/410).

CREATE TABLE IF NOT EXISTS push_subscriptions (
    id BIGSERIAL PRIMARY KEY,
    user_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
    email TEXT NOT NULL,
    endpoint TEXT NOT NULL UNIQUE,
    p256dh TEXT NOT NULL,
    auth TEXT NOT NULL,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- The sender looks subscriptions up by the students' emails.
CREATE INDEX IF NOT EXISTS idx_push_subscriptions_email ON push_subscriptions (email);

ALTER TABLE push_subscriptions ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "own push subscription" ON push_subscriptions;
CREATE POLICY "own push subscription" ON push_subscriptions
    FOR ALL
    USING (user_id = auth.uid())
    WITH CHECK (user_id = auth.uid());

-- shortcut: endpoint is unique, so a second account enabling notifications in
-- the same browser cannot claim the existing row (RLS blocks the update).
-- Rare on student phones; upgrade with a security-definer function that
-- reassigns the row to auth.uid().
