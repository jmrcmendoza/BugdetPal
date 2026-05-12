import assert from "node:assert/strict";
import test from "node:test";
import aiAssist from "../api/ai-assist.mjs";

test("ai-assist rejects requests when OpenAI key is missing", async () => {
  const originalKey = process.env.OPENAI_API_KEY;
  delete process.env.OPENAI_API_KEY;

  const res = createResponse();
  await aiAssist(createRequest("recordDraft", recordDraftPayload()), res);

  assert.equal(res.statusCode, 500);
  assert.deepEqual(JSON.parse(res.body), { error: "missing_openai_api_key" });

  restoreEnv("OPENAI_API_KEY", originalKey);
});

test("ai-assist drafts records with strict schema", async () => {
  const originalKey = process.env.OPENAI_API_KEY;
  const originalFetch = globalThis.fetch;
  process.env.OPENAI_API_KEY = "test-key";

  globalThis.fetch = async (_url, init) => {
    const request = JSON.parse(init.body);
    assert.equal(request.text.format.name, "budgetpal_recordDraft");
    assert.equal(request.text.format.strict, true);
    assert.equal(request.text.format.schema.properties.kind.enum.includes("expense"), true);

    return Response.json({
      output: [{
        type: "message",
        content: [{
          type: "output_text",
          text: JSON.stringify({
            kind: "expense",
            name: "Groceries",
            amount: { amount: 850, currencyCode: "PHP" },
            date: "2026-05-10T00:00:00Z",
            categoryName: "Groceries",
            billAmountType: null,
            billSpendingTreatment: null,
            repeatsMonthly: false,
            confidenceReasons: ["amount_and_category_in_text"]
          })
        }]
      }]
    });
  };

  const res = createResponse();
  await aiAssist(createRequest("recordDraft", recordDraftPayload()), res);

  assert.equal(res.statusCode, 200);
  assert.deepEqual(JSON.parse(res.body), {
    kind: "expense",
    name: "Groceries",
    amount: { amount: 850, currencyCode: "PHP" },
    date: "2026-05-10T00:00:00Z",
    categoryName: "Groceries",
    billAmountType: null,
    billSpendingTreatment: null,
    repeatsMonthly: false,
    confidenceReasons: ["amount_and_category_in_text"]
  });

  globalThis.fetch = originalFetch;
  restoreEnv("OPENAI_API_KEY", originalKey);
});

test("ai-assist category suggestions must match provided categories", async () => {
  const originalKey = process.env.OPENAI_API_KEY;
  const originalFetch = globalThis.fetch;
  process.env.OPENAI_API_KEY = "test-key";

  globalThis.fetch = async () => Response.json({
    output: [{
      type: "message",
      content: [{
        type: "output_text",
        text: JSON.stringify({
          categoryName: "Restaurants",
          confidence: 0.92,
          reasons: ["merchant"]
        })
      }]
    }]
  });

  const res = createResponse();
  await aiAssist(createRequest("categorySuggestion", {
    expenseName: "Cafe",
    amount: { amount: 300, currencyCode: "PHP" },
    categoryNames: ["Groceries", "Transport"]
  }), res);

  assert.equal(res.statusCode, 200);
  assert.equal(JSON.parse(res.body).categoryName, null);

  globalThis.fetch = originalFetch;
  restoreEnv("OPENAI_API_KEY", originalKey);
});

test("ai-assist normalizes absurd bill draft years against createdAt", async () => {
  const originalKey = process.env.OPENAI_API_KEY;
  const originalFetch = globalThis.fetch;
  process.env.OPENAI_API_KEY = "test-key";

  globalThis.fetch = async (_url, init) => {
    const request = JSON.parse(init.body);
    const input = JSON.parse(request.input);
    assert.equal(input.createdAt, "2026-05-12T00:00:00.000Z");

    return Response.json({
      output: [{
        type: "message",
        content: [{
          type: "output_text",
          text: JSON.stringify({
            kind: "bill",
            name: "Credit Card",
            amount: { amount: 5000, currencyCode: "PHP" },
            date: "5420-01-05T00:00:00Z",
            categoryName: null,
            billAmountType: "variableEstimate",
            billSpendingTreatment: "expensesTrackedSeparately",
            repeatsMonthly: true,
            confidenceReasons: ["due_day_in_text"]
          })
        }]
      }]
    });
  };

  const res = createResponse();
  await aiAssist(createRequest("recordDraft", {
    ...recordDraftPayload(),
    text: "credit card due every 5th",
    preferredKind: "bill",
    createdAt: "2026-05-12T00:00:00.000Z"
  }), res);

  assert.equal(res.statusCode, 200);
  assert.equal(JSON.parse(res.body).date, null);

  globalThis.fetch = originalFetch;
  restoreEnv("OPENAI_API_KEY", originalKey);
});

test("ai-assist treats bill drafts with exact amounts as fixed", async () => {
  const originalKey = process.env.OPENAI_API_KEY;
  const originalFetch = globalThis.fetch;
  process.env.OPENAI_API_KEY = "test-key";

  globalThis.fetch = async () => Response.json({
    output: [{
      type: "message",
      content: [{
        type: "output_text",
        text: JSON.stringify({
          kind: "bill",
          name: "Internet",
          amount: { amount: 1799, currencyCode: "PHP" },
          date: "2026-05-20T00:00:00Z",
          categoryName: null,
          billAmountType: "variableEstimate",
          billSpendingTreatment: "expensesTrackedSeparately",
          repeatsMonthly: true,
          confidenceReasons: ["amount_in_text"]
        })
      }]
    }]
  });

  const res = createResponse();
  await aiAssist(createRequest("recordDraft", {
    ...recordDraftPayload(),
    text: "internet bill 1799 every month",
    preferredKind: "bill",
    createdAt: "2026-05-12T00:00:00.000Z"
  }), res);

  assert.equal(res.statusCode, 200);
  const body = JSON.parse(res.body);
  assert.equal(body.billAmountType, "fixed");
  assert.equal(body.billSpendingTreatment, "countsAsBill");

  globalThis.fetch = originalFetch;
  restoreEnv("OPENAI_API_KEY", originalKey);
});

function recordDraftPayload() {
  return {
    text: "groceries 850 today",
    preferredKind: "expense",
    currencyCode: "PHP",
    categoryNames: ["Groceries", "Transport"],
    createdAt: "2026-05-10T00:00:00Z"
  };
}

function createRequest(task, payload) {
  return {
    method: "POST",
    body: { task, payload }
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
