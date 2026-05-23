import { json, normalizedPath, readJSON } from "../_shared/http.ts";

Deno.serve(async (request) => {
  const url = new URL(request.url);
  const path = normalizedPath(request, "patterns");

  try {
    if (request.method === "GET" && path === "/") {
      const provider = url.searchParams.get("provider");
      const country = url.searchParams.get("country");
      const approved = patternEntries().filter((entry: any) => {
        return entry.approvalState === "approved" &&
          (!provider || entry.match?.provider === provider) &&
          (!country || entry.match?.countryCode === country);
      });
      return json(approved);
    }

    if (request.method === "POST" && path === "/submissions") {
      const submission = await readJSON(request);
      validatePattern(submission.pattern);
      return json({
        id: submission.pattern.id || crypto.randomUUID(),
        approvalState: "pending"
      }, 202);
    }

    if (request.method === "GET" && path === "/submissions") {
      if (!isAuthorized(request)) {
        return json({ error: "unauthorized" }, 401);
      }
      const state = url.searchParams.get("state") || "pending";
      return json(patternEntries().filter((entry: any) => entry.approvalState === state));
    }

    const approvalMatch = path.match(/^\/([^/]+)\/(approve|reject)$/);
    if (request.method === "POST" && approvalMatch) {
      if (!isAuthorized(request)) {
        return json({ error: "unauthorized" }, 401);
      }
      return json({ error: "read_only_supabase_secret_store" }, 409);
    }

    return json({ error: "not_found" }, 404);
  } catch (error) {
    return json({
      error: "invalid_pattern",
      reason: error instanceof Error ? error.message : "unknown"
    }, 400);
  }
});

function patternEntries(): any[] {
  const raw = Deno.env.get("APPROVED_PATTERNS_JSON") || "[]";
  try {
    const parsed = JSON.parse(raw);
    return Array.isArray(parsed) ? parsed : [];
  } catch {
    return [];
  }
}

function validatePattern(pattern: any): void {
  if (!pattern || typeof pattern !== "object") {
    throw new Error("missing_pattern");
  }
  const values = [
    pattern.match?.senderDomain,
    ...(pattern.match?.subjectKeywords || []),
    ...(pattern.match?.bodyKeywords || []),
    pattern.match?.countryCode,
    pattern.match?.currencyCode,
    pattern.extraction?.amountLabel,
    pattern.extraction?.dateLabel,
    pattern.extraction?.payeeFallback,
    pattern.extraction?.categoryHint
  ].filter(Boolean);

  if (!pattern.match?.provider || !pattern.match?.senderDomain || !pattern.extraction?.recordKind) {
    throw new Error("missing_required_fields");
  }

  for (const value of values) {
    rejectUnsafeValue(String(value));
  }
}

function rejectUnsafeValue(value: string): void {
  const patterns = [
    /[A-Z0-9._%+-]+@[A-Z0-9.-]+\.[A-Z]{2,}/i,
    /\b(?:acct|account|card|ending)\s*(?:no\.?|number|#)?\s*[:-]?\s*\d{3,}/i,
    /\b\d{8,}\b/,
    /\b(?:total|amount|balance|paid|due)\s*[:-]?\s*[₱$]?\s*\d+(?:[.,]\d{2})?\b/i
  ];
  if (patterns.some((pattern) => pattern.test(value))) {
    throw new Error("unsafe_pattern_content");
  }
}

function isAuthorized(request: Request): boolean {
  const token = Deno.env.get("ADMIN_TOKEN") || Deno.env.get("PATTERN_ADMIN_TOKEN");
  return Boolean(token && request.headers.get("authorization") === `Bearer ${token}`);
}
