import fs from "node:fs";
import path from "node:path";
import { fileURLToPath } from "node:url";

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const SNAPSHOT_PATH = path.join(__dirname, "config", "dbmf-kmlm-daily-snapshot.json");
const LIVE_ENDPOINT =
  process.env.DBMF_KMLM_LIVE_URL || "https://dbmf-cta-tracker.vercel.app/api/live";
const LIVE_TTL_MS = 15 * 60 * 1000;

let bundledCache = null;
let liveOverlayCache = { fetchedAt: 0, payload: null, source: "bundled_snapshot" };
let inFlightRefresh = null;

function readBundledSnapshot() {
  if (bundledCache) return bundledCache;
  if (!fs.existsSync(SNAPSHOT_PATH)) {
    return null;
  }
  bundledCache = JSON.parse(fs.readFileSync(SNAPSHOT_PATH, "utf8"));
  return bundledCache;
}

function buildJointCtaDiagnosis(dataset) {
  const dbmf = dataset?.dbmf?.latest || {};
  const kmlm = dataset?.kmlm?.latest || {};
  const intel = dataset?.intelligence || {};
  const eqNetDbmf = Number(dbmf?.sectorNet?.Equities || 0);
  const ratesNetDbmf = Number(dbmf?.sectorNet?.Rates || 0);
  const ratesNetKmlm = Number(kmlm?.sectorNet?.Rates || 0);
  const cmdNetKmlm = Number(kmlm?.sectorNet?.Commodities || 0);
  const fxNetDbmf = Number(dbmf?.sectorNet?.FX || 0);
  const fxNetKmlm = Number(kmlm?.sectorNet?.FX || 0);
  const flips = Array.isArray(intel.recentFlips) ? intel.recentFlips : [];
  const criticalAlerts = (Array.isArray(intel.alerts) ? intel.alerts : []).filter(
    (a) => a.severity === "CRITICAL" || a.severity === "HIGH"
  );

  // Relative CTA momentum over trailing 60 trading sessions if benchmarks exist
  const dbmfSeries = Array.isArray(dataset?.benchmarks?.DBMF) ? dataset.benchmarks.DBMF : [];
  const spySeries = Array.isArray(dataset?.benchmarks?.SPY) ? dataset.benchmarks.SPY : [];
  let dbmf60dPct = null;
  let spy60dPct = null;
  if (dbmfSeries.length >= 61) {
    const a = Number(dbmfSeries[dbmfSeries.length - 61]?.close || 0);
    const b = Number(dbmfSeries[dbmfSeries.length - 1]?.close || 0);
    if (a > 0 && b > 0) dbmf60dPct = Number((((b / a) - 1) * 100).toFixed(2));
  }
  if (spySeries.length >= 61) {
    const a = Number(spySeries[spySeries.length - 61]?.close || 0);
    const b = Number(spySeries[spySeries.length - 1]?.close || 0);
    if (a > 0 && b > 0) spy60dPct = Number((((b / a) - 1) * 100).toFixed(2));
  }

  let postureCode = "ACCUMULATE_CALM";
  let postureZh = "常态低波攒仓期 · CTA 仍顺趋势偏多";
  let postureEn = "Calm Accumulation · CTAs Trend-Long";
  let actionZh =
    "DBMF 美股敞口仍为净多且无系统性空翻，适合按常规节奏定投或分批补足 CTA 压舱石，暂未触发慢熊止盈换股点位。";
  let actionEn =
    "DBMF remains net-long equities without systemic short flips; accumulate CTA steadily as ballast — no slow-bear harvest trigger yet.";

  if (eqNetDbmf <= -10.0 && (dbmf60dPct ?? 0) >= 6.0 && (spy60dPct ?? 0) <= -8.0) {
    postureCode = "SLOW_BEAR_HARVEST_WATCH";
    postureZh = "慢熊对冲兑现期 · 关注 S9 止盈换 QQQ 窗口";
    postureEn = "Slow-Bear Hedge Payoff · Watch S9 Equity Harvest";
    actionZh =
      "DBMF 已翻空股指且 CTA 相对美股跑出显著危机超额，符合慢熊对冲兑现特征；若 QQQ 深度回撤持续满足时间条件，准备分批兑现 CTA 换入折价核心股指。";
    actionEn =
      "DBMF has flipped short equities while CTA delivers strong crisis alpha; monitor S9 duration rules to rotate CTA gains into discounted equities.";
  } else if (eqNetDbmf < 0 || criticalAlerts.length >= 2) {
    postureCode = "DEFENSIVE_FLIP_ACTIVE";
    postureZh = "趋势翻转警戒 · CTA 正在转向防守对冲";
    postureEn = "Trend Flip Alert · CTAs Turning Defensive";
    actionZh =
      "监测到多空方向翻转或股指敞口转负，CTA 对冲引擎开始启动保护；持有 CTA 仓位切勿提前下车，新入金放缓激进加杠杆。";
    actionEn =
      "Directional flips or negative equity positioning detected; hold existing CTA hedges and avoid adding aggressive leverage.";
  }

  return {
    postureCode,
    postureZh,
    postureEn,
    actionZh,
    actionEn,
    metrics: {
      dbmfEquityNetPct: Number(eqNetDbmf.toFixed(1)),
      dbmfRatesNetPct: Number(ratesNetDbmf.toFixed(1)),
      kmlmRatesNetPct: Number(ratesNetKmlm.toFixed(1)),
      kmlmCommoditiesNetPct: Number(cmdNetKmlm.toFixed(1)),
      dbmfFxNetPct: Number(fxNetDbmf.toFixed(1)),
      kmlmFxNetPct: Number(fxNetKmlm.toFixed(1)),
      dbmf60dReturnPct: dbmf60dPct,
      spy60dReturnPct: spy60dPct,
      recentFlipCount: flips.length,
      highAlertCount: criticalAlerts.length
    }
  };
}

function deduplicateRecentFlips(rawFlips, maxAgeDays = 60) {
  if (!Array.isArray(rawFlips) || rawFlips.length === 0) return [];
  const cutoffMs = Date.now() - maxAgeDays * 86400 * 1000;
  const sorted = [...rawFlips].sort((a, b) =>
    String(b?.date || "").localeCompare(String(a?.date || ""))
  );
  const seen = new Set();
  const out = [];
  for (const f of sorted) {
    const key = `${String(f?.fund || "").toUpperCase()}:${String(f?.key || f?.enName || "").toUpperCase()}`;
    if (seen.has(key)) continue;
    const ts = Date.parse(String(f?.date || ""));
    if (Number.isFinite(ts) && ts < cutoffMs && out.length >= 4) continue;
    seen.add(key);
    out.push(f);
  }
  return out;
}

function shapeResponse(dataset, source, fetchedAt) {
  const dbmfLatest = dataset?.dbmf?.latest || null;
  const kmlmLatest = dataset?.kmlm?.latest || null;
  const intel = dataset?.intelligence || {};
  const meta = dataset?.meta || {};
  const dedupedFlips = deduplicateRecentFlips(intel.recentFlips || [], 60);
  const cleanDataset = {
    ...dataset,
    intelligence: {
      ...intel,
      recentFlips: dedupedFlips
    }
  };

  return {
    ok: true,
    source,
    fetchedAt,
    meta: {
      generatedAt: meta.generatedAt || fetchedAt,
      dbmfLatestDate: dbmfLatest?.date || meta.dbmfLatestDate || "",
      kmlmLatestDate: kmlmLatest?.date || meta.kmlmLatestDate || "",
      dbmfSnapshotCount: meta.dbmfSnapshotCount || 0,
      kmlmSnapshotCount: meta.kmlmSnapshotCount || 0
    },
    jointDiagnosis: buildJointCtaDiagnosis(cleanDataset),
    intelligence: {
      marketSnapshot: intel.marketSnapshot || {},
      alerts: (intel.alerts || []).slice(0, 10),
      insights: (intel.insights || []).slice(0, 6),
      crossMatrix: intel.crossMatrix || [],
      recentFlips: dedupedFlips.slice(0, 12),
      dbmfDeltasPrev: (intel.dbmfDeltasPrev || []).slice(0, 12),
      dbmfBaselineDate: intel.dbmfBaselineDate || "",
      kmlmDeltas1d: (intel.kmlmDeltas1d || []).slice(0, 12),
      kmlmPrev1dDate: intel.kmlmPrev1dDate || "",
      kmlmDeltas1w: (intel.kmlmDeltas1w || []).slice(0, 12),
      kmlmPrev1wDate: intel.kmlmPrev1wDate || ""
    },
    dbmf: {
      latest: dbmfLatest
        ? {
            fund: "DBMF",
            date: dbmfLatest.date,
            aum: dbmfLatest.aum,
            grossExposure: dbmfLatest.grossExposure,
            netExposure: dbmfLatest.netExposure,
            longExposure: dbmfLatest.longExposure,
            shortExposure: dbmfLatest.shortExposure,
            futuresCount: dbmfLatest.futuresCount,
            sectorNet: dbmfLatest.sectorNet || {},
            sectorGross: dbmfLatest.sectorGross || {},
            positions: dbmfLatest.positions || []
          }
        : null
    },
    kmlm: {
      latest: kmlmLatest
        ? {
            fund: "KMLM",
            date: kmlmLatest.date,
            aum: kmlmLatest.aum,
            grossExposure: kmlmLatest.grossExposure,
            netExposure: kmlmLatest.netExposure,
            longExposure: kmlmLatest.longExposure,
            shortExposure: kmlmLatest.shortExposure,
            futuresCount: kmlmLatest.futuresCount,
            sectorNet: kmlmLatest.sectorNet || {},
            sectorGross: kmlmLatest.sectorGross || {},
            positions: kmlmLatest.positions || []
          }
        : null
    }
  };
}

async function fetchLiveOverlay({ fetchImpl = globalThis.fetch, timeoutMs = 4500 } = {}) {
  const controller = new AbortController();
  const timer = setTimeout(() => controller.abort(), timeoutMs);
  timer.unref?.();
  try {
    const resp = await fetchImpl(LIVE_ENDPOINT, {
      headers: { accept: "application/json" },
      signal: controller.signal
    });
    if (!resp.ok) return null;
    const json = await resp.json();
    if (!json?.ok || (!json.dbmf && !json.kmlm)) return null;
    return json;
  } catch {
    return null;
  } finally {
    clearTimeout(timer);
  }
}

export async function loadDbmfKmlmDaily({
  fetchImpl = globalThis.fetch,
  allowLiveRefresh = process.env.NODE_ENV !== "test"
} = {}) {
  const base = readBundledSnapshot();
  if (!base) {
    return {
      ok: false,
      error: "dbmf_kmlm_snapshot_missing",
      message: "DBMF x KMLM snapshot is not available."
    };
  }

  const nowMs = Date.now();
  const stale = nowMs - liveOverlayCache.fetchedAt > LIVE_TTL_MS;

  if (allowLiveRefresh && stale && !inFlightRefresh) {
    // Non-blocking background refresh so user requests never stall on upstream
    // scraping (Business Plan Section 6.1 X viral spike shield).
    inFlightRefresh = fetchLiveOverlay({ fetchImpl })
      .then((live) => {
        if (live) {
          const merged = {
            ...base,
            dbmf: live.dbmf ? { ...base.dbmf, latest: live.dbmf } : base.dbmf,
            kmlm: live.kmlm ? { ...base.kmlm, latest: live.kmlm } : base.kmlm
          };
          liveOverlayCache = {
            fetchedAt: Date.now(),
            payload: shapeResponse(merged, "live_merged", live.fetchedAt || new Date().toISOString()),
            source: "live_merged"
          };
        } else {
          liveOverlayCache = {
            fetchedAt: Date.now(),
            payload: shapeResponse(base, "bundled_snapshot", base?.meta?.generatedAt || new Date().toISOString()),
            source: "bundled_snapshot"
          };
        }
      })
      .finally(() => {
        inFlightRefresh = null;
      });
  }

  if (liveOverlayCache.payload) {
    return liveOverlayCache.payload;
  }
  return shapeResponse(base, "bundled_snapshot", base?.meta?.generatedAt || new Date().toISOString());
}

export function resetDbmfKmlmCacheForTests() {
  bundledCache = null;
  liveOverlayCache = { fetchedAt: 0, payload: null, source: "bundled_snapshot" };
  inFlightRefresh = null;
}
