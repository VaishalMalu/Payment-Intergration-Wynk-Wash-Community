-- ============================================================
-- Migration 010: Add contact fields to verify_view_login RPC
--
-- Updates the RPC to return contact_name and contact_phone
-- from apartment_view_logins so the community app can display
-- and edit secretary contact details on the profile page.
-- ============================================================

CREATE OR REPLACE FUNCTION verify_view_login(
  p_handle   TEXT,
  p_password TEXT
)
RETURNS JSON
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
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
    'apartment_name', v_apt.name,
    'address',        v_apt.address,
    'city',           v_apt.city,
    -- contact fields
    'contact_name',   v_row.contact_name,
    'contact_phone',  v_row.contact_phone
  );
END;
$$;

GRANT EXECUTE ON FUNCTION verify_view_login(TEXT, TEXT) TO anon;

SELECT 'Migration 010 applied: contact fields added to verify_view_login' AS status;
