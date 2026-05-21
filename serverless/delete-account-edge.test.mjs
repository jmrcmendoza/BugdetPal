import assert from "node:assert/strict";
import test from "node:test";
import { deleteAccountResponse } from "../supabase/functions/delete-account/core.mjs";

test("delete account rejects missing bearer token", async () => {
  const response = await deleteAccountResponse(new Request("https://example.test", { method: "POST" }), {});

  assert.equal(response.status, 401);
  assert.deepEqual(await response.json(), { error: "unauthorized" });
});

test("delete account rejects invalid bearer token", async () => {
  const response = await deleteAccountResponse(
    new Request("https://example.test", {
      method: "POST",
      headers: { authorization: "Bearer bad-token" }
    }),
    {
      userClient: {
        auth: {
          getUser: async () => ({ data: null, error: new Error("invalid") })
        }
      }
    }
  );

  assert.equal(response.status, 401);
});

test("delete account removes only caller-owned rows before deleting auth user", async () => {
  const deletedTables = [];
  const adminClient = {
    from(table) {
      return {
        delete() {
          return {
            async eq(column, value) {
              deletedTables.push({ table, column, value });
              return { error: null };
            }
          };
        }
      };
    },
    auth: {
      admin: {
        async deleteUser(id) {
          deletedTables.push({ table: "auth.users", id });
          return { error: null };
        }
      }
    }
  };

  const response = await deleteAccountResponse(
    new Request("https://example.test", {
      method: "POST",
      headers: { authorization: "Bearer valid-token" }
    }),
    {
      userClient: {
        auth: {
          getUser: async (token) => ({ data: { user: { id: token === "valid-token" ? "user-1" : null } }, error: null })
        }
      },
      adminClient
    }
  );

  assert.equal(response.status, 200);
  assert.deepEqual(await response.json(), { deleted: true });
  assert.deepEqual(deletedTables, [
    { table: "sync_records", column: "user_id", value: "user-1" },
    { table: "sync_tombstones", column: "user_id", value: "user-1" },
    { table: "profile_devices", column: "user_id", value: "user-1" },
    { table: "auth.users", id: "user-1" }
  ]);
});
