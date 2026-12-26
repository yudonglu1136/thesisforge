import {
  loadCrisisObservatoryDashboardLive,
  loadCrisisObservatoryPitSnapshotLive
} from "./crisisObservatory.js";
import { loadTailVolSurfaceLive } from "./tailVolSurface.js";
import { loadCtaFlowRadarDashboardLive } from "./ctaFlowRadar.js";
import { loadDbmfKmlmDaily } from "./dbmfKmlmDaily.js";
import {
  loadUsMarketQualityDashboard,
  loadUsMarketQualityDashboardLive
} from "./usMarketQuality.js";
import { evaluateV5LifecyclePlan, loadFireMatrixData } from "./fireLifecycleService.js";
import {
  loadGuruCopycatPlaybookDashboardLive,
  loadGuruCopycatPlaybookSnapshot
} from "./guruCopycatPlaybook.js";
import {
  institutional13fInsightDetail,
  institutional13fInsights,
  institutional13fSectorDetail
} from "./institutional13fInsights.js";
import {
  buildGuruHoldingsMatrix,
  opportunityCompanySummary
} from "./investmentOpportunities.js";
import { guruStudy } from "./investmentGuruStudy.js";
import {
  buildFundamentalCompany,
  warmFundamentalUniverse
} from "./fundamentalResearch.js";
import { buildDividendResearch } from "./dividendResearch.js";
import { researchCompanies } from "./investmentCompanies.js";
import { loadGuruDashboard } from "./secClient.js";
import { getTipsCatalogSnapshot } from "./tipsCatalog.js";
import { gurus } from "./gurus.js";
import {
  FOUNDING_MEMBER_SEAT_CAP,
  countFoundingMembers,
  mountPublicBillingPlansRoute
} from "./auth/entitlements.js";
import {
  buildAnonymousVisitorId,
  mountPublicTelemetryRoutes,
  recordTelemetryEvent
} from "./analytics/retentionTelemetry.js";
import { mountDigestSubscriptionRoutes } from "./digestSubscriptions.js";
import { mountMcpRoutes } from "./mcpServer.js";
import { mountGeoDiscoverabilityRoutes } from "./geoDiscoverability.js";

const PARTNER_REDIRECT_DEFAULTS = Object.freeze({
  ibkr: {
    envKey: "AFFILIATE_IBKR_URL",
    fallbackUrl: "https://www.interactivebrokers.com/"
  },
  schwab: {
    envKey: "AFFILIATE_SCHWAB_URL",
    fallbackUrl: "https://www.schwab.com/international"
  },
  wise: {
    envKey: "AFFILIATE_WISE_URL",
    fallbackUrl: "https://wise.com/"
  },
  tradingview: {
    envKey: "AFFILIATE_TRADINGVIEW_URL",
    fallbackUrl: "https://www.tradingview.com/"
  }
});

export const PUBLIC_EDGE_CACHE_HEADER =
  "public, s-maxage=300, stale-while-revalidate=3600";

const VERDICT_CACHE_TTL_MS = 2 * 60_000;
const VERDICT_STALE_MAX_MS = 15 * 60_000;
let verdictCache = null;
let verdictInFlight = null;

const TICKER_SNAPSHOT_TTL_MS = 10 * 60_000;
const TICKER_SNAPSHOT_MAX_ENTRIES = 200;
const tickerSnapshotCache = new Map();
const tickerSnapshotInFlight = new Map();

async function computePublicVerdictPayload() {
  const asOf = safeAsOf();
  const [crisis, cta, dbmf, macro] = await Promise.all([
    loadCrisisObservatoryDashboardLive({ asOf }).catch(() => null),
    loadCtaFlowRadarDashboardLive({ asOf, asset: "SPY", horizon: "10D" }).catch(() => null),
    loadDbmfKmlmDaily().catch(() => null),
    loadUsMarketQualityDashboardLive().catch(() => loadUsMarketQualityDashboard())
  ]);
  const verdict = buildThreeSecondVerdict({ crisis, cta, dbmf, macro });
  const claimed = countFoundingMembers();
  return {
    ok: true,
    asOf,
    verdict,
    foundingSeats: {
      cap: FOUNDING_MEMBER_SEAT_CAP,
      claimed,
      remaining: Math.max(0, FOUNDING_MEMBER_SEAT_CAP - claimed)
    }
  };
}

async function loadPublicVerdictCached() {
  const now = Date.now();
  if (verdictCache && now < verdictCache.expiresAt) {
    return verdictCache.value;
  }
  if (verdictCache && now < verdictCache.staleUntil) {
    if (!verdictInFlight) {
      verdictInFlight = computePublicVerdictPayload()
        .then((value) => {
          verdictCache = {
            value,
            expiresAt: Date.now() + VERDICT_CACHE_TTL_MS,
            staleUntil: Date.now() + VERDICT_STALE_MAX_MS
          };
          return value;
        })
        .catch(() => verdictCache?.value)
        .finally(() => {
          verdictInFlight = null;
        });
    }
    return verdictCache.value;
  }
  if (verdictInFlight) return verdictInFlight;
  verdictInFlight = computePublicVerdictPayload()
    .then((value) => {
      verdictCache = {
        value,
        expiresAt: Date.now() + VERDICT_CACHE_TTL_MS,
        staleUntil: Date.now() + VERDICT_STALE_MAX_MS
      };
      return value;
    })
    .finally(() => {
      verdictInFlight = null;
    });
  return verdictInFlight;
}

export function startPublicTerminalWarmup({ getInvestmentService = () => null } = {}) {
  const timer = setTimeout(async () => {
    try {
      await loadUsMarketQualityDashboardLive().catch(() => {});
      await loadPublicVerdictCached().catch(() => {});
      await Promise.resolve(loadFireMatrixData()).catch(() => {});
      const svc = getInvestmentService();
      const asOf = safeAsOf();
      if (svc?.source) {
        await Promise.resolve(buildGuruHoldingsMatrix(svc.source, asOf, null)).catch(() => {});
        await Promise.resolve(
          institutional13fInsights(svc.source, asOf, { scope: "all", limit: 80 })
        ).catch(() => {});
        // Warm fundamental universe in background so peerContext & flagship tickers hit <150ms
        await warmFundamentalUniverse(asOf).catch(() => {});
        for (const ticker of ["NVDA", "AAPL", "MSFT", "GOOGL", "META"]) {
          await buildFundamentalCompany(svc.source, ticker, asOf, { fastPeer: true }).catch(() => {});
        }
      }
    } catch {
      // Warmup is strictly best-effort and never affects server health.
    }
  }, 3000);
  timer.unref?.();
  return timer;
}

function safeAsOf(raw) {
  const s = String(raw || "").trim();
  if (/^\d{4}-\d{2}-\d{2}$/.test(s)) return s;
  return new Date().toISOString().slice(0, 10);
}

function setPublicEdgeCache(response, header = PUBLIC_EDGE_CACHE_HEADER) {
  response.setHeader("Cache-Control", header);
  response.setHeader("CDN-Cache-Control", header);
}

export function buildThreeSecondVerdict({ crisis, cta, dbmf, macro }) {
  const live = crisis?.live_cockpit || {};
  const vix = Number(live?.market?.vix ?? 17);
  const vr = Number(live?.market?.vix_ratio ?? 0.9);
  const qqqDd = Number(live?.market?.qqq_dd252_pct ?? -2);
  const slots = Number(live?.actionable_m7g_slots ?? 0);
  const tpArmed = Boolean(live?.take_profit_v2?.tranche1_triggered);

  const ndxKpi = macro?.scopes?.nasdaq100?.kpis || {};
  const erp = Number(ndxKpi?.cashErpPct ?? 1.2);
  const netBb = Number(ndxKpi?.ttmNetBuybackPct ?? 0.8);
  const belowFloor = Boolean(ndxKpi?.netBuybackBelowFloor);

  const dbmfDiag = dbmf?.jointDiagnosis || {};
  const dbmfEq = Number(dbmfDiag?.metrics?.dbmfEquityNetPct ?? 20);
  const flips = Number(dbmfDiag?.metrics?.recentFlipCount ?? 0);

  const ctaScore = Number(cta?.live?.score ?? cta?.summary?.latestScore ?? 0);

  let tone = "mint";
  let badgeZh = "常态低波 · 纪律定投";
  let badgeEn = "Calm Regime · Steady DCA";
  let headlineZh = "";
  let headlineEn = "";

  if (tpArmed || vix >= 35 || vr >= 1.08) {
    tone = "coral";
    badgeZh = "恐慌警报 · 检查 Put 止盈与抄底";
    badgeEn = "Stress Alert · Check Put TP & Dip";
    headlineZh = `VIX ${vix.toFixed(1)}（期限比 ${vr.toFixed(2)}）进入高危恐慌区，CTA 与保护性 Put 进入兑现阶段，新资金严控杠杆、按规则分批低吸核心资产。`;
    headlineEn = `VIX ${vix.toFixed(1)} (ratio ${vr.toFixed(2)}) signals acute stress; protective puts and CTA hedges are working — avoid margin and scale into discounted core equities by rule.`;
  } else if (slots >= 1 || dbmfEq < 0 || flips >= 3) {
    tone = "amber";
    badgeZh = "结构警示 · 防守对冲开启";
    badgeEn = "Caution · Defensive Hedges Active";
    headlineZh = `危机雷达或 CTA 机构（DBMF 股指净敞口 ${dbmfEq.toFixed(0)}%）出现防守翻转，保留既有对冲舱位，新入金放缓加仓节奏。`;
    headlineEn = `Crisis sensors or CTA positioning (DBMF equity net ${dbmfEq.toFixed(0)}%) show defensive shifts; hold hedges and pace new equity deployments.`;
  } else if (belowFloor || erp < 1.0) {
    tone = "amber";
    badgeZh = "短稳长贵 · 常规配置勿追高杠杆";
    badgeEn = "Calm Now, Rich Valuation · No Leverage";
    headlineZh = `短期无恐慌（VIX ${vix.toFixed(1)}）、DBMF 仍偏多（股指 ${dbmfEq.toFixed(0)}%），但纳指扣 SBC 净回购 ${netBb.toFixed(2)}% / Cash ERP ${erp >= 0 ? "+" : ""}${erp.toFixed(2)}% 偏贵 → 新入金按常规节奏配置，严禁加杠杆追高。`;
    headlineEn = `Short-term calm (VIX ${vix.toFixed(1)}) with DBMF net-long (${dbmfEq.toFixed(0)}%), but Nasdaq ex-SBC net buyback (${netBb.toFixed(2)}%) & Cash ERP (${erp >= 0 ? "+" : ""}${erp.toFixed(2)}%) are tight — invest steadily with zero new leverage.`;
  } else {
    tone = "mint";
    badgeZh = "双绿灯 · 健康盈利牛";
    badgeEn = "Green Light · Healthy Earnings Bull";
    headlineZh = `短期低波（VIX ${vix.toFixed(1)}）、CTA 顺趋势偏多（DBMF 股指 ${dbmfEq.toFixed(0)}%），纳指 Cash ERP ${erp >= 0 ? "+" : ""}${erp.toFixed(2)}% 且扣 SBC 净回购 ${netBb.toFixed(2)}% 稳健 → 按计划定投核心股指与常态压舱石。`;
    headlineEn = `Low volatility (VIX ${vix.toFixed(1)}), CTAs trend-long (DBMF equity ${dbmfEq.toFixed(0)}%), and Nasdaq Cash ERP (${erp >= 0 ? "+" : ""}${erp.toFixed(2)}%) + net buyback (${netBb.toFixed(2)}%) stay healthy — stay the course on core compounding.`;
  }

  return {
    tone,
    badgeZh,
    badgeEn,
    headlineZh,
    headlineEn,
    telemetry: {
      vix: Number(vix.toFixed(2)),
      vixRatio: Number(vr.toFixed(3)),
      qqqDd252Pct: Number(qqqDd.toFixed(2)),
      crisisSlots: slots,
      dbmfEquityNetPct: dbmfEq,
      recentFlips: flips,
      ctaScore: Number(ctaScore.toFixed(2)),
      nasdaqCashErpPct: erp,
      nasdaqNetBuybackPct: netBb,
      netBuybackQuarter: macro?.latestQuarter || null,
      netBuybackQuarterShort: (() => {
        const q = String(macro?.latestQuarter || "");
        const m = Number(q.slice(5, 7));
        if (m >= 1 && m <= 3) return "Q1";
        if (m >= 4 && m <= 6) return "Q2";
        if (m >= 7 && m <= 9) return "Q3";
        if (m >= 10 && m <= 12) return "Q4";
        return "Q3";
      })(),
      dfii10Pct:
        macro?.dfii10?.valuePct != null
          ? Number(Number(macro.dfii10.valuePct).toFixed(2))
          : null,
      dfii10Date: macro?.dfii10?.date || null,
      dfii10Live: Boolean(macro?.dfii10?.live)
    }
  };
}

export function cleanInstitutionName(raw) {
  let s = String(raw || "").trim();
  if (!s) return "";
  s = s.replace(/\bA DISTINCT BUSINESS UNIT OF\b.*$/i, "").trim();
  s = s.replace(/\s*\/[A-Z0-9]{1,5}\s*$/i, "").trim();
  s = s.replace(
    /,?\s*\b(L\.?L\.?C\.?|L\.?P\.?|INC\.?|CORP\.?|CORPORATION|LTD\.?|LIMITED|PLC|N\.?A\.?|CO\.?|GROUP INC\.?|HOLDINGS|AMERICAS|MANAGEMENT CO)\b\.?/gi,
    " "
  );
  s = s.replace(/\s{2,}/g, " ").replace(/[,.\s-]+$/g, "").trim();
  if (s === s.toUpperCase() && s.length > 4) {
    const keepUpper = new Set(["UBS", "AM", "FMR", "RBC", "BNY", "HSBC", "JPM", "WT", "BMO", "TD", "TIAA", "PNC", "MFS", "BofA", "US", "UK", "ETF"]);
    s = s
      .split(/\s+/)
      .map((w) => (keepUpper.has(w) ? w : w.charAt(0).toUpperCase() + w.slice(1).toLowerCase()))
      .join(" ");
  }
  return s.slice(0, 42);
}

export function mountPublicTerminalRoutes(
  app,
  { getInvestmentService = () => null, loadPortfolioDashboard = null } = {}
) {
  mountPublicTelemetryRoutes(app);
  mountDigestSubscriptionRoutes(app);
  mountPublicBillingPlansRoute(app);
  mountMcpRoutes(app, { getInvestmentService, loadPortfolioDashboard });
  mountGeoDiscoverabilityRoutes(app, { getInvestmentService });

  // Tracked compliant partner / affiliate redirect (records toolbox_click telemetry & supports env-var affiliate overrides)
  app.get("/api/public/out/:partner", (request, response) => {
    const partner = String(request.params.partner || "").trim().toLowerCase().replace(/[^a-z0-9_-]/g, "");
    const spec = PARTNER_REDIRECT_DEFAULTS[partner];
    if (!spec) {
      response.status(404).json({ ok: false, error: "unknown_partner" });
      return;
    }
    const envTarget = String(process.env[spec.envKey] || "").trim();
    const target = /^https:\/\//i.test(envTarget) ? envTarget : spec.fallbackUrl;
    try {
      const ip = String(request.headers["x-forwarded-for"] || request.ip || "unknown").split(",")[0].trim();
      const ua = String(request.headers["user-agent"] || "");
      const day = new Date().toISOString().slice(0, 10);
      recordTelemetryEvent({
        visitorId: buildAnonymousVisitorId({ ip, userAgent: ua, day }),
        event: "toolbox_click",
        tab: "wealth",
        detail: partner
      });
    } catch {}
    response.setHeader("Cache-Control", "no-store");
    response.redirect(302, target);
  });

  // 1. Tab 1 — 3-Second Plain-Language Market Verdict + Founding Member Counter (SWR Cached)
  app.get("/api/public/verdict", async (_request, response) => {
    try {
      const payload = await loadPublicVerdictCached();
      setPublicEdgeCache(response);
      response.json(payload);
    } catch {
      response.setHeader("Cache-Control", "no-store");
      response.status(503).json({ ok: false, error: "public_verdict_unavailable" });
    }
  });

  // 2. Tab 1 — Crisis Observatory & Tail Volatility Surface
  app.get("/api/public/crisis-observatory", async (request, response) => {
    try {
      const payload = await loadCrisisObservatoryDashboardLive({
        asOf: safeAsOf(request.query.asOf),
        window: request.query.window ?? request.query.co_window ?? request.query.co_win ?? null,
        snapshotId: request.query.snapshotId ?? null
      });
      setPublicEdgeCache(response);
      response.json(payload);
    } catch {
      response.setHeader("Cache-Control", "no-store");
      response.status(503).json({ ok: false, error: "crisis_observatory_unavailable" });
    }
  });

  app.get("/api/public/crisis-observatory/pit", async (request, response) => {
    try {
      const payload = await loadCrisisObservatoryPitSnapshotLive({
        date: request.query.date ?? request.query.pitDate ?? request.query.asOf ?? null,
        window: request.query.window ?? request.query.co_window ?? request.query.co_win ?? null
      });
      setPublicEdgeCache(response);
      response.json(payload);
    } catch {
      response.setHeader("Cache-Control", "no-store");
      response.status(503).json({ ok: false, error: "crisis_pit_unavailable" });
    }
  });

  app.get("/api/public/tail-surface", async (request, response) => {
    try {
      const payload = await loadTailVolSurfaceLive({
        symbols: request.query.symbols ?? undefined,
        mode: request.query.mode ?? undefined,
        force: false
      });
      setPublicEdgeCache(response, "public, s-maxage=180, stale-while-revalidate=1800");
      response.json(payload);
    } catch {
      response.setHeader("Cache-Control", "no-store");
      response.status(503).json({ ok: false, error: "tail_surface_unavailable" });
    }
  });

  // 3. Tab 1 — CTA Flow Radar
  app.get("/api/public/cta-flow-radar", async (request, response) => {
    try {
      const payload = await loadCtaFlowRadarDashboardLive({
        asOf: safeAsOf(request.query.asOf),
        asset: request.query.asset ?? "SPY",
        horizon: request.query.horizon ?? "10D"
      });
      setPublicEdgeCache(response);
      response.json(payload);
    } catch {
      response.setHeader("Cache-Control", "no-store");
      response.status(503).json({ ok: false, error: "cta_flow_radar_unavailable" });
    }
  });

  // 4. Tab 1 — DBMF x KMLM Daily Holdings Tracker
  app.get("/api/public/dbmf-kmlm-daily", async (_request, response) => {
    try {
      const payload = await loadDbmfKmlmDaily();
      if (!payload?.ok) {
        response.setHeader("Cache-Control", "no-store");
        response.status(503).json(payload);
        return;
      }
      setPublicEdgeCache(response);
      response.json(payload);
    } catch {
      response.setHeader("Cache-Control", "no-store");
      response.status(503).json({ ok: false, error: "dbmf_kmlm_unavailable" });
    }
  });

  // 5. Tab 1 Lower Section — US Macro Quality, Net Buyback & Return Attribution Gauge
  app.get("/api/public/us-market-quality", async (request, response) => {
    const payload = await loadUsMarketQualityDashboardLive({
      scope: request.query.scope ?? null
    }).catch(() => loadUsMarketQualityDashboard({ scope: request.query.scope ?? null }));
    if (!payload?.ok) {
      response.setHeader("Cache-Control", "no-store");
      response.status(503).json(payload);
      return;
    }
    setPublicEdgeCache(response);
    response.json(payload);
  });

  // 6. Tab 2 — FIRE 45Y Real-Index Survival Matrix & V5 Lifecycle Calculator
  app.get("/api/public/fire-matrix", (_request, response) => {
    const data = loadFireMatrixData();
    if (!data) {
      response.setHeader("Cache-Control", "no-store");
      response.status(503).json({ ok: false, error: "fire_matrix_missing" });
      return;
    }
    setPublicEdgeCache(response, "public, s-maxage=3600, stale-while-revalidate=86400");
    response.json({ ok: true, ...data });
  });

  app.post("/api/public/lifecycle-evaluate", async (request, response) => {
    response.setHeader("Cache-Control", "no-store");
    try {
      const [crisis, macro] = await Promise.all([
        loadCrisisObservatoryDashboardLive({ asOf: safeAsOf() }).catch(() => null),
        loadUsMarketQualityDashboardLive().catch(() => loadUsMarketQualityDashboard())
      ]);
      const liveMkt = crisis?.live_cockpit?.market || {};
      const ndxKpi = macro?.scopes?.nasdaq100?.kpis || {};
      const liveDefaults = {
        qqqPrice: Number(liveMkt.qqq_price || 515),
        qqqSma200: Number(liveMkt.qqq_sma200 || 480),
        dd3yPct: Number(liveMkt.qqq_dd252_pct ?? -2.5),
        vol1yPct: Number(liveMkt.vol1y_pct ?? 21.0),
        dfii10Pct: Number(macro?.dfii10?.valuePct ?? 2.45),
        dfii30Pct: Number(
          macro?.dfii30?.valuePct ??
            (Number(macro?.dfii10?.valuePct ?? 2.45) + 0.35)
        ),
        qqqCashErpPct: Number(ndxKpi?.cashErpPct ?? 1.25),
        capeLive: Number(liveMkt.cape ?? 36.0),
        qqqPeLive: Number(ndxKpi?.pe ?? 34.0)
      };
      const result = evaluateV5LifecyclePlan(request.body || {}, liveDefaults);
      response.json(result);
    } catch (error) {
      response.status(400).json({
        ok: false,
        error: "lifecycle_evaluate_failed",
        message: error?.message || "Invalid lifecycle inputs."
      });
    }
  });

  // 7. Tab 3 — Copycat Playbook & 13F Insights (Read-Only Public)
  app.get("/api/public/guru-copycat-playbook", async (request, response) => {
    try {
      const svc = getInvestmentService();
      const payload = await loadGuruCopycatPlaybookDashboardLive({
        asOf: safeAsOf(request.query.asOf),
        scheme: request.query.scheme ?? null,
        weightMode: request.query.weightMode ?? "conviction",
        quarter: request.query.quarter ?? null,
        source: svc?.source ?? null
      });
      setPublicEdgeCache(response);
      response.json(payload);
    } catch {
      response.setHeader("Cache-Control", "no-store");
      response.status(503).json({ ok: false, error: "copycat_playbook_unavailable" });
    }
  });

  app.get("/api/public/guru-copycat-playbook/snapshot", async (request, response) => {
    try {
      const svc = getInvestmentService();
      const payload = await loadGuruCopycatPlaybookSnapshot({
        asOf: safeAsOf(request.query.asOf),
        scheme: request.query.scheme ?? null,
        weightMode: request.query.weightMode ?? "conviction",
        quarter: request.query.quarter ?? null,
        source: svc?.source ?? null
      });
      setPublicEdgeCache(response);
      response.json(payload);
    } catch {
      response.setHeader("Cache-Control", "no-store");
      response.status(503).json({ ok: false, error: "copycat_snapshot_unavailable" });
    }
  });

  app.get("/api/public/13f-insights", async (request, response) => {
    try {
      const svc = getInvestmentService();
      if (!svc?.source) {
        response.setHeader("Cache-Control", "no-store");
        response.status(503).json({ ok: false, error: "insights_source_unavailable" });
        return;
      }
      const payload = await institutional13fInsights(
        svc.source,
        safeAsOf(request.query.asOf),
        request.query.quarter ?? null,
        {
          ticker: request.query.ticker,
          action: request.query.action,
          rank: request.query.rank,
          segment: request.query.segment,
          search: request.query.search,
          limit: request.query.limit,
          scope: request.query.scope
        }
      );
      setPublicEdgeCache(response);
      response.json(payload);
    } catch {
      response.setHeader("Cache-Control", "no-store");
      response.status(503).json({ ok: false, error: "insights_unavailable" });
    }
  });

  app.get("/api/public/13f-insights/:ticker", async (request, response) => {
    try {
      const svc = getInvestmentService();
      if (!svc?.source) {
        response.setHeader("Cache-Control", "no-store");
        response.status(503).json({ ok: false, error: "insights_source_unavailable" });
        return;
      }
      const payload = await institutional13fInsightDetail(
        svc.source,
        request.params.ticker,
        safeAsOf(request.query.asOf),
        request.query.quarter ?? null,
        request.query.scope ?? "all"
      );
      setPublicEdgeCache(response);
      response.json(payload);
    } catch {
      response.setHeader("Cache-Control", "no-store");
      response.status(503).json({ ok: false, error: "insight_detail_unavailable" });
    }
  });

  app.get("/api/public/13f-sectors/:sector", async (request, response) => {
    try {
      const svc = getInvestmentService();
      if (!svc?.source) {
        response.setHeader("Cache-Control", "no-store");
        response.status(503).json({ ok: false, error: "insights_source_unavailable" });
        return;
      }
      const payload = await institutional13fSectorDetail(
        svc.source,
        request.params.sector,
        safeAsOf(request.query.asOf),
        request.query.quarter ?? null,
        request.query
      );
      setPublicEdgeCache(response);
      response.json(payload);
    } catch {
      response.setHeader("Cache-Control", "no-store");
      response.status(503).json({ ok: false, error: "sector_detail_unavailable" });
    }
  });

  app.get("/api/public/gurus", async (_request, response) => {
    try {
      const payload = await loadGuruDashboard({ forceRefresh: false });
      setPublicEdgeCache(response);
      response.json(payload);
    } catch {
      response.setHeader("Cache-Control", "no-store");
      response.status(503).json({ ok: false, error: "gurus_unavailable" });
    }
  });

  app.get("/api/public/gurus/:id", async (request, response) => {
    try {
      const svc = getInvestmentService();
      if (svc?.source) {
        const detail = await svc.source.guruDetail(request.params.id, safeAsOf(request.query.asOf));
        setPublicEdgeCache(response);
        response.json(detail);
        return;
      }
      const payload = await loadGuruDashboard({ forceRefresh: false });
      const guru = (payload.gurus || []).find((item) => item.id === request.params.id);
      if (!guru) {
        response.status(404).json({ ok: false, error: "guru_not_found" });
        return;
      }
      setPublicEdgeCache(response);
      response.json({ generatedAt: payload.generatedAt, source: payload.source, guru });
    } catch {
      response.setHeader("Cache-Control", "no-store");
      response.status(503).json({ ok: false, error: "guru_detail_unavailable" });
    }
  });

  app.get("/api/public/guru-holdings", async (request, response) => {
    try {
      const svc = getInvestmentService();
      if (!svc?.source) {
        response.setHeader("Cache-Control", "no-store");
        response.status(503).json({ ok: false, error: "guru_holdings_unavailable" });
        return;
      }
      const asOf = safeAsOf(request.query.asOf);
      const matrix = await buildGuruHoldingsMatrix(
        svc.source,
        asOf,
        request.query.quarter ?? null
      );
      const catalog =
        typeof svc.source.guruCatalog === "function"
          ? svc.source.guruCatalog().map((g) => ({ ...g, followed: false }))
          : gurus.map((g) => ({
              id: g.id,
              name: g.name,
              chineseName: g.chineseName ?? null,
              entityName: g.entityName ?? g.firm ?? "",
              avatar: `/guru-avatars/${g.id}.png`,
              style: g.style,
              type: g.type,
              followed: false
            }));
      setPublicEdgeCache(response);
      response.json({
        ...matrix,
        gurus: catalog
      });
    } catch {
      response.setHeader("Cache-Control", "no-store");
      response.status(503).json({ ok: false, error: "guru_holdings_unavailable" });
    }
  });

  app.get("/api/public/guru-study", async (request, response) => {
    try {
      const svc = getInvestmentService();
      if (!svc?.source) {
        response.setHeader("Cache-Control", "no-store");
        response.status(503).json({ ok: false, error: "guru_study_unavailable" });
        return;
      }
      const payload = guruStudy(
        svc.source,
        safeAsOf(request.query.asOf),
        request.query.period ?? "common"
      );
      setPublicEdgeCache(response);
      response.json(payload);
    } catch {
      response.setHeader("Cache-Control", "no-store");
      response.status(503).json({ ok: false, error: "guru_study_unavailable" });
    }
  });

  app.get("/api/public/opportunities/:ticker", async (request, response) => {
    try {
      const svc = getInvestmentService();
      if (!svc?.source) {
        response.setHeader("Cache-Control", "no-store");
        response.status(503).json({ ok: false, error: "opportunity_unavailable" });
        return;
      }
      const payload = opportunityCompanySummary(
        svc.source,
        request.params.ticker,
        safeAsOf(request.query.asOf)
      );
      setPublicEdgeCache(response);
      response.json(payload);
    } catch {
      response.setHeader("Cache-Control", "no-store");
      response.status(404).json({ ok: false, error: "opportunity_not_found" });
    }
  });

  // 8. Cmd+K Lightweight Ticker Snapshot + 13F Institutional Backing Drawer
  app.get("/api/public/companies", async (request, response) => {
    try {
      const svc = getInvestmentService();
      if (!svc?.source) {
        setPublicEdgeCache(response);
        response.json({ rows: [] });
        return;
      }
      const payload = await researchCompanies(svc.source, safeAsOf(request.query.asOf), {
        search: request.query.search ?? request.query.q,
        limit: Math.min(25, Number(request.query.limit || 12))
      });
      setPublicEdgeCache(response);
      response.json(payload);
    } catch {
      response.setHeader("Cache-Control", "no-store");
      response.status(503).json({ ok: false, error: "company_search_unavailable" });
    }
  });

  // 8b. Public Dynamic Financial Statements & Dividend Channel (Restored per Business Plan — 100% Free, Fact OS Powered)
  app.get("/api/public/research/:ticker/fundamentals", async (request, response) => {
    try {
      const symbol = String(request.params.ticker || "")
        .trim()
        .toUpperCase()
        .replace(/[^A-Z0-9.-]/g, "");
      if (!symbol) {
        response.status(400).json({ ok: false, error: "invalid_symbol" });
        return;
      }
      const svc = getInvestmentService();
      if (!svc?.source) {
        response.setHeader("Cache-Control", "no-store");
        response.status(503).json({ ok: false, error: "fundamentals_source_unavailable" });
        return;
      }
      const payload = await buildFundamentalCompany(
        svc.source,
        symbol,
        safeAsOf(request.query.asOf),
        { lens: request.query.lens, fastPeer: true }
      );
      setPublicEdgeCache(response);
      response.json(payload);
    } catch (err) {
      response.setHeader("Cache-Control", "no-store");
      response.status(err?.status || 404).json({
        ok: false,
        error: err?.message || "fundamentals_unavailable"
      });
    }
  });

  app.get("/api/public/research/:ticker/dividends", async (request, response) => {
    try {
      const symbol = String(request.params.ticker || "")
        .trim()
        .toUpperCase()
        .replace(/[^A-Z0-9.-]/g, "");
      if (!symbol) {
        response.status(400).json({ ok: false, error: "invalid_symbol" });
        return;
      }
      const svc = getInvestmentService();
      if (!svc?.source) {
        response.setHeader("Cache-Control", "no-store");
        response.status(503).json({ ok: false, error: "dividends_source_unavailable" });
        return;
      }
      const payload = await buildDividendResearch(
        svc.source,
        symbol,
        safeAsOf(request.query.asOf)
      );
      setPublicEdgeCache(response);
      response.json(payload);
    } catch (err) {
      response.setHeader("Cache-Control", "no-store");
      response.status(err?.status || 404).json({
        ok: false,
        error: err?.message || "dividends_unavailable"
      });
    }
  });

  app.get("/api/public/ticker-snapshot/:symbol", async (request, response) => {
    try {
      const symbol = String(request.params.symbol || "")
        .trim()
        .toUpperCase()
        .replace(/[^A-Z0-9.-]/g, "");
      if (!symbol) {
        response.status(400).json({ ok: false, error: "invalid_symbol" });
        return;
      }
      const svc = getInvestmentService();
      const asOf = safeAsOf(request.query.asOf);
      const snapKey = `${symbol}|${asOf}`;
      const cachedSnap = tickerSnapshotCache.get(snapKey);
      if (cachedSnap && cachedSnap.expiresAt > Date.now()) {
        setPublicEdgeCache(response);
        response.json(cachedSnap.value);
        return;
      }
      if (tickerSnapshotInFlight.has(snapKey)) {
        const shared = await tickerSnapshotInFlight.get(snapKey);
        setPublicEdgeCache(response);
        response.json(shared);
        return;
      }

      const computeSnapshot = (async () => {
        let insightDetail = null;
        if (svc?.source) {
          try {
            insightDetail = await Promise.resolve(
              institutional13fInsightDetail(svc.source, symbol, asOf, null, "all")
            );
          } catch {
            insightDetail = null;
          }
        }
        const [fundamentalDetail, guruMatrix] = await Promise.all([
          svc?.source
            ? buildFundamentalCompany(svc.source, symbol, asOf, { fastPeer: true }).catch(() => null)
            : Promise.resolve(null),
          svc?.source
            ? Promise.resolve().then(() => buildGuruHoldingsMatrix(svc.source, asOf, null)).catch(() => null)
            : Promise.resolve(null)
        ]);
        const macro = loadUsMarketQualityDashboard();

        const megaCap = (macro?.top10MegaCaps || []).find((m) => m.ticker === symbol) || null;
        const row = insightDetail?.row || {};
        const details = insightDetail?.details || {};
        const taggedHolders = [
          ...(Array.isArray(details.increased) ? details.increased.slice(0, 10).map((h) => ({ ...h, _act: "increased" })) : []),
          ...(Array.isArray(details.new) ? details.new.slice(0, 6).map((h) => ({ ...h, _act: "new" })) : []),
          ...(Array.isArray(details.reduced) ? details.reduced.slice(0, 6).map((h) => ({ ...h, _act: "reduced" })) : [])
        ];
        taggedHolders.sort((a, b) => Number(b.currentValueM || 0) - Number(a.currentValueM || 0));
        const seenInst = new Set();
        const instHolders = [];
        for (const h of taggedHolders) {
          const cleanName = cleanInstitutionName(h.name || h.managerName || h.investorName || "");
          if (!cleanName || seenInst.has(cleanName.toLowerCase())) continue;
          seenInst.add(cleanName.toLowerCase());
          instHolders.push({
            name: cleanName,
            rawName: h.name || "",
            investorId: h.investorId || "",
            weightPct:
              h.currentWeight != null
                ? Number((Number(h.currentWeight) * 100).toFixed(2))
                : h.weightPct ?? null,
            action: h.action || h._act || "",
            valueM: h.currentValueM != null ? Number(Number(h.currentValueM).toFixed(1)) : null
          });
          if (instHolders.length >= 12) break;
        }

        // Extract real Guru holders with portraits from GuruHoldingsMatrix
        const guruCatalog =
          svc?.source && typeof svc.source.guruCatalog === "function"
            ? svc.source.guruCatalog()
            : gurus;
        const guruById = new Map(guruCatalog.map((g) => [g.id, g]));
        const matrixRow = (guruMatrix?.rows || []).find(
          (r) => String(r.ticker || "").toUpperCase() === symbol
        );
        const guruHolders = [];
        const matrixManagers = Array.isArray(matrixRow?.managers)
          ? matrixRow.managers
          : Array.isArray(matrixRow?.holders)
            ? matrixRow.holders
            : [];
        if (matrixManagers.length > 0) {
          for (const gh of matrixManagers) {
            if (gh.action === "sold_out") continue;
            if (gh.shares != null && Number(gh.shares) <= 0) continue;
            const gid = gh.guruId || gh.id || "";
            if (!gid) continue;
            const meta = guruById.get(gid);
            guruHolders.push({
              id: gid,
              name: meta?.name || gh.name || gid,
              chineseName: meta?.chineseName || null,
              avatar: meta?.avatar || `/guru-avatars/${gid}.png`,
              weightPct:
                gh.weight != null
                  ? Number((Number(gh.weight) * 100).toFixed(2))
                  : gh.weightPct ?? null,
              action: gh.action || ""
            });
          }
          guruHolders.sort((a, b) => Number(b.weightPct || 0) - Number(a.weightPct || 0));
        }

        const fMetrics = fundamentalDetail?.company?.metrics || {};
        const fPrice = fundamentalDetail?.price?.value ?? null;
        const ttmRevB = fMetrics.ttmRevenue != null ? Number((Number(fMetrics.ttmRevenue) / 1e9).toFixed(2)) : null;
        const ttmFcfB = fMetrics.ttmFcf != null ? Number((Number(fMetrics.ttmFcf) / 1e9).toFixed(2)) : null;
        const marketCapB =
          megaCap?.marketCapB ??
          (row.marketCapM != null ? Number((Number(row.marketCapM) / 1000).toFixed(2)) : null);
        const peTtm = null;
        const fcfYieldPct =
          marketCapB && marketCapB > 0 && ttmFcfB != null
            ? Number(((ttmFcfB / marketCapB) * 100).toFixed(2))
            : null;

        return {
          ok: true,
          symbol,
          asOf,
          name: fundamentalDetail?.company?.name || row.name || megaCap?.name || symbol,
          sector: fundamentalDetail?.company?.sector || megaCap?.sector || "",
          price: fPrice != null ? Number(Number(fPrice).toFixed(2)) : null,
          megaCapBuyback: megaCap,
          guruHolders: guruHolders.slice(0, 12),
          fundamentals: {
            marketCapB,
            price: fPrice != null ? Number(Number(fPrice).toFixed(2)) : null,
            ttmRevenueB: ttmRevB,
            ttmFcfB,
            fcfYieldPct,
            roicPct:
              fMetrics.preTaxCapitalReturn != null
                ? Number((Number(fMetrics.preTaxCapitalReturn) * 100).toFixed(1))
                : null,
            grossMarginPct:
              fMetrics.grossMargin != null
                ? Number((Number(fMetrics.grossMargin) * 100).toFixed(1))
                : null,
            operatingMarginPct:
              fMetrics.operatingMargin != null
                ? Number((Number(fMetrics.operatingMargin) * 100).toFixed(1))
                : null,
            fcfMarginPct:
              fMetrics.fcfMargin != null
                ? Number((Number(fMetrics.fcfMargin) * 100).toFixed(1))
                : null,
            revenueGrowthPct:
              fMetrics.revenueGrowth != null
                ? Number((Number(fMetrics.revenueGrowth) * 100).toFixed(1))
                : null,
            institutionalOwnershipPct:
              row.institutionalOwnershipPct != null
                ? Number(Number(row.institutionalOwnershipPct).toFixed(1))
                : null,
            capexToOcfPct: megaCap?.capexToOcfPct ?? null,
            netBuybackYieldPct: megaCap?.netBuybackYieldPct ?? null,
            peTtm
          },
          institutional13f: {
            reportDate: insightDetail?.reportDate || null,
            holderCount: row.holders ?? instHolders.length,
            netBuyers: row.adds ?? null,
            netSellers: row.trims ?? null,
            netFilers: row.netFilers ?? null,
            consensusAction:
              row.netFilers != null
                ? row.netFilers >= 0
                  ? "NET_BUY"
                  : "NET_SELL"
                : null,
            topHolders: instHolders
          }
        };
      })();

      tickerSnapshotInFlight.set(snapKey, computeSnapshot);
      try {
        const snapPayload = await computeSnapshot;
        if (tickerSnapshotCache.size >= TICKER_SNAPSHOT_MAX_ENTRIES) {
          tickerSnapshotCache.delete(tickerSnapshotCache.keys().next().value);
        }
        tickerSnapshotCache.set(snapKey, {
          value: snapPayload,
          expiresAt: Date.now() + TICKER_SNAPSHOT_TTL_MS
        });
        setPublicEdgeCache(response);
        response.json(snapPayload);
      } finally {
        if (tickerSnapshotInFlight.get(snapKey) === computeSnapshot) {
          tickerSnapshotInFlight.delete(snapKey);
        }
      }
    } catch {
      response.setHeader("Cache-Control", "no-store");
      response.status(503).json({ ok: false, error: "ticker_snapshot_unavailable" });
    }
  });

  // 9. Public TIPS Catalog
  app.get("/api/public/tips-catalog", (_request, response) => {
    setPublicEdgeCache(response, "public, s-maxage=1800, stale-while-revalidate=86400");
    response.json(getTipsCatalogSnapshot());
  });
}
