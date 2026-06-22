-- ============================================================
-- Migration 012: Create subscription_plans table + seed all plans
--
-- IMPORTANT: PostgreSQL cannot use a newly added enum value in the
-- same transaction. Run this migration in TWO steps in Supabase:
--
-- STEP 1 — Run this block alone first:
--   DO $$ BEGIN
--     IF NOT EXISTS (SELECT 1 FROM pg_enum WHERE enumlabel = 'annual'
--       AND enumtypid = 'subscription_duration'::regtype)
--     THEN ALTER TYPE subscription_duration ADD VALUE 'annual'; END IF;
--   END $$;
--
-- STEP 2 — After step 1 succeeds, run the rest of this file.
-- ============================================================

-- Ensure base enums exist
DO $$ BEGIN
  CREATE TYPE community_plan_type AS ENUM ('ultra', 'ultra_pro');
EXCEPTION WHEN duplicate_object THEN NULL; END $$;

DO $$ BEGIN
  CREATE TYPE subscription_duration AS ENUM ('monthly', 'quarterly', 'biannual');
EXCEPTION WHEN duplicate_object THEN NULL; END $$;

-- NOTE: 'annual' must already be committed before the INSERT below.
-- Run the DO block from STEP 1 in a separate query first.

-- Create table
CREATE TABLE IF NOT EXISTS subscription_plans (
  id               UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  plan_type        community_plan_type NOT NULL,
  duration         subscription_duration NOT NULL,
  price            NUMERIC(10,2) NOT NULL,
  discounted_price NUMERIC(10,2),
  total_washes     INT NOT NULL,
  is_active        BOOLEAN NOT NULL DEFAULT true,
  created_at       TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at       TIMESTAMPTZ NOT NULL DEFAULT now(),
  UNIQUE (plan_type, duration)
);

ALTER TABLE subscription_plans ENABLE ROW LEVEL SECURITY;
DROP POLICY IF EXISTS "plans_read" ON subscription_plans;
CREATE POLICY "plans_read" ON subscription_plans
  FOR SELECT TO authenticated USING (is_active = true);

-- Seed all 8 plans
INSERT INTO subscription_plans (plan_type, duration, price, discounted_price, total_washes) VALUES
  ('ultra', 'monthly',   3000.00,  NULL,     10),
  ('ultra', 'quarterly', 9000.00,  8400.00,  30),
  ('ultra', 'biannual',  18000.00, 16200.00, 60),
  ('ultra', 'annual',    36000.00, 30000.00, 120),
  ('ultra_pro', 'monthly',   6000.00,  NULL,     15),
  ('ultra_pro', 'quarterly', 18000.00, 17100.00, 45),
  ('ultra_pro', 'biannual',  36000.00, 33000.00, 90),
  ('ultra_pro', 'annual',    72000.00, 63000.00, 180)
ON CONFLICT (plan_type, duration) DO UPDATE SET
  price            = EXCLUDED.price,
  discounted_price = EXCLUDED.discounted_price,
  total_washes     = EXCLUDED.total_washes,
  is_active        = true,
  updated_at       = now();

SELECT 'Migration 012 applied: subscription_plans created and seeded' AS status;
