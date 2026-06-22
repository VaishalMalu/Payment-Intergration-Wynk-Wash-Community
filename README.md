# WynkWash Community App

A Flutter mobile application for managing car wash services in residential apartments. Built for residents to subscribe to wash plans and for apartment staff to manage operations.

## 🎯 Project Status

**Phase 1-3: Complete ✅**
- Authentication system (Resident + Secretary/View-only)
- Database schema with 10 tables
- Profile management with apartment search
- Session management

**Phase 4-10: Planned**
- Subscription plans & payment
- Home screen with wash schedule
- Slot selection & booking
- View dashboard for apartment staff
- Notifications

## 🚀 Features (Phase 1-3)

### For Residents
- ✅ Phone number + OTP authentication
- ✅ Profile completion with apartment selection
- ✅ Searchable apartment dropdown
- ✅ Session persistence
- ✅ Sign out functionality

### For Apartment Staff (Secretary/View-Only)
- ✅ Credential-based login (login_handle + password)
- ✅ View apartment dashboard
- ✅ Secure access via RPC function

## 🛠️ Tech Stack

- **Frontend:** Flutter 3.x
- **Backend:** Supabase (PostgreSQL + Edge Functions)
- **Authentication:** Custom OTP via Edge Functions + Token-based auth
- **State Management:** StatefulWidget with SharedPreferences
- **HTTP Client:** http package

## 📋 Prerequisites

- Flutter SDK 3.x or higher
- Dart 3.x or higher
- Supabase account
- Android Studio / VS Code
- Git

## 🔧 Setup Instructions

### 1. Clone the Repository

```bash
git clone <your-repo-url>
cd wynk_community
```

### 2. Install Dependencies

```bash
flutter pub get
```

### 3. Configure Supabase

Create a `.env` file in the root directory:

```env
SUPABASE_URL=your_supabase_project_url
SUPABASE_ANON_KEY=your_supabase_anon_key
```

Update `lib/config/supabase_config.dart` with your credentials.

### 4. Run Database Migrations

In your Supabase SQL Editor, run these files in order:

```sql
-- 1. Create all tables
supabase/migrations/20260427000000_community_schema.sql

-- 2. Create view login function
supabase/migrations/20260427000001_view_login_function.sql

-- 3. Add apartment columns
supabase/migrations/20260427000002_add_apartment_columns.sql

-- 4. Add test data
supabase/test_data.sql

-- 5. Fix RLS (if needed)
supabase/disable_rls_users.sql
```

### 5. Deploy Edge Functions

Ensure these edge functions are deployed in your Supabase project:
- `send-otp` - Sends OTP via SMS
- `verify-otp` - Verifies OTP and creates/updates user
- `check-phone` - Checks if phone number exists

### 6. Run the App

```bash
flutter run
```

## 📱 Testing

### Test Credentials

**Resident Login:**
- Use any real phone number
- OTP will be sent via SMS

**Secretary/View Login:**
- Login ID: `view_casagrande`
- Password: `test123`

### Test Apartment
- Name: Casa Grande
- Location: Koramangala, Bangalore

### Run All Tests

See `TEST_RESULTS.md` for complete test cases and results.

## 📁 Project Structure

```
lib/
├── main.dart                          # App entry point
├── app.dart                           # Router with auth state management
├── config/
│   └── supabase_config.dart          # Supabase configuration
├── core/
│   ├── theme/
│   │   └── theme.dart                # App theme
│   └── services/
│       ├── auth_api_service.dart     # OTP & view login API calls
│       └── auth_service.dart         # Auth service wrapper
└── auth/
    ├── login_page.dart               # Login with Resident/Secretary toggle
    ├── verify_otp_page.dart          # OTP verification
    ├── view_login_page.dart          # Secretary login
    └── complete_profile_page.dart    # Profile completion with apartment search

supabase/
├── migrations/                        # Database migrations
│   ├── 20260427000000_community_schema.sql
│   ├── 20260427000001_view_login_function.sql
│   └── 20260427000002_add_apartment_columns.sql
├── test_data.sql                     # Test data (apartment + view login)
└── fix scripts/                      # Troubleshooting SQL scripts
```

## 🗄️ Database Schema

### Core Tables
- `apartments` - Apartment buildings
- `apartment_flats` - Individual flats
- `flat_vehicles` - Cars registered per flat
- `users` - User profiles (extended with apartment_id, flat_number)
- `community_subscriptions` - Wash subscriptions
- `subscription_wash_days` - Allocated wash days
- `wash_skips` - Skipped wash days
- `apartment_workers` - Workers assigned to apartments
- `apartment_view_logins` - Secretary/staff login credentials
- `one_time_bookings` - One-time service bookings
- `worker_access_log` - Dynamic worker access control

## 🔐 Security Notes

⚠️ **Current Limitations (Phase 1-3):**
- RLS disabled on users table (for testing)
- View login uses plain text passwords
- No rate limiting on OTP requests

🔒 **Before Production:**
- Re-enable RLS with proper policies
- Implement bcrypt password hashing
- Add rate limiting
- Add input validation on backend
- Enable HTTPS only

## 📚 Documentation

- `QUICK_START.md` - Quick setup and testing guide
- `TESTING_PHASE_1_3.md` - Detailed testing instructions
- `TEST_RESULTS.md` - Test results and summary
- `TROUBLESHOOTING.md` - Common issues and solutions
- `PHASE_1_3_COMPLETE.md` - Phase 1-3 completion summary

## 🐛 Known Issues

- Debug print statements still in code
- No offline mode
- Basic error messages
- No retry logic for failed requests

## 🚧 Roadmap

### Phase 4: Resident Onboarding
- Vehicle registration
- Subscription plan selection (Ultra vs Ultra Pro)
- Payment integration
- Pricing display with discounts

### Phase 5: Subscription Plans
- Plan comparison
- Bundle discounts
- Mid-plan upgrades
- Payment processing

### Phase 6: Home Screen
- Active subscription card
- Today's wash status
- Skip toggle (max 3/month)
- Upcoming wash schedule
- Upgrade nudge

### Phase 7: Slot Selection
- 6 time slots
- Ultra Pro: selectable slots
- Ultra: view-only with upgrade prompt

### Phase 8: One-Time Bookings
- Service list (Interior Clean, Car Spa, etc.)
- Date + slot picker
- Auto worker assignment
- Dynamic access control

### Phase 9: View Dashboard
- Flat search (by number, owner, car)
- Flat detail view
- Allowed workers list
- Real-time worker status
- Suspension notifications

### Phase 10: Notifications
- Wash completed
- Worker suspended/added
- Skip confirmation
- Subscription expiry
- Upgrade nudges

## 🤝 Contributing

This is a private project for WynkWash. Contact the team for contribution guidelines.

## 📄 License

Proprietary - All rights reserved by WynkWash

## 👥 Team

Built by the WynkWash development team.

## 📞 Support

For issues or questions, contact: [your-email@wynkwash.com]

---

**Last Updated:** April 27, 2026
**Version:** 1.0.0 (Phase 1-3 Complete)
