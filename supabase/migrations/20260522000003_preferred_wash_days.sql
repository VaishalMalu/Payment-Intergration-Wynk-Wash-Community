-- Migration 20260522000003
-- Add preferred_days column to community_subscriptions
-- Stores resident's 3 preferred wash days e.g. ['monday','wednesday','friday']

ALTER TABLE community_subscriptions
  ADD COLUMN IF NOT EXISTS preferred_days TEXT[] DEFAULT '{}';

COMMENT ON COLUMN community_subscriptions.preferred_days IS
  'Resident preferred wash days (3 days). Subject to slot availability. Early subscribers get priority.';
