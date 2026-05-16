import http from "node:http";
import parseEmail from "../api/parse-email.mjs";
import aiAssist from "../api/ai-assist.mjs";
import patterns from "../api/patterns.mjs";
import featureFlags from "../api/feature-flags.mjs";

const port = Number(process.env.PORT || 8787);

const server = http.createServer(async (req, res) => {
  if (req.url === "/parse-email") {
    await parseEmail(req, res);
    return;
  }
  if (req.url === "/ai-assist") {
    await aiAssist(req, res);
    return;
  }
  if (req.url?.startsWith("/patterns")) {
    await patterns(req, res);
    return;
  }
  if (req.url?.startsWith("/feature-flags") || req.url?.startsWith("/admin/ai-whitelist")) {
    await featureFlags(req, res);
    return;
  }
  {
    res.statusCode = 404;
    res.end(JSON.stringify({ error: "not_found" }));
    return;
  }
});

server.listen(port, () => {
  console.log(`BudgetPal AI endpoints listening on http://localhost:${port}`);
});
