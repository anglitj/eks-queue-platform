# Day 2: the API and the queue

**Goal:** a local API that puts jobs into Postgres, and a queue that is safe when many
workers run at once. **AWS cost:** none.

## The key ideas

- **The table is the queue.** Each job is a row that goes `pending → running → done`, or
  `failed` after three attempts.
- **`FOR UPDATE SKIP LOCKED`** locks the row a worker picks and makes other workers move on
  to the next one, so no two take the same job.
- **`claim_id` proves ownership.** If a worker goes silent, its job is given to another
  worker. If the first one wakes up, its old `claim_id` no longer matches, so it can't
  overwrite the result.
- **Jobs can run more than once.** A worker can finish and die before saving, so jobs must
  be safe to repeat.
- **`/healthz` ignores the database; `/readyz` checks it.** Otherwise a database outage
  would make Kubernetes restart every web pod.

## Read in this order

All in `app/`:

1. `migrations/001_jobs.sql`
2. `src/queue.ts` (the most important file)
3. `test/queue.test.ts`
4. `src/web.ts`
5. `src/migrate.ts`, `src/db.ts`, `src/config.ts` and `src/server.ts`

## Try it

Everything is local and free. This project's Postgres uses port 5433, to avoid a clash with
another Postgres on 5432.

```bash
cd app
cp -n .env.example .env   # keeps an existing .env
docker compose up -d --wait
npm ci
npm run typecheck
npm test
npm run migrate
npm run dev
```

In a second terminal, run this twice to create two jobs:

```bash
curl -i localhost:3000/jobs -H 'content-type: application/json' -d '{"seconds":5}'
```

They stay `pending`, because the worker comes on Day 3.

### See the locking yourself

Open two terminals in `app/` and start `psql` in both:

```bash
docker compose exec postgres psql -U app
```

Run this in both, without committing:

```sql
BEGIN;
SELECT id FROM jobs WHERE status = 'pending'
ORDER BY created_at, id LIMIT 1 FOR UPDATE SKIP LOCKED;
```

Each window gets a **different** ID. Type `ROLLBACK;` in both, then repeat without
`SKIP LOCKED`. The second window hangs until you roll back the first.

### See the health checks

```bash
docker compose stop postgres
curl -i localhost:3000/healthz   # 200
curl -i localhost:3000/readyz    # 503
docker compose start postgres
```

## A real problem for `docs/notes.md`

The first test run failed with `Connection terminated unexpectedly`. The Postgres image runs
a temporary setup server on first start, and the health check mistook it for the real one.
Adding `-h 127.0.0.1` fixed it, because the temporary server doesn't accept TCP connections.

## Commit

```bash
cd ..
git add .
git status   # app/.env and node_modules must not be listed
git commit -m "Add web API, Postgres job queue and migrations"
git push
```

## Done when

- [ ] All 15 tests pass on your machine
- [ ] You have seen two `psql` windows get different jobs
- [ ] `/healthz` returns 200 and `/readyz` returns 503 while Postgres is stopped
- [ ] The code is pushed

## Before Day 6

`POST /jobs` has no login, so once it's public, anyone could queue work. It needs a
restriction, for example to your IP address.

## Check yourself

Why does `release()` give the attempt back when `reclaimStale()` doesn't?

Next: Day 3, the worker, clean shutdown and the container image.
