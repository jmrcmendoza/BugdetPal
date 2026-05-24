import { requireAIBetaEntitlement } from "./feature-flags.mjs";

const OPENAI_RESPONSES_URL = "https://api.openai.com/v1/responses";

const schemas = {
  recordDraft: {
    type: "object",
    additionalProperties: false,
    required: [
      "kind",
      "name",
      "amount",
      "date",
      "categoryName",
      "billAmountType",
      "billSpendingTreatment",
      "repeatsMonthly",
      "confidenceReasons"
    ],
    properties: {
      kind: { type: "string", enum: ["income", "bill", "expense"] },
      name: { type: ["string", "null"], maxLength: 120 },
      amount: moneySchema(),
      date: {
        type: ["string", "null"],
        format: "date-time",
        description: "Use an ISO timestamp anchored to createdAt. Return null when the user did not provide enough date detail."
      },
      categoryName: { type: ["string", "null"], maxLength: 80 },
      billAmountType: { type: ["string", "null"], enum: ["fixed", "variableEstimate", null] },
      billSpendingTreatment: { type: ["string", "null"], enum: ["countsAsBill", "expensesTrackedSeparately", null] },
      repeatsMonthly: { type: "boolean" },
      confidenceReasons: stringArraySchema(6)
    }
  },
  categorySuggestion: {
    type: "object",
    additionalProperties: false,
    required: ["categoryName", "confidence", "reasons"],
    properties: {
      categoryName: { type: ["string", "null"], maxLength: 80 },
      confidence: { type: "number", minimum: 0, maximum: 1 },
      reasons: stringArraySchema(6)
    }
  },
  recurringSuggestion: {
    type: "array",
    maxItems: 8,
    items: {
      type: "object",
      additionalProperties: false,
      required: ["sourceRecordIDs", "frequency", "summary"],
      properties: {
        sourceRecordIDs: {
          type: "array",
          maxItems: 12,
          items: { type: "string", format: "uuid" }
        },
        frequency: { type: ["string", "null"], enum: ["weekly", "biweekly", "monthly", "yearly", null] },
        summary: { type: "string", maxLength: 180 }
      }
    }
  },
  insightSummary: {
    type: "object",
    additionalProperties: false,
    required: ["text", "caveats"],
    properties: {
      text: { type: "string", maxLength: 700 },
      caveats: stringArraySchema(4)
    }
  }
};

export default async function handler(req, res) {
  if (req.method !== "POST") {
    return sendJSON(res, 405, { error: "method_not_allowed" });
  }

  let payload;
  try {
    payload = await readJSON(req);
    validatePayload(payload);
  } catch (error) {
    return sendJSON(res, 400, {
      error: "invalid_ai_assist_request",
      reason: error instanceof Error ? error.message : "unknown"
    });
  }

  if (!(await requireAIBetaEntitlement({
    identityToken: payload.payload?.identityToken,
    profileAccessToken: payload.payload?.profileAccessToken
  }, "aiAssistEnabled"))) {
    return sendJSON(res, 403, { error: "ai_beta_not_enabled" });
  }

  if (!process.env.OPENAI_API_KEY) {
    return sendJSON(res, 500, { error: "missing_openai_api_key" });
  }

  try {
    const parsed = await parseWithOpenAI(payload);
    return sendJSON(res, 200, normalize(payload.task, parsed, payload.payload));
  } catch (error) {
    return sendJSON(res, 502, {
      error: "openai_assist_failed",
      reason: error instanceof Error ? error.message : "unknown"
    });
  }
}

async function parseWithOpenAI(payload) {
  const models = [
    process.env.OPENAI_DEFAULT_MODEL || "gpt-5-mini",
    process.env.OPENAI_FALLBACK_MODEL || "gpt-5"
  ].filter((model, index, models) => model && models.indexOf(model) === index);

  let lastError;
  for (const model of models) {
    try {
      return await callResponsesAPI(model, payload);
    } catch (error) {
      lastError = error;
    }
  }
  throw lastError || new Error("no_model_configured");
}

async function callResponsesAPI(model, payload) {
  const response = await fetch(OPENAI_RESPONSES_URL, {
    method: "POST",
    headers: {
      "Authorization": `Bearer ${process.env.OPENAI_API_KEY}`,
      "Content-Type": "application/json"
    },
    body: JSON.stringify({
      model,
      store: false,
      instructions: instructionsFor(payload.task),
      input: JSON.stringify(minimizedInput(payload)),
      text: {
        format: {
          type: "json_schema",
          name: `budgetpal_${payload.task}`,
          strict: true,
          schema: schemas[payload.task]
        }
      }
    })
  });

  const body = await response.json().catch(() => null);
  if (!response.ok) {
    throw new Error(body?.error?.message || `openai_http_${response.status}`);
  }

  const outputText = extractOutputText(body);
  if (!outputText) {
    throw new Error("missing_structured_output");
  }
  try {
    return JSON.parse(outputText);
  } catch {
    throw new Error("invalid_structured_output");
  }
}

function instructionsFor(task) {
  const common = [
    "BudgetPal is a budgeting app. AI output is a draft, suggestion, or explanation only.",
    "Never say that BudgetPal provides tax, investment, credit, legal, or professional financial advice.",
    "Do not invent exact amounts, dates, categories, or recurrence when the input does not support them.",
    "Use only the provided trusted/user-entered data. Do not ask for bank passwords, PDF passwords, OAuth tokens, or account numbers."
  ];

  switch (task) {
    case "recordDraft":
      return common.concat([
        "Convert the user's short natural-language note into one draft income, bill, or expense.",
        "Respect preferredKind when provided. Choose categoryName only from the provided categoryNames.",
        "Use the provided currencyCode for amount.currencyCode unless the user explicitly names another supported currency.",
        "Use createdAt as today's date. When the user gives a month/day without a year, use the same year as createdAt.",
        "For bill due dates, do not return a date before the first day of createdAt's month unless the user explicitly describes a past record. If uncertain, return null.",
        "For bill drafts, set billAmountType to fixed whenever a specific amount is provided. Use variableEstimate only when no exact amount is provided or the user clearly says the amount varies."
      ]).join(" ");
    case "categorySuggestion":
      return common.concat([
        "Suggest at most one categoryName for this user-entered expense.",
        "categoryName must exactly match one of the provided categoryNames, or be null when uncertain."
      ]).join(" ");
    case "recurringSuggestion":
      return common.concat([
        "Detect possible recurring records only from trusted records.",
        "Return suggestions only when multiple records clearly share a cadence."
      ]).join(" ");
    case "insightSummary":
      return common.concat([
        "Explain the deterministic insight in plain language.",
        "Do not add new calculations or recommendations beyond the provided inputs.",
        "Make clear that records remain unchanged."
      ]).join(" ");
    default:
      throw new Error("unsupported_task");
  }
}

function minimizedInput(payload) {
  const input = payload.payload;
  if (payload.task === "recordDraft") {
    return {
      text: input.text,
      preferredKind: input.preferredKind ?? null,
      currencyCode: input.currencyCode,
      categoryNames: input.categoryNames || [],
      createdAt: input.createdAt || new Date().toISOString()
    };
  }
  if (payload.task === "categorySuggestion") {
    return {
      expenseName: input.expenseName,
      amount: input.amount || null,
      categoryNames: input.categoryNames || []
    };
  }
  if (payload.task === "recurringSuggestion") {
    return {
      records: (input.records || []).map((record) => ({
        id: record.id,
        kind: record.kind,
        name: record.name,
        amount: record.amount,
        date: record.date
      }))
    };
  }
  if (payload.task === "insightSummary") {
    return {
      title: input.title,
      summary: input.summary,
      explanation: input.explanation,
      calculationInputs: input.calculationInputs || [],
      sourceRecordNames: input.sourceRecordNames || []
    };
  }
  return input;
}

function normalize(task, parsed, input) {
  if (task === "recordDraft") {
    parsed = normalizeRecordDraftDate(parsed, input);
    parsed = normalizeRecordDraftBillAmountType(parsed);
    if (input.preferredKind && parsed.kind !== input.preferredKind) {
      parsed.kind = input.preferredKind;
    }
    if (parsed.categoryName && !(input.categoryNames || []).includes(parsed.categoryName)) {
      parsed.categoryName = null;
    }
    return parsed;
  }
  if (task === "categorySuggestion") {
    if (parsed.categoryName && !(input.categoryNames || []).includes(parsed.categoryName)) {
      parsed.categoryName = null;
      parsed.confidence = Math.min(parsed.confidence ?? 0, 0.25);
    }
    return parsed;
  }
  return parsed;
}

function normalizeRecordDraftBillAmountType(parsed) {
  if (parsed?.kind !== "bill") {
    return parsed;
  }
  if (parsed.amount) {
    parsed.billAmountType = "fixed";
    parsed.billSpendingTreatment = "countsAsBill";
  } else if (!parsed.billAmountType) {
    parsed.billAmountType = "variableEstimate";
  }
  return parsed;
}

function normalizeRecordDraftDate(parsed, input) {
  if (!parsed?.date) {
    return parsed;
  }

  const createdAt = new Date(input.createdAt || Date.now());
  const draftDate = new Date(parsed.date);
  if (Number.isNaN(createdAt.getTime()) || Number.isNaN(draftDate.getTime())) {
    parsed.date = null;
    return parsed;
  }

  const currentYear = createdAt.getUTCFullYear();
  const draftYear = draftDate.getUTCFullYear();
  if (Math.abs(draftYear - currentYear) > 1) {
    draftDate.setUTCFullYear(currentYear);
    parsed.date = draftDate.toISOString();
  }

  if ((input.preferredKind || parsed.kind) === "bill") {
    const monthStart = new Date(Date.UTC(currentYear, createdAt.getUTCMonth(), 1));
    const latest = new Date(Date.UTC(currentYear, createdAt.getUTCMonth() + 18, 1));
    const normalizedDate = new Date(parsed.date);
    if (normalizedDate < monthStart || normalizedDate > latest) {
      parsed.date = null;
    }
  }

  return parsed;
}

function validatePayload(payload) {
  if (!payload || typeof payload !== "object") {
    throw new Error("missing_payload");
  }
  if (!schemas[payload.task]) {
    throw new Error("unsupported_task");
  }
  if (!payload.payload || typeof payload.payload !== "object") {
    throw new Error("missing_task_payload");
  }
  if (payload.task === "recordDraft" && typeof payload.payload.text !== "string") {
    throw new Error("missing_record_text");
  }
  if (payload.task === "categorySuggestion" && typeof payload.payload.expenseName !== "string") {
    throw new Error("missing_expense_name");
  }
}

function moneySchema() {
  return {
    type: ["object", "null"],
    additionalProperties: false,
    required: ["amount", "currencyCode"],
    properties: {
      amount: { type: "number", exclusiveMinimum: 0 },
      currencyCode: { type: "string", minLength: 3, maxLength: 3 }
    }
  };
}

function stringArraySchema(maxItems) {
  return {
    type: "array",
    maxItems,
    items: { type: "string", maxLength: 160 }
  };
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

function extractOutputText(body) {
  if (typeof body?.output_text === "string") {
    return body.output_text;
  }

  for (const item of body?.output || []) {
    if (item.type !== "message") {
      continue;
    }
    for (const content of item.content || []) {
      if (content.type === "output_text" && typeof content.text === "string") {
        return content.text;
      }
    }
  }
  return null;
}

function sendJSON(res, status, body) {
  res.statusCode = status;
  res.setHeader?.("Content-Type", "application/json");
  res.end?.(JSON.stringify(body));
  return undefined;
}
