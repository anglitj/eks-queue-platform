# 5. Run workers on separate Spot nodes

**Status:** accepted, 2026-12-23

## Context

A job uses a full CPU core. On shared nodes, workers could slow down the web pods. Spot capacity
is about half the price, but AWS can take a node back with two minutes' notice.

## Decision

Give workers their own Spot node group. A taint keeps other pods away, and a node selector keeps
workers there. Web pods and add-ons run on on-demand nodes.

## Consequences

- Heavy jobs can't take CPU from the web pods.
- Losing a Spot node is safe: workers hand their jobs back on SIGTERM.
- If no Spot capacity is available, jobs wait in the queue. Several instance types make that less
  likely.
- Two workers fill the node, so an update stops an old worker before starting a new one.
