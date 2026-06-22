# Troubleshooting Guide - WynkWash Community App

## Issue: Can't Save Profile / Continue Button Not Working

### Symptoms
- Tap "Continue" on Complete Profile page
- Nothing happens, or shows error message
- Stays on the same page

### Common Errors

#### Error: "infinite recursion detected in policy for relation users"

**Cause:** RLS policies on the users table have circular references

**Solution:**

Run this SQL in Supabase SQL Editor:
```sql
-- Run: supabase/fix_rls_recursion.sql
```

This will:
- Remove all existing policies on users table
- Create simple, non-recursive policies
- Allow authenticated users to insert/update/select their own profile

Then test the app again.

#### Error: Other profile saving errors

### Diagnosis Steps

**Step 1: Check Console Logs**

Run the app with `flutter run` and watch for these logs when you tap Continue:

```
🔵 Saving profile for userId: xxx-xxx-xxx
🔵 Request body: {...}
🔵 Save profile response: 200 or 201 (success) or 4xx/5xx (error)
🔵 Response body: {...}
```

**Step 2: Identify the Error**

Common errors and their meanings:

| Status Code | Error Message | Meaning |
|-------------|---------------|---------|
| 401 | Unauthorized | Access token is invalid or expired |
| 403 | Forbidden | RLS policy is blocking the insert/update |
| 404 | Not Found | Users table doesn't exist |
| 409 | Conflict | Duplicate key violation |
| 422 | Unprocessable | Invalid data format or missing required fields |

### Solutions

#### Solution 1: Fix Users Table and RLS Policies

Run this SQL in Supabase SQL Editor:

```sql
-- Run: supabase/fix_users_table.sql
```

This will:
- Add missing columns (apartment_id, flat_number, flat_id)
- Add 'community_user' to user_role enum
- Fix RLS policies to allow inserts/updates
- Show you the current policies

#### Solution 2: Check Access Token

If you see "401 Unauthorized":

1. Check console logs for: `🔵 Session created. userId: xxx`
2. If userId is null, OTP verification didn't work
3. Sign out and try OTP flow again

#### Solution 3: Verify Apartment ID

If you see "422 Unprocessable" or "foreign key violation":

1. The apartment you selected doesn't exist in the database
2. Run the test data SQL again:
   ```sql
   -- Run: supabase/test_data.sql
   ```

#### Solution 4: Check Users Table Exists

Run this to verify:

```sql
SELECT tablename FROM pg_tables 
WHERE schemaname = 'public' 
  AND tablename = 'users';
```

If no results, you need to create the users table. Check if you have it in your other apps (wynk user app or worker app) and use the same schema.

### Quick Fix Script

If nothing else works, run these in order:

```sql
-- 1. Fix users table
-- Run: supabase/fix_users_table.sql

-- 2. Verify apartments exist
SELECT id, name FROM apartments WHERE is_active = true;

-- 3. Test insert manually
INSERT INTO users (id, name, apartment_id, flat_number, role)
VALUES (
  'test-user-id',
  'Test User',
  (SELECT id FROM apartments LIMIT 1),
  'A-101',
  'community_user'
);

-- If this works, the app should work too
-- Delete test user:
DELETE FROM users WHERE id = 'test-user-id';
```

## Issue: Apartment Dropdown is Empty

### Symptoms
- Complete Profile page loads
- Apartment search field is empty
- No results when typing

### Solutions

**Solution 1: Add Test Data**

```sql
-- Run: supabase/test_data.sql
```

**Solution 2: Check RLS Policy**

```sql
-- Verify apartments are readable
SELECT id, name, location FROM apartments WHERE is_active = true;

-- If you see results here but not in app, RLS is blocking
-- Check the policy:
SELECT * FROM pg_policies WHERE tablename = 'apartments';
```

**Solution 3: Check Network Logs**

In the app console, look for:
```
Failed to load apartments
```

If you see 401/403 errors, the access token is invalid.

## Issue: After OTP, Goes Back to Login Screen

### Symptoms
- Enter OTP and verify
- Instead of going to Complete Profile, returns to login

### Solution

This happens when `profile_complete` flag is already set.

**Clear app data:**

```bash
# Option 1: Sign out in app
# Tap "Sign Out" button

# Option 2: Uninstall and reinstall
flutter clean
flutter run
```

**Or manually clear SharedPreferences:**

```dart
// Add this temporarily to main.dart
final prefs = await SharedPreferences.getInstance();
await prefs.clear();
```

## Issue: OTP Not Sending

See TESTING_PHASE_1_3.md for OTP troubleshooting.

## Issue: View Login Not Working

### Symptoms
- Enter view_casagrande / test123
- Shows "Invalid login ID" or error

### Solutions

**Solution 1: Verify View Login Exists**

```sql
SELECT login_handle, apartment_id, is_active 
FROM apartment_view_logins 
WHERE login_handle = 'view_casagrande';
```

If no results, run:
```sql
-- Run: supabase/test_data.sql
```

**Solution 2: Check verify_view_login Function**

```sql
-- Test the function directly
SELECT verify_view_login('view_casagrande', 'test123');

-- Should return JSON with apartment details
```

If this fails, run:
```sql
-- Run: supabase/migrations/20260427000001_view_login_function.sql
```

## Getting More Help

If none of these solutions work:

1. Copy the console logs (all the 🔵 and 🟢 messages)
2. Copy any error messages from the app
3. Run this diagnostic query and share results:

```sql
-- Diagnostic query
SELECT 
  'users table' as check_name,
  CASE WHEN EXISTS (SELECT FROM pg_tables WHERE tablename = 'users') 
    THEN '✅ EXISTS' ELSE '❌ MISSING' END as status
UNION ALL
SELECT 
  'apartments table',
  CASE WHEN EXISTS (SELECT FROM pg_tables WHERE tablename = 'apartments') 
    THEN '✅ EXISTS' ELSE '❌ MISSING' END
UNION ALL
SELECT 
  'apartment_view_logins table',
  CASE WHEN EXISTS (SELECT FROM pg_tables WHERE tablename = 'apartment_view_logins') 
    THEN '✅ EXISTS' ELSE '❌ MISSING' END
UNION ALL
SELECT 
  'apartments count',
  COUNT(*)::text || ' apartments' FROM apartments WHERE is_active = true
UNION ALL
SELECT 
  'view logins count',
  COUNT(*)::text || ' logins' FROM apartment_view_logins WHERE is_active = true;
```

Share all this information for further debugging.
