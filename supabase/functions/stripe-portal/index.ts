// stripe-portal: creates a Stripe Customer Portal session so a subscriber can
// update payment details or cancel. Returns { url }.
//
// Secret: STRIPE_SECRET_KEY.

import { authenticatedUser, isGuestUser } from "../_shared/auth.ts";

const STRIPE_API = "https://api.stripe.com/v1";
const SUPABASE_URL = Deno.env.get("SUPABASE_URL") ?? "";
const SUPABASE_SERVICE_KEY = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY") ?? "";

const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers":
    "authorization, x-client-info, apikey, content-type",
};

function jsonResponse(body: Record<string, unknown>, status = 200): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: {
      ...corsHeaders,
      "Content-Type": "application/json",
      "Cache-Control": "no-store",
    },
  });
}

function decodeBase64Url(value: string): string {
  const normalized = value.replace(/-/g, "+").replace(/_/g, "/");
  const padded = normalized.padEnd(
    normalized.length + ((4 - (normalized.length % 4)) % 4),
    "=",
  );
  return atob(padded);
}

function userIdFromToken(token: string): string | null {
  const parts = token.split(".");
  if (parts.length !== 3) return null;
  try {
    const payload = JSON.parse(decodeBase64Url(parts[1]));
    return typeof payload?.sub === "string" ? payload.sub : null;
  } catch {
    return null;
  }
}

function bearerToken(req: Request): string | null {
  const header = req.headers.get("Authorization") ??
    req.headers.get("authorization");
  if (!header?.startsWith("Bearer ")) return null;
  const token = header.slice("Bearer ".length).trim();
  return token.length > 0 ? token : null;
}

async function restGet(
  path: string,
): Promise<Array<Record<string, unknown>>> {
  const res = await fetch(`${SUPABASE_URL}/rest/v1/${path}`, {
    headers: {
      apikey: SUPABASE_SERVICE_KEY,
      Authorization: `Bearer ${SUPABASE_SERVICE_KEY}`,
    },
  });
  if (!res.ok) throw new Error(`rest get failed (${res.status})`);
  return await res.json() as Array<Record<string, unknown>>;
}

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") {
    return new Response(null, { headers: corsHeaders });
  }
  if (req.method !== "POST") {
    return jsonResponse({ code: "METHOD_NOT_ALLOWED", message: "Use POST" }, 405);
  }

  const stripeKey = Deno.env.get("STRIPE_SECRET_KEY");
  if (!stripeKey || !SUPABASE_URL || !SUPABASE_SERVICE_KEY) {
    return jsonResponse(
      {
        code: "BILLING_NOT_CONFIGURED",
        message: "Billing is not configured yet.",
      },
      503,
    );
  }

  const caller = await authenticatedUser(req);
  if (!caller) {
    return jsonResponse(
      { code: "UNAUTHORIZED", message: "A valid session is required" },
      401,
    );
  }
  if (isGuestUser(caller.user)) {
    return jsonResponse({ code: "GUEST_RESTRICTED", message: "Create an account before managing billing." }, 403);
  }
  const userId = caller.user.id;

  try {
    const profiles = await restGet(
      `profiles?id=eq.${encodeURIComponent(userId)}&select=stripe_customer_id`,
    );
    const customerId =
      (profiles[0]?.stripe_customer_id as string | null) ?? null;
    if (!customerId) {
      return jsonResponse(
        {
          code: "NO_BILLING_ACCOUNT",
          message: "No billing account found for this user.",
        },
        404,
      );
    }

    const params = new URLSearchParams();
    params.set("customer", customerId);
    params.set(
      "return_url",
      `${SUPABASE_URL}/functions/v1/stripe-return?status=portal`,
    );

    const res = await fetch(`${STRIPE_API}/billing_portal/sessions`, {
      method: "POST",
      headers: {
        Authorization: `Bearer ${stripeKey}`,
        "Content-Type": "application/x-www-form-urlencoded",
      },
      body: params.toString(),
    });
    const data = await res.json().catch(() => ({}));
    if (!res.ok) {
      throw new Error(`portal session failed (${res.status})`);
    }

    const url = (data as Record<string, unknown>).url;
    if (typeof url !== "string" || url.length === 0) {
      throw new Error("portal session has no url");
    }
    return jsonResponse({ url });
  } catch (error) {
    console.error("stripe-portal failed", error);
    return jsonResponse(
      {
        code: "PORTAL_FAILED",
        message: "Could not open subscription management. Please try again.",
        retryable: true,
      },
      502,
    );
  }
});
