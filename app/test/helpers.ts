import { randomUUID } from "node:crypto";
import pg from "pg";
import { createPool } from "../src/db.ts";
import { migrate } from "../src/migrate.ts";

const BASE_URL = process.env.DATABASE_URL ?? "postgres://app:local-only@localhost:5433/app";

/** Creates a temporary database, so tests never touch your development data. */
export async function createTestDatabase() {
  const name = `test_${randomUUID().replaceAll("-", "")}`;
  await admin(`CREATE DATABASE ${name}`);

  const url = new URL(BASE_URL);
  url.pathname = `/${name}`;
  const pool = createPool({ databaseUrl: url.href, databaseCaFile: undefined });
  await migrate(pool);

  return {
    pool,
    async drop() {
      await pool.end();
      await admin(`DROP DATABASE ${name} WITH (FORCE)`);
    },
  };
}

async function admin(sql: string): Promise<void> {
  const client = new pg.Client({ connectionString: BASE_URL });
  await client.connect();
  try {
    await client.query(sql);
  } finally {
    await client.end();
  }
}
