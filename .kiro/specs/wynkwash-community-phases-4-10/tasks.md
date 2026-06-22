# Implementation Plan: WynkWash Community Phases 4–10

## Overview

Implement Phases 4–10 of the WynkWash Community Flutter app on top of the completed Phases 1–3 (auth, login, profile). Tasks are ordered by dependency: database migrations first, then shared Dart models and services, then each phase's UI, then routing wiring, and finally tests.

Shared platform tables (`vehicles`, `services`) already exist — do NOT create them. One column rename is needed on `vehicles`. All new SQL is for community-owned tables only. Major operations run as Supabase Edge Functions for scalability.

---

## Tasks

- [x] 1. Database migrations — community-owned tables + column rename
  - [x] 1.1 Create SQL migration to rename `vehicles.flat_id` → `vehicles.apartment_id`
    - File: `supabase/migrations/001_rename_vehicles_flat_id.sql`
    - `ALTER TABLE vehicles RENAME COLUMN flat_id TO apartment_id;`
    - Add FK constraint: `ALTER TABLE vehicles ADD CONSTRAINT fk_vehicles_apartment FOREIGN KEY (apartment_id) REFERENCES apartments(id);`
    - _Requirements: 1.3_

  - [x] 1.2 Create SQL migration file for `community_subscriptions`
    - File: `supabase/migrations/002_community_subscriptions.sql`
    - Include table DDL, indexes, and RLS policies (users can read/write their own rows)
    - _Requirements: 3.2, 3.3, 3.5, 3.6, 24.1_

  - [x] 1.3 Create SQL migration file for `subscription_wash_days`
    - File: `supabase/migrations/003_subscription_wash_days.sql`
    - Include table DDL, unique constraint on `(subscription_id, wash_date)`, indexes
    - _Requirements: 4.1, 4.2, 4.3, 4.5_

  - [x] 1.4 Create SQL migration file for `wash_skips`
    - File: `supabase/migrations/004_wash_skips.sql`
    - Include table DDL and index on `(subscription_id, month_year)`
    - _Requirements: 6.2, 6.4_

  - [x] 1.5 Create SQL migration file for `community_service_requests`
    - File: `supabase/migrations/005_community_service_requests.sql`
    - Include table DDL, indexes on `user_id`, `status`, `apartment_id`
    - `worker_id` is nullable — set only by Admin app
    - _Requirements: 9.5, 9.6, 10.1_

  - [x] 1.6 Create SQL migration file for `apartment_workers` and `worker_access_log`
    - File: `supabase/migrations/006_worker_tables.sql`
    - Include both table DDLs, unique constraint on `(apartment_id, worker_id)`, indexes
    - Enable Realtime publication for both tables
    - _Requirements: 14.1, 14.2, 23.1, 23.2_

  - [x] 1.7 Add FCM token and notification preference columns to `users` table
    - File: `supabase/migrations/007_users_fcm_prefs.sql`
    - `ALTER TABLE users ADD COLUMN IF NOT EXISTS fcm_token TEXT`
    - `ALTER TABLE users ADD COLUMN IF NOT EXISTS notif_wash_complete BOOLEAN DEFAULT TRUE`
    - `ALTER TABLE users ADD COLUMN IF NOT EXISTS notif_skip_confirm BOOLEAN DEFAULT TRUE`
    - `ALTER TABLE users ADD COLUMN IF NOT EXISTS notif_expiry BOOLEAN DEFAULT TRUE`
    - `ALTER TABLE users ADD COLUMN IF NOT EXISTS notif_upgrade_nudge BOOLEAN DEFAULT TRUE`
    - _Requirements: 22.7_

- [x] 2. Dart models
  - [x] 2.1 Create `lib/core/models/subscription_plan.dart`
    - Define `PlanType` enum (`ultra`, `ultraPro`)
    - Define `SubscriptionPlan` class with `washIntervalDays` and `displayName` getters
    - Define `PricingConfig` class with all 6 bundle prices (in paise) and `getPrice` / `getOriginalPrice` static methods
    - _Requirements: 2.1, 2.2, 2.3, 2.5, 2.6, 2.7, 20.1, 20.2, 20.3_

  - [x] 2.2 Create `lib/core/models/subscription.dart`
    - Define `Subscription` class with all fields from `community_subscriptions`
    - Include `fromJson` factory and `toJson` method
    - _Requirements: 3.2, 5.1, 5.2, 5.3_

  - [x] 2.3 Create `lib/core/models/wash_day.dart`
    - Define `WashDay` class with fields from `subscription_wash_days`
    - Include `fromJson` factory
    - _Requirements: 4.3, 5.5_

  - [x] 2.4 Create `lib/core/models/service_model.dart`
    - Define `Service` class mapping the shared `services` table
    - `innerDescription` as `List<String>` (parse from JSON array column)
    - Include `fromJson` factory
    - _Requirements: 9.2, 25.3, 25.4_

  - [x] 2.5 Create `lib/core/models/service_request.dart`
    - Define `ServiceRequest` class with all fields from `community_service_requests`
    - Include `fromJson` factory
    - _Requirements: 9.5, 10.1_

  - [x] 2.6 Create `lib/core/models/vehicle.dart`
    - Define `Vehicle` class mapping the shared `vehicles` table
    - Use `apartmentId` field (maps to renamed `apartment_id` column)
    - Include `fromJson` factory
    - _Requirements: 1.2, 1.6_

  - [x] 2.7 Create `lib/core/models/worker_access.dart`
    - Define `WorkerAccess` class with `isCurrentlyActive` computed getter
    - Include `fromJson` factory
    - _Requirements: 14.1, 14.2, 14.3, 14.4_

- [x] 3. Core services + Edge Functions
  - [x] 3.1 Create `lib/core/services/vehicle_service.dart`
    - `getVehiclesForApartment(apartmentId)` — reads from `vehicles` table where `apartment_id = apartmentId`
    - `addVehicle(apartmentId, userId, vehicleData)` — inserts into `vehicles` table with `apartment_id`
    - Validate non-empty license plate before insert; throw on duplicate plate
    - _Requirements: 1.2, 1.3, 1.4, 1.6_

  - [x] 3.2 Create Edge Function `supabase/functions/create-subscription/index.ts`
    - Input: `{ user_id, apartment_id, plan_type, duration_months, payment_id, amount_paid }`
    - Atomically in one DB transaction: insert `community_subscriptions` + all `subscription_wash_days` rows
    - Calculate wash days: Ultra = every 3 days, Ultra Pro = every 2 days from start_date
    - Return created subscription record
    - _Requirements: 3.2, 3.3, 3.6, 3.7, 4.1–4.5_

  - [x] 3.3 Create Edge Function `supabase/functions/skip-wash/index.ts`
    - Input: `{ subscription_id, user_id, wash_date }`
    - Atomically: check skip count for month ≤ 2 (would become 3), check not last day in month, insert `wash_skips`, update `subscription_wash_days.status = 'skipped'`
    - Return updated skip count for the month
    - _Requirements: 6.2–6.7_

  - [x] 3.4 Create Edge Function `supabase/functions/calculate-upgrade-cost/index.ts`
    - Input: `{ subscription_id }`
    - Fetch subscription, compute: `upgrade_cost = new_plan_total - amount_paid - floor(washes_taken / total_washes * amount_paid)`
    - Return `{ upgrade_cost, new_plan_total, amount_paid, usage_credit }`
    - _Requirements: 8.2_

  - [x] 3.5 Create Edge Function `supabase/functions/upgrade-subscription/index.ts`
    - Input: `{ subscription_id, payment_id, amount_paid }`
    - Atomically: update `plan_type = 'ultra_pro'`, delete future `subscription_wash_days` from today onward, re-insert with 2-day intervals preserving `end_date`
    - _Requirements: 8.3, 8.4, 8.5_

  - [x] 3.6 Create Edge Function `supabase/functions/create-service-request/index.ts`
    - Input: `{ user_id, apartment_id, service_id, vehicle_id, scheduled_date, slot_preference, amount_paid, payment_id }`
    - Insert `community_service_requests` with `status = 'pending'`, `worker_id = null`
    - Return created request record
    - _Requirements: 9.5, 9.6_

  - [x] 3.7 Create Edge Function `supabase/functions/assign-worker-access/index.ts`
    - Input: `{ service_request_id, worker_id, worker_name, scheduled_time, apartment_id }`
    - Insert `worker_access_log` with `access_start = scheduled_time`, `access_end = scheduled_time + 2h`, `status = 'active'`
    - Called by Admin app when assigning worker
    - _Requirements: 10.2, 10.3_

  - [x] 3.8 Create Edge Function `supabase/functions/remove-worker-access/index.ts`
    - Input: `{ service_request_id }`
    - Set `worker_access_log.status = 'removed'` for matching record
    - Called when booking status → completed or cancelled
    - _Requirements: 10.4, 10.5_

  - [x] 3.9 Create Edge Function `supabase/functions/send-notification/index.ts`
    - Input: `{ user_id, type, title, body, data }`
    - Fetch `users.fcm_token` and relevant `notif_*` preference column
    - If preference enabled and token exists: dispatch FCM message via Firebase Admin SDK
    - _Requirements: 16.1–16.4, 17.1–17.3, 18.1–18.4, 19.1–19.4, 22.6_

  - [x] 3.10 Create `lib/core/services/subscription_service.dart`
    - `getActiveSubscription(userId)` — fetches active subscription from DB
    - `calculateWashDays(planType, startDate, durationMonths)` — pure Dart function for local display
    - `canSkipWash(subscriptionId, washDate)` — local pre-check (count + last-day guard)
    - `skipWash(subscriptionId, userId, washDate)` — calls Edge Function `skip-wash`
    - `upgradeSubscription(subscriptionId, paymentId, amountPaid)` — calls Edge Function `upgrade-subscription`
    - `updateSubscriptionStatus(subscriptionId)` — sets `expired` if past `end_date`
    - `updateSlotPreference(subscriptionId, slot)` — updates `slot_preference`; rejects if plan is Ultra
    - _Requirements: 3.2, 3.3, 3.6, 3.7, 4.1–4.5, 6.2–6.7, 7.2–7.5, 8.2–8.5, 24.1–24.5_

  - [x] 3.11 Create `lib/core/services/service_catalog_service.dart`
    - `getActiveServices()` — fetches from `services` where `is_active = true`
    - `getServiceById(id)` — fetches single service
    - _Requirements: 9.1, 25.1, 25.2_

  - [x] 3.12 Create `lib/core/services/booking_service.dart`
    - `createServiceRequest(...)` — calls Edge Function `create-service-request`
    - _Requirements: 9.5, 9.6_

  - [x] 3.13 Create `lib/core/services/payment_service.dart`
    - Mock stub: `initiatePayment(amountInPaise, description, onSuccess, onFailure)` — immediately calls `onSuccess` with a generated mock payment ID
    - Add a `// TODO: Replace with Razorpay SDK when keys are available` comment
    - Designed for drop-in replacement: same interface, swap implementation
    - _Requirements: 21.1–21.7_

  - [x] 3.14 Create `lib/core/services/realtime_service.dart`
    - `subscribeToWorkerUpdates(apartmentId, onEvent)` — subscribes to `apartment_workers` and `worker_access_log` Realtime channels
    - `unsubscribe()` — disposes channels
    - Reconnect with exponential backoff on disconnect
    - _Requirements: 23.1, 23.2, 23.3, 23.5_

  - [x] 3.15 Create `lib/core/services/notification_service.dart`
    - `initialize()` — init FCM, request iOS permissions
    - `registerToken(userId)` — saves FCM token to `users.fcm_token`
    - `handleForegroundMessage(message)` — shows in-app banner
    - `handleNotificationTap(message)` — routes to correct screen based on `message.data['type']`
    - _Requirements: 16.3, 16.4, 17.1, 18.1, 19.1, 22.6_

- [x] 4. Phase 4 — Vehicle registration
  - [x] 4.1 Create `lib/onboarding/vehicle_registration_page.dart`
    - Form fields: license plate, vehicle type (dropdown: HATCHBACK/SEDAN/SUV), brand, model, color, year
    - Load existing vehicles via `VehicleService.getVehiclesForApartment(user.apartmentId)`
    - Display existing vehicles in a list above the form
    - "Add Vehicle" button calls `VehicleService.addVehicle(apartmentId, userId, data)`; show inline error on duplicate/empty plate
    - "Continue" button enabled only when at least one vehicle exists; navigates to plan selection
    - _Requirements: 1.1, 1.2, 1.3, 1.4, 1.5, 1.6_

  - [x] 4.2 Create `lib/onboarding/onboarding_flow.dart`
    - Stateful widget that orchestrates: vehicle registration → plan selection → payment → home
    - On init, check if user already has vehicles for their `apartment_id`; skip vehicle step if so
    - Check if user has active subscription; skip to home if so
    - _Requirements: 1.1, 1.5_

- [x] 5. Phase 5 — Subscription plan selection + payment
  - [x] 5.1 Create `lib/subscription/plan_selection_page.dart`
    - Two plan cards: Ultra and Ultra Pro
    - Duration toggle: 1 month / 3 months / 6 months
    - Display base price, bundle discount (strikethrough original), total washes using `PricingConfig`
    - "Select Plan" navigates to `PaymentPage` with plan + amount
    - _Requirements: 2.1–2.8, 20.1–20.5_

  - [x] 5.2 Create `lib/subscription/payment_page.dart`
    - Accepts `planType`, `durationMonths`, `amountInPaise` as constructor args
    - Shows payment summary with mock "Confirm Payment" button
    - On confirm: calls `PaymentService.initiatePayment` (mock stub) → on success calls Edge Function `create-subscription` → navigates to home screen
    - On failure: shows error snackbar, stays on page
    - Add `// TODO: Razorpay SDK integration when keys available` comment
    - _Requirements: 3.1–3.7, 21.1–21.7_

  - [x] 5.3 Create `lib/subscription/slot_selection_page.dart`
    - Display 7 slot options as selectable chips
    - Ultra Pro: all chips enabled; on tap saves via `SubscriptionService.updateSlotPreference`
    - Ultra: all chips disabled; on tap shows upgrade nudge bottom sheet
    - _Requirements: 7.1–7.5_

  - [x] 5.4 Create `lib/subscription/upgrade_page.dart`
    - Fetch active subscription; call Edge Function `calculate-upgrade-cost` for cost breakdown
    - Display: new plan total, amount already paid, usage credit, upgrade cost
    - Mock "Pay Upgrade" button → on confirm calls Edge Function `upgrade-subscription`
    - _Requirements: 8.1–8.5_

- [x] 6. Phase 6 — Home screen
  - [x] 6.1 Create `lib/home/widgets/subscription_card.dart`
    - Shows plan name, next wash date, washes remaining, subscription status badge
    - If expired: show "Renew Now" button linking to plan selection
    - _Requirements: 5.1, 5.2, 5.3, 5.4, 24.2, 24.3_

  - [x] 6.2 Create `lib/home/widgets/wash_calendar.dart`
    - Horizontal scrollable calendar of upcoming wash days
    - Color-code: scheduled (blue), completed (green), skipped (grey)
    - _Requirements: 5.5_

  - [x] 6.3 Create `lib/home/widgets/skip_toggle.dart`
    - Toggle for next scheduled wash day
    - Show skips remaining this month
    - Disabled states: 3 skips used, or last wash day in month
    - On toggle: calls `SubscriptionService.skipWash`; show confirmation snackbar
    - _Requirements: 6.1–6.7_

  - [x] 6.4 Create `lib/home/widgets/upgrade_nudge_banner.dart`
    - Persistent banner shown only for Ultra plan users
    - "Upgrade to Ultra Pro" CTA navigates to `UpgradePage`
    - _Requirements: 5.7, 8.1_

  - [x] 6.5 Create `lib/home/home_screen.dart`
    - Compose `SubscriptionCard`, `WashCalendar`, `SkipToggle`, `UpgradeNudgeBanner`
    - "Book One-Time Service" FAB navigates to `ServiceListPage`
    - On init: call `SubscriptionService.updateSubscriptionStatus`
    - _Requirements: 5.1–5.7, 24.4_

- [ ] 7. Checkpoint — Ensure all tests pass, ask the user if questions arise.

- [ ] 8. Phase 7 — Slot selection (already scaffolded in task 5.3; wire into home)
  - [ ] 8.1 Add "Change Slot" entry point on home screen / subscription card
    - Tapping navigates to `SlotSelectionPage` with current subscription
    - After save, refresh home screen subscription card
    - _Requirements: 7.1–7.5_

- [x] 9. Phase 8 — One-time service booking
  - [x] 9.1 Create `lib/services/service_list_page.dart`
    - Fetch active services via `ServiceCatalogService.getActiveServices`
    - Display service cards: name, description, base_price, mrp, save_amount
    - Tap navigates to `ServiceDetailPage`
    - Show `UpgradeNudgeBanner` for Ultra users
    - _Requirements: 9.1, 9.2, 9.8, 25.1–25.5_

  - [x] 9.2 Create `lib/services/service_detail_page.dart`
    - Full service details with `inner_description` rendered as bullet list
    - "Book Now" button navigates to `ServiceBookingPage`
    - _Requirements: 9.2, 25.4_

  - [x] 9.3 Create `lib/services/service_booking_page.dart`
    - Date picker (future dates only)
    - Slot picker (same 7 slots)
    - Vehicle selector (dropdown from user's registered vehicles)
    - Mock "Confirm & Pay" button → calls `PaymentService.initiatePayment` → on success calls Edge Function `create-service-request`
    - Show confirmation dialog: "Request received — we'll confirm once a worker is assigned"
    - _Requirements: 9.3–9.7_

- [x] 10. Phase 9 — View dashboard
  - [x] 10.1 Create `lib/view_dashboard/view_dashboard_page.dart`
    - Search bar (flat number / owner name / car plate) with real-time filtering as user types
    - Worker list section: permanent workers from `apartment_workers`, temporary from `worker_access_log`
    - Subscribe to Realtime via `RealtimeService.subscribeToWorkerUpdates` on init; unsubscribe on dispose
    - Show "Reconnecting..." indicator on channel disconnect
    - _Requirements: 12.1–12.5, 14.1–14.6, 23.1–23.5_

  - [x] 10.2 Create `lib/view_dashboard/flat_detail_page.dart`
    - Display owner name, phone, flat number, all registered vehicle plates
    - _Requirements: 13.1–13.4_

  - [x] 10.3 Create `lib/view_dashboard/widgets/worker_list_tile.dart`
    - Show worker name, ID, access type badge (permanent / temporary)
    - For temporary workers: show access window times; highlight green if `isCurrentlyActive`
    - _Requirements: 14.1–14.5_

- [x] 11. Phase 10 — Notifications + preferences
  - [x] 11.1 Update `main.dart` to initialize `NotificationService` before `runApp`
    - Call `NotificationService.initialize()`
    - After auth check, call `NotificationService.registerToken(userId)`
    - _Requirements: 16.3, 22.6_

  - [x] 11.2 Create `lib/settings/notification_preferences_page.dart`
    - Four toggle switches: wash completion, skip confirmation, subscription expiry, upgrade nudge
    - Load current preferences from `users` table on init
    - On toggle change: update corresponding column in `users` table
    - _Requirements: 22.1–22.7_

  - [x] 11.3 Wire notification tap routing in `NotificationService.handleNotificationTap`
    - `type = 'wash_complete'` → navigate to `/home`
    - `type = 'subscription_expiry'` → navigate to `/subscription/plans`
    - `type = 'upgrade_nudge'` → navigate to `/subscription/upgrade`
    - `type = 'skip_confirm'` → navigate to `/home`
    - _Requirements: 16.4, 18.4, 19.4_

- [x] 12. App routing updates
  - [x] 12.1 Update `lib/app.dart` routing
    - Replace `_LoggedInPlaceholder` with `HomeScreen`
    - Replace `_ViewPlaceholder` with `ViewDashboardPage`
    - Add named routes: `/home`, `/onboarding`, `/subscription/plans`, `/subscription/payment`, `/subscription/slots`, `/subscription/upgrade`, `/services`, `/services/detail`, `/services/book`, `/view-dashboard`, `/settings/notifications`
    - _Requirements: 5.1, 9.1, 11.1_

  - [x] 12.2 Update `_checkAuth` in `lib/app.dart` to add onboarding routing states
    - After profile complete: check if user has any vehicles → if not, route to `/onboarding`
    - After vehicles exist: check if user has active subscription → if not, route to `/subscription/plans`
    - If active subscription exists: route to `/home`
    - _Requirements: 1.1, 1.5, 3.1_

- [x] 13. Add required Flutter dependencies to `pubspec.yaml`
  - Add `razorpay_flutter: ^1.3.6`
  - Add `firebase_core: ^3.0.0`
  - Add `firebase_messaging: ^15.0.0`
  - Run `flutter pub get` after updating
  - _Requirements: 21.1, 16.3_

- [ ] 14. Checkpoint — Ensure all tests pass, ask the user if questions arise.

- [ ] 15. Unit tests
  - [ ] 15.1 Create `test/unit/pricing_config_test.dart`
    - Test all 6 plan/duration combinations return correct paise values
    - Test `getOriginalPrice` returns `monthly * months`
    - _Requirements: 2.5, 2.6, 2.7, 20.1, 20.2, 20.3_

  - [ ] 15.2 Create `test/unit/wash_day_calculator_test.dart`
    - Test Ultra: 1-month subscription from a known date produces 3-day intervals
    - Test Ultra Pro: 1-month subscription produces 2-day intervals
    - Test no wash day falls after `end_date`
    - _Requirements: 4.1, 4.2, 4.5_

  - [ ] 15.3 Create `test/unit/upgrade_cost_test.dart`
    - Test known subscription state produces expected upgrade cost
    - Test upgrade cost is never negative (clamp to 0)
    - _Requirements: 8.2_

  - [ ] 15.4 Create `test/unit/skip_eligibility_test.dart`
    - Test returns false when 3 skips already used in month
    - Test returns false when only 1 wash day remains in month
    - Test returns true when conditions are met
    - _Requirements: 6.4, 6.5, 6.7_

  - [ ] 15.5 Create `test/unit/worker_access_test.dart`
    - Test `isCurrentlyActive` returns true when now is within window and status is active
    - Test returns false when now is outside window
    - Test returns false when status is not active
    - _Requirements: 14.3, 14.4_

  - [ ]* 15.6 Create `test/unit/search_filter_test.dart`
    - Test flat number search returns only matching flats
    - Test owner name search is case-insensitive
    - Test car plate search returns correct results
    - _Requirements: 12.2, 12.3, 12.4_

- [ ] 16. Property-based tests
  - [ ]* 16.1 Create `test/property/pricing_property_test.dart`
    - **Property 3: Bundle pricing correctness**
    - For all (plan, duration) combinations, `getPrice` matches configured value and bundle < monthly × months for durations > 1
    - **Validates: Requirements 2.5, 2.6, 2.7, 20.1, 20.2, 20.3**

  - [ ]* 16.2 Create `test/property/wash_day_interval_test.dart`
    - **Property 4: Wash count calculation**
    - **Property 7: Wash day interval invariant**
    - Random start dates and durations; verify interval and no wash day after end_date
    - **Validates: Requirements 2.8, 4.1, 4.2, 4.3, 4.4, 4.5**

  - [ ]* 16.3 Create `test/property/skip_limit_test.dart`
    - **Property 9: Monthly skip limit enforcement**
    - **Property 10: Cannot skip all wash days in a month**
    - Attempt 4+ skips in same month; verify 4th is rejected
    - **Validates: Requirements 6.4, 6.5, 6.6, 6.7**

  - [ ]* 16.4 Create `test/property/upgrade_property_test.dart`
    - **Property 13: Upgrade cost formula correctness**
    - **Property 14: Upgrade preserves end date and recalculates wash days**
    - Random `washes_taken`, `total_washes`, `amount_paid`; verify formula and non-negative result
    - **Validates: Requirements 8.2, 8.3, 8.4, 8.5**

  - [ ]* 16.5 Create `test/property/service_filter_test.dart`
    - **Property 15: Active services filter**
    - **Property 16: Service display completeness**
    - Random mixed active/inactive service lists; verify only active returned
    - **Validates: Requirements 9.1, 25.2, 25.3, 25.4**

  - [ ]* 16.6 Create `test/property/vehicle_persistence_test.dart`
    - **Property 1: Vehicle persistence round-trip**
    - **Property 2: License plate validation rejects empty inputs**
    - Random valid vehicle data; verify round-trip; whitespace plates rejected
    - **Validates: Requirements 1.2, 1.3, 1.4, 1.6**

  - [ ]* 16.7 Create `test/property/worker_access_property_test.dart`
    - **Property 18: Worker access window is exactly 2 hours**
    - **Property 19: Worker access removed on terminal status**
    - **Property 21: Worker list shows only active access windows**
    - Random scheduled times; verify 2-hour window; verify removal on completed/cancelled
    - **Validates: Requirements 10.2, 10.3, 10.4, 10.5, 14.1, 14.2, 14.3, 14.4**

  - [ ]* 16.8 Create `test/property/search_property_test.dart`
    - **Property 20: View dashboard search correctness**
    - Random flat/owner/plate queries; all results contain query string; no false positives
    - **Validates: Requirements 12.2, 12.3, 12.4**

  - [ ]* 16.9 Create `test/property/subscription_property_test.dart`
    - **Property 5: Subscription creation on successful payment**
    - **Property 6: No subscription created on failed payment**
    - **Property 8: Skip does not reduce wash count**
    - **Property 22: Subscription expiry status transition**
    - **Property 23: Expired subscription blocks operations**
    - **Validates: Requirements 3.2, 3.3, 3.4, 3.5, 3.6, 6.2, 6.3, 24.1, 24.2, 24.5**

- [ ] 17. Final checkpoint — Ensure all tests pass, ask the user if questions arise.

## Notes

- Tasks marked with `*` are optional and can be skipped for a faster MVP
- Run migration 001 first — it renames `vehicles.flat_id` to `apartment_id`; all subsequent code uses `apartment_id`
- All SQL migrations go in `supabase/migrations/` and must be applied to the Supabase project before running the app
- `vehicles` and `services` tables are platform-owned — only the column rename on `vehicles` is needed
- Edge Functions go in `supabase/functions/<name>/index.ts` (Deno/TypeScript)
- `community_service_requests` is created with `status = 'pending'` and `worker_id = null`; worker assignment is Admin-only via `assign-worker-access` edge function
- Payment is a mock stub — same `PaymentService` interface, swap Razorpay SDK in when keys are ready; no `razorpay_flutter` dependency needed yet
- FCM requires native configuration (Android `google-services.json`, iOS `GoogleService-Info.plist`) before notifications work
- Property tests require minimum 100 iterations each; tag each test with `// Feature: wynkwash-community-phases-4-10, Property N: <text>`
