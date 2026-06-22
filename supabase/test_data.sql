-- ============================================================
-- WynkWash Community App - Test Data
-- Run this SQL in Supabase SQL Editor after running all migrations
-- ============================================================

-- IMPORTANT: Make sure you've run these migrations first:
-- 1. supabase/migrations/20260427000000_community_schema.sql
-- 2. supabase/migrations/20260427000001_view_login_function.sql
-- 3. supabase/migrations/20260427000002_add_apartment_columns.sql

-- Verify tables exist before inserting data
DO $$
BEGIN
  IF NOT EXISTS (SELECT FROM pg_tables WHERE schemaname = 'public' AND tablename = 'apartments') THEN
    RAISE EXCEPTION 'Table "apartments" does not exist. Please run migration 20260427000000_community_schema.sql first.';
  END IF;
  
  IF NOT EXISTS (SELECT FROM pg_tables WHERE schemaname = 'public' AND tablename = 'apartment_view_logins') THEN
    RAISE EXCEPTION 'Table "apartment_view_logins" does not exist. Please run migration 20260427000000_community_schema.sql first.';
  END IF;
END $$;

-- First, ensure the apartments table has the required columns
-- (This is also in migration 20260427000002_add_apartment_columns.sql)
ALTER TABLE apartments
  ADD COLUMN IF NOT EXISTS location TEXT,
  ADD COLUMN IF NOT EXISTS total_flats INT;

-- Insert test apartment "Casa Grande"
INSERT INTO apartments (
  id,
  name,
  address,
  city,
  pincode,
  location,
  total_flats,
  is_active
)
VALUES (
  '11111111-1111-1111-1111-111111111111',
  'Casa Grande',
  '123 Main Street, Koramangala',
  'Bangalore',
  '560034',
  'Koramangala, Bangalore',
  120,
  true
)
ON CONFLICT (id) DO UPDATE SET
  name = EXCLUDED.name,
  address = EXCLUDED.address,
  city = EXCLUDED.city,
  pincode = EXCLUDED.pincode,
  location = EXCLUDED.location,
  total_flats = EXCLUDED.total_flats,
  is_active = EXCLUDED.is_active;

-- Insert test view login for Casa Grande
-- Login ID: view_casagrande
-- Password: test123 (stored as plain text for now)
INSERT INTO apartment_view_logins (
  id,
  login_handle,
  password_hash,
  apartment_id,
  is_active
)
VALUES (
  '22222222-2222-2222-2222-222222222222',
  'view_casagrande',
  'test123',
  '11111111-1111-1111-1111-111111111111',
  true
)
ON CONFLICT (login_handle) DO UPDATE SET
  password_hash = EXCLUDED.password_hash,
  apartment_id = EXCLUDED.apartment_id,
  is_active = EXCLUDED.is_active;

-- Verify the data was inserted
SELECT 
  'Apartments' as table_name,
  COUNT(*) as count,
  STRING_AGG(name, ', ') as names
FROM apartments
WHERE is_active = true
UNION ALL
SELECT 
  'View Logins' as table_name,
  COUNT(*) as count,
  STRING_AGG(login_handle, ', ') as names
FROM apartment_view_logins
WHERE is_active = true;

-- Expected output:
-- table_name    | count | names
-- --------------|-------|------------------
-- Apartments    | 1+    | Casa Grande, ...
-- View Logins   | 1+    | view_casagrande, ...
