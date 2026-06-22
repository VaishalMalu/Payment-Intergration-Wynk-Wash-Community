-- Migration 006: Patch apartment_workers and worker_access_log
-- Both tables already exist from 20260427000000 with different structures.

-- apartment_workers: add missing columns
ALTER TABLE apartment_workers
  ADD COLUMN IF NOT EXISTS worker_name  TEXT,
  ADD COLUMN IF NOT EXISTS worker_phone TEXT,
  ADD COLUMN IF NOT EXISTS access_type  TEXT DEFAULT 'permanent'
    CHECK (access_type IN ('permanent', 'temporary'));

-- worker_access_log: existing table has different columns (allowed_from/allowed_until/booking_id)
-- We add the new columns our app needs alongside the existing ones

ALTER TABLE worker_access_log
  ADD COLUMN IF NOT EXISTS worker_name        TEXT,
  ADD COLUMN IF NOT EXISTS service_request_id UUID REFERENCES community_service_requests(id),
  ADD COLUMN IF NOT EXISTS access_start       TIMESTAMPTZ,
  ADD COLUMN IF NOT EXISTS access_end         TIMESTAMPTZ,
  ADD COLUMN IF NOT EXISTS status             TEXT DEFAULT 'active'
    CHECK (status IN ('active', 'expired', 'removed'));

-- Backfill access_start/access_end from existing allowed_from/allowed_until
UPDATE worker_access_log
SET
  access_start = allowed_from,
  access_end   = allowed_until,
  status       = CASE WHEN is_active THEN 'active' ELSE 'removed' END
WHERE access_start IS NULL AND allowed_from IS NOT NULL;

CREATE INDEX IF NOT EXISTS idx_wal_apt_status
  ON worker_access_log(apartment_id, status);
CREATE INDEX IF NOT EXISTS idx_wal_window
  ON worker_access_log(access_start, access_end);

-- Enable Realtime for both tables (safe to run even if already enabled)
DO $$
BEGIN
  BEGIN
    ALTER PUBLICATION supabase_realtime ADD TABLE apartment_workers;
  EXCEPTION WHEN others THEN NULL;
  END;
  BEGIN
    ALTER PUBLICATION supabase_realtime ADD TABLE worker_access_log;
  EXCEPTION WHEN others THEN NULL;
  END;
END $$;
