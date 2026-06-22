-- ============================================================
-- RUN THIS IN SUPABASE SQL EDITOR
-- Query name: 20260621000001_razorpay_payments
-- Project: wynkwashworker (yvxlyfmjlvlkbznxitpt)
-- Safe to re-run — uses IF NOT EXISTS / duplicate handling
-- ============================================================

-- If you already ran the old script and it failed at line 39,
-- you can run this entire file again from the top.

-- ── Payment status enum ──────────────────────────────────────────────────────
DO $$ BEGIN
  CREATE TYPE payment_tx_status AS ENUM (
    'pending', 'authorized', 'captured', 'failed',
    'cancelled', 'expired', 'refunded'
  );
EXCEPTION WHEN duplicate_object THEN NULL;
END $$;

-- ── Extend community_subscriptions ───────────────────────────────────────────
ALTER TABLE community_subscriptions
  ADD COLUMN IF NOT EXISTS payment_provider     TEXT DEFAULT 'razorpay',
  ADD COLUMN IF NOT EXISTS provider_order_id    TEXT,
  ADD COLUMN IF NOT EXISTS provider_payment_id  TEXT,
  ADD COLUMN IF NOT EXISTS provider_signature   TEXT,
  ADD COLUMN IF NOT EXISTS payment_order_id     TEXT,
  ADD COLUMN IF NOT EXISTS paid_at              TIMESTAMPTZ,
  ADD COLUMN IF NOT EXISTS verified_at          TIMESTAMPTZ,
  ADD COLUMN IF NOT EXISTS metadata             JSONB DEFAULT '{}'::jsonb;

-- payment_status: add without inline CHECK first (safer on re-run)
DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM information_schema.columns
    WHERE table_schema = 'public'
      AND table_name = 'community_subscriptions'
      AND column_name = 'payment_status'
  ) THEN
    ALTER TABLE community_subscriptions
      ADD COLUMN payment_status TEXT DEFAULT 'pending';
  END IF;
END $$;

DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_constraint
    WHERE conname = 'community_subscriptions_payment_status_check'
  ) THEN
    ALTER TABLE community_subscriptions
      ADD CONSTRAINT community_subscriptions_payment_status_check
      CHECK (payment_status IN (
        'pending', 'authorized', 'captured', 'failed',
        'cancelled', 'expired', 'refunded'
      ));
  END IF;
END $$;

-- Backfill provider columns from legacy names (only if source columns exist)
DO $$
BEGIN
  IF EXISTS (
    SELECT 1 FROM information_schema.columns
    WHERE table_schema = 'public'
      AND table_name = 'community_subscriptions'
      AND column_name = 'payment_order_id'
  ) THEN
    UPDATE community_subscriptions
    SET provider_order_id = payment_order_id
    WHERE provider_order_id IS NULL AND payment_order_id IS NOT NULL;
  END IF;

  IF EXISTS (
    SELECT 1 FROM information_schema.columns
    WHERE table_schema = 'public'
      AND table_name = 'community_subscriptions'
      AND column_name = 'payment_id'
  ) THEN
    UPDATE community_subscriptions
    SET provider_payment_id = payment_id
    WHERE provider_payment_id IS NULL AND payment_id IS NOT NULL;
  END IF;

  UPDATE community_subscriptions
  SET payment_status = 'captured',
      verified_at = COALESCE(verified_at, paid_at, now())
  WHERE status = 'active'
    AND payment_status = 'pending'
    AND (
      (provider_payment_id IS NOT NULL AND provider_payment_id NOT LIKE 'mock_%')
      OR (payment_id IS NOT NULL AND payment_id NOT LIKE 'mock_%')
    );
END $$;

-- ── payment_transactions ─────────────────────────────────────────────────────
CREATE TABLE IF NOT EXISTS payment_transactions (
  id                   UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  subscription_id      UUID REFERENCES community_subscriptions(id) ON DELETE SET NULL,
  user_id              UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  provider             TEXT NOT NULL DEFAULT 'razorpay',
  provider_order_id    TEXT NOT NULL,
  provider_payment_id  TEXT,
  provider_signature   TEXT,
  amount               INTEGER NOT NULL CHECK (amount > 0),
  currency             TEXT NOT NULL DEFAULT 'INR' CHECK (char_length(currency) = 3),
  payment_method       TEXT,
  status               payment_tx_status NOT NULL DEFAULT 'pending',
  purpose              TEXT NOT NULL DEFAULT 'subscription'
    CHECK (purpose IN ('subscription', 'upgrade', 'addon', 'booking', 'refund')),
  email                TEXT,
  contact              TEXT,
  idempotency_key      TEXT,
  raw_response         JSONB DEFAULT '{}'::jsonb,
  metadata             JSONB DEFAULT '{}'::jsonb,
  created_at           TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at           TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE UNIQUE INDEX IF NOT EXISTS uq_payment_tx_provider_payment_id
  ON payment_transactions(provider_payment_id)
  WHERE provider_payment_id IS NOT NULL;

CREATE UNIQUE INDEX IF NOT EXISTS uq_payment_tx_provider_order_id_user
  ON payment_transactions(provider_order_id, user_id);

CREATE UNIQUE INDEX IF NOT EXISTS uq_payment_tx_idempotency
  ON payment_transactions(idempotency_key)
  WHERE idempotency_key IS NOT NULL;

CREATE INDEX IF NOT EXISTS idx_payment_tx_user_created
  ON payment_transactions(user_id, created_at DESC);

CREATE INDEX IF NOT EXISTS idx_payment_tx_subscription
  ON payment_transactions(subscription_id)
  WHERE subscription_id IS NOT NULL;

CREATE INDEX IF NOT EXISTS idx_payment_tx_status
  ON payment_transactions(status);

-- ── payment_logs ─────────────────────────────────────────────────────────────
CREATE TABLE IF NOT EXISTS payment_logs (
  id          UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id     UUID REFERENCES users(id) ON DELETE SET NULL,
  event       TEXT NOT NULL,
  status      TEXT NOT NULL,
  device      TEXT,
  ip_address  INET,
  payload     JSONB DEFAULT '{}'::jsonb,
  created_at  TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE INDEX IF NOT EXISTS idx_payment_logs_user_created
  ON payment_logs(user_id, created_at DESC);

CREATE INDEX IF NOT EXISTS idx_payment_logs_event
  ON payment_logs(event, created_at DESC);

-- ── webhook idempotency ──────────────────────────────────────────────────────
CREATE TABLE IF NOT EXISTS payment_webhook_events (
  id              UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  provider        TEXT NOT NULL DEFAULT 'razorpay',
  event_id        TEXT NOT NULL,
  event_type      TEXT NOT NULL,
  payload         JSONB NOT NULL,
  processed_at    TIMESTAMPTZ NOT NULL DEFAULT now(),
  UNIQUE (provider, event_id)
);

-- ── updated_at trigger ───────────────────────────────────────────────────────
CREATE OR REPLACE FUNCTION set_updated_at()
RETURNS TRIGGER LANGUAGE plpgsql AS $$
BEGIN
  NEW.updated_at = now();
  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_payment_transactions_updated_at ON payment_transactions;
CREATE TRIGGER trg_payment_transactions_updated_at
  BEFORE UPDATE ON payment_transactions
  FOR EACH ROW EXECUTE FUNCTION set_updated_at();

-- ── Wash day helper ──────────────────────────────────────────────────────────
CREATE OR REPLACE FUNCTION generate_subscription_wash_days(
  p_subscription_id UUID,
  p_start_date        DATE,
  p_end_date          DATE,
  p_interval_days     INTEGER DEFAULT 2
)
RETURNS INTEGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_cur   DATE := p_start_date;
  v_count INTEGER := 0;
BEGIN
  WHILE v_cur < p_end_date LOOP
    INSERT INTO subscription_wash_days (subscription_id, wash_date, status)
    VALUES (p_subscription_id, v_cur, 'scheduled')
    ON CONFLICT DO NOTHING;
    v_cur := v_cur + p_interval_days;
  END LOOP;
  RETURN v_count;
END;
$$;

REVOKE EXECUTE ON FUNCTION generate_subscription_wash_days(UUID, DATE, DATE, INTEGER) FROM PUBLIC;
REVOKE EXECUTE ON FUNCTION generate_subscription_wash_days(UUID, DATE, DATE, INTEGER) FROM authenticated;

-- ── RLS ──────────────────────────────────────────────────────────────────────
ALTER TABLE payment_transactions ENABLE ROW LEVEL SECURITY;
ALTER TABLE payment_logs ENABLE ROW LEVEL SECURITY;
ALTER TABLE payment_webhook_events ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS payment_tx_select_own ON payment_transactions;
CREATE POLICY payment_tx_select_own ON payment_transactions
  FOR SELECT TO authenticated
  USING (user_id = auth.uid());

DROP POLICY IF EXISTS payment_logs_select_own ON payment_logs;
CREATE POLICY payment_logs_select_own ON payment_logs
  FOR SELECT TO authenticated
  USING (user_id = auth.uid());

DROP POLICY IF EXISTS payment_tx_no_client_write ON payment_transactions;
CREATE POLICY payment_tx_no_client_write ON payment_transactions
  FOR ALL TO authenticated
  USING (false) WITH CHECK (false);

DROP POLICY IF EXISTS payment_logs_no_client_write ON payment_logs;
CREATE POLICY payment_logs_no_client_write ON payment_logs
  FOR ALL TO authenticated
  USING (false) WITH CHECK (false);

DROP POLICY IF EXISTS webhook_events_deny_all ON payment_webhook_events;
CREATE POLICY webhook_events_deny_all ON payment_webhook_events
  FOR ALL TO authenticated, anon
  USING (false) WITH CHECK (false);

DROP POLICY IF EXISTS anon_insert_community_subscriptions ON community_subscriptions;
DROP POLICY IF EXISTS anon_update_community_subscriptions ON community_subscriptions;

DROP POLICY IF EXISTS subs_own ON community_subscriptions;
CREATE POLICY subs_own ON community_subscriptions
  FOR SELECT TO authenticated
  USING (user_id = auth.uid());

DROP POLICY IF EXISTS subs_no_client_insert ON community_subscriptions;
CREATE POLICY subs_no_client_insert ON community_subscriptions
  FOR INSERT TO authenticated
  WITH CHECK (false);

DROP POLICY IF EXISTS subs_no_client_update_status ON community_subscriptions;
CREATE POLICY subs_no_client_update_status ON community_subscriptions
  FOR UPDATE TO authenticated
  USING (user_id = auth.uid())
  WITH CHECK (
    user_id = auth.uid()
    AND status = (SELECT cs.status FROM community_subscriptions cs WHERE cs.id = community_subscriptions.id)
    AND payment_status = (SELECT cs.payment_status FROM community_subscriptions cs WHERE cs.id = community_subscriptions.id)
    AND provider_payment_id IS NOT DISTINCT FROM (
      SELECT cs.provider_payment_id FROM community_subscriptions cs WHERE cs.id = community_subscriptions.id
    )
  );

SELECT 'Migration 20260621000001_razorpay_payments applied successfully' AS status;
