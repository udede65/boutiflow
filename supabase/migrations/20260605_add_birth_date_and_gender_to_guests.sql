-- Migration: Add birth_date and gender columns to guests table
-- Run this script in your Supabase SQL Editor to enable birth date and gender cloud sync.

ALTER TABLE public.guests ADD COLUMN IF NOT EXISTS birth_date TIMESTAMPTZ;
ALTER TABLE public.guests ADD COLUMN IF NOT EXISTS gender TEXT;

-- Force postgrest schema reload to catch new columns
NOTIFY pgrst, 'reload schema';
