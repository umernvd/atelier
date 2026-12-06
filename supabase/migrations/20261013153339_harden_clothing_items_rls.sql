-- Harden RLS policies per Supabase best practices:
--   1. Add explicit `TO authenticated` (table policies previously applied to all roles)
--   2. Wrap auth.uid() in a subquery (initplan optimization)
-- Idempotent: DROP POLICY IF EXISTS then recreate.

-- ============================================================
-- 1. clothing_items: recreate user-owned policies
-- ============================================================
DROP POLICY IF EXISTS "Users can view own items" ON public.clothing_items;
CREATE POLICY "Users can view own items"
  ON public.clothing_items
  FOR SELECT
  TO authenticated
  USING ((select auth.uid()) = user_id);

DROP POLICY IF EXISTS "Users can insert own items" ON public.clothing_items;
CREATE POLICY "Users can insert own items"
  ON public.clothing_items
  FOR INSERT
  TO authenticated
  WITH CHECK ((select auth.uid()) = user_id);

DROP POLICY IF EXISTS "Users can update own items" ON public.clothing_items;
CREATE POLICY "Users can update own items"
  ON public.clothing_items
  FOR UPDATE
  TO authenticated
  USING ((select auth.uid()) = user_id)
  WITH CHECK ((select auth.uid()) = user_id);

DROP POLICY IF EXISTS "Users can delete own items" ON public.clothing_items;
CREATE POLICY "Users can delete own items"
  ON public.clothing_items
  FOR DELETE
  TO authenticated
  USING ((select auth.uid()) = user_id);

-- ============================================================
-- 2. Storage: recreate clothing-images policies
--    (already had TO authenticated; add the subquery wrap)
-- ============================================================
DROP POLICY IF EXISTS "Authenticated users can upload to own folder" ON storage.objects;
CREATE POLICY "Authenticated users can upload to own folder"
  ON storage.objects
  FOR INSERT
  TO authenticated
  WITH CHECK (
    bucket_id = 'clothing-images'
    AND (storage.foldername(name))[1] = 'cleaned'
    AND (storage.foldername(name))[2] = (select auth.uid())::text
  );

DROP POLICY IF EXISTS "Authenticated users can delete from own folder" ON storage.objects;
CREATE POLICY "Authenticated users can delete from own folder"
  ON storage.objects
  FOR DELETE
  TO authenticated
  USING (
    bucket_id = 'clothing-images'
    AND (storage.foldername(name))[1] = 'cleaned'
    AND (storage.foldername(name))[2] = (select auth.uid())::text
  );
