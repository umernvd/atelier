-- Profile demographics metadata for AI personalization
-- Adds a JSONB column to profiles for storing gender, age bracket, and style preferences

ALTER TABLE public.profiles
  ADD COLUMN IF NOT EXISTS metadata jsonb DEFAULT '{}'::jsonb;

COMMENT ON COLUMN public.profiles.metadata IS
  'Structured demographics and style preferences for AI personalization';

-- GIN index for containment queries
CREATE INDEX IF NOT EXISTS idx_profiles_metadata
  ON public.profiles USING GIN (metadata);

-- Ensure UPDATE policy exists for metadata column
-- (Existing "Users can view own profile" SELECT policy is already in place)
-- Note: No explicit UPDATE policy was created in prior migrations, so add one now.

DROP POLICY IF EXISTS "Users can update own profile" ON public.profiles;
CREATE POLICY "Users can update own profile"
  ON public.profiles
  FOR UPDATE
  TO authenticated
  USING ((SELECT auth.uid()) = id)
  WITH CHECK ((SELECT auth.uid()) = id);