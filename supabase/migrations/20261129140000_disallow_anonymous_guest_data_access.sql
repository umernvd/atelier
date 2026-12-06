-- Guests receive a unique anonymous Auth identity so they never share a
-- customer, quota, or data namespace. They are intentionally local-only in
-- the app, and this migration enforces that boundary at the Data API too.

CREATE OR REPLACE FUNCTION private.reject_anonymous_guest()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
BEGIN
  IF coalesce((auth.jwt() ->> 'is_anonymous')::boolean, false) THEN
    RAISE EXCEPTION 'Guest sessions cannot use server-backed features'
      USING ERRCODE = '42501';
  END IF;
  RETURN COALESCE(NEW, OLD);
END;
$$;

-- Keep exactly the four ownership policies on clothing_items, but require a
-- registered account in addition to matching the owner id.
DROP POLICY IF EXISTS "Users can view own items" ON public.clothing_items;
CREATE POLICY "Users can view own items"
  ON public.clothing_items FOR SELECT TO authenticated
  USING (
    NOT coalesce((auth.jwt() ->> 'is_anonymous')::boolean, false)
    AND (SELECT auth.uid()) = user_id
  );

DROP POLICY IF EXISTS "Users can insert own items" ON public.clothing_items;
CREATE POLICY "Users can insert own items"
  ON public.clothing_items FOR INSERT TO authenticated
  WITH CHECK (
    NOT coalesce((auth.jwt() ->> 'is_anonymous')::boolean, false)
    AND (SELECT auth.uid()) = user_id
  );

DROP POLICY IF EXISTS "Users can update own items" ON public.clothing_items;
CREATE POLICY "Users can update own items"
  ON public.clothing_items FOR UPDATE TO authenticated
  USING (
    NOT coalesce((auth.jwt() ->> 'is_anonymous')::boolean, false)
    AND (SELECT auth.uid()) = user_id
  )
  WITH CHECK (
    NOT coalesce((auth.jwt() ->> 'is_anonymous')::boolean, false)
    AND (SELECT auth.uid()) = user_id
  );

DROP POLICY IF EXISTS "Users can delete own items" ON public.clothing_items;
CREATE POLICY "Users can delete own items"
  ON public.clothing_items FOR DELETE TO authenticated
  USING (
    NOT coalesce((auth.jwt() ->> 'is_anonymous')::boolean, false)
    AND (SELECT auth.uid()) = user_id
  );

DROP POLICY IF EXISTS "Users can view own clothing images" ON storage.objects;
CREATE POLICY "Users can view own clothing images"
  ON storage.objects FOR SELECT TO authenticated
  USING (
    bucket_id = 'clothing-images'
    AND NOT coalesce((auth.jwt() ->> 'is_anonymous')::boolean, false)
    AND (storage.foldername(name))[1] = 'cleaned'
    AND (storage.foldername(name))[2] = (SELECT auth.uid())::text
  );

DROP POLICY IF EXISTS "Authenticated users can upload to own folder" ON storage.objects;
CREATE POLICY "Authenticated users can upload to own folder"
  ON storage.objects FOR INSERT TO authenticated
  WITH CHECK (
    bucket_id = 'clothing-images'
    AND NOT coalesce((auth.jwt() ->> 'is_anonymous')::boolean, false)
    AND (storage.foldername(name))[1] = 'cleaned'
    AND (storage.foldername(name))[2] = (SELECT auth.uid())::text
  );

DROP POLICY IF EXISTS "Authenticated users can delete from own folder" ON storage.objects;
CREATE POLICY "Authenticated users can delete from own folder"
  ON storage.objects FOR DELETE TO authenticated
  USING (
    bucket_id = 'clothing-images'
    AND NOT coalesce((auth.jwt() ->> 'is_anonymous')::boolean, false)
    AND (storage.foldername(name))[1] = 'cleaned'
    AND (storage.foldername(name))[2] = (SELECT auth.uid())::text
  );

-- SECURITY DEFINER quota/redemption RPCs bypass RLS. These triggers preserve
-- the local-only guest boundary even if an anonymous caller invokes an RPC
-- directly instead of using the Flutter UI or Edge Functions.
DROP TRIGGER IF EXISTS reject_anonymous_ai_usage ON public.ai_usage;
CREATE TRIGGER reject_anonymous_ai_usage
  BEFORE INSERT OR UPDATE ON public.ai_usage
  FOR EACH ROW EXECUTE FUNCTION private.reject_anonymous_guest();

DROP TRIGGER IF EXISTS reject_anonymous_tag_usage ON public.ai_tag_usage;
CREATE TRIGGER reject_anonymous_tag_usage
  BEFORE INSERT OR UPDATE ON public.ai_tag_usage
  FOR EACH ROW EXECUTE FUNCTION private.reject_anonymous_guest();

DROP TRIGGER IF EXISTS reject_anonymous_tag_global_usage ON public.ai_tag_global_usage;
CREATE TRIGGER reject_anonymous_tag_global_usage
  BEFORE INSERT OR UPDATE ON public.ai_tag_global_usage
  FOR EACH ROW EXECUTE FUNCTION private.reject_anonymous_guest();

DROP TRIGGER IF EXISTS reject_anonymous_redemption ON public.pro_redemptions;
CREATE TRIGGER reject_anonymous_redemption
  BEFORE INSERT ON public.pro_redemptions
  FOR EACH ROW EXECUTE FUNCTION private.reject_anonymous_guest();
