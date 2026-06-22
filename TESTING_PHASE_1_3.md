# Phase 1-3 Testing Guide

This document contains complete instructions for testing the WynkWash Community App authentication flows (Phase 1-3).

## Prerequisites

1. ✅ Supabase project is set up
2. ✅ Two SQL migration files have been run:
   - `supabase/migrations/20260427000000_community_schema.sql`
   - `supabase/migrations/20260427000001_view_login_function.sql`
3. ✅ Edge functions (`send-otp`, `verify-otp`, `check-phone`) are deployed from wynk app
4. ✅ Flutter app is running on your device
5. ⏳ Test data needs to be created (see below)

## Step 1: Create Test Data

Run this SQL in your Supabase SQL Editor to create test apartment and view login:

```sql
-- Insert test apartment "Casa Grande"
INSERT INTO apartments (id, name, address, city, pincode, location, total_flats, is_active)
VALUES (
  '11111111-1111-1111-1111-111111111111',
  'Casa Grande',
  '123 Main Street, Koramangala',
  'Bangalore',
  '560034',
  'Koramangala, Bangalore',
  120,
  true
)
ON CONFLICT (id) DO NOTHING;

-- Insert test view login for Casa Grande
-- Password: test123 (bcrypt hash below)
INSERT INTO apartment_view_logins (
  id,
  login_handle,
  password_hash,
  apartment_id,
  is_active
)
VALUES (
  '22222222-2222-2222-2222-222222222222',
  'view_casagrande',
  '$2a$10$N9qo8uLOickgx2ZMRZoMyeIjZAgcfl7p92ldGxad68LJZdL17lhWy',
  '11111111-1111-1111-1111-111111111111',
  true
)
ON CONFLICT (login_handle) DO NOTHING;
```

**Note:** The password hash above is for `test123`. If you need a different password, generate a bcrypt hash using an online tool or Node.js:
```javascript
const bcrypt = require('bcrypt');
console.log(bcrypt.hashSync('your_password', 10));
```

## Step 2: Test Resident Flow (New User Signup)

### Test Scenario: New resident signing up

**Steps:**
1. Open app → Login screen appears with two tabs
2. Ensure "Resident" tab is selected (should be default)
3. Enter your real 10-digit phone number (e.g., `9150050261`)
4. Tap "Next" button
5. Wait for OTP SMS to arrive (check your phone)
6. Enter the 6-digit OTP received
7. Tap "Verify" button

**Expected Result:**
- ✅ OTP is sent successfully (check console logs: "🔵 OTP sent successfully")
- ✅ After verification, navigates to Complete Profile page
- ✅ Profile page shows: Name field, Email field, Apartment search, Flat number field

**On Complete Profile Page:**
8. Enter your name (e.g., "John Doe")
9. Enter email (optional, e.g., "john@example.com")
10. Tap on Apartment search field
11. Type "Casa" in the search box
12. Select "Casa Grande" from dropdown
13. Enter flat number (e.g., "A-204")
14. Tap "Continue" button

**Expected Result:**
- ✅ Apartment dropdown shows "Casa Grande" with location details
- ✅ After tapping Continue, navigates to success screen
- ✅ Success screen shows green checkmark and your phone number
- ✅ "Sign Out" button is visible

## Step 3: Test View Only Flow (Secretary Login)

### Test Scenario: Secretary/watchman logging in

**Steps:**
1. If logged in, tap "Sign Out" to return to login screen
2. Tap "Secretary / View" tab at the top
3. Tap "Enter Login ID" button
4. View Login page opens
5. Enter Login ID: `view_casagrande`
6. Enter Password: `test123`
7. Tap "Login" button

**Expected Result:**
- ✅ View Login page opens with two input fields
- ✅ After login, navigates to View Dashboard
- ✅ Dashboard shows apartment icon and "Casa Grande" text
- ✅ Shows "View Dashboard — Phase 9" subtitle
- ✅ "Sign Out" button is visible

## Step 4: Test Edge Cases

### 4.1 Wrong OTP (Resident Flow)

**Steps:**
1. Start resident flow, enter phone, request OTP
2. Enter wrong OTP (e.g., `000000`)
3. Tap "Verify"

**Expected Result:**
- ❌ Shows error message: "Invalid OTP" or "OTP verification failed"
- Shows remaining attempts (e.g., "4 attempts remaining")
- After 5 wrong attempts, should lock for 15 minutes

### 4.2 Wrong View Login Credentials

**Steps:**
1. Go to View Login page
2. Enter wrong login ID: `view_wrong`
3. Enter any password
4. Tap "Login"

**Expected Result:**
- ❌ Shows error message: "Invalid login ID" or "Invalid credentials"
- Stays on login page

### 4.3 Apartment Search Filtering

**Steps:**
1. Complete resident OTP verification
2. On Complete Profile page, tap apartment search
3. Type partial text: "casa"
4. Type different text: "grande"
5. Type location: "koramangala"

**Expected Result:**
- ✅ Dropdown filters apartments based on name OR location
- ✅ Shows matching apartments with location and flat count
- ✅ Shows "No apartments found" if no matches

### 4.4 Sign Out and Session Clearing

**Steps:**
1. From success screen or view dashboard
2. Tap "Sign Out" button
3. App returns to login screen
4. Close and reopen app

**Expected Result:**
- ✅ Returns to login screen immediately
- ✅ Session is cleared (no auto-login)
- ✅ After reopening app, shows login screen (not success screen)

### 4.5 Existing User Login

**Steps:**
1. After completing signup once, sign out
2. Enter the same phone number again
3. Request OTP and verify

**Expected Result:**
- ✅ OTP is sent and verified
- ✅ Goes directly to success screen (skips Complete Profile)
- ✅ Shows your previously saved phone number

## Troubleshooting

### Issue: OTP Not Sending

**Symptoms:** Error message "Failed to send OTP" or "phone_provider_disabled"

**Solutions:**
- Check that `send-otp` edge function is deployed in Supabase
- Verify phone number format (app normalizes to `91XXXXXXXXXX`)
- Check Supabase Edge Function logs for errors
- Ensure you're using a real phone number (not test mode)

**Check logs:**
```bash
# In your terminal
flutter run
# Look for console output:
# 🔵 Sending OTP to 919150050261
# 🔵 send-otp response: 200
# 🔵 OTP sent successfully
```

### Issue: OTP Invalid/Expired

**Symptoms:** "Invalid OTP" or "Token expired" error

**Solutions:**
- OTPs expire after 5-10 minutes (check your edge function config)
- Request a new OTP if expired
- Ensure you're entering the correct 6-digit code
- Check Supabase logs for verification errors

**Check logs:**
```bash
# Look for:
# 🔵 Verifying OTP for 919150050261, mode: register
# 🔵 verify-otp response: 200
# 🔵 Session created. userId: xxx-xxx-xxx
```

### Issue: Apartment Not Showing in Dropdown

**Symptoms:** Empty dropdown or "No apartments found"

**Solutions:**
- Verify test data SQL was run successfully in Supabase
- Check that apartment has `is_active = true`
- Check network logs for API errors (401/403)
- Verify RLS policy allows authenticated users to read apartments

**Verify in Supabase:**
```sql
SELECT id, name, location, is_active FROM apartments WHERE name = 'Casa Grande';
```

### Issue: Profile Not Saving

**Symptoms:** Error when tapping "Continue" on Complete Profile page

**Solutions:**
- Check that user has valid access token (check console logs)
- Verify RLS policies allow user to insert/update their profile
- Check network logs for 401/403 errors
- Ensure apartment_id is valid UUID

**Check logs:**
```bash
# Look for:
# 🔵 Session created. userId: xxx-xxx-xxx
# If userId is null, OTP verification didn't work properly
```

### Issue: After OTP Goes Back to Login Screen

**Symptoms:** After entering OTP, returns to login instead of Complete Profile

**Solutions:**
- This happens when `profile_complete` flag is already set
- Clear app data or SharedPreferences
- Check console logs for routing decision

**Clear app data:**
```bash
# Android
flutter run
# Then in app, sign out completely
# Or uninstall and reinstall app
```

### Issue: Phone Number Not Visible in Input Field

**Symptoms:** Can't see what you're typing in phone field

**Solutions:**
- This is a UI issue with text color
- The number is being entered, just not visible
- Check that theme has proper input text color
- Try typing and tapping Next anyway

## Console Log Reference

When testing, watch for these console logs to understand what's happening:

```
🔵 Sending OTP to 919150050261          → OTP request sent
🔵 send-otp response: 200                → OTP sent successfully
🔵 Verifying OTP for 919150050261       → OTP verification started
🔵 verify-otp response: 200              → OTP verified
🔵 Response data: {user_id: xxx, ...}    → Session data received
🔵 Session created. userId: xxx          → Session saved locally
🟢 _checkAuth called (key: 1)            → Router checking auth state
🟢 isLoggedIn: true, userId: xxx         → User is logged in
🟢 profileComplete: false                → Profile not complete
🟢 Routing to: profileIncomplete         → Going to Complete Profile page
```

## Current Status

✅ Phase 1: Database schema created and migrated
✅ Phase 2: Flutter project structure complete
✅ Phase 3: Auth flows implemented
- ✅ Resident login with phone OTP
- ✅ View-only login with credentials
- ✅ Complete profile with apartment search
- ✅ Session management with SharedPreferences
⏳ Testing: Ready for user testing after test data is created

## Next Steps After Testing

Once all tests pass:
1. Confirm OTP flow works end-to-end
2. Confirm view login works
3. Confirm apartment search and profile completion works
4. Report any issues or bugs found
5. Ready to proceed to Phase 4 (Resident Onboarding) when requested
