-- ============================================================
-- WynkWash Community — Subscription & Skip Fixes
-- Migration: 20260428000001
--
-- WHY THIS MIGRATION EXISTS:
--   community_subscriptions was created in 20260427000000 but is
--   missing several columns needed for the full product flow:
--
--   1. plan_id FK → subscription_plans — so the app can always
--      look up the plan definition (price, wash count) from the
--      subscription row without hardcoding.
--
--   2. Upgrade tracking columns — when a resident upgrades mid-plan,
--      we need to record the previous plan's credit so the billing
--      calculation is auditable:
--        credit = paid_amount × (1 - washes_used / total_washes)
--        amount_due = new_plan_price - credit
--
--   3. payment_status — subscription is only ACTIVE after payment
--      is confirmed. Razorpay webhook sets this.
--
--   4. wash_skips enforcement function — max 3 skips per calendar
--      month per subscription. Enforced at DB level so no app bug
--      can bypass it.
--
--   5. slot_key FK → wash_time_slots — replaces the free-text
--      slot_preference column with a proper FK.
--
-- Run order: after 20260428000000_community_coordinator_model.sql
-- ============================================================


-- ============================================================
-- 1. Add missing columns to community_subscriptions
-- ============================================================
ALTER TABLE community_subscriptions
  -- Link to the plan definition (price, wash count source of truth)
  ADD COLUMN IF NOT EXISTS plan_id         UUID REFERENCES subscription_plans(id),

  -- Slot FK (replaces free-text slot_preference — kept for backward compat)
  ADD COLUMN IF NOT EXISTS slot_key        TEXT REFERENCES wash_time_slots(slot_key),

  -- Upgrade tracking
  -- If this subscription was created by upgrading from another, record the old one
  ADD COLUMN IF NOT EXISTS upgraded_from   UUID REFERENCES community_subscriptions(id),
  -- Credit carried over from the old subscription at upgrade time
  ADD COLUMN IF NOT EXISTS upgrade_credit  NUMERIC(10,2) DEFAULT 0,
  -- Actual amount charged after applying upgrade credit
  ADD COLUMN IF NOT EXISTS amount_charged  NUMERIC(10,2),

  -- Payment confirmation
  -- status 'pending_payment' already exists in subscription_status enum.
  -- This column records the Razorpay order ID (created before payment).
  ADD COLUMN IF NOT EXISTS payment_order_id TEXT,  -- Razorpay order ID
  ADD COLUMN IF NOT EXISTS paid_at          TIMESTAMPTZ;


-- ============================================================
-- 2. Function: check_skip_limit
--    Called before inserting into wash_skips.
--    Raises exception if resident has already used 3 skips
--    in the current calendar month.
--
--    WHY: The 3-skip-per-month rule must be enforced at DB level.
--    App-side checks can be bypassed or have race conditions.
--    A DB function + trigger is the only reliable enforcement.
-- ============================================================
CREATE OR REPLACE FUNCTION check_skip_limit()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
DECLARE
  v_count INT;
BEGIN
  SELECT COUNT(*) INTO v_count
  FROM wash_skips
  WHERE subscription_id = NEW.subscription_id
    AND DATE_TRUNC('month', skip_date) = DATE_TRUNC('month', NEW.skip_date);

  IF v_count >= 3 THEN
    RAISE EXCEPTION
      'Skip limit reached: maximum 3 skips allowed per calendar month per subscription.';
  END IF;

  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_check_skip_limit ON wash_skips;
CREATE TRIGGER trg_check_skip_limit
  BEFORE INSERT ON wash_skips
  FOR EACH ROW EXECUTE FUNCTION check_skip_limit();


-- ============================================================
-- 3. Function: calculate_upgrade_credit
--    Returns the credit amount when a resident upgrades mid-plan.
--
--    Formula (confirmed 2026-04-28):
--      credit = price_paid × (1 - washes_used / total_washes)
--
--    Usage from app:
--      SELECT calculate_upgrade_credit('<subscription_id>');
--    Returns NUMERIC — the credit to subtract from new plan price.
--
--    WHY: Upgrade calculation must be consistent between app and
--    backend. Centralising it here means the admin app, community
--    app, and any future API all use the same formula.
-- ============================================================
CREATE OR REPLACE FUNCTION calculate_upgrade_credit(p_subscription_id UUID)
RETURNS NUMERIC
LANGUAGE plpgsql
AS $$
DECLARE
  v_sub community_subscriptions%ROWTYPE;
  v_credit NUMERIC;
BEGIN
  SELECT * INTO v_sub FROM community_subscriptions WHERE id = p_subscription_id;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Subscription not found: %', p_subscription_id;
  END IF;

  IF v_sub.total_washes = 0 THEN
    RETURN 0;
  END IF;

  -- Credit = paid × fraction of washes remaining
  v_credit := v_sub.price_paid * (1.0 - v_sub.washes_used::NUMERIC / v_sub.total_washes);

  -- Round to 2 decimal places
  RETURN ROUND(v_credit, 2);
END;
$$;

GRANT EXECUTE ON FUNCTION calculate_upgrade_credit(UUID) TO authenticated;


-- ============================================================
-- 4. Function: activate_subscription
--    Called by Razorpay webhook (via edge function) after payment.
--    Sets status = 'active', records payment_id and paid_at.
--
--    WHY: Subscription must only become active after payment is
--    confirmed. This function is called by the payment webhook
--    edge function, not directly by the app, so it runs as
--    service role and bypasses RLS.
-- ============================================================
CREATE OR REPLACE FUNCTION activate_subscription(
  p_subscription_id UUID,
  p_payment_id      TEXT
)
RETURNS VOID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
  UPDATE community_subscriptions
  SET
    status     = 'active',
    payment_id = p_payment_id,
    paid_at    = now(),
    updated_at = now()
  WHERE id = p_subscription_id
    AND status = 'pending_payment';

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Subscription % not found or already active', p_subscription_id;
  END IF;
END;
$$;

-- Only service role (webhook) should call this — not authenticated users
REVOKE EXECUTE ON FUNCTION activate_subscription(UUID, TEXT) FROM PUBLIC;
REVOKE EXECUTE ON FUNCTION activate_subscription(UUID, TEXT) FROM authenticated;


SELECT 'Migration 20260428000001 applied successfully' AS status;
