export function json(body: unknown, status = 200): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: {
      "Content-Type": "application/json"
    }
  });
}

export async function readJSON(request: Request): Promise<any> {
  const text = await request.text();
  return text.trim().length > 0 ? JSON.parse(text) : {};
}

export function normalizedPath(request: Request, functionName: string): string {
  const url = new URL(request.url);
  return url.pathname
    .replace(new RegExp(`^/functions/v1/${functionName}`), "")
    .replace(new RegExp(`^/${functionName}`), "") || "/";
}
