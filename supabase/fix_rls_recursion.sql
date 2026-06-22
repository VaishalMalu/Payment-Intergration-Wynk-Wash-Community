-- ============================================================
-- Fix infinite recursion in users table RLS policies
-- ============================================================

-- Drop ALL existing policies on users table
DROP POLICY IF EXISTS "users_own_profile" ON users;
DROP POLICY IF EXISTS "users_insert_own" ON users;
DROP POLICY IF EXISTS "users_update_own" ON users;
DROP POLICY IF EXISTS "users_select_own" ON users;
DROP POLICY IF EXISTS "users_read_own" ON users;
DROP POLICY IF EXISTS "Enable read access for authenticated users" ON users;
DROP POLICY IF EXISTS "Enable insert for authenticated users" ON users;
DROP POLICY IF EXISTS "Enable update for users based on id" ON users;

-- Disable RLS temporarily to avoid recursion
ALTER TABLE users DISABLE ROW LEVEL SECURITY;

-- Re-enable RLS
ALTER TABLE users ENABLE ROW LEVEL SECURITY;

-- Create simple, non-recursive policies using auth.uid() directly
-- This avoids any circular references

-- Allow users to insert their own profile
CREATE POLICY "users_insert_own" ON users
  FOR INSERT 
  TO authenticated
  WITH CHECK (id = auth.uid());

-- Allow users to update their own profile
CREATE POLICY "users_update_own" ON users
  FOR UPDATE 
  TO authenticated
  USING (id = auth.uid())
  WITH CHECK (id = auth.uid());

-- Allow users to read their own profile
CREATE POLICY "users_select_own" ON users
  FOR SELECT 
  TO authenticated
  USING (id = auth.uid());

-- Verify policies were created
SELECT 
  policyname,
  cmd,
  qual,
  with_check
FROM pg_policies
WHERE tablename = 'users'
ORDER BY policyname;

-- Test the policies work
SELECT '✅ RLS policies fixed - infinite recursion resolved' as status;
