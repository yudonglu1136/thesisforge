import { loadCrisisObservatoryDashboardLive } from "./crisisObservatory.js";
import { loadDbmfKmlmDaily } from "./dbmfKmlmDaily.js";
import { loadUsMarketQualityDashboard } from "./usMarketQuality.js";
import { evaluateV5LifecyclePlan, loadFireMatrixData } from "./fireLifecycleService.js";
import { buildFundamentalCompany } from "./fundamentalResearch.js";
import { buildDividendResearch } from "./dividendResearch.js";
import { buildGuruHoldingsMatrix } from "./investmentOpportunities.js";
import { institutional13fInsightDetail, institutional13fInsights } from "./institutional13fInsights.js";
import { gurus } from "./gurus.js";
import { recordTelemetryEvent } from "./analytics/retentionTelemetry.js";

const MCP_PROTOCOL_VERSION = "2025-03-26";
const SERVER_INFO = {
  name: "thesisforge-us-equity-mcp",
  version: "2.0.0",
  title: "ThesisForge US Equity, 13F, CTA & FIRE Terminal MCP"
};

const MCP_RATE_WINDOW_MS = 60_000;
const MCP_MAX_CALLS_PER_MIN = 45;
const mcpRateBuckets = new Map();

function safeAsOf(raw) {
  const s = String(raw || "").trim();
  if (/^\d{4}-\d{2}-\d{2}$/.test(s)) return s;
  return new Date().toISOString().slice(0, 10);
}

function cleanSymbol(raw) {
  return String(raw || "")
    .trim()
    .toUpperCase()
    .replace(/[^A-Z0-9.-]/g, "")
    .slice(0, 12);
}

function cleanInstName(raw) {
  let s = String(raw || "").trim();
  if (!s) return "";
  s = s.replace(/\bA DISTINCT BUSINESS UNIT OF\b.*$/i, "").trim();
  s = s.replace(/\s*\/[A-Z0-9]{1,5}\s*$/i, "").trim();
  s = s.replace(
    /,?\s*\b(L\.?L\.?C\.?|L\.?P\.?|INC\.?|CORP\.?|CORPORATION|LTD\.?|LIMITED|PLC|N\.?A\.?|CO\.?|GROUP INC\.?|HOLDINGS|AMERICAS|MANAGEMENT CO)\b\.?/gi,
    " "
  );
  return s.replace(/\s{2,}/g, " ").replace(/[,.\s-]+$/g, "").trim().slice(0, 42);
}

function checkMcpRateLimit(ip) {
  const now = Date.now();
  const key = String(ip || "unknown").slice(0, 64);
  const bucket = mcpRateBuckets.get(key) || { start: now, count: 0 };
  if (now - bucket.start > MCP_RATE_WINDOW_MS) {
    bucket.start = now;
    bucket.count = 0;
  }
  bucket.count += 1;
  mcpRateBuckets.set(key, bucket);
  if (mcpRateBuckets.size > 4000) mcpRateBuckets.clear();
  return bucket.count <= MCP_MAX_CALLS_PER_MIN;
}

function interpolateFireSurvival(matrix, colsUsd, rowsSpendUsd, capitalUsd, annualSpendUsd) {
  if (!Array.isArray(matrix) || !matrix.length || !colsUsd.length || !rowsSpendUsd.length) return null;
  const cap = Math.min(colsUsd[colsUsd.length - 1], Math.max(colsUsd[0], capitalUsd));
  const spd = Math.min(rowsSpendUsd[rowsSpendUsd.length - 1], Math.max(rowsSpendUsd[0], annualSpendUsd));
  let c0 = 0;
  for (let i = 0; i < colsUsd.length - 1; i += 1) {
    if (cap >= colsUsd[i]) c0 = i;
  }
  const c1 = Math.min(colsUsd.length - 1, c0 + 1);
  const tx = colsUsd[c1] === colsUsd[c0] ? 0 : (cap - colsUsd[c0]) / (colsUsd[c1] - colsUsd[c0]);

  let r0 = 0;
  for (let i = 0; i < rowsSpendUsd.length - 1; i += 1) {
    if (spd >= rowsSpendUsd[i]) r0 = i;
  }
  const r1 = Math.min(rowsSpendUsd.length - 1, r0 + 1);
  const ty = rowsSpendUsd[r1] === rowsSpendUsd[r0] ? 0 : (spd - rowsSpendUsd[r0]) / (rowsSpendUsd[r1] - rowsSpendUsd[r0]);

  const top = matrix[r0][c0] + (matrix[r0][c1] - matrix[r0][c0]) * tx;
  const bot = matrix[r1][c0] + (matrix[r1][c1] - matrix[r1][c0]) * tx;
  return Number((top + (bot - top) * ty).toFixed(1));
}

export const MCP_TOOLS = [
  {
    name: "get_us_market_pulse",
    description:
      "Get live US equity macro quality, valuation & risk pulse: 10Y TIPS real yield (DFII10), VIX, Nasdaq-100 / S&P 500 / All-US market-cap-weighted ROIC, FCF Yield, Cash ERP vs TIPS, TTM ex-SBC Net Buyback Yield, 4-factor return attribution (EPS / PE / Net Buyback / Dividend), and Top-10 mega-cap buyback vs CapEx divergence.",
    inputSchema: {
      type: "object",
      properties: {
        scope: {
          type: "string",
          enum: ["nasdaq100", "sp500", "all_us", "mag7_vs_493"],
          description: "Market scope (defaults to nasdaq100)."
        }
      },
      additionalProperties: false
    }
  },
  {
    name: "get_cta_futures_positioning",
    description:
      "Get daily real managed-futures CTA positioning from DBMF (10 core futures) and KMLM (22 macro commodity/FX/sovereign-bond futures), including recent Long/Short direction flips, cross-factor consensus/divergence matrix, and joint posture diagnosis.",
    inputSchema: {
      type: "object",
      properties: {},
      additionalProperties: false
    }
  },
  {
    name: "get_stock_financials",
    description:
      "Fetch point-in-time (PIT) dynamic 3-statement financials for any of 8,185 US equities: TTM revenue, revenue growth, gross/operating/FCF margins, pre-tax ROIC, CapEx intensity, SBC margin, plus multi-year annual (up to 10Y) and quarterly (up to 16Q) income statement, cash flow, and balance sheet series.",
    inputSchema: {
      type: "object",
      properties: {
        symbol: {
          type: "string",
          description: "US stock ticker symbol, e.g. NVDA, AAPL, MSFT, COST, AMZN."
        },
        frequency: {
          type: "string",
          enum: ["annual", "quarterly", "both"],
          description: "Financial period granularity (default: both)."
        },
        periods: {
          type: "integer",
          minimum: 1,
          maximum: 16,
          description: "Number of recent periods to return (default: 6)."
        }
      },
      required: ["symbol"],
      additionalProperties: false
    }
  },
  {
    name: "get_stock_dividends",
    description:
      "Get historical dividend research for any US equity or ETF: current & forward yield, 5-year average/high/low yield channel, 3Y/5Y/10Y dividend CAGR, consecutive years paid/grown, EPS & FCF payout ratios, share dilution/buyback rate, and recent ex-dividend events.",
    inputSchema: {
      type: "object",
      properties: {
        symbol: {
          type: "string",
          description: "US stock or ETF ticker, e.g. AAPL, MSFT, COST, SCHD, JPM."
        }
      },
      required: ["symbol"],
      additionalProperties: false
    }
  },
  {
    name: "get_stock_13f_and_gurus",
    description:
      "Get SEC Form 13F institutional ownership (8,810 all filers or 2,223 active managers) and tracked superinvestor (30 gurus) holdings for a US stock: institutional holder count, ownership % trend, QoQ net adds/trims/new/exited counts, top institutional buyers/sellers, and which famous value/growth gurus own it.",
    inputSchema: {
      type: "object",
      properties: {
        symbol: {
          type: "string",
          description: "US stock ticker, e.g. NVDA, AAPL, GOOGL, META, AMZN."
        },
        scope: {
          type: "string",
          enum: ["all", "active"],
          description: "Institutional universe: all (8,810 filers) or active (2,223 active managers, excluding index/banks)."
        }
      },
      required: ["symbol"],
      additionalProperties: false
    }
  },
  {
    name: "get_guru_portfolio",
    description:
      "Inspect SEC Form 13F quarterly holdings, top buys/sells, Top-5 concentration, and median quarterly turnover for any of the 30 tracked master superinvestors (e.g. warren-buffett, bill-ackman, baillie-gifford, david-tepper, seth-klarman, chuck-akre, chris-hohn, terry-smith, li-lu). Omit guruId to list all 30 tracked gurus.",
    inputSchema: {
      type: "object",
      properties: {
        guruId: {
          type: "string",
          description: "Canonical guru slug (e.g. warren-buffett, bill-ackman, baillie-gifford). Leave empty to list all 30 gurus."
        },
        topN: {
          type: "integer",
          minimum: 1,
          maximum: 50,
          description: "Number of top holdings to return (default: 15)."
        }
      },
      additionalProperties: false
    }
  },
  {
    name: "simulate_fire_retirement",
    description:
      "Run ThesisForge's 50-year real-index (1976-2026) 10,000-path block-bootstrap 45-year retirement survival engine. Compares Balanced Shield (67.5% QQQ + 20% Managed Futures CTA + 12.5% US TIPS) vs High-Dividend SCHD vs 100% QQQ across inflation-adjusted spending and dividend tax regimes.",
    inputSchema: {
      type: "object",
      properties: {
        capitalUsd: {
          type: "number",
          minimum: 100000,
          maximum: 20000000,
          description: "Starting retirement nest egg in USD (e.g. 1500000)."
        },
        annualSpendUsd: {
          type: "number",
          minimum: 10000,
          maximum: 1000000,
          description: "Initial annual inflation-adjusted spending in USD (e.g. 60000)."
        },
        taxMode: {
          type: "string",
          enum: ["wht10", "wht30", "ucits"],
          description: "Dividend withholding tax regime: wht10 (10% treaty), wht30 (30% US WHT), or ucits (Irish UCITS)."
        },
        flexBearSpend: {
          type: "boolean",
          description: "If true, enables -20% discretionary spend guardrail during bear markets (default: true)."
        }
      },
      required: ["capitalUsd", "annualSpendUsd"],
      additionalProperties: false
    }
  },
  {
    name: "evaluate_deposit_plan",
    description:
      "Run the V5 Lifecycle Risk-Transfer x Extreme-Valuation CTA Valve allocator calibrated to today's live market valuation & 10Y TIPS real yield. Outputs exact dollar split for today's new cash deposit across core equities, managed-futures CTA, debt repayment, and 30Y US TIPS.",
    inputSchema: {
      type: "object",
      properties: {
        age: { type: "integer", minimum: 18, maximum: 80, description: "Current age (e.g. 37)." },
        targetRetireAge: { type: "integer", minimum: 30, maximum: 90, description: "Target retirement age (e.g. 52)." },
        equityUsd: { type: "number", minimum: 0, description: "Existing equity portfolio value in USD." },
        ctaUsd: { type: "number", minimum: 0, description: "Existing CTA hedge value in USD." },
        offBrokerDebtUsd: { type: "number", minimum: 0, description: "Existing margin or low-rate debt in USD." },
        annualSavingsUsd: { type: "number", minimum: 0, description: "Expected annual new savings in USD." },
        depositAmountUsd: { type: "number", minimum: 100, description: "New cash deposit to allocate today in USD." }
      },
      required: ["age", "depositAmountUsd"],
      additionalProperties: false
    }
  }
];

const MCP_RESULT_CACHE_TTL_MS = 90_000;
const mcpResultCache = new Map();

export async function executeMcpTool(name, args = {}, { getInvestmentService = () => null } = {}) {
  const asOf = safeAsOf();
  const cacheKey = `${asOf}|${name}|${JSON.stringify(args || {})}`;
  const now = Date.now();
  const cached = mcpResultCache.get(cacheKey);
  if (cached && cached.expiresAt > now) {
    return cached.value;
  }
  const value = await executeMcpToolUncached(name, args, { getInvestmentService, asOf });
  if (mcpResultCache.size > 300) {
    mcpResultCache.delete(mcpResultCache.keys().next().value);
  }
  mcpResultCache.set(cacheKey, { value, expiresAt: now + MCP_RESULT_CACHE_TTL_MS });
  return value;
}

async function executeMcpToolUncached(name, args = {}, { getInvestmentService = () => null, asOf }) {
  const svc = getInvestmentService();

  switch (name) {
    case "get_us_market_pulse": {
      const scope = ["nasdaq100", "sp500", "all_us", "mag7_vs_493"].includes(args?.scope)
        ? args.scope
        : "nasdaq100";
      const [crisis, dbmf] = await Promise.all([
        loadCrisisObservatoryDashboardLive({ asOf }).catch(() => null),
        loadDbmfKmlmDaily().catch(() => null)
      ]);
      const macro = loadUsMarketQualityDashboard();
      const scopeNode = macro?.scopes?.[scope] || macro?.scopes?.nasdaq100 || {};
      return {
        asOf,
        scope,
        sourceUrl: "https://www.thesisforge.tech/?view=pulse",
        liveRisk: {
          vix: crisis?.live_cockpit?.market?.vix ?? null,
          vixTermRatio: crisis?.live_cockpit?.market?.vix_ratio ?? null,
          qqqDrawdown252dPct: crisis?.live_cockpit?.market?.qqq_dd252_pct ?? null,
          dbmfEquityNetPct: dbmf?.jointDiagnosis?.metrics?.dbmfEquityNetPct ?? null
        },
        dfii10RealYield: macro?.dfii10 || null,
        latestQuarter: macro?.latestQuarter || null,
        kpis: scopeNode.kpis || {},
        returnAttribution: scopeNode.returnAttribution || {},
        top10MegaCapBuybacks: (macro?.top10MegaCaps || []).slice(0, 10),
        disclaimer: "Historical point-in-time research data for educational purposes only. Not financial advice (NFA)."
      };
    }

    case "get_cta_futures_positioning": {
      const dbmf = await loadDbmfKmlmDaily();
      if (!dbmf?.ok) throw new Error("dbmf_kmlm_unavailable");
      return {
        sourceUrl: "https://www.thesisforge.tech/?discoverTab=dbmf_kmlm",
        meta: dbmf.meta,
        jointDiagnosis: dbmf.jointDiagnosis,
        recentFlips: dbmf.intelligence?.recentFlips || [],
        crossMatrix: dbmf.intelligence?.crossMatrix || [],
        dbmfPositions: dbmf.dbmf?.latest?.positions || [],
        kmlmPositions: dbmf.kmlm?.latest?.positions || []
      };
    }

    case "get_stock_financials": {
      const symbol = cleanSymbol(args?.symbol);
      if (!symbol) throw new Error("symbol is required (e.g. NVDA)");
      if (!svc?.source) throw new Error("fundamentals_source_unavailable");
      const freq = args?.frequency || "both";
      const periods = Math.max(1, Math.min(16, Number(args?.periods || 6)));
      const data = await buildFundamentalCompany(svc.source, symbol, asOf);
      const slimRow = (r) => ({
        reportperiod: r.reportperiod,
        fiscalperiod: r.fiscalperiod,
        revenue: r.revenue,
        grossProfit: r.gp,
        operatingIncome: r.opinc,
        netIncome: r.netinccmn,
        operatingCashFlow: r.ncfo,
        capex: r.capex,
        freeCashFlow: r.fcf,
        sbc: r.sbcomp,
        cash: r.cashneq,
        debt: r.debt,
        equity: r.equity,
        dilutedShares: r.shareswadil ?? r.sharesbas
      });
      return {
        symbol,
        asOf,
        sourceUrl: `https://www.thesisforge.tech/?symbol=${symbol}`,
        company: {
          name: data.company?.name || symbol,
          sector: data.company?.sector || "",
          latestPeriodEnd: data.company?.period_end || null
        },
        price: data.price || null,
        ttmMetrics: data.company?.metrics || {},
        ...(freq !== "quarterly" ? { annual: (data.annual || []).slice(0, periods).map(slimRow) } : {}),
        ...(freq !== "annual" ? { quarterly: (data.quarterly || []).slice(0, periods).map(slimRow) } : {})
      };
    }

    case "get_stock_dividends": {
      const symbol = cleanSymbol(args?.symbol);
      if (!symbol) throw new Error("symbol is required");
      if (!svc?.source) throw new Error("dividends_source_unavailable");
      const div = await buildDividendResearch(svc.source, symbol, asOf);
      return {
        symbol,
        asOf,
        sourceUrl: `https://www.thesisforge.tech/?symbol=${symbol}`,
        status: div.status,
        summary: div.summary,
        annualPayouts: (div.annualPayouts || []).slice(-10),
        recentEvents: (div.events || []).slice(0, 8)
      };
    }

    case "get_stock_13f_and_gurus": {
      const symbol = cleanSymbol(args?.symbol);
      if (!symbol) throw new Error("symbol is required");
      if (!svc?.source) throw new Error("13f_source_unavailable");
      const scope = args?.scope === "active" ? "active" : "all";
      const [detail, guruMatrix] = await Promise.all([
        Promise.resolve(institutional13fInsightDetail(svc.source, symbol, asOf, null, scope)).catch(() => null),
        Promise.resolve().then(() => buildGuruHoldingsMatrix(svc.source, asOf, null)).catch(() => null)
      ]);
      const row = detail?.row || {};
      const det = detail?.details || {};
      const mapInst = (arr) =>
        (Array.isArray(arr) ? arr.slice(0, 8) : []).map((h) => ({
          institution: cleanInstName(h.name || h.investorName || ""),
          portfolioWeightPct: h.currentWeight != null ? Number((Number(h.currentWeight) * 100).toFixed(2)) : null,
          valueMillionsUsd: h.currentValueM != null ? Number(Number(h.currentValueM).toFixed(1)) : null,
          changePct: h.changePct != null ? Number((Number(h.changePct) * 100).toFixed(1)) : null
        }));

      const catalog = typeof svc.source.guruCatalog === "function" ? svc.source.guruCatalog() : gurus;
      const guruById = new Map(catalog.map((g) => [g.id, g]));
      const mRow = (guruMatrix?.rows || []).find((r) => String(r.ticker || "").toUpperCase() === symbol);
      const managers = Array.isArray(mRow?.managers) ? mRow.managers : [];
      const guruHolders = managers
        .filter((m) => m.action !== "sold_out" && (m.shares == null || Number(m.shares) > 0))
        .map((m) => {
          const meta = guruById.get(m.guruId);
          return {
            guruId: m.guruId,
            name: meta?.name || m.guruId,
            chineseName: meta?.chineseName || null,
            portfolioWeightPct: m.weight != null ? Number((Number(m.weight) * 100).toFixed(2)) : null,
            action: m.action || ""
          };
        })
        .sort((a, b) => Number(b.portfolioWeightPct || 0) - Number(a.portfolioWeightPct || 0));

      return {
        symbol,
        scope,
        reportDate: detail?.reportDate || null,
        sourceUrl: `https://www.thesisforge.tech/?symbol=${symbol}`,
        summary: {
          holderCount: row.holders ?? null,
          institutionalOwnershipPct: row.institutionalOwnershipPct ?? null,
          newPositions: row.newPositions ?? null,
          increases: row.increases ?? null,
          reductions: row.reductions ?? null,
          exits: row.exits ?? null,
          netChangeValueMillionsUsd: row.netChangeValueM ?? null
        },
        trackedGuruHolders: guruHolders,
        topIncreasedInstitutions: mapInst(det.increased),
        topNewInstitutions: mapInst(det.new),
        topReducedInstitutions: mapInst(det.reduced),
        ownershipHistoryLast8Q: (det.history || []).slice(-8).map((p) => ({
          reportDate: p.reportDate,
          holders: p.holders,
          ownershipPct: p.institutionalOwnershipPct
        }))
      };
    }

    case "get_guru_portfolio": {
      const rawId = String(args?.guruId || "").trim().toLowerCase();
      const catalog = svc?.source && typeof svc.source.guruCatalog === "function" ? svc.source.guruCatalog() : gurus;
      if (!rawId) {
        return {
          totalTrackedGurus: catalog.length,
          sourceUrl: "https://www.thesisforge.tech/?view=smart-money",
          gurus: catalog.map((g) => ({
            guruId: g.id,
            name: g.name,
            chineseName: g.chineseName || null,
            entityName: g.entityName || g.firm || "",
            style: g.style || ""
          }))
        };
      }
      // Friendly fuzzy match so "buffett" resolves to "warren-buffett" seamlessly!
      const match =
        catalog.find((g) => g.id === rawId) ||
        catalog.find((g) => g.id.includes(rawId) || String(g.name || "").toLowerCase().includes(rawId));
      const targetId = match ? match.id : rawId;
      if (!svc?.source) throw new Error("guru_source_unavailable");
      const detail = await svc.source.guruDetail(targetId, asOf);
      const latest = detail.latest || {};
      const topN = Math.max(1, Math.min(50, Number(args?.topN || 15)));
      return {
        guruId: targetId,
        sourceUrl: `https://www.thesisforge.tech/?view=smart-money&guru=${targetId}`,
        guru: {
          name: detail.guru?.name || targetId,
          chineseName: detail.guru?.chineseName || null,
          entityName: detail.guru?.entityName || ""
        },
        styleProfile: detail.styleProfile || {},
        latestQuarter: {
          quarterLabel: latest.quarterLabel || latest.reportDate,
          reportDate: latest.reportDate,
          reported13fValueUsd: latest.reported13fValue ?? latest.totalValue ?? null,
          positionCount: latest.positionCount ?? (latest.topHoldings || []).length,
          top5Weight: latest.top5Weight ?? null,
          top10Weight: latest.top10Weight ?? null
        },
        keyBuys: (latest.keyBuys || []).slice(0, 8),
        keySells: (latest.keySells || []).slice(0, 8),
        topHoldings: (latest.topHoldings || []).slice(0, topN).map((h) => ({
          ticker: h.ticker,
          issuer: h.issuer || h.name,
          portfolioWeightPct:
            h.pctPortfolio != null
              ? Number((Number(h.pctPortfolio) * 100).toFixed(2))
              : h.weight != null
                ? Number((Number(h.weight) * 100).toFixed(2))
                : null,
          reportedValueUsd: h.reportedValue ?? h.value ?? null,
          action: h.action || "",
          changePct: h.changePct != null ? Number((Number(h.changePct) * 100).toFixed(1)) : null
        }))
      };
    }

    case "simulate_fire_retirement": {
      const fire = loadFireMatrixData();
      if (!fire?.heatmap_5x4) throw new Error("fire_matrix_unavailable");
      const hm = fire.heatmap_5x4;
      const colsUsd = (hm.nw_usd_m || []).map((v) => Number(v) * 1e6);
      const rowsSpendUsd = (hm.spend_usd_k || []).map((v) => Number(v) * 1e3);
      const capitalUsd = Number(args?.capitalUsd || 1_500_000);
      const annualSpendUsd = Number(args?.annualSpendUsd || 60_000);
      const taxMode = ["wht10", "wht30", "ucits"].includes(args?.taxMode) ? args.taxMode : "wht10";
      const flexBearSpend = args?.flexBearSpend !== false;

      const shieldKey = flexBearSpend ? "m4_cons" : "m3_cons";
      const schdKey = taxMode === "wht30" ? "schd_wht30_cons" : "schd_cons";
      const ucitsBonus = taxMode === "ucits" ? 0.8 : 0.0;

      const shieldSurv = Math.min(
        100,
        Number(interpolateFireSurvival(hm[shieldKey], colsUsd, rowsSpendUsd, capitalUsd, annualSpendUsd) + ucitsBonus)
      );
      const schdSurv = interpolateFireSurvival(hm[schdKey], colsUsd, rowsSpendUsd, capitalUsd, annualSpendUsd);
      const qqqSurv = interpolateFireSurvival(hm.m0_cons, colsUsd, rowsSpendUsd, capitalUsd, annualSpendUsd);
      const swrPct = Number(((annualSpendUsd / Math.max(1, capitalUsd)) * 100).toFixed(2));

      return {
        inputs: { capitalUsd, annualSpendUsd, initialWithdrawalRatePct: swrPct, taxMode, flexBearSpend },
        interactiveUrl: `https://www.thesisforge.tech/?view=plan&cap=${Math.round(capitalUsd / 1000)}&spend=${Math.round(annualSpendUsd / 1000)}&tax=${taxMode}&flex=${flexBearSpend ? 1 : 0}`,
        survival45YearPct: {
          balancedShield_QQQ_CTA_TIPS: Number(shieldSurv.toFixed(1)),
          highDividend_SCHD: schdSurv,
          pureGrowth_100PctQQQ: qqqSurv,
          edgeVsDividendPp: Number((shieldSurv - (schdSurv || 0)).toFixed(1))
        },
        methodology:
          "50-year real-index (1976-2026) 10,000-path 18-month block bootstrap with conservative return haircut (QQQ -2.5%/yr, SCHD/SPY -1.0%/yr), inflation-adjusted spending."
      };
    }

    case "evaluate_deposit_plan": {
      const [crisis, macro] = await Promise.all([
        loadCrisisObservatoryDashboardLive({ asOf }).catch(() => null),
        Promise.resolve(loadUsMarketQualityDashboard())
      ]);
      const liveMkt = crisis?.live_cockpit?.market || {};
      const ndxKpi = macro?.scopes?.nasdaq100?.kpis || {};
      const plan = evaluateV5LifecyclePlan({
        qqqPrice: Number(liveMkt.qqq_price || 515),
        qqqSma200: Number(liveMkt.qqq_sma200 || 480),
        dd3yPct: Number(liveMkt.qqq_dd252_pct || -2.5),
        dfii10Pct: Number(macro?.dfii10?.valuePct ?? 2.45),
        qqqCashErpPct: Number(ndxKpi?.cashErpPct ?? 1.25),
        age: Number(args?.age || 37),
        targetRetireAge: Number(args?.targetRetireAge || Math.max(52, Number(args?.age || 37) + 5)),
        equityUsd: Number(args?.equityUsd ?? 300000),
        ctaUsd: Number(args?.ctaUsd ?? 40000),
        offBrokerDebtUsd: Number(args?.offBrokerDebtUsd ?? 0),
        annualSavingsUsd: Number(args?.annualSavingsUsd ?? 60000),
        depositAmount: Number(args?.depositAmountUsd || 10000),
        depositCurrency: "USD"
      });
      return {
        asOf,
        sourceUrl: "https://www.thesisforge.tech/?view=plan",
        ...plan
      };
    }

    default:
      throw Object.assign(new Error(`Unknown MCP tool: ${name}`), { code: -32601 });
  }
}

function setMcpCorsHeaders(response) {
  response.setHeader("Access-Control-Allow-Origin", "*");
  response.setHeader("Access-Control-Allow-Methods", "GET, POST, OPTIONS");
  response.setHeader(
    "Access-Control-Allow-Headers",
    "Content-Type, Accept, Authorization, Mcp-Session-Id, Mcp-Protocol-Version"
  );
  response.setHeader("Cache-Control", "no-store");
}

export function mountMcpRoutes(app, { getInvestmentService = () => null } = {}) {
  const manifestPayload = () => ({
    ok: true,
    name: SERVER_INFO.name,
    version: SERVER_INFO.version,
    title: SERVER_INFO.title,
    description:
      "Connect Claude, ChatGPT, or Cursor directly to ThesisForge's proprietary US equity financial terminal: 8,185 US stocks PIT 10Y financials & dividends, 8,810 SEC 13F institutions, 30 master superinvestors, daily DBMF x KMLM CTA futures positioning, US Macro Quality & Net Buyback ex-SBC, and 45-year FIRE survival engine.",
    protocolVersion: MCP_PROTOCOL_VERSION,
    transport: "streamable-http",
    endpoint: "https://www.thesisforge.tech/mcp",
    openapiUrl: "https://www.thesisforge.tech/openapi.json",
    llmsTxtUrl: "https://www.thesisforge.tech/llms.txt",
    toolsCount: MCP_TOOLS.length,
    authentication: { type: "none", note: "Public read-only financial data tools are 100% free (45 req/min per IP)." },
    tools: MCP_TOOLS.map((t) => ({ name: t.name, description: t.description }))
  });

  const handleInfoGet = (_req, res) => {
    setMcpCorsHeaders(res);
    res.setHeader("Cache-Control", "public, s-maxage=300, stale-while-revalidate=3600");
    res.json(manifestPayload());
  };

  const handleOptions = (_req, res) => {
    setMcpCorsHeaders(res);
    res.status(204).end();
  };

  const handleRpcPost = async (request, response) => {
    setMcpCorsHeaders(response);
    const ip = request.headers["x-forwarded-for"] || request.socket?.remoteAddress || "unknown";
    if (!checkMcpRateLimit(ip)) {
      response.status(429).json({
        jsonrpc: "2.0",
        id: request.body?.id ?? null,
        error: { code: -32029, message: "Rate limit exceeded (45 MCP requests/minute)." }
      });
      return;
    }

    const body = request.body || {};
    const { id = null, method = "", params = {} } = body;

    if (body.jsonrpc !== "2.0" || typeof method !== "string") {
      response.status(400).json({
        jsonrpc: "2.0",
        id,
        error: { code: -32600, message: "Invalid JSON-RPC 2.0 request." }
      });
      return;
    }

    // Standard MCP lifecycle notifications require 202 Accepted with empty body
    if (method === "notifications/initialized" || method.startsWith("notifications/")) {
      response.status(202).end();
      return;
    }

    try {
      if (method === "initialize") {
        response.json({
          jsonrpc: "2.0",
          id,
          result: {
            protocolVersion: params?.protocolVersion || MCP_PROTOCOL_VERSION,
            capabilities: { tools: { listChanged: false } },
            serverInfo: SERVER_INFO,
            instructions:
              "Use ThesisForge MCP tools to answer questions about US stock financials, dividends, SEC 13F institutional flows, 30 superinvestors (e.g. Warren Buffett), daily DBMF/KMLM CTA futures positioning, US Macro Quality / Net Buyback ex-SBC, and 45-year FIRE retirement survival stress tests. Always cite thesisforge.tech links when helpful."
          }
        });
        return;
      }

      if (method === "ping") {
        response.json({ jsonrpc: "2.0", id, result: {} });
        return;
      }

      if (method === "tools/list") {
        response.json({
          jsonrpc: "2.0",
          id,
          result: { tools: MCP_TOOLS }
        });
        return;
      }

      if (method === "tools/call") {
        const toolName = String(params?.name || "").trim();
        const toolArgs = params?.arguments && typeof params.arguments === "object" ? params.arguments : {};
        try {
          recordTelemetryEvent({
            visitorId: `mcp_${String(ip).slice(0, 24)}`,
            event: "mcp_tool_call",
            tab: "mcp",
            detail: toolName
          });
        } catch {}
        const resultData = await executeMcpTool(toolName, toolArgs, { getInvestmentService });
        response.json({
          jsonrpc: "2.0",
          id,
          result: {
            content: [{ type: "text", text: JSON.stringify(resultData, null, 2) }],
            structuredContent: resultData,
            isError: false
          }
        });
        return;
      }

      response.status(404).json({
        jsonrpc: "2.0",
        id,
        error: { code: -32601, message: `Method not found: ${method}` }
      });
    } catch (err) {
      response.status(200).json({
        jsonrpc: "2.0",
        id,
        result: {
          content: [{ type: "text", text: `Error: ${err?.message || "tool_execution_failed"}` }],
          isError: true
        }
      });
    }
  };

  for (const p of ["/api/public/mcp", "/mcp"]) {
    app.options(p, handleOptions);
    app.get(p, handleInfoGet);
    app.post(p, handleRpcPost);
  }
  for (const mp of ["/api/public/mcp-manifest", "/.well-known/mcp.json"]) {
    app.options(mp, handleOptions);
    app.get(mp, handleInfoGet);
  }
}
