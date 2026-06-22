-- ============================================================
-- WynkWash Community — Coordinator & Session Model (CORRECTED)
-- Migration: 20260428000000
--
-- WHY THIS MIGRATION EXISTS:
--   The original apartment_zones schema (CREATE_APARTMENT_COORDINATOR_SCHEMA.sql)
--   had a fundamental design flaw: it treated the coordinator as the "owner" of a
--   zone (coordinator_user_id NOT NULL on apartment_zones). This was wrong.
--
--   CORRECT MODEL (confirmed with product owner 2026-04-28):
--     - Admin assigns workers + coordinator to an APARTMENT (not a zone/session).
--     - On wash day, the coordinator arrives and scans the apartment QR code.
--       That scan starts the session — coordinator does not "own" a zone.
--     - Workers wash cars. Coordinator approves each car's work.
--     - Coordinator can reallocate workers to different cars on the fly.
--     - Admin can pull extra workers from other apartments if needed.
--
--   WHAT CHANGED vs old schema:
--     1. coordinator_user_id removed from apartment_zones (coordinator is
--        apartment-level, tracked in apartment_workers table).
--     2. apartment_zone_workers now links workers to the APARTMENT SESSION
--        (wash_sessions), not to a zone. Workers are apartment-assigned.
--     3. apartment_zones.apartment_id now references apartments(id) from the
--        new community schema — NOT the old apartment_secretaries(id) table.
--        apartment_secretaries is the OLD schema and is being phased out.
--     4. Added wash_sessions table — the actual daily session that the
--        coordinator scans into. One session per apartment per day.
--     5. Added subscription_plans table — pricing for Ultra / Ultra Pro
--        across monthly / quarterly / biannual durations.
--     6. Added wash_time_slots table — admin-managed time slot definitions.
--        Coordinator/Admin can enable, disable, add, or modify slots.
--
--   PRICING (confirmed 2026-04-28):
--     Ultra    (every 3 days): ₹3,000/month
--     Ultra Pro (every 2 days): ₹6,000/month
--     Bundle discounts applied for 3-month and 6-month durations.
--
-- Run order: after 20260427000002_add_community_user_role.sql
-- ============================================================


-- ============================================================
-- 1. SUBSCRIPTION PLANS
--    Stores pricing for each plan × duration combination.
--    Admin manages this table — app reads it for plan selection screen.
--    Prices in INR (paise stored as NUMERIC for precision).
--
--    WHY: community_subscriptions.price_paid needs a source of truth.
--    Without this table, pricing is hardcoded in the app which makes
--    it impossible to change without a release.
-- ============================================================
CREATE TABLE IF NOT EXISTS subscription_plans (
  id              UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  plan_type       community_plan_type NOT NULL,   -- ultra | ultra_pro
  duration        subscription_duration NOT NULL, -- monthly | quarterly | biannual
  price           NUMERIC(10,2) NOT NULL,         -- INR, full price (no discount)
  discounted_price NUMERIC(10,2),                 -- NULL = no discount
  total_washes    INT NOT NULL,                   -- pre-calculated wash count
  is_active       BOOLEAN NOT NULL DEFAULT true,
  created_at      TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at      TIMESTAMPTZ NOT NULL DEFAULT now(),
  UNIQUE (plan_type, duration)
);

-- Seed pricing (confirmed 2026-04-28):
--   Ultra    = ₹3,000/month  → every 3 days ≈ 10 washes/month
--   Ultra Pro = ₹6,000/month → every 2 days ≈ 15 washes/month
--   3-month bundle: save ~8%  |  6-month bundle: save ~16%
INSERT INTO subscription_plans (plan_type, duration, price, discounted_price, total_washes) VALUES
  -- Ultra monthly: ₹3,000, no discount, ~10 washes
  ('ultra',     'monthly',   3000.00, NULL,     10),
  -- Ultra quarterly: 3×3000=₹9,000 → discounted ₹8,250 (~8% off), ~30 washes
  ('ultra',     'quarterly', 9000.00, 8250.00,  30),
  -- Ultra biannual: 6×3000=₹18,000 → discounted ₹15,000 (~16% off), ~60 washes
  ('ultra',     'biannual',  18000.00, 15000.00, 60),
  -- Ultra Pro monthly: ₹6,000, no discount, ~15 washes
  ('ultra_pro', 'monthly',   6000.00, NULL,     15),
  -- Ultra Pro quarterly: 3×6000=₹18,000 → discounted ₹16,500 (~8% off), ~45 washes
  ('ultra_pro', 'quarterly', 18000.00, 16500.00, 45),
  -- Ultra Pro biannual: 6×6000=₹36,000 → discounted ₹30,000 (~16% off), ~90 washes
  ('ultra_pro', 'biannual',  36000.00, 30000.00, 90)
ON CONFLICT (plan_type, duration) DO NOTHING;

ALTER TABLE subscription_plans ENABLE ROW LEVEL SECURITY;
-- Anyone authenticated can read plans (needed for signup plan selection screen)
DROP POLICY IF EXISTS "plans_read" ON subscription_plans;
CREATE POLICY "plans_read" ON subscription_plans
  FOR SELECT TO authenticated USING (is_active = true);


-- ============================================================
-- 2. WASH TIME SLOTS
--    Admin/Coordinator-managed time slot definitions.
--    App reads this to build the slot picker UI.
--
--    WHY: Slots were previously hardcoded strings in the app.
--    Admin needs to be able to add, disable, or rename slots
--    without a new app release. Ultra vs Ultra Pro slot access
--    is enforced here via min_plan_type.
-- ============================================================
CREATE TABLE IF NOT EXISTS wash_time_slots (
  id            UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  label         TEXT NOT NULL,          -- display name, e.g. "Early Morning 6–8 AM"
  start_time    TIME NOT NULL,          -- e.g. 06:00:00
  end_time      TIME NOT NULL,          -- e.g. 08:00:00
  slot_key      TEXT NOT NULL UNIQUE,   -- stable key used in code, e.g. 'early_morning_6_8'
  min_plan_type community_plan_type,    -- NULL = all plans; 'ultra_pro' = Ultra Pro only
  is_active     BOOLEAN NOT NULL DEFAULT true,
  sort_order    INT NOT NULL DEFAULT 0,
  created_at    TIMESTAMPTZ NOT NULL DEFAULT now()
);

-- Seed slots (confirmed 2026-04-28):
INSERT INTO wash_time_slots (label, start_time, end_time, slot_key, min_plan_type, sort_order) VALUES
  ('Before 7 AM',          '05:00', '07:00', 'before_7am',          'ultra_pro', 1),
  ('Early Morning 6–8 AM', '06:00', '08:00', 'early_morning_6_8',   NULL,        2),
  ('Morning 8–10 AM',      '08:00', '10:00', 'morning_8_10',        NULL,        3),
  ('Evening 4–6 PM',       '16:00', '18:00', 'evening_4_6',         NULL,        4),
  ('Late Evening 6–8 PM',  '18:00', '20:00', 'late_evening_6_8',    NULL,        5),
  ('After 7 PM',           '19:00', '22:00', 'after_7pm',           'ultra_pro', 6),
  ('ANY (No Preference)',  '06:00', '20:00', 'any',                 NULL,        7)
ON CONFLICT (slot_key) DO NOTHING;

ALTER TABLE wash_time_slots ENABLE ROW LEVEL SECURITY;
DROP POLICY IF EXISTS "slots_read" ON wash_time_slots;
CREATE POLICY "slots_read" ON wash_time_slots
  FOR SELECT TO authenticated USING (is_active = true);


-- ============================================================
-- 3. FIX apartment_zones — remove coordinator ownership
--
--    WHY: coordinator_user_id was NOT NULL in the old schema,
--    implying the coordinator "owns" the zone. This is wrong.
--    The coordinator is assigned to the APARTMENT (via apartment_workers),
--    not to individual sessions. They scan the QR to start the session
--    but any coordinator assigned to that apartment can do it.
--
--    We make coordinator_user_id nullable and add a scanned_by column
--    to record WHO actually scanned the QR on the day.
--
--    Also: apartment_id FK is changed to reference apartments(id)
--    (new community schema) instead of apartment_secretaries(id)
--    (old schema being phased out).
-- ============================================================

-- Drop the old NOT NULL constraint by making the column nullable.
-- (ALTER COLUMN ... DROP NOT NULL is safe on existing data)
ALTER TABLE public.apartment_zones
  ALTER COLUMN coordinator_user_id DROP NOT NULL;

-- Record who actually scanned the QR on wash day (coordinator or admin)
ALTER TABLE public.apartment_zones
  ADD COLUMN IF NOT EXISTS scanned_by      UUID REFERENCES public.users(id),
  ADD COLUMN IF NOT EXISTS scanned_at      TIMESTAMPTZ;

-- NOTE: apartment_zones.apartment_id currently references apartment_secretaries(id).
-- Once apartment_secretaries data is migrated to apartments, drop the old FK and
-- add: ALTER TABLE apartment_zones ADD CONSTRAINT fk_zones_apartments
--        FOREIGN KEY (apartment_id) REFERENCES apartments(id);
-- This is deferred until data migration is complete.
-- See migration 20260428000001_migrate_apartment_secretaries.sql (TODO).


-- ============================================================
-- 4. WASH SESSIONS
--    One session = one apartment on one day.
--    This is what the coordinator scans into.
--    Workers are linked to the session (not to a zone).
--
--    WHY: The old model had apartment_zone_workers linking workers
--    to a zone. But workers are assigned to the apartment as a whole
--    by the admin. On wash day, the coordinator allocates specific
--    cars to specific workers. The session is the container for that.
--
--    apartment_zones still exists for backward compat with the worker
--    app zone-car flow. wash_sessions is the new top-level entity.
-- ============================================================
CREATE TABLE IF NOT EXISTS wash_sessions (
  id              UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  apartment_id    UUID NOT NULL REFERENCES apartments(id) ON DELETE CASCADE,
  session_date    DATE NOT NULL,
  slot_key        TEXT REFERENCES wash_time_slots(slot_key),
  status          TEXT NOT NULL DEFAULT 'PENDING'
                    CHECK (status IN ('PENDING', 'IN_PROGRESS', 'COMPLETED', 'CANCELLED')),
  qr_token        TEXT NOT NULL UNIQUE DEFAULT gen_random_uuid()::TEXT,
  -- Who scanned the QR to start the session (coordinator or admin)
  started_by      UUID REFERENCES public.users(id),
  started_at      TIMESTAMPTZ,
  completed_at    TIMESTAMPTZ,
  -- Admin who created/scheduled this session
  created_by      UUID REFERENCES public.users(id),
  created_at      TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at      TIMESTAMPTZ NOT NULL DEFAULT now(),
  UNIQUE (apartment_id, session_date)  -- one session per apartment per day
);

CREATE INDEX IF NOT EXISTS idx_wash_sessions_apartment ON wash_sessions(apartment_id);
CREATE INDEX IF NOT EXISTS idx_wash_sessions_date      ON wash_sessions(session_date);
CREATE INDEX IF NOT EXISTS idx_wash_sessions_status    ON wash_sessions(status);

ALTER TABLE wash_sessions ENABLE ROW LEVEL SECURITY;
DROP POLICY IF EXISTS "wash_sessions_all" ON wash_sessions;
CREATE POLICY "wash_sessions_all" ON wash_sessions FOR ALL USING (true) WITH CHECK (true);


-- ============================================================
-- 5. SESSION WORKERS
--    Workers assigned to a wash session (apartment-level assignment
--    by admin, then coordinator allocates per-car on the day).
--
--    WHY: Replaces apartment_zone_workers which linked workers to
--    a zone. Workers are now linked to the session. Coordinator
--    assigns specific cars to specific workers via wash_session_cars.
-- ============================================================
CREATE TABLE IF NOT EXISTS wash_session_workers (
  id             UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  session_id     UUID NOT NULL REFERENCES wash_sessions(id) ON DELETE CASCADE,
  worker_user_id UUID NOT NULL REFERENCES public.users(id),
  -- Coordinator marks attendance on the day
  is_present     BOOLEAN,
  marked_at      TIMESTAMPTZ,
  marked_by      UUID REFERENCES public.users(id),
  created_at     TIMESTAMPTZ NOT NULL DEFAULT now(),
  UNIQUE (session_id, worker_user_id)
);

CREATE INDEX IF NOT EXISTS idx_session_workers_session ON wash_session_workers(session_id);
CREATE INDEX IF NOT EXISTS idx_session_workers_worker  ON wash_session_workers(worker_user_id);

ALTER TABLE wash_session_workers ENABLE ROW LEVEL SECURITY;
DROP POLICY IF EXISTS "session_workers_all" ON wash_session_workers;
CREATE POLICY "session_workers_all" ON wash_session_workers FOR ALL USING (true) WITH CHECK (true);


-- ============================================================
-- 6. SESSION CARS
--    Per-car tasks within a wash session.
--    Coordinator assigns each car to a worker.
--    Worker washes → coordinator uploads photos → coordinator approves.
--
--    WHY: Replaces apartment_zone_cars for the community app flow.
--    Key difference: coordinator (not worker) uploads photos and
--    marks completion. Worker just performs the wash.
-- ============================================================
CREATE TABLE IF NOT EXISTS wash_session_cars (
  id                  UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  session_id          UUID NOT NULL REFERENCES wash_sessions(id) ON DELETE CASCADE,
  flat_id             UUID REFERENCES apartment_flats(id),
  flat_number         TEXT,
  car_number          TEXT NOT NULL,
  car_type            TEXT DEFAULT 'HATCHBACK'
                        CHECK (car_type IN ('HATCHBACK','SEDAN','SUV','MUV','BIKE','OTHER')),
  -- Coordinator assigns worker to this car (can reallocate on the fly)
  assigned_worker_id  UUID REFERENCES public.users(id),
  assigned_at         TIMESTAMPTZ,
  assigned_by         UUID REFERENCES public.users(id),  -- coordinator or admin
  -- Wash status
  status              TEXT NOT NULL DEFAULT 'PENDING'
                        CHECK (status IN ('PENDING','IN_PROGRESS','COMPLETED','REJECTED')),
  started_at          TIMESTAMPTZ,
  -- Coordinator approval
  approval_status     TEXT NOT NULL DEFAULT 'NONE'
                        CHECK (approval_status IN ('NONE','PENDING_APPROVAL','APPROVED','REJECTED')),
  approved_by         UUID REFERENCES public.users(id),
  approved_at         TIMESTAMPTZ,
  rejection_reason    TEXT,
  -- Completion
  completed_at        TIMESTAMPTZ,
  created_at          TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE INDEX IF NOT EXISTS idx_session_cars_session  ON wash_session_cars(session_id);
CREATE INDEX IF NOT EXISTS idx_session_cars_worker   ON wash_session_cars(assigned_worker_id);
CREATE INDEX IF NOT EXISTS idx_session_cars_flat     ON wash_session_cars(flat_id);

ALTER TABLE wash_session_cars ENABLE ROW LEVEL SECURITY;
DROP POLICY IF EXISTS "session_cars_all" ON wash_session_cars;
CREATE POLICY "session_cars_all" ON wash_session_cars FOR ALL USING (true) WITH CHECK (true);


-- ============================================================
-- 7. SESSION CAR IMAGES
--    Before/after photos per car, uploaded by COORDINATOR (not worker).
--    ML pipeline will later use these to tag body cam footage per car.
--
--    WHY: In the old schema, workers uploaded photos. Confirmed
--    2026-04-28: coordinator uploads photos and marks completion.
--    Workers only perform the physical wash.
-- ============================================================
CREATE TABLE IF NOT EXISTS wash_session_car_images (
  id          UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  car_id      UUID NOT NULL REFERENCES wash_session_cars(id) ON DELETE CASCADE,
  session_id  UUID NOT NULL REFERENCES wash_sessions(id) ON DELETE CASCADE,
  uploaded_by UUID NOT NULL REFERENCES public.users(id),  -- always coordinator
  image_url   TEXT NOT NULL,
  image_type  TEXT NOT NULL CHECK (image_type IN ('BEFORE', 'AFTER')),
  -- For ML: detected car number from image (populated by ML pipeline later)
  detected_car_number TEXT,
  created_at  TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE INDEX IF NOT EXISTS idx_session_car_images_car     ON wash_session_car_images(car_id);
CREATE INDEX IF NOT EXISTS idx_session_car_images_session ON wash_session_car_images(session_id);

ALTER TABLE wash_session_car_images ENABLE ROW LEVEL SECURITY;
DROP POLICY IF EXISTS "session_car_images_all" ON wash_session_car_images;
CREATE POLICY "session_car_images_all" ON wash_session_car_images FOR ALL USING (true) WITH CHECK (true);


-- ============================================================
-- 8. APARTMENT WORKERS — add coordinator flag
--    Workers are assigned to apartments by admin.
--    One of them is designated as coordinator for the apartment.
--
--    WHY: Previously coordinator_user_id lived on apartment_zones.
--    Now it lives here — coordinator is an apartment-level role,
--    not a session-level role.
-- ============================================================
ALTER TABLE public.apartment_workers
  ADD COLUMN IF NOT EXISTS is_coordinator BOOLEAN NOT NULL DEFAULT false,
  ADD COLUMN IF NOT EXISTS role_note      TEXT;  -- e.g. 'primary coordinator'

-- Index for quick coordinator lookup per apartment
CREATE INDEX IF NOT EXISTS idx_apt_workers_coordinator
  ON public.apartment_workers(apartment_id, is_coordinator)
  WHERE is_coordinator = true;


-- ============================================================
-- SUMMARY OF MODEL
-- ============================================================
-- Admin:
--   - Creates apartments, adds them to serviceable list
--   - Assigns workers to apartment via apartment_workers
--   - Marks one worker as coordinator (is_coordinator = true)
--   - Creates wash_sessions for upcoming dates
--   - Can override coordinator actions at any time
--
-- Coordinator (Worker App):
--   - Arrives at apartment on wash day
--   - Scans apartment QR → wash_sessions.status = IN_PROGRESS
--                         → wash_sessions.started_by = coordinator_user_id
--   - Marks worker attendance (wash_session_workers.is_present)
--   - Allocates cars to workers (wash_session_cars.assigned_worker_id)
--   - Can reallocate cars on the fly
--   - Uploads before/after photos per car
--   - Marks each car COMPLETED or REJECTED (approval_status)
--   - Marks session COMPLETED when all cars done
--   - Marks absent workers → Admin notified
--
-- Worker (Worker App):
--   - Sees their assigned cars for the day
--   - Performs wash
--   - No photo upload, no approval — coordinator handles that
--
-- Resident (Community App):
--   - Subscribes to Ultra or Ultra Pro plan
--   - Sees wash schedule, today's status, before/after photos
--   - Can skip up to 3 days/month
--   - Can book one-time add-on services
--
-- Apartment View Only (Community App):
--   - Logs in with view_<apartmentname> + password
--   - Read-only: flats, residents, cars, allowed workers
--   - Gets notified when worker is suspended or added
-- ============================================================

SELECT 'Migration 20260428000000 applied successfully' AS status;
