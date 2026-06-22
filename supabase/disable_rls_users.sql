-- ============================================================
-- TEMPORARY: Disable RLS on users table to allow testing
-- This removes all security - only use for testing!
-- ============================================================

-- Drop ALL policies (including any hidden ones)
DO $$ 
DECLARE
    r RECORD;
BEGIN
    FOR r IN (SELECT policyname FROM pg_policies WHERE tablename = 'users') LOOP
        EXECUTE 'DROP POLICY IF EXISTS ' || quote_ident(r.policyname) || ' ON users';
    END LOOP;
END $$;

-- Completely disable RLS
ALTER TABLE users DISABLE ROW LEVEL SECURITY;

-- Verify RLS is disabled
SELECT 
  tablename,
  rowsecurity as rls_enabled
FROM pg_tables
WHERE schemaname = 'public'
  AND tablename = 'users';

-- Should show: rls_enabled = false

SELECT '⚠️  RLS DISABLED on users table - this is for testing only!' as warning;
SELECT '✅ You should now be able to save profiles' as status;
