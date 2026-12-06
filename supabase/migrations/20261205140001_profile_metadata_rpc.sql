-- RPC to fetch user's profile metadata for AI personalization
-- Returns the JSONB metadata column from profiles table

CREATE OR REPLACE FUNCTION public.select_profile_metadata(p_user_id uuid)
RETURNS TABLE (metadata jsonb)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
BEGIN
  RETURN QUERY
  SELECT p.metadata
  FROM public.profiles AS p
  WHERE p.id = p_user_id;
END;
$$;

REVOKE ALL ON FUNCTION public.select_profile_metadata(uuid) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.select_profile_metadata(uuid) TO authenticated;