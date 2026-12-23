# Day 3: the worker and the container image

**Goal:** a worker that runs the jobs, shuts down without losing any, and one small image
for web, worker and migrations. **AWS cost:** none.

## The key ideas

- **The worker is a loop:** recover stale jobs, claim one, run it, save the result, repeat.
- **Heartbeats need a free event loop.** Node runs JavaScript on one thread, so a 20-second
  calculation would block heartbeats and shutdown too. The job works in 50 ms slices and
  lets other code run in between.
- **SIGTERM is a request to stop.** Kubernetes sends it before removing a pod, waits, then
  sends SIGKILL, which cannot be caught. On SIGTERM the worker hands its job back.
- **Two ways to stop, two recoveries.** After SIGTERM the job is free at once. After SIGKILL
  it waits until its heartbeat is 30 seconds old, and the attempt counts.
- **PID 1 receives the signal.** `CMD ["node", …]` makes Node PID 1. With `npm start` or a
  shell in front, SIGTERM might never reach Node.
- **Multi-stage build.** TypeScript is needed to build the app but not to run it, so it stays
  in an earlier stage.

## Read in this order

All in `app/`:

1. `src/work.ts`
2. `src/worker.ts` (the most important file)
3. `test/worker.test.ts`
4. `Dockerfile` and `.dockerignore`
5. `compose.yaml`: the new `x-app` block and the three services that use it

## 1. Run the tests

```bash
cd app
docker compose up -d --wait
npm ci
npm run typecheck
npm test
```

## 2. Run everything in containers

Stop `npm run dev` first, because it also uses port 3000.

```bash
docker compose --profile app up -d --build --scale worker=3
docker compose --profile app ps -a   # migrate should show Exited (0)
```

Add 100 one-second jobs:

```bash
docker compose exec postgres psql -U app -c \
  "INSERT INTO jobs (seconds) SELECT 1 FROM generate_series(1, 100)"
```

After about 40 seconds, check them:

```bash
docker compose exec postgres psql -U app -c \
  "SELECT status, attempts, count(*) FROM jobs GROUP BY 1, 2"
```

The 100 new jobs should be `done` with `attempts` = 1: each was claimed exactly once.

## 3. Stop a busy worker

```bash
docker compose --profile app up -d --scale worker=1
curl localhost:3000/jobs -H 'content-type: application/json' -d '{"seconds":20}'
docker compose --profile app stop worker      # within 20 seconds
docker compose --profile app logs worker --tail 3
docker compose --profile app ps -a worker     # Exited (0)
```

The log should say `handed back`. Check the job with `curl localhost:3000/jobs/<id>`: it is
`pending` with 0 attempts.

## 4. Kill a busy worker

```bash
docker compose --profile app start worker     # picks the job up again
docker compose --profile app kill worker      # within 20 seconds
docker compose --profile app start worker
docker compose --profile app logs -f worker   # Ctrl+C to leave
```

Nothing happens for about 30 seconds, then `recovered 1 stale job(s)`. This time the job
ends with 2 attempts.

## 5. Inspect the image

```bash
docker run --rm eks-queue-platform:local id        # uid=1000, not root
docker run --rm eks-queue-platform:local ls -a     # no .env, src or test
trivy image --severity CRITICAL eks-queue-platform:local
trivy image --severity HIGH --ignore-unfixed eks-queue-platform:local
```

Both should find nothing. Without `--ignore-unfixed` you will see HIGH findings in Debian
packages that have no fix to install yet.

## A real problem for `docs/notes.md`

The first image used `node:24-slim`, which is Debian 12. Trivy found a CRITICAL issue in
`zlib1g` (CVE-2023-45853) that Debian marks "will not fix". Changing the base to Debian 13
(`trixie-slim`) removed it.

## Commit

```bash
docker compose --profile app down   # also erases the local jobs
cd ..
git add .
git status   # app/.env must not be listed
git commit -m "Add worker, clean shutdown and container image"
git push
```

## Done when

- [ ] All 20 tests pass on your machine
- [ ] Three workers finish 100 jobs with one attempt each
- [ ] A stopped worker hands its job back and exits with 0
- [ ] A killed worker's job is recovered and finished
- [ ] The code is pushed

## Check yourself

Why must the stale limit (30 s) be much longer than the heartbeat interval (5 s)?

Next: [Day 4](day.4.plan.md), the VPC and EKS. This is the first day with an hourly AWS cost.
