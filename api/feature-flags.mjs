import crypto from "node:crypto";

const WHITELIST_HASH_KEY = "budgetpal:ai-whitelist:v1";
const APPLE_KEYS_URL = "https://appleid.apple.com/auth/keys";

const memoryStore = {
  entries: new Map(),
  async list() {
    return [...this.entries.values()];
  },
  async get(id) {
    return this.entries.get(id) ?? null;
  },
  async set(id, entry) {
    this.entries.set(id, entry);
  },
  async delete(id) {
    this.entries.delete(id);
  },
  async reset() {
    this.entries.clear();
  }
};

let activeStore = createDefaultStore(WHITELIST_HASH_KEY);
let appleIdentityVerifier = verifyAppleIdentityToken;
let profileIdentityVerifier = verifySupabaseProfileToken;

export default async function handler(req, res) {
  const url = normalizedURL(req.url || "/feature-flags");

  try {
    if (req.method === "POST" && url.pathname === "/feature-flags") {
      const payload = await readJSON(req);
      const flags = await featureFlagsForIdentity(payload);
      return sendJSON(res, 200, flags);
    }

    if (url.pathname === "/admin/ai-whitelist") {
      if (!isAuthorized(req)) {
        return sendJSON(res, 401, { error: "unauthorized" });
      }
      if (req.method === "GET") {
        return sendJSON(res, 200, await activeStore.list());
      }
      if (req.method === "POST") {
        const payload = await readJSON(req);
        const entry = whitelistEntryFromPayload(payload);
        await activeStore.set(entry.id, entry);
        return sendJSON(res, 201, entry);
      }
    }

    const deleteMatch = url.pathname.match(/^\/admin\/ai-whitelist\/([^/]+)$/);
    if (req.method === "DELETE" && deleteMatch) {
      if (!isAuthorized(req)) {
        return sendJSON(res, 401, { error: "unauthorized" });
      }
      await activeStore.delete(deleteMatch[1]);
      return sendJSON(res, 200, { id: deleteMatch[1], deleted: true });
    }

    return sendJSON(res, 404, { error: "not_found" });
  } catch (error) {
    return sendJSON(res, 400, {
      error: "invalid_feature_flags_request",
      reason: error instanceof Error ? error.message : "unknown"
    });
  }
}

export async function requireAIBetaEntitlement(identityToken, feature) {
  const identity = typeof identityToken === "object" && identityToken !== null
    ? identityToken
    : { identityToken };
  const flags = await featureFlagsForIdentity(identity);
  if (!flags.aiBetaEnabled) {
    return false;
  }
  if (feature) {
    return flags[feature] === true;
  }
  return flags.aiParsingEnabled || flags.aiAssistEnabled;
}

export function resetAIBetaWhitelistStore() {
  activeStore = memoryStore;
  return activeStore.reset();
}

export function setAIBetaWhitelistStore(store) {
  activeStore = store;
}

export function setAppleIdentityVerifier(verifier) {
  appleIdentityVerifier = verifier;
}

export function setProfileIdentityVerifier(verifier) {
  profileIdentityVerifier = verifier;
}

async function featureFlagsForIdentity(identity) {
  const identityToken = cleanOptionalString(identity?.identityToken);
  const profileAccessToken = cleanOptionalString(identity?.profileAccessToken);
  if (!identityToken && !profileAccessToken) {
    return disabledFlags("missing_identity");
  }

  const verifiedIdentities = [];
  let appleFailure = null;
  let profileFailure = null;
  if (identityToken) {
    try {
      const appleIdentity = await appleIdentityVerifier(identityToken);
      verifiedIdentities.push({
        appleUserID: appleIdentity.sub,
        email: appleIdentity.email
      });
    } catch (error) {
      appleFailure = identityFailureReason(error);
    }
  }
  if (profileAccessToken) {
    try {
      verifiedIdentities.push(await profileIdentityVerifier(profileAccessToken));
    } catch {
      profileFailure = "invalid_profile_session";
    }
  }

  if (verifiedIdentities.length === 0) {
    return disabledFlags(profileFailure || appleFailure || "invalid_identity");
  }

  const entries = await activeStore.list();
  for (const identity of verifiedIdentities) {
    const emailHash = identity.email ? hashEmail(identity.email) : null;
    const entry = entries.find((candidate) => {
      if (!candidate.enabled) {
        return false;
      }
      return Boolean(
        (identity.appleUserID && candidate.appleUserID === identity.appleUserID) ||
        (emailHash && candidate.emailHash === emailHash)
      );
    });
    if (entry) {
      const features = new Set(entry.features || []);
      return {
        aiBetaEnabled: true,
        aiParsingEnabled: features.has("aiParsing"),
        aiAssistEnabled: features.has("aiAssist"),
        reason: "enabled"
      };
    }
  }
  return disabledFlags("not_whitelisted");
}

function disabledFlags(reason) {
  return {
    aiBetaEnabled: false,
    aiParsingEnabled: false,
    aiAssistEnabled: false,
    reason
  };
}

function identityFailureReason(error) {
  const allowedReasons = new Set([
    "invalid_jwt",
    "invalid_issuer",
    "invalid_audience",
    "expired_token",
    "apple_keys_unavailable",
    "apple_key_not_found",
    "invalid_signature"
  ]);
  return allowedReasons.has(error?.message) ? error.message : "invalid_identity";
}

function whitelistEntryFromPayload(payload) {
  if (!payload || typeof payload !== "object") {
    throw new Error("missing_payload");
  }
  const appleUserID = cleanOptionalString(payload.appleUserID);
  const emailHash = cleanOptionalString(payload.emailHash) || (payload.email ? hashEmail(payload.email) : null);
  if (!appleUserID && !emailHash) {
    throw new Error("missing_identifier");
  }
  const now = new Date().toISOString();
  const id = cleanOptionalString(payload.id) || appleUserID || emailHash;
  return {
    id,
    appleUserID,
    emailHash,
    features: allowedFeatures(payload.features),
    enabled: payload.enabled !== false,
    createdAt: payload.createdAt || now,
    updatedAt: now
  };
}

function allowedFeatures(features) {
  const allowed = new Set(["aiParsing", "aiAssist"]);
  const selected = Array.isArray(features) ? features.filter((feature) => allowed.has(feature)) : [];
  return selected.length > 0 ? [...new Set(selected)] : ["aiParsing", "aiAssist"];
}

function cleanOptionalString(value) {
  return typeof value === "string" && value.trim() ? value.trim() : null;
}

function hashEmail(email) {
  return crypto.createHash("sha256").update(String(email).trim().toLowerCase()).digest("hex");
}

async function verifyAppleIdentityToken(identityToken) {
  if (process.env.ALLOW_INSECURE_APPLE_TOKENS === "1") {
    return decodeUnsignedJWT(identityToken);
  }
  const [header, payload, signature] = identityToken.split(".");
  if (!header || !payload || !signature) {
    throw new Error("invalid_jwt");
  }
  const decodedHeader = JSON.parse(base64URLDecode(header).toString("utf8"));
  const decodedPayload = JSON.parse(base64URLDecode(payload).toString("utf8"));
  if (decodedPayload.iss !== "https://appleid.apple.com") {
    throw new Error("invalid_issuer");
  }
  const audience = process.env.APPLE_BUNDLE_ID || process.env.BUNDLE_ID;
  if (audience && decodedPayload.aud !== audience) {
    throw new Error("invalid_audience");
  }
  if (decodedPayload.exp && decodedPayload.exp * 1000 < Date.now()) {
    throw new Error("expired_token");
  }
  const key = await applePublicKey(decodedHeader.kid);
  const verifier = crypto.createVerify("RSA-SHA256");
  verifier.update(`${header}.${payload}`);
  verifier.end();
  if (!verifier.verify(key, base64URLDecode(signature))) {
    throw new Error("invalid_signature");
  }
  return decodedPayload;
}

async function verifySupabaseProfileToken(profileAccessToken) {
  const supabaseURL = process.env.SUPABASE_URL;
  const anonKey = process.env.SUPABASE_ANON_KEY;
  if (!supabaseURL || !anonKey) {
    throw new Error("missing_supabase_configuration");
  }
  const response = await fetch(`${supabaseURL}/auth/v1/user`, {
    headers: {
      apikey: anonKey,
      Authorization: `Bearer ${profileAccessToken}`
    }
  });
  if (!response.ok) {
    throw new Error("invalid_profile_session");
  }
  const user = await response.json();
  if (typeof user?.email !== "string" || !user.email.trim()) {
    throw new Error("invalid_profile_session");
  }
  return { email: user.email };
}

function decodeUnsignedJWT(identityToken) {
  const [, payload] = identityToken.split(".");
  if (!payload) {
    throw new Error("invalid_jwt");
  }
  return JSON.parse(base64URLDecode(payload).toString("utf8"));
}

async function applePublicKey(kid) {
  const response = await fetch(APPLE_KEYS_URL);
  if (!response.ok) {
    throw new Error("apple_keys_unavailable");
  }
  const body = await response.json();
  const jwk = body.keys?.find((key) => key.kid === kid);
  if (!jwk) {
    throw new Error("apple_key_not_found");
  }
  return crypto.createPublicKey({ key: jwk, format: "jwk" });
}

function createDefaultStore(hashKey) {
  if (process.env.KV_REST_API_URL && process.env.KV_REST_API_TOKEN) {
    return createVercelKVStore({
      url: process.env.KV_REST_API_URL,
      token: process.env.KV_REST_API_TOKEN,
      hashKey
    });
  }
  return memoryStore;
}

function createVercelKVStore({ url, token, hashKey }) {
  return {
    async list() {
      const result = await kvCommand(url, token, ["HGETALL", hashKey]);
      if (!result) {
        return [];
      }
      if (Array.isArray(result)) {
        const values = [];
        for (let index = 1; index < result.length; index += 2) {
          values.push(parseStored(result[index]));
        }
        return values.filter(Boolean);
      }
      return Object.values(result).map(parseStored).filter(Boolean);
    },
    async get(id) {
      return parseStored(await kvCommand(url, token, ["HGET", hashKey, id]));
    },
    async set(id, entry) {
      await kvCommand(url, token, ["HSET", hashKey, id, JSON.stringify(entry)]);
    },
    async delete(id) {
      await kvCommand(url, token, ["HDEL", hashKey, id]);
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

function parseStored(value) {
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
  url.pathname = url.pathname
    .replace(/^\/api\/feature-flags/, "/feature-flags")
    .replace(/^\/api\/admin\/ai-whitelist/, "/admin/ai-whitelist");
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
  return chunks.length > 0 ? JSON.parse(Buffer.concat(chunks).toString("utf8")) : {};
}

function isAuthorized(req) {
  const token = process.env.ADMIN_TOKEN;
  if (!token) {
    return false;
  }
  const header = req.headers?.authorization || req.headers?.Authorization;
  return header === `Bearer ${token}`;
}

function base64URLDecode(value) {
  return Buffer.from(value.replace(/-/g, "+").replace(/_/g, "/"), "base64");
}

function sendJSON(res, status, body) {
  res.statusCode = status;
  res.setHeader?.("Content-Type", "application/json");
  res.end?.(JSON.stringify(body));
  return undefined;
}
