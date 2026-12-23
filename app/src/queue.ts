// The job queue. Every state change is a single SQL statement, so each one either
// fully happens or doesn't happen at all.
//
//   pending --claim--> running --complete--> done
//      ^                  |
//      +--release---------+  (shutdown: the attempt is given back)
//      +--fail, reclaim---+  (attempts left; otherwise --> failed)

import { randomUUID } from "node:crypto";
import type pg from "pg";

export type JobStatus = "pending" | "running" | "done" | "failed";

export interface Job {
  id: string;
  status: JobStatus;
  seconds: number;
  result: string | null;
  last_error: string | null;
  attempts: number;
  max_attempts: number;
  created_at: Date;
  finished_at: Date | null;
}

/** Proof of ownership. Every later change to the job must present it. */
export interface Claim {
  jobId: string;
  claimId: string;
  seconds: number;
}

const JOB_COLUMNS =
  "id, status, seconds, result, last_error, attempts, max_attempts, created_at, finished_at";

export async function enqueue(pool: pg.Pool, seconds: number): Promise<Job> {
  const { rows } = await pool.query<Job>(
    `INSERT INTO jobs (seconds) VALUES ($1) RETURNING ${JOB_COLUMNS}`,
    [seconds],
  );
  return rows[0]!;
}

export async function getJob(pool: pg.Pool, id: string): Promise<Job | undefined> {
  const { rows } = await pool.query<Job>(`SELECT ${JOB_COLUMNS} FROM jobs WHERE id = $1`, [id]);
  return rows[0];
}

export async function countPending(pool: pg.Pool): Promise<number> {
  const { rows } = await pool.query<{ count: number }>(
    "SELECT count(*)::int AS count FROM jobs WHERE status = 'pending'",
  );
  return rows[0]!.count;
}

/**
 * Takes the oldest pending job, or returns undefined if there is none.
 *
 * FOR UPDATE locks the chosen row until this statement commits. SKIP LOCKED makes
 * other workers pass over it and take the next one, so they neither wait nor collide.
 */
export async function claim(pool: pg.Pool, workerName: string): Promise<Claim | undefined> {
  const { rows } = await pool.query<Claim>(
    `UPDATE jobs
        SET status = 'running', attempts = attempts + 1,
            claim_id = $1, locked_by = $2, heartbeat_at = now()
      WHERE id = (
        SELECT id FROM jobs
         WHERE status = 'pending'
         ORDER BY created_at, id
         LIMIT 1
           FOR UPDATE SKIP LOCKED
      )
      RETURNING id AS "jobId", claim_id AS "claimId", seconds`,
    [randomUUID(), workerName],
  );
  return rows[0];
}

// The functions below return false when the claim is no longer valid. That means the
// job was reclaimed, so the caller must stop working on it.

export async function heartbeat(pool: pg.Pool, claim: Claim): Promise<boolean> {
  return changeClaimed(pool, claim, "heartbeat_at = now()");
}

export async function complete(pool: pg.Pool, claim: Claim, result: string): Promise<boolean> {
  return changeClaimed(
    pool,
    claim,
    `status = 'done', result = $3, last_error = NULL, finished_at = now(), ${CLEAR_CLAIM}`,
    result,
  );
}

/** Hands the job back on shutdown. It did nothing wrong, so the attempt is refunded. */
export async function release(pool: pg.Pool, claim: Claim): Promise<boolean> {
  return changeClaimed(
    pool,
    claim,
    `status = 'pending', attempts = attempts - 1, ${CLEAR_CLAIM}`,
  );
}

/** Records an error, then retries the job or gives up after max_attempts. */
export async function fail(pool: pg.Pool, claim: Claim, error: string): Promise<boolean> {
  return changeClaimed(pool, claim, `last_error = $3, ${RETRY_OR_GIVE_UP}, ${CLEAR_CLAIM}`, error);
}

/** Recovers jobs whose worker died without warning. Returns how many it recovered. */
export async function reclaimStale(pool: pg.Pool, staleAfterSeconds: number): Promise<number> {
  const { rowCount } = await pool.query(
    `UPDATE jobs
        SET last_error = 'worker stopped responding', ${RETRY_OR_GIVE_UP}, ${CLEAR_CLAIM}
      WHERE status = 'running'
        AND heartbeat_at < now() - make_interval(secs => $1)`,
    [staleAfterSeconds],
  );
  return rowCount ?? 0;
}

// Fixed SQL fragments. User input never goes into these; it is always passed as $n.
const CLEAR_CLAIM = "claim_id = NULL, locked_by = NULL, heartbeat_at = NULL";
const RETRY_OR_GIVE_UP = `
  status      = CASE WHEN attempts < max_attempts THEN 'pending' ELSE 'failed' END,
  finished_at = CASE WHEN attempts < max_attempts THEN NULL ELSE now() END`;

async function changeClaimed(
  pool: pg.Pool,
  claim: Claim,
  assignments: string,
  ...values: string[]
): Promise<boolean> {
  const { rowCount } = await pool.query(
    `UPDATE jobs SET ${assignments} WHERE id = $1 AND claim_id = $2`,
    [claim.jobId, claim.claimId, ...values],
  );
  return rowCount === 1;
}
