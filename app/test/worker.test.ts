import assert from "node:assert/strict";
import { after, before, beforeEach, test } from "node:test";
import { setTimeout as sleep } from "node:timers/promises";
import type pg from "pg";
import * as queue from "../src/queue.ts";
import { runWorker, type WorkerOptions } from "../src/worker.ts";
import { createTestDatabase } from "./helpers.ts";

let db: Awaited<ReturnType<typeof createTestDatabase>>;
let pool: pg.Pool;

before(async () => {
  db = await createTestDatabase();
  pool = db.pool;
});
after(() => db.drop());
beforeEach(() => pool.query("TRUNCATE jobs"));

/** Starts a worker in this process. stop() does what SIGTERM does in a real one. */
function start(options: Partial<WorkerOptions> = {}) {
  const controller = new AbortController();
  const finished = runWorker(pool, { name: "w", stop: controller.signal, pollMs: 20, ...options });
  return {
    stop: () => {
      controller.abort();
      return finished;
    },
  };
}

async function waitForStatus(id: string, status: queue.JobStatus): Promise<queue.Job> {
  const deadline = Date.now() + 10_000;
  while (Date.now() < deadline) {
    const job = (await queue.getJob(pool, id))!;
    if (job.status === status) return job;
    await sleep(20);
  }
  throw new Error(`job did not become ${status}`);
}

test("the worker runs a job and saves a hash", async () => {
  const { id } = await queue.enqueue(pool, 1);
  const worker = start();
  try {
    const job = await waitForStatus(id, "done");
    assert.match(job.result!, /^[0-9a-f]{64}$/);
    assert.equal(job.attempts, 1);
  } finally {
    await worker.stop();
  }
});

test("shutdown hands back the job at once, without using an attempt", async () => {
  const { id } = await queue.enqueue(pool, 20);
  const worker = start();
  await waitForStatus(id, "running");

  const began = Date.now();
  await worker.stop();
  assert.ok(Date.now() - began < 2000, "should not wait for the 20-second job");

  const job = (await queue.getJob(pool, id))!;
  assert.equal(job.status, "pending");
  assert.equal(job.attempts, 0);
});

test("heartbeats continue during CPU work, so a busy worker keeps its job", async () => {
  // The job runs for 2 s but counts as stale after 1 s without a heartbeat.
  const { id } = await queue.enqueue(pool, 2);
  const worker = start({ heartbeatMs: 100 });
  const reclaimer = setInterval(() => void queue.reclaimStale(pool, 1), 100);
  try {
    assert.equal((await waitForStatus(id, "done")).attempts, 1);
  } finally {
    clearInterval(reclaimer);
    await worker.stop();
  }
});

test("a worker that loses its job stops working on it", async () => {
  const { id } = await queue.enqueue(pool, 20);
  const logs: string[] = [];
  const worker = start({ heartbeatMs: 50, log: (message) => logs.push(message) });
  try {
    await waitForStatus(id, "running");
    // Someone else finishes the job in the meantime.
    await pool.query(
      `UPDATE jobs SET status = 'done', result = 'other', finished_at = now(),
              claim_id = NULL, locked_by = NULL, heartbeat_at = NULL WHERE id = $1`,
      [id],
    );
    const deadline = Date.now() + 5000;
    while (!logs.some((l) => l.includes("another worker")) && Date.now() < deadline) await sleep(20);
    assert.ok(logs.some((l) => l.includes("another worker")));
    assert.equal((await queue.getJob(pool, id))!.result, "other");
  } finally {
    await worker.stop();
  }
});

test("a job that throws is retried, then marked failed; the worker survives", async () => {
  const { id } = await queue.enqueue(pool, 1);
  const worker = start({
    work: async (seconds) => {
      if (seconds === 1) throw new Error("boom");
      return "ok";
    },
  });
  try {
    const job = await waitForStatus(id, "failed");
    assert.equal(job.attempts, 3);
    assert.equal(job.last_error, "boom");

    const next = await queue.enqueue(pool, 2);
    await waitForStatus(next.id, "done");
  } finally {
    await worker.stop();
  }
});
