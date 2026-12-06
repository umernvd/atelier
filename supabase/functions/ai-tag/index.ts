// ai-tag: labels one clothing thumbnail with Gemini vision.
//
// Receives { imageBase64, mimeType } and returns
//   { tags: { category, color, fabric, season }, quota: {...} }
// or a structured error. A daily quota is consumed atomically in Postgres
// before the provider is called, and refunded when the provider fails.
//
// Google's free tier limits requests per *project*, so the RPC also enforces a
// global daily request cap. When it is exhausted the client stops tagging and
// saves items untagged instead of failing the import.
//
// Model IDs are env-overridable:
//   GEMINI_TAG_MODEL (default: gemini-flash-lite-latest)
//
// Requires secrets: GEMINI_API_KEY. SUPABASE_URL and SUPABASE_ANON_KEY are
// injected by the edge runtime.

import { authenticatedUser, isGuestUser } from "../_shared/auth.ts";

const GEMINI_TAG_MODEL = Deno.env.get("GEMINI_TAG_MODEL") ??
  "gemini-flash-lite-latest";
const GEMINI_TIMEOUT_MS = 20_000;
// Thumbnails are ~40-80 KB; this cap rejects anything wildly larger.
const MAX_BASE64_LENGTH = 1_800_000;
const MAX_FIELD_CHARS = 40;
const ALLOWED_MIME = new Set(["image/jpeg", "image/png", "image/webp"]);

const SUPABASE_URL = Deno.env.get("SUPABASE_URL") ?? "";
const SUPABASE_KEY =
  Deno.env.get("SUPABASE_ANON_KEY") ??
  Deno.env.get("SUPABASE_PUBLISHABLE_KEY") ??
  "";
const SUPABASE_SERVICE_KEY =
  Deno.env.get("SUPABASE_SERVICE_ROLE_KEY") ?? SUPABASE_KEY;

const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers":
    "authorization, x-client-info, apikey, content-type",
};

const CATEGORIES = [
  "T-Shirt",
  "Shirt",
  "Blouse",
  "Kurta",
  "Sweater",
  "Hoodie",
  "Jacket",
  "Blazer",
  "Coat",
  "Dress",
  "Pants",
  "Jeans",
  "Trousers",
  "Shorts",
  "Skirt",
  "Shoes",
  "Bag",
  "Accessory",
  "Other",
];

type TagQuota = {
  allowed: boolean;
  plan: string;
  used: number;
  daily_limit: number;
  remaining: number;
  global_remaining: number;
  reason: string;
};

type Tags = {
  category: string;
  color: string;
  fabric: string;
  season: string;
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

function bearerToken(req: Request): string | null {
  const header = req.headers.get("Authorization") ??
    req.headers.get("authorization");
  if (!header?.startsWith("Bearer ")) return null;
  const token = header.slice("Bearer ".length).trim();
  return token.length > 0 ? token : null;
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

async function callRpc(
  name: string,
  token: string,
  body: Record<string, unknown> = {},
  key: string = SUPABASE_KEY,
): Promise<unknown> {
  if (!SUPABASE_URL || !key) {
    throw new Error("Supabase runtime env is incomplete");
  }
  const res = await fetch(`${SUPABASE_URL}/rest/v1/rpc/${name}`, {
    method: "POST",
    headers: {
      apikey: key,
      Authorization: `Bearer ${token}`,
      "Content-Type": "application/json",
    },
    body: JSON.stringify(body),
  });
  if (!res.ok) {
    const detail = await res.text();
    throw new Error(`rpc ${name} failed (${res.status}): ${detail.slice(0, 300)}`);
  }
  return await res.json();
}

function refundTagUsage(userId: string): Promise<unknown> {
  return callRpc(
    "refund_ai_tag_usage_for",
    SUPABASE_SERVICE_KEY,
    { p_user_id: userId },
    SUPABASE_SERVICE_KEY,
  ).catch(() => undefined);
}

const TAG_PROMPT = `You are a fashion cataloguer. Look at the single garment or accessory in the image and label it.

Return ONLY a JSON object with exactly these keys:
{"category":"...","color":"...","fabric":"...","season":"..."}

Rules:
- "category" MUST be one of: ${CATEGORIES.join(", ")}.
- "color" is the dominant color in 1-2 words (e.g. "Navy", "Off-White", "Olive Green").
- "fabric" is the most likely material in 1-2 words (e.g. "Cotton", "Denim", "Leather", "Wool"). Use "Unknown" when it cannot be judged.
- "season" MUST be one of: "Summer", "Winter", "All-Season".
- Ignore the background, hangers, and any person.
- If the image contains no clothing item, use category "Other".
- No markdown, no explanation, JSON only.`;

type GeminiResult = {
  text: string | null;
  status: number;
};

async function callGeminiVision(
  base64: string,
  mimeType: string,
  apiKey: string,
): Promise<GeminiResult> {
  try {
    const res = await fetch(
      `https://generativelanguage.googleapis.com/v1beta/models/${GEMINI_TAG_MODEL}:generateContent?key=${apiKey}`,
      {
        method: "POST",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify({
          contents: [{
            parts: [
              { text: TAG_PROMPT },
              { inline_data: { mime_type: mimeType, data: base64 } },
            ],
          }],
          generationConfig: {
            temperature: 0.2,
            maxOutputTokens: 160,
            responseMimeType: "application/json",
          },
        }),
        signal: AbortSignal.timeout(GEMINI_TIMEOUT_MS),
      },
    );

    if (!res.ok) {
      return { text: null, status: res.status };
    }
    const data = await res.json();
    const text = data?.candidates?.[0]?.content?.parts?.[0]?.text ?? null;
    return { text: typeof text === "string" ? text : null, status: res.status };
  } catch {
    return { text: null, status: 0 };
  }
}

function clampField(value: unknown): string {
  if (value === null || value === undefined) return "";
  return String(value).replace(/\s+/g, " ").trim().slice(0, MAX_FIELD_CHARS);
}

function normalizeCategory(raw: string): string {
  const value = raw.toLowerCase();
  if (!value) return "Other";

  const exact = CATEGORIES.find((c) => c.toLowerCase() === value);
  if (exact) return exact;

  const keywordMap: Array<[string, string]> = [
    ["t-shirt", "T-Shirt"],
    ["tshirt", "T-Shirt"],
    ["tee", "T-Shirt"],
    ["shirt", "Shirt"],
    ["blouse", "Blouse"],
    ["kurta", "Kurta"],
    ["tunic", "Kurta"],
    ["sweater", "Sweater"],
    ["cardigan", "Sweater"],
    ["sweatshirt", "Sweater"],
    ["hoodie", "Hoodie"],
    ["jacket", "Jacket"],
    ["blazer", "Blazer"],
    ["coat", "Coat"],
    ["dress", "Dress"],
    ["jeans", "Jeans"],
    ["trouser", "Trousers"],
    ["pant", "Pants"],
    ["short", "Shorts"],
    ["skirt", "Skirt"],
    ["shoe", "Shoes"],
    ["sneaker", "Shoes"],
    ["boot", "Shoes"],
    ["bag", "Bag"],
    ["purse", "Bag"],
    ["belt", "Accessory"],
    ["hat", "Accessory"],
    ["scarf", "Accessory"],
    ["watch", "Accessory"],
    ["accessor", "Accessory"],
  ];
  for (const [keyword, category] of keywordMap) {
    if (value.includes(keyword)) return category;
  }
  return "Other";
}

function normalizeSeason(raw: string): string {
  const value = raw.toLowerCase();
  if (value.includes("summer") || value.includes("spring")) return "Summer";
  if (value.includes("winter") || value.includes("autumn") || value.includes("fall")) {
    return "Winter";
  }
  return "All-Season";
}

function normalizeTags(raw: unknown): Tags | null {
  if (!raw || typeof raw !== "object") return null;
  const map = raw as Record<string, unknown>;

  const category = normalizeCategory(clampField(map.category));
  const color = clampField(map.color);
  const fabric = clampField(map.fabric);
  const season = normalizeSeason(clampField(map.season));

  if (!color && !fabric && category === "Other") return null;
  return { category, color, fabric, season };
}

function parseTags(raw: string | null): Tags | null {
  if (!raw) return null;
  try {
    return normalizeTags(JSON.parse(raw));
  } catch {
    const start = raw.indexOf("{");
    const end = raw.lastIndexOf("}");
    if (start === -1 || end === -1 || end <= start) return null;
    try {
      return normalizeTags(JSON.parse(raw.substring(start, end + 1)));
    } catch {
      return null;
    }
  }
}

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") {
    return new Response(null, { headers: corsHeaders });
  }
  if (req.method !== "POST") {
    return jsonResponse({ code: "METHOD_NOT_ALLOWED", message: "Use POST" }, 405);
  }

  const caller = await authenticatedUser(req);
  if (!caller) {
    return jsonResponse(
      { code: "UNAUTHORIZED", message: "A valid session is required" },
      401,
    );
  }
  if (isGuestUser(caller.user)) {
    return jsonResponse({ code: "GUEST_RESTRICTED", message: "Create an account to use AI auto-tagging." }, 403);
  }
  const token = caller.token;
  const userId = caller.user.id;

  let imageBase64: string;
  let mimeType: string;
  try {
    const body = await req.json();
    const rawImage = body?.imageBase64;
    const rawMime = body?.mimeType;
    if (typeof rawImage !== "string" || rawImage.length < 100) {
      return jsonResponse(
        { code: "INVALID_REQUEST", message: "imageBase64 is required" },
        400,
      );
    }
    if (rawImage.length > MAX_BASE64_LENGTH) {
      return jsonResponse(
        { code: "IMAGE_TOO_LARGE", message: "Image is too large to tag" },
        413,
      );
    }
    mimeType = typeof rawMime === "string" ? rawMime.toLowerCase() : "image/jpeg";
    if (!ALLOWED_MIME.has(mimeType)) {
      return jsonResponse(
        { code: "UNSUPPORTED_MEDIA", message: "Unsupported image type" },
        415,
      );
    }
    imageBase64 = rawImage;
  } catch {
    return jsonResponse(
      { code: "INVALID_REQUEST", message: "Invalid JSON body" },
      400,
    );
  }

  let quota: TagQuota;
  try {
    const rows = await callRpc("consume_ai_tag_quota", token) as TagQuota[];
    quota = rows?.[0];
    if (!quota || typeof quota.allowed !== "boolean") {
      throw new Error("empty quota response");
    }
  } catch (_) {
    return jsonResponse(
      {
        code: "QUOTA_UNAVAILABLE",
        message: "Could not check your auto-tag usage. Please retry.",
        retryable: true,
      },
      503,
    );
  }

  if (!quota.allowed) {
    const globalLimited = quota.reason === "global_limit";
    return jsonResponse(
      {
        code: globalLimited ? "TAG_RATE_LIMITED" : "QUOTA_EXCEEDED",
        message: globalLimited
          ? "Auto-tag is at today's capacity. Add tags manually."
          : `Daily auto-tag limit reached (${quota.used}/${quota.daily_limit}).`,
        retryable: false,
        plan: quota.plan,
        used: quota.used,
        limit: quota.daily_limit,
        remaining: 0,
      },
      429,
    );
  }

  const apiKey = Deno.env.get("GEMINI_API_KEY");
  if (!apiKey) {
    await refundTagUsage(userId);
    return jsonResponse(
      {
        code: "MISSING_PROVIDER_SECRET",
        message: "No vision provider configured",
        retryable: false,
      },
      500,
    );
  }

  const result = await callGeminiVision(imageBase64, mimeType, apiKey);

  // Google's free tier rejects with 429 when the project RPD is exhausted.
  if (result.status === 429 || result.status === 403) {
    await refundTagUsage(userId);
    return jsonResponse(
      {
        code: "TAG_RATE_LIMITED",
        message: "Auto-tag is at today's capacity. Add tags manually.",
        retryable: true,
      },
      429,
    );
  }

  const tags = parseTags(result.text);
  if (!tags) {
    await refundTagUsage(userId);
    return jsonResponse(
      {
        code: "PROVIDER_FAILED",
        message: "Auto-tag could not read this image. Add tags manually.",
        retryable: true,
      },
      502,
    );
  }

  return jsonResponse({
    tags,
    quota: {
      plan: quota.plan,
      used: quota.used,
      limit: quota.daily_limit,
      remaining: quota.remaining,
      global_remaining: quota.global_remaining,
    },
  });
});
