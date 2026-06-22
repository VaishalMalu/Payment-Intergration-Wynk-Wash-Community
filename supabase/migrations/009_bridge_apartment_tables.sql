-- ============================================================
-- Migration 009: Bridge apartment_secretaries → apartments
-- 
-- PURPOSE:
--   The worker app uses apartment_secretaries as its apartment table.
--   The community app uses apartments. This migration:
--     1. Ensures every apartment_secretaries row has a matching
--        apartments row (creates one if missing).
--     2. Sets migrated_apartment_id on apartment_secretaries rows.
--     3. Updates apartment_flats.apartment_id to point at apartments.id
--        (not apartment_secretaries.id) so both apps share the same flats.
--     4. Updates apartment_zones.apartment_id to point at apartments.id.
--     5. Updates apartment_view_logins.apartment_id to point at apartments.id
--        where it currently points at apartment_secretaries.id.
--
-- SAFE TO RUN MULTIPLE TIMES (idempotent).
-- ============================================================

-- ── Step 0: Add migration columns to apartment_secretaries if missing.
--            Migration 20260428000002 normally adds these, but if that
--            migration hasn't been run yet we add them here so this
--            script is fully self-contained.
ALTER TABLE public.apartment_secretaries
  ADD COLUMN IF NOT EXISTS migration_status       TEXT DEFAULT 'pending'
    CHECK (migration_status IN ('pending', 'migrated', 'skip')),
  ADD COLUMN IF NOT EXISTS migrated_apartment_id  UUID;

-- Add FK to apartments only if apartments table exists and FK is missing
DO $$
BEGIN
  IF EXISTS (SELECT 1 FROM information_schema.tables WHERE table_name = 'apartments' AND table_schema = 'public')
  AND NOT EXISTS (
    SELECT 1 FROM information_schema.table_constraints
    WHERE constraint_name = 'apartment_secretaries_migrated_apartment_id_fkey'
      AND table_name = 'apartment_secretaries'
  ) THEN
    ALTER TABLE public.apartment_secretaries
      ADD CONSTRAINT apartment_secretaries_migrated_apartment_id_fkey
      FOREIGN KEY (migrated_apartment_id) REFERENCES public.apartments(id);
  END IF;
END $$;


-- ── Step 1: Ensure all optional columns exist on apartments before inserting.
--            We add every column that might be missing depending on which
--            migrations have already been run. All are safe to run repeatedly.
ALTER TABLE public.apartments
  ADD COLUMN IF NOT EXISTS updated_at     TIMESTAMPTZ NOT NULL DEFAULT now(),
  ADD COLUMN IF NOT EXISTS state          TEXT,
  ADD COLUMN IF NOT EXISTS pincode        TEXT,
  ADD COLUMN IF NOT EXISTS total_flats    INTEGER NOT NULL DEFAULT 0,
  ADD COLUMN IF NOT EXISTS is_serviceable BOOLEAN NOT NULL DEFAULT false,
  ADD COLUMN IF NOT EXISTS latitude       DOUBLE PRECISION,
  ADD COLUMN IF NOT EXISTS longitude      DOUBLE PRECISION,
  ADD COLUMN IF NOT EXISTS full_address   TEXT,
  ADD COLUMN IF NOT EXISTS location_set   BOOLEAN NOT NULL DEFAULT false;


-- ── Step 2: For each apartment_secretaries row that has no matching
--            apartments row yet, create one and link it back.
DO $$
DECLARE
  sec RECORD;
  new_apt_id UUID;
BEGIN
  FOR sec IN
    SELECT * FROM public.apartment_secretaries
    WHERE migrated_apartment_id IS NULL
  LOOP
    -- Check if an apartments row already exists with the same name
    SELECT id INTO new_apt_id
    FROM public.apartments
    WHERE LOWER(name) = LOWER(sec.apartment_name)
    LIMIT 1;

    IF new_apt_id IS NULL THEN
      -- Create a new apartments row from the secretary data.
      -- All optional columns are guaranteed to exist from Step 1 above.
      INSERT INTO public.apartments (
        name,
        address,
        city,
        state,
        pincode,
        total_flats,
        is_serviceable,
        coordinator_id,
        is_active,
        created_at,
        updated_at
      ) VALUES (
        sec.apartment_name,
        sec.apartment_address,
        sec.city,
        sec.state,
        sec.pincode,
        COALESCE(sec.total_flats, 0),
        COALESCE(sec.is_active, true),  -- serviceable = was active in old schema
        sec.user_id,
        COALESCE(sec.is_active, true),
        sec.created_at,
        sec.updated_at
      )
      RETURNING id INTO new_apt_id;
    END IF;

    -- Link the secretary row to the new apartments row
    UPDATE public.apartment_secretaries
    SET migrated_apartment_id = new_apt_id,
        migration_status = 'migrated'
    WHERE id = sec.id;

  END LOOP;
END $$;


-- ── Step 3: Update apartment_flats.apartment_id to point at apartments.id
--            Currently it points at apartment_secretaries.id.
--            We remap via the migrated_apartment_id link.
UPDATE public.apartment_flats af
SET apartment_id = s.migrated_apartment_id
FROM public.apartment_secretaries s
WHERE af.apartment_id = s.id
  AND s.migrated_apartment_id IS NOT NULL
  AND af.apartment_id != s.migrated_apartment_id;


-- ── Step 4: Update apartment_zones.apartment_id to point at apartments.id
--            apartment_zones currently FKs to apartment_secretaries.id.
--            We remap via migrated_apartment_id.
--            NOTE: The FK constraint on apartment_zones still references
--            apartment_secretaries — we update the data only; the FK
--            constraint migration is handled separately once all data is moved.
UPDATE public.apartment_zones az
SET apartment_id = s.migrated_apartment_id
FROM public.apartment_secretaries s
WHERE az.apartment_id = s.id
  AND s.migrated_apartment_id IS NOT NULL
  AND az.apartment_id != s.migrated_apartment_id;


-- ── Step 5: Re-point apartment_view_logins.apartment_id at apartments.id
--
--            Order matters:
--              1. Drop old FK (references apartment_secretaries)
--              2. Ensure every apartment_secretaries row referenced by
--                 apartment_view_logins has a migrated_apartment_id
--                 (some may have been missed if they were already linked)
--              3. UPDATE the rows to use apartments UUIDs
--              4. Add new FK referencing apartments(id)

-- 5a. Drop the old FK constraint (references apartment_secretaries)
DO $$
DECLARE
  v_constraint TEXT;
BEGIN
  SELECT tc.constraint_name INTO v_constraint
  FROM information_schema.table_constraints tc
  JOIN information_schema.key_column_usage kcu
    ON tc.constraint_name = kcu.constraint_name
  JOIN information_schema.referential_constraints rc
    ON tc.constraint_name = rc.constraint_name
  JOIN information_schema.table_constraints tc2
    ON rc.unique_constraint_name = tc2.constraint_name
  WHERE tc.table_name = 'apartment_view_logins'
    AND tc.constraint_type = 'FOREIGN KEY'
    AND kcu.column_name = 'apartment_id'
    AND tc2.table_name = 'apartment_secretaries'
  LIMIT 1;

  IF v_constraint IS NOT NULL THEN
    EXECUTE format('ALTER TABLE public.apartment_view_logins DROP CONSTRAINT %I', v_constraint);
  END IF;
END $$;

-- 5b. For any apartment_secretaries rows that are referenced by
--     apartment_view_logins but still have no migrated_apartment_id,
--     create the apartments row now.
DO $$
DECLARE
  sec RECORD;
  new_apt_id UUID;
BEGIN
  FOR sec IN
    SELECT DISTINCT s.*
    FROM public.apartment_secretaries s
    JOIN public.apartment_view_logins avl ON avl.apartment_id = s.id
    WHERE s.migrated_apartment_id IS NULL
  LOOP
    SELECT id INTO new_apt_id
    FROM public.apartments
    WHERE LOWER(name) = LOWER(sec.apartment_name)
    LIMIT 1;

    IF new_apt_id IS NULL THEN
      INSERT INTO public.apartments (
        name, address, city, state, pincode,
        total_flats, is_serviceable, coordinator_id,
        is_active, created_at, updated_at
      ) VALUES (
        sec.apartment_name, sec.apartment_address, sec.city,
        sec.state, sec.pincode, COALESCE(sec.total_flats, 0),
        COALESCE(sec.is_active, true), sec.user_id,
        COALESCE(sec.is_active, true), sec.created_at, now()
      )
      RETURNING id INTO new_apt_id;
    END IF;

    UPDATE public.apartment_secretaries
    SET migrated_apartment_id = new_apt_id,
        migration_status = 'migrated'
    WHERE id = sec.id;
  END LOOP;
END $$;

-- 5c. Now update the view login rows to point at apartments.id
UPDATE public.apartment_view_logins avl
SET apartment_id = s.migrated_apartment_id
FROM public.apartment_secretaries s
WHERE avl.apartment_id = s.id
  AND s.migrated_apartment_id IS NOT NULL
  AND avl.apartment_id != s.migrated_apartment_id;

-- 5d. Add new FK pointing at apartments(id) — only after rows are clean
DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM information_schema.table_constraints tc
    JOIN information_schema.key_column_usage kcu
      ON tc.constraint_name = kcu.constraint_name
    JOIN information_schema.referential_constraints rc
      ON tc.constraint_name = rc.constraint_name
    JOIN information_schema.table_constraints tc2
      ON rc.unique_constraint_name = tc2.constraint_name
    WHERE tc.table_name = 'apartment_view_logins'
      AND tc.constraint_type = 'FOREIGN KEY'
      AND kcu.column_name = 'apartment_id'
      AND tc2.table_name = 'apartments'
  ) THEN
    ALTER TABLE public.apartment_view_logins
      ADD CONSTRAINT avl_apartment_id_fkey
      FOREIGN KEY (apartment_id) REFERENCES public.apartments(id);
  END IF;
END $$;


-- ── Step 6: Ensure apartment_workers.worker_id FK exists (safe guard)
DO $$
BEGIN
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


-- ── Step 7: Refresh the compat view to reflect migrated data
CREATE OR REPLACE VIEW apartment_secretaries_compat AS
SELECT
  s.id,
  COALESCE(a.name, s.apartment_name)        AS apartment_name,
  COALESCE(a.city, s.city)                  AS city,
  COALESCE(a.total_flats::integer, s.total_flats) AS total_flats,
  s.user_id,
  s.migration_status,
  s.migrated_apartment_id,
  a.id                                       AS new_apartment_id,
  a.is_serviceable,
  a.coordinator_id
FROM public.apartment_secretaries s
LEFT JOIN public.apartments a ON a.id = s.migrated_apartment_id;


SELECT 'Migration 009 applied: apartment_secretaries bridged to apartments' AS status;
