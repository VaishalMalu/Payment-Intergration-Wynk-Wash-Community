# Requirements Document

## Introduction

This document specifies the requirements for Phases 4 through 10 of the WynkWash Community mobile application. The WynkWash Community app is a Flutter-based mobile application backed by Supabase that enables apartment residents to subscribe to car wash services, manage their wash schedules, and book one-time services. The app also provides a view-only dashboard for apartment security personnel to verify resident and worker information.

Phases 1-3 (authentication, login, and profile completion) are already complete. This specification covers the remaining phases: resident onboarding with vehicle registration and subscription purchase (Phase 4), subscription plan selection and payment (Phase 5), resident home screen with wash management (Phase 6), time slot selection (Phase 7), one-time service booking (Phase 8), apartment view-only dashboard (Phase 9), and push notifications (Phase 10).

## Glossary

- **Resident**: A community user who lives in an apartment and subscribes to car wash services
- **View_User**: A security desk or watchman user with read-only access to apartment data
- **Subscription**: A recurring car wash service plan purchased by a Resident
- **Ultra_Plan**: A subscription plan providing one wash every 3 days
- **Ultra_Pro_Plan**: A subscription plan providing one wash every 2 days
- **Wash_Day**: A calendar date allocated for a car wash service
- **Skip**: A Resident action to cancel a scheduled Wash_Day without reducing wash count
- **Slot**: A time range during which a car wash service can be performed
- **One_Time_Booking**: A single add-on service booking outside of regular subscription washes; uses the shared `services` table from the WynkWash platform
- **Worker**: A service provider who performs car wash services; managed in the WynkWash Admin/Worker app
- **Apartment_Coordinator**: A role in the separate Worker app (not this app) who manages workers and schedules
- **Payment_Gateway**: The Razorpay or GPay integration for processing payments
- **Upgrade_Nudge**: A persistent UI prompt encouraging Ultra_Plan users to upgrade to Ultra_Pro_Plan
- **Bundle_Discount**: A price reduction applied to 3-month or 6-month subscription durations
- **Access_Window**: A time-bound period during which a Worker is allowed entry to an apartment
- **FCM**: Firebase Cloud Messaging service for push notifications
- **System**: The WynkWash Community mobile application
- **vehicles table**: Shared table from the WynkWash platform; stores vehicle records with fields: id, user_id, vehicle_type, brand_name, seat_count, car_model, license, status, color, year, flat_id (references apartment_flats.id)
- **services table**: Shared table from the WynkWash platform; stores service catalog with fields: id, name, category, description, base_price, mrp, save_amount, duration_minutes, is_active, inner_description, service_for

## Shared Platform Tables (Read-Only from Community App)

The following tables are owned by the WynkWash platform and shared across apps. The Community app reads from these but does not own their schema:

- `vehicles` — vehicle records; `flat_id` references `apartment_flats.id` to link a car to a flat in the community context
- `services` — service catalog (Interior Deep Clean, Car Spa, Ceramic Coating, etc.); `is_active` controls visibility

## Community-Owned Tables (to be created)

The following tables are specific to the Community app and must be created:

- `community_subscriptions` — resident subscription records
- `subscription_wash_days` — allocated wash dates per subscription
- `wash_skips` — skip records per subscription per month
- `community_service_requests` — resident requests for one-time services (links to `services.id`); Admin views and allocates worker via Admin app
- `apartment_workers` — workers assigned to an apartment (permanent + temporary)
- `worker_access_log` — time-bound access records for workers
- `apartment_view_logins` — View_User credentials (already exists from Phase 3)

## Requirements

### Requirement 1: Vehicle Registration

**User Story:** As a Resident, I want to register my vehicles with their plate numbers, so that the service knows which cars to wash.

#### Acceptance Criteria

1. WHEN a Resident completes profile setup, THE System SHALL display a vehicle registration screen
2. THE System SHALL allow a Resident to add multiple vehicles to their flat, including plate number (license), vehicle type, brand name, and model
3. WHEN a Resident saves a vehicle, THE System SHALL store it in the shared `vehicles` table with `flat_id` set to the resident's `apartment_flats.id`
4. THE System SHALL validate that the license plate is not empty before saving
5. THE System SHALL allow a Resident to proceed to subscription selection after adding at least one vehicle
6. THE System SHALL display existing vehicles already registered under the resident's flat

### Requirement 2: Subscription Plan Display

**User Story:** As a Resident, I want to view available subscription plans with pricing, so that I can choose the plan that fits my needs.

#### Acceptance Criteria

1. THE System SHALL display two subscription plan options: Ultra_Plan and Ultra_Pro_Plan
2. THE System SHALL display Ultra_Plan as "wash once every 3 days"
3. THE System SHALL display Ultra_Pro_Plan as "wash once every 2 days"
4. THE System SHALL display three duration options: Monthly, 3-month, and 6-month
5. THE System SHALL display the base monthly price for each plan
6. WHEN a Resident selects a 3-month duration, THE System SHALL display the Bundle_Discount price
7. WHEN a Resident selects a 6-month duration, THE System SHALL display the Bundle_Discount price
8. THE System SHALL display the total number of washes included in each plan-duration combination

### Requirement 3: Subscription Purchase

**User Story:** As a Resident, I want to purchase a subscription plan, so that I can start receiving car wash services.

#### Acceptance Criteria

1. WHEN a Resident selects a plan and duration, THE System SHALL navigate to the Payment_Gateway
2. WHEN payment is successful, THE System SHALL create a record in the community_subscriptions table
3. WHEN payment is successful, THE System SHALL set the subscription status to "active"
4. WHEN payment fails, THE System SHALL display an error message and not create a subscription
5. THE System SHALL store the payment transaction ID with the subscription record
6. WHEN a subscription is created, THE System SHALL calculate and store the start_date and end_date
7. WHEN a subscription is created, THE System SHALL allocate Wash_Days based on the plan frequency

### Requirement 4: Wash Day Allocation

**User Story:** As a Resident, I want my wash days to be automatically scheduled, so that I know when my car will be washed.

#### Acceptance Criteria

1. WHEN a subscription is created with Ultra_Plan, THE System SHALL allocate Wash_Days with 3-day intervals
2. WHEN a subscription is created with Ultra_Pro_Plan, THE System SHALL allocate Wash_Days with 2-day intervals
3. THE System SHALL store allocated Wash_Days in the subscription_wash_days table
4. THE System SHALL calculate the total number of Wash_Days based on plan frequency and subscription duration
5. THE System SHALL not allocate Wash_Days beyond the subscription end_date

### Requirement 5: Home Screen Display

**User Story:** As a Resident, I want to see my active subscription and upcoming washes on the home screen, so that I can track my service.

#### Acceptance Criteria

1. WHEN a Resident opens the home screen, THE System SHALL display the active subscription plan name
2. WHEN a Resident opens the home screen, THE System SHALL display the next scheduled Wash_Day date
3. WHEN a Resident opens the home screen, THE System SHALL display the number of washes remaining in the subscription
4. WHEN a Resident opens the home screen, THE System SHALL display today's wash status as scheduled, completed, or skipped
5. THE System SHALL display a calendar view of upcoming Wash_Days
6. THE System SHALL display a button to access one-time service booking
7. WHERE a Resident has Ultra_Plan, THE System SHALL display an Upgrade_Nudge banner

### Requirement 6: Wash Skip Functionality

**User Story:** As a Resident, I want to skip a scheduled wash day, so that I can avoid service when I don't need it.

#### Acceptance Criteria

1. THE System SHALL display a skip toggle for the next allocated Wash_Day
2. WHEN a Resident toggles skip for a Wash_Day, THE System SHALL create a record in the wash_skips table
3. WHEN a Resident skips a Wash_Day, THE System SHALL not reduce the total wash count
4. THE System SHALL limit a Resident to a maximum of 3 skips per calendar month
5. WHEN a Resident has used 3 skips in a month, THE System SHALL disable the skip toggle
6. THE System SHALL display the number of skips remaining for the current month
7. THE System SHALL not allow a Resident to skip all Wash_Days in a month

### Requirement 7: Time Slot Selection

**User Story:** As a Resident, I want to select a preferred time slot for my washes, so that the service fits my schedule.

#### Acceptance Criteria

1. THE System SHALL display seven time Slot options: Early Morning (6 AM – 8 AM), Morning (8 AM – 10 AM), Evening (4 PM – 6 PM), Late Evening (6 PM – 8 PM), ANY (no preference), Before 7 AM, and After 7 PM
2. WHERE a Resident has Ultra_Pro_Plan, THE System SHALL allow selection of any Slot
3. WHERE a Resident has Ultra_Plan, THE System SHALL display all Slots but disable selection
4. WHEN a Resident with Ultra_Plan attempts to select a Slot, THE System SHALL display an Upgrade_Nudge
5. WHEN a Resident selects a Slot, THE System SHALL store the preference in the community_subscriptions table
6. THE System SHALL allow Apartment_Coordinator to enable, disable, add, or modify Slots via admin interface

### Requirement 8: Mid-Plan Upgrade

**User Story:** As a Resident, I want to upgrade from Ultra_Plan to Ultra_Pro_Plan mid-subscription, so that I can get more frequent washes.

#### Acceptance Criteria

1. WHERE a Resident has Ultra_Plan, THE System SHALL display an Upgrade_Nudge on every screen
2. WHEN a Resident initiates an upgrade, THE System SHALL calculate the upgrade cost using the formula: new_amount − paid_amount − (washes_taken / total_washes × previous_subscription_cost)
3. WHEN a Resident completes upgrade payment, THE System SHALL update the subscription plan to Ultra_Pro_Plan
4. WHEN a Resident upgrades, THE System SHALL recalculate and reallocate remaining Wash_Days with 2-day intervals
5. WHEN a Resident upgrades, THE System SHALL preserve the original subscription end_date

### Requirement 9: One-Time Service Booking

**User Story:** As a Resident, I want to request one-time add-on services like interior cleaning, so that I can get additional car care.

#### Acceptance Criteria

1. THE System SHALL fetch and display active services from the shared `services` table where `is_active = true`
2. THE System SHALL display each service's name, description, base_price, mrp, save_amount, and inner_description items
3. WHEN a Resident selects a service, THE System SHALL display available dates and Slots
4. WHEN a Resident confirms a booking, THE System SHALL navigate to the Payment_Gateway
5. WHEN payment is successful, THE System SHALL create a record in the `community_service_requests` table with status "pending"
6. THE System SHALL NOT auto-assign a Worker; the Admin app handles worker allocation after viewing the request
7. WHEN a request is created, THE System SHALL notify the Resident that their request is received and pending Admin allocation
8. WHERE a Resident has Ultra_Plan, THE System SHALL display an Upgrade_Nudge on the booking screen

### Requirement 10: Worker Access Management

**User Story:** As a Resident, I want workers to have time-limited access to my apartment for one-time service bookings, so that security is maintained.

#### Acceptance Criteria

1. WHEN the Admin app assigns a Worker to a `community_service_request`, THE System SHALL reflect the worker assignment in the `community_service_requests` record
2. WHEN a Worker is assigned, THE System SHALL calculate an Access_Window as scheduled_time plus 2 hours
3. WHEN a Worker is assigned, THE System SHALL create a record in the `worker_access_log` table with the Access_Window
4. WHEN a request status changes to "completed", THE System SHALL remove the Worker's active access from `worker_access_log`
5. WHEN a request status changes to "cancelled", THE System SHALL remove the Worker's active access from `worker_access_log`
6. THE System SHALL update worker access in real-time via Supabase Realtime

### Requirement 11: Apartment View Dashboard Login

**User Story:** As a View_User, I want to log in with my apartment-specific credentials, so that I can access the view-only dashboard.

#### Acceptance Criteria

1. THE System SHALL accept login credentials in the format "view_<apartmentname>" and password
2. WHEN a View_User enters valid credentials, THE System SHALL authenticate against the apartment_view_logins table
3. WHEN authentication succeeds, THE System SHALL navigate to the view-only dashboard
4. WHEN authentication fails, THE System SHALL display an error message
5. THE System SHALL not allow View_User to self-register

### Requirement 12: Flat Search Functionality

**User Story:** As a View_User, I want to search for flats by number, owner name, or car number, so that I can quickly find resident information.

#### Acceptance Criteria

1. THE System SHALL provide a search field on the view-only dashboard
2. WHEN a View_User enters a flat number, THE System SHALL display matching flats from apartment_flats table
3. WHEN a View_User enters an owner name, THE System SHALL display matching flats from the users table
4. WHEN a View_User enters a car number, THE System SHALL display matching flats from the flat_vehicles table
5. THE System SHALL display search results in real-time as the View_User types

### Requirement 13: Flat Detail Display

**User Story:** As a View_User, I want to view detailed information about a flat, so that I can verify resident and vehicle information.

#### Acceptance Criteria

1. WHEN a View_User selects a flat from search results, THE System SHALL display the owner name
2. WHEN a View_User selects a flat, THE System SHALL display the owner phone number
3. WHEN a View_User selects a flat, THE System SHALL display all registered vehicle plate numbers
4. WHEN a View_User selects a flat, THE System SHALL display the flat number
5. THE System SHALL display the total number of flats in the apartment

### Requirement 14: Worker List Display

**User Story:** As a View_User, I want to see a list of allowed workers, so that I can verify who should have access to the apartment.

#### Acceptance Criteria

1. THE System SHALL display a list of permanent workers from the apartment_workers table
2. THE System SHALL display a list of temporary workers from the worker_access_log table
3. WHEN a Worker has an active Access_Window, THE System SHALL display the Worker as "allowed"
4. WHEN a Worker's Access_Window has expired, THE System SHALL not display the Worker in the allowed list
5. THE System SHALL display worker name and worker ID for each Worker
6. THE System SHALL update the worker list in real-time

### Requirement 15: Worker Status Notifications

**User Story:** As a View_User, I want to receive immediate notifications when workers are added or suspended, so that I can control apartment access.

#### Acceptance Criteria

1. WHEN a Worker is added to apartment_workers, THE System SHALL send a push notification to the View_User
2. WHEN a Worker is suspended, THE System SHALL send a push notification to the View_User
3. THE System SHALL display worker name and status in the notification
4. THE System SHALL deliver notifications in real-time using FCM
5. THE System SHALL allow View_User to dismiss notifications

### Requirement 16: Wash Completion Notification

**User Story:** As a Resident, I want to receive a notification when my car wash is completed, so that I know the service was performed.

#### Acceptance Criteria

1. WHEN a wash is marked complete by Apartment_Coordinator, THE System SHALL send a push notification to the Resident
2. THE System SHALL include the wash date in the notification
3. THE System SHALL deliver the notification using FCM
4. WHEN a Resident taps the notification, THE System SHALL navigate to the home screen

### Requirement 17: Skip Confirmation Notification

**User Story:** As a Resident, I want to receive confirmation when I skip a wash, so that I have a record of my action.

#### Acceptance Criteria

1. WHEN a Resident skips a Wash_Day, THE System SHALL send a confirmation notification
2. THE System SHALL include the skipped date in the notification
3. THE System SHALL include the number of skips remaining in the notification

### Requirement 18: Subscription Expiry Notification

**User Story:** As a Resident, I want to be reminded before my subscription expires, so that I can renew without service interruption.

#### Acceptance Criteria

1. WHEN a subscription has 7 days remaining, THE System SHALL send a reminder notification to the Resident
2. THE System SHALL include the expiry date in the notification
3. THE System SHALL include a renewal call-to-action in the notification
4. WHEN a Resident taps the notification, THE System SHALL navigate to the subscription renewal screen

### Requirement 19: Upgrade Nudge Notification

**User Story:** As a Resident with Ultra_Plan, I want to receive occasional upgrade suggestions, so that I am aware of Ultra_Pro_Plan benefits.

#### Acceptance Criteria

1. WHERE a Resident has Ultra_Plan, THE System SHALL send periodic upgrade notifications
2. THE System SHALL limit upgrade notifications to once per week
3. THE System SHALL include Ultra_Pro_Plan benefits in the notification
4. WHEN a Resident taps the notification, THE System SHALL navigate to the upgrade screen

### Requirement 20: Bundle Discount Calculation

**User Story:** As a Resident, I want to see the exact savings from bundle discounts, so that I can make an informed purchase decision.

#### Acceptance Criteria

1. WHEN a Resident selects a 3-month Ultra_Pro_Plan, THE System SHALL display 16000 instead of 18000
2. WHEN a Resident selects a 6-month Ultra_Pro_Plan, THE System SHALL display 30000 instead of 36000
3. WHEN a Resident selects a 6-month Ultra_Plan, THE System SHALL display 15000 instead of 18000
4. THE System SHALL display the original price with strikethrough and the discounted price
5. THE System SHALL display the amount saved in the Bundle_Discount

### Requirement 21: Payment Integration

**User Story:** As a Resident, I want to pay using GPay or other methods, so that I can complete my subscription purchase conveniently.

#### Acceptance Criteria

1. THE System SHALL integrate with Razorpay Payment_Gateway
2. THE System SHALL support GPay as a payment method
3. THE System SHALL support cash payment option
4. WHEN payment is initiated, THE System SHALL pass the subscription amount to the Payment_Gateway
5. WHEN payment succeeds, THE System SHALL receive a payment confirmation with transaction ID
6. WHEN payment fails, THE System SHALL receive an error response from the Payment_Gateway
7. THE System SHALL store the payment transaction ID in the community_subscriptions table

### Requirement 22: Notification Preferences

**User Story:** As a Resident, I want to manage my notification preferences, so that I only receive notifications I care about.

#### Acceptance Criteria

1. THE System SHALL provide a notification preferences screen
2. THE System SHALL allow a Resident to enable or disable wash completion notifications
3. THE System SHALL allow a Resident to enable or disable skip confirmation notifications
4. THE System SHALL allow a Resident to enable or disable subscription expiry notifications
5. THE System SHALL allow a Resident to enable or disable upgrade nudge notifications
6. WHEN a Resident disables a notification type, THE System SHALL not send notifications of that type
7. THE System SHALL store notification preferences in the users table

### Requirement 23: Real-Time Data Synchronization

**User Story:** As a View_User, I want to see real-time updates to worker and flat information, so that I have current data for security decisions.

#### Acceptance Criteria

1. THE System SHALL use Supabase Realtime to subscribe to changes in apartment_workers table
2. THE System SHALL use Supabase Realtime to subscribe to changes in worker_access_log table
3. WHEN a Worker is added or removed, THE System SHALL update the View_User dashboard within 2 seconds
4. WHEN a flat's information changes, THE System SHALL update the View_User dashboard within 2 seconds
5. THE System SHALL maintain the Realtime connection while the View_User is logged in

### Requirement 24: Subscription Status Management

**User Story:** As a Resident, I want my subscription status to be automatically managed, so that I don't receive service after expiry.

#### Acceptance Criteria

1. WHEN the current date exceeds subscription end_date, THE System SHALL set subscription status to "expired"
2. WHEN subscription status is "expired", THE System SHALL not display upcoming Wash_Days
3. WHEN subscription status is "expired", THE System SHALL display a renewal prompt on the home screen
4. THE System SHALL check subscription status each time the Resident opens the app
5. THE System SHALL not allow skip or slot selection when subscription status is "expired"

### Requirement 25: Service Catalog Display

**User Story:** As a Resident, I want to browse available one-time services with full details, so that I can make an informed booking decision.

#### Acceptance Criteria

1. THE System SHALL read service definitions from the shared `services` table (owned by WynkWash platform)
2. THE System SHALL display only services where `is_active = true`
3. THE System SHALL display each service's name, category, description, base_price, mrp, and save_amount
4. THE System SHALL display the inner_description list as a bullet breakdown of what's included
5. WHEN a service is marked `is_active = false` by Admin, THE System SHALL not display it to Residents

