-- Tighten RPC privileges.
--
-- Supabase's default privileges grant EXECUTE on new functions in `public` to
-- both `anon` and `authenticated`. Several of these RPCs require a session and
-- must not even be reachable without one, and `effective_plan`/`refund_ai_quota`
-- are internal helpers that no client should call.

REVOKE ALL ON FUNCTION public.consume_ai_quota() FROM anon;
REVOKE ALL ON FUNCTION public.get_ai_quota() FROM anon;
REVOKE ALL ON FUNCTION public.redeem_pro_code(text) FROM anon;
REVOKE ALL ON FUNCTION public.refund_ai_quota() FROM anon;
REVOKE ALL ON FUNCTION public.effective_plan(uuid) FROM anon, authenticated;

GRANT EXECUTE ON FUNCTION public.effective_plan(uuid) TO service_role;

-- Re-assert the intended grants (idempotent).
GRANT EXECUTE ON FUNCTION public.consume_ai_quota() TO authenticated;
GRANT EXECUTE ON FUNCTION public.get_ai_quota() TO authenticated;
GRANT EXECUTE ON FUNCTION public.redeem_pro_code(text) TO authenticated;
GRANT EXECUTE ON FUNCTION public.refund_ai_quota() TO service_role;
