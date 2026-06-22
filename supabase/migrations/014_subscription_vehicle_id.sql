-- Migration 014: Add vehicle_id to community_subscriptions
-- Links each subscription to a specific vehicle (car-level subscriptions)

ALTER TABLE community_subscriptions
  ADD COLUMN IF NOT EXISTS vehicle_id UUID REFERENCES vehicles(id) ON DELETE SET NULL;

CREATE INDEX IF NOT EXISTS idx_community_subs_vehicle
  ON community_subscriptions(vehicle_id);

-- Allow anon to update (for vehicle_id patch)
DROP POLICY IF EXISTS "anon_update_community_subscriptions" ON community_subscriptions;
CREATE POLICY "anon_update_community_subscriptions"
  ON community_subscriptions FOR UPDATE TO anon, authenticated USING (true);
