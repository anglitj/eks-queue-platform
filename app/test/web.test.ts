import assert from "node:assert/strict";
import { randomUUID } from "node:crypto";
import { after, before, test } from "node:test";
import type { FastifyInstance } from "fastify";
import { createPool } from "../src/db.ts";
import { buildWeb } from "../src/web.ts";
import { createTestDatabase } from "./helpers.ts";

let db: Awaited<ReturnType<typeof createTestDatabase>>;
let app: FastifyInstance;

before(async () => {
  db = await createTestDatabase();
  app = buildWeb(db.pool);
});
after(async () => {
  await app.close();
  await db.drop();
});

test("a created job can be read back", async () => {
  const created = await app.inject({ method: "POST", url: "/jobs", payload: { seconds: 5 } });
  assert.equal(created.statusCode, 202);

  const read = await app.inject(created.headers.location as string);
  assert.equal(read.statusCode, 200);
  assert.equal(read.json().status, "pending");
  assert.equal(read.json().seconds, 5);
});

test("invalid input is rejected with 400", async () => {
  for (const seconds of [0, 21, 1.5, "abc"]) {
    const res = await app.inject({ method: "POST", url: "/jobs", payload: { seconds } });
    assert.equal(res.statusCode, 400, `seconds=${seconds}`);
  }
  assert.equal((await app.inject("/jobs/not-a-uuid")).statusCode, 400);
});

test("an unknown job returns 404", async () => {
  assert.equal((await app.inject(`/jobs/${randomUUID()}`)).statusCode, 404);
});

test("metrics group requests by route pattern, not by job ID", async () => {
  const id = randomUUID();
  await app.inject(`/jobs/${id}`);
  const { body } = await app.inject("/metrics");
  assert.match(body, /route="\/jobs\/:id"/);
  assert.match(body, /^jobs_pending \d+$/m);
  assert.ok(!body.includes(id));
});

test("without a database: alive, not ready, and metrics still work", async () => {
  const pool = createPool({ databaseUrl: "postgres://x:x@127.0.0.1:1/x", databaseCaFile: undefined });
  const offline = buildWeb(pool);
  try {
    assert.equal((await offline.inject("/healthz")).statusCode, 200);
    assert.equal((await offline.inject("/readyz")).statusCode, 503);
    assert.equal((await offline.inject("/metrics")).statusCode, 200);
  } finally {
    await offline.close();
    await pool.end();
  }
});
