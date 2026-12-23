import assert from "node:assert/strict";
import { after, before, beforeEach, test } from "node:test";
import type pg from "pg";
import { migrate } from "../src/migrate.ts";
import * as queue from "../src/queue.ts";
import { createTestDatabase } from "./helpers.ts";

let db: Awaited<ReturnType<typeof createTestDatabase>>;
let pool: pg.Pool;

before(async () => {
  db = await createTestDatabase();
  pool = db.pool;
});
after(() => db.drop());
beforeEach(() => pool.query("TRUNCATE jobs"));

/** Makes a running job look as if its worker went silent a minute ago. */
const silence = (jobId: string) =>
  pool.query("UPDATE jobs SET heartbeat_at = now() - interval '1 minute' WHERE id = $1", [jobId]);

test("many workers claiming at once never get the same job", async () => {
  await pool.query("INSERT INTO jobs (seconds) SELECT 1 FROM generate_series(1, 100)");
  const claimed: string[] = [];

  await Promise.all(
    Array.from({ length: 20 }, async (_, i) => {
      for (let c; (c = await queue.claim(pool, `worker-${i}`)); ) claimed.push(c.jobId);
    }),
  );

  assert.equal(claimed.length, 100);
  assert.equal(new Set(claimed).size, 100);
});

test("a worker skips a locked job instead of waiting for it", async () => {
  const first = await queue.enqueue(pool, 1);
  const second = await queue.enqueue(pool, 1);
  const other = await pool.connect();
  try {
    await other.query("BEGIN");
    await other.query("SELECT 1 FROM jobs WHERE id = $1 FOR UPDATE", [first.id]);
    assert.equal((await queue.claim(pool, "w"))?.jobId, second.id);
  } finally {
    await other.query("ROLLBACK");
    other.release();
  }
});

test("claiming an empty queue returns undefined", async () => {
  assert.equal(await queue.claim(pool, "w"), undefined);
});

test("a completed job stores its result", async () => {
  const { id } = await queue.enqueue(pool, 1);
  const claim = (await queue.claim(pool, "w"))!;
  assert.equal(await queue.complete(pool, claim, "abc"), true);

  const job = (await queue.getJob(pool, id))!;
  assert.equal(job.status, "done");
  assert.equal(job.result, "abc");
  assert.ok(job.finished_at);
});

test("releasing a job gives the attempt back", async () => {
  const { id } = await queue.enqueue(pool, 1);
  await queue.release(pool, (await queue.claim(pool, "w"))!);

  const job = (await queue.getJob(pool, id))!;
  assert.equal(job.status, "pending");
  assert.equal(job.attempts, 0);
});

test("a job that keeps failing stops after three attempts", async () => {
  const { id } = await queue.enqueue(pool, 1);
  for (const expected of ["pending", "pending", "failed"]) {
    await queue.fail(pool, (await queue.claim(pool, "w"))!, "boom");
    assert.equal((await queue.getJob(pool, id))!.status, expected);
  }
  assert.equal(await queue.claim(pool, "w"), undefined);
  assert.equal((await queue.getJob(pool, id))!.last_error, "boom");
});

test("only silent jobs are reclaimed", async () => {
  await queue.enqueue(pool, 1);
  await queue.enqueue(pool, 1);
  const silent = (await queue.claim(pool, "dead"))!;
  const healthy = (await queue.claim(pool, "alive"))!;
  await silence(silent.jobId);

  assert.equal(await queue.reclaimStale(pool, 30), 1);
  assert.equal((await queue.getJob(pool, silent.jobId))!.status, "pending");
  assert.equal((await queue.getJob(pool, healthy.jobId))!.status, "running");
});

test("a job that keeps killing its worker is eventually marked failed", async () => {
  const { id } = await queue.enqueue(pool, 1);
  for (let i = 0; i < 3; i++) {
    await queue.claim(pool, "w");
    await silence(id);
    await queue.reclaimStale(pool, 30);
  }
  assert.equal((await queue.getJob(pool, id))!.status, "failed");
});

test("a worker that lost its job can no longer change it", async () => {
  const { id } = await queue.enqueue(pool, 1);
  const old = (await queue.claim(pool, "same-name"))!;
  await silence(id);
  await queue.reclaimStale(pool, 30);
  const current = (await queue.claim(pool, "same-name"))!;

  assert.equal(await queue.heartbeat(pool, old), false);
  assert.equal(await queue.complete(pool, old, "stale"), false);
  assert.equal(await queue.release(pool, old), false);
  assert.equal(await queue.fail(pool, old, "stale"), false);
  assert.equal(await queue.heartbeat(pool, current), true);
  assert.equal(await queue.complete(pool, current, "fresh"), true);
});

test("running migrations again, even twice at once, changes nothing", async () => {
  assert.deepEqual(await Promise.all([migrate(pool), migrate(pool)]), [[], []]);
});
