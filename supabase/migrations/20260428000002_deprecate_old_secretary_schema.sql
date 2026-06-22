-- ============================================================
-- WynkWash — Deprecate Old Apartment Secretary Schema
-- Migration: 20260428000002
--
-- WHY THIS MIGRATION EXISTS:
--   The original worker app used a separate table called
--   apartment_secretaries to store apartment identity. This was
--   built before the WynkWash Community app was planned.
--
--   The new community schema (20260427000000) introduces a proper
--   apartments table that serves ALL apps (Community, Admin, Worker).
--   apartment_secretaries is now redundant and being phased out.
--
--   This migration:
--     1. Adds a deprecation notice comment to apartment_secretaries
--        (we don't DROP it yet — live data may still reference it
--         from the worker app until that app is updated).
--     2. Adds a migration_status column so we can track which rows
--        have been migrated to the new apartments table.
--     3. Creates a view apartment_secretaries_compat that maps the
--        old table to the new apartments table — so old worker app
--        queries keep working during the transition period.
--     4. Fixes apartment_workers.worker_id — in the old schema it
--        was a plain UUID with no FK. We add a proper FK to users(id)
--        since workers are identified by user_id throughout the app.
--
-- TRANSITION PLAN:
--   Phase 1 (now): Run this migration. Old app still works via compat view.
--   Phase 2: Migrate apartment_secretaries rows → apartments table.
--            Run 20260428000003_migrate_secretary_data.sql (TODO).
--   Phase 3: Update worker app to query apartments instead of
--            apartment_secretaries. Remove compat view.
--   Phase 4: DROP TABLE apartment_secretaries.
--
-- Run order: after 20260428000001_community_subscription_fixes.sql
-- ============================================================


-- ============================================================
-- 1. Mark apartment_secretaries as deprecated
--    Add migration_status so we can track row-by-row migration.
-- ============================================================
ALTER TABLE public.apartment_secretaries
  ADD COLUMN IF NOT EXISTS migration_status TEXT DEFAULT 'pending'
    CHECK (migration_status IN ('pending', 'migrated', 'skip')),
  ADD COLUMN IF NOT EXISTS migrated_apartment_id UUID REFERENCES apartments(id);

COMMENT ON TABLE public.apartment_secretaries IS
  'DEPRECATED 2026-04-28. Being replaced by apartments table from community schema. '
  'Do not add new columns here. Use apartments table for all new features. '
  'See migration 20260428000002 for transition plan.';


-- ============================================================
-- 2. Compatibility view
--    Maps apartment_secretaries columns to apartments columns
--    so old worker app queries keep working during transition.
--
--    Old columns → new columns:
--      apartment_name → name
--      city           → city
--      total_flats    → total_flats (added in 20260427000002)
--      user_id        → coordinator_id (approximate — secretary ≠ coordinator)
-- ============================================================
CREATE OR REPLACE VIEW apartment_secretaries_compat AS
SELECT
  s.id,
  COALESCE(a.name, s.apartment_name)        AS apartment_name,
  COALESCE(a.city, s.city)                  AS city,
  COALESCE(a.total_flats, s.total_flats)    AS total_flats,
  s.user_id,
  s.migration_status,
  s.migrated_apartment_id,
  a.id                                       AS new_apartment_id
FROM public.apartment_secretaries s
LEFT JOIN apartments a ON a.id = s.migrated_apartment_id;

COMMENT ON VIEW apartment_secretaries_compat IS
  'Transition view — maps old apartment_secretaries to new apartments table. '
  'Remove once all worker app queries are updated to use apartments directly.';


-- ============================================================
-- 3. Fix apartment_workers.worker_id FK
--    In 20260427000000 it was: worker_id UUID NOT NULL (no FK).
--    Workers are identified by users.id throughout the app.
--    Add the FK now so referential integrity is enforced.
--
--    WHY: Without the FK, it's possible to assign a non-existent
--    worker to an apartment. The coordinator lookup
--    (is_coordinator = true) would silently return nothing.
-- ============================================================
DO $$
BEGIN
  -- Only add FK if it doesn't already exist
  IF NOT EXISTS (
    SELECT 1 FROM information_schema.table_constraints
    WHERE constraint_name = 'fk_apt_workers_user'
      AND table_name = 'apartment_workers'
  ) THEN
    ALTER TABLE public.apartment_workers
      ADD CONSTRAINT fk_apt_workers_user
      FOREIGN KEY (worker_id) REFERENCES public.users(id);
  END IF;
END $$;


-- ============================================================
-- 4. Ensure apartment_workers has the is_coordinator column
--    (added in 20260428000000 but guard here in case migrations
--     are run out of order)
-- ============================================================
ALTER TABLE public.apartment_workers
  ADD COLUMN IF NOT EXISTS is_coordinator BOOLEAN NOT NULL DEFAULT false,
  ADD COLUMN IF NOT EXISTS role_note      TEXT;


SELECT 'Migration 20260428000002 applied successfully' AS status;
