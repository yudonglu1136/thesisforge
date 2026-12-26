import fs from "node:fs";
import path from "node:path";
import { fileURLToPath } from "node:url";

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const ARTIFACT_PATH = path.join(__dirname, "config", "us-market-quality-dashboard.json");

const FRED_SERIES_URLS = Object.freeze({
  dfii10: "https://fred.stlouisfed.org/graph/fredgraph.csv?id=DFII10",
  dfii30: "https://fred.stlouisfed.org/graph/fredgraph.csv?id=DFII30"
});
const LIVE_TIPS_TTL_MS = 6 * 60 * 60 * 1000; // 6h fresh window (FRED updates once per US business day)
const LIVE_TIPS_FETCH_TIMEOUT_MS = 6_000;

let cachedArtifact = null;
let liveTipsCache = null; // { dfii10, dfii30, fetchedAt, expiresAt }
let liveTipsInFlight = null;

function readBaseArtifact() {
  if (!cachedArtifact) {
    if (!fs.existsSync(ARTIFACT_PATH)) return null;
    cachedArtifact = JSON.parse(fs.readFileSync(ARTIFACT_PATH, "utf8"));
  }
  return cachedArtifact;
}

export function parseLatestFredCsvObservation(csvText) {
  const lines = String(csvText || "").trim().split(/\r?\n/);
  for (let i = lines.length - 1; i >= 1; i -= 1) {
    const raw = lines[i].trim();
    if (!raw) continue;
    const [dateStr, valStr] = raw.split(",");
    if (!/^\d{4}-\d{2}-\d{2}$/.test(String(dateStr || "").trim())) continue;
    const trimmedVal = String(valStr || "").trim();
    if (!trimmedVal || trimmedVal === ".") continue;
    const num = Number(trimmedVal);
    if (!Number.isFinite(num) || num < -5 || num > 15) continue;
    return {
      date: dateStr.trim(),
      valuePct: Number(num.toFixed(2))
    };
  }
  return null;
}

async function fetchFredSeries(url, fetchImpl) {
  const controller = typeof AbortController !== "undefined" ? new AbortController() : null;
  const timer = controller
    ? setTimeout(() => controller.abort(), LIVE_TIPS_FETCH_TIMEOUT_MS)
    : null;
  if (timer?.unref) timer.unref();
  try {
    const res = await fetchImpl(url, {
      headers: { "user-agent": "ThesisForge/1.0 (+https://www.thesisforge.tech)" },
      ...(controller ? { signal: controller.signal } : {})
    });
    if (!res?.ok) return null;
    const text = await res.text();
    return parseLatestFredCsvObservation(text);
  } catch {
    return null;
  } finally {
    if (timer) clearTimeout(timer);
  }
}

function isLiveFredDisabled() {
  return (
    process.env.FRED_LIVE_DISABLED === "1" ||
    process.env.NODE_ENV === "test" ||
    process.env.NODE_TEST_CONTEXT !== undefined
  );
}

export async function refreshLiveTipsYields({
  force = false,
  fetchImpl = globalThis.fetch
} = {}) {
  const now = Date.now();
  if (!force && liveTipsCache && now < liveTipsCache.expiresAt) {
    return liveTipsCache;
  }
  if (!force && isLiveFredDisabled()) {
    return liveTipsCache;
  }
  if (typeof fetchImpl !== "function") {
    return liveTipsCache;
  }
  if (liveTipsInFlight && !force) {
    return liveTipsInFlight;
  }
  const run = (async () => {
    const [dfii10, dfii30] = await Promise.all([
      fetchFredSeries(FRED_SERIES_URLS.dfii10, fetchImpl),
      fetchFredSeries(FRED_SERIES_URLS.dfii30, fetchImpl)
    ]);
    const fetchedAt = new Date().toISOString();
    if (dfii10 || dfii30) {
      liveTipsCache = {
        dfii10: dfii10
          ? { ...dfii10, live: true, source: "FRED DFII10", fetchedAt }
          : (liveTipsCache?.dfii10 || null),
        dfii30: dfii30
          ? { ...dfii30, live: true, source: "FRED DFII30", fetchedAt }
          : (liveTipsCache?.dfii30 || null),
        fetchedAt,
        expiresAt: Date.now() + LIVE_TIPS_TTL_MS
      };
    } else if (liveTipsCache) {
      // Back off retries for 15 minutes when FRED is temporarily unreachable
      liveTipsCache = { ...liveTipsCache, expiresAt: Date.now() + 15 * 60 * 1000 };
    }
    return liveTipsCache;
  })();

  liveTipsInFlight = run.finally(() => {
    if (liveTipsInFlight === run) liveTipsInFlight = null;
  });
  return liveTipsInFlight;
}

function applyLiveTipsOverlay(base, live) {
  if (!live?.dfii10 && !live?.dfii30) return base;
  const liveDfii10 = live.dfii10;
  const liveDfii30 = live.dfii30;
  const snapshotDfii10 = base.dfii10 || null;
  const useLive10 =
    liveDfii10 &&
    (!snapshotDfii10?.date || liveDfii10.date >= snapshotDfii10.date);

  const nextDfii10 = useLive10
    ? {
        date: liveDfii10.date,
        valuePct: liveDfii10.valuePct,
        live: true,
        source: "FRED DFII10",
        fetchedAt: liveDfii10.fetchedAt
      }
    : snapshotDfii10;

  const nextDfii30 = liveDfii30
    ? {
        date: liveDfii30.date,
        valuePct: liveDfii30.valuePct,
        live: true,
        source: "FRED DFII30",
        fetchedAt: liveDfii30.fetchedAt
      }
    : (base.dfii30 || null);

  const effective10 = Number(nextDfii10?.valuePct);
  const nextScopes = {};
  for (const [k, sc] of Object.entries(base.scopes || {})) {
    const kpis = sc?.kpis ? { ...sc.kpis } : {};
    if (Number.isFinite(effective10)) {
      kpis.dfii10Pct = Number(effective10.toFixed(2));
      const fcfYield = Number(kpis.fcfYieldPct);
      if (Number.isFinite(fcfYield)) {
        const erp = Number((fcfYield - effective10).toFixed(2));
        kpis.cashErpPct = erp;
        kpis.cashErpDualGateOk = effective10 < 2.5 && erp >= 1.0;
      }
    }
    nextScopes[k] = { ...sc, kpis };
  }

  return {
    ...base,
    dfii10: nextDfii10,
    ...(nextDfii30 ? { dfii30: nextDfii30 } : {}),
    scopes: nextScopes
  };
}

function formatScopeResult(artifact, scope) {
  const cleanScope = String(scope || "").trim().toLowerCase();
  if (cleanScope && artifact.scopes?.[cleanScope]) {
    return {
      ok: true,
      version: artifact.version,
      generatedAt: artifact.generatedAt,
      latestQuarter: artifact.latestQuarter,
      dfii10: artifact.dfii10,
      ...(artifact.dfii30 ? { dfii30: artifact.dfii30 } : {}),
      thresholds: artifact.thresholds,
      selectedScope: cleanScope,
      scope: artifact.scopes[cleanScope],
      sectorContributions: artifact.sectorContributions,
      top10MegaCaps: artifact.top10MegaCaps
    };
  }
  return {
    ok: true,
    ...artifact
  };
}

export function loadUsMarketQualityDashboard({ scope = null } = {}) {
  const base = readBaseArtifact();
  if (!base) {
    return {
      ok: false,
      error: "us_market_quality_missing",
      message: "US market quality dashboard snapshot has not been built."
    };
  }
  // Quietly trigger background refresh when cache is cold/expired (never blocks sync callers)
  if (!isLiveFredDisabled() && (!liveTipsCache || Date.now() >= liveTipsCache.expiresAt)) {
    void refreshLiveTipsYields().catch(() => {});
  }
  const merged = applyLiveTipsOverlay(base, liveTipsCache);
  return formatScopeResult(merged, scope);
}

export async function loadUsMarketQualityDashboardLive({
  scope = null,
  force = false,
  fetchImpl = globalThis.fetch
} = {}) {
  const base = readBaseArtifact();
  if (!base) {
    return {
      ok: false,
      error: "us_market_quality_missing",
      message: "US market quality dashboard snapshot has not been built."
    };
  }
  const live = await refreshLiveTipsYields({ force, fetchImpl }).catch(() => liveTipsCache);
  const merged = applyLiveTipsOverlay(base, live);
  return formatScopeResult(merged, scope);
}

export function resetUsMarketQualityCacheForTests() {
  cachedArtifact = null;
  liveTipsCache = null;
  liveTipsInFlight = null;
}
