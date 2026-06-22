-- ============================================================
-- Diagnostic Query - Check apartment_view_logins table structure
-- Run this to see what columns actually exist
-- ============================================================

-- Check if table exists
SELECT 
  CASE 
    WHEN EXISTS (
      SELECT FROM pg_tables 
      WHERE schemaname = 'public' 
        AND tablename = 'apartment_view_logins'
    ) THEN '✅ Table EXISTS'
    ELSE '❌ Table DOES NOT EXIST'
  END as table_status;

-- Show all columns in the table
SELECT 
  column_name,
  data_type,
  character_maximum_length,
  is_nullable,
  column_default
FROM information_schema.columns
WHERE table_schema = 'public'
  AND table_name = 'apartment_view_logins'
ORDER BY ordinal_position;

-- If you see different column names, we need to fix the migration
