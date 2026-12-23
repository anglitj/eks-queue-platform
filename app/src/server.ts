// Entry point for the web pods.
import { loadConfig } from "./config.ts";
import { createPool } from "./db.ts";
import { buildWeb } from "./web.ts";

const config = loadConfig();
const pool = createPool(config);
const app = buildWeb(pool, { logger: true });

// On SIGTERM, finish the requests in progress, then exit.
for (const signal of ["SIGTERM", "SIGINT"] as const) {
  process.once(signal, async () => {
    app.log.info(`${signal} received, shutting down`);
    await app.close();
    await pool.end();
  });
}

// 0.0.0.0, because "localhost" inside a container is unreachable from outside it.
await app.listen({ host: "0.0.0.0", port: config.port });
