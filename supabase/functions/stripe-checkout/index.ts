// stripe-checkout: creates a Stripe Checkout Session for the signed-in user.
//
// Returns { url } and the app opens it in the external browser. Card data never
// touches the app. The webhook (not the success redirect) is the source of
// truth for the plan.
//
// Secrets: STRIPE_SECRET_KEY, STRIPE_PRICE_PRO_MONTHLY, STRIPE_PRICE_PRO_YEARLY.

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

async function stripePost(
  path: string,
  params: URLSearchParams,
  key: string,
): Promise<Record<string, unknown>> {
  const res = await fetch(`${STRIPE_API}${path}`, {
    method: "POST",
    headers: {
      Authorization: `Bearer ${key}`,
      "Content-Type": "application/x-www-form-urlencoded",
    },
    body: params.toString(),
  });
  const data = await res.json().catch(() => ({}));
  if (!res.ok) {
    const message = (data as Record<string, unknown>)?.error ?? data;
    throw new Error(`stripe ${path} failed (${res.status}): ${JSON.stringify(message).slice(0, 300)}`);
  }
  return data as Record<string, unknown>;
}

async function restGet(
  path: string,
  serviceKey: string,
): Promise<Array<Record<string, unknown>>> {
  const res = await fetch(`${SUPABASE_URL}/rest/v1/${path}`, {
    headers: {
      apikey: serviceKey,
      Authorization: `Bearer ${serviceKey}`,
    },
  });
  if (!res.ok) throw new Error(`rest get failed (${res.status})`);
  return await res.json() as Array<Record<string, unknown>>;
}

async function restPatch(
  path: string,
  body: Record<string, unknown>,
  serviceKey: string,
): Promise<void> {
  const res = await fetch(`${SUPABASE_URL}/rest/v1/${path}`, {
    method: "PATCH",
    headers: {
      apikey: serviceKey,
      Authorization: `Bearer ${serviceKey}`,
      "Content-Type": "application/json",
      Prefer: "return=minimal",
    },
    body: JSON.stringify(body),
  });
  if (!res.ok) throw new Error(`rest patch failed (${res.status})`);
}

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") {
    return new Response(null, { headers: corsHeaders });
  }
  if (req.method !== "POST") {
    return jsonResponse({ code: "METHOD_NOT_ALLOWED", message: "Use POST" }, 405);
  }

  const stripeKey = Deno.env.get("STRIPE_SECRET_KEY");
  const monthlyPrice = Deno.env.get("STRIPE_PRICE_PRO_MONTHLY");
  const yearlyPrice = Deno.env.get("STRIPE_PRICE_PRO_YEARLY");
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
    return jsonResponse({ code: "GUEST_RESTRICTED", message: "Create an account before upgrading." }, 403);
  }
  const userId = caller.user.id;

  let plan = "pro_monthly";
  try {
    const body = await req.json().catch(() => ({}));
    if (body?.plan === "pro_yearly") plan = "pro_yearly";
  } catch {
    // Default to monthly.
  }

  const priceId = plan === "pro_yearly" ? yearlyPrice : monthlyPrice;
  if (!priceId) {
    return jsonResponse(
      {
        code: "BILLING_NOT_CONFIGURED",
        message: "This plan is not available yet.",
      },
      503,
    );
  }

  try {
    const profiles = await restGet(
      `profiles?id=eq.${encodeURIComponent(userId)}&select=email,stripe_customer_id`,
      SUPABASE_SERVICE_KEY,
    );
    const profile = profiles[0] ?? {};
    let customerId = (profile.stripe_customer_id as string | null) ?? null;

    if (!customerId) {
      const params = new URLSearchParams();
      params.set("metadata[user_id]", userId);
      if (typeof profile.email === "string" && profile.email.length > 0) {
        params.set("email", profile.email);
      }
      const customer = await stripePost("/customers", params, stripeKey);
      customerId = String(customer.id);
      await restPatch(
        `profiles?id=eq.${encodeURIComponent(userId)}`,
        { stripe_customer_id: customerId },
        SUPABASE_SERVICE_KEY,
      );
    }

    const returnBase = `${SUPABASE_URL}/functions/v1/stripe-return`;
    const params = new URLSearchParams();
    params.set("mode", "subscription");
    params.set("customer", customerId);
    params.set("client_reference_id", userId);
    params.set("line_items[0][price]", priceId);
    params.set("line_items[0][quantity]", "1");
    params.set("success_url", `${returnBase}?status=success`);
    params.set("cancel_url", `${returnBase}?status=cancelled`);
    params.set("metadata[user_id]", userId);
    params.set("subscription_data[metadata][user_id]", userId);
    params.set("allow_promotion_codes", "true");

    const session = await stripePost("/checkout/sessions", params, stripeKey);
    const url = session.url;
    if (typeof url !== "string" || url.length === 0) {
      throw new Error("checkout session has no url");
    }

    return jsonResponse({ url });
  } catch (error) {
    console.error("stripe-checkout failed", error);
    return jsonResponse(
      {
        code: "CHECKOUT_FAILED",
        message: "Could not start checkout. Please try again.",
        retryable: true,
      },
      502,
    );
  }
});
