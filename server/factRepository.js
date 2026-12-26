import { spawn } from "node:child_process";
import os from "node:os";
import path from "node:path";
import { fileURLToPath } from "node:url";
import { stat } from "node:fs/promises";
import { existsSync, mkdirSync, readdirSync, rmSync, statSync } from 'node:fs';
import { releaseRoot, dataReleaseId } from './dataReleaseContext.js';

const projectRoot = path.resolve(path.dirname(fileURLToPath(import.meta.url)), "..");
export const PRICE_TYPES = Object.freeze({
  RAW_CLOSE: "RAW_CLOSE",
  SPLIT_ADJUSTED_CLOSE: "SPLIT_ADJUSTED_CLOSE",
  TOTAL_RETURN_ADJUSTED_CLOSE: "TOTAL_RETURN_ADJUSTED_CLOSE"
});

// Explicit operator rollback only. Missing local data never enables old providers.
let rollbackAnnounced = false;
export function factOsEnabled() {
  const enabled = process.env.FACT_OS_ENABLED !== "0";
  if (!enabled && !rollbackAnnounced) {
    console.warn("[fact-os] Direct Fact OS reader disabled; only released SQLite data is allowed. Network/legacy provider fallback remains disabled.");
    rollbackAnnounced = true;
  }
  return enabled;
}

export class FactDataError extends Error {
  constructor(code, message) { super(message); this.name = "FactDataError"; this.code = code; }
}

// Preserve the broker's exact listing. Display/logo aliases and company names
// cannot prove that a foreign ordinary share is the corresponding US ADR.
export function canonicalListingRequest(holding) {
  const item = typeof holding === "string" ? { ticker: holding } : holding || {};
  const ticker = String(item.ticker || item.symbol || "").trim().toUpperCase();
  const quoteCurrency = String(item.quoteCurrency || item.priceCurrency || item.tradingCurrency || item.instrumentCurrency || item.currency || "").trim().toUpperCase();
  const unavailable = !ticker || !/^[A-Z0-9.-]+$/.test(ticker) ? "unverified_listing"
    : quoteCurrency && quoteCurrency !== "USD" ? "unverified_quote_currency" : null;
  // An explicit USD quote currency takes precedence over the account/display
  // currency. The repository must still resolve this exact ticker officially.
  return { ticker, quoteCurrency: quoteCurrency || null, unavailable };
}

let queue = Promise.resolve();
let cachedGeneration = "";
let cachedBytes = 0;
const readCache = new Map();
const requestKey = (request) => JSON.stringify(request);
async function readGeneration() {
  const root = path.resolve(releaseRoot('canonical',process.env.FACT_OS_ROOT || path.join(projectRoot, "data/fact_os")));
  try {
    const info = await stat(path.join(root, "manifests/catalog.json"));
    return `${root}:${info.mtimeMs}:${info.size}:${process.env.FACT_OS_PYTHON || "default"}`;
  } catch { return ""; }
}

async function refreshGeneration() {
  // Cache mutation is serialized with queries. Inspection from another request
  // must not re-label a still-running RPC with a newly published generation.
  const generation = await readGeneration();
  if (generation !== cachedGeneration) { readCache.clear(); cachedBytes = 0; cachedGeneration = generation; }
  return generation;
}

export async function factGeneration() {
  if(dataReleaseId())return dataReleaseId();
  return readGeneration();
}

function cacheResponse(request, response, generation) {
  if (!generation || generation !== cachedGeneration) return;
  const key = requestKey(request);
  const bytes = Buffer.byteLength(JSON.stringify(response));
  if (bytes > 16 * 1024 * 1024) return;
  while (readCache.size && (readCache.size >= 512 || cachedBytes + bytes > 64 * 1024 * 1024)) {
    const first = readCache.keys().next().value;
    cachedBytes -= readCache.get(first).bytes; readCache.delete(first);
  }
  if (readCache.has(key)) cachedBytes -= readCache.get(key).bytes;
  readCache.set(key, { response, bytes }); cachedBytes += bytes;
}

export function queryFacts(method, args = [], kwargs = {}) {
  // Bound concurrent scans and open a fresh immutable generation for each request.
  const request = { method, args, kwargs };
  const result = queue.then(async () => {
    const generation = await refreshGeneration();
    const cached = readCache.get(requestKey(request))?.response;
    if (cached) {
      if (!cached.ok) throw new FactDataError(cached.error.code, cached.error.message);
      return structuredClone(cached.result);
    }
    const result = await runRequest(request);
    if (generation !== await refreshGeneration()) throw new FactDataError("local_snapshot_changed", "A new local data generation was published during the read; retry to use a single consistent generation.");
    cacheResponse(request, { ok: true, result }, generation);
    return structuredClone(result);
  });
  queue = result.catch(() => {});
  return result;
}

export function queryFactsBatch(requests) {
  const normalized = requests.map((r) => ({ method: r.method, args: r.args || [], kwargs: r.kwargs || {} }));
  const result = queue.then(async () => {
    await refreshGeneration();
    const generation = cachedGeneration;
    const responses = normalized.map((r) => readCache.get(requestKey(r))?.response);
    const missing = normalized.map((r, i) => ({ request: r, index: i })).filter(({ index }) => !responses[index]);
    for (let i = 0; i < missing.length; i += 256) {
      const group = missing.slice(i, i + 256);
      const values = await runRequest({ batch: group.map((entry) => entry.request) });
      values.forEach((value, j) => { responses[group[j].index] = value; });
    }
    await refreshGeneration();
    if (generation !== cachedGeneration) throw new FactDataError("local_snapshot_changed", "A new local data generation was published during the batch; retry to use a single consistent generation.");
    normalized.forEach((request, index) => cacheResponse(request, responses[index], generation));
    return structuredClone(responses);
  });
  queue = result.catch(() => {});
  return result;
}

const MAX_DAEMONS = 2;
const DAEMON_IDLE_MS = 300_000;
const STALE_TEMP_SWEEP_MS = 15 * 60_000;
const STALE_LEGACY_TEMP_MS = 30 * 60_000;
const PID_TEMP_DIR_RE = /^fact-query-p(\d+)-/;
const daemons = new Map();
let daemonReqSeq = 0;
let staleSweepTimer = null;

function pidIsAlive(pid) {
  if (!Number.isInteger(pid) || pid <= 0) return false;
  try {
    process.kill(pid, 0);
    return true;
  } catch (err) {
    return err?.code === "EPERM";
  }
}

function resolveTempRoot() {
  if (process.env.FACT_OS_TEMP_ROOT) {
    return path.resolve(process.env.FACT_OS_TEMP_ROOT);
  }
  if (dataReleaseId() || (process.env.NODE_ENV === "production" && existsSync("/var/app/data"))) {
    const prodTemp = "/var/app/data/fact-os-tmp";
    try {
      mkdirSync(prodTemp, { recursive: true });
      return prodTemp;
    } catch {
      // Fall through to os.tmpdir() if /var/app/data is not writable in a test/dev context.
    }
  }
  return path.join(os.tmpdir(), "thesisforge-fact-os-tmp");
}

export function sweepStaleFactQueryTemps({ dirs, staleMs = STALE_LEGACY_TEMP_MS } = {}) {
  const activePids = new Set();
  for (const w of daemons.values()) {
    if (!w.closed && Number.isInteger(w.child?.pid)) activePids.add(w.child.pid);
  }
  const targets = dirs
    ? dirs.map((d) => path.resolve(d))
    : [...new Set([resolveTempRoot(), path.resolve(os.tmpdir())])];
  const now = Date.now();
  let removed = 0;
  for (const dir of targets) {
    let entries;
    try {
      entries = readdirSync(dir, { withFileTypes: true });
    } catch {
      continue;
    }
    for (const entry of entries) {
      if (!entry.isDirectory() || entry.isSymbolicLink() || !entry.name.startsWith("fact-query-")) continue;
      const fullPath = path.join(dir, entry.name);
      const match = PID_TEMP_DIR_RE.exec(entry.name);
      try {
        if (match) {
          const ownerPid = Number(match[1]);
          if (activePids.has(ownerPid) || pidIsAlive(ownerPid)) continue;
          rmSync(fullPath, { recursive: true, force: true });
          removed += 1;
        } else {
          const info = statSync(fullPath);
          if (now - info.mtimeMs >= staleMs) {
            rmSync(fullPath, { recursive: true, force: true });
            removed += 1;
          }
        }
      } catch {
        // Ignore concurrent removals or permission errors.
      }
    }
  }
  return removed;
}

function ensureStaleTempSweepScheduled() {
  if (staleSweepTimer) return;
  sweepStaleFactQueryTemps();
  staleSweepTimer = setInterval(() => {
    sweepStaleFactQueryTemps();
  }, STALE_TEMP_SWEEP_MS);
  staleSweepTimer.unref?.();
}

function resolvePythonAndEnv() {
  const root = path.resolve(releaseRoot('canonical', process.env.FACT_OS_ROOT || path.join(projectRoot, "data/fact_os")));
  const python = process.env.FACT_OS_PYTHON || (process.env.NODE_ENV === 'production' && existsSync('/opt/thesisforge-fact-os/bin/python')
    ? '/opt/thesisforge-fact-os/bin/python'
    : path.join(projectRoot, ".venv-fact-os/bin/python"));
  const leaseRoot = process.env.FACT_OS_LEASE_ROOT
    ? process.env.FACT_OS_LEASE_ROOT
    : dataReleaseId()
      ? '/var/app/data/fact-os-leases'
      : '';
  const tempRoot = resolveTempRoot();
  const env = {
    PATH: process.env.PATH || "/usr/bin:/bin",
    PYTHONUNBUFFERED: "1",
    LANG: "en_US.UTF-8",
    FACT_OS_TEMP_ROOT: tempRoot,
    ...(leaseRoot ? { FACT_OS_LEASE_ROOT: leaseRoot } : {}),
  };
  return { root, python, leaseRoot, tempRoot, env };
}

function unrefDaemon(worker) {
  worker.child.unref?.();
  worker.child.stdout?.unref?.();
  worker.child.stderr?.unref?.();
  worker.child.stdin?.unref?.();
}

function refDaemon(worker) {
  worker.child.ref?.();
  worker.child.stdout?.ref?.();
}

function clearTerminationTimers(worker) {
  if (worker.termTimer) {
    clearTimeout(worker.termTimer);
    worker.termTimer = null;
  }
  if (worker.killTimer) {
    clearTimeout(worker.killTimer);
    worker.killTimer = null;
  }
}

function terminateDaemonProcess(worker, { graceful = false } = {}) {
  const child = worker.child;
  if (!child || child.exitCode !== null || child.signalCode !== null) return;
  clearTerminationTimers(worker);
  if (graceful) {
    // Closing stdin lets `fact_os.rpc --daemon` exit its read loop and run
    // `finally: repo.close()` so DuckDB's temp directory is always cleaned up.
    try { child.stdin?.end(); } catch {}
    worker.termTimer = setTimeout(() => {
      if (child.exitCode === null && child.signalCode === null) {
        try { child.kill("SIGTERM"); } catch {}
      }
    }, 2_000);
    worker.termTimer.unref?.();
    worker.killTimer = setTimeout(() => {
      if (child.exitCode === null && child.signalCode === null) {
        try { child.kill("SIGKILL"); } catch {}
      }
    }, 5_000);
    worker.killTimer.unref?.();
  } else {
    try { child.kill("SIGTERM"); } catch {}
    worker.killTimer = setTimeout(() => {
      if (child.exitCode === null && child.signalCode === null) {
        try { child.kill("SIGKILL"); } catch {}
      }
    }, 2_500);
    worker.killTimer.unref?.();
  }
}

function destroyDaemon(key, worker, error) {
  if (daemons.get(key) === worker) daemons.delete(key);
  if (worker.idleTimer) {
    clearTimeout(worker.idleTimer);
    worker.idleTimer = null;
  }
  terminateDaemonProcess(worker, { graceful: !error });
  for (const pending of worker.pending.values()) {
    clearTimeout(pending.timer);
    pending.reject(error || new FactDataError("local_query_failed", "Local Fact OS worker closed before completing this read. No legacy data was substituted."));
  }
  worker.pending.clear();
}

function touchDaemonIdle(key, worker) {
  if (worker.idleTimer) clearTimeout(worker.idleTimer);
  if (worker.pending.size === 0) {
    unrefDaemon(worker);
    worker.idleTimer = setTimeout(() => {
      if (worker.pending.size === 0) destroyDaemon(key, worker);
    }, DAEMON_IDLE_MS);
    worker.idleTimer.unref?.();
  }
}

function getOrCreateDaemon(info, generationKey) {
  ensureStaleTempSweepScheduled();
  const key = `${generationKey || info.root}|${info.leaseRoot}|${info.tempRoot}|${info.python}`;
  let worker = daemons.get(key);
  if (worker && !worker.closed) {
    daemons.delete(key);
    daemons.set(key, worker);
    return { key, worker };
  }
  while (daemons.size >= MAX_DAEMONS) {
    const oldestKey = daemons.keys().next().value;
    const oldest = daemons.get(oldestKey);
    if (oldest && oldest.pending.size === 0) {
      destroyDaemon(oldestKey, oldest);
    } else {
      break;
    }
  }
  const child = spawn(info.python, ["-m", "fact_os.rpc", "--root", info.root, "--daemon"], {
    cwd: projectRoot,
    env: info.env,
    stdio: ["pipe", "pipe", "pipe"],
  });
  worker = {
    child,
    buffer: "",
    closed: false,
    pending: new Map(),
    idleTimer: null,
    termTimer: null,
    killTimer: null,
  };
  child.stderr.resume();
  child.stdin.on("error", () => {});
  child.stdout.setEncoding("utf8");
  child.stdout.on("data", chunk => {
    worker.buffer += chunk;
    if (Buffer.byteLength(worker.buffer, "utf8") > 64 * 1024 * 1024) {
      worker.closed = true;
      destroyDaemon(key, worker, new FactDataError("local_result_too_large", "Narrow the local data query."));
      return;
    }
    let newlineIndex;
    while ((newlineIndex = worker.buffer.indexOf("\n")) !== -1) {
      const line = worker.buffer.slice(0, newlineIndex);
      worker.buffer = worker.buffer.slice(newlineIndex + 1);
      if (!line.trim()) continue;
      let parsed;
      try {
        parsed = JSON.parse(line);
      } catch {
        worker.closed = true;
        destroyDaemon(key, worker, new FactDataError("local_query_failed", "Local Fact OS returned invalid JSON. No legacy data was substituted."));
        return;
      }
      const entry = worker.pending.get(parsed?.id);
      if (!entry) continue;
      worker.pending.delete(parsed.id);
      clearTimeout(entry.timer);
      touchDaemonIdle(key, worker);
      const response = parsed.response;
      if (response?.ok) {
        entry.resolve(response.result);
      } else {
        entry.reject(new FactDataError(
          response?.error?.code || "local_data_unavailable",
          response?.error?.message || "Local data is unavailable; sync separately.",
        ));
      }
    }
  });
  child.on("error", () => {
    worker.closed = true;
    destroyDaemon(key, worker, new FactDataError("local_runtime_unavailable", "Fact OS Python runtime is unavailable. Run the local setup before starting the app."));
  });
  child.on("close", code => {
    worker.closed = true;
    clearTerminationTimers(worker);
    destroyDaemon(key, worker, new FactDataError("local_query_failed", `Local Fact OS could not complete this read (${code ?? "interrupted"}). No legacy data was substituted.`));
  });
  daemons.set(key, worker);
  touchDaemonIdle(key, worker);
  return { key, worker };
}

function runRequest(request) {
  const info = resolvePythonAndEnv();
  const { key, worker } = getOrCreateDaemon(info, cachedGeneration);
  return new Promise((resolve, reject) => {
    const id = ++daemonReqSeq;
    refDaemon(worker);
    if (worker.idleTimer) {
      clearTimeout(worker.idleTimer);
      worker.idleTimer = null;
    }
    const timer = setTimeout(() => {
      worker.pending.delete(id);
      worker.closed = true;
      destroyDaemon(key, worker, new FactDataError("local_query_timeout", "Local Fact OS query timed out; no provider fallback was used."));
      reject(new FactDataError("local_query_timeout", "Local Fact OS query timed out; no provider fallback was used."));
    }, 120_000);
    worker.pending.set(id, { resolve, reject, timer });
    try {
      worker.child.stdin.write(JSON.stringify({ id, payload: request }) + "\n");
    } catch {
      worker.pending.delete(id);
      clearTimeout(timer);
      worker.closed = true;
      destroyDaemon(key, worker);
      runRequestOnce(request, info).then(resolve, reject);
    }
  });
}

function runRequestOnce(request, info = resolvePythonAndEnv()) {
  return new Promise((resolve, reject) => {
    const child = spawn(info.python, ["-m", "fact_os.rpc", "--root", info.root], {
      cwd: projectRoot,
      env: info.env,
      stdio: ["pipe", "pipe", "pipe"]
    });
    let output = ""; let finished = false;
    const finish = (error, value) => {
      if (finished) return;
      finished = true; clearTimeout(timer);
      if (error) reject(error); else resolve(value);
    };
    const timer = setTimeout(() => {
      child.kill();
      finish(new FactDataError("local_query_timeout", "Local Fact OS query timed out; no provider fallback was used."));
    }, 120_000);
    child.stdout.on("data", (data) => {
      output += data;
      if (Buffer.byteLength(output) > 64 * 1024 * 1024) {
        child.kill(); finish(new FactDataError("local_result_too_large", "Narrow the local data query."));
      }
    });
    child.stderr.resume(); // Never return subprocess paths, environment, or traceback to clients.
    child.on("error", () => finish(new FactDataError("local_runtime_unavailable", "Fact OS Python runtime is unavailable. Run the local setup before starting the app.")));
    child.on("close", (code) => {
      if (finished) return;
      try {
        const response = JSON.parse(output);
        if (response.ok) finish(null, response.result);
        else finish(new FactDataError(response.error?.code || "local_data_unavailable", response.error?.message || "Local data is unavailable; sync separately."));
      } catch {
        finish(new FactDataError("local_query_failed", `Local Fact OS could not complete this read (${code ?? "interrupted"}). No legacy data was substituted.`));
      }
    });
    child.stdin.on("error", () => {});
    child.stdin.end(JSON.stringify(request));
  });
}

export const __factRepositoryTestInternals = {
  resolveTempRoot,
  resolvePythonAndEnv,
  sweepStaleFactQueryTemps,
};
