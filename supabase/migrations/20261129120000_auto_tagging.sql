-- AI auto-tagging: per-user daily tag quota + a global provider-request cap.
--
-- Tagging calls Gemini Flash-Lite with a small image thumbnail. Google's free
-- tier limits requests per *project* (not per user), so a per-user quota alone
-- cannot protect the shared key. `ai_tag_global_usage` caps total provider
-- requests per UTC day; when it is exhausted the app still saves items with
-- manual/empty tags.

-- ============================================================
-- 1. Plan limits
-- ============================================================

ALTER TABLE public.subscription_plans
  ADD COLUMN IF NOT EXISTS daily_tag_limit integer NOT NULL DEFAULT 40
    CHECK (daily_tag_limit > 0);

UPDATE public.subscription_plans
SET daily_tag_limit = 40
WHERE plan = 'free';

UPDATE public.subscription_plans
SET daily_tag_limit = 300
WHERE plan = 'pro';

-- ============================================================
-- 2. Usage tables
-- ============================================================

CREATE TABLE IF NOT EXISTS public.ai_tag_usage (
  user_id uuid NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  usage_date date NOT NULL DEFAULT current_date,
  used integer NOT NULL DEFAULT 0 CHECK (used >= 0),
  updated_at timestamptz NOT NULL DEFAULT now(),
  PRIMARY KEY (user_id, usage_date)
);

CREATE INDEX IF NOT EXISTS ai_tag_usage_date_idx
  ON public.ai_tag_usage (usage_date);

ALTER TABLE public.ai_tag_usage ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "Users can view own tag usage" ON public.ai_tag_usage;
CREATE POLICY "Users can view own tag usage"
  ON public.ai_tag_usage
  FOR SELECT
  TO authenticated
  USING ((SELECT auth.uid()) = user_id);

-- One row per UTC day. Only the SECURITY DEFINER RPCs below touch it, so it
-- has RLS enabled with no policies (service role / definer only).
CREATE TABLE IF NOT EXISTS public.ai_tag_global_usage (
  usage_date date PRIMARY KEY,
  requests integer NOT NULL DEFAULT 0 CHECK (requests >= 0),
  daily_request_limit integer NOT NULL DEFAULT 100
    CHECK (daily_request_limit > 0),
  updated_at timestamptz NOT NULL DEFAULT now()
);

ALTER TABLE public.ai_tag_global_usage ENABLE ROW LEVEL SECURITY;

-- ============================================================
-- 3. Tag quota RPCs
-- ============================================================

CREATE OR REPLACE FUNCTION public.get_ai_tag_quota()
RETURNS TABLE (
  plan text,
  used integer,
  daily_limit integer,
  remaining integer,
  global_remaining integer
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
  v_global_requests integer;
  v_global_limit integer;
BEGIN
  IF v_uid IS NULL THEN
    RAISE EXCEPTION 'Not authenticated' USING ERRCODE = '28000';
  END IF;

  v_plan := coalesce(public.effective_plan(v_uid), 'free');

  SELECT sp.daily_tag_limit INTO v_limit
  FROM public.subscription_plans AS sp
  WHERE sp.plan = v_plan;
  v_limit := coalesce(v_limit, 40);

  SELECT u.used INTO v_used
  FROM public.ai_tag_usage AS u
  WHERE u.user_id = v_uid AND u.usage_date = current_date;
  v_used := coalesce(v_used, 0);

  SELECT g.requests, g.daily_request_limit
  INTO v_global_requests, v_global_limit
  FROM public.ai_tag_global_usage AS g
  WHERE g.usage_date = current_date;
  v_global_requests := coalesce(v_global_requests, 0);
  v_global_limit := coalesce(v_global_limit, 100);

  RETURN QUERY
    SELECT
      v_plan,
      v_used,
      v_limit,
      greatest(v_limit - v_used, 0),
      greatest(v_global_limit - v_global_requests, 0);
END;
$$;

REVOKE ALL ON FUNCTION public.get_ai_tag_quota() FROM PUBLIC;
-- Supabase grants EXECUTE to `anon` on new functions by default. Revoke it
-- explicitly; these RPCs must never be reachable without a session.
REVOKE ALL ON FUNCTION public.get_ai_tag_quota() FROM anon;
GRANT EXECUTE ON FUNCTION public.get_ai_tag_quota() TO authenticated;

-- Atomically reserves one tag request. Returns `allowed = false` with a
-- `reason` of 'user_limit' or 'global_limit' when no request may be made.
CREATE OR REPLACE FUNCTION public.consume_ai_tag_quota()
RETURNS TABLE (
  allowed boolean,
  plan text,
  used integer,
  daily_limit integer,
  remaining integer,
  global_remaining integer,
  reason text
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
  v_global_requests integer;
  v_global_limit integer;
BEGIN
  IF v_uid IS NULL THEN
    RAISE EXCEPTION 'Not authenticated' USING ERRCODE = '28000';
  END IF;

  v_plan := coalesce(public.effective_plan(v_uid), 'free');

  SELECT sp.daily_tag_limit INTO v_limit
  FROM public.subscription_plans AS sp
  WHERE sp.plan = v_plan;
  v_limit := coalesce(v_limit, 40);

  -- Create today's global row if needed, then lock it so concurrent requests
  -- cannot exceed the project-wide cap.
  INSERT INTO public.ai_tag_global_usage AS g (usage_date, requests)
  VALUES (current_date, 0)
  ON CONFLICT (usage_date) DO NOTHING;

  SELECT g.requests, g.daily_request_limit
  INTO v_global_requests, v_global_limit
  FROM public.ai_tag_global_usage AS g
  WHERE g.usage_date = current_date
  FOR UPDATE;
  v_global_requests := coalesce(v_global_requests, 0);
  v_global_limit := coalesce(v_global_limit, 100);

  SELECT u.used INTO v_used
  FROM public.ai_tag_usage AS u
  WHERE u.user_id = v_uid AND u.usage_date = current_date;
  v_used := coalesce(v_used, 0);

  IF v_used >= v_limit THEN
    RETURN QUERY
      SELECT false, v_plan, v_used, v_limit, 0,
        greatest(v_global_limit - v_global_requests, 0), 'user_limit'::text;
    RETURN;
  END IF;

  IF v_global_requests >= v_global_limit THEN
    RETURN QUERY
      SELECT false, v_plan, v_used, v_limit,
        greatest(v_limit - v_used, 0), 0, 'global_limit'::text;
    RETURN;
  END IF;

  UPDATE public.ai_tag_global_usage AS g
  SET requests = g.requests + 1,
      updated_at = now()
  WHERE g.usage_date = current_date;

  INSERT INTO public.ai_tag_usage AS u (user_id, usage_date, used)
  VALUES (v_uid, current_date, 1)
  ON CONFLICT (user_id, usage_date) DO UPDATE
    SET used = u.used + 1,
        updated_at = now()
  RETURNING u.used INTO v_used;

  RETURN QUERY
    SELECT true, v_plan, v_used, v_limit,
      greatest(v_limit - v_used, 0),
      greatest(v_global_limit - (v_global_requests + 1), 0),
      ''::text;
END;
$$;

REVOKE ALL ON FUNCTION public.consume_ai_tag_quota() FROM PUBLIC;
REVOKE ALL ON FUNCTION public.consume_ai_tag_quota() FROM anon;
GRANT EXECUTE ON FUNCTION public.consume_ai_tag_quota() TO authenticated;

-- ============================================================
-- 4. Service-role refunds
-- ============================================================
-- The previous refund helper used auth.uid(), which is NULL for a service-role
-- call, so refunds silently did nothing. These take an explicit user id and are
-- executable only by the service role.

CREATE OR REPLACE FUNCTION public.refund_ai_quota_for(p_user_id uuid)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
BEGIN
  IF p_user_id IS NULL THEN
    RETURN;
  END IF;

  UPDATE public.ai_usage
  SET used = greatest(used - 1, 0),
      updated_at = now()
  WHERE user_id = p_user_id AND usage_date = current_date;
END;
$$;

REVOKE ALL ON FUNCTION public.refund_ai_quota_for(uuid) FROM PUBLIC;
REVOKE ALL ON FUNCTION public.refund_ai_quota_for(uuid) FROM anon, authenticated;
GRANT EXECUTE ON FUNCTION public.refund_ai_quota_for(uuid) TO service_role;

CREATE OR REPLACE FUNCTION public.refund_ai_tag_usage_for(p_user_id uuid)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
BEGIN
  IF p_user_id IS NULL THEN
    RETURN;
  END IF;

  UPDATE public.ai_tag_usage
  SET used = greatest(used - 1, 0),
      updated_at = now()
  WHERE user_id = p_user_id AND usage_date = current_date;

  UPDATE public.ai_tag_global_usage
  SET requests = greatest(requests - 1, 0),
      updated_at = now()
  WHERE usage_date = current_date;
END;
$$;

REVOKE ALL ON FUNCTION public.refund_ai_tag_usage_for(uuid) FROM PUBLIC;
REVOKE ALL ON FUNCTION public.refund_ai_tag_usage_for(uuid) FROM anon, authenticated;
GRANT EXECUTE ON FUNCTION public.refund_ai_tag_usage_for(uuid) TO service_role;

-- Keep the legacy helper for compatibility but make it service-role only and
-- explicit-user based going forward (edge functions use *_for).
REVOKE ALL ON FUNCTION public.refund_ai_quota() FROM PUBLIC;
REVOKE ALL ON FUNCTION public.refund_ai_quota() FROM anon, authenticated;
GRANT EXECUTE ON FUNCTION public.refund_ai_quota() TO service_role;
