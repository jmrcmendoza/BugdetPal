export async function deleteAccountResponse(request, dependencies) {
  if (request.method !== "POST") {
    return jsonResponse(405, { error: "method_not_allowed" });
  }

  const authorization = request.headers.get("authorization") || "";
  const token = authorization.startsWith("Bearer ") ? authorization.slice("Bearer ".length).trim() : "";
  if (!token) {
    return jsonResponse(401, { error: "unauthorized" });
  }

  const { userClient, adminClient } = dependencies;
  const { data, error } = await userClient.auth.getUser(token);
  const user = data?.user;
  if (error || !user?.id) {
    return jsonResponse(401, { error: "unauthorized" });
  }

  for (const table of ["sync_records", "sync_tombstones", "profile_devices"]) {
    const { error: deleteError } = await adminClient
      .from(table)
      .delete()
      .eq("user_id", user.id);
    if (deleteError) {
      return jsonResponse(500, { error: "delete_failed", table });
    }
  }

  const { error: userDeleteError } = await adminClient.auth.admin.deleteUser(user.id);
  if (userDeleteError) {
    return jsonResponse(500, { error: "auth_delete_failed" });
  }

  return jsonResponse(200, { deleted: true });
}

function jsonResponse(status, body) {
  return new Response(JSON.stringify(body), {
    status,
    headers: { "content-type": "application/json" }
  });
}
