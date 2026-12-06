-- Fix ambiguous column reference in consume_ai_quota.
--
-- The function returns a column named `used`, so an unqualified `RETURNING
-- used` collides with the PL/pgSQL output parameter. Qualify the target table
-- alias instead.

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
  RETURNING u.used INTO v_used;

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
