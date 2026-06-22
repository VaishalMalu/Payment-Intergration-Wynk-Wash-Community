-- Migration 017: Add contact_name and contact_phone columns to apartment_view_logins
-- These were referenced in the verify_view_login function but never added to the table.

ALTER TABLE apartment_view_logins
  ADD COLUMN IF NOT EXISTS contact_name  TEXT,
  ADD COLUMN IF NOT EXISTS contact_phone TEXT;

-- Re-apply the function now that the columns exist
CREATE OR REPLACE FUNCTION verify_view_login(
  p_handle   TEXT,
  p_password TEXT
)
RETURNS JSON
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $
DECLARE
  v_row  apartment_view_logins%ROWTYPE;
  v_apt  apartments%ROWTYPE;
BEGIN
  SELECT * INTO v_row
  FROM apartment_view_logins
  WHERE login_handle = p_handle
    AND is_active = true;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Invalid login ID';
  END IF;

  IF v_row.password_hash != p_password THEN
    RAISE EXCEPTION 'Invalid password';
  END IF;

  UPDATE apartment_view_logins
  SET last_login_at = now()
  WHERE id = v_row.id;

  SELECT * INTO v_apt
  FROM apartments
  WHERE id = v_row.apartment_id;

  RETURN json_build_object(
    'login_id',       v_row.id,
    'login_handle',   v_row.login_handle,
    'apartment_id',   v_apt.id,
    'apartment_name', COALESCE(v_apt.name, ''),
    'address',        COALESCE(v_apt.address, ''),
    'city',           COALESCE(v_apt.city, ''),
    'total_flats',    COALESCE(v_apt.total_flats, 0),
    'contact_name',   COALESCE(v_row.contact_name, ''),
    'contact_phone',  COALESCE(v_row.contact_phone, ''),
    'location_set',   COALESCE(v_apt.location_set, false),
    'latitude',       v_apt.latitude,
    'longitude',      v_apt.longitude
  );
END;
$;

GRANT EXECUTE ON FUNCTION verify_view_login(TEXT, TEXT) TO anon;

SELECT 'Migration 017 applied: contact_name and contact_phone added to apartment_view_logins' AS status;
