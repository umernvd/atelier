-- Remediation for RLS audit finding (P0):
--   "Demo open access" was a pre-existing permissive policy
--   (FOR ALL TO anon, authenticated) that gave anonymous clients full
--   read/write access to clothing_items, bypassing all ownership policies.
-- Also drops redundant trailing-dot duplicates on clothing_items and the
-- legacy unused `items` table (app code never references it; `outfits`
-- has no policies and stays fully locked).

-- P0: remove the permissive demo policy
DROP POLICY IF EXISTS "Demo open access" ON public.clothing_items;

-- Hygiene: trailing-dot duplicates of the ownership policies
DROP POLICY IF EXISTS "Users can view own items." ON public.clothing_items;
DROP POLICY IF EXISTS "Users can insert own items." ON public.clothing_items;
DROP POLICY IF EXISTS "Users can update own items." ON public.clothing_items;
DROP POLICY IF EXISTS "Users can delete own items." ON public.clothing_items;

-- Legacy unused table: drop its policies too (RLS stays enabled → fully locked)
DROP POLICY IF EXISTS "Users can view own items." ON public.items;
DROP POLICY IF EXISTS "Users can insert own items." ON public.items;
DROP POLICY IF EXISTS "Users can update own items." ON public.items;
DROP POLICY IF EXISTS "Users can delete own items." ON public.items;
