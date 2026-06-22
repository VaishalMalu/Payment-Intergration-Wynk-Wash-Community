-- ============================================================
-- Verify that all required tables exist
-- Run this BEFORE running test_data.sql
-- ============================================================

-- Check if tables exist
SELECT 
  table_name,
  CASE 
    WHEN table_name IN (
      SELECT tablename FROM pg_tables 
      WHERE schemaname = 'public'
    ) THEN '✅ EXISTS'
    ELSE '❌ MISSING'
  END as status
FROM (
  VALUES 
    ('apartments'),
    ('apartment_flats'),
    ('flat_vehicles'),
    ('community_subscriptions'),
    ('subscription_wash_days'),
    ('wash_skips'),
    ('apartment_workers'),
    ('apartment_view_logins'),
    ('one_time_bookings'),
    ('worker_access_log')
) AS required_tables(table_name)
ORDER BY table_name;

-- Check apartment_view_logins columns
SELECT 
  column_name,
  data_type,
  is_nullable
FROM information_schema.columns
WHERE table_schema = 'public'
  AND table_name = 'apartment_view_logins'
ORDER BY ordinal_position;

-- If you see "❌ MISSING" for any table, you need to run:
-- supabase/migrations/20260427000000_community_schema.sql
