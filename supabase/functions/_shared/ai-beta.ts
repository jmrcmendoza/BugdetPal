const APPLE_KEYS_URL = "https://appleid.apple.com/auth/keys";

type WhitelistEntry = {
  id?: string;
  appleUserID?: string | null;
  emailHash?: string | null;
  features?: string[];
  enabled?: boolean;
};

type AppleIdentity = {
  sub?: string;
  email?: string;
  iss?: string;
  aud?: string;
  exp?: number;
};

type VerifiedIdentity = {
  appleUserID?: string;
  email?: string;
};

type EntitlementIdentity = {
  identityToken?: string;
  profileAccessToken?: string;
};

export type AIBetaFeatureFlags = {
  aiBetaEnabled: boolean;
  aiParsingEnabled: boolean;
  aiAssistEnabled: boolean;
  reason: string;
};

export async function requireAIBetaEntitlement(identity: EntitlementIdentity, feature?: "aiParsingEnabled" | "aiAssistEnabled"): Promise<boolean> {
  const flags = await featureFlagsForIdentity(identity);
  if (!flags.aiBetaEnabled) {
    return false;
  }
  return feature ? flags[feature] === true : flags.aiParsingEnabled || flags.aiAssistEnabled;
}

export async function featureFlagsForIdentity(identity: EntitlementIdentity): Promise<AIBetaFeatureFlags> {
  const identityToken = cleanOptionalString(identity.identityToken);
  const profileAccessToken = cleanOptionalString(identity.profileAccessToken);
  if (!identityToken && !profileAccessToken) {
    return disabledFlags("missing_identity");
  }

  const verifiedIdentities: VerifiedIdentity[] = [];
  let appleFailure: string | null = null;
  let profileFailure: string | null = null;

  if (identityToken) {
    try {
      const appleIdentity = await verifyAppleIdentityToken(identityToken);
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
      verifiedIdentities.push(await verifySupabaseProfileToken(profileAccessToken));
    } catch {
      profileFailure = "invalid_profile_session";
    }
  }

  if (verifiedIdentities.length === 0) {
    return disabledFlags(profileFailure || appleFailure || "invalid_identity");
  }

  const entries = whitelistEntries();
  for (const verified of verifiedIdentities) {
    const emailHash = verified.email ? await hashEmail(verified.email) : null;
    const entry = entries.find((candidate) => {
      if (candidate.enabled === false) {
        return false;
      }
      return Boolean(
        (verified.appleUserID && candidate.appleUserID === verified.appleUserID) ||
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

function whitelistEntries(): WhitelistEntry[] {
  const raw = Deno.env.get("AI_BETA_WHITELIST_JSON") || "[]";
  try {
    const parsed = JSON.parse(raw);
    return Array.isArray(parsed) ? parsed : [];
  } catch {
    return [];
  }
}

function disabledFlags(reason: string): AIBetaFeatureFlags {
  return {
    aiBetaEnabled: false,
    aiParsingEnabled: false,
    aiAssistEnabled: false,
    reason
  };
}

function identityFailureReason(error: unknown): string {
  const message = error instanceof Error ? error.message : "";
  const allowedReasons = new Set([
    "invalid_jwt",
    "invalid_issuer",
    "invalid_audience",
    "expired_token",
    "apple_keys_unavailable",
    "apple_key_not_found",
    "invalid_signature"
  ]);
  return allowedReasons.has(message) ? message : "invalid_identity";
}

async function verifySupabaseProfileToken(profileAccessToken: string): Promise<VerifiedIdentity> {
  const supabaseURL = Deno.env.get("SUPABASE_URL");
  const anonKey = Deno.env.get("SUPABASE_ANON_KEY");
  if (!supabaseURL || !anonKey) {
    throw new Error("missing_supabase_configuration");
  }

  const response = await fetch(`${supabaseURL}/auth/v1/user`, {
    headers: {
      "apikey": anonKey,
      "Authorization": `Bearer ${profileAccessToken}`
    }
  });
  if (!response.ok) {
    throw new Error("invalid_profile_session");
  }
  const user = await response.json();
  if (typeof user?.email !== "string" || user.email.trim().length === 0) {
    throw new Error("invalid_profile_session");
  }
  return { email: user.email };
}

function cleanOptionalString(value: unknown): string | undefined {
  return typeof value === "string" && value.trim().length > 0 ? value.trim() : undefined;
}

async function verifyAppleIdentityToken(identityToken: string): Promise<AppleIdentity> {
  if (Deno.env.get("ALLOW_INSECURE_APPLE_TOKENS") === "1") {
    return decodeUnsignedJWT(identityToken);
  }

  const [headerValue, payloadValue, signatureValue] = identityToken.split(".");
  if (!headerValue || !payloadValue || !signatureValue) {
    throw new Error("invalid_jwt");
  }

  const header = JSON.parse(textFromBase64URL(headerValue));
  const payload = JSON.parse(textFromBase64URL(payloadValue));
  if (payload.iss !== "https://appleid.apple.com") {
    throw new Error("invalid_issuer");
  }
  const audience = Deno.env.get("APPLE_BUNDLE_ID") || Deno.env.get("BUNDLE_ID");
  if (audience && payload.aud !== audience) {
    throw new Error("invalid_audience");
  }
  if (payload.exp && payload.exp * 1000 < Date.now()) {
    throw new Error("expired_token");
  }

  const jwk = await applePublicJWK(header.kid);
  const key = await crypto.subtle.importKey(
    "jwk",
    jwk,
    { name: "RSASSA-PKCS1-v1_5", hash: "SHA-256" },
    false,
    ["verify"]
  );
  const valid = await crypto.subtle.verify(
    "RSASSA-PKCS1-v1_5",
    key,
    base64URLBytes(signatureValue),
    new TextEncoder().encode(`${headerValue}.${payloadValue}`)
  );
  if (!valid) {
    throw new Error("invalid_signature");
  }
  return payload;
}

function decodeUnsignedJWT(identityToken: string): AppleIdentity {
  const [, payload] = identityToken.split(".");
  if (!payload) {
    throw new Error("invalid_jwt");
  }
  return JSON.parse(textFromBase64URL(payload));
}

async function applePublicJWK(kid: string): Promise<JsonWebKey> {
  const response = await fetch(APPLE_KEYS_URL);
  if (!response.ok) {
    throw new Error("apple_keys_unavailable");
  }
  const body = await response.json();
  const jwk = body.keys?.find((key: JsonWebKey & { kid?: string }) => key.kid === kid);
  if (!jwk) {
    throw new Error("apple_key_not_found");
  }
  return jwk;
}

async function hashEmail(email: string): Promise<string> {
  const data = new TextEncoder().encode(email.trim().toLowerCase());
  const digest = await crypto.subtle.digest("SHA-256", data);
  return [...new Uint8Array(digest)].map((byte) => byte.toString(16).padStart(2, "0")).join("");
}

function textFromBase64URL(value: string): string {
  return new TextDecoder().decode(base64URLBytes(value));
}

function base64URLBytes(value: string): Uint8Array {
  const normalized = value.replace(/-/g, "+").replace(/_/g, "/");
  const padded = normalized.padEnd(normalized.length + ((4 - normalized.length % 4) % 4), "=");
  return Uint8Array.from(atob(padded), (char) => char.charCodeAt(0));
}
