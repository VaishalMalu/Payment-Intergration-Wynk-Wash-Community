-- Migration 004: Patch wash_skips for month-based skip tracking
-- The table already exists from 20260427000000 with skip_date column.
-- We add month_year for efficient monthly skip count queries.

-- Add month_year column (format: YYYY-MM) for monthly limit enforcement
ALTER TABLE wash_skips
  ADD COLUMN IF NOT EXISTS month_year TEXT;

-- Backfill month_year from existing skip_date rows
UPDATE wash_skips
SET month_year = TO_CHAR(skip_date, 'YYYY-MM')
WHERE month_year IS NULL AND skip_date IS NOT NULL;

-- Add wash_date alias (existing column is skip_date — compatible)
-- Our edge function uses wash_date; we'll map it to skip_date in the function

CREATE INDEX IF NOT EXISTS idx_wash_skips_sub_month
  ON wash_skips(subscription_id, month_year);
