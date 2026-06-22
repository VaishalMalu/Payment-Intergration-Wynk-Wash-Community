-- ============================================================
-- Migration 20260522000002
-- Convert plan_type + duration to TEXT, seed pro plan
-- Safe version: checks column existence before altering
-- ============================================================

-- 1. Convert subscription_plans.plan_type → TEXT (if it's still an enum)
DO $$ BEGIN
  IF EXISTS (
    SELECT 1 FROM information_schema.columns
    WHERE table_name = 'subscription_plans' AND column_name = 'plan_type'
  ) THEN
    ALTER TABLE subscription_plans
      ALTER COLUMN plan_type TYPE TEXT USING plan_type::TEXT;
  END IF;
END $$;

-- 2. Convert subscription_plans.duration → TEXT
DO $$ BEGIN
  IF EXISTS (
    SELECT 1 FROM information_schema.columns
    WHERE table_name = 'subscription_plans' AND column_name = 'duration'
  ) THEN
    ALTER TABLE subscription_plans
      ALTER COLUMN duration TYPE TEXT USING duration::TEXT;
  END IF;
END $$;

-- 3. Convert community_subscriptions.plan_type → TEXT (if column exists)
DO $$ BEGIN
  IF EXISTS (
    SELECT 1 FROM information_schema.columns
    WHERE table_name = 'community_subscriptions' AND column_name = 'plan_type'
  ) THEN
    ALTER TABLE community_subscriptions
      ALTER COLUMN plan_type TYPE TEXT USING plan_type::TEXT;
  END IF;
END $$;

-- 4. Convert community_subscriptions.duration → TEXT (if column exists)
DO $$ BEGIN
  IF EXISTS (
    SELECT 1 FROM information_schema.columns
    WHERE table_name = 'community_subscriptions' AND column_name = 'duration'
  ) THEN
    ALTER TABLE community_subscriptions
      ALTER COLUMN duration TYPE TEXT USING duration::TEXT;
  END IF;
END $$;

-- 5. Drop unique constraint so we can re-seed
ALTER TABLE subscription_plans
  DROP CONSTRAINT IF EXISTS subscription_plans_plan_type_duration_key;

-- 6. Clear old data and seed the pro plan
DELETE FROM subscription_plans;

INSERT INTO subscription_plans (plan_type, duration, price, discounted_price, total_washes, is_active) VALUES
  ('pro', 'monthly',     6000.00, 3000.00,  13, true),
  ('pro', 'half_yearly', 36000.00, 30000.00, 78, true);

-- 7. Re-add unique constraint
ALTER TABLE subscription_plans
  ADD CONSTRAINT subscription_plans_plan_type_duration_key UNIQUE (plan_type, duration);

-- 8. Fix RLS — allow both authenticated and anon to read active plans
DROP POLICY IF EXISTS "plans_read" ON subscription_plans;
CREATE POLICY "plans_read" ON subscription_plans
  FOR SELECT TO authenticated USING (is_active = true);

DROP POLICY IF EXISTS "plans_read_anon" ON subscription_plans;
CREATE POLICY "plans_read_anon" ON subscription_plans
  FOR SELECT TO anon USING (is_active = true);

SELECT 'Migration 20260522000002 applied successfully' AS status;
