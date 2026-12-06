-- Stripe billing (Checkout + Customer Portal + webhook).
--
-- Only the service role writes these columns. The webhook is the source of
-- truth; the client never upgrades itself from a success redirect.
--
-- `plan_source` prevents a Stripe cancellation from wiping a Pro period that
-- was granted by a redeem code (and vice versa).

ALTER TABLE public.profiles
  ADD COLUMN IF NOT EXISTS stripe_customer_id text,
  ADD COLUMN IF NOT EXISTS stripe_subscription_id text,
  ADD COLUMN IF NOT EXISTS subscription_status text,
  ADD COLUMN IF NOT EXISTS current_period_end timestamptz,
  ADD COLUMN IF NOT EXISTS plan_source text NOT NULL DEFAULT 'free';

DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_constraint WHERE conname = 'profiles_plan_source_check'
  ) THEN
    ALTER TABLE public.profiles
      ADD CONSTRAINT profiles_plan_source_check
      CHECK (plan_source IN ('free', 'code', 'stripe'));
  END IF;
END $$;

-- Existing Pro accounts were granted by code or manually; never let a Stripe
-- webhook downgrade them.
UPDATE public.profiles
SET plan_source = 'code'
WHERE plan = 'pro' AND plan_source = 'free';

CREATE UNIQUE INDEX IF NOT EXISTS profiles_stripe_customer_idx
  ON public.profiles (stripe_customer_id)
  WHERE stripe_customer_id IS NOT NULL;

CREATE INDEX IF NOT EXISTS profiles_stripe_subscription_idx
  ON public.profiles (stripe_subscription_id)
  WHERE stripe_subscription_id IS NOT NULL;

-- Idempotency ledger for webhook events. RLS on, zero policies: only the
-- service role (used by the webhook function) can read or write.
CREATE TABLE IF NOT EXISTS public.stripe_events (
  id text PRIMARY KEY,
  type text NOT NULL,
  processed_at timestamptz NOT NULL DEFAULT now()
);

ALTER TABLE public.stripe_events ENABLE ROW LEVEL SECURITY;

-- Redeem codes now record their source so Stripe events cannot downgrade them.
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
      plan_source = 'code',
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
