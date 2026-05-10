import http from "node:http";
import parseEmail from "../api/parse-email.mjs";

const port = Number(process.env.PORT || 8787);

const server = http.createServer(async (req, res) => {
  if (req.url !== "/parse-email") {
    res.statusCode = 404;
    res.end(JSON.stringify({ error: "not_found" }));
    return;
  }

  await parseEmail(req, res);
});

server.listen(port, () => {
  console.log(`BudgetPal parse-email endpoint listening on http://localhost:${port}/parse-email`);
});
