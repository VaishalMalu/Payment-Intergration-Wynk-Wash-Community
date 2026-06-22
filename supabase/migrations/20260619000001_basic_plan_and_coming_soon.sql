-- ============================================================
-- Migration 20260619000001
-- Add WynkWash Basic plan (₹6,000/month, trial ₹3,000)
-- Mark Pro plan rows as is_active = false (coming soon)
-- Basic plan rules:
--   - Alternate day wash (every 2 days)
--   - No timing or day preference
--   - First wash: next day after booking
--   - 1 month trial only at 50% off
-- ============================================================

-- 1. Drop unique constraint to allow re-seeding
ALTER TABLE subscription_plans
  DROP CONSTRAINT IF EXISTS subscription_plans_plan_type_duration_key;

-- 2. Mark existing pro plans as coming soon (inactive)
UPDATE subscription_plans
  SET is_active = false
  WHERE plan_type = 'pro';

-- 3. Insert basic plan (monthly only — trial offer)
--    price = ₹6,000, discounted_price = ₹3,000 (50% trial for first month)
--    total_washes = 15 (alternates: day 1,3,5,...30 = 15 washes in 30 days)
INSERT INTO subscription_plans (plan_type, duration, price, discounted_price, total_washes, is_active)
VALUES ('basic', 'monthly', 6000.00, 3000.00, 15, true)
ON CONFLICT DO NOTHING;

-- 4. Re-add unique constraint
ALTER TABLE subscription_plans
  ADD CONSTRAINT subscription_plans_plan_type_duration_key UNIQUE (plan_type, duration);

-- 5. Ensure community_subscriptions.plan_type accepts 'basic'
--    (already TEXT from migration 20260522000002, no action needed)

SELECT 'Migration 20260619000001 applied: Basic plan added, Pro marked coming soon' AS status;
