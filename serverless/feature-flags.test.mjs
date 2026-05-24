import assert from "node:assert/strict";
import { beforeEach, test } from "node:test";
import featureFlags, {
  resetAIBetaWhitelistStore,
  setAppleIdentityVerifier,
  setProfileIdentityVerifier
} from "../api/feature-flags.mjs";

beforeEach(() => {
  process.env.ADMIN_TOKEN = "test-admin-token";
  resetAIBetaWhitelistStore();
  setAppleIdentityVerifier(async (token) => {
    if (token === "apple-token") {
      return { sub: "apple-user", email: "tester@example.com" };
    }
    if (token === "email-token") {
      return { sub: "other-user", email: "emailmatch@example.com" };
    }
    throw new Error("invalid_token");
  });
  setProfileIdentityVerifier(async (token) => {
    if (token === "profile-token") {
      return { email: "profile@example.com" };
    }
    throw new Error("invalid_profile_session");
  });
});

test("feature flags disable AI without valid identity", async () => {
  const missing = createResponse();
  await featureFlags(createRequest("POST", "/feature-flags", {}), missing);
  const invalid = createResponse();
  await featureFlags(createRequest("POST", "/feature-flags", { identityToken: "bad-token" }), invalid);

  assert.equal(missing.statusCode, 200);
  assert.equal(JSON.parse(missing.body).aiBetaEnabled, false);
  assert.equal(JSON.parse(invalid.body).reason, "invalid_identity");
});

test("feature flags expose bounded identity failure reasons", async () => {
  setAppleIdentityVerifier(async () => {
    throw new Error("invalid_audience");
  });

  const res = createResponse();
  await featureFlags(createRequest("POST", "/feature-flags", { identityToken: "wrong-audience" }), res);

  assert.equal(res.statusCode, 200);
  assert.equal(JSON.parse(res.body).reason, "invalid_audience");
});

test("feature flags enable AI for apple user ID whitelist", async () => {
  await addWhitelist({ appleUserID: "apple-user", features: ["aiParsing", "aiAssist"] });

  const res = createResponse();
  await featureFlags(createRequest("POST", "/api/feature-flags", { identityToken: "apple-token" }), res);

  assert.equal(res.statusCode, 200);
  assert.deepEqual(JSON.parse(res.body), {
    aiBetaEnabled: true,
    aiParsingEnabled: true,
    aiAssistEnabled: true,
    reason: "enabled"
  });
});

test("feature flags enable AI for email hash whitelist", async () => {
  await addWhitelist({ email: "emailmatch@example.com", features: ["aiAssist"] });

  const res = createResponse();
  await featureFlags(createRequest("POST", "/feature-flags", { identityToken: "email-token" }), res);

  const body = JSON.parse(res.body);
  assert.equal(body.aiBetaEnabled, true);
  assert.equal(body.aiParsingEnabled, false);
  assert.equal(body.aiAssistEnabled, true);
});

test("feature flags enable AI for Supabase profile email hash whitelist", async () => {
  await addWhitelist({ email: "profile@example.com", features: ["aiParsing", "aiAssist"] });

  const res = createResponse();
  await featureFlags(createRequest("POST", "/feature-flags", { profileAccessToken: "profile-token" }), res);

  assert.equal(res.statusCode, 200);
  assert.deepEqual(JSON.parse(res.body), {
    aiBetaEnabled: true,
    aiParsingEnabled: true,
    aiAssistEnabled: true,
    reason: "enabled"
  });
});

test("feature flags reject invalid Supabase profile sessions", async () => {
  await addWhitelist({ email: "profile@example.com", features: ["aiParsing", "aiAssist"] });

  const res = createResponse();
  await featureFlags(createRequest("POST", "/feature-flags", { profileAccessToken: "bad-profile-token" }), res);

  assert.equal(res.statusCode, 200);
  assert.deepEqual(JSON.parse(res.body), {
    aiBetaEnabled: false,
    aiParsingEnabled: false,
    aiAssistEnabled: false,
    reason: "invalid_profile_session"
  });
});

test("feature flags allow Apple Sign-In when profile token is invalid", async () => {
  await addWhitelist({ appleUserID: "apple-user", features: ["aiAssist"] });

  const res = createResponse();
  await featureFlags(createRequest("POST", "/feature-flags", {
    identityToken: "apple-token",
    profileAccessToken: "bad-profile-token"
  }), res);

  assert.equal(JSON.parse(res.body).aiBetaEnabled, true);
  assert.equal(JSON.parse(res.body).aiAssistEnabled, true);
});

test("disabled whitelist entry does not enable AI", async () => {
  await addWhitelist({ appleUserID: "apple-user", enabled: false });

  const res = createResponse();
  await featureFlags(createRequest("POST", "/feature-flags", { identityToken: "apple-token" }), res);

  assert.equal(JSON.parse(res.body).aiBetaEnabled, false);
});

test("admin whitelist list add and delete require token", async () => {
  const unauthorized = createResponse();
  await featureFlags(createRequest("GET", "/admin/ai-whitelist"), unauthorized);
  const added = await addWhitelist({ id: "entry-1", appleUserID: "apple-user" });
  const list = createResponse();
  await featureFlags(createRequest("GET", "/api/admin/ai-whitelist", undefined, adminHeaders()), list);
  const deleted = createResponse();
  await featureFlags(createRequest("DELETE", "/admin/ai-whitelist/entry-1", undefined, adminHeaders()), deleted);

  assert.equal(unauthorized.statusCode, 401);
  assert.equal(added.id, "entry-1");
  assert.deepEqual(JSON.parse(list.body).map((entry) => entry.id), ["entry-1"]);
  assert.equal(JSON.parse(deleted.body).deleted, true);
});

async function addWhitelist(body) {
  const res = createResponse();
  await featureFlags(createRequest("POST", "/admin/ai-whitelist", body, adminHeaders()), res);
  assert.equal(res.statusCode, 201);
  return JSON.parse(res.body);
}

function adminHeaders() {
  return { authorization: "Bearer test-admin-token" };
}

function createRequest(method, url, body = undefined, headers = {}) {
  return { method, url, body, headers };
}

function createResponse() {
  return {
    statusCode: 200,
    headers: {},
    body: "",
    setHeader(key, value) {
      this.headers[key] = value;
    },
    end(body) {
      this.body = body;
    }
  };
}
