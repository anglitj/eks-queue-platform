// The CPU-heavy job: hash in a loop until the time is up.
import { createHash } from "node:crypto";
import { setImmediate } from "node:timers/promises";

const SLICE_MS = 50;

/**
 * JavaScript runs on one thread, so a 20-second loop would also block heartbeats and
 * the SIGTERM handler. Working in short slices lets them run in between.
 * Throws as soon as the signal is aborted.
 */
export async function burnCpu(seconds: number, signal: AbortSignal): Promise<string> {
  const end = performance.now() + seconds * 1000;
  let hash = "start";

  while (performance.now() < end) {
    signal.throwIfAborted();
    const sliceEnd = Math.min(performance.now() + SLICE_MS, end);
    while (performance.now() < sliceEnd) {
      hash = createHash("sha256").update(hash).digest("hex");
    }
    await setImmediate(); // let timers, signals and database replies run
  }
  return hash;
}
