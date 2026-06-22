-- ============================================================
-- WynkWash Community App Schema
-- Phase 1: Core tables for apartments, flats, vehicles,
--           subscriptions, workers, view logins, one-time bookings
-- ============================================================

-- 1. Apartments
CREATE TABLE IF NOT EXISTS apartments (
  id            UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  name          TEXT NOT NULL,
  address       TEXT,
  city          TEXT,
  pincode       TEXT,
  coordinator_id UUID,                        -- references users(id), set later
  is_active     BOOLEAN NOT NULL DEFAULT true,
  created_at    TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at    TIMESTAMPTZ NOT NULL DEFAULT now()
);

-- 2. Apartment Flats
CREATE TABLE IF NOT EXISTS apartment_flats (
  id            UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  apartment_id  UUID NOT NULL REFERENCES apartments(id) ON DELETE CASCADE,
  flat_number   TEXT NOT NULL,
  owner_name    TEXT,
  phone         TEXT,
  created_at    TIMESTAMPTZ NOT NULL DEFAULT now(),
  UNIQUE (apartment_id, flat_number)
);

-- 3. Flat Vehicles (cars per flat)
CREATE TABLE IF NOT EXISTS flat_vehicles (
  id            UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  flat_id       UUID NOT NULL REFERENCES apartment_flats(id) ON DELETE CASCADE,
  car_number    TEXT NOT NULL,
  brand         TEXT,
  model         TEXT,
  created_at    TIMESTAMPTZ NOT NULL DEFAULT now()
);

-- 4. Community Users (extends existing users table)
-- Add community-specific columns to users if not present
ALTER TABLE users
  ADD COLUMN IF NOT EXISTS apartment_id  UUID REFERENCES apartments(id),
  ADD COLUMN IF NOT EXISTS flat_number   TEXT,
  ADD COLUMN IF NOT EXISTS flat_id       UUID REFERENCES apartment_flats(id);

-- 5. Subscriptions
DO $$ BEGIN
  CREATE TYPE community_plan_type AS ENUM (
    'ultra',        -- once every 3 days
    'ultra_pro'     -- once every 2 days
  );
EXCEPTION
  WHEN duplicate_object THEN null;
END $$;

DO $$ BEGIN
  CREATE TYPE subscription_duration AS ENUM (
    'monthly',      -- 1 month
    'quarterly',    -- 3 months
    'biannual'      -- 6 months
  );
EXCEPTION
  WHEN duplicate_object THEN null;
END $$;

DO $$ BEGIN
  CREATE TYPE subscription_status AS ENUM (
    'pending_payment',
    'active',
    'paused',
    'expired',
    'cancelled'
  );
EXCEPTION
  WHEN duplicate_object THEN null;
END $$;

CREATE TABLE IF NOT EXISTS community_subscriptions (
  id                UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id           UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  apartment_id      UUID NOT NULL REFERENCES apartments(id),
  plan_type         community_plan_type NOT NULL,
  duration          subscription_duration NOT NULL DEFAULT 'monthly',
  start_date        DATE NOT NULL,
  end_date          DATE NOT NULL,
  status            subscription_status NOT NULL DEFAULT 'pending_payment',
  price_paid        NUMERIC(10,2) NOT NULL,
  total_washes      INT NOT NULL,
  washes_used       INT NOT NULL DEFAULT 0,
  washes_remaining  INT GENERATED ALWAYS AS (total_washes - washes_used) STORED,
  slot_preference   TEXT,                     -- e.g. 'morning_8_10'
  next_wash_date    DATE,
  payment_id        TEXT,                     -- Razorpay payment ID
  created_at        TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at        TIMESTAMPTZ NOT NULL DEFAULT now()
);

-- 6. Subscription Wash Days (allocated days per week)
CREATE TABLE IF NOT EXISTS subscription_wash_days (
  id               UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  subscription_id  UUID NOT NULL REFERENCES community_subscriptions(id) ON DELETE CASCADE,
  day_of_week      TEXT NOT NULL  -- 'monday', 'wednesday', 'friday' etc.
);

-- 7. Wash Skips (user skips a scheduled day, max 3/month)
CREATE TABLE IF NOT EXISTS wash_skips (
  id               UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  subscription_id  UUID NOT NULL REFERENCES community_subscriptions(id) ON DELETE CASCADE,
  user_id          UUID NOT NULL REFERENCES users(id),
  skip_date        DATE NOT NULL,
  created_at       TIMESTAMPTZ NOT NULL DEFAULT now(),
  UNIQUE (subscription_id, skip_date)
);

-- 8. Apartment Workers (workers assigned to an apartment)
CREATE TABLE IF NOT EXISTS apartment_workers (
  id            UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  apartment_id  UUID NOT NULL REFERENCES apartments(id) ON DELETE CASCADE,
  worker_id     UUID NOT NULL,               -- references workers table
  is_active     BOOLEAN NOT NULL DEFAULT true,
  added_by      UUID REFERENCES users(id),
  added_at      TIMESTAMPTZ NOT NULL DEFAULT now(),
  suspended_at  TIMESTAMPTZ,
  UNIQUE (apartment_id, worker_id)
);

-- 9. Apartment View Logins (secretary / watchman login)
CREATE TABLE IF NOT EXISTS apartment_view_logins (
  id            UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  login_handle  TEXT NOT NULL UNIQUE,        -- e.g. view_casagrandboom
  password_hash TEXT NOT NULL,               -- bcrypt hash stored by admin
  apartment_id  UUID NOT NULL REFERENCES apartments(id) ON DELETE CASCADE,
  created_by    UUID REFERENCES users(id),
  is_active     BOOLEAN NOT NULL DEFAULT true,
  last_login_at TIMESTAMPTZ,
  created_at    TIMESTAMPTZ NOT NULL DEFAULT now()
);

-- 10. One-Time Bookings (add-on services like interior clean, car spa)
DO $$ BEGIN
  CREATE TYPE one_time_booking_status AS ENUM (
    'pending',
    'confirmed',
    'worker_assigned',
    'in_progress',
    'completed',
    'cancelled'
  );
EXCEPTION
  WHEN duplicate_object THEN null;
END $$;

CREATE TABLE IF NOT EXISTS one_time_bookings (
  id            UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id       UUID NOT NULL REFERENCES users(id),
  apartment_id  UUID NOT NULL REFERENCES apartments(id),
  flat_id       UUID REFERENCES apartment_flats(id),
  service_id    UUID,                        -- references services table
  service_name  TEXT,
  scheduled_at  TIMESTAMPTZ NOT NULL,
  slot          TEXT,
  worker_id     UUID,
  status        one_time_booking_status NOT NULL DEFAULT 'pending',
  price         NUMERIC(10,2),
  payment_id    TEXT,
  notes         TEXT,
  created_at    TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at    TIMESTAMPTZ NOT NULL DEFAULT now()
);

-- 11. Worker Access Log (dynamic allow/deny for one-time bookings)
CREATE TABLE IF NOT EXISTS worker_access_log (
  id             UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  worker_id      UUID NOT NULL,
  apartment_id   UUID NOT NULL REFERENCES apartments(id),
  booking_id     UUID REFERENCES one_time_bookings(id),
  allowed_from   TIMESTAMPTZ NOT NULL,
  allowed_until  TIMESTAMPTZ NOT NULL,
  reason         TEXT,
  is_active      BOOLEAN NOT NULL DEFAULT true,
  created_at     TIMESTAMPTZ NOT NULL DEFAULT now()
);

-- ============================================================
-- Indexes
-- ============================================================
CREATE INDEX IF NOT EXISTS idx_community_subs_user    ON community_subscriptions(user_id);
CREATE INDEX IF NOT EXISTS idx_community_subs_apt     ON community_subscriptions(apartment_id);
CREATE INDEX IF NOT EXISTS idx_community_subs_status  ON community_subscriptions(status);
CREATE INDEX IF NOT EXISTS idx_apt_flats_apartment    ON apartment_flats(apartment_id);
CREATE INDEX IF NOT EXISTS idx_flat_vehicles_flat     ON flat_vehicles(flat_id);
CREATE INDEX IF NOT EXISTS idx_apt_workers_apartment  ON apartment_workers(apartment_id);
CREATE INDEX IF NOT EXISTS idx_worker_access_worker   ON worker_access_log(worker_id);
CREATE INDEX IF NOT EXISTS idx_worker_access_apt      ON worker_access_log(apartment_id);
CREATE INDEX IF NOT EXISTS idx_one_time_user          ON one_time_bookings(user_id);
CREATE INDEX IF NOT EXISTS idx_view_logins_handle     ON apartment_view_logins(login_handle);

-- ============================================================
-- RLS Policies
-- ============================================================
ALTER TABLE apartments              ENABLE ROW LEVEL SECURITY;
ALTER TABLE apartment_flats         ENABLE ROW LEVEL SECURITY;
ALTER TABLE flat_vehicles           ENABLE ROW LEVEL SECURITY;
ALTER TABLE community_subscriptions ENABLE ROW LEVEL SECURITY;
ALTER TABLE subscription_wash_days  ENABLE ROW LEVEL SECURITY;
ALTER TABLE wash_skips              ENABLE ROW LEVEL SECURITY;
ALTER TABLE apartment_workers       ENABLE ROW LEVEL SECURITY;
ALTER TABLE apartment_view_logins   ENABLE ROW LEVEL SECURITY;
ALTER TABLE one_time_bookings       ENABLE ROW LEVEL SECURITY;
ALTER TABLE worker_access_log       ENABLE ROW LEVEL SECURITY;

-- Apartments: anyone authenticated can read active ones (for signup dropdown)
CREATE POLICY "apartments_read" ON apartments
  FOR SELECT TO authenticated
  USING (is_active = true);

-- Flats: only users in the same apartment can read
CREATE POLICY "flats_read_same_apt" ON apartment_flats
  FOR SELECT TO authenticated
  USING (
    apartment_id IN (
      SELECT apartment_id FROM users WHERE id = auth.uid()
    )
  );

-- Flat vehicles: same apartment
CREATE POLICY "vehicles_read_same_apt" ON flat_vehicles
  FOR SELECT TO authenticated
  USING (
    flat_id IN (
      SELECT id FROM apartment_flats
      WHERE apartment_id IN (
        SELECT apartment_id FROM users WHERE id = auth.uid()
      )
    )
  );

-- Subscriptions: user can read/write their own
CREATE POLICY "subs_own" ON community_subscriptions
  FOR ALL TO authenticated
  USING (user_id = auth.uid())
  WITH CHECK (user_id = auth.uid());

-- Wash days: via subscription ownership
CREATE POLICY "wash_days_own" ON subscription_wash_days
  FOR SELECT TO authenticated
  USING (
    subscription_id IN (
      SELECT id FROM community_subscriptions WHERE user_id = auth.uid()
    )
  );

-- Wash skips: user can manage their own
CREATE POLICY "wash_skips_own" ON wash_skips
  FOR ALL TO authenticated
  USING (user_id = auth.uid())
  WITH CHECK (user_id = auth.uid());

-- Apartment workers: same apartment users can read
CREATE POLICY "apt_workers_read" ON apartment_workers
  FOR SELECT TO authenticated
  USING (
    apartment_id IN (
      SELECT apartment_id FROM users WHERE id = auth.uid()
    )
  );

-- View logins: no direct user access — handled via service role only
CREATE POLICY "view_logins_deny_all" ON apartment_view_logins
  FOR ALL TO authenticated
  USING (false);

-- One-time bookings: user owns their own
CREATE POLICY "one_time_own" ON one_time_bookings
  FOR ALL TO authenticated
  USING (user_id = auth.uid())
  WITH CHECK (user_id = auth.uid());

-- Worker access log: read by same apartment users
CREATE POLICY "worker_access_read" ON worker_access_log
  FOR SELECT TO authenticated
  USING (
    apartment_id IN (
      SELECT apartment_id FROM users WHERE id = auth.uid()
    )
  );
