const store = {
  patterns: new Map()
};

export default async function handler(req, res) {
  const url = new URL(req.url || "/patterns", "http://localhost");

  try {
    if (req.method === "GET" && url.pathname === "/patterns") {
      const provider = url.searchParams.get("provider");
      const country = url.searchParams.get("country");
      const approved = [...store.patterns.values()].filter((entry) => {
        return entry.approvalState === "approved" &&
          (!provider || entry.match?.provider === provider) &&
          (!country || entry.match?.countryCode === country);
      });
      return sendJSON(res, 200, approved);
    }

    if (req.method === "POST" && url.pathname === "/patterns/submissions") {
      const submission = await readJSON(req);
      validatePattern(submission.pattern);
      const pattern = {
        ...submission.pattern,
        id: submission.pattern.id || crypto.randomUUID(),
        approvalState: "pending",
        updatedAt: new Date().toISOString()
      };
      store.patterns.set(pattern.id, pattern);
      return sendJSON(res, 202, { id: pattern.id, approvalState: pattern.approvalState });
    }

    const approvalMatch = url.pathname.match(/^\/patterns\/([^/]+)\/(approve|reject)$/);
    if (req.method === "POST" && approvalMatch) {
      const [, id, action] = approvalMatch;
      const pattern = store.patterns.get(id);
      if (!pattern) {
        return sendJSON(res, 404, { error: "pattern_not_found" });
      }
      pattern.approvalState = action === "approve" ? "approved" : "rejected";
      pattern.updatedAt = new Date().toISOString();
      store.patterns.set(id, pattern);
      return sendJSON(res, 200, { id, approvalState: pattern.approvalState });
    }

    return sendJSON(res, 404, { error: "not_found" });
  } catch (error) {
    return sendJSON(res, 400, {
      error: "invalid_pattern",
      reason: error instanceof Error ? error.message : "unknown"
    });
  }
}

export function resetPatternStore() {
  store.patterns.clear();
}

async function readJSON(req) {
  if (req.body && typeof req.body === "object") {
    return req.body;
  }
  if (typeof req.body === "string") {
    return JSON.parse(req.body);
  }
  const chunks = [];
  for await (const chunk of req) {
    chunks.push(chunk);
  }
  return JSON.parse(Buffer.concat(chunks).toString("utf8"));
}

function validatePattern(pattern) {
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

function rejectUnsafeValue(value) {
  const patterns = [
    /[A-Z0-9._%+-]+@[A-Z0-9.-]+\.[A-Z]{2,}/i,
    /\b(?:acct|account|card|ending)\s*(?:no\.?|number|#)?\s*[:\-]?\s*\d{3,}/i,
    /\b\d{8,}\b/,
    /\b(?:total|amount|balance|paid|due)\s*[:\-]?\s*[₱$]?\s*\d+(?:[.,]\d{2})?\b/i
  ];
  if (patterns.some((pattern) => pattern.test(value))) {
    throw new Error("unsafe_pattern_content");
  }
}

function sendJSON(res, status, body) {
  res.statusCode = status;
  res.setHeader?.("Content-Type", "application/json");
  res.end?.(JSON.stringify(body));
  return undefined;
}
