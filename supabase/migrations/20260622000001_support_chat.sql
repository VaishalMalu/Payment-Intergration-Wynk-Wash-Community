-- Support chat for residents (Contact Support feature)
-- Run in Supabase SQL Editor as: 20260622000001_support_chat

CREATE TABLE IF NOT EXISTS support_chat_messages (
  id            UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id       UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  apartment_id  UUID REFERENCES apartments(id) ON DELETE SET NULL,
  sender_type   TEXT NOT NULL DEFAULT 'resident'
    CHECK (sender_type IN ('resident', 'support', 'secretary')),
  message       TEXT NOT NULL CHECK (char_length(message) <= 4000),
  created_at    TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE INDEX IF NOT EXISTS idx_support_chat_user ON support_chat_messages(user_id, created_at DESC);

ALTER TABLE support_chat_messages ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS anon_read_support_chat ON support_chat_messages;
CREATE POLICY public_read_support_chat ON support_chat_messages
  FOR SELECT TO public USING (true);

DROP POLICY IF EXISTS anon_insert_support_chat ON support_chat_messages;
CREATE POLICY public_insert_support_chat ON support_chat_messages
  FOR INSERT TO public WITH CHECK (true);

-- Optional: allow day_of_week to be null for date-based wash scheduling
ALTER TABLE subscription_wash_days
  ALTER COLUMN day_of_week DROP NOT NULL;
