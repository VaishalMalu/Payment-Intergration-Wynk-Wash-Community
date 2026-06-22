-- ============================================================
-- Debug users table - show everything
-- ============================================================

-- 1. Check if table exists
SELECT 
  'Table exists' as check_type,
  CASE WHEN EXISTS (SELECT FROM pg_tables WHERE tablename = 'users') 
    THEN '✅ YES' ELSE '❌ NO' END as result;

-- 2. Show all columns
SELECT 
  'Columns' as info,
  column_name,
  data_type,
  is_nullable
FROM information_schema.columns
WHERE table_schema = 'public'
  AND table_name = 'users'
ORDER BY ordinal_position;

-- 3. Show RLS status
SELECT 
  'RLS Status' as info,
  tablename,
  CASE WHEN rowsecurity THEN '🔒 ENABLED' ELSE '🔓 DISABLED' END as rls_status
FROM pg_tables
WHERE schemaname = 'public'
  AND tablename = 'users';

-- 4. Show ALL policies
SELECT 
  'Policy' as info,
  policyname,
  cmd,
  permissive,
  roles::text,
  LEFT(qual::text, 100) as using_clause,
  LEFT(with_check::text, 100) as with_check_clause
FROM pg_policies
WHERE tablename = 'users'
ORDER BY policyname;

-- 5. Count policies
SELECT 
  'Policy Count' as info,
  COUNT(*)::text || ' policies found' as result
FROM pg_policies
WHERE tablename = 'users';

-- If you see multiple policies with complex USING/WITH CHECK clauses,
-- that's causing the recursion
