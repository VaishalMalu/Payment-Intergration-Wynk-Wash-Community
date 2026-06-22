# Design Document: WynkWash Community Phases 4-10

## Overview

This design covers the implementation of Phases 4 through 10 of the WynkWash Community mobile application. The app enables apartment residents to subscribe to recurring car wash services, manage their wash schedules, and book one-time add-on services. It also provides a view-only dashboard for apartment security personnel.

The system is built with Flutter (Dart) and backed by Supabase (PostgreSQL + Edge Functions + Realtime). Phases 1-3 (authentication, login, profile completion) are already complete. This design focuses on:

- Phase 4: Vehicle registration onboarding
- Phase 5: Subscription plan selection and payment
- Phase 6: Resident home screen with wash management
- Phase 7: Time slot selection
- Phase 8: One-time service booking
- Phase 9: View-only dashboard for security
- Phase 10: Push notifications via FCM

The design emphasizes real-time data synchronization, automated wash day allocation, and a seamless payment experience using Razorpay.

## Architecture

### System Components

1. **Flutter Mobile App** — Resident and View user interfaces
2. **Supabase PostgreSQL** — Relational database for all persistent data
3. **Supabase Edge Functions** — Serverless functions for OTP, subscription creation + wash day allocation, skip logic, upgrade calculation, worker access management, and FCM notification dispatch
4. **Supabase Realtime** — WebSocket-based real-time data sync for View dashboard
5. **Payment Gateway** — Stubbed mock service initially; Razorpay keys wired in later (GPay, UPI, Cash)
6. **Firebase Cloud Messaging (FCM)** — Push notifications
7. **WynkWash Admin App** (separate) — Worker assignment and service coordination

### Data Flow

**Subscription Purchase Flow:**
1. Resident selects plan + duration → Payment page
2. Mock payment confirms (real Razorpay wired later) → app calls Edge Function `create-subscription`
3. Edge Function atomically creates `community_subscriptions` record + all `subscription_wash_days` rows in a single DB transaction
4. Edge Function returns subscription ID → app navigates to Home screen

**Skip Wash Flow:**
1. Resident taps skip toggle → app calls Edge Function `skip-wash`
2. Edge Function atomically checks monthly skip count, last-day guard, then inserts `wash_skips` + updates `subscription_wash_days.status` in a transaction
3. Returns updated skip count → app refreshes UI

**Mid-Plan Upgrade Flow:**
1. Resident initiates upgrade → app calls Edge Function `calculate-upgrade-cost`
2. Edge Function returns cost breakdown
3. Resident pays → app calls Edge Function `upgrade-subscription`
4. Edge Function updates plan, deletes future wash days, re-inserts with 2-day intervals, preserves end_date

**One-Time Service Booking Flow:**
1. Resident selects service from catalog (reads `services` table)
2. Resident picks date + slot → Mock payment confirms
3. App calls Edge Function `create-service-request`
4. Edge Function creates `community_service_requests` record with status "pending"
5. Admin app views pending requests → assigns worker → updates `worker_id` field
6. Worker assignment triggers `worker_access_log` entry with time window via Edge Function `assign-worker-access`
7. Realtime updates View dashboard

**View Dashboard Real-Time Flow:**
1. View user logs in → subscribes to Realtime channels for `apartment_workers` and `worker_access_log`
2. Admin app adds/removes worker → Supabase broadcasts change
3. View dashboard receives event → updates UI within 2 seconds

**FCM Notification Dispatch Flow:**
1. Triggering event occurs (wash complete, skip, expiry, worker change)
2. Edge Function `send-notification` fetches user's `fcm_token` and notification preferences
3. Sends FCM message only if preference is enabled

### Technology Stack

- **Frontend:** Flutter 3.7+, Dart
- **State Management:** StatefulWidget + SharedPreferences (no Bloc/Provider yet)
- **Backend:** Supabase (PostgreSQL 15+, Edge Functions via Deno/TypeScript, Realtime)
- **Payment:** Mock stub initially; Razorpay SDK wired when keys are available
- **Notifications:** Firebase Cloud Messaging (FCM)
- **Theme:** Primary #01102B, Accent #2A4371

## Edge Functions

All high-scalability operations run as Supabase Edge Functions (Deno/TypeScript). The Flutter app calls these via `POST /functions/v1/<name>` with the user's Bearer token.

| Function | Trigger | Responsibility |
|---|---|---|
| `create-subscription` | After payment confirmed | Atomically insert `community_subscriptions` + all `subscription_wash_days` in one transaction |
| `skip-wash` | Resident taps skip | Atomically check skip count + last-day guard, insert `wash_skips`, update wash day status |
| `calculate-upgrade-cost` | Resident opens upgrade page | Compute and return upgrade cost breakdown |
| `upgrade-subscription` | After upgrade payment | Update plan type, delete future wash days, re-insert with 2-day intervals, preserve end_date |
| `create-service-request` | After service booking payment | Insert `community_service_requests` with status `pending`, `worker_id = null` |
| `assign-worker-access` | Called by Admin app on worker assignment | Insert `worker_access_log` with 2-hour access window |
| `remove-worker-access` | Called when booking completed/cancelled | Set `worker_access_log.status = 'removed'` |
| `send-notification` | Called by other edge functions | Fetch FCM token + preferences, dispatch FCM message if enabled |

## Components and Interfaces

### Phase 4: Vehicle Registration

**lib/onboarding/vehicle_registration_page.dart**
- Displays form to add vehicle: license plate, type (HATCHBACK/SEDAN/SUV), brand, model, color, year
- Reads existing vehicles from `vehicles` table where `apartment_id = user's apartment_id`
- Writes new vehicles to `vehicles` table with `apartment_id` set (links directly to `apartments.id`)
- Validates license plate is non-empty
- "Continue" button navigates to plan selection

**lib/onboarding/onboarding_flow.dart**
- Orchestrates: vehicle registration → plan selection → payment → home
- Checks if user has vehicles; if not, shows vehicle registration first

### Phase 5: Subscription

**lib/subscription/plan_selection_page.dart**
- Displays two plan cards: Ultra (wash every 3 days) and Ultra Pro (wash every 2 days)
- Duration toggle: 1 month, 3 months, 6 months
- Shows base price, bundle discount (strikethrough original), total washes
- "Select Plan" button navigates to payment page

**lib/subscription/payment_page.dart**
- Accepts `planType`, `durationMonths`, `amountInPaise` as constructor args
- Shows payment summary with mock "Confirm Payment" button (Razorpay SDK wired later when keys available)
- On confirm: calls Edge Function `create-subscription`, then navigates to home screen
- On failure: shows error snackbar, stays on page

**lib/subscription/upgrade_page.dart**
- Calls Edge Function `calculate-upgrade-cost` to get cost breakdown
- Displays: new plan total, amount already paid, usage credit, upgrade cost
- Mock "Pay Upgrade" button (Razorpay wired later)
- On confirm: calls Edge Function `upgrade-subscription`

**lib/subscription/slot_selection_page.dart**
- Displays 7 slot options: Early Morning (6-8 AM), Morning (8-10 AM), Evening (4-6 PM), Late Evening (6-8 PM), ANY, Before 7 AM, After 7 PM
- Ultra Pro: all slots selectable
- Ultra: all slots disabled, shows upgrade nudge on tap
- Saves selected slot to `community_subscriptions.slot_preference`

### Phase 6: Home Screen

**lib/home/home_screen.dart**
- Main resident dashboard
- Displays subscription card, wash calendar, skip toggle, one-time booking button
- Shows upgrade nudge banner if Ultra plan

**lib/home/widgets/subscription_card.dart**
- Shows plan name, next wash date, washes remaining
- Displays subscription status (active/expired)

**lib/home/widgets/wash_calendar.dart**
- Calendar view of upcoming wash days
- Highlights scheduled, completed, skipped days

**lib/home/widgets/skip_toggle.dart**
- Toggle for next wash day
- Shows skips remaining this month (max 3)
- Disabled if 3 skips used or would skip all remaining days

**lib/home/widgets/upgrade_nudge_banner.dart**
- Persistent banner for Ultra users
- "Upgrade to Ultra Pro" CTA

### Phase 7: Slot Selection

(Covered in Phase 5 components above)

### Phase 8: One-Time Service Booking

**lib/services/service_list_page.dart**
- Fetches services from `services` table where `is_active = true`
- Displays service cards with name, description, price, savings

**lib/services/service_detail_page.dart**
- Shows full service details including `inner_description` as bullet list
- "Book Now" button navigates to booking page

**lib/services/service_booking_page.dart**
- Date picker for service date
- Slot picker (same 7 slots as subscription)
- Vehicle selector (from user's registered vehicles)
- Mock payment confirmation (Razorpay wired later)
- On confirm: calls Edge Function `create-service-request`; show confirmation dialog ("Request received, pending allocation")

### Phase 9: View Dashboard

**lib/view_dashboard/view_dashboard_page.dart**
- Search bar for flat number, owner name, or car plate
- Worker list (permanent + temporary with active access)
- Real-time updates via Supabase Realtime

**lib/view_dashboard/flat_detail_page.dart**
- Displays owner name, phone, flat number
- Lists all registered vehicles for that flat

**lib/view_dashboard/widgets/worker_list_tile.dart**
- Shows worker name, ID, access type (permanent/temporary)
- Highlights active access window for temporary workers

### Phase 10: Notifications

**lib/core/services/notification_service.dart**
- Initializes FCM
- Registers device token with Supabase (stores in `users.fcm_token`)
- Handles foreground/background/terminated notification events
- Routes to appropriate screen based on notification type

**lib/settings/notification_preferences_page.dart**
- Toggles for: wash completion, skip confirmation, subscription expiry, upgrade nudge
- Saves preferences to `users` table

**main.dart updates**
- Initialize FCM before runApp
- Request notification permissions (iOS)

### Shared Services

**lib/core/services/subscription_service.dart**
- `getActiveSubscription(userId)` — fetches current subscription
- `calculateWashDays(planType, startDate, durationMonths)` — pure function returning `List<DateTime>` (used locally for display; actual DB write done by edge function)
- `canSkipWash(subscriptionId, date)` — local pre-check before calling edge function
- `skipWash(subscriptionId, userId, washDate)` — calls Edge Function `skip-wash`
- `upgradeSubscription(subscriptionId, newPlanTotal)` — calls Edge Function `upgrade-subscription`
- `updateSubscriptionStatus(subscriptionId)` — sets `expired` if past `end_date`
- `updateSlotPreference(subscriptionId, slot)` — updates `slot_preference`; rejects if plan is Ultra

**lib/core/services/payment_service.dart**
- `initiatePayment(amountInPaise, description, onSuccess, onFailure)` — mock stub that immediately calls `onSuccess` with a generated mock payment ID
- Designed so Razorpay SDK can be dropped in later by replacing the stub implementation
- `handlePaymentSuccess(paymentId, orderId)` — callback
- `handlePaymentFailure(error)` — callback

**lib/core/services/realtime_service.dart**
- `subscribeToWorkerUpdates(apartmentId, callback)` — Realtime channel for View dashboard
- `unsubscribe()` — cleanup

## Data Models

### Community-Owned Tables

**community_subscriptions**
```sql
CREATE TABLE community_subscriptions (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id UUID NOT NULL REFERENCES users(id),
  apartment_id UUID NOT NULL REFERENCES apartments(id),
  plan_type TEXT NOT NULL CHECK (plan_type IN ('ultra', 'ultra_pro')),
  duration_months INTEGER NOT NULL CHECK (duration_months IN (1, 3, 6)),
  start_date DATE NOT NULL,
  end_date DATE NOT NULL,
  status TEXT NOT NULL DEFAULT 'active' CHECK (status IN ('active', 'expired', 'cancelled')),
  total_washes INTEGER NOT NULL,
  washes_taken INTEGER NOT NULL DEFAULT 0,
  amount_paid INTEGER NOT NULL, -- in paise
  payment_id TEXT,
  slot_preference TEXT, -- nullable for Ultra users
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);
CREATE INDEX idx_community_subscriptions_user ON community_subscriptions(user_id);
CREATE INDEX idx_community_subscriptions_status ON community_subscriptions(status);
```

**subscription_wash_days**
```sql
CREATE TABLE subscription_wash_days (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  subscription_id UUID NOT NULL REFERENCES community_subscriptions(id) ON DELETE CASCADE,
  wash_date DATE NOT NULL,
  status TEXT NOT NULL DEFAULT 'scheduled' CHECK (status IN ('scheduled', 'completed', 'skipped')),
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  UNIQUE(subscription_id, wash_date)
);
CREATE INDEX idx_subscription_wash_days_sub ON subscription_wash_days(subscription_id);
CREATE INDEX idx_subscription_wash_days_date ON subscription_wash_days(wash_date);
```

**wash_skips**
```sql
CREATE TABLE wash_skips (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  subscription_id UUID NOT NULL REFERENCES community_subscriptions(id) ON DELETE CASCADE,
  user_id UUID NOT NULL REFERENCES users(id),
  wash_date DATE NOT NULL,
  month_year TEXT NOT NULL, -- format: YYYY-MM
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);
CREATE INDEX idx_wash_skips_sub_month ON wash_skips(subscription_id, month_year);
```

**community_service_requests**
```sql
CREATE TABLE community_service_requests (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id UUID NOT NULL REFERENCES users(id),
  apartment_id UUID NOT NULL REFERENCES apartments(id),
  service_id UUID NOT NULL REFERENCES services(id),
  vehicle_id UUID NOT NULL REFERENCES vehicles(id),
  scheduled_date DATE NOT NULL,
  slot_preference TEXT,
  status TEXT NOT NULL DEFAULT 'pending' CHECK (status IN ('pending', 'confirmed', 'in_progress', 'completed', 'cancelled')),
  amount_paid INTEGER NOT NULL, -- in paise
  payment_id TEXT,
  worker_id UUID, -- nullable, set by Admin app
  notes TEXT,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);
CREATE INDEX idx_community_service_requests_user ON community_service_requests(user_id);
CREATE INDEX idx_community_service_requests_status ON community_service_requests(status);
CREATE INDEX idx_community_service_requests_apartment ON community_service_requests(apartment_id);
```

**apartment_workers**
```sql
CREATE TABLE apartment_workers (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  apartment_id UUID NOT NULL REFERENCES apartments(id),
  worker_id UUID NOT NULL, -- references worker in Admin system
  worker_name TEXT NOT NULL,
  worker_phone TEXT NOT NULL,
  access_type TEXT NOT NULL CHECK (access_type IN ('permanent', 'temporary')),
  is_active BOOLEAN NOT NULL DEFAULT TRUE,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  UNIQUE(apartment_id, worker_id)
);
CREATE INDEX idx_apartment_workers_apt ON apartment_workers(apartment_id);
```

**worker_access_log**
```sql
CREATE TABLE worker_access_log (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  apartment_id UUID NOT NULL REFERENCES apartments(id),
  worker_id UUID NOT NULL,
  worker_name TEXT NOT NULL,
  service_request_id UUID REFERENCES community_service_requests(id),
  access_start TIMESTAMPTZ NOT NULL,
  access_end TIMESTAMPTZ NOT NULL,
  status TEXT NOT NULL DEFAULT 'active' CHECK (status IN ('active', 'expired', 'removed')),
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);
CREATE INDEX idx_worker_access_log_apt_status ON worker_access_log(apartment_id, status);
CREATE INDEX idx_worker_access_log_window ON worker_access_log(access_start, access_end);
```

### Shared Platform Tables (Read-Only)

**vehicles** (owned by WynkWash platform — column `flat_id` renamed to `apartment_id`)
```sql
-- Schema reference (not created by Community app)
-- Migration required: ALTER TABLE vehicles RENAME COLUMN flat_id TO apartment_id;
-- id, user_id, vehicle_type, brand_name, car_model, license, status, color, year, apartment_id (FK → apartments.id)
```

**services** (owned by WynkWash platform)
```sql
-- Schema reference (not created by Community app)
-- id, name, category, description, base_price, mrp, save_amount, duration_minutes, is_active, inner_description, service_for
```

### Dart Models

**SubscriptionPlan**
```dart
enum PlanType { ultra, ultraPro }

class SubscriptionPlan {
  final PlanType type;
  final int durationMonths;
  final int totalWashes;
  final int amountInPaise;
  final int originalAmountInPaise; // for bundle discount display
  
  int get washIntervalDays => type == PlanType.ultra ? 3 : 2;
  String get displayName => type == PlanType.ultra ? 'Ultra' : 'Ultra Pro';
}
```

**Subscription**
```dart
class Subscription {
  final String id;
  final String userId;
  final String apartmentId;
  final PlanType planType;
  final int durationMonths;
  final DateTime startDate;
  final DateTime endDate;
  final String status; // active, expired, cancelled
  final int totalWashes;
  final int washesTaken;
  final int amountPaid;
  final String? paymentId;
  final String? slotPreference;
  final DateTime createdAt;
}
```

**WashDay**
```dart
class WashDay {
  final String id;
  final String subscriptionId;
  final DateTime washDate;
  final String status; // scheduled, completed, skipped
}
```

**ServiceRequest**
```dart
class ServiceRequest {
  final String id;
  final String userId;
  final String apartmentId;
  final String serviceId;
  final String vehicleId;
  final DateTime scheduledDate;
  final String? slotPreference;
  final String status; // pending, confirmed, in_progress, completed, cancelled
  final int amountPaid;
  final String? paymentId;
  final String? workerId;
  final String? notes;
}
```

**Service** (from platform)
```dart
class Service {
  final String id;
  final String name;
  final String category;
  final String description;
  final int basePrice;
  final int mrp;
  final int saveAmount;
  final int durationMinutes;
  final bool isActive;
  final List<String> innerDescription;
  final String serviceFor;
}
```

**Vehicle** (from platform)
```dart
class Vehicle {
  final String id;
  final String userId;
  final String vehicleType; // HATCHBACK, SEDAN, SUV
  final String brandName;
  final String carModel;
  final String license;
  final String status;
  final String? color;
  final int? year;
  final String? apartmentId; // renamed from flat_id; FK → apartments.id
}
```

**WorkerAccess**
```dart
class WorkerAccess {
  final String id;
  final String apartmentId;
  final String workerId;
  final String workerName;
  final String? serviceRequestId;
  final DateTime accessStart;
  final DateTime accessEnd;
  final String status; // active, expired, removed
  
  bool get isCurrentlyActive {
    final now = DateTime.now();
    return status == 'active' && now.isAfter(accessStart) && now.isBefore(accessEnd);
  }
}
```

## Business Logic

### Wash Day Allocation Algorithm

```dart
List<DateTime> calculateWashDays(PlanType planType, DateTime startDate, int durationMonths) {
  final intervalDays = planType == PlanType.ultra ? 3 : 2;
  final endDate = DateTime(startDate.year, startDate.month + durationMonths, startDate.day);
  
  final washDays = <DateTime>[];
  var currentDate = startDate;
  
  while (currentDate.isBefore(endDate) || currentDate.isAtSameMomentAs(endDate)) {
    washDays.add(currentDate);
    currentDate = currentDate.add(Duration(days: intervalDays));
  }
  
  return washDays;
}
```

### Skip Eligibility Check

```dart
Future<bool> canSkipWash(String subscriptionId, DateTime washDate) async {
  final monthYear = '${washDate.year}-${washDate.month.toString().padLeft(2, '0')}';
  
  // Count skips this month
  final skipsThisMonth = await supabase
    .from('wash_skips')
    .select()
    .eq('subscription_id', subscriptionId)
    .eq('month_year', monthYear)
    .count();
  
  if (skipsThisMonth >= 3) return false;
  
  // Check if skipping would skip all remaining days in month
  final remainingDaysInMonth = await supabase
    .from('subscription_wash_days')
    .select()
    .eq('subscription_id', subscriptionId)
    .gte('wash_date', washDate)
    .lt('wash_date', DateTime(washDate.year, washDate.month + 1, 1))
    .neq('status', 'skipped')
    .count();
  
  return remainingDaysInMonth > 1; // Must leave at least one day
}
```

### Mid-Plan Upgrade Cost Calculation

```dart
int calculateUpgradeCost(Subscription currentSub, PlanType newPlan, int newPlanTotal) {
  final usageRatio = currentSub.washesTaken / currentSub.totalWashes;
  final usedAmount = (usageRatio * currentSub.amountPaid).round();
  final upgradeCost = newPlanTotal - currentSub.amountPaid - usedAmount;
  return upgradeCost.clamp(0, newPlanTotal); // Never negative
}
```

### Bundle Pricing (in paise)

```dart
class PricingConfig {
  static const ultraProMonthly = 600000; // ₹6,000
  static const ultraPro3Month = 1600000; // ₹16,000 (was ₹18,000)
  static const ultraPro6Month = 3000000; // ₹30,000 (was ₹36,000)
  
  static const ultraMonthly = 500000; // ₹5,000
  static const ultra3Month = 1350000; // ₹13,500 (was ₹15,000)
  static const ultra6Month = 1500000; // ₹15,000 (was ₹18,000)
  
  static int getPrice(PlanType type, int months) {
    if (type == PlanType.ultraPro) {
      switch (months) {
        case 1: return ultraProMonthly;
        case 3: return ultraPro3Month;
        case 6: return ultraPro6Month;
      }
    } else {
      switch (months) {
        case 1: return ultraMonthly;
        case 3: return ultra3Month;
        case 6: return ultra6Month;
      }
    }
    throw ArgumentError('Invalid plan configuration');
  }
  
  static int getOriginalPrice(PlanType type, int months) {
    final monthly = type == PlanType.ultraPro ? ultraProMonthly : ultraMonthly;
    return monthly * months;
  }
}
```

### Worker Access Window

```dart
Future<void> createWorkerAccess(String serviceRequestId, String workerId, String workerName, DateTime scheduledTime) async {
  final accessStart = scheduledTime;
  final accessEnd = scheduledTime.add(Duration(hours: 2));
  
  await supabase.from('worker_access_log').insert({
    'apartment_id': apartmentId,
    'worker_id': workerId,
    'worker_name': workerName,
    'service_request_id': serviceRequestId,
    'access_start': accessStart.toIso8601String(),
    'access_end': accessEnd.toIso8601String(),
    'status': 'active',
  });
}

Future<void> removeWorkerAccess(String serviceRequestId) async {
  await supabase
    .from('worker_access_log')
    .update({'status': 'removed'})
    .eq('service_request_id', serviceRequestId);
}
```

### Subscription Status Check

```dart
Future<void> updateSubscriptionStatus(String subscriptionId) async {
  final sub = await supabase
    .from('community_subscriptions')
    .select()
    .eq('id', subscriptionId)
    .single();
  
  final endDate = DateTime.parse(sub['end_date']);
  final now = DateTime.now();
  
  if (now.isAfter(endDate) && sub['status'] == 'active') {
    await supabase
      .from('community_subscriptions')
      .update({'status': 'expired'})
      .eq('id', subscriptionId);
  }
}
```


## Correctness Properties

*A property is a characteristic or behavior that should hold true across all valid executions of a system — essentially, a formal statement about what the system should do. Properties serve as the bridge between human-readable specifications and machine-verifiable correctness guarantees.*

### Property 1: Vehicle persistence round-trip

*For any* valid vehicle data (non-empty license plate, valid type, brand, model) saved by a resident, querying the `vehicles` table by `apartment_id` should return a record containing that vehicle's license plate and type.

**Validates: Requirements 1.2, 1.3, 1.6**

### Property 2: License plate validation rejects empty inputs

*For any* string composed entirely of whitespace characters (or the empty string), attempting to save a vehicle with that license plate should be rejected and no record should be created in the `vehicles` table.

**Validates: Requirements 1.4**

### Property 3: Bundle pricing correctness

*For any* plan type (Ultra or Ultra Pro) and duration (1, 3, or 6 months), the price returned by `PricingConfig.getPrice` should match the configured bundle price, and for durations > 1 month the bundle price should be strictly less than `monthly_price * duration_months`.

**Validates: Requirements 2.5, 2.6, 2.7, 20.1, 20.2, 20.3**

### Property 4: Wash count calculation

*For any* plan type and duration in months, the total wash count should equal `floor(duration_days / interval_days)` where `interval_days` is 3 for Ultra and 2 for Ultra Pro, and `duration_days` is the number of days in the subscription period.

**Validates: Requirements 2.8, 4.4**

### Property 5: Subscription creation on successful payment

*For any* successful payment with a valid plan type, duration, and amount, a `community_subscriptions` record should exist with `status = 'active'`, the correct `payment_id`, and `end_date = start_date + duration_months`.

**Validates: Requirements 3.2, 3.3, 3.5, 3.6**

### Property 6: No subscription created on failed payment

*For any* failed payment attempt, no new record should be created in `community_subscriptions` for that user.

**Validates: Requirements 3.4**

### Property 7: Wash day interval invariant

*For any* subscription (Ultra or Ultra Pro), all consecutive pairs of allocated wash days in `subscription_wash_days` should be separated by exactly `interval_days` (3 for Ultra, 2 for Ultra Pro), and no wash day should fall after the subscription `end_date`.

**Validates: Requirements 4.1, 4.2, 4.3, 4.5**

### Property 8: Skip does not reduce wash count

*For any* subscription and any valid skip action, the `total_washes` field in `community_subscriptions` should remain unchanged after the skip, and a record should exist in `wash_skips` for that date.

**Validates: Requirements 6.2, 6.3**

### Property 9: Monthly skip limit enforcement

*For any* subscription, the count of records in `wash_skips` for any given `month_year` value should never exceed 3, and any attempt to create a 4th skip in the same month should be rejected.

**Validates: Requirements 6.4, 6.5, 6.6**

### Property 10: Cannot skip all wash days in a month

*For any* subscription and any month, if there is only one non-skipped wash day remaining in that month, attempting to skip it should be rejected.

**Validates: Requirements 6.7**

### Property 11: Slot selection persisted for Ultra Pro users

*For any* Ultra Pro subscription and any valid slot selection, the `slot_preference` field in `community_subscriptions` should be updated to the selected slot value.

**Validates: Requirements 7.2, 7.5**

### Property 12: Slot selection blocked for Ultra users

*For any* Ultra subscription, calling the slot selection function should return an error and `slot_preference` should remain unchanged.

**Validates: Requirements 7.3, 7.4**

### Property 13: Upgrade cost formula correctness

*For any* active Ultra subscription with `washes_taken >= 0` and `total_washes > 0`, the upgrade cost should equal `new_plan_total - amount_paid - floor(washes_taken / total_washes * amount_paid)` and should never be negative.

**Validates: Requirements 8.2**

### Property 14: Upgrade preserves end date and recalculates wash days

*For any* successful upgrade from Ultra to Ultra Pro, the subscription `end_date` should be unchanged, `plan_type` should be `'ultra_pro'`, and all remaining wash days from the upgrade date onward should have 2-day intervals.

**Validates: Requirements 8.3, 8.4, 8.5**

### Property 15: Active services filter

*For any* service list fetched from the `services` table, no service with `is_active = false` should appear in the result.

**Validates: Requirements 9.1, 25.2**

### Property 16: Service display completeness

*For any* active service, the rendered service card should contain the service name, description, `base_price`, `mrp`, `save_amount`, and all items from `inner_description`.

**Validates: Requirements 9.2, 25.3, 25.4**

### Property 17: Service request created with pending status and no worker

*For any* successful one-time service booking payment, a `community_service_requests` record should exist with `status = 'pending'` and `worker_id = null`.

**Validates: Requirements 9.5, 9.6**

### Property 18: Worker access window is exactly 2 hours

*For any* worker assignment to a service request, the `access_end` in `worker_access_log` should equal `access_start + 2 hours`.

**Validates: Requirements 10.2, 10.3**

### Property 19: Worker access removed on terminal status

*For any* service request whose status transitions to `'completed'` or `'cancelled'`, the corresponding `worker_access_log` record should have `status = 'removed'`.

**Validates: Requirements 10.4, 10.5**

### Property 20: View dashboard search correctness

*For any* search query (flat number, owner name, or car plate), all returned results should contain the query string in the relevant field, and no results should be returned that do not match the query.

**Validates: Requirements 12.2, 12.3, 12.4**

### Property 21: Worker list shows only active access windows

*For any* apartment's worker list, a worker should appear as "allowed" if and only if they have a `worker_access_log` record with `status = 'active'` and the current time is within `[access_start, access_end]`.

**Validates: Requirements 14.1, 14.2, 14.3, 14.4**

### Property 22: Subscription expiry status transition

*For any* subscription where `now() > end_date`, the subscription `status` should be `'expired'`, and the home screen should show no upcoming wash days and should show a renewal prompt.

**Validates: Requirements 24.1, 24.2, 24.3**

### Property 23: Expired subscription blocks operations

*For any* expired subscription, both the skip operation and the slot selection operation should be rejected with an appropriate error.

**Validates: Requirements 24.5**

### Property 24: Upgrade nudge visible for Ultra users

*For any* resident with an active Ultra plan, the upgrade nudge widget should be present in the widget tree on the home screen, service booking screen, and slot selection screen.

**Validates: Requirements 5.7, 7.4, 8.1, 9.8**

## Error Handling

### Payment Errors

- **Razorpay failure callback**: Display a user-friendly error message ("Payment failed. Please try again."), log the error code, and do not create any subscription or service request record.
- **Network timeout during payment**: Show a retry option. Do not assume payment succeeded.
- **Duplicate payment detection**: Check for existing `payment_id` before creating subscription; return existing record if found.

### Supabase API Errors

- **401 Unauthorized**: Clear session, redirect to login page.
- **404 Not Found**: Show "Data not found" message; do not crash.
- **500 Server Error**: Show "Something went wrong. Please try again." with a retry button.
- **Network unavailable**: Show offline banner; cache last known subscription state in SharedPreferences.

### Vehicle Registration Errors

- **Duplicate license plate**: Show "This vehicle is already registered" message.
- **apartment_id not found**: Show "Could not link vehicle to your apartment. Please contact support."

### Skip Errors

- **Skip limit reached**: Disable toggle and show "You've used all 3 skips for this month."
- **Last day in month**: Disable toggle and show "Cannot skip — this is your only wash day this month."
- **Concurrent skip race condition**: Use Supabase RPC with a transaction to atomically check and insert skip records.

### Realtime Connection Errors

- **Realtime disconnected**: Show a subtle "Reconnecting..." indicator; attempt reconnect with exponential backoff.
- **Channel subscription failure**: Fall back to polling every 30 seconds.

### FCM Errors

- **Token registration failure**: Retry silently on next app launch; notifications are non-critical.
- **Notification delivery failure**: Do not surface to user; log for monitoring.

## Testing Strategy

### Dual Testing Approach

Both unit tests and property-based tests are required. They are complementary:
- **Unit tests** verify specific examples, integration points, and edge cases
- **Property-based tests** verify universal correctness across all valid inputs

### Property-Based Testing

**Library:** `dart_test` with `fast_check` package (or `test` + custom generators). For Dart, use the `propcheck` package or implement generators using `dart:math` Random with the `test` package's `setUp`/`tearDown`.

Each property test must run a minimum of **100 iterations** with randomized inputs.

Each test must include a comment tag in the format:
```
// Feature: wynkwash-community-phases-4-10, Property N: <property_text>
```

**Property tests to implement:**

| Property | Test Description | Key Generators |
|---|---|---|
| P1 | Vehicle persistence round-trip | Random license plates, vehicle types |
| P2 | License plate validation | Whitespace strings, empty string |
| P3 | Bundle pricing correctness | All (plan, duration) combinations |
| P4 | Wash count calculation | Random durations 1-6 months, both plan types |
| P5 | Subscription creation on payment | Random plan/duration/amount combos |
| P6 | No subscription on failed payment | Random failure codes |
| P7 | Wash day interval invariant | Random start dates, both plan types, 1-6 months |
| P8 | Skip does not reduce wash count | Random subscriptions with wash days |
| P9 | Monthly skip limit | Random months, attempt 4+ skips |
| P10 | Cannot skip last day in month | Subscriptions with 1 remaining day |
| P11 | Slot selection persisted (Ultra Pro) | All 7 slot values |
| P12 | Slot selection blocked (Ultra) | All 7 slot values |
| P13 | Upgrade cost formula | Random washes_taken, total_washes, amounts |
| P14 | Upgrade preserves end date | Random upgrade points in subscription |
| P15 | Active services filter | Mixed active/inactive service lists |
| P16 | Service display completeness | Random service objects |
| P17 | Service request pending + no worker | Random service/vehicle combos |
| P18 | Worker access window 2 hours | Random scheduled times |
| P19 | Worker access removed on terminal | Both completed and cancelled statuses |
| P20 | View dashboard search correctness | Random flat/owner/plate queries |
| P21 | Worker list active access only | Random access windows, some expired |
| P22 | Subscription expiry transition | Dates before and after end_date |
| P23 | Expired subscription blocks ops | Expired subscriptions |
| P24 | Upgrade nudge for Ultra users | Ultra and Ultra Pro subscriptions |

### Unit Tests

Unit tests should focus on:

1. **Routing logic** — `_checkAuth` in `app.dart` routes correctly for each auth state (logged out, profile incomplete, no vehicles, no subscription, active subscription)
2. **Pricing display** — `PricingConfig.getPrice` returns correct values for all 6 plan/duration combinations
3. **Date calculation** — `calculateWashDays` returns correct dates for known inputs
4. **Upgrade cost** — `calculateUpgradeCost` returns correct value for known subscription states
5. **Skip eligibility** — `canSkipWash` returns false when 3 skips used, false when last day in month
6. **Worker access** — `isCurrentlyActive` returns correct value for known time windows
7. **Search filtering** — search function returns correct results for known flat/owner/plate queries
8. **Notification preferences** — disabling a notification type prevents that notification from being sent

### Integration Tests

- Full onboarding flow: profile complete → vehicle registration → plan selection → payment → home screen
- Subscription purchase: Razorpay mock → subscription created → wash days allocated
- Skip flow: skip toggle → wash_skips record created → total_washes unchanged
- Upgrade flow: upgrade cost calculated → payment → plan updated → wash days recalculated
- View dashboard: Realtime event → UI updated within 2 seconds

### Test File Structure

```
test/
  unit/
    pricing_config_test.dart
    wash_day_calculator_test.dart
    upgrade_cost_test.dart
    skip_eligibility_test.dart
    worker_access_test.dart
    search_filter_test.dart
  property/
    vehicle_persistence_test.dart
    wash_day_interval_test.dart
    skip_limit_test.dart
    pricing_property_test.dart
    service_filter_test.dart
    upgrade_property_test.dart
    worker_access_property_test.dart
    search_property_test.dart
  integration/
    onboarding_flow_test.dart
    subscription_flow_test.dart
    view_dashboard_realtime_test.dart
```
