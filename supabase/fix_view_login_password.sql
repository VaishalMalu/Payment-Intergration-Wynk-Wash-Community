-- ============================================================
-- Fix view login password to plain text
-- The verify_view_login function expects plain text, not bcrypt hash
-- ============================================================

-- Update existing view login to use plain text password
UPDATE apartment_view_logins
SET password_hash = 'test123'
WHERE login_handle = 'view_casagrande';

-- Verify it was updated
SELECT 
  login_handle,
  password_hash,
  is_active,
  apartment_id
FROM apartment_view_logins
WHERE login_handle = 'view_casagrande';

-- Should show: password_hash = 'test123'

SELECT '✅ View login password updated to plain text' as status;
