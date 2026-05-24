# Supabase Edge Functions

## AI and parser functions

BudgetPal uses Supabase Edge Functions as the production backend boundary for AI-related calls. The iOS app must never contain OpenAI secrets; functions read those secrets from Supabase.

Deploy:

```sh
supabase functions deploy ai-assist --no-verify-jwt --project-ref ppozfwfkxlhkenhczsvs
supabase functions deploy parse-email --no-verify-jwt --project-ref ppozfwfkxlhkenhczsvs
supabase functions deploy feature-flags --no-verify-jwt --project-ref ppozfwfkxlhkenhczsvs
supabase functions deploy patterns --no-verify-jwt --project-ref ppozfwfkxlhkenhczsvs
```

Required AI secrets:

```sh
supabase secrets set OPENAI_API_KEY=replace-with-openai-key --project-ref ppozfwfkxlhkenhczsvs
supabase secrets set OPENAI_DEFAULT_MODEL=gpt-5-mini --project-ref ppozfwfkxlhkenhczsvs
supabase secrets set OPENAI_FALLBACK_MODEL=gpt-5 --project-ref ppozfwfkxlhkenhczsvs
```

Feature flags read a JSON whitelist from `AI_BETA_WHITELIST_JSON`. Entries may grant access by `appleUserID` from a verified Apple identity token, or by `emailHash` from either a verified Apple email claim or a verified Supabase Profile session email. Store hashed emails only; do not put raw email addresses in Supabase secrets.

Example whitelist entry:

```json
[
  {
    "id": "tester-profile",
    "emailHash": "sha256-of-lowercase-email",
    "features": ["aiParsing", "aiAssist"],
    "enabled": true
  }
]
```

Pattern fetch reads approved shared patterns from `APPROVED_PATTERNS_JSON`; pattern submissions are validated and acknowledged but remain review-only until a durable Supabase table workflow is added.

```sh
supabase secrets set AI_BETA_WHITELIST_JSON='[]' --project-ref ppozfwfkxlhkenhczsvs
supabase secrets set APPROVED_PATTERNS_JSON='[]' --project-ref ppozfwfkxlhkenhczsvs
```

Release app builds call:

- `https://ppozfwfkxlhkenhczsvs.supabase.co/functions/v1/ai-assist`
- `https://ppozfwfkxlhkenhczsvs.supabase.co/functions/v1/parse-email`
- `https://ppozfwfkxlhkenhczsvs.supabase.co/functions/v1/feature-flags`
- `https://ppozfwfkxlhkenhczsvs.supabase.co/functions/v1/patterns`

## delete-account

`supabase/functions/delete-account` deletes a signed-in user's BudgetPal profile data and Supabase Auth user.

Deploy:

```sh
supabase functions deploy delete-account --project-ref ppozfwfkxlhkenhczsvs
```

Required secret:

```sh
supabase secrets set SUPABASE_SERVICE_ROLE_KEY=replace-with-service-role-key --project-ref ppozfwfkxlhkenhczsvs
```

The service-role key must stay only in Supabase function secrets. Do not add it to the iOS app, `.env.example`, checked-in docs with a real value, Vercel env, or client build settings.
