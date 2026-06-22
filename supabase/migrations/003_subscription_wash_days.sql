-- Migration 003: Patch subscription_wash_days for date-based scheduling
-- The table already exists from 20260427000000 but stores day_of_week (text).
-- We need wash_date (DATE) for the new date-based allocation model.

-- Add wash_date column for individual scheduled dates
ALTER TABLE subscription_wash_days
  ADD COLUMN IF NOT EXISTS wash_date DATE;

-- Add status column for scheduled/completed/skipped tracking
ALTER TABLE subscription_wash_days
  ADD COLUMN IF NOT EXISTS status TEXT DEFAULT 'scheduled'
    CHECK (status IN ('scheduled', 'completed', 'skipped'));

-- Add unique constraint on (subscription_id, wash_date) to prevent duplicates
DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM information_schema.table_constraints
    WHERE constraint_name = 'uq_sub_wash_date'
      AND table_name = 'subscription_wash_days'
  ) THEN
    ALTER TABLE subscription_wash_days
      ADD CONSTRAINT uq_sub_wash_date UNIQUE (subscription_id, wash_date);
  END IF;
END $$;

CREATE INDEX IF NOT EXISTS idx_swd_sub_date ON subscription_wash_days(subscription_id, wash_date);
CREATE INDEX IF NOT EXISTS idx_swd_date ON subscription_wash_days(wash_date);
