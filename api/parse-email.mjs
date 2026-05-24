import { requireAIBetaEntitlement } from "./feature-flags.mjs";

const OPENAI_RESPONSES_URL = "https://api.openai.com/v1/responses";

const responseSchema = {
  type: "object",
  additionalProperties: false,
  required: [
    "kind",
    "amount",
    "occurredAt",
    "dueDate",
    "merchantOrPayee",
    "categoryHint",
    "paymentState",
    "billAmountType",
    "billSpendingTreatment",
    "transactionReference",
    "confidence",
    "evidenceReasons"
  ],
  properties: {
    kind: { type: "string", enum: ["expense", "bill"] },
    amount: {
      type: ["object", "null"],
      additionalProperties: false,
      required: ["amount", "currencyCode"],
      properties: {
        amount: { type: "number", exclusiveMinimum: 0 },
        currencyCode: { type: "string", minLength: 3, maxLength: 3 }
      }
    },
    occurredAt: { type: ["string", "null"], format: "date-time" },
    dueDate: { type: ["string", "null"], format: "date-time" },
    merchantOrPayee: { type: ["string", "null"], maxLength: 120 },
    categoryHint: { type: ["string", "null"], maxLength: 80 },
    paymentState: {
      type: ["object", "null"],
      additionalProperties: false,
      required: ["state", "paidOn"],
      properties: {
        state: { type: "string", enum: ["unpaid", "paid"] },
        paidOn: { type: ["string", "null"], format: "date-time" }
      }
    },
    billAmountType: { type: ["string", "null"], enum: ["fixed", "variableEstimate", null] },
    billSpendingTreatment: { type: ["string", "null"], enum: ["countsAsBill", "expensesTrackedSeparately", null] },
    transactionReference: { type: ["string", "null"], maxLength: 80 },
    confidence: {
      type: "object",
      additionalProperties: false,
      required: ["score", "reasons"],
      properties: {
        score: { type: "number", minimum: 0, maximum: 1 },
        reasons: {
          type: "array",
          maxItems: 8,
          items: { type: "string", maxLength: 120 }
        }
      }
    },
    evidenceReasons: {
      type: "array",
      maxItems: 8,
      items: { type: "string", maxLength: 120 }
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
  } catch {
    return sendJSON(res, 400, { error: "invalid_parse_email_request" });
  }

  if (!(await requireAIBetaEntitlement({
    identityToken: payload.identityToken,
    profileAccessToken: payload.profileAccessToken
  }, "aiParsingEnabled"))) {
    return sendJSON(res, 403, { error: "ai_beta_not_enabled" });
  }

  if (!process.env.OPENAI_API_KEY) {
    return sendJSON(res, 500, { error: "missing_openai_api_key" });
  }

  try {
    const parsed = await parseWithOpenAI(payload);
    return sendJSON(res, 200, normalizeForSwift(parsed, payload));
  } catch (error) {
    return sendJSON(res, 502, {
      error: "openai_parse_failed",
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
      instructions: [
        "Extract one proposed BudgetPal expense or bill from a minimized Gmail payload.",
        "This endpoint is only for watched merchants explicitly selected by the user, or user-created variable bills such as credit card statements.",
        "Use watchedMerchantContext as the merchant identity anchor when present.",
        "Use matchedBillContext as the bill identity anchor when present; if the email is not related to that bill, return kind bill with null amount and low confidence.",
        "Look carefully for an exact statement, invoice, balance, amount due, or total amount due before returning an amount.",
        "Food, grocery, marketplace, delivery, debit-card, cash, shopping receipts, and payment confirmations may become expenses only when the watchedMerchantContext allows expenses.",
        "Refunds and income emails must not become records.",
        "If no exact amount is present, set amount to null; the app will skip proposals without amounts.",
        "Set transactionReference to a sanitized order, receipt, invoice, transaction, or reference identifier when present. Do not include account, card, phone, or email values.",
        "Return only fields supported by the schema.",
        "Use null when the email does not provide a value.",
        "Do not invent exact dates, payees, or amounts.",
        "Clean merchantOrPayee to the business name only; remove email handles, angle-bracket contacts, and addresses.",
        "For expenses, set occurredAt and leave dueDate, paymentState, billAmountType, and billSpendingTreatment null.",
        "For bills, set dueDate when present, paymentState to unpaid unless the email clearly says paid, billAmountType to variableEstimate, and prefer billSpendingTreatment from matchedBillContext.",
        "Prefer lower confidence when fields are inferred or ambiguous."
      ].join(" "),
      input: JSON.stringify({
        senderDomain: payload.senderDomain ?? null,
        subjectExcerpt: payload.subjectExcerpt ?? null,
        snippetExcerpt: payload.snippetExcerpt ?? null,
        bodyExcerpt: payload.bodyExcerpt,
        deterministicKindHint: payload.deterministicKindHint ?? null,
        matchedBillContext: payload.matchedBillContext ?? null,
        watchedMerchantContext: payload.watchedMerchantContext ?? null,
        source: {
          provider: payload.source?.provider ?? null,
          messageID: payload.source?.messageID ?? null,
          internalDate: payload.source?.internalDate ?? null
        }
      }),
      text: {
        format: {
          type: "json_schema",
          name: "budgetpal_email_parse",
          strict: true,
          schema: responseSchema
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

function normalizeForSwift(parsed, payload) {
  if (!["expense", "bill"].includes(parsed.kind)) {
    throw new Error("unsupported_ai_result");
  }

  const confidence = parsed.confidence || {};
  if (typeof confidence.score !== "number" || confidence.score < 0 || confidence.score > 1) {
    throw new Error("invalid_confidence");
  }

  if (parsed.kind === "expense") {
    parsed.dueDate = null;
    parsed.paymentState = null;
    parsed.billAmountType = null;
    parsed.billSpendingTreatment = null;
  }
  const categoryNames = payload.watchedMerchantContext?.categoryNames || [];
  if (parsed.categoryHint && categoryNames.length > 0 && !categoryNames.includes(parsed.categoryHint)) {
    parsed.categoryHint = payload.watchedMerchantContext?.defaultCategoryName || null;
  }

  return {
    kind: parsed.kind,
    amount: parsed.amount,
    occurredAt: parsed.occurredAt,
    dueDate: parsed.dueDate,
    merchantOrPayee: parsed.merchantOrPayee,
    categoryHint: parsed.categoryHint,
    paymentState: encodeSwiftPaymentState(parsed.paymentState),
    billAmountType: parsed.billAmountType,
    billSpendingTreatment: parsed.billSpendingTreatment,
    transactionReference: sanitizeTransactionReference(parsed.transactionReference),
    confidence: {
      score: confidence.score,
      reasons: confidence.reasons || []
    },
    evidenceReasons: parsed.evidenceReasons || []
  };
}

function encodeSwiftPaymentState(paymentState) {
  if (!paymentState) {
    return null;
  }
  if (paymentState.state === "paid") {
    return { paid: { on: paymentState.paidOn } };
  }
  return { unpaid: {} };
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

function validatePayload(payload) {
  if (!payload || typeof payload !== "object") {
    throw new Error("missing_payload");
  }
  if (!payload.source || typeof payload.source !== "object") {
    throw new Error("missing_source");
  }
  if (
    (!payload.matchedBillContext || typeof payload.matchedBillContext !== "object") &&
    (!payload.watchedMerchantContext || typeof payload.watchedMerchantContext !== "object")
  ) {
    throw new Error("missing_parse_context");
  }
  if (typeof payload.bodyExcerpt !== "string" || payload.bodyExcerpt.trim().length === 0) {
    throw new Error("missing_body_excerpt");
  }
}

function sanitizeTransactionReference(value) {
  if (typeof value !== "string") {
    return null;
  }
  const cleaned = value.trim().toLowerCase().replace(/[^a-z0-9_-]/g, "").slice(0, 80);
  if (!cleaned || /(?:account|acct|card|email|phone)/i.test(value)) {
    return null;
  }
  return cleaned;
}

function sendJSON(res, status, body) {
  res.statusCode = status;
  res.setHeader?.("Content-Type", "application/json");
  res.end?.(JSON.stringify(body));
  return undefined;
}
