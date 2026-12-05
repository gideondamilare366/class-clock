import { Client } from "pg";

export type TenantContext = {
  /** Identity from a verified server-side session. Never accept this from request JSON. */
  userId: string;
  /** Institution selected and validated against the user's active membership. */
  institutionId: string;
};

export type TenantOperation<T> = (client: Client) => Promise<T>;

function assertTenantContext(context: TenantContext): void {
  if (!context.userId.trim() || !context.institutionId.trim()) {
    throw new Error("A verified user and institution context are required.");
  }
}

/**
 * Runs work in one short PostgreSQL transaction with transaction-local RLS context.
 * Hyperdrive uses transaction pooling, so do not use session-level SET commands here.
 */
export async function withTenantTransaction<T>(
  client: Client,
  context: TenantContext,
  operation: TenantOperation<T>,
): Promise<T> {
  assertTenantContext(context);

  await client.query("BEGIN");

  try {
    await client.query(
      "SELECT set_config('app.user_id', $1, true), set_config('app.institution_id', $2, true)",
      [context.userId, context.institutionId],
    );

    const result = await operation(client);
    await client.query("COMMIT");
    return result;
  } catch (error) {
    try {
      await client.query("ROLLBACK");
    } catch (rollbackError) {
      throw new AggregateError(
        [error, rollbackError],
        "The database operation failed and its transaction could not be rolled back.",
      );
    }

    throw error;
  }
}

/**
 * Creates one node-postgres Client per Worker invocation. Hyperdrive owns the
 * underlying origin pool. Pass only a Hyperdrive connection string here.
 */
export async function withHyperdriveTransaction<T>(
  connectionString: string,
  context: TenantContext,
  operation: TenantOperation<T>,
): Promise<T> {
  if (!connectionString.trim()) {
    throw new Error("A Hyperdrive connection string is required.");
  }

  const client = new Client({ connectionString });
  let connected = false;

  try {
    await client.connect();
    connected = true;
    return await withTenantTransaction(client, context, operation);
  } finally {
    if (connected) {
      await client.end();
    }
  }
}
