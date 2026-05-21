# Supabase Edge Functions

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
