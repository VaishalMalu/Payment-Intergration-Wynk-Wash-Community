-- ============================================================
-- Secure function to verify view-only login
-- Called from app via RPC — runs as SECURITY DEFINER
-- so it bypasses RLS on apartment_view_logins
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
  -- Lookup handle
  SELECT * INTO v_row
  FROM apartment_view_logins
  WHERE login_handle = p_handle
    AND is_active = true;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Invalid login ID';
  END IF;

  -- Simple password check (admin sets plain password for now;
  -- swap crypt(p_password, v_row.password_hash) = v_row.password_hash
  -- once pgcrypto is enabled)
  IF v_row.password_hash != p_password THEN
    RAISE EXCEPTION 'Invalid password';
  END IF;

  -- Update last login
  UPDATE apartment_view_logins
  SET last_login_at = now()
  WHERE id = v_row.id;

  -- Fetch apartment details
  SELECT * INTO v_apt
  FROM apartments
  WHERE id = v_row.apartment_id;

  RETURN json_build_object(
    'login_id',      v_row.id,
    'login_handle',  v_row.login_handle,
    'apartment_id',  v_apt.id,
    'apartment_name', v_apt.name,
    'address',       v_apt.address,
    'city',          v_apt.city
  );
END;
$$;

-- Grant execute to anon so the app can call it without auth
GRANT EXECUTE ON FUNCTION verify_view_login(TEXT, TEXT) TO anon;
