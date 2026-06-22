-- Migration 015: Secretary dashboard enhancements
-- Allow anon to read apartment_zones and apartment_zone_workers

DROP POLICY IF EXISTS "anon_read_apartment_zones" ON apartment_zones;
CREATE POLICY "anon_read_apartment_zones"
  ON apartment_zones FOR SELECT TO anon, authenticated USING (true);

DROP POLICY IF EXISTS "anon_read_zone_workers" ON apartment_zone_workers;
CREATE POLICY "anon_read_zone_workers"
  ON apartment_zone_workers FOR SELECT TO anon, authenticated USING (true);

-- Ensure is_suspended column exists on users (may already exist)
ALTER TABLE users ADD COLUMN IF NOT EXISTS is_suspended BOOLEAN NOT NULL DEFAULT false;
