-- ============================================================
-- Migration 013: Allow anon key to read community tables
-- The community app uses a custom JWT (not Supabase Auth),
-- so auth.uid() is always null. We allow anon reads on the
-- tables the app needs to function.
-- ============================================================

-- community_subscriptions
DROP POLICY IF EXISTS "anon_read_community_subscriptions" ON community_subscriptions;
CREATE POLICY "anon_read_community_subscriptions"
  ON community_subscriptions FOR SELECT TO anon USING (true);

DROP POLICY IF EXISTS "anon_insert_community_subscriptions" ON community_subscriptions;
CREATE POLICY "anon_insert_community_subscriptions"
  ON community_subscriptions FOR INSERT TO anon WITH CHECK (true);

DROP POLICY IF EXISTS "anon_update_community_subscriptions" ON community_subscriptions;
CREATE POLICY "anon_update_community_subscriptions"
  ON community_subscriptions FOR UPDATE TO anon USING (true);

-- vehicles
DROP POLICY IF EXISTS "anon_read_vehicles" ON vehicles;
CREATE POLICY "anon_read_vehicles"
  ON vehicles FOR SELECT TO anon USING (true);

DROP POLICY IF EXISTS "anon_insert_vehicles" ON vehicles;
CREATE POLICY "anon_insert_vehicles"
  ON vehicles FOR INSERT TO anon WITH CHECK (true);

-- subscription_wash_days
DROP POLICY IF EXISTS "anon_read_wash_days" ON subscription_wash_days;
CREATE POLICY "anon_read_wash_days"
  ON subscription_wash_days FOR SELECT TO anon USING (true);

DROP POLICY IF EXISTS "anon_insert_wash_days" ON subscription_wash_days;
CREATE POLICY "anon_insert_wash_days"
  ON subscription_wash_days FOR INSERT TO anon WITH CHECK (true);

DROP POLICY IF EXISTS "anon_update_wash_days" ON subscription_wash_days;
CREATE POLICY "anon_update_wash_days"
  ON subscription_wash_days FOR UPDATE TO anon USING (true);

-- users
DROP POLICY IF EXISTS "anon_read_users" ON users;
CREATE POLICY "anon_read_users"
  ON users FOR SELECT TO anon USING (true);

DROP POLICY IF EXISTS "anon_upsert_users" ON users;
CREATE POLICY "anon_upsert_users"
  ON users FOR INSERT TO anon WITH CHECK (true);

DROP POLICY IF EXISTS "anon_update_users" ON users;
CREATE POLICY "anon_update_users"
  ON users FOR UPDATE TO anon USING (true);

-- apartments (read only for 

DROP POLICY IF EXISTS "anon_update_vehicles" ON vehicles;
CREATE POLICY "anon_update_vehicles"
  ON vehicles FOR UPDATE TO anon USING (true);

DROP POLICY IF EXISTS "anon_update_vehicles_status" ON vehicles;
CREATE POLICY "anon_update_vehicles_status"
  ON vehicles FOR UPDATE TO anon USING (true) WITH CHECK (true);
