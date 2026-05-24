import { featureFlagsForIdentity } from "../_shared/ai-beta.ts";
import { json, normalizedPath, readJSON } from "../_shared/http.ts";

Deno.serve(async (request) => {
  const path = normalizedPath(request, "feature-flags");

  try {
    if (request.method === "POST" && path === "/") {
      const payload = await readJSON(request);
      return json(await featureFlagsForIdentity({
        identityToken: payload.identityToken,
        profileAccessToken: payload.profileAccessToken
      }));
    }

    if (path === "/admin/ai-whitelist") {
      if (!isAuthorized(request)) {
        return json({ error: "unauthorized" }, 401);
      }
      if (request.method === "GET") {
        return json(whitelistEntries());
      }
      if (request.method === "POST") {
        return json({ error: "read_only_supabase_secret_store" }, 409);
      }
    }

    const deleteMatch = path.match(/^\/admin\/ai-whitelist\/([^/]+)$/);
    if (request.method === "DELETE" && deleteMatch) {
      if (!isAuthorized(request)) {
        return json({ error: "unauthorized" }, 401);
      }
      return json({ error: "read_only_supabase_secret_store" }, 409);
    }

    return json({ error: "not_found" }, 404);
  } catch (error) {
    return json({
      error: "invalid_feature_flags_request",
      reason: error instanceof Error ? error.message : "unknown"
    }, 400);
  }
});

function whitelistEntries(): unknown[] {
  const raw = Deno.env.get("AI_BETA_WHITELIST_JSON") || "[]";
  try {
    const parsed = JSON.parse(raw);
    return Array.isArray(parsed) ? parsed : [];
  } catch {
    return [];
  }
}

function isAuthorized(request: Request): boolean {
  const token = Deno.env.get("ADMIN_TOKEN");
  return Boolean(token && request.headers.get("authorization") === `Bearer ${token}`);
}
