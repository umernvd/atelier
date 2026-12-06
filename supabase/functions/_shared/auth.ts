// Auth helpers for user-facing Edge Functions.
///
// The platform's `verify_jwt` setting is the primary check. This performs an
// additional authoritative lookup so handlers never make authorization
// decisions from an unverified, decoded JWT payload.
const supabaseUrl = Deno.env.get("SUPABASE_URL") ?? "";
const supabaseKey = Deno.env.get("SUPABASE_ANON_KEY") ??
  Deno.env.get("SUPABASE_PUBLISHABLE_KEY") ?? "";

export type AuthenticatedUser = {
  id: string;
  email: string | null;
  isAnonymous: boolean;
};

export function bearerToken(req: Request): string | null {
  const header = req.headers.get("Authorization") ??
    req.headers.get("authorization");
  if (!header?.startsWith("Bearer ")) return null;
  const token = header.slice("Bearer ".length).trim();
  return token || null;
}

export async function authenticatedUser(
  req: Request,
): Promise<{ token: string; user: AuthenticatedUser } | null> {
  const token = bearerToken(req);
  if (!token || !supabaseUrl || !supabaseKey) return null;

  const response = await fetch(`${supabaseUrl}/auth/v1/user`, {
    headers: { apikey: supabaseKey, Authorization: `Bearer ${token}` },
  });
  if (!response.ok) return null;

  const raw = await response.json() as Record<string, unknown>;
  if (typeof raw.id !== "string") return null;
  return {
    token,
    user: {
      id: raw.id,
      email: typeof raw.email === "string" ? raw.email : null,
      isAnonymous: raw.is_anonymous === true,
    },
  };
}

export function isGuestUser(user: AuthenticatedUser): boolean {
  // The email condition safely quarantines sessions from the retired shared
  // demo account during rollout.
  return user.isAnonymous ||
    user.email?.trim().toLowerCase() === "demo@atelier.app";
}
