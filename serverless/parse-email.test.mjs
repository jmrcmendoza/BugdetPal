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
                kind: "bill",
                amount: { amount: 1420.5, currencyCode: "PHP" },
                occurredAt: null,
                dueDate: "2026-05-20T00:00:00Z",
                merchantOrPayee: "BPI Credit Card",
                categoryHint: "Credit Card",
                paymentState: { state: "unpaid", paidOn: null },
                billAmountType: "variableEstimate",
                billSpendingTreatment: "expensesTrackedSeparately",
                confidence: { score: 0.82, reasons: ["amount", "merchant"] },
                evidenceReasons: ["statement_like_email"]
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
    kind: "bill",
    amount: { amount: 1420.5, currencyCode: "PHP" },
    occurredAt: null,
    dueDate: "2026-05-20T00:00:00Z",
    merchantOrPayee: "BPI Credit Card",
    categoryHint: "Credit Card",
    paymentState: { unpaid: {} },
    billAmountType: "variableEstimate",
    billSpendingTreatment: "expensesTrackedSeparately",
    confidence: { score: 0.82, reasons: ["amount", "merchant"] },
    evidenceReasons: ["statement_like_email"]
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
      subjectExcerpt: "BPI Credit Card statement",
      snippetExcerpt: "Statement available",
      bodyExcerpt: "Your BPI Credit Card statement balance is PHP 1,420.50.",
      deterministicKindHint: "bill",
      matchedBillContext: {
        billID: "A8DC8CA7-4437-407F-B7D9-3E8F5B35DCEB",
        name: "BPI Credit Card",
        currencyCode: "PHP",
        spendingTreatment: "expensesTrackedSeparately"
      },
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
