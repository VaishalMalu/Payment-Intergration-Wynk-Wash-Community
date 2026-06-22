# WynkWash – Complete System Design

## 1. Apps in the Ecosystem

| App | Users |
|---|---|
| WynkWash Community | Residents, Apartment View Only (Secretary) |
| WynkWash Worker App | Admin, Apartment Coordinator, Worker |
| WynkWash | Normal (non-community) booking users |

---

## 2. Roles

### WynkWash Community App
- **Resident (Community User)** — signs up, joins apartment, subscribes, manages their cars and wash schedule
- **Apartment View Only User (Secretary)** — login created by Admin, uses `view_<apartment_name>` credentials, read-only dashboard for entrance/security use

### WynkWash Worker App
- **Admin** — WynkWash internal staff, global control over all operations
- **Apartment Coordinator** — per-apartment staff, manages daily scheduling and wash tracking
- **Worker** — field staff, performs washes

> Admin is not a visible role in the Community App. All admin operations happen in the Worker App.

---

## 3. Admin — Full Responsibilities

### 3.1 Apartment Onboarding
Admin creates each apartment in the system. Required fields:

| Field | Details |
|---|---|
| Apartment Name | Full society name |
| Location / Address | Full address + pin on map |
| City | Auto-detected or manual |
| Total Flats | Number of residential units |
| Serviceable | Toggle — whether apartment is live for user discovery |
| Coordinator Assigned | Link to the coordinator account for this apartment |

After creation, the apartment appears in the dropdown for community users during signup.

### 3.2 Secretary (View Only) Account Creation
Admin creates the View Only login for each apartment. Fields required:

| Field | Details |
|---|---|
| Login Handle | `view_<apartment_name>` e.g. `view_casagrandboom` |
| Password | Set by Admin, shareable with security desk |
| Apartment Link | Which apartment this login belongs to |
| Contact Name | Name of the secretary or security in-charge |
| Contact Phone | For Admin to reach them |
| Notification Preference | Push / SMS for worker add/suspend alerts |

Once created, the secretary can log in via the Community App using the Secretary / View login tab. They cannot self-register — only Admin can create this account.

### 3.3 Worker Pool Management

| Action | Details |
|---|---|
| Add Worker | Name, phone, photo, ID proof, skills (wash / interior / spa) |
| Assign to Apartment | Worker linked to one or more apartments |
| Suspend Worker | Immediately removes from allowed list + notifies View Only user |
| Reinstate Worker | Re-adds to allowed list + notifies View Only user |
| View Worker History | Apartments served, attendance record, complaints |

### 3.4 Subscription Oversight
- View all active subscriptions across all apartments
- Handle full-month skip requests escalated from coordinators
- Approve or reject pro-rated refund/credit requests
- Override upgrade cost calculations if needed

### 3.5 Time Slot Configuration (per apartment)
Admin can enable, disable, add, or modify time slots per apartment:

| Slot | Window |
|---|---|
| Early Morning | 6:00 AM – 8:00 AM |
| Morning | 8:00 AM – 10:00 AM |
| Evening | 4:00 PM – 6:00 PM |
| Late Evening | 6:00 PM – 8:00 PM |
| Before 7 AM | Before 7:00 AM |
| After 7 PM | After 7:00 PM |
| Any | No preference |

Coordinators and higher roles can also modify these. Normal users only see slots enabled for their apartment.

### 3.6 Absence & Reallocation
- Receives a reallocation request from the Coordinator when a worker is marked absent
- Reviews the request and assigns a replacement worker from another apartment or the spare pool
- Sends the replacement worker to the apartment for that day

### 3.7 One-off Service Worker Assignment
When a community user books a one-off service (interior cleaning, car spa, etc.):
- Admin or auto-assignment logic assigns a worker
- Worker is added to the apartment's allowed list for that specific date + time window (estimated duration + 2hr buffer)
- On service completion or cancellation → worker is automatically removed from allowed list

---

## 4. Apartment Coordinator — Full Responsibilities

### 4.1 Daily Schedule Setup
- Allocates wash days per car (e.g. Flat 101 → Mon / Wed / Fri)
- Assigns specific workers to specific cars for each day
- Tags body cam IDs to workers — ML pipeline uses this to split footage per car/user

### 4.2 Worker Attendance
- Marks each worker Present or Absent at start of day
- If absent → raises a replacement request to Admin (not a direct reassignment)
- Admin receives the request and allocates a replacement worker
- Coordinator can reallocate available workers to cover cars on the fly while waiting for Admin's response

### 4.3 Wash Completion Approval
- Worker performs the wash and submits a completion request from their app (with photos)
- Coordinator receives the request and reviews the submitted photos
- Coordinator approves or rejects the job:
  - Approved → wash marked complete for that car/user, proof photo pushed to user's history
  - Rejected → worker is notified to redo or fix the issue

### 4.4 Allowed Workers List
- Sees live list of workers authorized for their apartment
- Each entry shows: worker name, access window, reason (regular / one-off service)
- Suspended workers drop off immediately with a notification

### 4.5 Skip / Reschedule Visibility
- Sees which users have toggled skip for upcoming days
- Sees "pending admin approval" flag for users who have requested a full-month skip
- Cannot approve full-month skips — escalates to Admin

---

## 5. Worker — Responsibilities

- Sees their assigned cars for the day
- Performs the wash
- Submits a completion request with photos from their app
- Coordinator reviews and approves/rejects the submission
- Body cam is tagged to them by the Coordinator at start of shift

---

## 6. Community User — Full Flow

### 6.1 Signup & Apartment Join
- Signs up with WhatsApp number (OTP)
- Searches for their apartment from a dropdown (text search enabled)
- Joins the apartment — this links their account to that apartment

### 6.2 Vehicle Registration
- Adds car(s): make, model, colour, number plate
- Multiple cars supported per user

### 6.3 Subscription Plans

| Plan | Frequency | Duration Options | Price |
|---|---|---|---|
| WynkWash Ultra | Once every 3 days | 1 month | ₹3,000 |
| WynkWash Ultra | Once every 3 days | 3 months | ₹8,000 (save ₹1,000) |
| WynkWash Ultra | Once every 3 days | 6 months | ₹15,000 (save ₹3,000) |
| WynkWash Ultra Pro | Once every 2 days | 1 month | ₹6,000 |
| WynkWash Ultra Pro | Once every 2 days | 3 months | ₹16,000 (save ₹2,000) |
| WynkWash Ultra Pro | Once every 2 days | 6 months | ₹30,000 (save ₹6,000) |

- Subscription is confirmed only after successful payment
- Slot selection is enabled for Ultra Pro, visible but disabled for Ultra (upgrade nudge shown)
- Upgrade nudge is shown persistently at every stage (home, calendar, booking) — similar to YouTube Premium prompts

### 6.4 Slot Selection
Available slots (enabled per apartment by Admin/Coordinator):
- Early Morning (6–8 AM)
- Morning (8–10 AM)
- Evening (4–6 PM)
- Late Evening (6–8 PM)
- Before 7 AM
- After 7 PM
- Any (no preference)

### 6.5 Wash Day Toggle (Skip)
- User sees their allocated wash days on a calendar
- Can toggle skip on any upcoming allocated day
- Skipped wash does NOT reduce their total wash count
- Limit: max 3 skips per month
- Beyond 3 skips or full-month skip → must contact Admin
- Next available slots are shown clearly for toggling

### 6.6 Upgrade Flow
Upgrade cost formula:

```
Upgrade Cost = New Plan Price
             − Amount Already Paid
             − (Washes Used / Total Washes in Plan) × Plan Price
```

Example: User on Ultra 1-month (₹3,000), used 4 of 10 washes, upgrades to Ultra Pro 1-month (₹6,000):
```
Upgrade Cost = 6000 − 3000 − (4/10 × 3000) = 6000 − 3000 − 1200 = ₹1,800
```

### 6.7 One-off Service Booking
- User can book: Interior Deep Cleaning, Complete Car Spa, etc.
- Worker is auto-assigned and added to apartment allowed list for that day + time + 2hr buffer
- On completion or cancellation → worker removed from allowed list
- User sees booking status and proof photos in their history

---

## 7. Apartment View Only User (Secretary) — Dashboard

Login: `view_<apartment_name>` via Secretary / View tab in Community App

### What they can see:
- All flats: flat number, owner name, phone, car numbers
- Full text search by flat number, resident name, car number plate
- Allowed workers list: name, photo, access window, service type
- Real-time notifications:
  - Worker suspended → alert with worker name/photo → decide to allow/disallow entry
  - New worker added/reinstated → alert with details

### What they cannot do:
- Cannot modify any data
- Cannot approve/reject anything
- Read-only access only

---

## 8. Key Data Flows

```
Admin creates Apartment
  └─> Apartment visible in Community App signup dropdown

Admin creates View Only login
  └─> Secretary logs in via Community App (Secretary tab)
  └─> Sees all flats, cars, allowed workers

Admin adds Worker to system
  └─> Assigns Worker to Apartment
  └─> View Only user notified

Admin suspends Worker
  └─> Worker removed from allowed list immediately
  └─> View Only user notified with worker details

Resident signs up → joins apartment → pays for subscription
  └─> Admin allocates workers to the apartment
  └─> Coordinator sets wash day allocation per car
  └─> Coordinator tags body cam to worker at start of shift
  └─> Worker performs wash
  └─> Worker submits completion request with photos
  └─> Coordinator reviews and approves / rejects
  └─> Approved → wash marked complete → proof photo pushed to user
  └─> User sees wash proof on home screen
  └─> Rejected → worker notified to redo

Coordinator marks Worker absent
  └─> Coordinator raises replacement request to Admin
  └─> Admin assigns replacement from pool or another apartment
  └─> Coordinator reallocates available workers in the meantime

User toggles skip (max 3/month)
  └─> Coordinator sees updated schedule
  └─> Wash count not reduced

User requests full-month skip
  └─> Coordinator flags → escalates to Admin
  └─> Admin approves/rejects

User books one-off service
  └─> Worker auto-assigned
  └─> Worker added to allowed list (date + time + 2hr buffer)
  └─> On complete/cancel → worker removed from allowed list
```

---

## 9. Notifications Summary

| Event | Who Gets Notified |
|---|---|
| Worker suspended | View Only user (Secretary) |
| Worker added / reinstated | View Only user (Secretary) |
| Worker marked absent | Admin (via Coordinator's replacement request) |
| Full-month skip requested | Admin |
| Wash completed | Resident (with photo proof) |
| One-off service worker assigned | Resident |
| One-off service worker removed (complete/cancel) | Resident |
| Subscription payment confirmed | Resident |
| Upgrade available nudge | Resident (persistent) |

---

## 10. Admin — Secretary Creation Checklist

When Admin creates a new apartment and its View Only account, the following must be set up in order:

1. Create Apartment record (name, location, total flats, city, serviceable toggle)
2. Assign Apartment Coordinator to the apartment
3. Create View Only login:
   - Login handle: `view_<apartment_name>`
   - Password (Admin-set, shared with security desk)
   - Link to apartment
   - Secretary contact name + phone
   - Notification preference (push/SMS)
4. Assign Workers to the apartment
5. Configure enabled time slots for the apartment
6. Mark apartment as Serviceable = true → now visible to residents in signup

---

## 11. Tech Notes

- Supabase used for auth, database, realtime, and edge functions
- Coordinator manually reviews worker-submitted photos and approves/rejects each wash — no ML involved
- Approved wash proof photos are stored and linked to the user's subscription wash day record
- Body cam footage is tagged to the worker by the Coordinator at start of shift; car-specific uploads are linked to the correct user by the Coordinator during the approval step
- Worker allowed list is date+time scoped — auto-expires after service window + 2hr buffer
- Upgrade cost calculation handled by Supabase Edge Function `calculate-upgrade-cost`
- Persistent sessions: residents via JWT token in SharedPreferences, View Only via saved loginData JSON

---

## 12. Database Schema (Supabase)

> All tables live in the `public` schema. UUIDs use `gen_random_uuid()`. Timestamps are `TIMESTAMPTZ` defaulting to `NOW()`.

---

### `apartments`
Core apartment record. Created by Admin.

| Column | Type | Notes |
|---|---|---|
| id | UUID PK | |
| name | TEXT | Society/apartment name |
| address | TEXT | Street address |
| full_address | TEXT | Full formatted address (from map pin) |
| city | TEXT | |
| state | TEXT | |
| latitude | FLOAT8 | Map pin lat |
| longitude | FLOAT8 | Map pin lng |
| total_flats | INTEGER | |
| location_set | BOOLEAN | Whether map pin has been confirmed |
| location | TEXT | Legacy/alias field |
| is_serviceable | BOOLEAN | Whether visible to residents in signup |
| created_at | TIMESTAMPTZ | |

---

### `apartment_view_logins`
Secretary / View Only login accounts. Created by Admin only.

| Column | Type | Notes |
|---|---|---|
| id | UUID PK | |
| apartment_id | UUID FK → apartments.id | |
| login_handle | TEXT UNIQUE | Format: `view_<apartment_name>` |
| password_hash | TEXT | Plain text for now; swap to crypt() when pgcrypto enabled |
| contact_name | TEXT | Secretary or security in-charge name |
| contact_phone | TEXT | |
| notification_preference | TEXT | `push` or `sms` |
| is_active | BOOLEAN | Admin can deactivate |
| last_login_at | TIMESTAMPTZ | Updated on each login |
| created_at | TIMESTAMPTZ | |

---

### `users`
Community app residents.

| Column | Type | Notes |
|---|---|---|
| id | UUID PK | Matches Supabase auth.users.id |
| phone | TEXT UNIQUE | Normalized to `91XXXXXXXXXX` |
| name | TEXT | |
| flat_number | TEXT | |
| apartment_id | UUID FK → apartments.id | Set during onboarding |
| created_at | TIMESTAMPTZ | |

---

### `vehicles`
Cars registered by residents.

| Column | Type | Notes |
|---|---|---|
| id | UUID PK | |
| user_id | UUID FK → users.id | |
| apartment_id | UUID | Matches users.apartment_id (no FK constraint — legacy) |
| license | TEXT | Number plate, uppercased |
| vehicle_type | TEXT | e.g. `car`, `suv` |
| brand_name | TEXT | e.g. `Honda`, `Tata` |
| car_model | TEXT | |
| color | TEXT | |
| year | INTEGER | |
| status | TEXT | `ACTIVE` / `INACTIVE` |
| created_at | TIMESTAMPTZ | |

---

### `community_subscriptions`
Active and historical subscriptions per resident.

| Column | Type | Notes |
|---|---|---|
| id | UUID PK | |
| user_id | UUID FK → users.id | |
| apartment_id | UUID FK → apartments.id | |
| plan_type | TEXT | `ultra` (3-day) or `ultra_pro` (2-day) |
| duration_months | INTEGER | `1`, `3`, or `6` |
| status | TEXT | `active`, `expired`, `cancelled` |
| start_date | DATE | |
| end_date | DATE | |
| total_washes | INTEGER | Total washes in the plan |
| washes_used | INTEGER | Washes completed so far |
| amount_paid | INTEGER | In paise |
| price_paid | NUMERIC | In INR (legacy field) |
| payment_id | TEXT | Payment gateway reference |
| slot_preference | TEXT | Time slot chosen (Ultra Pro only) |
| created_at | TIMESTAMPTZ | |

---

### `subscription_wash_days`
Individual scheduled wash dates per subscription.

| Column | Type | Notes |
|---|---|---|
| id | UUID PK | |
| subscription_id | UUID FK → community_subscriptions.id | |
| wash_date | DATE | Specific scheduled date |
| day_of_week | TEXT | Legacy field (old schema) |
| status | TEXT | `scheduled`, `completed`, `skipped` |
| worker_id | UUID | Assigned worker for this wash (set by Coordinator) |
| proof_photo_url | TEXT | URL of wash proof photo uploaded by worker |
| approved_at | TIMESTAMPTZ | When Coordinator approved the wash |
| approved_by | UUID | Coordinator user ID who approved |

Unique constraint: `(subscription_id, wash_date)`

---

### `wash_skips`
Tracks user-requested skips (max 3 per month).

| Column | Type | Notes |
|---|---|---|
| id | UUID PK | |
| subscription_id | UUID FK → community_subscriptions.id | |
| user_id | UUID FK → users.id | |
| skip_date | DATE | The wash date being skipped |
| month_year | TEXT | Format `YYYY-MM` — for monthly count queries |
| created_at | TIMESTAMPTZ | |

---

### `subscription_plans`
Source of truth for plan pricing and config. Managed by Admin.

| Column | Type | Notes |
|---|---|---|
| id | UUID PK | |
| plan_type | TEXT | `ultra` or `ultra_pro` |
| duration | INTEGER | Duration in months |
| price | INTEGER | In paise |
| total_washes | INTEGER | Total washes for this plan |
| wash_interval_days | INTEGER | `3` for Ultra, `2` for Ultra Pro |
| is_active | BOOLEAN | Admin can disable a plan |
| created_at | TIMESTAMPTZ | |

---

### `apartment_workers`
Workers permanently assigned to an apartment by Admin.

| Column | Type | Notes |
|---|---|---|
| id | UUID PK | |
| apartment_id | UUID FK → apartments.id | |
| worker_id | UUID FK → workers.id | |
| name | TEXT | Worker display name |
| phone | TEXT | |
| photo_url | TEXT | |
| skills | TEXT[] | e.g. `['wash', 'interior', 'spa']` |
| is_active | BOOLEAN | False = suspended |
| suspended_at | TIMESTAMPTZ | Set when Admin suspends |
| created_at | TIMESTAMPTZ | |

---

### `workers`
Master worker records. Managed by Admin.

| Column | Type | Notes |
|---|---|---|
| id | UUID PK | |
| name | TEXT | |
| phone | TEXT UNIQUE | |
| photo_url | TEXT | |
| id_proof_url | TEXT | |
| skills | TEXT[] | |
| status | TEXT | `active`, `suspended`, `inactive` |
| created_at | TIMESTAMPTZ | |

---

### `worker_access_log`
Tracks which workers are currently authorized to enter an apartment (includes one-off service workers).

| Column | Type | Notes |
|---|---|---|
| id | UUID PK | |
| apartment_id | UUID FK → apartments.id | |
| worker_id | UUID FK → workers.id | |
| worker_name | TEXT | Denormalized for quick display |
| access_start | TIMESTAMPTZ | When access window begins |
| access_end | TIMESTAMPTZ | When access window ends (auto-expires) |
| reason | TEXT | `regular`, `one_off_service`, `replacement` |
| service_request_id | UUID | FK → community_service_requests.id (nullable) |
| status | TEXT | `active`, `expired`, `revoked` |
| created_at | TIMESTAMPTZ | |

---

### `community_service_requests`
One-off service bookings (interior cleaning, car spa, etc.).

| Column | Type | Notes |
|---|---|---|
| id | UUID PK | |
| user_id | UUID FK → users.id | |
| apartment_id | UUID FK → apartments.id | |
| service_id | UUID | References platform services table |
| vehicle_id | UUID | References vehicles table |
| scheduled_date | DATE | |
| slot_preference | TEXT | |
| status | TEXT | `pending`, `confirmed`, `in_progress`, `completed`, `cancelled` |
| amount_paid | INTEGER | In paise |
| payment_id | TEXT | |
| worker_id | UUID | Set by Admin after booking confirmed |
| notes | TEXT | |
| created_at | TIMESTAMPTZ | |

---

### `worker_attendance`
Daily attendance log per apartment. Marked by Coordinator.

| Column | Type | Notes |
|---|---|---|
| id | UUID PK | |
| apartment_id | UUID FK → apartments.id | |
| worker_id | UUID FK → workers.id | |
| date | DATE | Attendance date |
| status | TEXT | `present`, `absent` |
| marked_by | UUID | Coordinator user ID |
| replacement_requested | BOOLEAN | True if Coordinator raised a request to Admin |
| replacement_worker_id | UUID | Set by Admin when replacement is assigned |
| created_at | TIMESTAMPTZ | |

Unique constraint: `(apartment_id, worker_id, date)`

---

### `wash_completion_requests`
Worker submits this after completing a wash. Coordinator approves/rejects.

| Column | Type | Notes |
|---|---|---|
| id | UUID PK | |
| wash_day_id | UUID FK → subscription_wash_days.id | |
| worker_id | UUID FK → workers.id | |
| apartment_id | UUID FK → apartments.id | |
| photo_urls | TEXT[] | Photos submitted by worker |
| status | TEXT | `pending`, `approved`, `rejected` |
| submitted_at | TIMESTAMPTZ | |
| reviewed_by | UUID | Coordinator user ID |
| reviewed_at | TIMESTAMPTZ | |
| rejection_reason | TEXT | Filled if rejected |

---

### `apartment_time_slots`
Time slots enabled per apartment. Managed by Admin or Coordinator.

| Column | Type | Notes |
|---|---|---|
| id | UUID PK | |
| apartment_id | UUID FK → apartments.id | |
| slot_key | TEXT | `early_morning`, `morning`, `evening`, `late_evening`, `before_7am`, `after_7pm`, `any` |
| label | TEXT | Display label e.g. `Early Morning (6–8 AM)` |
| start_time | TIME | |
| end_time | TIME | |
| is_enabled | BOOLEAN | |
| updated_by | UUID | Last modified by |
| updated_at | TIMESTAMPTZ | |

Unique constraint: `(apartment_id, slot_key)`

---

## 13. Custom Location Pinning

To support high-precision delivery and service execution at large residential properties, the system supports manual map pinning:

- **Manual Pinning via Taps**: Users can tap anywhere on the interactive Google Map to place or reposition their location marker.
- **Draggable Pins**: The location pin marker is draggable, enabling users to fine-tune the coordinates down to specific gates, blocks, or towers.
- **Auto-Geocoding**: Re-centering or dragging the pin triggers an automated reverse-geocoding lookup using OpenStreetMap (Nominatim API) to fetch address components (road, city, state, postal code).
- **Fallback Verification**: Manual edits immediately refresh coordinates (`latitude`, `longitude`) and address text before saving to the database.

---

## 14. Supabase Edge Functions

### `verify-view-login` (RPC function, not edge function)
Called via `POST /rest/v1/rpc/verify_view_login`

**Input:**
```json
{ "p_handle": "view_casagrandboom", "p_password": "secret123" }
```

**Output:**
```json
{
  "login_id": "uuid",
  "login_handle": "view_casagrandboom",
  "apartment_id": "uuid",
  "apartment_name": "Casa Grand Boom",
  "address": "123 Main St",
  "city": "Bangalore"
}
```

Updates `last_login_at` on the `apartment_view_logins` row. Runs as `SECURITY DEFINER` to bypass RLS.

---

### `calculate-upgrade-cost`
Called via `POST /functions/v1/calculate-upgrade-cost`

**Input:**
```json
{ "subscription_id": "uuid" }
```

**Output:**
```json
{
  "upgrade_cost": 180000,
  "new_plan_total": 600000,
  "amount_paid": 300000,
  "usage_credit": 120000,
  "washes_taken": 4,
  "total_washes": 10
}
```

Formula: `upgrade_cost = new_plan_total − amount_paid − (washes_taken / total_washes × amount_paid)`
All amounts in paise.

---

### `skip-wash`
Called via `POST /functions/v1/skip-wash`

**Input:**
```json
{
  "subscription_id": "uuid",
  "user_id": "uuid",
  "wash_date": "2026-05-01"
}
```

**Behaviour:**
- Checks skip count for the month (max 3)
- Inserts into `wash_skips` with `month_year`
- Updates `subscription_wash_days` status to `skipped` for that date
- Does NOT decrement `washes_used`

**Output:**
```json
{ "success": true, "skips_used_this_month": 2 }
```

---

### `upgrade-subscription`
Called via `POST /functions/v1/upgrade-subscription`

**Input:**
```json
{
  "subscription_id": "uuid",
  "payment_id": "pay_xxx",
  "amount_paid": 180000
}
```

**Behaviour:**
- Updates `community_subscriptions`: sets `plan_type = 'ultra_pro'`, updates `amount_paid`, `payment_id`, recalculates `total_washes` and `end_date`
- Regenerates remaining `subscription_wash_days` from today with 2-day interval

**Output:**
```json
{ "subscription": { ...updated subscription object... } }
```

---

### `send-otp` / `verify-otp` / `check-phone`
Standard auth edge functions for resident OTP login. Not relevant to Worker App.

---

## 15. Worker App — Tables It Reads/Writes

For the WynkWash Worker App (Admin + Coordinator + Worker roles), the relevant tables are:

| Table | Admin | Coordinator | Worker |
|---|---|---|---|
| `apartments` | R/W | R | — |
| `apartment_view_logins` | R/W | — | — |
| `workers` | R/W | R | R (own) |
| `apartment_workers` | R/W | R | R (own) |
| `worker_attendance` | R | R/W | — |
| `subscription_wash_days` | R | R/W | R (own) |
| `wash_completion_requests` | R | R/W (approve/reject) | R/W (submit) |
| `worker_access_log` | R/W | R | — |
| `community_subscriptions` | R | R | — |
| `community_service_requests` | R/W (assign worker) | R | R (own) |
| `apartment_time_slots` | R/W | R/W | — |
| `users` | R | R | — |
| `vehicles` | R | R | — |

R = Read, W = Write, — = No access
