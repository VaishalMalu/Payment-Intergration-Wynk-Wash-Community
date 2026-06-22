-- ============================================================
-- Show all RLS policies on users table
-- Run this to see what policies exist and might be causing recursion
-- ============================================================

-- Show all policies on users table
SELECT 
  schemaname,
  tablename,
  policyname,
  permissive,
  roles,
  cmd,
  qual as using_expression,
  with_check as with_check_expression
FROM pg_policies
WHERE tablename = 'users'
ORDER BY policyname;

-- Show if RLS is enabled
SELECT 
  tablename,
  rowsecurity as rls_enabled
FROM pg_tables
WHERE schemaname = 'public'
  AND tablename = 'users';

-- If you see multiple policies or complex USING/WITH CHECK expressions,
-- that's likely causing the recursion
