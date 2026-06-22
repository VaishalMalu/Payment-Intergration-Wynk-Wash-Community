-- Add community_user role to existing user_role enum
-- Run this after the first two migrations

DO $$ 
BEGIN
  -- Add the community_user value if it doesn't exist
  IF NOT EXISTS (
    SELECT 1 FROM pg_enum 
    WHERE enumlabel = 'community_user' 
    AND enumtypid = (SELECT oid FROM pg_type WHERE typname = 'user_role')
  ) THEN
    ALTER TYPE user_role ADD VALUE 'community_user';
  END IF;
END $$;
