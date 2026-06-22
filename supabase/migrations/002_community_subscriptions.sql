-- Migration 002: Patch community_subscriptions to add columns needed by community app
-- The table already exists from 20260427000000 with different column names.
-- We ADD the new columns our app uses, keeping existing columns intact.

-- Add duration_months as integer (our app uses 1/3/6 instead of the enum)
ALTER TABLE community_subscriptions
  ADD COLUMN IF NOT EXISTS duration_months INTEGER
    CHECK (duration_months IN (1, 3, 6));

-- Add amount_paid in paise (our app stores paise; price_paid stores INR)
ALTER TABLE community_subscriptions
  ADD COLUMN IF NOT EXISTS amount_paid INTEGER;

-- Add washes_taken alias (existing column is washes_used — we'll use washes_used)
-- No new column needed; app will use washes_used

-- Ensure status column accepts 'active'/'expired'/'cancelled' as text
-- (existing enum already has 'active', 'expired', 'cancelled' — compatible)

-- Add total_washes if not present (already exists from original schema)
-- No action needed

-- Ensure payment_id exists (already exists)
-- Ensure slot_preference exists (already exists)

-- Add indexes if not present
CREATE INDEX IF NOT EXISTS idx_community_subs_user_status
  ON community_subscriptions(user_id, status);
