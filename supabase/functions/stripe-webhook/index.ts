// stripe-webhook: the source of truth for subscription state.
//
// Stripe cannot send a Supabase JWT, so this function is deployed with
// verify_jwt = false and verifies the Stripe-Signature header against the raw
// request body instead. Events are idempotent via public.stripe_events.
//
// Secrets: STRIPE_SECRET_KEY, STRIPE_WEBHOOK_SECRET.
// Injected: SUPABASE_URL, SUPABASE_SERVICE_ROLE_KEY.

const STRIPE_API = "https://api.stripe.com/v1";
const SUPABASE_URL = Deno.env.get("SUPABASE_URL") ?? "";
const SUPABASE_SERVICE_KEY = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY") ?? "";
const SIGNATURE_TOLERANCE_SECONDS = 300;

function jsonResponse(body: Record<string, unknown>, status = 200): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: { "Content-Type": "application/json", "Cache-Control": "no-store" },
  });
}

function hexToBytes(hex: string): Uint8Array | null {
  if (hex.length % 2 !== 0) return null;
  const bytes = new Uint8Array(hex.length / 2);
  for (let i = 0; i < bytes.length; i++) {
    const byte = parseInt(hex.substring(i * 2, i * 2 + 2), 16);
    if (Number.isNaN(byte)) return null;
    bytes[i] = byte;
  }
  return bytes;
}

function timingSafeEqual(a: Uint8Array, b: Uint8Array): boolean {
  if (a.length !== b.length) return false;
  let diff = 0;
  for (let i = 0; i < a.length; i++) diff |= a[i] ^ b[i];
  return diff === 0;
}

async function verifyStripeSignature(
  rawBody: string,
  header: string | null,
  secret: string,
): Promise<boolean> {
  if (!header) return false;

  let timestamp = "";
  const signatures: string[] = [];
  for (const part of header.split(",")) {
    const [key, value] = part.split("=");
    if (key === "t") timestamp = value ?? "";
    if (key === "v1" && value) signatures.push(value);
  }
  if (!timestamp || signatures.length === 0) return false;

  const age = Math.abs(Math.floor(Date.now() / 1000) - Number(timestamp));
  if (!Number.isFinite(age) || age > SIGNATURE_TOLERANCE_SECONDS) return false;

  const key = await crypto.subtle.importKey(
    "raw",
    new TextEncoder().encode(secret),
    { name: "HMAC", hash: "SHA-256" },
    false,
    ["sign"],
  );
  const mac = new Uint8Array(
    await crypto.subtle.sign(
      "HMAC",
      key,
      new TextEncoder().encode(`${timestamp}.${rawBody}`),
    ),
  );

  return signatures.some((sig) => {
    const bytes = hexToBytes(sig);
    return bytes !== null && timingSafeEqual(mac, bytes);
  });
}

async function stripeGet(
  path: string,
  key: string,
): Promise<Record<string, unknown> | null> {
  const res = await fetch(`${STRIPE_API}${path}`, {
    headers: { Authorization: `Bearer ${key}` },
  });
  if (!res.ok) return null;
  return await res.json() as Record<string, unknown>;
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

async function restInsert(
  table: string,
  body: Record<string, unknown>,
): Promise<void> {
  const res = await fetch(`${SUPABASE_URL}/rest/v1/${table}`, {
    method: "POST",
    headers: {
      apikey: SUPABASE_SERVICE_KEY,
      Authorization: `Bearer ${SUPABASE_SERVICE_KEY}`,
      "Content-Type": "application/json",
      Prefer: "return=minimal",
    },
    body: JSON.stringify(body),
  });
  if (!res.ok) throw new Error(`rest insert failed (${res.status})`);
}

async function restPatch(
  path: string,
  body: Record<string, unknown>,
): Promise<void> {
  const res = await fetch(`${SUPABASE_URL}/rest/v1/${path}`, {
    method: "PATCH",
    headers: {
      apikey: SUPABASE_SERVICE_KEY,
      Authorization: `Bearer ${SUPABASE_SERVICE_KEY}`,
      "Content-Type": "application/json",
      Prefer: "return=minimal",
    },
    body: JSON.stringify(body),
  });
  if (!res.ok) throw new Error(`rest patch failed (${res.status})`);
}

type Subscription = {
  id?: string;
  customer?: string;
  status?: string;
  current_period_end?: number;
  cancel_at_period_end?: boolean;
  metadata?: { user_id?: string };
};

function periodEndIso(sub: Subscription): string | null {
  if (typeof sub.current_period_end === "number") {
    return new Date(sub.current_period_end * 1000).toISOString();
  }
  return null;
}

async function syncSubscription(
  subscriptionId: string,
  stripeKey: string,
  fallback?: Subscription,
): Promise<void> {
  const fetched = await stripeGet(
    `/subscriptions/${encodeURIComponent(subscriptionId)}`,
    stripeKey,
  );
  const sub = (fetched ?? fallback ?? {}) as Subscription;
  const status = (sub.status ?? "").toLowerCase();
  if (!status) return;

  const customerId = typeof sub.customer === "string" ? sub.customer : null;
  let userId = sub.metadata?.user_id ?? null;

  if (!userId && customerId) {
    const rows = await restGet(
      `profiles?stripe_customer_id=eq.${encodeURIComponent(customerId)}&select=id`,
    );
    userId = (rows[0]?.id as string | undefined) ?? null;
  }
  if (!userId) return;

  const rows = await restGet(
    `profiles?id=eq.${encodeURIComponent(userId)}&select=plan_source`,
  );
  const planSource = (rows[0]?.plan_source as string | undefined) ?? 'free';

  const base: Record<string, unknown> = {
    subscription_status: status,
    stripe_subscription_id: sub.id ?? subscriptionId,
    updated_at: new Date().toISOString(),
  };
  if (customerId) base.stripe_customer_id = customerId;

  const periodEnd = periodEndIso(sub);
  if (periodEnd) base.current_period_end = periodEnd;

  const grantsPro = status === 'active' || status === 'trialing';
  const revokesPro = status === 'canceled' || status === 'unpaid' ||
    status === 'incomplete_expired' || status === 'paused';

  if (grantsPro) {
    // Active/trialing always grants Pro, even if the user had a code before.
    const expiry = periodEnd ??
      new Date(Date.now() + 31 * 24 * 60 * 60 * 1000).toISOString();
    await restPatch(`profiles?id=eq.${encodeURIComponent(userId)}`, {
      ...base,
      plan: 'pro',
      plan_source: 'stripe',
      plan_expires_at: expiry,
    });
    return;
  }

  if (revokesPro) {
    // Never let a Stripe cancellation wipe a code-granted period.
    if (planSource === 'stripe') {
      await restPatch(`profiles?id=eq.${encodeURIComponent(userId)}`, {
        ...base,
        plan: 'free',
        plan_source: 'free',
        plan_expires_at: new Date().toISOString(),
      });
    } else {
      await restPatch(`profiles?id=eq.${encodeURIComponent(userId)}`, base);
    }
    return;
  }

  // past_due / incomplete: keep existing access, record status only.
  await restPatch(`profiles?id=eq.${encodeURIComponent(userId)}`, base);
}

Deno.serve(async (req) => {
  if (req.method !== "POST") {
    return jsonResponse({ code: "METHOD_NOT_ALLOWED", message: "Use POST" }, 405);
  }

  const stripeKey = Deno.env.get("STRIPE_SECRET_KEY");
  const webhookSecret = Deno.env.get("STRIPE_WEBHOOK_SECRET");
  if (!stripeKey || !webhookSecret || !SUPABASE_URL || !SUPABASE_SERVICE_KEY) {
    return jsonResponse(
      { code: "BILLING_NOT_CONFIGURED", message: "Webhook is not configured" },
      503,
    );
  }

  const rawBody = await req.text();
  const signature = req.headers.get("Stripe-Signature") ??
    req.headers.get("stripe-signature");
  if (!await verifyStripeSignature(rawBody, signature, webhookSecret)) {
    return jsonResponse(
      { code: "INVALID_SIGNATURE", message: "Signature verification failed" },
      400,
    );
  }

  let event: Record<string, unknown>;
  try {
    event = JSON.parse(rawBody);
  } catch {
    return jsonResponse({ code: "INVALID_BODY", message: "Invalid JSON" }, 400);
  }

  const eventId = typeof event.id === "string" ? event.id : "";
  const eventType = typeof event.type === "string" ? event.type : "";
  if (!eventId || !eventType) {
    return jsonResponse({ code: "INVALID_EVENT", message: "Missing id/type" }, 400);
  }

  try {
    const existing = await restGet(
      `stripe_events?id=eq.${encodeURIComponent(eventId)}&select=id`,
    );
    if (existing.length > 0) {
      return jsonResponse({ received: true, duplicate: true });
    }

    const data = (event.data as Record<string, unknown> | undefined)?.object as
      | Record<string, unknown>
      | undefined;
    const object = data ?? {};

    if (eventType === "checkout.session.completed") {
      const subscriptionId = object.subscription;
      if (typeof subscriptionId === "string") {
        await syncSubscription(subscriptionId, stripeKey);
      }
    } else if (
      eventType === "customer.subscription.created" ||
      eventType === "customer.subscription.updated" ||
      eventType === "customer.subscription.deleted"
    ) {
      const subscriptionId = object.id;
      if (typeof subscriptionId === "string") {
        await syncSubscription(
          subscriptionId,
          stripeKey,
          object as Subscription,
        );
      }
    } else if (
      eventType === "invoice.paid" || eventType === "invoice.payment_failed"
    ) {
      const subscriptionId = object.subscription;
      if (typeof subscriptionId === "string") {
        await syncSubscription(subscriptionId, stripeKey);
      }
    }

    await restInsert("stripe_events", { id: eventId, type: eventType });
    return jsonResponse({ received: true });
  } catch (error) {
    console.error("stripe-webhook failed", error);
    // Returning 500 makes Stripe retry with backoff.
    return jsonResponse(
      { code: "WEBHOOK_FAILED", message: "Temporary failure" },
      500,
    );
  }
});
