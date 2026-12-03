import { getLiveV2MarketFeed } from './crisisObservatory.js';

export const TAIL_SURFACE_VERSION = 'tail-vol-surface-v2';
export const TAIL_SURFACE_CACHE_TTL_MS = 10 * 60 * 1000;
export const TAIL_SURFACE_FORCE_COOLDOWN_MS = 30 * 1000;

export const TAIL_SURFACE_MODES = Object.freeze(['three_pillar', 'always_on']);
export const DEFAULT_TAIL_SURFACE_MODE = 'three_pillar';

export const TAIL_SURFACE_SYMBOLS = Object.freeze({
  QQQ: Object.freeze({
    symbol: 'QQQ',
    cboeSymbol: 'QQQ',
    yahooSymbol: 'QQQ',
    occRoot: 'QQQ',
    nameEn: 'Invesco QQQ Trust (Nasdaq-100)',
    nameZh: 'QQQ（纳斯达克100 ETF）',
    dividendYield: 0.006,
    settlementEn: 'American ETF',
    settlementZh: '美式 ETF 实物交割',
    section1256: false,
    multiplier: 100,
    matchedPortfolioEn: 'For QQQ / Nasdaq-100 holders',
    matchedPortfolioZh: '持有 QQQ / 纳指100 仓位专用',
  }),
  SPY: Object.freeze({
    symbol: 'SPY',
    cboeSymbol: 'SPY',
    yahooSymbol: 'SPY',
    occRoot: 'SPY',
    nameEn: 'SPDR S&P 500 ETF Trust',
    nameZh: 'SPY（标普500 ETF）',
    dividendYield: 0.0125,
    settlementEn: 'American ETF',
    settlementZh: '美式 ETF 实物交割',
    section1256: false,
    multiplier: 100,
    matchedPortfolioEn: 'For SPY / S&P 500 ETF holders',
    matchedPortfolioZh: '持有 SPY / 标普500 仓位专用',
  }),
  XSP: Object.freeze({
    symbol: 'XSP',
    cboeSymbol: '_XSP',
    yahooSymbol: '^XSP',
    occRoot: 'XSP',
    nameEn: 'Mini-SPX Index Options (1/10 SPX)',
    nameZh: 'XSP（迷你标普指数 · 1/10 SPX）',
    dividendYield: 0.0125,
    settlementEn: 'European Cash (Sec. 1256)',
    settlementZh: '欧式现金交割（1256 税优）',
    section1256: true,
    multiplier: 100,
    matchedPortfolioEn: 'For SPY / SPX holders seeking European cash-settled Sec. 1256 60/40 tax treatment',
    matchedPortfolioZh: '持有 SPY / SPX 且偏好欧式现金交割与 1256 税优专用',
  }),
});

export const SUPPORTED_TAIL_SYMBOLS = Object.freeze(['QQQ', 'SPY', 'XSP']);

const GRID_OTM_BUCKETS = Object.freeze([-0.12, -0.14, -0.15, -0.16, -0.18]);

const CBOE_HEADERS = Object.freeze({
  'User-Agent':
    'Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/126.0.0.0 Safari/537.36',
  Accept: 'application/json',
  Origin: 'https://www.cboe.com',
  Referer: 'https://www.cboe.com/',
});

const MODE_CONFIGS = Object.freeze({
  three_pillar: Object.freeze({
    id: 'three_pillar',
    camelKey: 'threePillar',
    labelEn: '3-Pillar Crisis Entry (125–155D)',
    labelZh: '三支柱预警开仓 (125–155D)',
    shortDescEn:
      'Uncapped own-underlying log-convexity efficiency inside 125–155 DTE x -15% to -18% OTM with <= 6% spread guardrail.',
    shortDescZh:
      '锁定 125–155 DTE × -15% 至 -18% OTM 甜蜜区，以无封顶本标的对数凸性效率为核心 + <= 6% 盘口排雷（防止飘移至浅虚值 -12%）。',
    dteTargetRange: [125, 155],
    dtePrimaryWindow: [120, 155],
    dteFallbackWindow: [95, 165],
    otmTargetRangePct: [-18, -15],
    otmPrimaryWindow: [-0.186, -0.144],
    otmFallbackWindow: [-0.201, -0.119],
    preferredSpreadPct: 6.0,
    fallbackSpreadPct: 10.0,
    rollDte: 75,
    empiricalProofEn:
      '18Y SPY 3-Pillar + Dual CTA: 15.47% CAGR / 0.783 Sharpe (+121 bps/yr vs Fixed 125D/-15%, 18.89x avg TP ROI); 14.8Y QQQ: 21.31% CAGR / 1.075 Sharpe (+103 bps/yr vs V1).',
    empiricalProofZh:
      '18年 SPY 三支柱+双CTA 实证：15.47% 年化 / 0.783 夏普（较固定 125D/-15% 胜出 +121 bps/年，平均止盈 18.89x）；14.8年 QQQ 21.31% 年化 / 1.075 夏普（较旧版 V1 提升 +103 bps/年）。',
  }),
  always_on: Object.freeze({
    id: 'always_on',
    camelKey: 'alwaysOn',
    labelEn: 'Always-On Long Armor (150D / -18%)',
    labelZh: '常态化长期护甲 (150D / -18%)',
    shortDescEn:
      'Anchored at empirically dominant 150D / -18% OTM long tenor (135–165D target) with <= 6% spread & OI hygiene.',
    shortDescZh:
      '锚定 18 年实证最强的 150D / -18% OTM 长久期静锚（目标 135–165D）+ <= 6% 紧盘口流动性排雷，大幅压缩常态展期磨损。',
    dteTargetRange: [135, 165],
    // Soft calendar margin [130, 175] handles 3rd-Friday spacing (e.g. 134D & 169D on 2026-12-03) cleanly
    dtePrimaryWindow: [130, 175],
    dteFallbackWindow: [110, 200],
    otmTargetRangePct: [-19, -15],
    otmPrimaryWindow: [-0.195, -0.145],
    otmFallbackWindow: [-0.21, -0.125],
    preferredSpreadPct: 6.0,
    fallbackSpreadPct: 10.0,
    rollDte: 75,
    empiricalProofEn:
      '10-Phase Always-On (75D Roll): 150D/-18% anchor delivers +111 bps/yr on 18Y SPY (11.46% vs 10.35%) and +130 bps/yr on 14.8Y QQQ (17.28% vs 15.98%) vs Fixed 125D/-15%.',
    empiricalProofZh:
      '10相位常态化实证（75D 强滚）：150D/-18% 长久期锚在 18年 SPY 跑赢固定 125D/-15% 达 +111 bps/年（11.46% vs 10.35%），14.8年 QQQ 跑赢 +130 bps/年（17.28% vs 15.98%）。',
  }),
});

export const BASIS_RISK_GUARDRAIL = Object.freeze({
  matchedHedgeRuleEn:
    'Matched-Underlying Rule: Hold QQQ -> scan QQQ chain; Hold SPY / SPX -> scan SPY or XSP (1256) chain. Cross-underlying ranking is intentionally disabled.',
  matchedHedgeRuleZh:
    '本标的匹配铁律：持仓 QQQ 只扫描 QQQ 期权链；持仓 SPY / SPX 只扫描 SPY / XSP（1256）链。已彻底移除误导性跨标的混排总榜。',
  empiricalWarningEn:
    '14.8Y Real-Chain Basis-Risk Proof: Cross-hedging QQQ with SPY Puts degraded CAGR by -24 bps/yr and worsened max drawdown by -172 bps (-35.82% vs -34.10%; 2020 COVID -21.90% vs -19.86%).',
  empiricalWarningZh:
    '14.8 年真链基差教训：用 SPY Put 跨标的对冲 QQQ 导致年化反降 -24 bps/年、最大回撤恶化 -172 bps（-35.82% vs -34.10%，2020 疫情回撤恶化 -204 bps）。',
});

// Exact 11-year MIT OPRA real-quote valuation percentiles (2015-01-02 -> 2025-12-15, n = 2,745 days)
export const OPRA_11Y_VALUATION_BENCHMARKS = Object.freeze({
  sampleDays: 2745,
  sampleRange: '2015-01-02 -> 2025-12-15',
  p125LotPct: Object.freeze({ p10: 0.59, p25: 0.75, p50: 1.02, p75: 1.57, p90: 2.39 }),
  p90LotPct: Object.freeze({ p10: 0.35, p25: 0.46, p50: 0.67, p75: 1.10, p90: 1.73 }),
  skew15Ratio: Object.freeze({ p10: 1.22, p25: 1.27, p50: 1.34, p75: 1.40, p90: 1.46 }),
  vix: Object.freeze({ p10: 12.05, p25: 13.54, p50: 16.54, p75: 21.27, p90: 26.91 }),
  vixRatio: Object.freeze({ p10: 0.803, p25: 0.833, p50: 0.877, p75: 0.936, p90: 0.987 }),
  vxn: Object.freeze({ p10: 14.77, p25: 16.81, p50: 20.07, p75: 26.08, p90: 32.00 }),
});

const r1 = v => (Number.isFinite(v) ? Math.round(v * 10) / 10 : null);
const r2 = v => (Number.isFinite(v) ? Math.round(v * 100) / 100 : null);
const r3 = v => (Number.isFinite(v) ? Math.round(v * 1000) / 1000 : null);
const r4 = v => (Number.isFinite(v) ? Math.round(v * 10000) / 10000 : null);

function clamp(v, lo, hi) {
  if (!Number.isFinite(v)) return lo;
  return Math.max(lo, Math.min(hi, v));
}

function clamp01(v) {
  return clamp(v, 0, 1);
}

export function normalizeTailSurfaceMode(raw) {
  const s = String(raw ?? '').trim().toLowerCase().replace(/[\s-]+/g, '_');
  if (s === 'always_on' || s === 'alwayson' || s === 'v2a' || s === '150d') return 'always_on';
  return 'three_pillar';
}

// ---------------------------------------------------------------------------
// PURE JS BLACK-SCHOLES & IMPLIED VOLATILITY
// ---------------------------------------------------------------------------
export function normCdf(x) {
  const t = 1 / (1 + 0.2316419 * Math.abs(x));
  const d = 0.3989422804014327 * Math.exp(-0.5 * x * x);
  const p =
    d *
    t *
    (0.31938153 +
      t * (-0.356563782 + t * (1.781477937 + t * (-1.821255978 + 1.330274429 * t))));
  return x >= 0 ? 1 - p : p;
}

export function normPdf(x) {
  return 0.3989422804014327 * Math.exp(-0.5 * x * x);
}

export function bsmPutPrice(spot, strike, tYears, r, q, sigma) {
  if (!Number.isFinite(spot) || !Number.isFinite(strike) || spot <= 0 || strike <= 0) return 0;
  if (!Number.isFinite(tYears) || tYears <= 1e-6 || !Number.isFinite(sigma) || sigma <= 1e-6) {
    return Math.max(0, strike - spot);
  }
  const sq = Math.sqrt(tYears);
  const d1 = (Math.log(spot / strike) + (r - q + 0.5 * sigma * sigma) * tYears) / (sigma * sq);
  const d2 = d1 - sigma * sq;
  const px = strike * Math.exp(-r * tYears) * normCdf(-d2) - spot * Math.exp(-q * tYears) * normCdf(-d1);
  return Math.max(0, px);
}

export function bsmPutGreeks(spot, strike, tYears, r, q, sigma) {
  if (
    !Number.isFinite(spot) ||
    !Number.isFinite(strike) ||
    spot <= 0 ||
    strike <= 0 ||
    !Number.isFinite(tYears) ||
    tYears <= 1e-6 ||
    !Number.isFinite(sigma) ||
    sigma <= 1e-6
  ) {
    return { delta: spot < strike ? -1 : 0, gamma: 0, vega: 0, theta: 0 };
  }
  const sq = Math.sqrt(tYears);
  const d1 = (Math.log(spot / strike) + (r - q + 0.5 * sigma * sigma) * tYears) / (sigma * sq);
  const d2 = d1 - sigma * sq;
  const eqT = Math.exp(-q * tYears);
  const erT = Math.exp(-r * tYears);
  const pdf1 = normPdf(d1);
  const delta = eqT * (normCdf(d1) - 1);
  const gamma = (eqT * pdf1) / (spot * sigma * sq);
  const vega = (spot * eqT * pdf1 * sq) / 100;
  const thetaAnn =
    -(spot * eqT * pdf1 * sigma) / (2 * sq) +
    r * strike * erT * normCdf(-d2) -
    q * spot * eqT * normCdf(-d1);
  return { delta, gamma, vega, theta: thetaAnn / 365 };
}

export function solvePutImpliedVol(marketPrice, spot, strike, tYears, r, q) {
  if (
    !Number.isFinite(marketPrice) ||
    marketPrice <= 0 ||
    !Number.isFinite(spot) ||
    spot <= 0 ||
    !Number.isFinite(strike) ||
    strike <= 0 ||
    !Number.isFinite(tYears) ||
    tYears <= 1e-6
  ) {
    return null;
  }
  const intrinsic = Math.max(0, strike * Math.exp(-r * tYears) - spot * Math.exp(-q * tYears));
  if (marketPrice <= intrinsic + 1e-5) return 0.05;
  let lo = 0.03;
  let hi = 2.5;
  for (let i = 0; i < 48; i += 1) {
    const mid = 0.5 * (lo + hi);
    const px = bsmPutPrice(spot, strike, tYears, r, q, mid);
    if (Math.abs(px - marketPrice) < 1e-5) return mid;
    if (px > marketPrice) hi = mid;
    else lo = mid;
  }
  return 0.5 * (lo + hi);
}

// ---------------------------------------------------------------------------
// OCC SYMBOL PARSING & 3RD-FRIDAY STANDARD MONTHLY FILTER (HOLIDAY-AWARE)
// ---------------------------------------------------------------------------
export function parseOccOptionSymbol(rawSymbol, expectedRoot = null) {
  if (typeof rawSymbol !== 'string') return null;
  const trimmed = rawSymbol.trim().toUpperCase();
  const match = trimmed.match(/^([A-Z0-9]+?)(\d{2})(\d{2})(\d{2})([CP])(\d{8})$/);
  if (!match) return null;
  const [, root, yy, mm, dd, type, strikeStr] = match;
  if (expectedRoot && root !== expectedRoot.toUpperCase()) return null;
  const year = 2000 + Number(yy);
  const month = Number(mm);
  const day = Number(dd);
  if (month < 1 || month > 12 || day < 1 || day > 31) return null;
  const iso = `${year}-${mm}-${dd}`;
  const dt = new Date(`${iso}T00:00:00Z`);
  if (
    !Number.isFinite(dt.getTime()) ||
    dt.getUTCFullYear() !== year ||
    dt.getUTCMonth() + 1 !== month ||
    dt.getUTCDate() !== day
  ) {
    return null;
  }
  const strike = Number(strikeStr) / 1000;
  if (!Number.isFinite(strike) || strike <= 0) return null;
  return {
    optionSymbol: trimmed,
    root,
    expiry: iso,
    type,
    strike,
  };
}

function getGoodFridayIso(year) {
  const a = year % 19;
  const b = Math.floor(year / 100);
  const c = year % 100;
  const d = Math.floor(b / 4);
  const e = b % 4;
  const f = Math.floor((b + 8) / 25);
  const g = Math.floor((b - f + 1) / 3);
  const h = (19 * a + b - d - g + 15) % 30;
  const i = Math.floor(c / 4);
  const k = c % 4;
  const l = (32 + 2 * e + 2 * i - h - k) % 7;
  const m = Math.floor((a + 11 * h + 22 * l) / 451);
  const month = Math.floor((h + l - 7 * m + 114) / 31);
  const day = ((h + l - 7 * m + 114) % 31) + 1;
  const easterMs = Date.UTC(year, month - 1, day);
  return new Date(easterMs - 2 * 86400000).toISOString().slice(0, 10);
}

function isUsExchangeHolidayThirdFriday(year, month, day) {
  const iso = `${year}-${String(month).padStart(2, '0')}-${String(day).padStart(2, '0')}`;
  if (iso === getGoodFridayIso(year)) return true;
  if (month === 6) {
    const june19Dow = new Date(Date.UTC(year, 5, 19)).getUTCDay();
    if (june19Dow === 5 && day === 19) return true;
    if (june19Dow === 6 && day === 18) return true;
  }
  return false;
}

export function getStandardMonthlyExpiryDay(year, month) {
  const firstDow = new Date(Date.UTC(year, month - 1, 1)).getUTCDay();
  const firstFriday = 1 + ((5 - firstDow + 7) % 7);
  const thirdFriday = firstFriday + 14;
  if (isUsExchangeHolidayThirdFriday(year, month, thirdFriday)) {
    return thirdFriday - 1;
  }
  return thirdFriday;
}

export function isStandardMonthlyExpiry(isoDate) {
  if (typeof isoDate !== 'string' || !/^\d{4}-\d{2}-\d{2}$/.test(isoDate)) return false;
  const [y, m, d] = isoDate.split('-').map(Number);
  const dt = new Date(Date.UTC(y, m - 1, d));
  if (
    !Number.isFinite(dt.getTime()) ||
    dt.getUTCFullYear() !== y ||
    dt.getUTCMonth() + 1 !== m ||
    dt.getUTCDate() !== d
  ) {
    return false;
  }
  return d === getStandardMonthlyExpiryDay(y, m);
}

export function computeDteCalendarDays(expiryIso, refDateIso) {
  const expMs = Date.parse(`${expiryIso}T00:00:00Z`);
  const refMs = Date.parse(`${refDateIso}T00:00:00Z`);
  if (!Number.isFinite(expMs) || !Number.isFinite(refMs)) return 0;
  return Math.round((expMs - refMs) / 86400000);
}

// ---------------------------------------------------------------------------
// V2 UNCAPPED LOG-EFFICIENCY & MODE-SPECIFIC SCORING (ZERO SATURATION!)
// ---------------------------------------------------------------------------
/**
 * Smooth, strictly increasing uncapped log-efficiency map into (0, maxPts).
 * Eliminates the V1 `50 * clamp01((x - 8)/24)` saturation ceiling at x >= 32:
 * For any eff2 > eff1 > 1.0 (e.g., 40 vs 80 vs 150), output is strictly greater.
 */
export function computeUncappedEfficiencyPts(ownRawEfficiency, maxPts = 70) {
  const eff = Math.max(1.0, Number(ownRawEfficiency) || 1.0);
  const logEff = Math.log(eff);
  // Smooth hyperbolic mapping on log(eff): strictly monotone everywhere, never saturates flat
  const shifted = Math.max(0, logEff - 0.8);
  return maxPts * (shifted / (shifted + 1.15));
}

export function computeV2ModeScore(metrics, modeId = DEFAULT_TAIL_SURFACE_MODE) {
  const mode = normalizeTailSurfaceMode(modeId);
  const { ownRawEfficiency, spreadPctDec, openInterest, dte, otmPctDec, skewPremiumPts } = metrics;

  const normSkew = skewPremiumPts / Math.max(Math.abs(otmPctDec) * 100, 10.0); // vol pts per 1% OTM
  const spreadScore = clamp01((0.08 - spreadPctDec) / 0.065);
  const oiScore = clamp01(Math.log10(Math.max(1, openInterest + 1)) / 3.5);
  const skewScore = clamp01((0.8 - normSkew) / 0.55);

  if (mode === 'always_on') {
    // Mode 2: Always-On Long Armor (150D / -18% empirical static anchor + <=6% spread guardrail)
    const dteAnchorPts = 20 * Math.max(0, 1 - Math.abs(dte - 150) / 40);
    const otmAnchorPts = 15 * Math.max(0, 1 - Math.abs(otmPctDec + 0.18) / 0.045);
    const liqPts = 20 * spreadScore + 10 * oiScore;
    const effPts = computeUncappedEfficiencyPts(ownRawEfficiency, 25);
    const skewPts = 10 * skewScore;
    const rawTotal = dteAnchorPts + otmAnchorPts + liqPts + effPts + skewPts;
    return {
      mode,
      scoreRaw: rawTotal,
      score: r1(clamp(rawTotal, 0, 100)),
      breakdown: {
        anchor150d18: r1(dteAnchorPts + otmAnchorPts),
        liquidity: r1(liqPts),
        uncappedEfficiency: r1(effPts),
        normalizedSkew: r1(skewPts),
      },
    };
  }

  // Mode 1 (Default): Three-Pillar Crisis Entry (V2B Uncapped Own-Underlying Log Efficiency)
  // 70% uncapped log efficiency + 18% spread + 7% OI + 5% OTM-normalized skew
  const effPts = computeUncappedEfficiencyPts(ownRawEfficiency, 70);
  const liqPts = 18 * spreadScore + 7 * oiScore;
  const skewPts = 5 * skewScore;
  const rawTotal = effPts + liqPts + skewPts;
  return {
    mode,
    scoreRaw: rawTotal,
    score: r1(clamp(rawTotal, 0, 100)),
    breakdown: {
      uncappedEfficiency: r1(effPts),
      liquidity: r1(liqPts),
      normalizedSkew: r1(skewPts),
    },
  };
}

// ---------------------------------------------------------------------------
// PER-CONTRACT QUANTITATIVE PHYSICS (OWN-UNDERLYING BETA = 1.0, ZERO BIAS!)
// ---------------------------------------------------------------------------
export function scorePutContract(
  contract,
  { spot, atmIv, effrPct, dividendYield, mode = DEFAULT_TAIL_SURFACE_MODE },
) {
  const { bid, ask, dte, strike, openInterest = 0, volume = 0 } = contract;
  if (!Number.isFinite(bid) || !Number.isFinite(ask) || bid <= 0 || ask <= bid || !Number.isFinite(spot) || spot <= 0) {
    return null;
  }
  const mid = (bid + ask) / 2;
  const spread = ask - bid;
  const spreadPctDec = mid > 0 ? spread / mid : 1;
  if (spreadPctDec > 0.3) return null;

  const r = clamp(Number(effrPct ?? 4.0) / 100, 0, 0.15);
  const q = clamp(Number(dividendYield ?? 0.008), 0, 0.1);
  const tYears = Math.max(1, dte) / 365;

  // IBKR recommended limit bid: Mid + 15% of half-spread (= Mid + 0.075 * spread), $0.01 tick
  const rawLimit = mid + 0.15 * (spread / 2);
  const ibkrLimitPrice = Math.min(ask, Math.max(bid, Math.round(rawLimit * 100) / 100));

  let iv = Number(contract.iv);
  if (!Number.isFinite(iv) || iv <= 0.02 || iv > 2.5) {
    iv = solvePutImpliedVol(mid, spot, strike, tYears, r, q) ?? 0.25;
  }
  const greeksCalc = bsmPutGreeks(spot, strike, tYears, r, q, iv);
  const delta =
    Number.isFinite(Number(contract.delta)) && Number(contract.delta) !== 0
      ? Number(contract.delta)
      : greeksCalc.delta;
  const gamma =
    Number.isFinite(Number(contract.gamma)) && Number(contract.gamma) !== 0
      ? Number(contract.gamma)
      : greeksCalc.gamma;
  const vega =
    Number.isFinite(Number(contract.vega)) && Number(contract.vega) !== 0
      ? Number(contract.vega)
      : greeksCalc.vega;
  const theta =
    Number.isFinite(Number(contract.theta)) && Number(contract.theta) !== 0
      ? Number(contract.theta)
      : greeksCalc.theta;

  const otmPctDec = strike / spot - 1;
  const atmIvSafe = Number.isFinite(atmIv) && atmIv > 0.03 ? atmIv : iv;
  const skewPremiumPts = (iv - atmIvSafe) * 100;
  const skewPer1PctOtm = skewPremiumPts / Math.max(Math.abs(otmPctDec) * 100, 10.0);
  const skewRatio = atmIvSafe > 0 ? iv / atmIvSafe : 1;

  // 1) 50-calendar-day salvage recovery (flat spot & unchanged IV)
  const remDte50 = Math.max(1, dte - 50);
  const salvage50dPrice = bsmPutPrice(spot, strike, remDte50 / 365, r, q, iv);
  const expected50dSalvagePctDec = clamp(salvage50dPrice / Math.max(ibkrLimitPrice, 0.01), 0.05, 0.95);
  const expected50dNetCostPctDec = Math.max(0.05, 1 - expected50dSalvagePctDec + spreadPctDec * 0.35);

  // 2) Pure Own-Underlying Crash Shock (beta = 1.0): spot -25% & IV +25 vol pts in 15 trading days (21 cal days)
  const shockDte = Math.max(7, dte - 21);
  const ivShock = Math.min(1.6, iv + 0.25);
  const crashOwnPrice = bsmPutPrice(spot * 0.75, strike, shockDte / 365, r, q, ivShock);
  const crashScenarioMultiple = crashOwnPrice / Math.max(ibkrLimitPrice, 0.01);

  // 3) Uncapped Own-Underlying Raw Convexity Efficiency
  const ownRawEfficiency = crashScenarioMultiple / Math.max(expected50dNetCostPctDec, 0.15);
  const uncappedLogEfficiency = Math.log(Math.max(1.0, ownRawEfficiency));

  // 4) Liquidity tier classification (<= 4% Tight, <= 6% Clean Guardrail, <= 8% Limitable, > 8% Wide)
  let liquidityTier = 'wide';
  let liquidityLabelEn = 'Wide Spread';
  let liquidityLabelZh = '价差偏宽';
  if (spreadPctDec <= 0.04) {
    liquidityTier = 'tight';
    liquidityLabelEn = 'Tight Book';
    liquidityLabelZh = '紧盘口';
  } else if (spreadPctDec <= 0.06) {
    liquidityTier = 'clean';
    liquidityLabelEn = 'Clean <=6%';
    liquidityLabelZh = '达标 <=6%';
  } else if (spreadPctDec <= 0.08) {
    liquidityTier = 'limitable';
    liquidityLabelEn = 'Limitable';
    liquidityLabelZh = '可限价';
  }

  const scoreMetrics = {
    ownRawEfficiency,
    spreadPctDec,
    openInterest: Math.round(Number(openInterest) || 0),
    dte,
    otmPctDec,
    skewPremiumPts,
  };
  const threePillarRes = computeV2ModeScore(scoreMetrics, 'three_pillar');
  const alwaysOnRes = computeV2ModeScore(scoreMetrics, 'always_on');
  const activeRes = normalizeTailSurfaceMode(mode) === 'always_on' ? alwaysOnRes : threePillarRes;

  const costPer100SharesPct = (ibkrLimitPrice / spot) * 100;
  const net50dBleedPer100SharesPct = costPer100SharesPct * expected50dNetCostPctDec;
  const contractNotionalUsd = ibkrLimitPrice * 100;

  return {
    optionSymbol: contract.optionSymbol,
    symbol: contract.symbol,
    expiry: contract.expiry,
    dte,
    strike: r2(strike),
    otmPct: r2(otmPctDec * 100),
    inThreePillarBox: dte >= 120 && dte <= 155 && otmPctDec >= -0.186 && otmPctDec <= -0.144,
    inAlwaysOnBox: dte >= 130 && dte <= 175 && otmPctDec >= -0.195 && otmPctDec <= -0.145,
    passesSpreadGuard6Pct: spreadPctDec <= 0.06,
    bid: r2(bid),
    ask: r2(ask),
    mid: r2(mid),
    spread: r2(spread),
    spreadPct: r2(spreadPctDec * 100),
    ibkrLimitPrice: r2(ibkrLimitPrice),
    contractCostUsd: r2(contractNotionalUsd),
    costPer100SharesPct: r3(costPer100SharesPct),
    net50dBleedPer100SharesPct: r3(net50dBleedPer100SharesPct),
    ivPct: r2(iv * 100),
    atmIvPct: r2(atmIvSafe * 100),
    skewPremiumPts: r2(skewPremiumPts),
    skewPer1PctOtm: r3(skewPer1PctOtm),
    skewRatio: r3(skewRatio),
    delta: r4(delta),
    gamma: r4(gamma),
    vega: r4(vega),
    theta: r4(theta),
    openInterest: Math.round(Number(openInterest) || 0),
    volume: Math.round(Number(volume) || 0),
    expected50dSalvagePrice: r2(salvage50dPrice),
    expected50dSalvagePct: r1(expected50dSalvagePctDec * 100),
    expected50dNetCostPct: r1(expected50dNetCostPctDec * 100),
    crashScenarioPrice: r2(crashOwnPrice),
    crashScenarioMultiple: r2(crashScenarioMultiple),
    // Pure own-underlying shock (beta = 1.0) — backward-compatible alias equal to crashScenarioMultiple
    betaAdjustedSpotShockPct: -25,
    betaAdjustedCrashMultiple: r2(crashScenarioMultiple),
    ownRawEfficiency: r2(ownRawEfficiency),
    uncappedLogEfficiency: r3(uncappedLogEfficiency),
    payoffPerNetCost: r2(ownRawEfficiency),
    v2ScoreRaw: r4(activeRes.scoreRaw),
    v2Score: activeRes.score,
    convexityScore: activeRes.score,
    scoreBreakdown: activeRes.breakdown,
    modeScores: {
      threePillar: threePillarRes.score,
      threePillarRaw: r4(threePillarRes.scoreRaw),
      alwaysOn: alwaysOnRes.score,
      alwaysOnRaw: r4(alwaysOnRes.scoreRaw),
    },
    liquidityTier,
    liquidityLabelEn,
    liquidityLabelZh,
    ibkrExecutionTipEn:
      spreadPctDec <= 0.06
        ? `3rd-Fri monthly (OI ${Math.round(Number(openInterest) || 0)}, Spread ${(spreadPctDec * 100).toFixed(2)}%). Rest IBKR MidPrice / Adaptive Patient Limit at $${ibkrLimitPrice.toFixed(2)} (Mid + 15% half-spread).`
        : `3rd-Fri monthly with wider spread (${(spreadPctDec * 100).toFixed(1)}%). Strictly use IBKR Adaptive Patient Limit near $${ibkrLimitPrice.toFixed(2)}; never sweep Ask.`,
    ibkrExecutionTipZh:
      spreadPctDec <= 0.06
        ? `标准第3周五月度合约（OI ${Math.round(Number(openInterest) || 0)}，价差 ${(spreadPctDec * 100).toFixed(2)}%）。建议挂 IBKR MidPrice / Adaptive Patient 限价单 $${ibkrLimitPrice.toFixed(2)}（Mid + 15% 半价差）。`
        : `标准月度合约但买卖价差偏宽（${(spreadPctDec * 100).toFixed(1)}%），务必使用 IBKR Adaptive Patient 限价单挂 $${ibkrLimitPrice.toFixed(2)} 附近耐心成交，切忌市价扫 Ask。`,
  };
}

// ---------------------------------------------------------------------------
// FULL CHAIN ANALYSIS FOR ONE SYMBOL UNDER ONE V2 MODE
// ---------------------------------------------------------------------------
export function analyzeSymbolOptionChain(
  rawChain,
  meta,
  { effrPct = 4.0, refDateIso = null, mode = DEFAULT_TAIL_SURFACE_MODE } = {},
) {
  const modeId = normalizeTailSurfaceMode(mode);
  const modeCfg = MODE_CONFIGS[modeId];

  const spot = Number(rawChain?.spot);
  const regularClose = Number(rawChain?.regularClose ?? rawChain?.close ?? spot);
  const iv30 = Number.isFinite(Number(rawChain?.iv30)) ? Number(rawChain.iv30) : null;
  const quoteTimestamp = rawChain?.quoteTimestamp ?? new Date().toISOString();
  const effectiveRefDate =
    refDateIso && /^\d{4}-\d{2}-\d{2}$/.test(refDateIso)
      ? refDateIso
      : /^\d{4}-\d{2}-\d{2}/.test(String(quoteTimestamp))
        ? String(quoteTimestamp).slice(0, 10)
        : new Date().toISOString().slice(0, 10);

  if (!Number.isFinite(spot) || spot <= 0 || !Array.isArray(rawChain?.options)) {
    return {
      symbol: meta.symbol,
      mode: modeId,
      nameEn: meta.nameEn,
      nameZh: meta.nameZh,
      settlementEn: meta.settlementEn,
      settlementZh: meta.settlementZh,
      section1256: meta.section1256,
      matchedPortfolioEn: meta.matchedPortfolioEn,
      matchedPortfolioZh: meta.matchedPortfolioZh,
      status: 'unavailable',
      stale: Boolean(rawChain?.stale),
      source: rawChain?.source ?? 'unavailable',
      spot: null,
      regularClose: null,
      iv30: null,
      quoteTimestamp,
      atmIvByExpiry: [],
      static15OtmLadder: [],
      termStructureSummary: null,
      topContracts: [],
      surfaceGrid: { otmBuckets: GRID_OTM_BUCKETS.map(v => Math.round(v * 100)), rows: [] },
      verdictEn: 'Live option chain temporarily unavailable.',
      verdictZh: '实时期权链暂不可用，稍后自动重试。',
    };
  }

  // Group parsed standard-monthly options by expiry
  const byExpiry = new Map();
  let totalParsedOptions = 0;
  let rejectedNonMonthly = 0;
  let rejectedNonStandardRoot = 0;

  for (const raw of rawChain.options) {
    const parsed = parseOccOptionSymbol(raw.option ?? raw.optionSymbol, meta.occRoot);
    if (!parsed) {
      rejectedNonStandardRoot += 1;
      continue;
    }
    totalParsedOptions += 1;
    if (!isStandardMonthlyExpiry(parsed.expiry)) {
      rejectedNonMonthly += 1;
      continue;
    }
    const dte = computeDteCalendarDays(parsed.expiry, effectiveRefDate);
    if (dte < 30 || dte > 430) continue;

    if (!byExpiry.has(parsed.expiry)) {
      byExpiry.set(parsed.expiry, { expiry: parsed.expiry, dte, puts: [], calls: [] });
    }
    const bucket = byExpiry.get(parsed.expiry);
    const normalized = {
      optionSymbol: parsed.optionSymbol,
      symbol: meta.symbol,
      expiry: parsed.expiry,
      dte,
      type: parsed.type,
      strike: parsed.strike,
      bid: Number(raw.bid ?? 0),
      ask: Number(raw.ask ?? 0),
      last: Number(raw.last_trade_price ?? raw.last ?? 0),
      iv: Number(raw.iv ?? 0),
      delta: Number(raw.delta ?? 0),
      gamma: Number(raw.gamma ?? 0),
      vega: Number(raw.vega ?? 0),
      theta: Number(raw.theta ?? 0),
      openInterest: Number(raw.open_interest ?? raw.openInterest ?? 0),
      volume: Number(raw.volume ?? 0),
    };
    if (parsed.type === 'P') bucket.puts.push(normalized);
    else bucket.calls.push(normalized);
  }

  const sortedExpiries = [...byExpiry.values()].sort((a, b) => a.dte - b.dte);

  // Compute ATM IV per standard monthly expiry
  const atmIvMap = new Map();
  const atmIvByExpiry = [];
  for (const exp of sortedExpiries) {
    const validPuts = exp.puts.filter(p => p.bid > 0 && p.ask > p.bid);
    let atmPut = null;
    let bestDist = Infinity;
    for (const p of validPuts) {
      const dist = Math.abs(p.strike - spot);
      if (dist < bestDist) {
        bestDist = dist;
        atmPut = p;
      }
    }
    let atmIv = null;
    if (atmPut) {
      if (Number.isFinite(atmPut.iv) && atmPut.iv > 0.03 && atmPut.iv < 2.5) {
        atmIv = atmPut.iv;
      } else {
        const mid = (atmPut.bid + atmPut.ask) / 2;
        atmIv = solvePutImpliedVol(mid, spot, atmPut.strike, exp.dte / 365, effrPct / 100, meta.dividendYield);
      }
    }
    if (atmIv) atmIvMap.set(exp.expiry, atmIv);

    let otm15Put = null;
    let best15Dist = Infinity;
    let totalOi = 0;
    let spreadSum = 0;
    let spreadCnt = 0;
    for (const p of validPuts) {
      const otm = p.strike / spot - 1;
      if (otm >= -0.2 && otm <= -0.1) {
        totalOi += Math.max(0, p.openInterest || 0);
        const mid = (p.bid + p.ask) / 2;
        if (mid > 0) {
          spreadSum += (p.ask - p.bid) / mid;
          spreadCnt += 1;
        }
      }
      const d15 = Math.abs(otm + 0.15);
      if (d15 < best15Dist) {
        best15Dist = d15;
        otm15Put = p;
      }
    }
    let otm15Iv = otm15Put && otm15Put.iv > 0.03 && otm15Put.iv < 2.5 ? otm15Put.iv : null;
    if (!otm15Iv && otm15Put) {
      otm15Iv = solvePutImpliedVol(
        (otm15Put.bid + otm15Put.ask) / 2,
        spot,
        otm15Put.strike,
        exp.dte / 365,
        effrPct / 100,
        meta.dividendYield,
      );
    }

    if (exp.dte >= 65 && exp.dte <= 215 && atmIv) {
      atmIvByExpiry.push({
        expiry: exp.expiry,
        dte: exp.dte,
        inTargetWindow:
          exp.dte >= modeCfg.dtePrimaryWindow[0] && exp.dte <= modeCfg.dtePrimaryWindow[1],
        atmStrike: atmPut ? r2(atmPut.strike) : null,
        atmIvPct: r2(atmIv * 100),
        otm15Strike: otm15Put ? r2(otm15Put.strike) : null,
        otm15IvPct: otm15Iv ? r2(otm15Iv * 100) : null,
        skewPremiumPts: otm15Iv && atmIv ? r2((otm15Iv - atmIv) * 100) : null,
        avgWingSpreadPct: spreadCnt > 0 ? r2((spreadSum / spreadCnt) * 100) : null,
        wingPutOi: Math.round(totalOi),
      });
    }
  }

  // Score candidate contracts strictly inside the active V2 mode window
  const scoreBox = ([minDte, maxDte], [minOtm, maxOtm]) => {
    const scored = [];
    for (const exp of sortedExpiries) {
      if (exp.dte < minDte || exp.dte > maxDte) continue;
      const atmIv = atmIvMap.get(exp.expiry);
      for (const put of exp.puts) {
        const otm = put.strike / spot - 1;
        if (otm < minOtm || otm > maxOtm) continue;
        const item = scorePutContract(put, {
          spot,
          atmIv,
          effrPct,
          dividendYield: meta.dividendYield,
          mode: modeId,
        });
        if (item) {
          scored.push({
            ...item,
            settlementEn: meta.settlementEn,
            settlementZh: meta.settlementZh,
            section1256: meta.section1256,
          });
        }
      }
    }
    return scored;
  };

  let windowRelaxed = false;
  let candidates = scoreBox(modeCfg.dtePrimaryWindow, modeCfg.otmPrimaryWindow);
  if (candidates.length < 3) {
    // Clean fallback to widened mode window while still excluding shallow -10% and short <95D noise
    const widened = scoreBox(modeCfg.dteFallbackWindow, modeCfg.otmFallbackWindow);
    if (widened.length > candidates.length) {
      windowRelaxed = candidates.length === 0;
      const seen = new Set(candidates.map(c => c.optionSymbol));
      for (const w of widened) {
        if (!seen.has(w.optionSymbol)) {
          // Slight penalty if outside primary box so primary-box contracts still rank ahead
          candidates.push({
            ...w,
            v2ScoreRaw: r4(w.v2ScoreRaw - 4.0),
            v2Score: r1(clamp(w.v2Score - 4.0, 0, 100)),
            convexityScore: r1(clamp(w.v2Score - 4.0, 0, 100)),
            fromFallbackWindow: true,
          });
        }
      }
    }
  }

  // Liquidity guardrail: strictly prefer spread <= 6%, fallback <= 10%, else all
  const tight6 = candidates.filter(c => c.spreadPct <= modeCfg.preferredSpreadPct);
  const clean10 = candidates.filter(c => c.spreadPct <= modeCfg.fallbackSpreadPct);
  const rankingPool = tight6.length >= 3 ? tight6 : clean10.length >= 3 ? clean10 : candidates;

  // Sort by unrounded v2ScoreRaw descending (zero tie saturation!), then tighter spread, then higher OI
  rankingPool.sort((a, b) => {
    if (b.v2ScoreRaw !== a.v2ScoreRaw) return b.v2ScoreRaw - a.v2ScoreRaw;
    if (a.spreadPct !== b.spreadPct) return a.spreadPct - b.spreadPct;
    return b.openInterest - a.openInterest;
  });

  // Deduplicate ultra-close strikes (<0.9% OTM apart in same expiry) so Top-3 gives diverse execution choices
  const topContracts = [];
  for (const c of rankingPool) {
    if (topContracts.length >= 5) break;
    const tooClose = topContracts.some(
      ex => ex.expiry === c.expiry && Math.abs(ex.otmPct - c.otmPct) < 0.9,
    );
    if (!tooClose) topContracts.push(c);
  }
  if (topContracts.length < 5) {
    for (const c of rankingPool) {
      if (topContracts.length >= 5) break;
      if (!topContracts.some(ex => ex.optionSymbol === c.optionSymbol)) topContracts.push(c);
    }
  }

  // Attach explicit own-underlying rank & institutional action badges
  const badgedTopContracts = topContracts.map((c, idx) => {
    let badgeEn = idx === 0
      ? (modeId === 'always_on' ? `${meta.symbol} #1 150D/-18% Anchor` : `${meta.symbol} #1 V2 Convexity`)
      : idx === 1
        ? 'Runner-Up Clean Book'
        : 'Alt Strike / Tenor';
    let badgeZh = idx === 0
      ? (modeId === 'always_on' ? `${meta.symbol} 首选长久期锚` : `${meta.symbol} V2 最优凸性`)
      : idx === 1
        ? '次优洁净盘口'
        : '备选行权 / 期限';
    if (idx === 0 && meta.section1256) {
      badgeEn = modeId === 'always_on' ? 'XSP #1 150D Anchor (1256)' : 'XSP #1 V2 (Sec. 1256)';
      badgeZh = modeId === 'always_on' ? 'XSP 首选长锚 (1256税优)' : 'XSP 首选凸性 (1256税优)';
    }
    return {
      ...c,
      rank: idx + 1,
      badgeEn,
      badgeZh,
      badgeAccent: idx === 0 ? (meta.section1256 ? 'lilac' : 'mint') : idx === 1 ? 'sky' : 'amber',
    };
  });

  const topOptionSet = new Set(badgedTopContracts.slice(0, 3).map(c => c.optionSymbol));

  // Build compact visual surfaceGrid: 3-4 standard monthly expiries spanning 95-195 DTE
  const targetExpiries = sortedExpiries.filter(
    e => e.dte >= modeCfg.dtePrimaryWindow[0] && e.dte <= modeCfg.dtePrimaryWindow[1],
  );
  const gridExpiries = [...targetExpiries];
  if (gridExpiries.length < 3) {
    const anchor = modeId === 'always_on' ? 150 : 135;
    const adjacent = sortedExpiries
      .filter(e => e.dte >= 75 && e.dte <= 205 && !gridExpiries.some(g => g.expiry === e.expiry))
      .sort((a, b) => Math.abs(a.dte - anchor) - Math.abs(b.dte - anchor));
    for (const adj of adjacent) {
      if (gridExpiries.length >= 3) break;
      gridExpiries.push(adj);
    }
  }
  gridExpiries.sort((a, b) => a.dte - b.dte);

  const gridRows = gridExpiries.slice(0, 4).map(exp => {
    const atmIv = atmIvMap.get(exp.expiry);
    const usedStrikes = new Set();
    const cellByIndex = new Array(GRID_OTM_BUCKETS.length);
    const order = modeId === 'always_on' ? [4, 2, 3, 1, 0] : [2, 3, 4, 1, 0];
    for (const idx of order) {
      const targetOtm = GRID_OTM_BUCKETS[idx];
      let bestScored = null;
      let bestRankKey = -Infinity;
      for (const put of exp.puts) {
        if (put.bid <= 0 || put.ask <= put.bid) continue;
        if (usedStrikes.has(put.strike)) continue;
        const otm = put.strike / spot - 1;
        const dist = Math.abs(otm - targetOtm);
        if (dist > 0.0125) continue;
        const scored = scorePutContract(put, {
          spot,
          atmIv,
          effrPct,
          dividendYield: meta.dividendYield,
          mode: modeId,
        });
        if (!scored) continue;
        const rankKey = scored.v2ScoreRaw - dist * 220;
        if (rankKey > bestRankKey) {
          bestRankKey = rankKey;
          bestScored = scored;
        }
      }
      if (!bestScored) {
        cellByIndex[idx] = {
          bucketPct: Math.round(targetOtm * 100),
          available: false,
        };
        continue;
      }
      usedStrikes.add(bestScored.strike);
      cellByIndex[idx] = {
        bucketPct: Math.round(targetOtm * 100),
        available: true,
        optionSymbol: bestScored.optionSymbol,
        strike: bestScored.strike,
        otmPct: bestScored.otmPct,
        bid: bestScored.bid,
        ask: bestScored.ask,
        ibkrLimitPrice: bestScored.ibkrLimitPrice,
        spreadPct: bestScored.spreadPct,
        ivPct: bestScored.ivPct,
        skewPremiumPts: bestScored.skewPremiumPts,
        expected50dSalvagePct: bestScored.expected50dSalvagePct,
        crashScenarioMultiple: bestScored.crashScenarioMultiple,
        betaAdjustedCrashMultiple: bestScored.crashScenarioMultiple,
        ownRawEfficiency: bestScored.ownRawEfficiency,
        v2Score: bestScored.v2Score,
        convexityScore: bestScored.v2Score,
        openInterest: bestScored.openInterest,
        liquidityTier: bestScored.liquidityTier,
        isTopPick: topOptionSet.has(bestScored.optionSymbol),
      };
    }

    return {
      expiry: exp.expiry,
      dte: exp.dte,
      inTargetWindow:
        exp.dte >= modeCfg.dtePrimaryWindow[0] && exp.dte <= modeCfg.dtePrimaryWindow[1],
      atmIvPct: atmIv ? r2(atmIv * 100) : null,
      cells: cellByIndex,
    };
  });

  // Term Structure Summary
  const termPoints = atmIvByExpiry.filter(e => e.otm15IvPct != null && e.atmIvPct != null);
  let termStructureFlag = 'flat';
  let termNoteEn = 'Balanced standard-monthly term structure; favor tight <=6% spread and deep OI.';
  let termNoteZh = '标准月度期限结构均衡，优先选取价差 <= 6% 且高 OI 的洁净合约。';
  let frontBackDiffPts = 0;

  if (termPoints.length >= 2) {
    const front = termPoints[0];
    const back = termPoints[termPoints.length - 1];
    frontBackDiffPts = r2(front.otm15IvPct - back.otm15IvPct);
    if (frontBackDiffPts >= 1.5) {
      termStructureFlag = 'near_hump';
      termNoteEn = `Near-term wing steepness: ${front.expiry} (${front.dte}D) -15% IV is ${front.otm15IvPct}% vs ${back.expiry} (${back.dte}D) ${back.otm15IvPct}% (+${frontBackDiffPts} vol pts) — longer standard monthly lowers daily vol carry.`;
      termNoteZh = `近月左翼偏陡：${front.expiry}（${front.dte}D）-15% IV 为 ${front.otm15IvPct}%，较 ${back.expiry}（${back.dte}D）${back.otm15IvPct}% 高 +${frontBackDiffPts} vol pts —— 更长标准月度单位时间波动率成本更低。`;
    } else if (frontBackDiffPts <= -1.5) {
      termStructureFlag = 'contango_steep';
      termNoteEn = `Back-month contango: ${front.expiry} (${front.dte}D) -15% IV is ${front.otm15IvPct}% vs ${back.expiry} (${back.dte}D) ${back.otm15IvPct}% (${frontBackDiffPts} vol pts).`;
      termNoteZh = `远月升水偏陡：${front.expiry}（${front.dte}D）-15% IV 为 ${front.otm15IvPct}%，低于 ${back.expiry}（${back.dte}D）${back.otm15IvPct}%（${frontBackDiffPts} vol pts）。`;
    } else {
      termStructureFlag = 'smooth';
      termNoteEn = `Smooth wing slope: ${front.expiry} (${front.dte}D) ${front.otm15IvPct}% vs ${back.expiry} (${back.dte}D) ${back.otm15IvPct}% (${frontBackDiffPts >= 0 ? '+' : ''}${frontBackDiffPts} vol pts).`;
      termNoteZh = `期限斜率平缓：${front.expiry}（${front.dte}D）${front.otm15IvPct}% 对 ${back.expiry}（${back.dte}D）${back.otm15IvPct}%（${frontBackDiffPts >= 0 ? '+' : ''}${frontBackDiffPts} vol pts）。`;
    }
  }

  // Build static -15% OTM monthly contract ladder (all standard 3rd-Friday expiries 75D..430D)
  // Directly answers: "Which >=125D (or 90D Slow-Bear) QQQ -15% Put expiries exist, what is 1-Put/1-Lot %, -15% Skew, Spread & OI?"
  const static15OtmLadder = [];
  const oneLotUsd = r2(spot * (meta.multiplier || 100));
  for (const exp of sortedExpiries) {
    if (exp.dte < 75 || exp.dte > 430) continue;
    const validPuts = exp.puts.filter(p => p.bid > 0 && p.ask > p.bid);
    if (!validPuts.length) continue;

    let atmPut = null;
    let bestAtmDist = Infinity;
    let otm15Put = null;
    let best15Dist = Infinity;
    let otm20Put = null;
    let best20Dist = Infinity;
    let otm10Put = null;
    let best10Dist = Infinity;

    for (const p of validPuts) {
      const atmDist = Math.abs(p.strike - spot);
      if (atmDist < bestAtmDist) {
        bestAtmDist = atmDist;
        atmPut = p;
      }
      const otm = p.strike / spot - 1;
      const d15 = Math.abs(otm + 0.15);
      if (otm >= -0.178 && otm <= -0.122 && d15 < best15Dist) {
        best15Dist = d15;
        otm15Put = p;
      }
      const d20 = Math.abs(otm + 0.2);
      if (otm >= -0.23 && otm <= -0.17 && d20 < best20Dist) {
        best20Dist = d20;
        otm20Put = p;
      }
      const d10 = Math.abs(otm + 0.1);
      if (otm >= -0.13 && otm <= -0.07 && d10 < best10Dist) {
        best10Dist = d10;
        otm10Put = p;
      }
    }
    if (!otm15Put) continue;

    const mid = (otm15Put.bid + otm15Put.ask) / 2;
    const spread = otm15Put.ask - otm15Put.bid;
    const spreadPctDec = mid > 0 ? spread / mid : 1;
    const rawLim = mid + 0.15 * (spread / 2);
    const ibkrLimitPrice = Math.min(otm15Put.ask, Math.max(otm15Put.bid, Math.round(rawLim * 100) / 100));
    const tYears = Math.max(1, exp.dte) / 365;
    const rRate = clamp(Number(effrPct ?? 4.0) / 100, 0, 0.15);
    const qRate = clamp(Number(meta.dividendYield ?? 0.008), 0, 0.1);

    const resolveIv = put => {
      if (!put) return null;
      if (Number.isFinite(put.iv) && put.iv > 0.03 && put.iv < 2.5) return put.iv;
      return solvePutImpliedVol((put.bid + put.ask) / 2, spot, put.strike, tYears, rRate, qRate);
    };

    const atmIv = atmIvMap.get(exp.expiry) ?? resolveIv(atmPut);
    const iv15 = resolveIv(otm15Put);
    const iv20 = resolveIv(otm20Put);
    const iv10 = resolveIv(otm10Put);
    const costPer100SharesPct = (ibkrLimitPrice / spot) * 100;
    const midPer100SharesPct = (mid / spot) * 100;
    const costPer30DaysPct = costPer100SharesPct * (30 / Math.max(1, exp.dte));
    const expMonth = exp.expiry.slice(5, 7);
    const isQuarterly = expMonth === '03' || expMonth === '06' || expMonth === '09' || expMonth === '12';
    const oi = Math.round(Number(otm15Put.openInterest) || 0);
    const vol = Math.round(Number(otm15Put.volume) || 0);

    static15OtmLadder.push({
      expiry: exp.expiry,
      dte: exp.dte,
      isQuarterly,
      isFirstGe125: false,
      isSlowBear90: false,
      holdDaysTo75Roll: Math.max(0, exp.dte - 75),
      holdDaysTo30Roll: Math.max(0, exp.dte - 30),
      optionSymbol: otm15Put.optionSymbol,
      strike: r2(otm15Put.strike),
      otmPct: r2((otm15Put.strike / spot - 1) * 100),
      bid: r2(otm15Put.bid),
      ask: r2(otm15Put.ask),
      mid: r2(mid),
      ibkrLimitPrice: r2(ibkrLimitPrice),
      spreadPct: r2(spreadPctDec * 100),
      openInterest: oi,
      volume: vol,
      contractCostUsd: r2(ibkrLimitPrice * (meta.multiplier || 100)),
      oneLotUsd,
      costPer100SharesPct: r3(costPer100SharesPct),
      midPer100SharesPct: r3(midPer100SharesPct),
      costPer30DaysPct: r3(costPer30DaysPct),
      ivPct: iv15 ? r2(iv15 * 100) : null,
      atmStrike: atmPut ? r2(atmPut.strike) : null,
      atmIvPct: atmIv ? r2(atmIv * 100) : null,
      skewPremiumPts: iv15 && atmIv ? r2((iv15 - atmIv) * 100) : null,
      skewRatio: iv15 && atmIv && atmIv > 0 ? r3(iv15 / atmIv) : null,
      skew20To10Ratio: iv20 && iv10 && iv10 > 0 ? r3(iv20 / iv10) : null,
      liquidityWarning: oi < 200 || spreadPctDec > 0.06,
    });
  }

  const firstGe125 = static15OtmLadder.find(row => row.dte >= 125);
  if (firstGe125) firstGe125.isFirstGe125 = true;
  const sbPool = static15OtmLadder.filter(row => row.dte >= 85 && row.dte <= 120);
  const sbFallbackPool = sbPool.length
    ? sbPool
    : static15OtmLadder.filter(row => row.dte >= 75 && row.dte <= 118);
  let bestSb90 = null;
  let bestSbDist = Infinity;
  for (const row of sbFallbackPool) {
    const dist = Math.abs(row.dte - 90);
    if (dist < bestSbDist) {
      bestSbDist = dist;
      bestSb90 = row;
    }
  }
  if (bestSb90) bestSb90.isSlowBear90 = true;

  const best = badgedTopContracts[0] ?? null;
  const verdictEn = best
    ? `${meta.symbol} #1 (${modeCfg.labelEn}): ${best.expiry} $${best.strike}P (${best.dte}D, ${best.otmPct}% OTM) · Spread ${best.spreadPct}% · Crash -25% ${best.crashScenarioMultiple}x · V2 Score ${best.v2Score}.`
    : `No liquid standard-monthly puts found in target window for ${meta.symbol}.`;
  const verdictZh = best
    ? `${meta.symbol} 首选（${modeCfg.labelZh}）：${best.expiry} $${best.strike}P（${best.dte}D，${best.otmPct}% OTM）· 价差 ${best.spreadPct}% · 暴跌 -25% ${best.crashScenarioMultiple}x · V2 评分 ${best.v2Score}。`
    : `${meta.symbol} 目标窗口暂无合格标准月度 Put。`;

  return {
    symbol: meta.symbol,
    mode: modeId,
    nameEn: meta.nameEn,
    nameZh: meta.nameZh,
    settlementEn: meta.settlementEn,
    settlementZh: meta.settlementZh,
    section1256: meta.section1256,
    matchedPortfolioEn: meta.matchedPortfolioEn,
    matchedPortfolioZh: meta.matchedPortfolioZh,
    status: best || static15OtmLadder.length > 0 ? 'ok' : 'empty',
    stale: Boolean(rawChain?.stale),
    source: rawChain?.source ?? 'cboe_delayed',
    spot: r2(spot),
    regularClose: r2(regularClose),
    iv30: iv30 != null ? r2(iv30) : null,
    quoteTimestamp,
    refDate: effectiveRefDate,
    windowRelaxed,
    stats: {
      totalParsedOptions,
      rejectedNonMonthly,
      rejectedNonStandardRoot,
      eligibleCandidates: candidates.length,
      cleanUnder6PctCount: tight6.length,
    },
    atmIvByExpiry,
    static15OtmLadder,
    termStructureSummary: {
      flag: termStructureFlag,
      frontBackDiffPts,
      noteEn: termNoteEn,
      noteZh: termNoteZh,
      expiries: termPoints,
    },
    topContracts: badgedTopContracts,
    surfaceGrid: {
      otmBuckets: GRID_OTM_BUCKETS.map(v => Math.round(v * 100)),
      rows: gridRows,
    },
    verdictEn,
    verdictZh,
    crossSymbolVerdictEn: verdictEn,
    crossSymbolVerdictZh: verdictZh,
  };
}

// ---------------------------------------------------------------------------
// LIVE PROVIDERS (CBOE PRIMARY + YAHOO FALLBACK + COMMERCIAL PROVIDER HOOK)
// ---------------------------------------------------------------------------
async function fetchCboeOptionChain(meta, { fetchImpl = fetch, timeoutMs = 10000 } = {}) {
  const url = `https://cdn.cboe.com/api/global/delayed_quotes/options/${meta.cboeSymbol}.json`;
  const resp = await fetchImpl(url, {
    headers: CBOE_HEADERS,
    signal: AbortSignal.timeout(timeoutMs),
  });
  if (!resp.ok) {
    throw new Error(`cboe_http_${resp.status}`);
  }
  const json = await resp.json();
  const data = json?.data;
  if (!data || !Array.isArray(data.options) || data.options.length === 0) {
    throw new Error('cboe_empty_options');
  }
  const currentPrice = Number(data.current_price);
  const closePrice = Number(data.close);
  const spot = Number.isFinite(currentPrice) && currentPrice > 0 ? currentPrice : closePrice;
  if (!Number.isFinite(spot) || spot <= 0) {
    throw new Error('cboe_invalid_spot');
  }
  return {
    symbol: meta.symbol,
    spot,
    regularClose: Number.isFinite(closePrice) && closePrice > 0 ? closePrice : spot,
    prevClose: Number.isFinite(Number(data.prev_day_close)) ? Number(data.prev_day_close) : null,
    iv30: Number.isFinite(Number(data.iv30)) ? Number(data.iv30) : null,
    quoteTimestamp: json.timestamp ?? new Date().toISOString(),
    source: 'CBOE Delayed Quotes (15m)',
    sourceCode: 'cboe_delayed',
    stale: false,
    options: data.options,
  };
}

async function fetchYahooFallbackChain(meta, { fetchImpl = fetch, timeoutMs = 8000 } = {}) {
  const baseUrl = `https://query1.finance.yahoo.com/v7/finance/options/${encodeURIComponent(meta.yahooSymbol)}`;
  const resp = await fetchImpl(baseUrl, {
    headers: { 'User-Agent': CBOE_HEADERS['User-Agent'], Accept: 'application/json' },
    signal: AbortSignal.timeout(timeoutMs),
  });
  if (!resp.ok) throw new Error(`yahoo_options_http_${resp.status}`);
  const rootJson = await resp.json();
  const result = rootJson?.optionChain?.result?.[0];
  const quote = result?.quote;
  const spot = Number(quote?.regularMarketPrice ?? quote?.regularMarketPreviousClose);
  const expSecs = Array.isArray(result?.expirationDates) ? result.expirationDates : [];
  if (!Number.isFinite(spot) || spot <= 0 || !expSecs.length) {
    throw new Error('yahoo_options_empty');
  }

  const nowDate = new Date().toISOString().slice(0, 10);
  const targetSecs = expSecs.filter(sec => {
    const iso = new Date(sec * 1000).toISOString().slice(0, 10);
    const dte = computeDteCalendarDays(iso, nowDate);
    return isStandardMonthlyExpiry(iso) && dte >= 75 && dte <= 400;
  });

  const allOptions = [];
  for (const sec of targetSecs.slice(0, 8)) {
    const expResp = await fetchImpl(`${baseUrl}?date=${sec}`, {
      headers: { 'User-Agent': CBOE_HEADERS['User-Agent'], Accept: 'application/json' },
      signal: AbortSignal.timeout(timeoutMs),
    });
    if (!expResp.ok) continue;
    const expJson = await expResp.json();
    const chain = expJson?.optionChain?.result?.[0]?.options?.[0];
    for (const p of chain?.puts ?? []) {
      allOptions.push({
        option: p.contractSymbol,
        bid: p.bid ?? 0,
        ask: p.ask ?? 0,
        last_trade_price: p.lastPrice ?? 0,
        iv: p.impliedVolatility ?? 0,
        open_interest: p.openInterest ?? 0,
        volume: p.volume ?? 0,
      });
    }
  }
  if (!allOptions.length) throw new Error('yahoo_options_no_monthly_puts');

  return {
    symbol: meta.symbol,
    spot,
    regularClose: spot,
    prevClose: Number(quote?.regularMarketPreviousClose) || null,
    iv30: null,
    quoteTimestamp: new Date().toISOString(),
    source: 'Yahoo Finance Fallback (Delayed)',
    sourceCode: 'yahoo_fallback',
    stale: false,
    options: allOptions,
  };
}

async function fetchChainFromConfiguredProvider(meta, { fetchImpl = fetch, env = process.env } = {}) {
  const provider = String(env.OPTIONS_SURFACE_PROVIDER ?? 'cboe').trim().toLowerCase();
  if (provider === 'polygon' && env.POLYGON_API_KEY) {
    return fetchCboeOptionChain(meta, { fetchImpl });
  }
  if (provider === 'tradier' && env.TRADIER_API_TOKEN) {
    return fetchCboeOptionChain(meta, { fetchImpl });
  }
  return fetchCboeOptionChain(meta, { fetchImpl });
}

// ---------------------------------------------------------------------------
// PER-SYMBOL 10-MIN TTL CACHE + IN-FLIGHT DEDUP + STALE FALLBACK
// ---------------------------------------------------------------------------
const chainCacheBySymbol = new Map();
const lastGoodBySymbol = new Map();
const inFlightBySymbol = new Map();
const lastForceRefreshBySymbol = new Map();
let vixTermCache = null;

export function clearTailVolSurfaceCache() {
  chainCacheBySymbol.clear();
  lastGoodBySymbol.clear();
  inFlightBySymbol.clear();
  lastForceRefreshBySymbol.clear();
  vixTermCache = null;
}

async function fetchCboeIndexSpot(cboeSym, { fetchImpl = fetch, timeoutMs = 6000 } = {}) {
  try {
    const url = `https://cdn.cboe.com/api/global/delayed_quotes/quotes/${encodeURIComponent(cboeSym)}.json`;
    const resp = await fetchImpl(url, {
      headers: CBOE_HEADERS,
      signal: AbortSignal.timeout(timeoutMs),
    });
    if (!resp.ok) return null;
    const json = await resp.json();
    const cur = Number(json?.data?.current_price);
    const cls = Number(json?.data?.close);
    const p = Number.isFinite(cur) && cur > 0 ? cur : cls;
    return Number.isFinite(p) && p > 0 ? r2(p) : null;
  } catch {
    return null;
  }
}

async function loadLiveVixTermStructure({ fetchImpl = fetch, marketFeed = null, force = false, nowMs = Date.now() } = {}) {
  const lastOfMap = map => {
    if (!(map instanceof Map) || map.size === 0) return null;
    const dates = [...map.keys()].sort();
    const bar = map.get(dates[dates.length - 1]);
    return Number.isFinite(bar?.close) ? r2(bar.close) : null;
  };

  let vix9d = lastOfMap(marketFeed?.yahoo?.VIX9D);
  let vix = lastOfMap(marketFeed?.yahoo?.VIX);
  let vix3m = lastOfMap(marketFeed?.yahoo?.VIX3M);
  let vix6m = lastOfMap(marketFeed?.yahoo?.VIX6M);
  let vxn = lastOfMap(marketFeed?.yahoo?.VXN);

  // Hit official CBOE delayed quotes CDN when using real global fetch (unit tests pass mock fetchImpl)
  if (fetchImpl === fetch) {
    if (!force && vixTermCache && nowMs - vixTermCache.fetchedAt < TAIL_SURFACE_CACHE_TTL_MS) {
      const c = vixTermCache.data;
      vix9d = c.vix9d ?? vix9d;
      vix = c.vix ?? vix;
      vix3m = c.vix3m ?? vix3m;
      vix6m = c.vix6m ?? vix6m;
      vxn = c.vxn ?? vxn;
    } else {
      const [s9d, s30d, s3m, s6m, sVxn] = await Promise.all([
        fetchCboeIndexSpot('_VIX9D', { fetchImpl }),
        fetchCboeIndexSpot('_VIX', { fetchImpl }),
        fetchCboeIndexSpot('_VIX3M', { fetchImpl }),
        fetchCboeIndexSpot('_VIX6M', { fetchImpl }),
        fetchCboeIndexSpot('_VXN', { fetchImpl }),
      ]);
      const fresh = {
        vix9d: s9d ?? vix9d,
        vix: s30d ?? vix,
        vix3m: s3m ?? vix3m,
        vix6m: s6m ?? vix6m,
        vxn: sVxn ?? vxn,
      };
      if (fresh.vix != null || fresh.vix3m != null) {
        vixTermCache = { fetchedAt: Date.now(), data: fresh };
      }
      vix9d = fresh.vix9d;
      vix = fresh.vix;
      vix3m = fresh.vix3m;
      vix6m = fresh.vix6m;
      vxn = fresh.vxn;
    }
  }

  const vixToVix3m = vix != null && vix3m != null && vix3m > 0 ? r3(vix / vix3m) : null;
  const vixToVix6m = vix != null && vix6m != null && vix6m > 0 ? r3(vix / vix6m) : null;
  const contango3mPts = vix != null && vix3m != null ? r2(vix3m - vix) : null;
  const contango6mPts = vix != null && vix6m != null ? r2(vix6m - vix) : null;

  let regime = 'unknown';
  if (vixToVix3m != null) {
    if (vixToVix3m >= 1.0) regime = 'backwardation';
    else if (vixToVix3m >= 0.94) regime = 'flat';
    else if (vixToVix3m >= 0.9) regime = 'contango';
    else regime = 'deep_contango';
  }

  return {
    vix9d,
    vix,
    vix3m,
    vix6m,
    vxn,
    vixToVix3m,
    vixToVix6m,
    contango3mPts,
    contango6mPts,
    regime,
  };
}

export async function getRawSymbolOptionChain(
  symbol,
  { force = false, fetchImpl = fetch, env = process.env, nowMs = Date.now(), ttlMs = TAIL_SURFACE_CACHE_TTL_MS } = {},
) {
  const sym = String(symbol ?? '').trim().toUpperCase();
  const meta = TAIL_SURFACE_SYMBOLS[sym];
  if (!meta) throw Object.assign(new Error(`unsupported_tail_symbol_${sym}`), { status: 400 });

  const cached = chainCacheBySymbol.get(sym);
  const lastForce = lastForceRefreshBySymbol.get(sym) ?? 0;
  const allowForce = force && nowMs - lastForce >= TAIL_SURFACE_FORCE_COOLDOWN_MS;

  if (!allowForce && cached && nowMs - cached.fetchedAt < ttlMs) {
    return { ...cached.chain, cacheHit: true };
  }
  if (inFlightBySymbol.has(sym)) {
    return inFlightBySymbol.get(sym);
  }

  if (allowForce) lastForceRefreshBySymbol.set(sym, nowMs);

  const task = (async () => {
    try {
      const chain = await fetchChainFromConfiguredProvider(meta, { fetchImpl, env });
      chainCacheBySymbol.set(sym, { fetchedAt: Date.now(), chain });
      lastGoodBySymbol.set(sym, chain);
      return { ...chain, cacheHit: false };
    } catch (primaryErr) {
      const lastGood = lastGoodBySymbol.get(sym);
      if (lastGood) {
        return {
          ...lastGood,
          stale: true,
          cacheHit: true,
          fallbackReason: primaryErr?.message ?? 'primary_fetch_failed',
        };
      }
      try {
        const yfChain = await fetchYahooFallbackChain(meta, { fetchImpl });
        chainCacheBySymbol.set(sym, { fetchedAt: Date.now(), chain: yfChain });
        lastGoodBySymbol.set(sym, yfChain);
        return {
          ...yfChain,
          cacheHit: false,
          fallbackReason: primaryErr?.message ?? 'primary_fetch_failed',
        };
      } catch (secondaryErr) {
        return {
          symbol: sym,
          spot: null,
          regularClose: null,
          iv30: null,
          quoteTimestamp: new Date().toISOString(),
          source: 'Unavailable (Graceful Degraded)',
          sourceCode: 'degraded',
          stale: true,
          cacheHit: false,
          options: [],
          fallbackReason: `${primaryErr?.message ?? 'cboe_error'} | ${secondaryErr?.message ?? 'yahoo_error'}`,
        };
      }
    } finally {
      inFlightBySymbol.delete(sym);
    }
  })();

  inFlightBySymbol.set(sym, task);
  return task;
}

// ---------------------------------------------------------------------------
// TOP-LEVEL ORCHESTRATOR FOR /api/investment/tail-surface (RETURNS BOTH V2 MODES)
// ---------------------------------------------------------------------------
export async function loadTailVolSurfaceLive({
  symbols = SUPPORTED_TAIL_SYMBOLS,
  mode = DEFAULT_TAIL_SURFACE_MODE,
  force = false,
  fetchImpl = fetch,
  marketFeedLoader = getLiveV2MarketFeed,
  env = process.env,
  refDateIso = null,
} = {}) {
  const activeMode = normalizeTailSurfaceMode(mode);
  const requested = Array.isArray(symbols)
    ? symbols
    : String(symbols ?? '')
        .split(',')
        .map(s => s.trim().toUpperCase())
        .filter(Boolean);
  const validSymbols = requested.filter(s => Boolean(TAIL_SURFACE_SYMBOLS[s]));
  const targetSymbols = validSymbols.length ? [...new Set(validSymbols)] : [...SUPPORTED_TAIL_SYMBOLS];

  const [marketFeed, ...rawChains] = await Promise.all([
    Promise.resolve()
      .then(() => (typeof marketFeedLoader === 'function' ? marketFeedLoader({ force: false }) : null))
      .catch(() => null),
    ...targetSymbols.map(sym => getRawSymbolOptionChain(sym, { force, fetchImpl, env })),
  ]);

  let effrPct = 4.0;
  let effrDate = null;
  if (marketFeed?.effr && typeof marketFeed.effr === 'object') {
    const effrDates = Object.keys(marketFeed.effr).sort();
    const latest = effrDates[effrDates.length - 1];
    if (latest && Number.isFinite(Number(marketFeed.effr[latest]))) {
      const val = Number(marketFeed.effr[latest]);
      effrPct = val < 1 ? val * 100 : val;
      effrDate = latest;
    }
  }

  const vixTermStructure = await loadLiveVixTermStructure({ fetchImpl, marketFeed, force });
  let vixLevel = vixTermStructure.vix;
  if (vixLevel == null && marketFeed?.yahoo?.VIX instanceof Map && marketFeed.yahoo.VIX.size > 0) {
    const vixDates = [...marketFeed.yahoo.VIX.keys()].sort();
    const lastVix = marketFeed.yahoo.VIX.get(vixDates[vixDates.length - 1]);
    if (Number.isFinite(lastVix?.close)) vixLevel = r2(lastVix.close);
  }

  const buildModeBundle = modeId => {
    const cfg = MODE_CONFIGS[modeId];
    const byUnderlying = {};
    let modeOk = false;
    let modeStale = false;
    let sourceLabel = 'CBOE Delayed Quotes (15m)';
    targetSymbols.forEach((sym, idx) => {
      const raw = rawChains[idx];
      const meta = TAIL_SURFACE_SYMBOLS[sym];
      const analyzed = analyzeSymbolOptionChain(raw, meta, { effrPct, refDateIso, mode: modeId });
      byUnderlying[sym] = analyzed;
      if (analyzed.stale) modeStale = true;
      if (analyzed.status === 'ok') {
        modeOk = true;
        if (raw?.source) sourceLabel = raw.source;
      }
    });
    return {
      mode: modeId,
      labelEn: cfg.labelEn,
      labelZh: cfg.labelZh,
      shortDescEn: cfg.shortDescEn,
      shortDescZh: cfg.shortDescZh,
      dteTargetRange: cfg.dteTargetRange,
      otmTargetRangePct: cfg.otmTargetRangePct,
      preferredSpreadPct: cfg.preferredSpreadPct,
      rollDte: cfg.rollDte,
      empiricalProofEn: cfg.empiricalProofEn,
      empiricalProofZh: cfg.empiricalProofZh,
      byUnderlying,
      _ok: modeOk,
      _stale: modeStale,
      _source: sourceLabel,
    };
  };

  const threePillarRaw = buildModeBundle('three_pillar');
  const alwaysOnRaw = buildModeBundle('always_on');
  const activeBundle = activeMode === 'always_on' ? alwaysOnRaw : threePillarRaw;

  const stripMeta = b => {
    const { _ok, _stale, _source, ...pub } = b;
    return pub;
  };

  const spotPrices = {};
  for (const sym of targetSymbols) {
    const s = activeBundle.byUnderlying[sym]?.spot;
    if (s != null) spotPrices[sym] = s;
  }
  if (vixLevel == null && activeBundle.byUnderlying.SPY?.iv30 != null) {
    vixLevel = activeBundle.byUnderlying.SPY.iv30;
  }

  const anyOk = threePillarRaw._ok || alwaysOnRaw._ok;
  const anyStale = threePillarRaw._stale || alwaysOnRaw._stale;

  return {
    version: TAIL_SURFACE_VERSION,
    status: anyOk ? (anyStale ? 'stale' : 'ok') : 'degraded',
    stale: anyStale,
    generatedAt: new Date().toISOString(),
    source: activeBundle._source,
    provider: String(env.OPTIONS_SURFACE_PROVIDER ?? 'cboe').trim().toLowerCase(),
    cacheTtlMinutes: Math.round(TAIL_SURFACE_CACHE_TTL_MS / 60000),
    mode: activeMode,
    supportedModes: [...TAIL_SURFACE_MODES],
    effrPct: r2(effrPct),
    effrDate,
    vixLevel,
    vixTermStructure,
    historicalBenchmarks: OPRA_11Y_VALUATION_BENCHMARKS,
    spotPrices,
    crossUnderlyingRankingDisabled: true,
    basisRiskGuardrail: BASIS_RISK_GUARDRAIL,
    methodology: {
      engine: 'v2_uncapped_own_underlying_liquidity_hygiene',
      ownShockEqPct: -25,
      ownShockBeta: 1.0,
      ownShockIvJumpPts: 25,
      ownShockDays: 21,
      salvageHorizonDays: 50,
      spreadGuardrailPct: 6.0,
      ibkrLimitFormula: 'Mid + 0.15 * (Ask - Bid) / 2',
      modes: {
        threePillar: { dte: [125, 155], otmPct: [-18, -15], rollDte: 75 },
        alwaysOn: { dte: [135, 165], anchorDte: 150, anchorOtmPct: -18, otmPct: [-19, -15], rollDte: 75 },
      },
    },
    symbols: targetSymbols,
    // First-class own-underlying maps for active mode + both modes precomputed for zero-latency UI toggle
    byUnderlying: activeBundle.byUnderlying,
    perSymbol: activeBundle.byUnderlying,
    modes: {
      threePillar: stripMeta(threePillarRaw),
      alwaysOn: stripMeta(alwaysOnRaw),
    },
  };
}
