// Entry point for the worker pods. Each worker runs one job at a time.
import { hostname } from "node:os";
import { setTimeout as sleep } from "node:timers/promises";
import type pg from "pg";
import { loadConfig } from "./config.ts";
import { createPool } from "./db.ts";
import * as queue from "./queue.ts";
import { burnCpu } from "./work.ts";

export interface WorkerOptions {
  name: string;
  /** Aborting this means "shut down": hand back the current job and return. */
  stop: AbortSignal;
  work?: (seconds: number, signal: AbortSignal) => Promise<string>;
  log?: (message: string) => void;
  pollMs?: number;
  heartbeatMs?: number;
  /** Must be several heartbeats long, so one slow heartbeat doesn't lose the job. */
  staleAfterSeconds?: number;
}

export async function runWorker(pool: pg.Pool, options: WorkerOptions): Promise<void> {
  const { name, stop, log = () => {}, pollMs = 1000, staleAfterSeconds = 30 } = options;

  while (!stop.aborted) {
    try {
      // Every worker looks for dead workers' jobs, so no separate cleaner is needed.
      const recovered = await queue.reclaimStale(pool, staleAfterSeconds);
      if (recovered > 0) log(`recovered ${recovered} stale job(s)`);

      const claim = await queue.claim(pool, name);
      if (claim) {
        await runJob(pool, claim, options);
        continue; // there may be more, so don't wait
      }
    } catch (err) {
      // Usually the database is down. Keep trying: restarting would not fix that.
      // A job left "running" here is recovered once its heartbeat is old enough.
      log(`error, will retry: ${messageOf(err)}`);
    }
    // Nothing to do. Shutdown ends the wait early, which rejects; that is expected.
    await sleep(pollMs, undefined, { signal: stop }).catch(() => {});
  }
}

async function runJob(pool: pg.Pool, claim: queue.Claim, options: WorkerOptions): Promise<void> {
  const { stop, work = burnCpu, log = () => {}, heartbeatMs = 5000 } = options;
  const lost = new AbortController();
  log(`job ${claim.jobId} started`);

  const timer = setInterval(async () => {
    try {
      if (!(await queue.heartbeat(pool, claim))) lost.abort();
    } catch (err) {
      log(`heartbeat failed: ${messageOf(err)}`); // the next one may succeed
    }
  }, heartbeatMs);

  let result: string;
  try {
    result = await work(claim.seconds, AbortSignal.any([stop, lost.signal]));
  } catch (err) {
    if (lost.signal.aborted) {
      log(`job ${claim.jobId} was given to another worker`);
    } else if (stop.aborted) {
      await queue.release(pool, claim);
      log(`job ${claim.jobId} handed back`);
    } else {
      await queue.fail(pool, claim, messageOf(err));
      log(`job ${claim.jobId} failed: ${messageOf(err)}`);
    }
    return;
  } finally {
    clearInterval(timer);
  }

  const saved = await queue.complete(pool, claim, result);
  log(saved ? `job ${claim.jobId} done` : `job ${claim.jobId} was given to another worker`);
}

const messageOf = (err: unknown) => (err instanceof Error ? err.message : String(err));

if (import.meta.main) {
  const pool = createPool(loadConfig());
  const stop = new AbortController();
  const name = hostname(); // the pod name in Kubernetes
  const log = (message: string) => console.log(`${new Date().toISOString()} ${name} ${message}`);

  for (const signal of ["SIGTERM", "SIGINT"] as const) {
    process.once(signal, () => {
      log(`${signal} received, shutting down`);
      stop.abort();
    });
  }

  log("worker started");
  await runWorker(pool, { name, stop: stop.signal, log });
  await pool.end();
  log("worker stopped");
}
