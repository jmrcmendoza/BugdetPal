const PATTERN_HASH_KEY = "budgetpal:parser-patterns:v1";

const memoryStore = {
  patterns: new Map(),
  async list() {
    return [...this.patterns.values()];
  },
  async get(id) {
    return this.patterns.get(id) ?? null;
  },
  async set(id, pattern) {
    this.patterns.set(id, pattern);
  },
  async reset() {
    this.patterns.clear();
  }
};

let activeStore = createDefaultStore();

export default async function handler(req, res) {
  const url = normalizedURL(req.url || "/patterns");

  try {
    if (req.method === "GET" && url.pathname === "/patterns") {
      const provider = url.searchParams.get("provider");
      const country = url.searchParams.get("country");
      const approved = (await activeStore.list()).filter((entry) => {
        return entry.approvalState === "approved" &&
          (!provider || entry.match?.provider === provider) &&
          (!country || entry.match?.countryCode === country);
      });
      return sendJSON(res, 200, approved);
    }

    if (req.method === "POST" && url.pathname === "/patterns/submissions") {
      const submission = await readJSON(req);
      validatePattern(submission.pattern);
      const now = new Date().toISOString();
      const pattern = {
        ...submission.pattern,
        id: submission.pattern.id || crypto.randomUUID(),
        source: "userSubmitted",
        approvalState: "pending",
        updatedAt: now
      };
      await activeStore.set(pattern.id, pattern);
      return sendJSON(res, 202, { id: pattern.id, approvalState: pattern.approvalState });
    }

    if (req.method === "GET" && url.pathname === "/patterns/submissions") {
      if (!isAuthorized(req)) {
        return sendJSON(res, 401, { error: "unauthorized" });
      }
      const state = url.searchParams.get("state") || "pending";
      const submissions = (await activeStore.list()).filter((entry) => entry.approvalState === state);
      return sendJSON(res, 200, submissions);
    }

    const approvalMatch = url.pathname.match(/^\/patterns\/([^/]+)\/(approve|reject)$/);
    if (req.method === "POST" && approvalMatch) {
      if (!isAuthorized(req)) {
        return sendJSON(res, 401, { error: "unauthorized" });
      }
      const [, id, action] = approvalMatch;
      const pattern = await activeStore.get(id);
      if (!pattern) {
        return sendJSON(res, 404, { error: "pattern_not_found" });
      }
      pattern.approvalState = action === "approve" ? "approved" : "rejected";
      pattern.source = action === "approve" ? "community" : pattern.source;
      pattern.updatedAt = new Date().toISOString();
      await activeStore.set(id, pattern);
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
  activeStore = memoryStore;
  return activeStore.reset();
}

export function setPatternStore(store) {
  activeStore = store;
}

function createDefaultStore() {
  if (process.env.KV_REST_API_URL && process.env.KV_REST_API_TOKEN) {
    return createVercelKVStore({
      url: process.env.KV_REST_API_URL,
      token: process.env.KV_REST_API_TOKEN
    });
  }
  return memoryStore;
}

function createVercelKVStore({ url, token }) {
  return {
    async list() {
      const result = await kvCommand(url, token, ["HGETALL", PATTERN_HASH_KEY]);
      if (!result) {
        return [];
      }
      if (Array.isArray(result)) {
        const values = [];
        for (let index = 1; index < result.length; index += 2) {
          values.push(parsePattern(result[index]));
        }
        return values.filter(Boolean);
      }
      if (typeof result === "object") {
        return Object.values(result).map(parsePattern).filter(Boolean);
      }
      return [];
    },
    async get(id) {
      return parsePattern(await kvCommand(url, token, ["HGET", PATTERN_HASH_KEY, id]));
    },
    async set(id, pattern) {
      await kvCommand(url, token, ["HSET", PATTERN_HASH_KEY, id, JSON.stringify(pattern)]);
    }
  };
}

async function kvCommand(url, token, command) {
  const response = await fetch(url, {
    method: "POST",
    headers: {
      Authorization: `Bearer ${token}`,
      "Content-Type": "application/json"
    },
    body: JSON.stringify(command)
  });
  if (!response.ok) {
    throw new Error("kv_request_failed");
  }
  const payload = await response.json();
  if (payload.error) {
    throw new Error("kv_command_failed");
  }
  return payload.result;
}

function parsePattern(value) {
  if (!value) {
    return null;
  }
  if (typeof value === "object") {
    return value;
  }
  return JSON.parse(value);
}

function normalizedURL(rawURL) {
  const url = new URL(rawURL, "http://localhost");
  if (url.pathname.startsWith("/api/patterns")) {
    url.pathname = url.pathname.replace(/^\/api\/patterns/, "/patterns");
  }
  return url;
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

function isAuthorized(req) {
  const token = process.env.ADMIN_TOKEN || process.env.PATTERN_ADMIN_TOKEN;
  if (!token) {
    return false;
  }
  const header = req.headers?.authorization || req.headers?.Authorization;
  return header === `Bearer ${token}`;
}

function sendJSON(res, status, body) {
  res.statusCode = status;
  res.setHeader?.("Content-Type", "application/json");
  res.end?.(JSON.stringify(body));
  return undefined;
}
