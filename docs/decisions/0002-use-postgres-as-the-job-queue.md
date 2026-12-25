# 2. Use Postgres as the job queue

**Status:** accepted, 2026-12-23

## Context

The API must hand slow work to a worker, and no job may be lost if a worker dies. The app needs a
database anyway, to store each job and its result.

## Decision

Keep the queue in a `jobs` table. Workers claim a row with `FOR UPDATE SKIP LOCKED`, and send a
heartbeat while they work. The main alternative was Amazon SQS.

## Consequences

- One system fewer to run, secure and pay for, and it works the same on a laptop.
- A job and its state are one row, so they can't disagree.
- Retries, heartbeats and recovery are our own code, which SQS would provide. They need tests.
- A job can run more than once if a worker is cut off, so real work must be safe to repeat.
- Workers ask the database every second. With very many workers or jobs, SQS would fit better.
