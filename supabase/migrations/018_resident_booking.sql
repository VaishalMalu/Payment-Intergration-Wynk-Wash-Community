-- Migration 018: Create resident_booking table

CREATE TABLE IF NOT EXISTS resident_booking (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  apartment_id UUID REFERENCES apartments(id),
  vehicles JSONB NOT NULL, -- Format: [{"vehicle_id": "...", "service_ids": ["..."]}]
  slot_start TIMESTAMPTZ NOT NULL,
  slot_end TIMESTAMPTZ NOT NULL,
  total_amount NUMERIC NOT NULL,
  payment_id TEXT,
  status TEXT NOT NULL DEFAULT 'pending'
    CHECK (status IN ('pending', 'confirmed', 'in_progress', 'completed', 'cancelled')),
  worker_id UUID,
  worker_name TEXT,
  qr_code TEXT,
  latitude NUMERIC,
  longitude NUMERIC,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_resident_booking_user ON resident_booking(user_id);
CREATE INDEX IF NOT EXISTS idx_resident_booking_status ON resident_booking(status);

ALTER TABLE resident_booking ENABLE ROW LEVEL SECURITY;

CREATE POLICY "Users can view own bookings"
  ON resident_booking FOR SELECT
  USING (auth.uid() = user_id);

CREATE POLICY "Users can insert own bookings"
  ON resident_booking FOR INSERT
  WITH CHECK (auth.uid() = user_id);

CREATE POLICY "Users can update own bookings"
  ON resident_booking FOR UPDATE
  USING (auth.uid() = user_id);

CREATE POLICY "Service role can manage bookings"
  ON resident_booking FOR ALL
  USING (auth.role() = 'service_role');
