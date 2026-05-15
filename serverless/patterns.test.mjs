import assert from "node:assert/strict";
import { beforeEach, test } from "node:test";
import patterns, { resetPatternStore } from "../api/patterns.mjs";

beforeEach(() => {
  process.env.PATTERN_ADMIN_TOKEN = "test-admin-token";
  resetPatternStore();
});

test("pattern submissions validate sanitized content and default to pending", async () => {
  const res = createResponse();

  await patterns(createRequest("POST", "/patterns/submissions", validSubmission()), res);

  assert.equal(res.statusCode, 202);
  assert.equal(JSON.parse(res.body).approvalState, "pending");
});

test("fetch returns only approved patterns for provider and country", async () => {
  const submitted = await submit(validSubmission());
  await submit(validSubmission({
    pattern: {
      ...validSubmission().pattern,
      id: "usd-pattern",
      match: {
        ...validSubmission().pattern.match,
        countryCode: "US"
      }
    }
  }));
  await patterns(createRequest("POST", `/patterns/${submitted.id}/approve`, undefined, adminHeaders()), createResponse());

  const res = createResponse();
  await patterns(createRequest("GET", "/api/patterns?provider=gmail&country=PH"), res);

  assert.equal(res.statusCode, 200);
  assert.deepEqual(JSON.parse(res.body).map((pattern) => pattern.id), [submitted.id]);
});

test("admin approve and reject change distribution state", async () => {
  const approved = await submit(validSubmission());
  const rejected = await submit(validSubmission({
    pattern: {
      ...validSubmission().pattern,
      id: "reject-me"
    }
  }));

  const approveRes = createResponse();
  await patterns(createRequest("POST", `/patterns/${approved.id}/approve`, undefined, adminHeaders()), approveRes);
  const rejectRes = createResponse();
  await patterns(createRequest("POST", `/patterns/${rejected.id}/reject`, undefined, adminHeaders()), rejectRes);
  const fetchRes = createResponse();
  await patterns(createRequest("GET", "/patterns?provider=gmail&country=PH"), fetchRes);

  assert.equal(JSON.parse(approveRes.body).approvalState, "approved");
  assert.equal(JSON.parse(rejectRes.body).approvalState, "rejected");
  assert.deepEqual(JSON.parse(fetchRes.body).map((pattern) => pattern.id), [approved.id]);
});

test("admin submission list and decisions require bearer token", async () => {
  const submitted = await submit(validSubmission());
  const unauthorizedList = createResponse();
  await patterns(createRequest("GET", "/patterns/submissions?state=pending"), unauthorizedList);
  const unauthorizedApprove = createResponse();
  await patterns(createRequest("POST", `/patterns/${submitted.id}/approve`), unauthorizedApprove);

  const authorizedList = createResponse();
  await patterns(createRequest("GET", "/patterns/submissions?state=pending", undefined, adminHeaders()), authorizedList);

  assert.equal(unauthorizedList.statusCode, 401);
  assert.equal(unauthorizedApprove.statusCode, 401);
  assert.equal(authorizedList.statusCode, 200);
  assert.deepEqual(JSON.parse(authorizedList.body).map((pattern) => pattern.id), [submitted.id]);
});

test("submission validation rejects sensitive fields", async () => {
  for (const unsafe of [
    { match: { bodyKeywords: ["account number 12345678"] } },
    { extraction: { amountLabel: "Total: ₱42.50" } },
    { match: { senderDomain: "person@example.com" } }
  ]) {
    const res = createResponse();
    await patterns(createRequest("POST", "/patterns/submissions", validSubmission({
      pattern: mergePattern(validSubmission().pattern, unsafe)
    })), res);

    assert.equal(res.statusCode, 400);
    assert.equal(JSON.parse(res.body).error, "invalid_pattern");
  }
});

async function submit(submission) {
  const res = createResponse();
  await patterns(createRequest("POST", "/patterns/submissions", submission), res);
  assert.equal(res.statusCode, 202);
  return JSON.parse(res.body);
}

function validSubmission(overrides = {}) {
  const now = "2026-05-10T00:00:00.000Z";
  return {
    id: "submission-1",
    pattern: {
      id: "pattern-1",
      version: 1,
      match: {
        provider: "gmail",
        senderDomain: "utility.example",
        subjectKeywords: ["statement"],
        bodyKeywords: ["amount payable"],
        countryCode: "PH",
        currencyCode: "PHP"
      },
      extraction: {
        recordKind: "bill",
        amountLabel: "Amount payable",
        dateLabel: "Payment deadline",
        payeeFallback: "Utility Provider",
        categoryHint: "Utilities"
      },
      source: "userSubmitted",
      approvalState: "approved",
      confidence: 0.87,
      createdAt: now,
      updatedAt: now
    },
    submittedAt: now,
    ...overrides
  };
}

function mergePattern(pattern, overrides) {
  return {
    ...pattern,
    ...overrides,
    match: {
      ...pattern.match,
      ...overrides.match
    },
    extraction: {
      ...pattern.extraction,
      ...overrides.extraction
    }
  };
}

function adminHeaders() {
  return {
    authorization: "Bearer test-admin-token"
  };
}

function createRequest(method, url, body = undefined, headers = {}) {
  return {
    method,
    url,
    body,
    headers
  };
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
