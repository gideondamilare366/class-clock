import { afterAll, beforeAll, describe, expect, it } from "vitest";
import { Client } from "pg";
import { withHyperdriveTransaction, withTenantTransaction } from "./tenant-transaction";

const databaseUrl = process.env.TEST_DATABASE_URL;

describe.runIf(Boolean(databaseUrl))("tenant transaction context", () => {
  const client = new Client({ connectionString: databaseUrl ?? "" });

  beforeAll(async () => {
    await client.connect();
  });

  afterAll(async () => {
    await client.end();
  });

  it("sets actor and institution context only for the active transaction", async () => {
    const result = await withTenantTransaction(
      client,
      { userId: "student-a", institutionId: "inst-a" },
      async (transactionClient) => {
        const response = await transactionClient.query(
          "SELECT app.current_user_id() AS user_id, app.current_institution_id() AS institution_id",
        );
        return response.rows[0];
      },
    );

    expect(result).toEqual({
      user_id: "student-a",
      institution_id: "inst-a",
    });

    const afterCommit = await client.query(
      "SELECT app.current_user_id() AS user_id, app.current_institution_id() AS institution_id",
    );

    expect(afterCommit.rows[0]).toEqual({
      user_id: null,
      institution_id: null,
    });
  });

  it("clears tenant context after a failed operation", async () => {
    await expect(
      withTenantTransaction(
        client,
        { userId: "student-a", institutionId: "inst-a" },
        async () => {
          throw new Error("intentional test failure");
        },
      ),
    ).rejects.toThrow("intentional test failure");

    const afterRollback = await client.query(
      "SELECT app.current_user_id() AS user_id, app.current_institution_id() AS institution_id",
    );

    expect(afterRollback.rows[0]).toEqual({
      user_id: null,
      institution_id: null,
    });
  });

  it("does not leak one tenant context into the next transaction", async () => {
    const first = await withTenantTransaction(
      client,
      { userId: "student-a", institutionId: "inst-a" },
      async (transactionClient) => {
        const result = await transactionClient.query(
          "SELECT app.current_user_id() AS user_id, app.current_institution_id() AS institution_id",
        );
        return result.rows[0];
      },
    );

    const second = await withTenantTransaction(
      client,
      { userId: "student-b", institutionId: "inst-b" },
      async (transactionClient) => {
        const result = await transactionClient.query(
          "SELECT app.current_user_id() AS user_id, app.current_institution_id() AS institution_id",
        );
        return result.rows[0];
      },
    );

    expect(first).toEqual({ user_id: "student-a", institution_id: "inst-a" });
    expect(second).toEqual({ user_id: "student-b", institution_id: "inst-b" });
  });


  it("opens a short-lived PostgreSQL client for a Hyperdrive-style connection string", async () => {
    const result = await withHyperdriveTransaction(
      databaseUrl ?? "",
      { userId: "student-a", institutionId: "inst-a" },
      async (transactionClient) => {
        const response = await transactionClient.query(
          "SELECT app.current_user_id() AS user_id, app.current_institution_id() AS institution_id",
        );
        return response.rows[0];
      },
    );

    expect(result).toEqual({
      user_id: "student-a",
      institution_id: "inst-a",
    });
  });

  it("rejects an empty Hyperdrive connection string", async () => {
    await expect(
      withHyperdriveTransaction(
        " ",
        { userId: "student-a", institutionId: "inst-a" },
        async () => "unreachable",
      ),
    ).rejects.toThrow("A Hyperdrive connection string is required.");
  });

  it("rejects missing context before opening a transaction", async () => {
    await expect(
      withTenantTransaction(client, { userId: " ", institutionId: "inst-a" }, async () => "unreachable"),
    ).rejects.toThrow("A verified user and institution context are required.");
  });
});
