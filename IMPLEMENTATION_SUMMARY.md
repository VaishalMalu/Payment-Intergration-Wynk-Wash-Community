# WynkWash Community Phases 4-10 — Implementation Summary

## ✅ Completed

### 1. Database Migrations (7 files)
- `supabase/migrations/001_rename_vehicles_flat_id.sql` — **RUN THIS FIRST**
- `supabase/migrations/002_community_subscriptions.sql`
- `supabase/migrations/003_subscription_wash_days.sql`
- `supabase/migrations/004_wash_skips.sql`
- `supabase/migrations/005_community_service_requests.sql`
- `supabase/migrations/006_worker_tables.sql`
- `supabase/migrations/007_users_fcm_prefs.sql`

### 2. Dart Models (7 files)
- `lib/core/models/subscription_plan.dart` — PlanType enum + PricingConfig
- `lib/core/models/subscription.dart`
- `lib/core/models/wash_day.dart`
- `lib/core/models/service_model.dart`
- `lib/core/models/service_request.dart`
- `lib/core/models/vehicle.dart` — uses `apartmentId` field
- `lib/core/models/worker_access.dart`

### 3. Edge Functions (8 files)
- `supabase/functions/create-subscription/index.ts`
- `supabase/functions/skip-wash/index.ts`
- `supabase/functions/calculate-upgrade-cost/index.ts`
- `supabase/functions/upgrade-subscription/index.ts`
- `supabase/functions/create-service-request/index.ts`
- `supabase/functions/assign-worker-access/index.ts`
- `supabase/functions/remove-worker-access/index.ts`
- `supabase/functions/send-notification/index.ts`

### 4. Core Services (7 files)
- `lib/core/services/vehicle_service.dart` — uses `apartment_id`
- `lib/core/services/subscription_service.dart` — calls edge functions
- `lib/core/services/service_catalog_service.dart`
- `lib/core/services/booking_service.dart`
- `lib/core/services/payment_service.dart` — **MOCK STUB** (Razorpay TODO)
- `lib/core/services/realtime_service.dart`
- `lib/core/services/notification_service.dart`

---

## 🔴 CRITICAL: SQL Query to Run FIRST

Before deploying the app, run this in your Supabase SQL Editor:

```sql
-- Rename vehicles.flat_id to apartment_id
ALTER TABLE vehicles RENAME COLUMN flat_id TO apartment_id;

-- Add FK constraint
ALTER TABLE vehicles
  ADD CONSTRAINT fk_vehicles_apartment
  FOREIGN KEY (apartment_id) REFERENCES apartments(id);
```

This is in `supabase/migrations/001_rename_vehicles_flat_id.sql` — run it manually.

---

## 📋 Remaining Tasks

### Phase 4-10 UI Screens (not yet implemented)
- Vehicle registration page
- Onboarding flow
- Plan selection page
- Payment page
- Slot selection page
- Upgrade page
- Home screen + widgets (subscription card, calendar, skip toggle, upgrade nudge)
- Service list/detail/booking pages
- View dashboard pages
- Notification preferences page
- App routing updates

### Dependencies to Add
Add to `pubspec.yaml`:
```yaml
dependencies:
  firebase_core: ^3.0.0
  firebase_messaging: ^15.0.0
```

**Note:** `razorpay_flutter` is NOT needed yet since payment is mocked.

---

## 🚀 Next Steps

1. **Run the SQL query above** to rename `vehicles.flat_id` → `apartment_id`
2. **Run all 7 migration files** in Supabase SQL Editor (001-007)
3. **Deploy Edge Functions** to Supabase:
   ```bash
   supabase functions deploy create-subscription
   supabase functions deploy skip-wash
   supabase functions deploy calculate-upgrade-cost
   supabase functions deploy upgrade-subscription
   supabase functions deploy create-service-request
   supabase functions deploy assign-worker-access
   supabase functions deploy remove-worker-access
   supabase functions deploy send-notification
   ```
4. **Add Firebase dependencies** to `pubspec.yaml` and run `flutter pub get`
5. **Continue implementing UI screens** (Phases 4-10)

---

## 💡 Key Design Decisions

- **Payment is mocked** — `PaymentService` has a TODO comment for Razorpay SDK integration
- **All high-scalability operations** run as Edge Functions (subscription creation, skip logic, upgrade, worker access)
- **`vehicles.apartment_id`** links directly to `apartments.id` (no `apartment_flats` table needed)
- **Worker assignment** is Admin-only via `assign-worker-access` edge function
- **FCM notifications** require `FCM_SERVER_KEY` env var in Supabase Edge Functions

---

## 📝 Notes

- All code uses `apartment_id` instead of `flat_id`
- Edge Functions use Supabase service role key for DB operations
- Payment service interface is designed for drop-in Razorpay replacement
- Realtime subscriptions are set up for View dashboard worker updates
- RLS policies are in place for all community-owned tables
