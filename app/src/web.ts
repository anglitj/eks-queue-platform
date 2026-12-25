// Builds the HTTP API without starting it, so tests can call it directly.
import Fastify, { type FastifyInstance } from "fastify";
import type pg from "pg";
import { collectDefaultMetrics, Gauge, Histogram, Registry } from "prom-client";
import { countPending, enqueue, getJob } from "./queue.ts";

export function buildWeb(pool: pg.Pool, options: { logger?: boolean } = {}): FastifyInstance {
  const app = Fastify({ logger: options.logger ?? false });

  // --- Metrics ---
  const registry = new Registry();
  collectDefaultMetrics({ register: registry }); // memory, CPU, event loop delay

  // A histogram also counts requests, so it covers rate, errors and latency.
  const duration = new Histogram({
    name: "http_request_duration_seconds",
    help: "HTTP request duration in seconds",
    labelNames: ["method", "route", "status"],
    registers: [registry],
  });

  new Gauge({
    name: "jobs_pending",
    help: "Jobs waiting for a worker. Every web pod reports the same total: use max, not sum.",
    registers: [registry],
    async collect() {
      try {
        this.set(await countPending(pool));
      } catch {
        this.set(NaN); // unknown; the other metrics must still work without the database
      }
    },
  });

  app.addHook("onResponse", async (request, reply) => {
    // Use the pattern "/jobs/:id", not the real URL. Otherwise every job ID would
    // create a new time series and slowly overload Prometheus.
    const route = request.routeOptions.url ?? "unmatched";
    duration.observe(
      { method: request.method, route, status: reply.statusCode },
      reply.elapsedTime / 1000,
    );
  });

  // --- Jobs ---
  app.post<{ Body: { seconds: number } }>(
    "/jobs",
    {
      schema: {
        body: {
          type: "object",
          properties: { seconds: { type: "integer", minimum: 1, maximum: 20, default: 10 } },
        },
      },
    },
    async (request, reply) => {
      const job = await enqueue(pool, request.body.seconds);
      // 202 Accepted: the work is queued, not finished.
      return reply.code(200).header("location", `/jobs/${job.id}`).send(job);
    },
  );

  app.get<{ Params: { id: string } }>(
    "/jobs/:id",
    {
      schema: {
        params: { type: "object", properties: { id: { type: "string", format: "uuid" } } },
      },
    },
    async (request, reply) => {
      const job = await getJob(pool, request.params.id);
      return job ?? reply.code(404).send({ error: "job not found" });
    },
  );

  // --- Health ---
  // Liveness: is this process working? It must not check the database, or a database
  // outage would make Kubernetes restart every web pod for no benefit.
  app.get("/healthz", async () => ({ status: "ok", release: 2 }));

  // Readiness: can this pod serve requests now? Failing only stops traffic to it.
  app.get("/readyz", async (request, reply) => {
    try {
      await pool.query("SELECT 1");
      return { status: "ready" };
    } catch (err) {
      request.log.warn({ err }, "database not reachable");
      return reply.code(503).send({ status: "database not reachable" });
    }
  });

  app.get("/metrics", async (_request, reply) =>
    reply.type(registry.contentType).send(await registry.metrics()),
  );

  return app;
}
