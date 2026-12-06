-- Production hardening + plans/quotas.
--
-- 1. clothing_items: real-owner constraints + query index, image paths instead
--    of public URLs (the storage bucket becomes private).
-- 2. profiles / subscription_plans / ai_usage: server-owned account state.
-- 3. Atomic daily AI quota functions used by the ai-suggest edge function.
-- 4. storage.objects: remove the permissive anonymous-upload policy, make the
--    bucket private, and scope reads to the owner's folder.

-- ============================================================
-- 1. clothing_items hardening
-- ============================================================

-- Rename image_url -> image_path (idempotent) and strip the old public URL
-- prefix so rows store the bucket-relative path from now on.
DO $$
BEGIN
  IF EXISTS (
    SELECT 1 FROM information_schema.columns
    WHERE table_schema = 'public'
      AND table_name = 'clothing_items'
      AND column_name = 'image_url'
  ) AND NOT EXISTS (
    SELECT 1 FROM information_schema.columns
    WHERE table_schema = 'public'
      AND table_name = 'clothing_items'
      AND column_name = 'image_path'
  ) THEN
    ALTER TABLE public.clothing_items RENAME COLUMN image_url TO image_path;
  END IF;
END $$;

DO $$
BEGIN
  IF EXISTS (
    SELECT 1 FROM information_schema.columns
    WHERE table_schema = 'public'
      AND table_name = 'clothing_items'
      AND column_name = 'image_path'
  ) THEN
    UPDATE public.clothing_items
    SET image_path = regexp_replace(
      image_path,
      '^.*/storage/v1/object/(public|sign)/clothing-images/',
      ''
    )
    WHERE image_path LIKE '%/storage/v1/object/%/clothing-images/%';
  END IF;
END $$;

ALTER TABLE public.clothing_items
  ALTER COLUMN user_id SET NOT NULL,
  ALTER COLUMN created_at SET NOT NULL;

CREATE INDEX IF NOT EXISTS clothing_items_user_created_idx
  ON public.clothing_items (user_id, created_at DESC);

DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_constraint
    WHERE conname = 'clothing_items_text_lengths'
  ) THEN
    ALTER TABLE public.clothing_items
      ADD CONSTRAINT clothing_items_text_lengths
      CHECK (
        (category IS NULL OR char_length(category) <= 120)
        AND (color IS NULL OR char_length(color) <= 120)
        AND (fabric IS NULL OR char_length(fabric) <= 120)
        AND (season IS NULL OR char_length(season) <= 120)
        AND (image_path IS NULL OR char_length(image_path) <= 500)
      ) NOT VALID;
  END IF;
END $$;

-- ============================================================
-- 2. Plans, profiles, usage
-- ============================================================

CREATE TABLE IF NOT EXISTS public.subscription_plans (
  plan text PRIMARY KEY,
  display_name text NOT NULL,
  daily_ai_limit integer NOT NULL CHECK (daily_ai_limit > 0),
  created_at timestamptz NOT NULL DEFAULT now()
);

INSERT INTO public.subscription_plans (plan, display_name, daily_ai_limit)
VALUES
  ('free', 'Free', 5),
  ('pro', 'Pro', 50)
ON CONFLICT (plan) DO UPDATE
  SET display_name = EXCLUDED.display_name,
      daily_ai_limit = EXCLUDED.daily_ai_limit;

ALTER TABLE public.subscription_plans ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "Plans are readable" ON public.subscription_plans;
CREATE POLICY "Plans are readable"
  ON public.subscription_plans
  FOR SELECT
  TO authenticated
  USING (true);

CREATE TABLE IF NOT EXISTS public.profiles (
  id uuid PRIMARY KEY REFERENCES auth.users(id) ON DELETE CASCADE,
  email text,
  plan text NOT NULL DEFAULT 'free'
    REFERENCES public.subscription_plans(plan),
  plan_expires_at timestamptz,
  is_admin boolean NOT NULL DEFAULT false,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now()
);

CREATE INDEX IF NOT EXISTS profiles_plan_idx ON public.profiles (plan);
CREATE INDEX IF NOT EXISTS profiles_is_admin_idx ON public.profiles (is_admin)
  WHERE is_admin;

ALTER TABLE public.profiles ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "Users can view own profile" ON public.profiles;
CREATE POLICY "Users can view own profile"
  ON public.profiles
  FOR SELECT
  TO authenticated
  USING ((SELECT auth.uid()) = id);

-- Backfill existing accounts. New accounts are handled by the trigger below.
INSERT INTO public.profiles (id, email)
SELECT u.id, u.email
FROM auth.users AS u
ON CONFLICT (id) DO NOTHING;

CREATE SCHEMA IF NOT EXISTS private;

CREATE OR REPLACE FUNCTION private.handle_new_user()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
BEGIN
  INSERT INTO public.profiles (id, email)
  VALUES (NEW.id, NEW.email)
  ON CONFLICT (id) DO UPDATE
    SET email = EXCLUDED.email,
        updated_at = now();
  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS on_auth_user_created ON auth.users;
CREATE TRIGGER on_auth_user_created
  AFTER INSERT ON auth.users
  FOR EACH ROW
  EXECUTE FUNCTION private.handle_new_user();

DROP TRIGGER IF EXISTS on_auth_user_email_changed ON auth.users;
CREATE TRIGGER on_auth_user_email_changed
  AFTER UPDATE OF email ON auth.users
  FOR EACH ROW
  EXECUTE FUNCTION private.handle_new_user();

CREATE TABLE IF NOT EXISTS public.ai_usage (
  user_id uuid NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  usage_date date NOT NULL DEFAULT current_date,
  used integer NOT NULL DEFAULT 0 CHECK (used >= 0),
  updated_at timestamptz NOT NULL DEFAULT now(),
  PRIMARY KEY (user_id, usage_date)
);

CREATE INDEX IF NOT EXISTS ai_usage_date_idx ON public.ai_usage (usage_date);

ALTER TABLE public.ai_usage ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "Users can view own AI usage" ON public.ai_usage;
CREATE POLICY "Users can view own AI usage"
  ON public.ai_usage
  FOR SELECT
  TO authenticated
  USING ((SELECT auth.uid()) = user_id);

-- ============================================================
-- 3. Quota RPCs (SECURITY DEFINER, authenticated-only)
-- ============================================================

CREATE OR REPLACE FUNCTION public.effective_plan(p_id uuid)
RETURNS text
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
  SELECT CASE
    WHEN p.plan = 'pro'
      AND (p.plan_expires_at IS NULL OR p.plan_expires_at > now())
      THEN 'pro'
    ELSE 'free'
  END
  FROM public.profiles AS p
  WHERE p.id = p_id;
$$;

REVOKE ALL ON FUNCTION public.effective_plan(uuid) FROM PUBLIC;

CREATE OR REPLACE FUNCTION public.get_ai_quota()
RETURNS TABLE (
  plan text,
  used integer,
  daily_limit integer,
  remaining integer
)
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_uid uuid := auth.uid();
  v_plan text;
  v_limit integer;
  v_used integer;
BEGIN
  IF v_uid IS NULL THEN
    RAISE EXCEPTION 'Not authenticated' USING ERRCODE = '28000';
  END IF;

  v_plan := coalesce(public.effective_plan(v_uid), 'free');

  SELECT sp.daily_ai_limit INTO v_limit
  FROM public.subscription_plans AS sp
  WHERE sp.plan = v_plan;
  v_limit := coalesce(v_limit, 5);

  SELECT u.used INTO v_used
  FROM public.ai_usage AS u
  WHERE u.user_id = v_uid AND u.usage_date = current_date;
  v_used := coalesce(v_used, 0);

  RETURN QUERY
    SELECT v_plan, v_used, v_limit, greatest(v_limit - v_used, 0);
END;
$$;

REVOKE ALL ON FUNCTION public.get_ai_quota() FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.get_ai_quota() TO authenticated;

CREATE OR REPLACE FUNCTION public.consume_ai_quota()
RETURNS TABLE (
  allowed boolean,
  plan text,
  used integer,
  daily_limit integer,
  remaining integer
)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_uid uuid := auth.uid();
  v_plan text;
  v_limit integer;
  v_used integer;
BEGIN
  IF v_uid IS NULL THEN
    RAISE EXCEPTION 'Not authenticated' USING ERRCODE = '28000';
  END IF;

  v_plan := coalesce(public.effective_plan(v_uid), 'free');

  SELECT sp.daily_ai_limit INTO v_limit
  FROM public.subscription_plans AS sp
  WHERE sp.plan = v_plan;
  v_limit := coalesce(v_limit, 5);

  INSERT INTO public.ai_usage AS u (user_id, usage_date, used)
  VALUES (v_uid, current_date, 1)
  ON CONFLICT (user_id, usage_date) DO UPDATE
    SET used = u.used + 1,
        updated_at = now()
    WHERE u.used < v_limit
  RETURNING used INTO v_used;

  IF v_used IS NULL THEN
    SELECT u.used INTO v_used
    FROM public.ai_usage AS u
    WHERE u.user_id = v_uid AND u.usage_date = current_date;
    v_used := coalesce(v_used, 0);
    RETURN QUERY
      SELECT false, v_plan, v_used, v_limit, greatest(v_limit - v_used, 0);
  ELSE
    RETURN QUERY
      SELECT true, v_plan, v_used, v_limit, greatest(v_limit - v_used, 0);
  END IF;
END;
$$;

REVOKE ALL ON FUNCTION public.consume_ai_quota() FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.consume_ai_quota() TO authenticated;

CREATE OR REPLACE FUNCTION public.refund_ai_quota()
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_uid uuid := auth.uid();
BEGIN
  IF v_uid IS NULL THEN
    RAISE EXCEPTION 'Not authenticated' USING ERRCODE = '28000';
  END IF;

  UPDATE public.ai_usage
  SET used = greatest(used - 1, 0),
      updated_at = now()
  WHERE user_id = v_uid AND usage_date = current_date;
END;
$$;

REVOKE ALL ON FUNCTION public.refund_ai_quota() FROM PUBLIC;
-- Refunds are a server-side compensation for a failed provider call. Users
-- must never be able to reset their own usage, so only the service role
-- (used by the ai-suggest function) may execute this.
REVOKE ALL ON FUNCTION public.refund_ai_quota() FROM authenticated;
GRANT EXECUTE ON FUNCTION public.refund_ai_quota() TO service_role;

-- ============================================================
-- 3b. Pro upgrade codes
-- ============================================================
-- Codes are the interim upgrade path until a billing provider is connected.
-- They are created by the admin surface (service role) and redeemed by users.
-- Clients can never read the codes table: only the SECURITY DEFINER RPC below
-- can touch it, so codes cannot be enumerated.

CREATE TABLE IF NOT EXISTS public.pro_codes (
  code text PRIMARY KEY,
  plan text NOT NULL DEFAULT 'pro'
    REFERENCES public.subscription_plans(plan),
  duration_days integer NOT NULL CHECK (duration_days BETWEEN 1 AND 3650),
  max_redemptions integer NOT NULL DEFAULT 1 CHECK (max_redemptions > 0),
  redeemed_count integer NOT NULL DEFAULT 0 CHECK (redeemed_count >= 0),
  expires_at timestamptz,
  created_at timestamptz NOT NULL DEFAULT now()
);

ALTER TABLE public.pro_codes ENABLE ROW LEVEL SECURITY;
-- Intentionally no policies: only the service role and the RPC below can read.

CREATE TABLE IF NOT EXISTS public.pro_redemptions (
  code text NOT NULL REFERENCES public.pro_codes(code) ON DELETE CASCADE,
  user_id uuid NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  redeemed_at timestamptz NOT NULL DEFAULT now(),
  PRIMARY KEY (code, user_id)
);

ALTER TABLE public.pro_redemptions ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "Users can view own redemptions" ON public.pro_redemptions;
CREATE POLICY "Users can view own redemptions"
  ON public.pro_redemptions
  FOR SELECT
  TO authenticated
  USING ((SELECT auth.uid()) = user_id);

CREATE OR REPLACE FUNCTION public.redeem_pro_code(p_code text)
RETURNS TABLE (plan text, plan_expires_at timestamptz)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_uid uuid := auth.uid();
  v_code text := upper(trim(p_code));
  v_row public.pro_codes%ROWTYPE;
  v_new_expiry timestamptz;
BEGIN
  IF v_uid IS NULL THEN
    RAISE EXCEPTION 'Not authenticated' USING ERRCODE = '28000';
  END IF;
  IF v_code IS NULL OR char_length(v_code) < 4 THEN
    RAISE EXCEPTION 'Invalid code' USING ERRCODE = '22023';
  END IF;

  SELECT * INTO v_row
  FROM public.pro_codes AS c
  WHERE c.code = v_code
  FOR UPDATE;

  IF NOT FOUND
    OR (v_row.expires_at IS NOT NULL AND v_row.expires_at <= now())
    OR v_row.redeemed_count >= v_row.max_redemptions
  THEN
    RAISE EXCEPTION 'Invalid or expired code' USING ERRCODE = 'P0002';
  END IF;

  IF EXISTS (
    SELECT 1 FROM public.pro_redemptions AS r
    WHERE r.code = v_code AND r.user_id = v_uid
  ) THEN
    RAISE EXCEPTION 'You already redeemed this code' USING ERRCODE = '23505';
  END IF;

  INSERT INTO public.pro_redemptions (code, user_id) VALUES (v_code, v_uid);

  UPDATE public.pro_codes AS c
  SET redeemed_count = c.redeemed_count + 1
  WHERE c.code = v_code;

  UPDATE public.profiles AS p
  SET plan = v_row.plan,
      plan_expires_at = greatest(coalesce(p.plan_expires_at, now()), now())
        + make_interval(days => v_row.duration_days),
      updated_at = now()
  WHERE p.id = v_uid
  RETURNING p.plan_expires_at INTO v_new_expiry;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Account profile missing' USING ERRCODE = 'P0002';
  END IF;

  RETURN QUERY SELECT v_row.plan, v_new_expiry;
END;
$$;

REVOKE ALL ON FUNCTION public.redeem_pro_code(text) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.redeem_pro_code(text) TO authenticated;

-- ============================================================
-- 4. Storage: private bucket, owner-only reads, no anonymous uploads
-- ============================================================

DROP POLICY IF EXISTS "Anyone can upload clothing images" ON storage.objects;
DROP POLICY IF EXISTS "Public can view clothing images" ON storage.objects;
DROP POLICY IF EXISTS "Users can view own clothing images" ON storage.objects;

CREATE POLICY "Users can view own clothing images"
  ON storage.objects
  FOR SELECT
  TO authenticated
  USING (
    bucket_id = 'clothing-images'
    AND (storage.foldername(name))[1] = 'cleaned'
    AND (storage.foldername(name))[2] = (SELECT auth.uid())::text
  );

UPDATE storage.buckets
SET public = false,
    file_size_limit = 5242880, -- 5 MiB; the app compresses well below this.
    allowed_mime_types = ARRAY['image/png', 'image/jpeg', 'image/webp']
WHERE id = 'clothing-images';
