import { authenticatedUser, isGuestUser } from "../_shared/auth.ts";

const GEMINI_MODEL = Deno.env.get("GEMINI_MODEL") ?? "gemini-flash-latest";
const GROQ_MODEL = Deno.env.get("GROQ_MODEL") ?? "openai/gpt-oss-120b";
const TEXT_PRIMARY = (Deno.env.get("AI_TEXT_PRIMARY") ?? "groq").toLowerCase();
const GROQ_API_URL = "https://api.groq.com/openai/v1/chat/completions";
const GEMINI_TIMEOUT_MS = 25_000;
const GROQ_TIMEOUT_MS = 15_000;
const MAX_PROMPT_CHARS = 1_000;
const MAX_ITEMS = 200;
const MAX_FIELD_CHARS = 120;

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

type InventoryItem = Record<string, string | null>;

type WeatherInput = {
  city?: string;
  tempC?: number;
  condition?: string;
} | null;

type Quota = {
  allowed: boolean;
  plan: string;
  used: number;
  daily_limit: number;
  remaining: number;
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

function refundQuota(userId: string): Promise<unknown> {
  return callRpc(
    "refund_ai_quota_for",
    SUPABASE_SERVICE_KEY,
    { p_user_id: userId },
    SUPABASE_SERVICE_KEY,
  ).catch(() => undefined);
}

function normalizeItems(raw: unknown): InventoryItem[] {
  if (!Array.isArray(raw)) return [];
  return raw.slice(0, MAX_ITEMS).map((entry) => {
    const item = (entry && typeof entry === "object")
      ? entry as Record<string, unknown>
      : {};
    const clean = (value: unknown): string | null => {
      if (value === null || value === undefined) return null;
      const text = String(value).trim().slice(0, MAX_FIELD_CHARS);
      return text.length > 0 ? text : null;
    };
    return {
      category: clean(item.category),
      color: clean(item.color),
      fabric: clean(item.fabric),
      season: clean(item.season),
    };
  });
}

function buildPrompt(
  userPrompt: string,
  items: InventoryItem[],
  weather: WeatherInput,
  styleContext: string = "",
): string {
  const inventoryLines = items
    .map((item, i) => {
      const parts = [
        item.color,
        item.category,
        item.fabric,
        item.season ? `(${item.season})` : null,
      ].filter((p) => p && String(p).trim().length > 0);
      const label = parts.length > 0 ? parts.join(" ") : "Unknown item";
      return `  ${i}. ${label}`;
    })
    .join("\n");

  const inventory =
    items.length === 0 ? "  (empty - no items in closet)" : inventoryLines;

  let weatherLine = "";
  if (weather) {
    const city = weather.city ?? "the user's location";
    const tempC = weather.tempC ?? "unknown";
    const condition = weather.condition ?? "unknown";
    weatherLine = `Current weather in ${city}: ${tempC}°C, ${condition}. Prefer layers/fabrics appropriate for this temperature; avoid suggesting items that contradict it.\n\n`;
  }

  let styleLine = "";
  if (styleContext) {
    styleLine = `User context (use to tailor advice, do not repeat verbatim): ${styleContext.trim()}\n\n`;
  }

  return `You are a professional personal stylist. Your job is to help the user create outfits using ONLY items from their own wardrobe.

STRICT RULES:
1. ONLY suggest outfits using items listed in the user's inventory below.
2. NEVER suggest items that are NOT in the inventory. This is the most important rule.
3. If the user lacks suitable items for their request, be honest. Explain what's missing and suggest the best alternative combination from what they own.
4. Consider color coordination, seasonality, fabric compatibility, and occasion appropriateness.
5. If the inventory is empty, politely state that no items are available.

${weatherLine}${styleLine}You MUST respond with ONLY a valid JSON object in this exact format (no other text outside the JSON):
{
  "text": "Your formatted response here using markdown for structure. Use ## for headings, **bold** for emphasis, and bullet points with - or *.",
  "items": [0, 2, 5]
}

- The "text" field should be your outfit suggestion formatted with proper markdown headings (##), bold (**), and bullet points.
- The "items" field lists the 0-based indices from the inventory above that you reference in your suggestion. Include ONLY items that actually exist in the inventory. If no items match, use an empty array [].

USER'S REQUEST:
"${userPrompt}"

USER'S CLOSET INVENTORY:
${inventory}

${items.length === 0 ? "The user has no items in their closet yet." : "Respond with the JSON object only — no other text."}
`;
}

function tryParseJson(raw: string): { text: string; items: number[] } | null {
  try {
    const json = JSON.parse(raw);
    if (!json || typeof json !== "object") return null;
    const text = json.text;
    if (typeof text !== "string" || text.length === 0) return null;
    const items = Array.isArray(json.items)
      ? json.items
        .map((e: unknown) =>
          typeof e === "number" ? e : parseInt(String(e), 10)
        )
        .filter((n: number) => !isNaN(n))
      : [];
    return { text, items };
  } catch {
    return null;
  }
}

function tryExtractJson(raw: string): { text: string; items: number[] } | null {
  const start = raw.indexOf("{");
  const end = raw.lastIndexOf("}");
  if (start === -1 || end === -1 || end <= start) return null;
  return tryParseJson(raw.substring(start, end + 1));
}

async function callGemini(
  prompt: string,
  apiKey: string,
): Promise<string | null> {
  try {
    const res = await fetch(
      `https://generativelanguage.googleapis.com/v1beta/models/${GEMINI_MODEL}:generateContent?key=${apiKey}`,
      {
        method: "POST",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify({
          contents: [{ parts: [{ text: prompt }] }],
          generationConfig: { temperature: 0.7, maxOutputTokens: 1024 },
        }),
        signal: AbortSignal.timeout(GEMINI_TIMEOUT_MS),
      },
    );
    if (!res.ok) return null;
    const data = await res.json();
    return data?.candidates?.[0]?.content?.parts?.[0]?.text ?? null;
  } catch {
    return null;
  }
}

async function callGroq(
  prompt: string,
  apiKey: string,
): Promise<string | null> {
  try {
    const res = await fetch(GROQ_API_URL, {
      method: "POST",
      headers: {
        Authorization: `Bearer ${apiKey}`,
        "Content-Type": "application/json",
      },
      body: JSON.stringify({
        model: GROQ_MODEL,
        messages: [{ role: "user", content: prompt }],
        temperature: 0.7,
        max_tokens: 1024,
      }),
      signal: AbortSignal.timeout(GROQ_TIMEOUT_MS),
    });
    if (!res.ok) return null;
    const data = await res.json();
    return data?.choices?.[0]?.message?.content ?? null;
  } catch {
    return null;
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
    return jsonResponse({ code: "GUEST_RESTRICTED", message: "Create an account to use the AI stylist." }, 403);
  }
  const token = caller.token;
  const userId = caller.user.id;

  let userPrompt: string;
  let items: InventoryItem[];
  let weather: WeatherInput = null;
  try {
    const body = await req.json();
    const rawPrompt = body?.userPrompt;
    if (typeof rawPrompt !== "string" || rawPrompt.trim().length === 0) {
      return jsonResponse(
        { code: "INVALID_REQUEST", message: "userPrompt is required" },
        400,
      );
    }
    userPrompt = rawPrompt.trim().slice(0, MAX_PROMPT_CHARS);
    items = normalizeItems(body?.items);
    const w = body?.weather;
    if (w && typeof w === "object") {
      const city = typeof w.city === "string" ? w.city.trim().slice(0, 80) : undefined;
      const tempC = typeof w.tempC === "number" && isFinite(w.tempC) && w.tempC >= -60 && w.tempC <= 60
        ? w.tempC
        : undefined;
      const condition = typeof w.condition === "string" ? w.condition.trim().slice(0, 40) : undefined;
      if (city || tempC !== undefined || condition) {
        weather = { city, tempC, condition };
      }
    }
  } catch {
    return jsonResponse(
      { code: "INVALID_REQUEST", message: "Invalid JSON body" },
      400,
    );
  }

  let quota: Quota;
  try {
    const quotaRows = await callRpc("consume_ai_quota", token) as Quota[];
    quota = quotaRows?.[0];
    if (!quota || typeof quota.allowed !== "boolean") {
      throw new Error("empty quota response");
    }
  } catch (_) {
    return jsonResponse(
      {
        code: "QUOTA_UNAVAILABLE",
        message: "Could not check your AI usage. Please retry.",
        retryable: true,
      },
      503,
    );
  }

  if (!quota.allowed) {
    return jsonResponse(
      {
        code: "QUOTA_EXCEEDED",
        message:
          `Daily AI limit reached (${quota.used}/${quota.daily_limit}).`,
        retryable: false,
        plan: quota.plan,
        used: quota.used,
        limit: quota.daily_limit,
        remaining: 0,
      },
      429,
    );
  }

  let profileMetadata: Record<string, unknown> = {};
  try {
    const { data: profile } = await callRpc(
      "select_profile_metadata",
      token,
      { p_user_id: userId },
    ) as { data: { metadata: Record<string, unknown> }[] };
    profileMetadata = profile?.[0]?.metadata ?? {};
  } catch (_) {
  }

  const geminiKey = Deno.env.get("GEMINI_API_KEY");
  const groqKey = Deno.env.get("GROQ_API_KEY");

  if (!geminiKey && !groqKey) {
    await refundQuota(userId);
    return jsonResponse(
      {
        code: "MISSING_PROVIDER_SECRET",
        message: "No AI provider keys configured",
        retryable: false,
      },
      500,
    );
  }

  let styleContext = "";
  if (profileMetadata.gender) {
    styleContext += `User identifies as ${profileMetadata.gender}. `;
  }
  if (profileMetadata.age_bracket) {
    styleContext += `Age bracket: ${profileMetadata.age_bracket}. `;
  }
  if (profileMetadata.body_type) {
    styleContext += `Body type: ${profileMetadata.body_type}. `;
  }
  if (profileMetadata.style_preference) {
    styleContext += `Prefers ${profileMetadata.style_preference} style. `;
  }

  const prompt = buildPrompt(userPrompt, items, weather, styleContext);

  let raw: string | null = null;
  if (TEXT_PRIMARY === "gemini") {
    if (geminiKey) raw = await callGemini(prompt, geminiKey);
    if (!raw && groqKey) raw = await callGroq(prompt, groqKey);
  } else {
    if (groqKey) raw = await callGroq(prompt, groqKey);
    if (!raw && geminiKey) raw = await callGemini(prompt, geminiKey);
  }

  if (!raw) {
    await refundQuota(userId);
    return jsonResponse(
      {
        code: "PROVIDER_FAILED",
        message: "Both AI providers are unavailable",
        retryable: true,
      },
      502,
    );
  }

  let parsed = tryParseJson(raw) ?? tryExtractJson(raw);
  if (!parsed) parsed = { text: raw.trim(), items: [] };

  const validItems = parsed.items.filter((i) => i >= 0 && i < items.length);

  return jsonResponse({
    text: parsed.text,
    items: validItems,
    quota: {
      plan: quota.plan,
      used: quota.used,
      limit: quota.daily_limit,
      remaining: quota.remaining,
    },
  });
});