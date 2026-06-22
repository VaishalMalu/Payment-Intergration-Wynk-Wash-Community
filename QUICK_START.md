# Quick Start - Testing Phase 1-3

## What You Need to Do Now

### Step 0: Verify Current State

First, check if migrations were already run:

```sql
-- Run this in Supabase SQL Editor:
SELECT tablename FROM pg_tables 
WHERE schemaname = 'public' 
  AND tablename IN ('apartments', 'apartment_view_logins')
ORDER BY tablename;
```

**If you see both tables listed:** Skip to Step 2 (Add Test Data)
**If you see no tables or only some tables:** Continue to Step 1

### 1. Run Database Migrations

Open Supabase SQL Editor and run these files **in order**:

**First migration (creates all tables):**
```
supabase/migrations/20260427000000_community_schema.sql
```
Copy the entire file content and paste into SQL Editor, then click "Run"

**Second migration (creates view login function):**
```
supabase/migrations/20260427000001_view_login_function.sql
```

**Third migration (adds missing columns):**
```
supabase/migrations/20260427000002_add_apartment_columns.sql
```

**Verify migrations worked:**
```sql
-- Run this to verify:
SELECT tablename FROM pg_tables 
WHERE schemaname = 'public' 
  AND tablename LIKE '%apartment%'
ORDER BY tablename;

-- Should show:
-- apartment_flats
-- apartment_view_logins
-- apartment_workers
-- apartments
```

### 2. Add Test Data

Run this file in Supabase SQL Editor:

```
supabase/test_data.sql
```

This creates:
- Test apartment: "Casa Grande" in Koramangala, Bangalore
- Test view login: `view_casagrande` / `test123`

### 3. Test the App

#### Resident Flow:
1. Open app
2. Enter your phone number (10 digits)
3. Tap "Next" → receive OTP
4. Enter OTP → tap "Verify"
5. Fill profile:
   - Name: Your name
   - Apartment: Search "Casa" → select "Casa Grande"
   - Flat: e.g., "A-204"
6. Tap "Continue"
7. Should see success screen ✅

#### Secretary Flow:
1. Tap "Secretary / View" tab
2. Tap "Enter Login ID"
3. Login ID: `view_casagrande`
4. Password: `test123`
5. Tap "Login"
6. Should see view dashboard ✅

## What to Check

✅ OTP is sent and received on your phone
✅ OTP verification works
✅ Complete Profile page shows apartment dropdown
✅ "Casa Grande" appears in search results
✅ Profile saves successfully
✅ Success screen shows your phone number
✅ View login works with credentials
✅ Sign out returns to login screen

## If Something Doesn't Work

### Error: "column password_hash does not exist"

This means the table was created with wrong columns. Fix it:

1. Run `supabase/diagnose_table.sql` to see what columns exist
2. Run `supabase/fix_view_logins_table.sql` to recreate the table correctly
3. Then run `supabase/test_data.sql` again

### Error: Can't save profile / Continue button not working

1. Run `supabase/fix_users_table.sql` to fix RLS policies
2. Check console logs for error details
3. See `TROUBLESHOOTING.md` for detailed solutions

### Other Issues

See `TROUBLESHOOTING.md` for comprehensive troubleshooting guide

Common issues:
- OTP not sending → Check edge functions are deployed
- Apartment not showing → Run test_data.sql
- Profile not saving → Check console logs for errors
- Phone number not visible → It's being entered, just not visible (UI issue)

## Console Logs to Watch

```
🔵 Sending OTP to 919150050261
🔵 send-otp response: 200
🔵 OTP sent successfully
🔵 Verifying OTP for 919150050261
🔵 verify-otp response: 200
🔵 Session created. userId: xxx-xxx-xxx
🟢 Routing to: profileIncomplete
```

## What's Built (Phase 1-3)

✅ Database schema with all tables
✅ Resident login with phone OTP
✅ View-only login with credentials
✅ Complete profile with apartment search
✅ Session management
✅ Sign out functionality

## What's NOT Built Yet

❌ Subscription plans (Phase 4)
❌ Home screen (Phase 6)
❌ Slot selection (Phase 7)
❌ One-time bookings (Phase 8)
❌ View dashboard (Phase 9)
❌ Notifications (Phase 10)

## Next Steps

After testing Phase 1-3 successfully, let me know if you want to:
1. Fix any bugs found during testing
2. Proceed to Phase 4 (Subscription Plans)
3. Make any changes to the current implementation
