-- ============================================================
-- Fix apartment_view_logins table
-- Run this if you're getting "column password_hash does not exist"
-- ============================================================

-- Drop the existing table (this will remove any data in it)
DROP TABLE IF EXISTS apartment_view_logins CASCADE;

-- Recreate with correct structure
CREATE TABLE apartment_view_logins (
  id            UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  login_handle  TEXT NOT NULL UNIQUE,
  password_hash TEXT NOT NULL,
  apartment_id  UUID NOT NULL REFERENCES apartments(id) ON DELETE CASCADE,
  created_by    UUID REFERENCES users(id),
  is_active     BOOLEAN NOT NULL DEFAULT true,
  last_login_at TIMESTAMPTZ,
  created_at    TIMESTAMPTZ NOT NULL DEFAULT now()
);

-- Recreate index
CREATE INDEX IF NOT EXISTS idx_view_logins_handle ON apartment_view_logins(login_handle);

-- Enable RLS
ALTER TABLE apartment_view_logins ENABLE ROW LEVEL SECURITY;

-- Recreate RLS policy
DROP POLICY IF EXISTS "view_logins_deny_all" ON apartment_view_logins;
CREATE POLICY "view_logins_deny_all" ON apartment_view_logins
  FOR ALL TO authenticated
  USING (false);

-- Verify the table structure
SELECT 
  column_name,
  data_type,
  is_nullable
FROM information_schema.columns
WHERE table_schema = 'public'
  AND table_name = 'apartment_view_logins'
ORDER BY ordinal_position;

-- You should see these columns:
-- id, login_handle, password_hash, apartment_id, created_by, is_active, last_login_at, created_at
