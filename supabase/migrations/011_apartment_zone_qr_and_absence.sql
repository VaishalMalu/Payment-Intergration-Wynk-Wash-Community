-- ============================================================
-- Migration 011: Per-car QR tokens + absence/reassignment table
-- ============================================================

-- 1. Add qr_token per car (unique, used by worker to scan and start)
ALTER TABLE public.apartment_zone_cars
  ADD COLUMN IF NOT EXISTS qr_token       TEXT UNIQUE DEFAULT gen_random_uuid()::TEXT,
  ADD COLUMN IF NOT EXISTS qr_image_url   TEXT,  -- stored QR image URL (optional)
  ADD COLUMN IF NOT EXISTS approval_status TEXT NOT NULL DEFAULT 'NONE'
    CHECK (approval_status IN ('NONE', 'PENDING_APPROVAL', 'APPROVED', 'REJECTED')),
  ADD COLUMN IF NOT EXISTS approval_requested_by UUID REFERENCES public.users(id),
  ADD COLUMN IF NOT EXISTS rejection_reason TEXT,
  ADD COLUMN IF NOT EXISTS approved_by    UUID REFERENCES public.users(id),
  ADD COLUMN IF NOT EXISTS approved_at    TIMESTAMPTZ;

-- Backfill qr_token for existing rows that have none
UPDATE public.apartment_zone_cars
SET qr_token = gen_random_uuid()::TEXT
WHERE qr_token IS NULL;

-- 2. Add payment_status to apartment_zones
ALTER TABLE public.apartment_zones
  ADD COLUMN IF NOT EXISTS payment_status TEXT NOT NULL DEFAULT 'PENDING'
    CHECK (payment_status IN ('PENDING', 'PAID')),
  ADD COLUMN IF NOT EXISTS payment_method TEXT;

-- 3. Absent worker requests — coordinator marks absent, admin reassigns
CREATE TABLE IF NOT EXISTS public.apartment_absent_requests (
  id              UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  zone_id         UUID NOT NULL REFERENCES public.apartment_zones(id) ON DELETE CASCADE,
  absent_worker_id UUID NOT NULL REFERENCES public.users(id),
  coordinator_id  UUID NOT NULL REFERENCES public.users(id),
  status          TEXT NOT NULL DEFAULT 'PENDING'
    CHECK (status IN ('PENDING', 'REASSIGNED', 'CANCELLED')),
  replacement_worker_id UUID REFERENCES public.users(id),
  notes           TEXT,
  created_at      TIMESTAMPTZ NOT NULL DEFAULT now(),
  resolved_at     TIMESTAMPTZ
);

CREATE INDEX IF NOT EXISTS idx_absent_req_zone   ON public.apartment_absent_requests(zone_id);
CREATE INDEX IF NOT EXISTS idx_absent_req_status ON public.apartment_absent_requests(status);

ALTER TABLE public.apartment_absent_requests ENABLE ROW LEVEL SECURITY;
CREATE POLICY "absent_req_all" ON public.apartment_absent_requests
  FOR ALL USING (true) WITH CHECK (true);

-- 4. Enable realtime on key tables
DO $$
BEGIN
  BEGIN ALTER PUBLICATION supabase_realtime ADD TABLE apartment_zone_cars; EXCEPTION WHEN others THEN NULL; END;
  BEGIN ALTER PUBLICATION supabase_realtime ADD TABLE apartment_absent_requests; EXCEPTION WHEN others THEN NULL; END;
END $$;

SELECT 'Migration 011 applied: per-car QR + absence requests' AS status;
