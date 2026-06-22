# WynkWash Community App - Remaining Phases (4-10)

## ✅ COMPLETED: Phase 1-3

- ✅ Phase 1: Database Schema
- ✅ Phase 2: Flutter Project Setup
- ✅ Phase 3: Auth & Login (Resident + View)

---

## 🔜 UPCOMING PHASES

### Phase 4: Subscription Plans

**What to build:**
- Plan selection screen with cards:
  - Ultra: Once every 3 days
  - Ultra Pro: Once every 2 days
- Duration options: Monthly / Quarterly / Biannual
- Bundle discount display
- Payment integration (Razorpay/GPay)
- Mid-plan upgrade calculator

**Database tables used:**
- `community_subscriptions`
- `subscription_wash_days`

**Key features:**
- Show pricing with bundle discounts
- Calculate total washes based on plan + duration
- Allocate wash days (Mon/Wed/Fri for Ultra, etc.)
- Payment flow integration

---

### Phase 5: Resident Onboarding

**What to build:**
- After profile completion:
  - Add vehicles (car plate numbers, brand, model)
  - Choose subscription plan
  - Payment
  - Success screen

**Database tables used:**
- `flat_vehicles`
- `community_subscriptions`

**Key features:**
- Multi-vehicle support
- Car brand/model selection
- Direct to payment after signup

---

### Phase 6: Home Screen (Resident)

**What to build:**
- Active subscription card:
  - Plan name (Ultra/Ultra Pro)
  - Next wash date
  - Washes remaining
- Today's wash status (scheduled/completed/skipped)
- Skip toggle for allocated day (max 3/month)
- Upcoming wash schedule calendar
- One-time service booking button
- Upgrade nudge banner (for non-Ultra Pro users)

**Database tables used:**
- `community_subscriptions`
- `subscription_wash_days`
- `wash_skips`

**Key features:**
- Real-time wash status
- Skip functionality with 3/month limit
- Calendar view of upcoming washes
- Upgrade prompts

---

### Phase 7: Slot Selection

**What to build:**
- Time slot picker (6 slots):
  - 8:00 AM - 10:00 AM
  - 10:00 AM - 12:00 PM
  - 12:00 PM - 2:00 PM
  - 2:00 PM - 4:00 PM
  - 4:00 PM - 6:00 PM
  - 6:00 PM - 8:00 PM
- Ultra Pro: All slots selectable
- Ultra: Slots visible but disabled + upgrade prompt

**Database tables used:**
- `community_subscriptions` (slot_preference column)

**Key features:**
- Slot preference saving
- Plan-based slot access
- Upgrade nudge for Ultra users

---

### Phase 8: One-Time / Add-On Booking

**What to build:**
- Service list:
  - Interior Deep Clean
  - Car Spa
  - Ceramic Coating
  - etc.
- Date + slot picker
- Auto worker assignment
- Worker access management:
  - Add worker to apartment allowed list
  - Time-bound access (booking window)
  - Auto-remove when job done/cancelled

**Database tables used:**
- `one_time_bookings`
- `worker_access_log`
- `apartment_workers`

**Key features:**
- Service catalog
- Dynamic worker access
- Real-time worker removal
- Payment integration

---

### Phase 9: Apartment View Only Dashboard

**What to build:**
- Login with `view_apartmentname` + password
- Flat search:
  - By flat number
  - By owner name
  - By car number
- Flat detail view:
  - Owner info
  - Phone number
  - Registered cars
- Allowed workers list:
  - Permanent workers
  - Temporary workers (one-time bookings)
  - Real-time status
- Worker suspension/addition notifications

**Database tables used:**
- `apartment_view_logins`
- `apartment_flats`
- `flat_vehicles`
- `apartment_workers`
- `worker_access_log`

**Key features:**
- Read-only access
- Real-time worker status
- Flat search functionality
- No edit permissions

---

### Phase 10: Notifications

**What to build:**
- Push notifications for:
  - Wash completed today
  - Worker suspended/added (View Only users)
  - Skip confirmation
  - Subscription expiry reminder (7 days before)
  - Upgrade nudge
  - Payment reminders

**Implementation:**
- Firebase Cloud Messaging (FCM)
- Notification preferences
- In-app notification center

**Database tables used:**
- New table: `notifications` (optional)
- Or use FCM directly

**Key features:**
- Push notifications
- In-app notification history
- Notification preferences
- Deep linking to relevant screens

---

## 📊 Phase Priority

**Must-have for MVP:**
1. Phase 4: Subscription Plans ⭐⭐⭐
2. Phase 6: Home Screen ⭐⭐⭐
3. Phase 8: One-Time Booking ⭐⭐

**Nice-to-have:**
4. Phase 7: Slot Selection ⭐⭐
5. Phase 9: View Dashboard ⭐⭐
6. Phase 5: Enhanced Onboarding ⭐
7. Phase 10: Notifications ⭐

---

## 🎯 Recommended Build Order

1. **Phase 4 + 6 together** (Subscription + Home Screen)
   - Users need to see their subscription after buying
   - Core user experience

2. **Phase 8** (One-Time Booking)
   - Additional revenue stream
   - Worker access management

3. **Phase 7** (Slot Selection)
   - Enhances user experience
   - Differentiates Ultra vs Ultra Pro

4. **Phase 9** (View Dashboard)
   - For apartment security
   - Separate user flow

5. **Phase 10** (Notifications)
   - Polish and engagement
   - Can be added anytime

---

## 💡 Technical Notes

### Subscription Logic (Phase 4 + 6)
- Ultra: 10 washes/month (once every 3 days)
- Ultra Pro: 15 washes/month (once every 2 days)
- Quarterly: 3x monthly washes
- Biannual: 6x monthly washes
- Bundle discounts: 10% quarterly, 20% biannual

### Worker Access (Phase 8)
- Permanent workers: Always in `apartment_workers`
- Temporary workers: Added to `worker_access_log` for booking window
- Auto-remove: When booking status = 'completed' or 'cancelled'

### View Login (Phase 9)
- Format: `view_apartmentname` (e.g., `view_casagrandboom`)
- Password stored as bcrypt hash
- Read-only access via RLS policies
- No edit/delete permissions

### Notifications (Phase 10)
- Use FCM for push notifications
- Store FCM token in users table
- Send from backend/edge functions
- Deep link format: `wynkwash://booking/{id}`

---

## 📦 Additional Dependencies Needed

### Phase 4-6 (Subscriptions + Home)
- `razorpay_flutter` (payment)
- `table_calendar` (calendar view)

### Phase 8 (One-Time Booking)
- Already have dependencies

### Phase 10 (Notifications)
- `firebase_messaging`
- `firebase_core`
- `flutter_local_notifications`

---

## 🔗 Integration Points

### Payment Gateway (Phase 4 + 8)
- Razorpay integration
- Store payment_id in subscriptions/bookings
- Webhook for payment confirmation

### Worker App Integration (Phase 8)
- Worker sees assigned bookings
- Worker marks job complete
- Triggers access removal

### Admin Panel (Future)
- Manage apartments
- Create view logins
- Manage workers
- View analytics

---

## 📝 Notes

- All phases use existing database schema (Phase 1)
- No schema changes needed
- Focus on UI/UX and business logic
- Reuse components from existing wynk apps where possible
