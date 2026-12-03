import { getLiveV2MarketFeed } from './crisisObservatory.js';

export const TAIL_SURFACE_VERSION = 'tail-vol-surface-v1';
export const TAIL_SURFACE_CACHE_TTL_MS = 10 * 60 * 1000;
export const TAIL_SURFACE_FORCE_COOLDOWN_MS = 30 * 1000;

export const TAIL_SURFACE_SYMBOLS = Object.freeze({
  QQQ: Object.freeze({
    symbol: 'QQQ',
    cboeSymbol: 'QQQ',
    yahooSymbol: 'QQQ',
    occRoot: 'QQQ',
    nameEn: 'Invesco QQQ Trust (Nasdaq-100)',
    nameZh: 'QQQ（纳斯达克100 ETF）',
    dividendYield: 0.006,
    qqqBeta: 1.0,
    settlementEn: 'American ETF',
    settlementZh: '美式 ETF 实物交割',
    section1256: false,
    multiplier: 100,
  }),
  SPY: Object.freeze({
    symbol: 'SPY',
    cboeSymbol: 'SPY',
    yahooSymbol: 'SPY',
    occRoot: 'SPY',
    nameEn: 'SPDR S&P 500 ETF Trust',
    nameZh: 'SPY（标普500 ETF）',
    dividendYield: 0.0125,
    qqqBeta: 0.8,
    settlementEn: 'American ETF',
    settlementZh: '美式 ETF 实物交割',
    section1256: false,
    multiplier: 100,
  }),
  XSP: Object.freeze({
    symbol: 'XSP',
    cboeSymbol: '_XSP',
    yahooSymbol: '^XSP',
    occRoot: 'XSP',
    nameEn: 'Mini-SPX Index Options (1/10 SPX)',
    nameZh: 'XSP（迷你标普指数 · 1/10 SPX）',
    dividendYield: 0.0125,
    qqqBeta: 0.8,
    settlementEn: 'European Cash (Sec. 1256)',
    settlementZh: '欧式现金交割（1256 税优）',
    section1256: true,
    multiplier: 100,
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
  const vega = (spot * eqT * pdf1 * sq) / 100; // per 1 vol pt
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

// Anonymous Gregorian algorithm for Easter Sunday -> Good Friday is Easter - 2 days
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

// US exchange holidays that can land on the 3rd Friday of a month (day 15..21):
// Good Friday (Mar/Apr) and Juneteenth (June 19 on Fri, or June 18 observed when June 19 is Sat).
function isUsExchangeHolidayThirdFriday(year, month, day) {
  const iso = `${year}-${String(month).padStart(2, '0')}-${String(day).padStart(2, '0')}`;
  if (iso === getGoodFridayIso(year)) return true;
  if (month === 6) {
    // Juneteenth observed on Friday: June 19 is Friday OR June 19 is Saturday (observed June 18)
    const june19Dow = new Date(Date.UTC(year, 5, 19)).getUTCDay();
    if (june19Dow === 5 && day === 19) return true;
    if (june19Dow === 6 && day === 18) return true;
  }
  return false;
}

export function getStandardMonthlyExpiryDay(year, month) {
  // Find 3rd Friday of (year, month): day 15..21 with getUTCDay() === 5
  const firstDow = new Date(Date.UTC(year, month - 1, 1)).getUTCDay();
  const firstFriday = 1 + ((5 - firstDow + 7) % 7);
  const thirdFriday = firstFriday + 14;
  if (isUsExchangeHolidayThirdFriday(year, month, thirdFriday)) {
    return thirdFriday - 1; // Shifts to preceding Thursday (14..20)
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
  const expectedDay = getStandardMonthlyExpiryDay(y, m);
  return d === expectedDay;
}

export function computeDteCalendarDays(expiryIso, refDateIso) {
  const expMs = Date.parse(`${expiryIso}T00:00:00Z`);
  const refMs = Date.parse(`${refDateIso}T00:00:00Z`);
  if (!Number.isFinite(expMs) || !Number.isFinite(refMs)) return 0;
  return Math.round((expMs - refMs) / 86400000);
}

// ---------------------------------------------------------------------------
// PER-CONTRACT QUANTITATIVE PHYSICS & COMPOSITE SCORING
// ---------------------------------------------------------------------------
export function scorePutContract(contract, { spot, atmIv, effrPct, dividendYield, qqqBeta }) {
  const { bid, ask, dte, strike, openInterest = 0, volume = 0 } = contract;
  if (!Number.isFinite(bid) || !Number.isFinite(ask) || bid <= 0 || ask <= bid || !Number.isFinite(spot) || spot <= 0) {
    return null;
  }
  const mid = (bid + ask) / 2;
  const spread = ask - bid;
  const spreadPct = mid > 0 ? spread / mid : 1;
  if (spreadPct > 0.3) return null;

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
  const delta = Number.isFinite(Number(contract.delta)) && Number(contract.delta) !== 0
    ? Number(contract.delta)
    : greeksCalc.delta;
  const gamma = Number.isFinite(Number(contract.gamma)) && Number(contract.gamma) !== 0
    ? Number(contract.gamma)
    : greeksCalc.gamma;
  const vega = Number.isFinite(Number(contract.vega)) && Number(contract.vega) !== 0
    ? Number(contract.vega)
    : greeksCalc.vega;
  const theta = Number.isFinite(Number(contract.theta)) && Number(contract.theta) !== 0
    ? Number(contract.theta)
    : greeksCalc.theta;

  const otmPct = strike / spot - 1; // e.g. -0.152
  const atmIvSafe = Number.isFinite(atmIv) && atmIv > 0.03 ? atmIv : iv;
  const skewPremiumPts = (iv - atmIvSafe) * 100;
  const skewRatio = atmIvSafe > 0 ? iv / atmIvSafe : 1;

  // 1) 50-calendar-day salvage recovery (125D -> 75D roll economics at flat spot & unchanged IV)
  const remDte50 = Math.max(1, dte - 50);
  const salvage50dPrice = bsmPutPrice(spot, strike, remDte50 / 365, r, q, iv);
  const expected50dSalvagePct = clamp(salvage50dPrice / Math.max(ibkrLimitPrice, 0.01), 0.05, 0.95);
  // 50-day net hold cost = time decay loss + round-trip spread drag (35% of spread)
  const expected50dNetCostPct = Math.max(0.05, 1 - expected50dSalvagePct + spreadPct * 0.35);

  // 2) Crash shock test: 15 trading days (~21 cal days), own spot -25% & IV +25 vol pts
  const shockDte = Math.max(7, dte - 21);
  const ivShock = Math.min(1.6, iv + 0.25);
  const crashOwnPrice = bsmPutPrice(spot * 0.75, strike, shockDte / 365, r, q, ivShock);
  const crashScenarioMultiple = crashOwnPrice / Math.max(ibkrLimitPrice, 0.01);

  // 3) QQQ-Beta-Adjusted Crash Multiple (during QQQ -25% crash, SPY/XSP drop -20% at beta 0.80)
  const beta = Number.isFinite(qqqBeta) && qqqBeta > 0 ? qqqBeta : 1.0;
  const betaShockDrop = 0.25 * beta;
  const crashBetaPrice =
    beta === 1.0
      ? crashOwnPrice
      : bsmPutPrice(spot * (1 - betaShockDrop), strike, shockDte / 365, r, q, ivShock);
  const betaAdjustedCrashMultiple = crashBetaPrice / Math.max(ibkrLimitPrice, 0.01);

  // 4) Liquidity tier classification
  let liquidityTier = 'wide';
  let liquidityLabelEn = 'Wide Spread';
  let liquidityLabelZh = '价差偏宽';
  if (spreadPct <= 0.04) {
    liquidityTier = 'tight';
    liquidityLabelEn = 'Tight Book';
    liquidityLabelZh = '紧盘口';
  } else if (spreadPct <= 0.08) {
    liquidityTier = 'limitable';
    liquidityLabelEn = 'Limitable';
    liquidityLabelZh = '可限价';
  }

  // 5) Composite Convexity Score (0 - 100)
  // Core efficiency: beta-adjusted crash payoff per unit of 50-day net bleed + spread drag
  const rawEfficiency = betaAdjustedCrashMultiple / Math.max(expected50dNetCostPct, 0.15);
  const efficiencyPts = 50 * clamp01((rawEfficiency - 8) / 24);
  const spreadPts = 14 * clamp01((0.10 - spreadPct) / 0.085);
  const oiPts = 8 * clamp01(Math.log10(Math.max(1, openInterest + 1)) / 3.5);
  const dtePts = 13 * Math.max(0, 1 - Math.abs(dte - 125) / 55);
  const inSweetOtm = otmPct >= -0.18 && otmPct <= -0.12;
  const otmDisciplinePts =
    (inSweetOtm ? 3.5 : 0) + 7.5 * Math.max(0, 1 - Math.abs(otmPct + 0.15) / 0.06);
  const skewReliefPts = 4 * clamp01((13 - skewPremiumPts) / 9);
  const convexityScore = clamp(
    efficiencyPts + spreadPts + oiPts + dtePts + otmDisciplinePts + skewReliefPts,
    0,
    100,
  );

  const costPer100SharesPct = (ibkrLimitPrice / spot) * 100;
  const net50dBleedPer100SharesPct = costPer100SharesPct * expected50dNetCostPct;
  const contractNotionalUsd = ibkrLimitPrice * 100;
  const inSweetSpotDte = dte >= 95 && dte <= 155;
  const inSweetSpotOtm = otmPct >= -0.18 && otmPct <= -0.12;

  return {
    optionSymbol: contract.optionSymbol,
    symbol: contract.symbol,
    expiry: contract.expiry,
    dte,
    strike: r2(strike),
    otmPct: r2(otmPct * 100), // e.g. -15.23
    inSweetSpotDte,
    inSweetSpotOtm,
    bid: r2(bid),
    ask: r2(ask),
    mid: r2(mid),
    spread: r2(spread),
    spreadPct: r2(spreadPct * 100), // percentage e.g. 1.78
    ibkrLimitPrice: r2(ibkrLimitPrice),
    contractCostUsd: r2(contractNotionalUsd),
    costPer100SharesPct: r3(costPer100SharesPct),
    net50dBleedPer100SharesPct: r3(net50dBleedPer100SharesPct),
    ivPct: r2(iv * 100),
    atmIvPct: r2(atmIvSafe * 100),
    skewPremiumPts: r2(skewPremiumPts),
    skewRatio: r3(skewRatio),
    delta: r4(delta),
    gamma: r4(gamma),
    vega: r4(vega),
    theta: r4(theta),
    openInterest: Math.round(Number(openInterest) || 0),
    volume: Math.round(Number(volume) || 0),
    expected50dSalvagePrice: r2(salvage50dPrice),
    expected50dSalvagePct: r1(expected50dSalvagePct * 100),
    expected50dNetCostPct: r1(expected50dNetCostPct * 100),
    crashScenarioPrice: r2(crashOwnPrice),
    crashScenarioMultiple: r2(crashScenarioMultiple),
    betaAdjustedSpotShockPct: r1(-betaShockDrop * 100),
    betaAdjustedCrashPrice: r2(crashBetaPrice),
    betaAdjustedCrashMultiple: r2(betaAdjustedCrashMultiple),
    payoffPerNetCost: r2(rawEfficiency),
    convexityScore: r1(convexityScore),
    scoreBreakdown: {
      efficiency: r1(efficiencyPts),
      liquidity: r1(spreadPts + oiPts),
      dteSweetSpot: r1(dtePts),
      otmAndSkew: r1(otmDisciplinePts + skewReliefPts),
    },
    liquidityTier,
    liquidityLabelEn,
    liquidityLabelZh,
    ibkrExecutionTipEn:
      liquidityTier === 'tight'
        ? `Standard monthly contract (OI ${Math.round(Number(openInterest) || 0)}). Place IBKR MidPrice / Adaptive Patient Limit at $${ibkrLimitPrice.toFixed(2)} (Mid + 15% half-spread); avoid sweeping Ask.`
        : `Standard monthly contract. Spread is ${(spreadPct * 100).toFixed(1)}% — strictly rest an IBKR Adaptive Patient Limit near $${ibkrLimitPrice.toFixed(2)} and allow 5–15 min passive fill.`,
    ibkrExecutionTipZh:
      liquidityTier === 'tight'
        ? `标准月度合约（OI ${Math.round(Number(openInterest) || 0)}）。建议使用 IBKR MidPrice / Adaptive Patient 限价单挂 $${ibkrLimitPrice.toFixed(2)}（Mid + 15% 半价差），严禁市价扫 Ask。`
        : `标准月度合约。当前买卖价差 ${(spreadPct * 100).toFixed(1)}%，务必使用 IBKR Adaptive Patient 限价单挂在 $${ibkrLimitPrice.toFixed(2)} 附近耐心成交，切忌追 Ask。`,
  };
}

// ---------------------------------------------------------------------------
// FULL CHAIN ANALYSIS FOR ONE SYMBOL
// ---------------------------------------------------------------------------
export function analyzeSymbolOptionChain(rawChain, meta, { effrPct = 4.0, refDateIso = null } = {}) {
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
      nameEn: meta.nameEn,
      nameZh: meta.nameZh,
      settlementEn: meta.settlementEn,
      settlementZh: meta.settlementZh,
      section1256: meta.section1256,
      qqqBeta: meta.qqqBeta,
      status: 'unavailable',
      stale: Boolean(rawChain?.stale),
      source: rawChain?.source ?? 'unavailable',
      spot: null,
      regularClose: null,
      iv30: null,
      quoteTimestamp,
      atmIvByExpiry: [],
      termStructureSummary: null,
      topContracts: [],
      surfaceGrid: { otmBuckets: GRID_OTM_BUCKETS.map(v => Math.round(v * 100)), rows: [] },
      crossSymbolVerdictEn: 'Live option chain temporarily unavailable.',
      crossSymbolVerdictZh: '实时期权链暂不可用，稍后自动重试。',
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
    if (dte < 30 || dte > 240) continue;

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

  // Compute ATM IV per standard monthly expiry (nearest to spot with valid IV/quote)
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

    // Find closest -15% OTM put for term-structure summary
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
        inTargetWindow: exp.dte >= 90 && exp.dte <= 165,
        inSweetSpot: exp.dte >= 95 && exp.dte <= 155,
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

  // Score candidate contracts inside primary DTE window [90, 165] & OTM [-20%, -10%]
  const scoreWindow = (minDte, maxDte) => {
    const scored = [];
    for (const exp of sortedExpiries) {
      if (exp.dte < minDte || exp.dte > maxDte) continue;
      const atmIv = atmIvMap.get(exp.expiry);
      for (const put of exp.puts) {
        const otm = put.strike / spot - 1;
        if (otm < -0.2001 || otm > -0.0999) continue;
        const item = scorePutContract(put, {
          spot,
          atmIv,
          effrPct,
          dividendYield: meta.dividendYield,
          qqqBeta: meta.qqqBeta,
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

  let dteWindowRelaxed = false;
  let candidates = scoreWindow(90, 165);
  if (candidates.length === 0) {
    dteWindowRelaxed = true;
    candidates = scoreWindow(75, 185);
  }

  // Prefer tight/limitable quotes (<= 8% spread) when available, sorted by convexityScore desc
  const liquidCandidates = candidates.filter(c => c.spreadPct <= 8.0);
  const rankingPool = liquidCandidates.length >= 3 ? liquidCandidates : candidates;

  rankingPool.sort((a, b) => {
    if (b.convexityScore !== a.convexityScore) return b.convexityScore - a.convexityScore;
    if (a.spreadPct !== b.spreadPct) return a.spreadPct - b.spreadPct;
    return b.openInterest - a.openInterest;
  });

  // Deduplicate overly close strikes within same expiry in Top-5 so user gets diverse strike/expiry options
  const topContracts = [];
  for (const c of rankingPool) {
    if (topContracts.length >= 5) break;
    const tooClose = topContracts.some(
      ex => ex.expiry === c.expiry && Math.abs(ex.otmPct - c.otmPct) < 1.1,
    );
    if (!tooClose) topContracts.push(c);
  }
  // Fill remainder if strict dedup yielded < 5
  if (topContracts.length < 5) {
    for (const c of rankingPool) {
      if (topContracts.length >= 5) break;
      if (!topContracts.some(ex => ex.optionSymbol === c.optionSymbol)) topContracts.push(c);
    }
  }

  const topOptionSet = new Set(topContracts.slice(0, 3).map(c => c.optionSymbol));

  // Build compact visual surfaceGrid: pick up to 3-4 standard monthly expiries around 95-155 DTE
  const targetExpiries = sortedExpiries.filter(e => e.dte >= 90 && e.dte <= 165);
  const gridExpiries = [...targetExpiries];
  if (gridExpiries.length < 3) {
    const adjacent = sortedExpiries
      .filter(e => e.dte >= 70 && e.dte <= 205 && !gridExpiries.some(g => g.expiry === e.expiry))
      .sort((a, b) => Math.abs(a.dte - 125) - Math.abs(b.dte - 125));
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
    // Assign center -15% first so adjacent buckets (-14%, -16%, -12%, -18%) pick distinct strikes
    const order = [2, 1, 3, 0, 4];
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
          qqqBeta: meta.qqqBeta,
        });
        if (!scored) continue;
        // Prefer liquid, tight-spread, high-score strikes within the +-1.25% OTM bucket
        const rankKey = scored.convexityScore - dist * 220;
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
      const scored = bestScored;
      cellByIndex[idx] = {
        bucketPct: Math.round(targetOtm * 100),
        available: true,
        optionSymbol: scored.optionSymbol,
        strike: scored.strike,
        otmPct: scored.otmPct,
        bid: scored.bid,
        ask: scored.ask,
        ibkrLimitPrice: scored.ibkrLimitPrice,
        spreadPct: scored.spreadPct,
        ivPct: scored.ivPct,
        skewPremiumPts: scored.skewPremiumPts,
        expected50dSalvagePct: scored.expected50dSalvagePct,
        crashScenarioMultiple: scored.crashScenarioMultiple,
        betaAdjustedCrashMultiple: scored.betaAdjustedCrashMultiple,
        convexityScore: scored.convexityScore,
        openInterest: scored.openInterest,
        liquidityTier: scored.liquidityTier,
        isTopPick: topOptionSet.has(scored.optionSymbol),
      };
    }

    return {
      expiry: exp.expiry,
      dte: exp.dte,
      inTargetWindow: exp.dte >= 90 && exp.dte <= 165,
      inSweetSpot: exp.dte >= 95 && exp.dte <= 155,
      atmIvPct: atmIv ? r2(atmIv * 100) : null,
      cells: cellByIndex,
    };
  });

  // Term Structure Summary (compare shortest vs longest expiry in atmIvByExpiry)
  const termPoints = atmIvByExpiry.filter(e => e.otm15IvPct != null && e.atmIvPct != null);
  let termStructureFlag = 'flat';
  let termNoteEn = 'Flat standard-monthly term structure across 95–155 DTE; no event hump distortion.';
  let termNoteZh = '95–155 DTE 标准月度期限结构平缓，无明显事件波动率鼓包。';
  let frontBackDiffPts = 0;

  if (termPoints.length >= 2) {
    const front = termPoints[0];
    const back = termPoints[termPoints.length - 1];
    frontBackDiffPts = r2(front.otm15IvPct - back.otm15IvPct);
    if (frontBackDiffPts >= 1.5) {
      termStructureFlag = 'near_hump';
      termNoteEn = `Near-term wing steepness: ${front.expiry} (${front.dte}D) -15% IV is ${front.otm15IvPct}% vs ${back.expiry} (${back.dte}D) ${back.otm15IvPct}% (+${frontBackDiffPts} vol pts) — longer monthly offers cheaper vol per day.`;
      termNoteZh = `近月左翼偏陡：${front.expiry}（${front.dte}D）-15% IV 为 ${front.otm15IvPct}%，较 ${back.expiry}（${back.dte}D）${back.otm15IvPct}% 高 +${frontBackDiffPts} vol pts —— 略远标准月度单位时间波动率更划算。`;
    } else if (frontBackDiffPts <= -1.5) {
      termStructureFlag = 'contango_steep';
      termNoteEn = `Steep contango: ${front.expiry} (${front.dte}D) -15% IV is ${front.otm15IvPct}% vs ${back.expiry} (${back.dte}D) ${back.otm15IvPct}% (${frontBackDiffPts} vol pts) — shorter target monthly avoids paying back-month carry.`;
      termNoteZh = `远月升水偏陡：${front.expiry}（${front.dte}D）-15% IV 为 ${front.otm15IvPct}%，低于 ${back.expiry}（${back.dte}D）${back.otm15IvPct}%（${frontBackDiffPts} vol pts）—— 近端目标月度更具性价比。`;
    } else {
      termStructureFlag = 'smooth';
      termNoteEn = `Balanced wing slope: ${front.expiry} (${front.dte}D) ${front.otm15IvPct}% vs ${back.expiry} (${back.dte}D) ${back.otm15IvPct}% (${frontBackDiffPts >= 0 ? '+' : ''}${frontBackDiffPts} vol pts). Favor tighter bid/ask and higher OI.`;
      termNoteZh = `期限结构均衡：${front.expiry}（${front.dte}D）${front.otm15IvPct}% 对 ${back.expiry}（${back.dte}D）${back.otm15IvPct}%（${frontBackDiffPts >= 0 ? '+' : ''}${frontBackDiffPts} vol pts），优先选择紧盘口高 OI 合约。`;
    }
  }

  const best = topContracts[0] ?? null;
  const crossSymbolVerdictEn = best
    ? `${meta.symbol} #1: ${best.expiry} $${best.strike}P (${best.dte}D, ${best.otmPct}% OTM) · IV ${best.ivPct}% (Skew +${best.skewPremiumPts} pts) · Spread ${best.spreadPct}% · Score ${best.convexityScore}.`
    : `No liquid standard-monthly puts found in target window for ${meta.symbol}.`;
  const crossSymbolVerdictZh = best
    ? `${meta.symbol} 首选：${best.expiry} $${best.strike}P（${best.dte}D，${best.otmPct}% OTM）· IV ${best.ivPct}%（Skew +${best.skewPremiumPts} pts）· 价差 ${best.spreadPct}% · 评分 ${best.convexityScore}。`
    : `${meta.symbol} 目标窗口暂无合格标准月度 Put。`;

  return {
    symbol: meta.symbol,
    nameEn: meta.nameEn,
    nameZh: meta.nameZh,
    settlementEn: meta.settlementEn,
    settlementZh: meta.settlementZh,
    section1256: meta.section1256,
    qqqBeta: meta.qqqBeta,
    status: best ? 'ok' : 'empty',
    stale: Boolean(rawChain?.stale),
    source: rawChain?.source ?? 'cboe_delayed',
    spot: r2(spot),
    regularClose: r2(regularClose),
    iv30: iv30 != null ? r2(iv30) : null,
    quoteTimestamp,
    refDate: effectiveRefDate,
    dteWindowRelaxed,
    stats: {
      totalParsedOptions,
      rejectedNonMonthly,
      rejectedNonStandardRoot,
      eligibleCandidates: candidates.length,
    },
    atmIvByExpiry,
    termStructureSummary: {
      flag: termStructureFlag,
      frontBackDiffPts,
      noteEn: termNoteEn,
      noteZh: termNoteZh,
      expiries: termPoints,
    },
    topContracts,
    surfaceGrid: {
      otmBuckets: GRID_OTM_BUCKETS.map(v => Math.round(v * 100)),
      rows: gridRows,
    },
    crossSymbolVerdictEn,
    crossSymbolVerdictZh,
  };
}

// ---------------------------------------------------------------------------
// CROSS-SYMBOL OVERALL TOP-3 BUILDER
// ---------------------------------------------------------------------------
export function buildOverallTop3(perSymbol) {
  const allTop = [];
  for (const sym of SUPPORTED_TAIL_SYMBOLS) {
    const block = perSymbol[sym];
    if (!block || !Array.isArray(block.topContracts)) continue;
    for (const c of block.topContracts) {
      allTop.push(c);
    }
  }
  if (!allTop.length) return [];

  const chosen = [];
  const usedOptionSymbols = new Set();

  const pickWithBadge = (candidate, badgeId, badgeEn, badgeZh, accent) => {
    if (!candidate || usedOptionSymbols.has(candidate.optionSymbol)) return false;
    usedOptionSymbols.add(candidate.optionSymbol);
    chosen.push({
      ...candidate,
      rank: chosen.length + 1,
      badgeId,
      badgeEn,
      badgeZh,
      badgeAccent: accent,
    });
    return true;
  };

  // Slot 1: Global #1 Highest Convexity Score (Convexity Sweet Spot)
  const byScore = [...allTop].sort((a, b) => {
    if (b.convexityScore !== a.convexityScore) return b.convexityScore - a.convexityScore;
    return a.spreadPct - b.spreadPct;
  });
  pickWithBadge(
    byScore[0],
    'best_convexity',
    'Top Convexity Valley',
    '今日最优凸性洼地',
    'mint',
  );

  // Slot 2: Best Distinct Non-XSP Underlying (gives QQQ vs SPY direct comparison)
  const otherPrimary = byScore.find(
    c =>
      !usedOptionSymbols.has(c.optionSymbol) &&
      c.symbol !== chosen[0]?.symbol &&
      c.symbol !== 'XSP',
  );
  const slot2 =
    otherPrimary ??
    byScore.find(c => !usedOptionSymbols.has(c.optionSymbol) && c.symbol !== 'XSP') ??
    byScore.find(c => !usedOptionSymbols.has(c.optionSymbol));
  if (slot2) {
    const isTightestBook = slot2.spreadPct <= (chosen[0]?.spreadPct ?? 99);
    const badgeId = isTightestBook
      ? 'tightest_book'
      : slot2.symbol === 'QQQ'
        ? 'direct_qqq'
        : 'tight_spy';
    const badgeEn = isTightestBook
      ? 'Tightest Liquidity'
      : slot2.symbol === 'QQQ'
        ? 'Direct QQQ Hedge'
        : 'Tight SPY Liquidity';
    const badgeZh = isTightestBook
      ? '最紧盘口首选'
      : slot2.symbol === 'QQQ'
        ? 'QQQ 直配优选'
        : 'SPY 紧盘口优选';
    pickWithBadge(slot2, badgeId, badgeEn, badgeZh, 'sky');
  }

  // Slot 3: Best Section 1256 European Cash-Settled XSP (if not already in Top-2 and viable), else next highest score
  const hasXsp = chosen.some(c => c.symbol === 'XSP');
  const bestXsp = !hasXsp ? perSymbol.XSP?.topContracts?.[0] ?? null : null;
  if (bestXsp && bestXsp.convexityScore >= 35 && !usedOptionSymbols.has(bestXsp.optionSymbol)) {
    pickWithBadge(
      bestXsp,
      'tax_1256_xsp',
      'Sec. 1256 Cash XSP',
      '1256 欧式税优 XSP',
      'lilac',
    );
  } else {
    const nextBest = byScore.find(c => !usedOptionSymbols.has(c.optionSymbol));
    pickWithBadge(
      nextBest,
      'runner_up',
      'High-Convexity Alt',
      '高凸性备选',
      'amber',
    );
  }

  // Re-order display ranks cleanly so #1 is always highest convexityScore, while retaining distinct action badges
  chosen.sort((a, b) => b.convexityScore - a.convexityScore);
  return chosen.slice(0, 3).map((item, idx) => ({ ...item, rank: idx + 1 }));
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
    return isStandardMonthlyExpiry(iso) && dte >= 75 && dte <= 200;
  });

  const allOptions = [];
  for (const sec of targetSecs.slice(0, 4)) {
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

// Future commercial provider hook (Polygon.io / Tradier) controlled by env vars
async function fetchChainFromConfiguredProvider(meta, { fetchImpl = fetch, env = process.env } = {}) {
  const provider = String(env.OPTIONS_SURFACE_PROVIDER ?? 'cboe').trim().toLowerCase();
  if (provider === 'polygon' && env.POLYGON_API_KEY) {
    // Stub hook ready for Polygon v3 /v3/snapshot/options/{underlyingAsset}:
    // Falls back cleanly to CBOE until commercial key adapter is switched on.
    return fetchCboeOptionChain(meta, { fetchImpl });
  }
  if (provider === 'tradier' && env.TRADIER_API_TOKEN) {
    // Stub hook ready for Tradier /v1/markets/options/chains:
    // Falls back cleanly to CBOE until commercial token adapter is switched on.
    return fetchCboeOptionChain(meta, { fetchImpl });
  }
  return fetchCboeOptionChain(meta, { fetchImpl });
}

// ---------------------------------------------------------------------------
// PER-SYMBOL 10-MIN TTL CACHE + IN-FLIGHT DEDUP + STALE FALLBACK
// ---------------------------------------------------------------------------
const chainCacheBySymbol = new Map(); // sym -> { fetchedAt, chain }
const lastGoodBySymbol = new Map(); // sym -> chain
const inFlightBySymbol = new Map(); // sym -> Promise<chain>
const lastForceRefreshBySymbol = new Map(); // sym -> timestamp

export function clearTailVolSurfaceCache() {
  chainCacheBySymbol.clear();
  lastGoodBySymbol.clear();
  inFlightBySymbol.clear();
  lastForceRefreshBySymbol.clear();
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
      // 1) Serve last-good CBOE full-greeks cache marked stale: true
      const lastGood = lastGoodBySymbol.get(sym);
      if (lastGood) {
        return {
          ...lastGood,
          stale: true,
          cacheHit: true,
          fallbackReason: primaryErr?.message ?? 'primary_fetch_failed',
        };
      }
      // 2) Cold-start fallback: try Yahoo Finance v7 options chain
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
        // 3) Graceful degraded object — NEVER throw HTTP 500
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
// TOP-LEVEL ORCHESTRATOR FOR /api/investment/tail-surface
// ---------------------------------------------------------------------------
export async function loadTailVolSurfaceLive({
  symbols = SUPPORTED_TAIL_SYMBOLS,
  force = false,
  fetchImpl = fetch,
  marketFeedLoader = getLiveV2MarketFeed,
  env = process.env,
  refDateIso = null,
} = {}) {
  const requested = Array.isArray(symbols)
    ? symbols
    : String(symbols ?? '')
        .split(',')
        .map(s => s.trim().toUpperCase())
        .filter(Boolean);
  const validSymbols = requested.filter(s => Boolean(TAIL_SURFACE_SYMBOLS[s]));
  const targetSymbols = validSymbols.length ? [...new Set(validSymbols)] : [...SUPPORTED_TAIL_SYMBOLS];

  // Fetch live EFFR & VIX in parallel with CBOE chains (reusing cached 15-min feed)
  const [marketFeed, ...rawChains] = await Promise.all([
    Promise.resolve()
      .then(() => (typeof marketFeedLoader === 'function' ? marketFeedLoader({ force: false }) : null))
      .catch(() => null),
    ...targetSymbols.map(sym => getRawSymbolOptionChain(sym, { force, fetchImpl, env })),
  ]);

  // Resolve live EFFR (fallback 4.0%) and VIX level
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

  let vixLevel = null;
  if (marketFeed?.yahoo?.VIX instanceof Map && marketFeed.yahoo.VIX.size > 0) {
    const vixDates = [...marketFeed.yahoo.VIX.keys()].sort();
    const lastVix = marketFeed.yahoo.VIX.get(vixDates[vixDates.length - 1]);
    if (Number.isFinite(lastVix?.close)) vixLevel = r2(lastVix.close);
  }

  const perSymbol = {};
  const spotPrices = {};
  let anyStale = false;
  let anyOk = false;
  let primarySource = 'CBOE Delayed Quotes (15m)';

  targetSymbols.forEach((sym, idx) => {
    const raw = rawChains[idx];
    const meta = TAIL_SURFACE_SYMBOLS[sym];
    const analyzed = analyzeSymbolOptionChain(raw, meta, { effrPct, refDateIso });
    perSymbol[sym] = analyzed;
    if (analyzed.spot != null) spotPrices[sym] = analyzed.spot;
    if (analyzed.stale) anyStale = true;
    if (analyzed.status === 'ok') {
      anyOk = true;
      if (raw?.source) primarySource = raw.source;
    }
  });

  if (vixLevel == null && perSymbol.SPY?.iv30 != null) {
    vixLevel = perSymbol.SPY.iv30;
  }

  const overallTop3 = buildOverallTop3(perSymbol);

  return {
    version: TAIL_SURFACE_VERSION,
    status: anyOk ? (anyStale ? 'stale' : 'ok') : 'degraded',
    stale: anyStale,
    generatedAt: new Date().toISOString(),
    source: primarySource,
    provider: String(env.OPTIONS_SURFACE_PROVIDER ?? 'cboe').trim().toLowerCase(),
    cacheTtlMinutes: Math.round(TAIL_SURFACE_CACHE_TTL_MS / 60000),
    effrPct: r2(effrPct),
    effrDate,
    vixLevel,
    spotPrices,
    methodology: {
      dteWindow: [90, 165],
      dteSweetSpot: [95, 155],
      otmWindowPct: [-20, -10],
      otmSweetSpotPct: [-18, -12],
      salvageHorizonDays: 50,
      crashShockEqPct: -25,
      crashShockBetaSpyXsp: 0.8,
      crashShockIvJumpPts: 25,
      crashShockDays: 21,
      ibkrLimitFormula: 'Mid + 0.15 * (Ask - Bid) / 2',
    },
    symbols: targetSymbols,
    perSymbol,
    overallTop3,
  };
}
