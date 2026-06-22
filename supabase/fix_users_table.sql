-- ============================================================
-- Fix users table for community app
-- Run this if profile saving fails
-- ============================================================

-- Check if users table exists
SELECT 
  CASE 
    WHEN EXISTS (
      SELECT FROM pg_tables 
      WHERE schemaname = 'public' 
        AND tablename = 'users'
    ) THEN '✅ users table EXISTS'
    ELSE '❌ users table DOES NOT EXIST - need to create it'
  END as table_status;

-- Show current columns in users table
SELECT 
  column_name,
  data_type,
  is_nullable
FROM information_schema.columns
WHERE table_schema = 'public'
  AND table_name = 'users'
ORDER BY ordinal_position;

-- Add community-specific columns if they don't exist
ALTER TABLE users
  ADD COLUMN IF NOT EXISTS apartment_id UUID REFERENCES apartments(id),
  ADD COLUMN IF NOT EXISTS flat_number TEXT,
  ADD COLUMN IF NOT EXISTS flat_id UUID;

-- Check if user_role enum has community_user
DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_type t
    JOIN pg_enum e ON t.oid = e.enumtypid
    WHERE t.typname = 'user_role' AND e.enumlabel = 'community_user'
  ) THEN
    -- Add community_user to enum if it doesn't exist
    ALTER TYPE user_role ADD VALUE IF NOT EXISTS 'community_user';
  END IF;
END $$;

-- Drop existing RLS policies that might block inserts
DROP POLICY IF EXISTS "users_own_profile" ON users;
DROP POLICY IF EXISTS "users_insert_own" ON users;
DROP POLICY IF EXISTS "users_update_own" ON users;

-- Create permissive RLS policies for community users
CREATE POLICY "users_insert_own" ON users
  FOR INSERT TO authenticated
  WITH CHECK (auth.uid() = id);

CREATE POLICY "users_update_own" ON users
  FOR UPDATE TO authenticated
  USING (auth.uid() = id)
  WITH CHECK (auth.uid() = id);

CREATE POLICY "users_select_own" ON users
  FOR SELECT TO authenticated
  USING (auth.uid() = id);

-- Verify RLS is enabled
ALTER TABLE users ENABLE ROW LEVEL SECURITY;

-- Show final policies
SELECT 
  schemaname,
  tablename,
  policyname,
  permissive,
  roles,
  cmd
FROM pg_policies
WHERE tablename = 'users'
ORDER BY policyname;

-- Success message
SELECT '✅ Users table is now configured for community app' as status;
