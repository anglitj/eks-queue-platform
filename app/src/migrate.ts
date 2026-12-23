// Applies each file in migrations/ once, in name order.
import { readdir, readFile } from "node:fs/promises";
import { join } from "node:path";
import type pg from "pg";
import { loadConfig } from "./config.ts";
import { createPool } from "./db.ts";

const MIGRATIONS_DIR = join(import.meta.dirname, "..", "migrations");
const LOCK_KEY = 727_001; // any fixed number, as long as every migrator uses the same one

export async function migrate(pool: pg.Pool): Promise<string[]> {
  // The lock belongs to one connection, so use the same connection throughout.
  const client = await pool.connect();
  const applied: string[] = [];

  try {
    // If two migrators start together, the second waits here, then finds nothing to do.
    await client.query({ text: "SELECT pg_advisory_lock($1)", values: [LOCK_KEY], query_timeout: 60_000 } as pg.QueryConfig);
    await client.query(`
      CREATE TABLE IF NOT EXISTS schema_migrations (
        name       text        PRIMARY KEY,
        applied_at timestamptz NOT NULL DEFAULT now()
      )`);

    const { rows } = await client.query<{ name: string }>("SELECT name FROM schema_migrations");
    const done = new Set(rows.map((row) => row.name));
    const files = (await readdir(MIGRATIONS_DIR)).filter((f) => f.endsWith(".sql")).sort();

    for (const name of files.filter((f) => !done.has(f))) {
      const sql = await readFile(join(MIGRATIONS_DIR, name), "utf8");
      // The change and its record commit together, or not at all.
      await client.query("BEGIN");
      await client.query(sql);
      await client.query("INSERT INTO schema_migrations (name) VALUES ($1)", [name]);
      await client.query("COMMIT");
      applied.push(name);
    }
    return applied;
  } finally {
    // Closing the connection releases the lock and undoes any open transaction.
    client.release(true);
  }
}

// True only when run directly, not when a test imports this file.
if (import.meta.main) {
  const pool = createPool(loadConfig());
  try {
    const applied = await migrate(pool);
    console.log(applied.length > 0 ? `applied: ${applied.join(", ")}` : "nothing to apply");
  } finally {
    await pool.end();
  }
}
