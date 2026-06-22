# WynkWash Community ↔ Worker App Compatibility Report

**Date:** 2026-04-29  
**Status:** ✅ Compatible (with migration required)

---

## Executive Summary

The WynkWash Community app and Worker app are **architecturally compatible** and share the same Supabase database instance. Both apps can operate simultaneously after running migration `009_bridge_apartment_tables.sql`.

---

## What Was Fixed

### 1. Apartment Table Unification ✅

**Problem:** Two separate "apartment" tables existed:
- Worker app: `apartment_secretaries` (created first)
- Community app: `apartments` (created later)

**Solution:** Migration `009_bridge_apartment_tables.sql` creates a bridge:
- Every `apartment_secretaries` row gets a matching `apartments` row
- `apartment_flats`, `apartment_zones`, `apartment_view_logins` now point at `apartments.id`
- Worker app updated to query `apartments` table (with fallback to compat view)

**Files Changed:**
- `wynkwashcommunity/supabase/migrations/009_bridge_apartment_tables.sql` (new)
- `worker/wynkwash-employee/lib/admin/features/apartment_coordinators/presentation/pages/apartment_coordinators_page.dart`
- `worker/wynkwash-employee/lib/admin/features/apartment_secretaries/presentation/pages/apartment_secretaries_page.dart`

---

### 2. Pricing Alignment ✅

**Problem:** Community app `PricingConfig` hardcoded ₹5,000/month for Ultra. DB seed had ₹3,000/month.

**Solution:** Updated `PricingConfig` constants to match DB seed values:
- Ultra monthly: ₹3,000 (was ₹5,000)
- Ultra 3-month: ₹8,250 (was ₹13,500)
- Ultra Pro 3-month: ₹16,500 (was ₹16,000)

**Files Changed:**
- `wynkwashcommunity/lib/core/models/subscription_plan.dart`

---

## Shared Tables (No Conflicts)

| Table | Community App | Worker App | Status |
|---|---|---|---|
| `users` | Residents (phone OTP) | Admin, Coordinator, Worker | ✅ Compatible |
| `workers` | References via `apartment_workers` | Manages worker pool | ✅ Compatible |
| `vehicles` | Adds `apartment_id` column | Uses base columns | ✅ Compatible (additive) |
| `services` | Reads for one-time bookings | Admin manages | ✅ Fully shared |
| `bookings` | Not used | Worker app owns | ✅ No conflict |
| `apartment_workers` | Reads for view dashboard | Admin assigns | ✅ Compatible |
| `worker_access_log` | Reads for secretary dashboard | Admin writes | ✅ Compatible |

---

## Community-Only Tables (Worker App Doesn't Touch)

- `community_subscriptions`
- `subscription_wash_days`
- `wash_skips`
- `community_service_requests`
- `subscription_plans`
- `wash_time_slots`
- `wash_sessions`
- `wash_session_workers`
- `wash_session_cars`
- `wash_session_car_images`
- `apartment_view_logins` (read by both, created by worker admin)

---

## Worker-Only Tables (Community App Doesn't Touch)

- `bookings`
- `booking_vehicles`
- `booking_images`
- `booking_checklists`
- `booking_addons`
- `feedbacks`
- `payments`
- `coupons`
- `coupon_usage`
- `worker_documents`
- `worker_bank_details`
- `worker_availability`
- `worker_leaves`
- `addresses`
- `notifications`
- `device_tokens`
- `otp_store`

---

## Migration Checklist

Run these in order on your Supabase instance:

### Community App Migrations (001-009)
```bash
# In Supabase SQL Editor, run in order:
001_rename_vehicles_flat_id.sql
002_community_subscriptions.sql
003_subscription_wash_days.sql
004_wash_skips.sql
005_community_service_requests.sql
006_worker_tables.sql
007_users_fcm_prefs.sql
008_apartments_location.sql
009_bridge_apartment_tables.sql  # ← NEW — bridges the two apps
```

### Timestamped Migrations (if not already run)
```bash
20260427000000_community_schema.sql
20260427000001_view_login_function.sql
20260427000002_add_apartment_columns.sql
20260428000000_community_coordinator_model.sql
20260428000001_community_subscription_fixes.sql
20260428000002_deprecate_old_secretary_schema.sql
```

---

## Verification Steps

After running migrations:

1. **Check apartment bridge:**
   ```sql
   SELECT 
     s.id AS secretary_id,
     s.apartment_name,
     s.migrated_apartment_id,
     a.name AS apartments_name
   FROM apartment_secretaries s
   LEFT JOIN apartments a ON a.id = s.migrated_apartment_id;
   ```
   Every row should have `migrated_apartment_id` populated.

2. **Check flats point at apartments:**
   ```sql
   SELECT 
     af.id,
     af.flat_number,
     af.apartment_id,
     a.name AS apartment_name
   FROM apartment_flats af
   JOIN apartments a ON a.id = af.apartment_id
   LIMIT 10;
   ```
   Should return rows (not errors).

3. **Check pricing in DB:**
   ```sql
   SELECT plan_type, duration, price, discounted_price, total_washes
   FROM subscription_plans
   ORDER BY plan_type, duration;
   ```
   Should show ₹3,000 for Ultra monthly, ₹6,000 for Ultra Pro monthly.

---

## Known Limitations

1. **Payment is mocked** in community app — Razorpay SDK integration pending
2. **FCM notifications** require `FCM_SERVER_KEY` env var in Supabase Edge Functions
3. **`apartment_secretaries` table** is deprecated but not dropped yet — will be removed in a future migration once all worker app queries are updated

---

## Future Work

1. **Phase out `apartment_secretaries`:**
   - Update all worker app queries to use `apartments` directly
   - Drop `apartment_secretaries_compat` view
   - Drop `apartment_secretaries` table

2. **Unify coordinator assignment:**
   - Worker app uses `apartment_zones.coordinator_user_id`
   - Community app uses `apartments.coordinator_id`
   - Consolidate to single source of truth

3. **Add FK constraints:**
   - `apartment_zones.apartment_id` → `apartments(id)` (currently points at old table)
   - `apartment_workers.worker_id` → `users(id)` (added in migration 009)

---

## Contact

For questions about this compatibility work, see:
- `WYNKWASH_SYSTEM_DESIGN.md` — full system design
- `IMPLEMENTATION_SUMMARY.md` — community app implementation status
- Migration files in `supabase/migrations/`

---

**Last Updated:** 2026-04-29  
**Migration Version:** 009
