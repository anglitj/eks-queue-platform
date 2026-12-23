// All settings come from environment variables, so one image runs anywhere.
// Bad settings stop the process at startup, not at the first request.

export interface Config {
  databaseUrl: string;
  /** Path to a CA certificate. When set, the database connection uses verified TLS. */
  databaseCaFile: string | undefined;
  port: number;
}

export function loadConfig(env: NodeJS.ProcessEnv = process.env): Config {
  const databaseUrl = env.DATABASE_URL;
  if (!databaseUrl) throw new Error("DATABASE_URL is required");

  const port = Number(env.PORT ?? 3000);
  if (!Number.isInteger(port) || port < 1 || port > 65535) {
    throw new Error("PORT must be a whole number from 1 to 65535");
  }

  return { databaseUrl, databaseCaFile: env.DATABASE_CA_FILE || undefined, port };
}
