-- RLS for clothing_items + storage policies.
-- Idempotent: uses IF NOT EXISTS so it is safe to run whether or not
-- RLS/policies already exist on the live project.

-- ============================================================
-- 1. clothing_items: enable RLS + user-owned policies
-- ============================================================
ALTER TABLE public.clothing_items ENABLE ROW LEVEL SECURITY;

DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_policies
    WHERE schemaname = 'public'
      AND tablename = 'clothing_items'
      AND policyname = 'Users can view own items'
  ) THEN
    CREATE POLICY "Users can view own items"
      ON public.clothing_items
      FOR SELECT
      USING (user_id = auth.uid());
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM pg_policies
    WHERE schemaname = 'public'
      AND tablename = 'clothing_items'
      AND policyname = 'Users can insert own items'
  ) THEN
    CREATE POLICY "Users can insert own items"
      ON public.clothing_items
      FOR INSERT
      WITH CHECK (user_id = auth.uid());
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM pg_policies
    WHERE schemaname = 'public'
      AND tablename = 'clothing_items'
      AND policyname = 'Users can update own items'
  ) THEN
    CREATE POLICY "Users can update own items"
      ON public.clothing_items
      FOR UPDATE
      USING (user_id = auth.uid())
      WITH CHECK (user_id = auth.uid());
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM pg_policies
    WHERE schemaname = 'public'
      AND tablename = 'clothing_items'
      AND policyname = 'Users can delete own items'
  ) THEN
    CREATE POLICY "Users can delete own items"
      ON public.clothing_items
      FOR DELETE
      USING (user_id = auth.uid());
  END IF;
END $$;

-- ============================================================
-- 2. Storage: clothing-images bucket policies
--    - public read (bucket is public; no policy needed for SELECT)
--    - authenticated users can INSERT into cleaned/{auth.uid()}/*
--    - authenticated users can DELETE from cleaned/{auth.uid()}/*
-- ============================================================
DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_policies
    WHERE schemaname = 'storage'
      AND tablename = 'objects'
      AND policyname = 'Authenticated users can upload to own folder'
  ) THEN
    CREATE POLICY "Authenticated users can upload to own folder"
      ON storage.objects
      FOR INSERT
      TO authenticated
      WITH CHECK (
        bucket_id = 'clothing-images'
        AND (storage.foldername(name))[1] = 'cleaned'
        AND (storage.foldername(name))[2] = auth.uid()::text
      );
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM pg_policies
    WHERE schemaname = 'storage'
      AND tablename = 'objects'
      AND policyname = 'Authenticated users can delete from own folder'
  ) THEN
    CREATE POLICY "Authenticated users can delete from own folder"
      ON storage.objects
      FOR DELETE
      TO authenticated
      USING (
        bucket_id = 'clothing-images'
        AND (storage.foldername(name))[1] = 'cleaned'
        AND (storage.foldername(name))[2] = auth.uid()::text
      );
  END IF;
END $$;
