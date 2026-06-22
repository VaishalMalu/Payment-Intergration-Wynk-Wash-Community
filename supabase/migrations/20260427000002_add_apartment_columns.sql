-- Add missing columns to apartments table for Complete Profile page

ALTER TABLE apartments
  ADD COLUMN IF NOT EXISTS location TEXT,
  ADD COLUMN IF NOT EXISTS total_flats INT;

-- Update existing apartments to have location from address + city
UPDATE apartments
SET location = CONCAT(COALESCE(address, ''), ', ', COALESCE(city, ''))
WHERE location IS NULL;
