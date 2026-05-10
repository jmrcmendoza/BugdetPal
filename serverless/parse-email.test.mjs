import assert from "node:assert/strict";
import test from "node:test";
import parseEmail from "../api/parse-email.mjs";

test("parse-email rejects requests when the OpenAI key is missing", async () => {
  const originalKey = process.env.OPENAI_API_KEY;
  delete process.env.OPENAI_API_KEY;

  const res = createResponse();
  await parseEmail(createRequest(), res);

  assert.equal(res.statusCode, 500);
  assert.deepEqual(JSON.parse(res.body), { error: "missing_openai_api_key" });

  restoreEnv("OPENAI_API_KEY", originalKey);
});

test("parse-email calls Responses API and returns Swift-compatible JSON", async () => {
  const originalKey = process.env.OPENAI_API_KEY;
  const originalFetch = globalThis.fetch;
  process.env.OPENAI_API_KEY = "test-key";

  globalThis.fetch = async (_url, init) => {
    const request = JSON.parse(init.body);
    assert.equal(request.model, process.env.OPENAI_DEFAULT_MODEL || "gpt-5.4-mini");
    assert.equal(request.text.format.type, "json_schema");
    assert.equal(request.text.format.strict, true);

    return Response.json({
      output: [
        {
          type: "message",
          content: [
            {
              type: "output_text",
              text: JSON.stringify({
                kind: "expense",
                amount: { amount: 42.5, currencyCode: "USD" },
                occurredAt: "2026-05-10T12:00:00Z",
                dueDate: null,
                merchantOrPayee: "Market",
                categoryHint: "Groceries",
                paymentState: { state: "paid", paidOn: "2026-05-10T12:00:00Z" },
                billAmountType: null,
                billSpendingTreatment: null,
                confidence: { score: 0.82, reasons: ["amount", "merchant"] },
                evidenceReasons: ["receipt_like_email"]
              })
            }
          ]
        }
      ]
    });
  };

  const res = createResponse();
  await parseEmail(createRequest(), res);

  assert.equal(res.statusCode, 200);
  assert.deepEqual(JSON.parse(res.body), {
    kind: "expense",
    amount: { amount: 42.5, currencyCode: "USD" },
    occurredAt: "2026-05-10T12:00:00Z",
    dueDate: null,
    merchantOrPayee: "Market",
    categoryHint: "Groceries",
    paymentState: { paid: { on: "2026-05-10T12:00:00Z" } },
    billAmountType: null,
    billSpendingTreatment: null,
    confidence: { score: 0.82, reasons: ["amount", "merchant"] },
    evidenceReasons: ["receipt_like_email"]
  });

  globalThis.fetch = originalFetch;
  restoreEnv("OPENAI_API_KEY", originalKey);
});

function createRequest() {
  return {
    method: "POST",
    body: {
      source: {
        provider: "gmail",
        accountIdentifierHash: "hash",
        messageID: "message",
        internalDate: "2026-05-10T12:00:00Z"
      },
      senderDomain: "example.com",
      subjectExcerpt: "Receipt",
      snippetExcerpt: "Paid 42.50",
      bodyExcerpt: "Receipt from Market for USD 42.50.",
      deterministicKindHint: "expense",
      createdAt: "2026-05-10T12:00:00Z"
    }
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

function restoreEnv(key, value) {
  if (value === undefined) {
    delete process.env[key];
  } else {
    process.env[key] = value;
  }
}
