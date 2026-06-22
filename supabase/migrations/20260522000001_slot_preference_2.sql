-- Migration: Add second slot preference to community_subscriptions
ALTER TABLE community_subscriptions
  ADD COLUMN IF NOT EXISTS slot_preference_2 TEXT;

COMMENT ON COLUMN community_subscriptions.slot_preference IS 'Resident''s 1st preferred wash time slot';
COMMENT ON COLUMN community_subscriptions.slot_preference_2 IS 'Resident''s 2nd preferred wash time slot';
