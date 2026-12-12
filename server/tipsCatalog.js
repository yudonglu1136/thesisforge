import fs from 'node:fs';

const SUMMARY_URL =
  'https://api.fiscaldata.treasury.gov/services/api/fiscal_service/v1/accounting/od/tips_cpi_data_summary?page%5Bsize%5D=200';
const DETAIL_URL =
  'https://api.fiscaldata.treasury.gov/services/api/fiscal_service/v1/accounting/od/tips_cpi_data_detail?sort=-index_date&page%5Bsize%5D=120';
const CATALOG_TTL_MS = 6 * 60 * 60 * 1000;

const BOND_ASSET_CATEGORIES = new Set([
  'BOND',
  'BONDS',
  'BILL',
  'BILLS',
  'FIXED INCOME',
  'FIXED_INCOME',
  'FIXEDINCOME',
  'GOVT',
  'TREASURY',
]);

const TIPS_ETF_TICKERS = new Set([
  'TIP',
  'SCHP',
  'VTIP',
  'STIP',
  'LTPZ',
  'SPIP',
  'TDTT',
  'GTIP',
  'PBTP',
  'TIPX',
  'IVOL',
  'IBTA',
]);

const MONTH_ABBR = {
  JAN: 1, FEB: 2, MAR: 3, APR: 4, MAY: 5, JUN: 6,
  JUL: 7, AUG: 8, SEP: 9, OCT: 10, NOV: 11, DEC: 12,
};

function finiteNum(value) {
  if (value === null || value === undefined || value === '' || typeof value === 'boolean') return null;
  const n = Number(value);
  return Number.isFinite(n) ? n : null;
}

function isoDateOrNull(value) {
  const raw = String(value ?? '').trim().split(';')[0];
  if (!raw) return null;
  const compact = raw.replace(/^(\d{4})(\d{2})(\d{2})$/, '$1-$2-$3');
  if (/^\d{4}-\d{2}-\d{2}$/.test(compact)) {
    const ms = Date.parse(`${compact}T00:00:00Z`);
    if (Number.isFinite(ms) && new Date(ms).toISOString().slice(0, 10) === compact) return compact;
  }
  return null;
}

export function cusipToUsIsin(cusip) {
  const clean = String(cusip ?? '').trim().toUpperCase();
  if (!/^[A-Z0-9]{9}$/.test(clean)) return null;
  const base = `US${clean}`;
  let digits = '';
  for (const ch of base) {
    digits += /[0-9]/.test(ch) ? ch : String(ch.charCodeAt(0) - 55);
  }
  let total = 0;
  for (let i = 0; i < digits.length; i += 1) {
    let n = Number(digits[digits.length - 1 - i]);
    if (i % 2 === 0) {
      n *= 2;
      if (n > 9) n = Math.floor(n / 10) + (n % 10);
    }
    total += n;
  }
  const check = (10 - (total % 10)) % 10;
  return `${base}${check}`;
}

export function extractCusipFromIdentifiers({ cusip, isin, securityID, securityIDType, ticker, name } = {}) {
  const direct = String(cusip ?? '').trim().toUpperCase();
  if (/^[A-Z0-9]{9}$/.test(direct)) return direct;

  const secId = String(securityID ?? '').trim().toUpperCase();
  const secType = String(securityIDType ?? '').trim().toUpperCase();
  if (secType === 'CUSIP' && /^[A-Z0-9]{9}$/.test(secId)) return secId;

  const isinClean = String(isin || (secType === 'ISIN' ? secId : '') || '').trim().toUpperCase();
  const isinMatch = isinClean.match(/^US([A-Z0-9]{9})[0-9]$/);
  if (isinMatch) return isinMatch[1];

  const treasuryDirect = [secId, String(ticker ?? '').trim().toUpperCase(), String(name ?? '').trim().toUpperCase()];
  for (const candidate of treasuryDirect) {
    const m = candidate.match(/\b(9128[0-9A-Z]{5})\b/);
    if (m) return m[1];
  }
  return null;
}

export function isBondAssetCategory(assetCategory) {
  return BOND_ASSET_CATEGORIES.has(String(assetCategory ?? '').trim().toUpperCase());
}

export function isTipsEtfTicker(ticker) {
  return TIPS_ETF_TICKERS.has(String(ticker ?? '').trim().toUpperCase());
}

export function parseBondTextMetadata(text = '') {
  const raw = String(text ?? '').trim();
  if (!raw) return { couponRate: null, maturityDate: null, looksLikeTips: false, looksLikeTreasury: false, looksLikeBill: false };
  const upper = raw.toUpperCase();

  const looksLikeTips =
    /\bTII\b/.test(upper) ||
    /\bTIPS\b/.test(upper) ||
    /INFL(?:ATION)?[\s-]*(?:INDEX|IDX|PROT|LINK)/.test(upper) ||
    /US[\s-]*TREAS(?:URY)?[\s-]*INFL/.test(upper);
  const looksLikeBill =
    /\bT-?BILL\b|\bUS-?T\s+BILL\b|\bTREAS(?:URY)?\s+BILL\b|\bCMB\b/.test(upper);
  const looksLikeTreasury =
    looksLikeTips ||
    looksLikeBill ||
    /^T\s+\d/.test(upper) ||
    /\bUS-?T\b|\bUST\b|\bUS\s+TREAS(?:URY)?\b|\bTREASURY\s+(?:NOTE|BOND)\b|\b9128[0-9A-Z]{5}\b/.test(upper);

  // Parse maturity date: YYYY-MM-DD, MM/DD/YYYY, MM/DD/YY, DD-MON-YYYY, DDMONYY
  let maturityDate = null;
  let m = upper.match(/\b(20\d{2})-(0[1-9]|1[0-2])-(0[1-9]|[12]\d|3[01])\b/);
  if (m) {
    maturityDate = `${m[1]}-${m[2]}-${m[3]}`;
  }
  if (!maturityDate) {
    m = upper.match(/\b(0?[1-9]|1[0-2])\/(0?[1-9]|[12]\d|3[01])\/(\d{2}|\d{4})\b/);
    if (m) {
      const yr = m[3].length === 2 ? `20${m[3]}` : m[3];
      maturityDate = `${yr}-${m[1].padStart(2, '0')}-${m[2].padStart(2, '0')}`;
    }
  }
  if (!maturityDate) {
    m = upper.match(/\b(0?[1-9]|[12]\d|3[01])[\s-]?(JAN|FEB|MAR|APR|MAY|JUN|JUL|AUG|SEP|OCT|NOV|DEC)[\s-]?(\d{2}|\d{4})\b/);
    if (m) {
      const yr = m[3].length === 2 ? `20${m[3]}` : m[3];
      const mm = String(MONTH_ABBR[m[2]]).padStart(2, '0');
      maturityDate = `${yr}-${mm}-${m[1].padStart(2, '0')}`;
    }
  }
  if (maturityDate && !isoDateOrNull(maturityDate)) maturityDate = null;

  // Remove dates before scanning for coupon rates so MM/DD isn't mistaken for fraction
  const withoutDates = upper
    .replace(/\b20\d{2}-(?:0[1-9]|1[0-2])-(?:0[1-9]|[12]\d|3[01])\b/g, ' ')
    .replace(/\b(?:0?[1-9]|1[0-2])\/(?:0?[1-9]|[12]\d|3[01])\/(?:\d{2}|\d{4})\b/g, ' ')
    .replace(/\b(?:0?[1-9]|[12]\d|3[01])[\s-]?(?:JAN|FEB|MAR|APR|MAY|JUN|JUL|AUG|SEP|OCT|NOV|DEC)[\s-]?(?:\d{2}|\d{4})\b/g, ' ')
    .replace(/\b9128[0-9A-Z]{5}\b/g, ' ')
    .replace(/\bUS9128[0-9A-Z]{6}\b/g, ' ');

  let couponPct = null;
  // Mixed fraction e.g. "1 3/4", "0 1/8", "2 3/8"
  const mixed = withoutDates.match(/(?:^|\s)(\d{1,2})\s+([1-7])\/([248])(?=\s|%|$)/);
  if (mixed) {
    couponPct = Number(mixed[1]) + Number(mixed[2]) / Number(mixed[3]);
  }
  // Pure fraction e.g. "1/8", "5/8"
  if (couponPct === null) {
    const frac = withoutDates.match(/(?:^|\s)([1-7])\/([248])(?=\s|%|$)/);
    if (frac) couponPct = Number(frac[1]) / Number(frac[2]);
  }
  // Decimal with explicit % e.g. "1.875%", "0.125%"
  if (couponPct === null) {
    const pct = withoutDates.match(/\b(\d{1,2}(?:\.\d{1,4})?)%/);
    if (pct) couponPct = Number(pct[1]);
  }
  // Standalone decimal after TII/TIPS/US-T/GOVT e.g. "US-T GOVT 0.125" or "TII 2.375"
  if (couponPct === null) {
    const dec = withoutDates.match(/(?:TII|TIPS|GOVT|US-?T|INFL(?:\s+INDEX)?)\s+(\d{1,2}\.\d{1,4})\b/);
    if (dec) couponPct = Number(dec[1]);
  }

  const couponRate =
    couponPct !== null && Number.isFinite(couponPct) && couponPct >= 0 && couponPct <= 25
      ? Number((couponPct / 100).toFixed(8))
      : looksLikeBill
        ? 0
        : null;

  return { couponRate, maturityDate, looksLikeTips, looksLikeTreasury, looksLikeBill };
}

function loadBundledCatalog() {
  try {
    const raw = JSON.parse(
      fs.readFileSync(new URL('./config/us-tips-catalog.json', import.meta.url), 'utf8')
    );
    return normalizeCatalogPayload(raw);
  } catch {
    return {
      version: 'us-tips-catalog-v1',
      source: 'empty_fallback',
      generatedAt: null,
      indexDate: null,
      latestRefCpi: null,
      count: 0,
      securities: [],
      byCusip: new Map(),
      byIsin: new Map(),
    };
  }
}

function normalizeCatalogPayload(raw) {
  const securities = Array.isArray(raw?.securities) ? raw.securities : [];
  const byCusip = new Map();
  const byIsin = new Map();
  for (const s of securities) {
    const cusip = String(s?.cusip ?? '').trim().toUpperCase();
    if (!/^[A-Z0-9]{9}$/.test(cusip)) continue;
    const isin = String(s?.isin ?? '').trim().toUpperCase() || cusipToUsIsin(cusip);
    const interestRate = finiteNum(s.interestRate) ?? (finiteNum(s.interestRatePct) !== null ? finiteNum(s.interestRatePct) / 100 : null);
    const entry = {
      cusip,
      isin,
      interestRate,
      interestRatePct: interestRate !== null ? Number((interestRate * 100).toFixed(6)) : null,
      securityTerm: s.securityTerm ? String(s.securityTerm) : null,
      series: s.series ? String(s.series) : null,
      maturityDate: isoDateOrNull(s.maturityDate),
      datedDate: isoDateOrNull(s.datedDate),
      originalIssueDate: isoDateOrNull(s.originalIssueDate),
      refCpiOnDatedDate: finiteNum(s.refCpiOnDatedDate),
      indexDate: isoDateOrNull(s.indexDate) || isoDateOrNull(raw?.indexDate),
      refCpi: finiteNum(s.refCpi) ?? finiteNum(raw?.latestRefCpi),
      indexRatio: finiteNum(s.indexRatio),
    };
    byCusip.set(cusip, entry);
    if (isin) byIsin.set(isin, entry);
  }
  return {
    version: raw?.version || 'us-tips-catalog-v1',
    source: raw?.source || 'us_treasury_fiscal_data',
    generatedAt: raw?.generatedAt || null,
    indexDate: isoDateOrNull(raw?.indexDate),
    latestRefCpi: finiteNum(raw?.latestRefCpi),
    count: byCusip.size,
    securities: [...byCusip.values()].sort((a, b) =>
      String(a.maturityDate ?? '9999-99-99').localeCompare(String(b.maturityDate ?? '9999-99-99')) ||
      a.cusip.localeCompare(b.cusip)
    ),
    byCusip,
    byIsin,
  };
}

let activeCatalog = loadBundledCatalog();
let lastRefreshAt = 0;
let inflightRefresh = null;

export function setTipsCatalogForTests(rawCatalog) {
  activeCatalog = rawCatalog ? normalizeCatalogPayload(rawCatalog) : loadBundledCatalog();
  lastRefreshAt = rawCatalog ? Date.now() : 0;
}

export function getTipsCatalogSnapshot() {
  return {
    version: activeCatalog.version,
    source: activeCatalog.source,
    generatedAt: activeCatalog.generatedAt,
    indexDate: activeCatalog.indexDate,
    latestRefCpi: activeCatalog.latestRefCpi,
    count: activeCatalog.count,
    securities: activeCatalog.securities,
  };
}

export async function refreshTipsCatalog({ force = false, timeoutMs = 6000 } = {}) {
  const now = Date.now();
  if (!force && lastRefreshAt > 0 && now - lastRefreshAt < CATALOG_TTL_MS) {
    return getTipsCatalogSnapshot();
  }
  if (inflightRefresh) return inflightRefresh;

  inflightRefresh = (async () => {
    const controller = new AbortController();
    const timer = setTimeout(() => controller.abort(), timeoutMs);
    try {
      const headers = { 'User-Agent': 'ThesisForge-TIPS/1.0', Accept: 'application/json' };
      const [sumRes, detRes] = await Promise.all([
        fetch(SUMMARY_URL, { headers, signal: controller.signal }),
        fetch(DETAIL_URL, { headers, signal: controller.signal }),
      ]);
      if (!sumRes.ok || !detRes.ok) {
        throw new Error(`treasury_fiscal_data_http_${sumRes.status}_${detRes.status}`);
      }
      const [sumJson, detJson] = await Promise.all([sumRes.json(), detRes.json()]);
      const latestByCusip = new Map();
      let latestDate = null;
      let latestRefCpi = null;
      for (const row of detJson?.data ?? []) {
        const c = String(row?.cusip ?? '').trim().toUpperCase();
        const d = isoDateOrNull(row?.index_date);
        if (!c || !d) continue;
        if (!latestDate || d > latestDate) latestDate = d;
        const prev = latestByCusip.get(c);
        if (!prev || d > prev.indexDate) {
          const refCpi = finiteNum(row?.ref_cpi);
          const indexRatio = finiteNum(row?.index_ratio);
          latestByCusip.set(c, { indexDate: d, refCpi, indexRatio });
          if (d === latestDate && refCpi !== null) latestRefCpi = refCpi;
        }
      }
      const securities = [];
      for (const row of sumJson?.data ?? []) {
        const cusip = String(row?.cusip ?? '').trim().toUpperCase();
        if (!/^[A-Z0-9]{9}$/.test(cusip)) continue;
        const ratePct = finiteNum(row?.interest_rate);
        const baseCpi = finiteNum(row?.ref_cpi_on_dated_date);
        const det = latestByCusip.get(cusip);
        const indexRatio = det?.indexRatio ?? (latestRefCpi && baseCpi > 0 ? Number((latestRefCpi / baseCpi).toFixed(5)) : null);
        securities.push({
          cusip,
          isin: cusipToUsIsin(cusip),
          interestRatePct: ratePct !== null ? Number(ratePct.toFixed(6)) : null,
          interestRate: ratePct !== null ? Number((ratePct / 100).toFixed(8)) : null,
          securityTerm: row?.security_term ? String(row.security_term).trim() : null,
          series: row?.series ? String(row.series).trim() : null,
          maturityDate: isoDateOrNull(row?.maturity_date),
          datedDate: isoDateOrNull(row?.dated_date),
          originalIssueDate: isoDateOrNull(row?.original_issue_date),
          refCpiOnDatedDate: baseCpi,
          indexDate: det?.indexDate ?? latestDate,
          refCpi: det?.refCpi ?? latestRefCpi,
          indexRatio,
        });
      }
      if (securities.length >= 20) {
        activeCatalog = normalizeCatalogPayload({
          version: 'us-tips-catalog-v1',
          source: 'us_treasury_fiscal_data_live',
          generatedAt: new Date().toISOString(),
          indexDate: latestDate,
          latestRefCpi,
          securities,
        });
        lastRefreshAt = Date.now();
      }
    } catch {
      // Keep bundled or previously refreshed official catalog on network error
    } finally {
      clearTimeout(timer);
      inflightRefresh = null;
    }
    return getTipsCatalogSnapshot();
  })();

  return inflightRefresh;
}

export function lookupTipsCatalogEntry({
  cusip = null,
  isin = null,
  securityID = null,
  securityIDType = null,
  ticker = null,
  name = null,
  maturityDate = null,
  couponRate = null,
  allowFuzzy = false,
} = {}, catalog = activeCatalog) {
  const cat = catalog?.byCusip ? catalog : activeCatalog;
  const resolvedCusip = extractCusipFromIdentifiers({ cusip, isin, securityID, securityIDType, ticker, name });
  if (resolvedCusip && cat.byCusip.has(resolvedCusip)) {
    return cat.byCusip.get(resolvedCusip);
  }
  const cleanIsin = String(isin ?? '').trim().toUpperCase();
  if (cleanIsin && cat.byIsin.has(cleanIsin)) {
    return cat.byIsin.get(cleanIsin);
  }
  if (!allowFuzzy) return null;

  const textMeta = parseBondTextMetadata(`${ticker ?? ''} ${name ?? ''}`);
  const mat = isoDateOrNull(maturityDate) || textMeta.maturityDate;
  const cpn = finiteNum(couponRate) ?? textMeta.couponRate;
  if (!mat) return null;

  const sameMat = cat.securities.filter(s => s.maturityDate === mat);
  if (sameMat.length === 1 && (textMeta.looksLikeTips || cpn === null || (sRateNear(sameMat[0].interestRate, cpn)))) {
    if (textMeta.looksLikeTips || (cpn !== null && sRateNear(sameMat[0].interestRate, cpn))) {
      return sameMat[0];
    }
  }
  if (cpn !== null) {
    const exact = sameMat.find(s => sRateNear(s.interestRate, cpn));
    if (exact && textMeta.looksLikeTips) return exact;
  }
  return null;
}

function sRateNear(a, b) {
  return finiteNum(a) !== null && finiteNum(b) !== null && Math.abs(a - b) <= 0.00025;
}

export function inferBondParValue({ quantity, multiplier, price, localValue, indexRatio = 1 }) {
  const qty = finiteNum(quantity);
  const val = finiteNum(localValue);
  const px = finiteNum(price);
  const mult = finiteNum(multiplier);
  const idx = finiteNum(indexRatio) > 0 ? finiteNum(indexRatio) : 1;

  if (qty === null || qty === 0) {
    if (val !== null && px !== null && px > 10 && px < 300) {
      return val / ((px / 100) * idx);
    }
    return null;
  }

  const sign = qty < 0 ? -1 : 1;
  const absQty = Math.abs(qty);
  const candidates = [absQty];
  if (mult !== null && mult > 1 && Math.abs(mult - 1) > 1e-6) {
    candidates.push(absQty * mult);
  }

  if (val !== null && val !== 0 && px !== null && px > 10 && px < 300) {
    const absVal = Math.abs(val);
    let bestPar = null;
    let bestErr = Infinity;
    for (const par of candidates) {
      const estAdj = par * (px / 100) * idx;
      const estPlain = par * (px / 100);
      const err = Math.min(
        Math.abs(estAdj - absVal) / Math.max(1, absVal),
        Math.abs(estPlain - absVal) / Math.max(1, absVal)
      );
      if (err < bestErr) {
        bestErr = err;
        bestPar = par;
      }
    }
    if (bestPar !== null && bestErr <= 0.25) {
      return sign * bestPar;
    }
  }

  // Fallback when markPrice or localValue is unavailable: small integer qty with 1000 multiplier -> bonds count
  if (mult !== null && mult >= 100 && absQty < 1000 && val !== null && Math.abs(val) > absQty * 50) {
    return sign * absQty * mult;
  }
  return qty;
}

export function solveSemiannualYtm({ cleanPrice, couponRate, yearsToMaturity }) {
  const px = finiteNum(cleanPrice);
  const c = finiteNum(couponRate);
  const t = finiteNum(yearsToMaturity);
  if (px === null || !(px > 10 && px < 300) || c === null || c < 0 || t === null || !(t > 0.02)) {
    return null;
  }
  const periods = Math.max(1, Math.ceil(t * 2 - 1e-9));
  const halfCoupon = (c * 100) / 2;
  const priceAtYield = y => {
    const base = 1 + y / 2;
    if (base <= 0.01) return Infinity;
    let pv = 0;
    for (let k = 1; k <= periods; k += 1) {
      const timeYears = t - (periods - k) * 0.5;
      const halfYears = Math.max(0.001, timeYears * 2);
      const cf = k === periods ? halfCoupon + 100 : halfCoupon;
      pv += cf / Math.pow(base, halfYears);
    }
    return pv;
  };

  let lo = -0.15;
  let hi = 0.30;
  const pLo = priceAtYield(lo);
  const pHi = priceAtYield(hi);
  if (!(pLo >= px && px >= pHi)) return null;

  for (let iter = 0; iter < 60; iter += 1) {
    const mid = (lo + hi) / 2;
    const pMid = priceAtYield(mid);
    if (Math.abs(pMid - px) < 1e-6) return Number(mid.toFixed(6));
    if (pMid > px) lo = mid;
    else hi = mid;
  }
  return Number(((lo + hi) / 2).toFixed(6));
}

function pad2(n) {
  return String(n).padStart(2, '0');
}

function clampDayOfMonth(year, month, day) {
  const lastDay = new Date(Date.UTC(year, month, 0)).getUTCDate();
  return Math.min(day, lastDay);
}

export function computeBondCouponSchedule({
  maturityDate,
  asOf,
  couponRate,
  adjustedPrincipalBase,
  frequency = 2,
}) {
  const mat = isoDateOrNull(maturityDate);
  const ref = isoDateOrNull(asOf) || new Date().toISOString().slice(0, 10);
  const cpn = finiteNum(couponRate);
  const adjBase = finiteNum(adjustedPrincipalBase);

  if (!mat) {
    return {
      couponMonths: [],
      nextCouponDate: null,
      semiannualCoupon: cpn !== null && adjBase !== null && adjBase > 0 ? (adjBase * cpn) / 2 : null,
      annualEstimatedCoupon: cpn !== null && adjBase !== null && adjBase > 0 ? adjBase * cpn : null,
      upcomingPayments: [],
    };
  }

  const [matY, matM, matD] = mat.split('-').map(Number);
  const m1 = matM;
  const m2 = ((matM + 5) % 12) + 1;
  const couponMonths = frequency === 2 ? [m1, m2].sort((a, b) => a - b) : [m1];

  const semiannualCoupon =
    cpn !== null && cpn > 0 && adjBase !== null && adjBase > 0
      ? Number(((adjBase * cpn) / frequency).toFixed(2))
      : null;
  const annualEstimatedCoupon =
    cpn !== null && cpn > 0 && adjBase !== null && adjBase > 0
      ? Number((adjBase * cpn).toFixed(2))
      : null;

  const refYear = Number(ref.slice(0, 4));
  const horizonDate = (() => {
    const d = new Date(`${ref}T00:00:00Z`);
    d.setUTCFullYear(d.getUTCFullYear() + 1);
    return d.toISOString().slice(0, 10);
  })();

  const candidateDates = [];
  for (let y = refYear; y <= Math.min(matY, refYear + 2); y += 1) {
    for (const m of couponMonths) {
      const dd = clampDayOfMonth(y, m, matD);
      const iso = `${String(y).padStart(4, '0')}-${pad2(m)}-${pad2(dd)}`;
      if (iso > ref && iso <= mat) candidateDates.push(iso);
    }
  }
  candidateDates.sort();

  const nextCouponDate = candidateDates[0] ?? null;
  const upcomingPayments = semiannualCoupon !== null && semiannualCoupon > 0
    ? candidateDates
        .filter(d => d <= horizonDate)
        .map(d => ({ date: d, month: d.slice(0, 7), amount: semiannualCoupon }))
    : [];

  return {
    couponMonths,
    nextCouponDate,
    semiannualCoupon,
    annualEstimatedCoupon,
    upcomingPayments,
  };
}

export function formatCouponPct(rate) {
  const n = finiteNum(rate);
  if (n === null) return '';
  const pct = n * 100;
  return `${Number(pct.toFixed(3))}%`;
}

export function formatBondDisplayTicker({ isTips, bondType, couponRate, maturityDate, cusip, ticker }) {
  const cpnStr = formatCouponPct(couponRate);
  const matShort = maturityDate && maturityDate.length >= 7 ? maturityDate.slice(0, 7) : '';
  if (isTips) {
    if (cpnStr && matShort) return `TIPS ${cpnStr} ${matShort}`;
    if (matShort) return `TIPS ${matShort}`;
    if (cusip) return `TIPS ${cusip}`;
    return 'US TIPS';
  }
  if (bondType === 'treasury_bill') {
    return matShort ? `T-Bill ${matShort}` : String(ticker || cusip || 'T-Bill');
  }
  if (bondType === 'us_treasury') {
    if (cpnStr && matShort) return `UST ${cpnStr} ${matShort}`;
    if (matShort) return `UST ${matShort}`;
  }
  return String(ticker || cusip || 'BOND');
}

export function enrichBondPosition(rawPos, { asOf, fxRateToBase = 1, value = null, catalog = activeCatalog } = {}) {
  const assetCat = String(rawPos?.assetCategory ?? '').trim().toUpperCase();
  const subCat = String(rawPos?.subCategory ?? '').trim().toUpperCase();
  const textMeta = parseBondTextMetadata(`${rawPos?.ticker ?? ''} ${rawPos?.originalTicker ?? ''} ${rawPos?.name ?? ''} ${subCat}`);
  const cusip = extractCusipFromIdentifiers(rawPos);
  const isin = String(rawPos?.isin ?? '').trim().toUpperCase() || (cusip ? cusipToUsIsin(cusip) : null);

  const catalogEntry = lookupTipsCatalogEntry(
    {
      cusip,
      isin,
      securityID: rawPos?.securityID,
      securityIDType: rawPos?.securityIDType,
      ticker: rawPos?.originalTicker || rawPos?.ticker,
      name: rawPos?.name,
      maturityDate: rawPos?.maturity || rawPos?.expiry,
      couponRate: rawPos?.couponRate,
      allowFuzzy: isBondAssetCategory(assetCat) || textMeta.looksLikeTips,
    },
    catalog
  );

  const isBond = isBondAssetCategory(assetCat) || Boolean(catalogEntry);
  if (!isBond) return null;

  const brokerFactor = finiteNum(rawPos?.principalAdjustFactor);
  const hasBrokerTipsFactor = brokerFactor !== null && brokerFactor > 0.5 && Math.abs(brokerFactor - 1) > 0.0005;
  const isTips = Boolean(
    catalogEntry ||
      textMeta.looksLikeTips ||
      subCat === 'TIPS' ||
      (hasBrokerTipsFactor && (textMeta.looksLikeTreasury || String(rawPos?.currency ?? '').toUpperCase() === 'USD'))
  );

  const bondType = isTips
    ? 'us_tips'
    : textMeta.looksLikeBill || assetCat === 'BILL' || assetCat === 'BILLS'
      ? 'treasury_bill'
      : textMeta.looksLikeTreasury || subCat === 'US-T' || subCat === 'GOVT'
        ? 'us_treasury'
        : 'bond';

  const maturityDate =
    catalogEntry?.maturityDate ||
    isoDateOrNull(rawPos?.maturity) ||
    isoDateOrNull(rawPos?.expiry) ||
    textMeta.maturityDate ||
    null;

  let couponRate = catalogEntry?.interestRate ?? finiteNum(rawPos?.couponRate) ?? textMeta.couponRate ?? null;
  // Normalize percentage-formatted coupon if ever passed as e.g. 2.375 instead of 0.02375
  if (couponRate !== null && couponRate > 0.35 && couponRate <= 25) {
    couponRate = Number((couponRate / 100).toFixed(8));
  }

  const indexRatio = isTips
    ? (brokerFactor !== null && brokerFactor > 0.5 && brokerFactor < 5
        ? brokerFactor
        : catalogEntry?.indexRatio ?? 1)
    : 1;

  const fx = finiteNum(fxRateToBase) > 0 ? finiteNum(fxRateToBase) : 1;
  const parValueLocal = inferBondParValue({
    quantity: rawPos?.quantity,
    multiplier: rawPos?.multiplier,
    price: rawPos?.price,
    localValue: rawPos?.localValue,
    indexRatio,
  });
  const parValue = parValueLocal !== null ? Number((parValueLocal * fx).toFixed(2)) : null;
  const adjustedPrincipalLocal = parValueLocal !== null ? parValueLocal * indexRatio : null;
  const adjustedPrincipal = adjustedPrincipalLocal !== null ? Number((adjustedPrincipalLocal * fx).toFixed(2)) : null;
  const inflationAccretion =
    isTips && adjustedPrincipal !== null && parValue !== null
      ? Number((adjustedPrincipal - parValue).toFixed(2))
      : null;

  const refDate = isoDateOrNull(asOf) || new Date().toISOString().slice(0, 10);
  const yearsToMaturity = maturityDate
    ? Number(Math.max(0, (Date.parse(`${maturityDate}T00:00:00Z`) - Date.parse(`${refDate}T00:00:00Z`)) / (365.25 * 86400000)).toFixed(2))
    : null;

  const rawPrice = finiteNum(rawPos?.price);
  const absLocalVal = finiteNum(rawPos?.localValue) !== null ? Math.abs(finiteNum(rawPos.localValue)) : null;
  let cleanPrice = null;
  if (rawPrice !== null && rawPrice > 10 && rawPrice < 300) {
    if (isTips && indexRatio > 1.005 && parValueLocal > 0 && absLocalVal > 0) {
      const errUnadj = Math.abs(parValueLocal * (rawPrice / 100) * indexRatio - absLocalVal);
      const errAdj = Math.abs(parValueLocal * (rawPrice / 100) - absLocalVal);
      cleanPrice = errAdj * 1.5 < errUnadj
        ? Number((rawPrice / indexRatio).toFixed(4))
        : rawPrice;
    } else {
      cleanPrice = rawPrice;
    }
  } else if (adjustedPrincipal !== null && adjustedPrincipal > 0 && finiteNum(value) > 0) {
    cleanPrice = Number(((value / adjustedPrincipal) * 100).toFixed(4));
  }

  const realYieldToMaturity =
    cleanPrice !== null && couponRate !== null && yearsToMaturity !== null && yearsToMaturity > 0.02
      ? solveSemiannualYtm({ cleanPrice, couponRate, yearsToMaturity })
      : null;

  const schedule = computeBondCouponSchedule({
    maturityDate,
    asOf: refDate,
    couponRate,
    adjustedPrincipalBase: adjustedPrincipal,
    frequency: bondType === 'treasury_bill' ? 1 : 2,
  });

  const marketVal = finiteNum(value);
  const currentYield =
    schedule.annualEstimatedCoupon !== null && marketVal !== null && marketVal > 0
      ? Number((schedule.annualEstimatedCoupon / marketVal).toFixed(6))
      : null;

  const displayTicker = formatBondDisplayTicker({
    isTips,
    bondType,
    couponRate,
    maturityDate,
    cusip: catalogEntry?.cusip || cusip,
    ticker: rawPos?.originalTicker || rawPos?.ticker,
  });

  const resolvedCusip = catalogEntry?.cusip || cusip || null;
  const resolvedIsin = catalogEntry?.isin || isin || null;
  const indexSource =
    brokerFactor !== null && brokerFactor > 0.5 && Math.abs(brokerFactor - 1) > 0.0005
      ? 'ibkr_principal_adjust_factor'
      : catalogEntry?.indexRatio
        ? catalog?.source || 'us_treasury_fiscal_data'
        : isTips
          ? 'par_fallback'
          : 'nominal_par';

  return {
    isBond: true,
    isTips,
    bondType,
    displayTicker,
    cusip: resolvedCusip,
    isin: resolvedIsin,
    series: catalogEntry?.series ?? null,
    securityTerm: catalogEntry?.securityTerm ?? null,
    maturityDate,
    yearsToMaturity,
    couponRate,
    realYieldToMaturity,
    currentYield,
    parValue,
    indexRatio: Number(indexRatio.toFixed(5)),
    indexDate: catalogEntry?.indexDate ?? null,
    refCpi: catalogEntry?.refCpi ?? null,
    refCpiBase: catalogEntry?.refCpiOnDatedDate ?? null,
    adjustedPrincipal,
    inflationAccretion,
    cleanPrice,
    accruedInterest: finiteNum(rawPos?.accruedInterest) !== null ? Number((finiteNum(rawPos.accruedInterest) * fx).toFixed(2)) : null,
    couponFrequency: bondType === 'treasury_bill' ? 0 : 2,
    couponMonths: schedule.couponMonths,
    nextCouponDate: schedule.nextCouponDate,
    semiannualCoupon: schedule.semiannualCoupon,
    annualEstimatedCoupon: schedule.annualEstimatedCoupon,
    upcomingPayments: schedule.upcomingPayments,
    source: indexSource,
  };
}

export function classifyBondIncomeEvent(event, catalog = activeCatalog) {
  const cusip = extractCusipFromIdentifiers({
    cusip: event?.cusip,
    isin: event?.isin,
    ticker: event?.ticker,
    name: event?.description,
  });
  const textMeta = parseBondTextMetadata(`${event?.ticker ?? ''} ${event?.description ?? ''}`);
  const entry = lookupTipsCatalogEntry(
    {
      cusip,
      isin: event?.isin,
      ticker: event?.ticker,
      name: event?.description,
      maturityDate: textMeta.maturityDate,
      couponRate: textMeta.couponRate,
      allowFuzzy: true,
    },
    catalog
  );
  const isTips = Boolean(entry || textMeta.looksLikeTips);
  const bondType = isTips
    ? 'us_tips'
    : textMeta.looksLikeBill
      ? 'treasury_bill'
      : textMeta.looksLikeTreasury
        ? 'us_treasury'
        : 'bond';
  const couponRate = entry?.interestRate ?? textMeta.couponRate ?? null;
  const maturityDate = entry?.maturityDate ?? textMeta.maturityDate ?? null;
  const displayLabel = formatBondDisplayTicker({
    isTips,
    bondType,
    couponRate,
    maturityDate,
    cusip: entry?.cusip || cusip,
    ticker: event?.ticker || 'BOND',
  });
  return {
    isBond: true,
    isTips,
    bondType,
    cusip: entry?.cusip || cusip || null,
    maturityDate,
    couponRate,
    displayLabel,
  };
}
