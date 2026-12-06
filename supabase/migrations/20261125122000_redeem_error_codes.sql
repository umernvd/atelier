-- Make redemption failures return a client-friendly 400 instead of a 500.
-- PostgREST only surfaces the message for the generic raise_exception code,
-- so every user-facing failure uses P0001.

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
    RAISE EXCEPTION 'Invalid code' USING ERRCODE = 'P0001';
  END IF;

  SELECT * INTO v_row
  FROM public.pro_codes AS c
  WHERE c.code = v_code
  FOR UPDATE;

  IF NOT FOUND
    OR (v_row.expires_at IS NOT NULL AND v_row.expires_at <= now())
    OR v_row.redeemed_count >= v_row.max_redemptions
  THEN
    RAISE EXCEPTION 'Invalid or expired code' USING ERRCODE = 'P0001';
  END IF;

  IF EXISTS (
    SELECT 1 FROM public.pro_redemptions AS r
    WHERE r.code = v_code AND r.user_id = v_uid
  ) THEN
    RAISE EXCEPTION 'You already redeemed this code'
      USING ERRCODE = 'P0001';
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
    RAISE EXCEPTION 'Account profile missing' USING ERRCODE = 'P0001';
  END IF;

  RETURN QUERY SELECT v_row.plan, v_new_expiry;
END;
$$;

REVOKE ALL ON FUNCTION public.redeem_pro_code(text) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.redeem_pro_code(text) TO authenticated;
