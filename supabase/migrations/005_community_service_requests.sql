-- Migration 005: Create community_service_requests table
-- This is a NEW table (not in the original schema).
-- one_time_bookings exists but has a different structure.
-- We create a separate table for community app service requests.

CREATE TABLE IF NOT EXISTS community_service_requests (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  apartment_id UUID NOT NULL REFERENCES apartments(id),
  service_id UUID NOT NULL,   -- references services table (platform-owned)
  vehicle_id UUID NOT NULL,   -- references vehicles table (platform-owned)
  scheduled_date DATE NOT NULL,
  slot_preference TEXT,
  status TEXT NOT NULL DEFAULT 'pending'
    CHECK (status IN ('pending', 'confirmed', 'in_progress', 'completed', 'cancelled')),
  amount_paid INTEGER NOT NULL, -- in paise
  payment_id TEXT,
  worker_id UUID,               -- nullable; set by Admin app only
  notes TEXT,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_csr_user ON community_service_requests(user_id);
CREATE INDEX IF NOT EXISTS idx_csr_status ON community_service_requests(status);
CREATE INDEX IF NOT EXISTS idx_csr_apartment ON community_service_requests(apartment_id);

ALTER TABLE community_service_requests ENABLE ROW LEVEL SECURITY;

CREATE POLICY "Users can view own service requests"
  ON community_service_requests FOR SELECT
  USING (auth.uid() = user_id);

CREATE POLICY "Users can insert own service requests"
  ON community_service_requests FOR INSERT
  WITH CHECK (auth.uid() = user_id);

CREATE POLICY "Service role can manage service requests"
  ON community_service_requests FOR ALL
  USING (auth.role() = 'service_role');
