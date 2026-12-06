# Atelier

AI personal styling app — photograph your clothes, get outfit suggestions from your actual wardrobe.

## What it does

1. **Capture** — Take a photo or import from gallery. Background removal runs on-device (ONNX, no upload needed).
2. **Organize** — Tag items manually (category, color, fabric, season). Everything stored privately in Supabase.
3. **Style** — Ask the AI for outfit ideas. It only sees your inventory, respects your profile (body type, preferences, weather), and enforces daily quotas server-side.
4. **Upgrade** — Free tier: 5 suggestions/day. Pro: 50/day via Stripe or redeem codes.

## Stack

| Layer | Tech |
|-------|------|
| Frontend | Flutter 3.24, Dart 3.10, Riverpod 2.6, go_router 13 |
| Backend | Supabase (Postgres, Auth, Storage, Edge Functions on Deno 2) |
| AI | Groq (gpt-oss-120b) primary, Gemini Flash fallback — **server-side only** |
| Weather | Visual Crossing Timeline API |
| Payments | Stripe Checkout + Portal + webhook |

## Key architecture decisions

- **Private storage** — Bucket is not public. Signed URLs (1hr TTL, cached 50min). RLS enforces `user_id = auth.uid()` + `NOT is_anonymous`.
- **No API keys in the client** — All AI calls go through `ai-suggest` edge function with JWT verification.
- **Guest mode = anonymous auth** — Unique per device. Local-only closet via `GuestClosetService`. No access to AI, billing, or sync.
- **Optimistic UI** — Swipe-to-delete removes instantly; cache syncs before invalidation so the last item doesn't reappear.
- **Neo-brutalist design** — 3px ink borders, 4px hard shadows, zero radius, 100ms press animation. `AppTheme.*` tokens only (no `colorScheme`).

## Project structure

```
lib/
├── core/           # router, theme, models, services, providers, utils
├── features/
│   ├── auth/       # sign in/up (email + anonymous)
│   ├── onboarding/ # progressive profile setup
│   ├── capture/    # camera + bulk import (20 max)
│   ├── closet/     # grid, filters, edit dialog, swipe delete
│   ├── style_me/   # chat + quota bar + weather context
│   └── profile/    # account, plan, pro screen, edit
└── main.dart       # startup: Supabase → ProviderScope → ScreenUtilInit → router

supabase/
├── migrations/     # 12 migrations (--include-all required)
├── functions/      # ai-suggest, ai-tag, stripe-*, (remove-background, tag-clothing = dead)
└── config.toml     # Postgres 17, Deno 2, anon sign-ins enabled
```

## Commands

```powershell
flutter analyze --no-pub    # zero issues expected
flutter test                # 81 tests, ~4s
flutter build apk --debug   # fast
flutter build appbundle --release  # slow (full R8); needs android/key.properties
.\node_modules\.bin\supabase.cmd functions deploy ai-suggest
.\node_modules\.bin\supabase.cmd db push --include-all
```

## CI

`.github/workflows/ci.yml` runs `flutter pub get` → `flutter analyze --no-pub` → `flutter test` on push/PR.  
Tag `v*` builds release AAB (fails without Android signing secrets — intentional).

## Secrets (never in repo)

| Location | Keys |
|----------|------|
| Supabase edge secrets | `GEMINI_API_KEY`, `GROQ_API_KEY`, `STRIPE_SECRET_KEY`, `STRIPE_WEBHOOK_SECRET`, `STRIPE_PRICE_PRO_MONTHLY`, `STRIPE_PRICE_PRO_YEARLY`, `VISUAL_CROSSING_KEY` (also dart-define) |
| `android/key.properties` | Keystore alias/passwords |
| GitHub Actions | `ANDROID_KEYSTORE_BASE64`, `ANDROID_KEYSTORE_PASSWORD`, `ANDROID_KEY_ALIAS`, `ANDROID_KEY_PASSWORD` |

## Gotchas

- **Play Core** — Both `implementation("com.google.android.play:core:1.10.3")` AND three ProGuard keep rules required. One without the other fails.
- **GlobalKey in build** — `AppNavigationShell` keeps its `GlobalKey<ScaffoldState>` in `State`, not `build`. Moving it breaks tabs (camera restarts, IME drops).
- **PopScope + maybePop** — `maybePop()` honors `canPop: false`. Use `Navigator.pop()` to force-close.
- **AsyncValue.value** — Riverpod 2.6 has no retry. Read via `.when()` or `.valueOrNull`; `.value` throws on error.
- **Auth stream errors** — Token refresh failures arrive as stream errors. Every listener needs `onError` that logs and keeps session/uid.

## Testing

Unit tests only (models, services, state). No mockito, no build_runner, no widget/integration tests.  
`flutter test` → 81 passing.

## License

Private / internal tooling. Not for public distribution.