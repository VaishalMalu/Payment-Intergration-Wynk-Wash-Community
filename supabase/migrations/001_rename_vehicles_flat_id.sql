-- Migration 001: Rename vehicles.flat_id to apartment_id
-- NOTE: We do NOT add a FK constraint because existing data may reference
-- apartment_flats IDs or other legacy values. The column is kept as a plain UUID.
-- The app queries vehicles by apartment_id matching users.apartment_id.

ALTER TABLE vehicles RENAME COLUMN flat_id TO apartment_id;
