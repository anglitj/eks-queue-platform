import { readFileSync } from "node:fs";
import pg from "pg";
import type { Config } from "./config.ts";

export function createPool(config: Pick<Config, "databaseUrl" | "databaseCaFile">): pg.Pool {
  const pool = new pg.Pool({
    connectionString: config.databaseUrl,
    max: 5, // per process: total connections = this x number of pods
    // Fail quickly when the database is down, so requests don't pile up.
    connectionTimeoutMillis: 2000,
    query_timeout: 5000,
    // With a CA given, Node also checks that the server's certificate is genuine.
    ssl: config.databaseCaFile ? { ca: readFileSync(config.databaseCaFile, "utf8") } : undefined,
  });

  // An idle connection can drop at any time, for example when the database restarts.
  // Without a listener, Node treats that event as fatal and the process exits.
  pool.on("error", (err) => console.error("idle database connection lost:", err.message));

  return pool;
}
