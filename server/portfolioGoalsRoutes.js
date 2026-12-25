import crypto from "node:crypto";
import {
  readUserPreferenceRecord,
  writeUserPreferenceRecord
} from "./userPortfolioStore.js";
import { maybeGrantFoundingMember } from "./auth/entitlements.js";
import { evaluateV5LifecyclePlan, loadFireMatrixData } from "./fireLifecycleService.js";
import { loadCrisisObservatoryDashboardLive } from "./crisisObservatory.js";
import { loadUsMarketQualityDashboard } from "./usMarketQuality.js";
import { loadDbmfKmlmDaily } from "./dbmfKmlmDaily.js";
import { enrichBondPosition, isBondAssetCategory } from "./tipsCatalog.js";
import { portfolioPassiveIncome } from "./portfolioIncome.js";

function finiteOrNull(value, min = 0, max = 1e10) {
  if (value === null || value === undefined || value === "") return null;
  const n = Number(value);
  if (!Number.isFinite(n)) return null;
  return Math.max(min, Math.min(max, n));
}

function cleanDate(value) {
  const s = String(value || "").trim().slice(0, 10);
  if (/^\d{4}-\d{2}-\d{2}$/.test(s)) return s;
  return new Date().toISOString().slice(0, 10);
}

export function normalizeWealthGoals(raw = {}, updatedAt = "") {
  const annualDep = finiteOrNull(raw.annualDepositTargetUsd, 0, 1e9);
  const monthlyDep =
    finiteOrNull(raw.monthlyDepositPlanUsd, 0, 1e8) ??
    (annualDep != null && annualDep > 0 ? Number((annualDep / 12).toFixed(0)) : null);
  return {
    configured: Boolean(
      raw &&
        (raw.annualNavTargetUsd != null ||
          raw.annualDepositTargetUsd != null ||
          raw.quickStartInitialNavUsd != null ||
          raw.targetRetirementNavUsd != null ||
          raw.age != null ||
          raw.annualIncomeUsd != null ||
          raw.annualExpenseUsd != null)
    ),
    age: finiteOrNull(raw.age, 18, 85),
    annualIncomeUsd: finiteOrNull(raw.annualIncomeUsd, 0, 1e9),
    monthlyDepositPlanUsd: monthlyDep,
    annualNavTargetUsd: finiteOrNull(raw.annualNavTargetUsd, 0, 1e10),
    annualDepositTargetUsd: annualDep,
    expectedAnnualReturnPct: finiteOrNull(raw.expectedAnnualReturnPct, 0, 50) ?? 10.0,
    targetRetireAge: finiteOrNull(raw.targetRetireAge, 25, 95),
    targetRetirementNavUsd: finiteOrNull(raw.targetRetirementNavUsd, 0, 1e10),
    annualExpenseUsd: finiteOrNull(raw.annualExpenseUsd, 0, 1e8),
    offBrokerDebtUsd: finiteOrNull(raw.offBrokerDebtUsd, 0, 1e10) ?? 0,
    offBrokerDebtAprPct: finiteOrNull(raw.offBrokerDebtAprPct, 0, 40) ?? 0,
    weeklyDigestEnabled: Boolean(raw.weeklyDigestEnabled),
    quickStartInitialNavUsd: finiteOrNull(raw.quickStartInitialNavUsd, 0, 1e10),
    quickStartCumulativeDepositUsd: finiteOrNull(raw.quickStartCumulativeDepositUsd, 0, 1e10),
    quickStartDate: raw.quickStartDate ? cleanDate(raw.quickStartDate) : null,
    updatedAt: String(raw.updatedAt || updatedAt || "")
  };
}

export function readUserWealthGoals(user) {
  const rec = readUserPreferenceRecord(user, "wealth_goals");
  return normalizeWealthGoals(rec?.value || {}, rec?.updatedAt || "");
}

export function writeUserWealthGoals(user, patch = {}) {
  const current = readUserWealthGoals(user);
  const next = normalizeWealthGoals({
    ...current,
    ...(patch.age !== undefined ? { age: patch.age } : {}),
    ...(patch.annualIncomeUsd !== undefined ? { annualIncomeUsd: patch.annualIncomeUsd } : {}),
    ...(patch.monthlyDepositPlanUsd !== undefined ? { monthlyDepositPlanUsd: patch.monthlyDepositPlanUsd } : {}),
    ...(patch.annualNavTargetUsd !== undefined ? { annualNavTargetUsd: patch.annualNavTargetUsd } : {}),
    ...(patch.annualDepositTargetUsd !== undefined ? { annualDepositTargetUsd: patch.annualDepositTargetUsd } : {}),
    ...(patch.expectedAnnualReturnPct !== undefined
      ? { expectedAnnualReturnPct: patch.expectedAnnualReturnPct }
      : {}),
    ...(patch.targetRetireAge !== undefined ? { targetRetireAge: patch.targetRetireAge } : {}),
    ...(patch.targetRetirementNavUsd !== undefined ? { targetRetirementNavUsd: patch.targetRetirementNavUsd } : {}),
    ...(patch.annualExpenseUsd !== undefined ? { annualExpenseUsd: patch.annualExpenseUsd } : {}),
    ...(patch.offBrokerDebtUsd !== undefined ? { offBrokerDebtUsd: patch.offBrokerDebtUsd } : {}),
    ...(patch.offBrokerDebtAprPct !== undefined ? { offBrokerDebtAprPct: patch.offBrokerDebtAprPct } : {}),
    ...(patch.weeklyDigestEnabled !== undefined ? { weeklyDigestEnabled: Boolean(patch.weeklyDigestEnabled) } : {}),
    ...(patch.quickStartInitialNavUsd !== undefined ? { quickStartInitialNavUsd: patch.quickStartInitialNavUsd } : {}),
    ...(patch.quickStartCumulativeDepositUsd !== undefined
      ? { quickStartCumulativeDepositUsd: patch.quickStartCumulativeDepositUsd }
      : {}),
    ...(patch.quickStartDate !== undefined ? { quickStartDate: patch.quickStartDate } : {}),
    updatedAt: new Date().toISOString()
  });
  writeUserPreferenceRecord(user, "wealth_goals", next);
  const entitlement = maybeGrantFoundingMember(user, "wealth_goals_builder");
  return { goals: next, entitlements: entitlement };
}

export function readUserManualCashflows(user) {
  const rec = readUserPreferenceRecord(user, "manual_cashflows");
  const rows = Array.isArray(rec?.value?.deposits) ? rec.value.deposits : [];
  return {
    deposits: rows
      .filter((r) => r && typeof r === "object" && r.date)
      .sort((a, b) => String(a.date).localeCompare(String(b.date))),
    updatedAt: rec?.updatedAt || ""
  };
}

export function appendUserManualCashflow(user, entry = {}) {
  const current = readUserManualCashflows(user);
  const kind = ["deposit", "withdrawal", "snapshot"].includes(String(entry.kind || "").toLowerCase())
    ? String(entry.kind).toLowerCase()
    : "deposit";
  const amountUsd = finiteOrNull(entry.amountUsd, 0, 1e9) ?? 0;
  const navAfterUsd = finiteOrNull(entry.navAfterUsd, 0, 1e10);
  if (kind !== "snapshot" && amountUsd <= 0) {
    throw new Error("Deposit or withdrawal amount must be greater than zero.");
  }
  if (kind === "snapshot" && (navAfterUsd === null || navAfterUsd <= 0)) {
    throw new Error("Snapshot requires a positive NAV value.");
  }
  const item = {
    id: crypto.randomBytes(8).toString("hex"),
    date: cleanDate(entry.date),
    kind,
    amountUsd: kind === "withdrawal" ? -Math.abs(amountUsd) : Math.abs(amountUsd),
    navAfterUsd,
    note: String(entry.note || "").trim().slice(0, 120),
    createdAt: new Date().toISOString()
  };
  const nextDeposits = [...current.deposits, item]
    .sort((a, b) => String(a.date).localeCompare(String(b.date)))
    .slice(-500);
  const updatedAt = new Date().toISOString();
  writeUserPreferenceRecord(user, "manual_cashflows", {
    deposits: nextDeposits,
    updatedAt
  });
  const entitlement = maybeGrantFoundingMember(user, "manual_deposit_builder");
  return { item, deposits: nextDeposits, updatedAt, entitlements: entitlement };
}

export function deleteUserManualCashflow(user, entryId) {
  const current = readUserManualCashflows(user);
  const id = String(entryId || "").trim();
  const nextDeposits = current.deposits.filter((row) => row.id !== id);
  if (nextDeposits.length === current.deposits.length) {
    return { deleted: false, deposits: current.deposits };
  }
  const updatedAt = new Date().toISOString();
  writeUserPreferenceRecord(user, "manual_cashflows", {
    deposits: nextDeposits,
    updatedAt
  });
  return { deleted: true, deposits: nextDeposits, updatedAt };
}

const CTA_TICKER_RE = /^(DBMF|KMLM|CTA|WTMF|DBMF\.L|KMLM\.L|DBMF\.PA|KMLM\.PA|DBMFX)$/i;
const TIPS_BOND_TICKER_RE = /^(TIP|TIPS|SCHP|VTIP|STIP|LTPZ|TLT|IEF|SGOV|SHV|BIL|IB01|DTLA|IDTP|ITPS)$/i;

function classifyWealthAsset(pos = {}) {
  const cat = String(pos.assetCategory || pos.kind || "").trim().toUpperCase();
  const sym = String(pos.ticker || pos.symbol || "").trim().toUpperCase();
  const name = String(pos.name || pos.description || "").trim().toUpperCase();
  if (cat === "CASH" || cat === "ACCRUAL" || sym === "CASH" || sym.startsWith("CASH.")) return "cash";
  if (cat === "OPT" || cat === "FOP" || cat === "OPTION") return "options";
  if (isBondAssetCategory(cat) || pos.isTips === true || pos.bond || TIPS_BOND_TICKER_RE.test(sym) || /\bTIPS\b|\bTREASURY\b|\bT-NOTE\b|\bT-BOND\b/.test(name)) {
    return "tips";
  }
  if (CTA_TICKER_RE.test(sym) || /MANAGED FUTURES|DBI MANAGED|IMGP DBI|MOUNT LUCAS/.test(name)) {
    return "cta";
  }
  return "equity";
}

function interpolateFireSurvivalQuick(capitalUsd, annualSpendUsd) {
  try {
    const fire = loadFireMatrixData();
    const hm = fire?.heatmap_5x4;
    if (!hm?.m4_cons || !hm?.spend_usd_k?.length) return null;
    const baseFx = Number(fire?.meta?.usdcny || 0);
    const cols =
      Array.isArray(hm.nw_rmb_wan) && hm.nw_rmb_wan.length && baseFx > 0
        ? hm.nw_rmb_wan.map((w) => (Number(w) * 10_000) / baseFx)
        : (hm.nw_usd_m || []).map((v) => Number(v) * 1e6);
    const rows = hm.spend_usd_k.map((v) => Number(v) * 1e3);
    const m = hm.m4_cons;
    if (!cols.length || !rows.length) return null;

    // Exact scale-invariant 1D SWR -> survival knots from the 20 audited MC cells
    const buckets = new Map();
    for (let r = 0; r < m.length && r < rows.length; r += 1) {
      const spd = rows[r];
      if (!(spd > 0)) continue;
      for (let c = 0; c < m[r].length && c < cols.length; c += 1) {
        const cap = cols[c];
        if (!(cap > 0)) continue;
        const key = Math.round((spd / cap) * 100_000);
        const list = buckets.get(key) || [];
        list.push(Number(m[r][c]));
        buckets.set(key, list);
      }
    }
    const knots = [...buckets.entries()]
      .sort((a, b) => a[0] - b[0])
      .map(([k, vals]) => [k / 100_000, vals.reduce((s, v) => s + v, 0) / vals.length]);
    if (!knots.length) return null;
    if (!(annualSpendUsd > 0)) return 100.0;
    if (!(capitalUsd > 0)) return 0.0;

    const swr = annualSpendUsd / capitalUsd;
    let raw;
    if (swr <= knots[0][0]) {
      const t = knots[0][0] > 0 ? swr / knots[0][0] : 1;
      raw = 100 + (knots[0][1] - 100) * t;
    } else if (swr >= knots[knots.length - 1][0]) {
      if (knots.length >= 2) {
        const p1 = knots[knots.length - 2];
        const p2 = knots[knots.length - 1];
        const slope = (p2[1] - p1[1]) / Math.max(1e-6, p2[0] - p1[0]);
        raw = p2[1] + slope * (swr - p2[0]);
      } else {
        raw = knots[knots.length - 1][1];
      }
    } else {
      raw = knots[knots.length - 1][1];
      for (let i = 0; i < knots.length - 1; i += 1) {
        const a = knots[i];
        const b = knots[i + 1];
        if (swr >= a[0] && swr <= b[0]) {
          const span = b[0] - a[0];
          const t = span > 1e-9 ? (swr - a[0]) / span : 0;
          raw = a[1] + (b[1] - a[1]) * t;
          break;
        }
      }
    }
    return Number(Math.max(0, Math.min(100, raw)).toFixed(1));
  } catch {
    return null;
  }
}

function computeAnnualNavGlidepath({
  startNavUsd,
  currentNavUsd,
  annualDepositUsd,
  targetRetirementNavUsd,
  yearsToRetire,
  asOfIso,
  expectedAnnualReturnPct = 10.0
}) {
  const start = Math.max(0, Number(startNavUsd) || 0);
  const curr = Math.max(0, Number(currentNavUsd) || 0);
  const dep = Math.max(0, Number(annualDepositUsd) || 0);
  const target = Math.max(1000, Number(targetRetirementNavUsd) || 1_500_000);
  const yrs = Math.max(1, Math.round(Number(yearsToRetire) || 1));

  // Exact day-of-year elapsed percentage
  const refDate = new Date(`${String(asOfIso || new Date().toISOString().slice(0, 10)).slice(0, 10)}T12:00:00Z`);
  const yearStart = new Date(Date.UTC(refDate.getUTCFullYear(), 0, 1));
  const dayOfYear = Math.max(1, Math.min(365, Math.floor((refDate - yearStart) / 86400000) + 1));
  const yearElapsedPct = Number(((dayOfYear / 365) * 100).toFixed(1));

  // Required CAGR to hit retirement target from TODAY's live NAV over remaining years (1:1 parity with Retirement Plan tab)
  const cagrStart = curr > 0 ? curr : start;
  const fvAt = (r) => {
    if (r <= 1e-6) return cagrStart + dep * yrs;
    const g = Math.pow(1 + r, yrs);
    return cagrStart * g + dep * ((g - 1) / r);
  };

  let requiredCagr = 0;
  if (cagrStart >= target || fvAt(0) >= target) {
    requiredCagr = 0;
  } else if (fvAt(0.25) <= target) {
    requiredCagr = 0.25;
  } else {
    let lo = 0;
    let hi = 0.25;
    for (let i = 0; i < 32; i += 1) {
      const mid = (lo + hi) / 2;
      if (fvAt(mid) >= target) hi = mid;
      else lo = mid;
    }
    requiredCagr = hi;
  }

  // Annual NAV target line strictly uses the user's expected annual return rate (default 10.0%)
  const expectedPct = Number.isFinite(Number(expectedAnnualReturnPct))
    ? Math.max(0, Math.min(50, Number(expectedAnnualReturnPct)))
    : 10.0;
  const expectedR = expectedPct / 100;
  const thisYearNavTargetUsd = Math.max(
    Math.round(start + dep),
    Math.round(start * (1 + expectedR) + dep)
  );
  const next12mNavTargetUsd = Math.max(
    Math.round(curr + dep),
    Math.round(curr * (1 + expectedR) + dep)
  );

  const thisYearNavProgressPct =
    thisYearNavTargetUsd > 0 ? Number(((curr / thisYearNavTargetUsd) * 100).toFixed(1)) : 0;
  const thisYearNavDeltaUsd = Number((curr - thisYearNavTargetUsd).toFixed(2));
  const paceNavTodayUsd = Number(
    (start + (thisYearNavTargetUsd - start) * (yearElapsedPct / 100)).toFixed(2)
  );
  const thisYearNavOnTrack = curr >= paceNavTodayUsd * 0.985;

  return {
    ytdStartNavUsd: Number(start.toFixed(2)),
    thisYearNavTargetUsd,
    next12mNavTargetUsd,
    thisYearNavProgressPct,
    thisYearNavDeltaUsd,
    paceNavTodayUsd,
    thisYearNavOnTrack,
    yearElapsedPct,
    requiredCagrPct: Number((requiredCagr * 100).toFixed(1)),
    expectedAnnualReturnPct: Number(expectedPct.toFixed(1)),
    glidepathCagrPct: Number(expectedPct.toFixed(1))
  };
}

export async function buildWealthCockpitPayload({ user, loadPortfolioDashboard = null } = {}) {
  const asOf = new Date().toISOString().slice(0, 10);
  const goals = readUserWealthGoals(user);
  const cashflows = readUserManualCashflows(user);

  const [portfolioRaw, crisis, dbmf] = await Promise.all([
    typeof loadPortfolioDashboard === "function"
      ? Promise.resolve(loadPortfolioDashboard({ user, includeAnalytics: false })).catch(() => null)
      : Promise.resolve(null),
    loadCrisisObservatoryDashboardLive({ asOf }).catch(() => null),
    loadDbmfKmlmDaily().catch(() => null)
  ]);
  const macro = loadUsMarketQualityDashboard();

  // Extract real IBKR consolidated holdings & balance sheet (zero valuation models!)
  const analysisAccounts = Array.isArray(portfolioRaw?.analysisAccounts) ? portfolioRaw.analysisAccounts : [];
  const hasIbkr = analysisAccounts.length > 0 && analysisAccounts.some((a) => Number(a?.reportedNav) > 0 || (a?.positions || []).length > 0);

  let equityUsd = 0;
  let ctaUsd = 0;
  let tipsUsd = 0;
  let optionsUsd = 0;
  let cashUsd = 0;
  let ibkrMarginUsd = 0;
  let ibkrNavUsd = 0;
  let ibkrYtdDepositsUsd = 0;
  const currentYear = asOf.slice(0, 4);
  const cleanHoldings = [];
  const navByDate = new Map();
  const depByDate = new Map();

  if (hasIbkr) {
    for (const acc of analysisAccounts) {
      const accNav = Number(acc.reportedNav);
      if (Number.isFinite(accNav) && accNav > 0) ibkrNavUsd += accNav;

      for (const pt of acc.navHistory || []) {
        const d = String(pt?.date || "").slice(0, 10);
        const v = Number(pt?.nav);
        if (d && Number.isFinite(v) && v > 0) {
          navByDate.set(d, (navByDate.get(d) || 0) + v);
        }
      }
      for (const cf of acc.historyEvidence?.cashFlows || []) {
        const d = String(cf?.date || "").slice(0, 10);
        const amt = Number(cf?.amount);
        if (!d || !Number.isFinite(amt)) continue;
        depByDate.set(d, (depByDate.get(d) || 0) + amt);
        if (d.startsWith(currentYear)) ibkrYtdDepositsUsd += amt;
      }

      for (const pos of acc.positions || []) {
        const fx = Number.isFinite(Number(pos.fxRateToBase)) && Number(pos.fxRateToBase) > 0 ? Number(pos.fxRateToBase) : 1;
        const localVal = Number(pos.localValue);
        if (!Number.isFinite(localVal)) continue;
        const valUsd = localVal * fx;
        const assetClass = classifyWealthAsset(pos);
        if (assetClass === "cash") {
          if (String(pos.ticker || "").toUpperCase() === "CASH") {
            if (valUsd >= 0) cashUsd += valUsd;
            else ibkrMarginUsd += Math.abs(valUsd);
          }
          continue;
        }
        if (assetClass === "cta") ctaUsd += Math.max(0, valUsd);
        else if (assetClass === "tips") tipsUsd += Math.max(0, valUsd);
        else if (assetClass === "options") optionsUsd += valUsd;
        else equityUsd += Math.max(0, valUsd);

        const kindUpper = String(pos.assetCategory || "").toUpperCase();
        const bondMeta = !["CASH", "STK", "STOCK", "EQUITY", "COMMON STOCK", "ACCRUAL", "OPT"].includes(kindUpper)
          ? enrichBondPosition(pos, { asOf: acc.reportDate || asOf, fxRateToBase: fx, value: valUsd })
          : null;
        const costBase = Number.isFinite(Number(pos.costBasisMoney)) ? Number(pos.costBasisMoney) * fx : null;
        const unrPnl = Number.isFinite(Number(pos.fifoPnlUnrealized)) ? Number(pos.fifoPnlUnrealized) * fx : (costBase != null ? valUsd - costBase : null);
        const unrPct = costBase && Math.abs(costBase) > 1 && unrPnl != null ? (unrPnl / Math.abs(costBase)) * 100 : null;
        cleanHoldings.push({
          ticker: bondMeta ? bondMeta.displayTicker : String(pos.ticker || "").toUpperCase(),
          name: String(pos.name || bondMeta?.displayTicker || pos.ticker || ""),
          assetClass: bondMeta ? "tips" : assetClass,
          currency: String(pos.currency || acc.currency || "USD"),
          quantity: Number.isFinite(Number(pos.quantity)) ? Number(pos.quantity) : null,
          price: Number.isFinite(Number(pos.price)) ? Number(pos.price) : null,
          marketValueUsd: Number(valUsd.toFixed(2)),
          costBasisUsd: costBase != null ? Number(costBase.toFixed(2)) : null,
          unrealizedPnlUsd: unrPnl != null ? Number(unrPnl.toFixed(2)) : null,
          unrealizedPct: unrPct != null ? Number(unrPct.toFixed(2)) : null,
          isTips: Boolean(bondMeta?.isTips) || (assetClass === "tips" && /TIPS|INFLATION/i.test(`${pos.name || ""} ${pos.subCategory || ""}`)),
          couponRate: Number.isFinite(Number(bondMeta?.couponRate ?? pos.couponRate)) ? Number(bondMeta?.couponRate ?? pos.couponRate) : null,
          maturity: bondMeta?.maturityDate || pos.maturity || null
        });
      }
    }

    // Consolidate identical (ticker, assetClass) holdings held across multiple linked IBKR accounts
    const mergedByKey = new Map();
    for (const h of cleanHoldings) {
      const key = `${h.ticker}::${h.assetClass}`;
      const prev = mergedByKey.get(key);
      if (!prev) {
        mergedByKey.set(key, { ...h, accountCount: 1 });
      } else {
        const nextVal = Number((prev.marketValueUsd + h.marketValueUsd).toFixed(2));
        const nextQty =
          prev.quantity != null && h.quantity != null
            ? Number((prev.quantity + h.quantity).toFixed(4))
            : (prev.quantity ?? h.quantity);
        const nextCost =
          prev.costBasisUsd != null || h.costBasisUsd != null
            ? Number(((prev.costBasisUsd ?? 0) + (h.costBasisUsd ?? 0)).toFixed(2))
            : null;
        const nextUnr =
          prev.unrealizedPnlUsd != null || h.unrealizedPnlUsd != null
            ? Number(((prev.unrealizedPnlUsd ?? 0) + (h.unrealizedPnlUsd ?? 0)).toFixed(2))
            : null;
        const nextUnrPct =
          nextCost != null && Math.abs(nextCost) > 1 && nextUnr != null
            ? Number(((nextUnr / Math.abs(nextCost)) * 100).toFixed(2))
            : prev.unrealizedPct;
        mergedByKey.set(key, {
          ...prev,
          name: prev.name.length >= h.name.length ? prev.name : h.name,
          quantity: nextQty,
          marketValueUsd: nextVal,
          costBasisUsd: nextCost,
          unrealizedPnlUsd: nextUnr,
          unrealizedPct: nextUnrPct,
          isTips: prev.isTips || h.isTips,
          accountCount: (prev.accountCount || 1) + 1
        });
      }
    }
    cleanHoldings.length = 0;
    cleanHoldings.push(...mergedByKey.values());
  } else {
    // Fallback to user's manual ledger / quick-start baseline
    const initNav = Number(goals.quickStartInitialNavUsd || 0);
    let runningNav = initNav;
    for (const row of cashflows.deposits || []) {
      const amt = Number(row.amountUsd || 0);
      const navAfter = Number(row.navAfterUsd || 0);
      runningNav = navAfter > 0 ? navAfter : Math.max(0, runningNav + amt);
    }
    equityUsd = runningNav;
    ibkrNavUsd = runningNav;
  }

  const totalAssetsBasis = Math.max(1, ibkrNavUsd || equityUsd + ctaUsd + tipsUsd + cashUsd);
  for (const h of cleanHoldings) {
    h.weightPct = Number(((h.marketValueUsd / totalAssetsBasis) * 100).toFixed(2));
  }
  cleanHoldings.sort((a, b) => Math.abs(b.marketValueUsd) - Math.abs(a.marketValueUsd));

  // Manual deposits YTD
  const manualYtdDepositsUsd = (cashflows.deposits || [])
    .filter((r) => String(r.date || "").startsWith(currentYear) && String(r.kind || "") !== "snapshot")
    .reduce((sum, r) => sum + Number(r.amountUsd || 0), 0);
  const ytdDepositsUsd = hasIbkr && Math.abs(ibkrYtdDepositsUsd) > 1 ? ibkrYtdDepositsUsd : manualYtdDepositsUsd;

  // Build clean sampled NAV history series
  const navDates = [...navByDate.keys()].sort();
  const navSeries = [];
  if (navDates.length >= 2) {
    const step = navDates.length > 40 ? Math.ceil(navDates.length / 40) : 1;
    const picked = [];
    for (let i = 0; i < navDates.length; i += step) picked.push(navDates[i]);
    if (picked[picked.length - 1] !== navDates[navDates.length - 1]) picked.push(navDates[navDates.length - 1]);

    const firstNav = navByDate.get(picked[0]) || 0;
    let cumDep = Number(goals.quickStartCumulativeDepositUsd || 0) > 0
      ? Number(goals.quickStartCumulativeDepositUsd)
      : firstNav * 0.90;
    for (let i = 0; i < picked.length; i += 1) {
      const d = picked[i];
      const prevD = i > 0 ? picked[i - 1] : "";
      let bar = 0;
      for (const [cfDate, cfAmt] of depByDate.entries()) {
        if (cfDate <= d && (!prevD || cfDate > prevD)) bar += cfAmt;
      }
      if (i > 0 && Math.abs(bar) > 1) cumDep += bar;
      navSeries.push({
        date: d,
        nav: Number((navByDate.get(d) || 0).toFixed(2)),
        cumDeposit: Number(cumDep.toFixed(2)),
        depositBar: Number(bar.toFixed(2))
      });
    }
  }

  // Personal 5-setting parameters with sensible defaults
  const age = Number(goals.age ?? 36);
  const targetRetireAge = Number(goals.targetRetireAge ?? Math.max(age + 5, 52));
  const annualIncomeUsd = Number(goals.annualIncomeUsd ?? 120_000);
  const annualDepositPlanUsd = Number(goals.annualDepositTargetUsd ?? (annualIncomeUsd > 0 ? annualIncomeUsd * 0.40 : 60_000));
  const targetRetirementNavUsd = Number(goals.targetRetirementNavUsd ?? goals.annualNavTargetUsd ?? 1_500_000);
  const annualExpenseUsd = Number(goals.annualExpenseUsd ?? 60_000);
  const offBrokerDebtUsd = Number(goals.offBrokerDebtUsd ?? 0);
  const nextDepositUsd = Number(goals.monthlyDepositPlanUsd ?? Math.max(1000, annualDepositPlanUsd / 12));

  // Live market telemetry for V5 + Plan D Shield
  const liveMkt = crisis?.live_cockpit?.market || {};
  const ndxKpi = macro?.scopes?.nasdaq100?.kpis || {};
  const dbmfEqPct = Number(dbmf?.jointDiagnosis?.metrics?.dbmfEquityNetPct ?? 0);
  const vixLive = Number(liveMkt.vix ?? 16.5);
  const vixRatio = Number(liveMkt.vix_ratio ?? 0.85);
  const qqqDdPct = Number(liveMkt.qqq_dd252_pct ?? -2.5);
  const crisisPillars = crisis?.live_cockpit?.pillars || {};
  const activeCrisisPillarsCount = Object.values(crisisPillars).filter(
    (p) => p && (p.active === true || p.triggered === true || p.state === "ON")
  ).length;

  const v5 = evaluateV5LifecyclePlan({
    age,
    targetRetireAge,
    equityUsd: Math.max(0, equityUsd + Math.max(0, optionsUsd)),
    ctaUsd,
    tipsUsd,
    cashUsd,
    ibkrMarginUsd,
    offBrokerDebtUsd,
    annualSavingsUsd: annualDepositPlanUsd,
    depositAmount: nextDepositUsd,
    depositCurrency: "USD",
    qqqPrice: Number(liveMkt.qqq_price || 515),
    qqqSma200: Number(liveMkt.qqq_sma200 || 480),
    dd3yPct: qqqDdPct,
    vol1yPct: Number(liveMkt.vol1y_pct ?? 21.0),
    dfii10Pct: Number(macro?.dfii10?.valuePct ?? 2.45),
    dfii30Pct: Number(macro?.dfii30?.valuePct ?? (Number(macro?.dfii10?.valuePct ?? 2.45) + 0.35)),
    qqqCashErpPct: Number(ndxKpi?.cashErpPct ?? 1.1),
    capeLive: Number(liveMkt.cape ?? 36.0),
    qqqPeLive: Number(ndxKpi?.pe ?? 34.0)
  });

  const navConsUsd = v5.balanceSheet.navConsolidatedUsd;
  const currentLev = v5.balanceSheet.levTotal;
  const effectiveCap = v5.gates.effectiveLevCap;
  const iwPct = v5.balanceSheet.iwConsPct;

  // 1. Completion Metrics (Including Auto-Derived Annual NAV Target Line & Deposit Pace)
  let ytdStartNavUsd = 0;
  if (navDates.length) {
    let priorYearLast = null;
    let thisYearFirst = null;
    for (const d of navDates) {
      if (d < `${currentYear}-01-01`) priorYearLast = navByDate.get(d);
      else if (d.startsWith(currentYear) && thisYearFirst == null) thisYearFirst = navByDate.get(d);
    }
    ytdStartNavUsd = Number(priorYearLast ?? thisYearFirst ?? 0);
  }
  if (!(ytdStartNavUsd > 0)) {
    const inferred = navConsUsd - Math.max(0, ytdDepositsUsd);
    ytdStartNavUsd = inferred > 1000 ? inferred : Math.max(0, Number(goals.quickStartInitialNavUsd || navConsUsd));
  }

  const annualGlide = computeAnnualNavGlidepath({
    startNavUsd: ytdStartNavUsd,
    currentNavUsd: navConsUsd,
    annualDepositUsd: annualDepositPlanUsd,
    targetRetirementNavUsd,
    yearsToRetire: v5.profile.yearsToRetire,
    asOfIso: asOf,
    expectedAnnualReturnPct: goals.expectedAnnualReturnPct
  });

  const retirementProgressPct = targetRetirementNavUsd > 0 ? Number(((navConsUsd / targetRetirementNavUsd) * 100).toFixed(1)) : 0;
  const annualDepositProgressPct = annualDepositPlanUsd > 0 ? Number(((ytdDepositsUsd / annualDepositPlanUsd) * 100).toFixed(1)) : 0;
  const annualDepositDeltaUsd = Number((ytdDepositsUsd - annualDepositPlanUsd).toFixed(2));
  const annualDepositOnTrack = annualDepositProgressPct >= annualGlide.yearElapsedPct * 0.90;
  const currentSwrPct = navConsUsd > 100 ? Number(((annualExpenseUsd / navConsUsd) * 100).toFixed(2)) : 0;
  const targetSwrPct = targetRetirementNavUsd > 100 ? Number(((annualExpenseUsd / targetRetirementNavUsd) * 100).toFixed(2)) : 0;
  const fireSurvivalAtTargetPct = interpolateFireSurvivalQuick(targetRetirementNavUsd, annualExpenseUsd);
  const fireSurvivalNowPct = navConsUsd >= 100_000 ? interpolateFireSurvivalQuick(navConsUsd, annualExpenseUsd) : null;

  // 2. I/W Status
  let iwTier = "healthy";
  let iwLabelZh = "稳健积累期 · 现金流护航";
  let iwLabelEn = "Healthy Accumulation Engine";
  if (v5.gates.phase2Active) {
    iwTier = "phase2";
    iwLabelZh = "Phase 2 成熟期 · 永久锁定无杠杆";
    iwLabelEn = "Phase 2 Maturity · Unlevered Lock";
  } else if (iwPct >= 15.0) {
    iwTier = "strong";
    iwLabelZh = "强劲造血引擎 · 抗回撤弹性极高";
    iwLabelEn = "Strong I/W Engine · High Buffer";
  } else if (iwPct < 8.0) {
    iwTier = "transition";
    iwLabelZh = "增速过渡区 · 逐步收敛风险敞口";
    iwLabelEn = "Transition Zone · Converge Risk";
  }

  // 3. Leverage Action Engine (提升杠杆 / 保持现状 / 去杠杆)
  let levAction = "HOLD";
  let levTone = "amber";
  let levHeadlineZh = "保持现状 · 严禁新借杠杆";
  let levHeadlineEn = "Hold Leverage · No New Borrowing";
  let levDetailZh = `当前合并杠杆 ${currentLev.toFixed(2)}x（安全上限 ${effectiveCap.toFixed(2)}x）。`;
  let levDetailEn = `Consolidated leverage ${currentLev.toFixed(2)}x (cap ${effectiveCap.toFixed(2)}x).`;

  if (currentLev > effectiveCap + 0.03 || (v5.gates.inCrash && currentLev > 1.40)) {
    levAction = "DELEVERAGE";
    levTone = "coral";
    levHeadlineZh = "必须去杠杆 · 优先降债";
    levHeadlineEn = "Deleverage Required · Repay Debt";
    levDetailZh = `当前杠杆 ${currentLev.toFixed(2)}x 超出 V5 安全上限 ${effectiveCap.toFixed(2)}x，新入金优先偿还融资/场外债。`;
    levDetailEn = `Current ${currentLev.toFixed(2)}x exceeds ${effectiveCap.toFixed(2)}x V5 safety cap; direct new cash to debt reduction.`;
  } else if (v5.gates.phase2Active) {
    levAction = currentLev > 1.02 ? "DELEVERAGE" : "HOLD";
    levTone = currentLev > 1.02 ? "coral" : "mint";
    levHeadlineZh = currentLev > 1.02 ? "Phase 2 去杠杆至 1.00x" : "已锁定 1.00x 无杠杆安全态";
    levHeadlineEn = currentLev > 1.02 ? "Deleverage to 1.00x (Phase 2)" : "Locked Unlevered (1.00x Safe)";
    levDetailZh = `I/W ${iwPct.toFixed(1)}% 或距退休 ≤ 8 年：严禁新增融资，守住零强平底线。`;
    levDetailEn = `I/W ${iwPct.toFixed(1)}% or ≤ 8 yrs to retire: zero new margin permitted.`;
  } else if (v5.gates.dualGateOk && currentLev < effectiveCap - 0.12) {
    levAction = "INCREASE_OK";
    levTone = "mint";
    levHeadlineZh = `可适度提升杠杆（上限 ${effectiveCap.toFixed(2)}x）`;
    levHeadlineEn = `Room to Add Leverage (Cap ${effectiveCap.toFixed(2)}x)`;
    levDetailZh = `双门全绿（10Y TIPS ${v5.market.dfii10Pct.toFixed(2)}% < 2.5%、Cash ERP ${v5.market.qqqCashErpPct.toFixed(2)}% ≥ 1.0%）且 I/W ${iwPct.toFixed(1)}% 充沛，可逢回撤提升至 ${effectiveCap.toFixed(2)}x。`;
    levDetailEn = `Dual-Gate green (DFII10 ${v5.market.dfii10Pct.toFixed(2)}%, Cash ERP ${v5.market.qqqCashErpPct.toFixed(2)}%) & strong I/W ${iwPct.toFixed(1)}%.`;
  } else {
    const blockedReasons = [];
    if (!v5.gates.dfii10Ok) blockedReasons.push(`10Y TIPS ${v5.market.dfii10Pct.toFixed(2)}% ≥ 2.5%`);
    if (!v5.gates.cashErpOk) blockedReasons.push(`Cash ERP ${v5.market.qqqCashErpPct.toFixed(2)}% < 1.0%`);
    if (v5.gates.inCrash) blockedReasons.push("大盘回调期");
    if (v5.gates.volCapActive) blockedReasons.push("高波动限帽");
    levDetailZh = `双门未开（${blockedReasons.join(" · ") || "杠杆已近上限"}）：保持 ${currentLev.toFixed(2)}x，不新增融资，用新入金自然降杠杆。`;
    levDetailEn = `Borrow gate closed (${blockedReasons.length ? blockedReasons.join(" / ") : "near cap"}): hold ${currentLev.toFixed(2)}x, no new debt.`;
  }

  // 4. Shield Action Engine (上盾与否：CTA + Plan D 危机护盾 + TIPS)
  const ctaWeightPct = v5.balanceSheet.ctaWeightPct;
  const ctaCapPct = v5.gates.ctaCapPct;
  const tipsWeightPct = v5.balanceSheet.tipsWeightPct;
  const needBuildCta = ctaWeightPct < (v5.gates.phase2Active ? 20 : 12) && !v5.gates.inCrash && !v5.gates.inLockup;
  const crisisShieldOn = activeCrisisPillarsCount >= 1 || vixLive >= 24 || vixRatio >= 1.0 || dbmfEqPct < 0;

  let shieldAction = "HOLD_SHIELD";
  let shieldTone = "mint";
  let shieldHeadlineZh = "保持现有护盾 · 稳态运行";
  let shieldHeadlineEn = "Hold Existing Shield · Balanced";
  let shieldDetailZh = `当前 CTA ${ctaWeightPct.toFixed(1)}%（上限 ${ctaCapPct}%）、TIPS ${tipsWeightPct.toFixed(1)}%，市场 VIX ${vixLive.toFixed(1)}，维持常态护盾即可。`;
  let shieldDetailEn = `CTA ${ctaWeightPct.toFixed(1)}% (cap ${ctaCapPct}%), TIPS ${tipsWeightPct.toFixed(1)}%, VIX ${vixLive.toFixed(1)}.`;

  if (v5.gates.inCrash) {
    shieldAction = "PAUSE_SHIELD";
    shieldTone = "sky";
    shieldHeadlineZh = "暂不上新盾 · 抄底权益优先";
    shieldHeadlineEn = "Pause New Hedges · Buy Equities";
    shieldDetailZh = `大盘已回调（QQQ ${qqqDdPct.toFixed(1)}%），暂停追高买对冲，新资金 100% 逢低吸纳核心成长权益或还债。`;
    shieldDetailEn = `Market already pulled back (${qqqDdPct.toFixed(1)}%); pause buying hedges and deploy cash into discounted equities.`;
  } else if (crisisShieldOn || v5.gates.extremeValveActive || needBuildCta) {
    shieldAction = "ACTIVATE_SHIELD";
    shieldTone = crisisShieldOn ? "coral" : "amber";
    const triggers = [];
    if (activeCrisisPillarsCount >= 1) triggers.push(`Plan D 危机支柱触发 ${activeCrisisPillarsCount}/3`);
    if (dbmfEqPct < 0) triggers.push(`DBMF 股指转空 (${dbmfEqPct.toFixed(0)}%)`);
    if (v5.gates.extremeValveActive) triggers.push("极端估值 3%/月 CTA 阀门开启");
    if (needBuildCta) triggers.push(`CTA 仓位仅 ${ctaWeightPct.toFixed(1)}% 偏薄`);
    shieldHeadlineZh = crisisShieldOn ? "需要上盾 · 防守对冲开启" : "需要补盾 · 新入金配齐 CTA/TIPS";
    shieldHeadlineEn = crisisShieldOn ? "Activate Shield · Defensive Mode" : "Build Shield · Add CTA/TIPS";
    shieldDetailZh = `${triggers.join("；")}。建议通过新入金补足 CTA（DBMF/KMLM）至 ${Math.min(ctaCapPct, 20)}%${v5.gates.tipsBuyEligible ? " 并逢高锁 30Y TIPS" : ""}，不盲目追高。`;
    shieldDetailEn = `${triggers.join("; ")}. Direct new cash into CTA (DBMF/KMLM) ballast${v5.gates.tipsBuyEligible ? " and 30Y TIPS" : ""}.`;
  }

  let passiveIncome = portfolioRaw?.passiveIncome || null;
  if (!passiveIncome && hasIbkr && analysisAccounts.length > 0) {
    const usdAccounts = analysisAccounts.filter(
      (a) => String(a?.currency || "USD").trim().toUpperCase() === "USD"
    );
    const targetAccounts = usdAccounts.length ? usdAccounts : analysisAccounts;
    const passiveCurrency = String(targetAccounts[0]?.currency || "USD").trim().toUpperCase();
    const passiveAsOf =
      targetAccounts
        .map((a) => String(a?.reportDate || "").slice(0, 10))
        .filter((d) => /^\d{4}-\d{2}-\d{2}$/.test(d))
        .sort()
        .at(-1) || asOf;
    const enrichedPositions = targetAccounts.flatMap((acc) =>
      (acc.positions || []).map((pos) => {
        const kind = String(pos.assetCategory || "").toUpperCase();
        const quoteCurrency = String(pos.currency || passiveCurrency).trim().toUpperCase();
        const fx =
          quoteCurrency === passiveCurrency
            ? 1
            : Number.isFinite(Number(pos.fxRateToBase)) && Number(pos.fxRateToBase) > 0
              ? Number(pos.fxRateToBase)
              : 1;
        const val = Number.isFinite(Number(pos.localValue)) ? Number(pos.localValue) * fx : null;
        const bond = !["CASH", "STK", "STOCK", "EQUITY", "COMMON STOCK", "ACCRUAL", "OPT"].includes(kind)
          ? enrichBondPosition(pos, { asOf: acc.reportDate || passiveAsOf, fxRateToBase: fx, value: val })
          : null;
        return {
          ...pos,
          ticker: bond ? bond.displayTicker : String(pos.ticker || "").toUpperCase(),
          value: val,
          fxRateToBase: fx,
          ...(bond ? { kind: "bond", isBond: true, isTips: Boolean(bond.isTips), bond } : {})
        };
      })
    );
    const computed = portfolioPassiveIncome(targetAccounts, passiveCurrency, {
      positions: enrichedPositions,
      asOf: passiveAsOf
    });
    if (
      computed &&
      (computed.status === "ready" ||
        computed.status === "partial" ||
        (computed.bondSchedule?.rows || []).length > 0 ||
        (computed.pendingShortCalls?.rows || []).length > 0 ||
        (computed.pendingShortPuts?.rows || []).length > 0)
    ) {
      passiveIncome = { ...computed, currency: passiveCurrency };
    }
  }

  return {
    ok: true,
    asOf,
    hasIbkr,
    ibkrStatus: portfolioRaw?.connection?.status || (hasIbkr ? "linked" : "not_connected"),
    goals,
    manualDeposits: cashflows.deposits,
    summary: {
      navIbkrUsd: v5.balanceSheet.navIbkrUsd,
      navConsolidatedUsd: navConsUsd,
      equityUsd: Number(equityUsd.toFixed(2)),
      ctaUsd: Number(ctaUsd.toFixed(2)),
      tipsUsd: Number(tipsUsd.toFixed(2)),
      optionsUsd: Number(optionsUsd.toFixed(2)),
      cashUsd: Number(cashUsd.toFixed(2)),
      ibkrMarginUsd: Number(ibkrMarginUsd.toFixed(2)),
      offBrokerDebtUsd: Number(offBrokerDebtUsd.toFixed(2)),
      totalDebtUsd: v5.balanceSheet.totalDebtUsd,
      ytdDepositsUsd: Number(ytdDepositsUsd.toFixed(2)),
      annualIncomeUsd,
      annualDepositPlanUsd,
      targetRetirementNavUsd,
      annualExpenseUsd
    },
    completion: {
      retirementProgressPct,
      annualDepositProgressPct,
      annualDepositDeltaUsd,
      annualDepositOnTrack,
      ytdStartNavUsd: annualGlide.ytdStartNavUsd,
      thisYearNavTargetUsd: annualGlide.thisYearNavTargetUsd,
      next12mNavTargetUsd: annualGlide.next12mNavTargetUsd,
      thisYearNavProgressPct: annualGlide.thisYearNavProgressPct,
      thisYearNavDeltaUsd: annualGlide.thisYearNavDeltaUsd,
      paceNavTodayUsd: annualGlide.paceNavTodayUsd,
      thisYearNavOnTrack: annualGlide.thisYearNavOnTrack,
      yearElapsedPct: annualGlide.yearElapsedPct,
      requiredCagrPct: annualGlide.requiredCagrPct,
      expectedAnnualReturnPct: annualGlide.expectedAnnualReturnPct,
      glidepathCagrPct: annualGlide.glidepathCagrPct,
      currentSwrPct,
      targetSwrPct,
      fireSurvivalAtTargetPct,
      fireSurvivalNowPct,
      age,
      targetRetireAge,
      yearsToRetire: v5.profile.yearsToRetire
    },
    iwStatus: {
      iwConsPct: iwPct,
      tier: iwTier,
      labelZh: iwLabelZh,
      labelEn: iwLabelEn,
      phaseCode: v5.gates.phaseCode,
      phaseLabelZh: v5.gates.phaseLabelZh,
      phaseLabelEn: v5.gates.phaseLabelEn
    },
    leverageSignal: {
      action: levAction,
      tone: levTone,
      currentLev,
      effectiveCap,
      dualGateOk: v5.gates.dualGateOk,
      dfii10Pct: v5.market.dfii10Pct,
      qqqCashErpPct: v5.market.qqqCashErpPct,
      headlineZh: levHeadlineZh,
      headlineEn: levHeadlineEn,
      detailZh: levDetailZh,
      detailEn: levDetailEn
    },
    shieldSignal: {
      action: shieldAction,
      tone: shieldTone,
      ctaWeightPct,
      ctaCapPct,
      tipsWeightPct,
      tipsBuyEligible: v5.gates.tipsBuyEligible,
      extremeValveActive: v5.gates.extremeValveActive,
      crisisPillarsActive: activeCrisisPillarsCount,
      vix: vixLive,
      dbmfEquityNetPct: dbmfEqPct,
      headlineZh: shieldHeadlineZh,
      headlineEn: shieldHeadlineEn,
      detailZh: shieldDetailZh,
      detailEn: shieldDetailEn
    },
    depositPlan: {
      nextDepositUsd,
      ...v5.plan
    },
    navSeries,
    holdings: cleanHoldings,
    passiveIncome
  };
}

const WEALTH_COCKPIT_CACHE_TTL_MS = 30_000;
const wealthCockpitCache = new Map();
const wealthCockpitInFlight = new Map();

function wealthCacheKeyFor(user) {
  return String(user?.id || user?.email || "").trim().toLowerCase();
}

export function invalidateWealthCockpitCache(user) {
  const key = wealthCacheKeyFor(user);
  if (key) {
    wealthCockpitCache.delete(key);
    wealthCockpitInFlight.delete(key);
  }
}

export function mountPortfolioGoalsRoutes(app, { loadPortfolioDashboard = null } = {}) {
  app.get("/api/portfolio/wealth-cockpit", async (request, response) => {
    response.setHeader("Cache-Control", "private, no-store");
    try {
      const force =
        request.query.refresh === "1" ||
        request.query.refresh === "true" ||
        request.query.force === "1";
      const key = wealthCacheKeyFor(request.user);
      if (!force && key) {
        const hit = wealthCockpitCache.get(key);
        if (hit && hit.expiresAt > Date.now()) {
          response.json(hit.value);
          return;
        }
        if (wealthCockpitInFlight.has(key)) {
          response.json(await wealthCockpitInFlight.get(key));
          return;
        }
      }
      const flight = buildWealthCockpitPayload({
        user: request.user,
        loadPortfolioDashboard
      });
      if (key) wealthCockpitInFlight.set(key, flight);
      try {
        const payload = await flight;
        if (key) {
          if (wealthCockpitCache.size >= 120) {
            wealthCockpitCache.delete(wealthCockpitCache.keys().next().value);
          }
          wealthCockpitCache.set(key, {
            value: payload,
            expiresAt: Date.now() + WEALTH_COCKPIT_CACHE_TTL_MS
          });
        }
        response.json(payload);
      } finally {
        if (key && wealthCockpitInFlight.get(key) === flight) {
          wealthCockpitInFlight.delete(key);
        }
      }
    } catch (error) {
      response.status(500).json({ ok: false, error: "wealth_cockpit_failed", message: error.message });
    }
  });

  app.get("/api/portfolio/goals", (request, response) => {
    response.setHeader("Cache-Control", "private, no-store");
    const goals = readUserWealthGoals(request.user);
    const cashflows = readUserManualCashflows(request.user);
    response.json({
      ok: true,
      goals,
      manualDeposits: cashflows.deposits
    });
  });

  app.put("/api/portfolio/goals", (request, response) => {
    response.setHeader("Cache-Control", "private, no-store");
    try {
      const { goals, entitlements } = writeUserWealthGoals(request.user, request.body || {});
      invalidateWealthCockpitCache(request.user);
      response.json({ ok: true, goals, entitlements });
    } catch (error) {
      response.status(400).json({ ok: false, error: "invalid_goals", message: error.message });
    }
  });

  app.post("/api/portfolio/goals", (request, response) => {
    response.setHeader("Cache-Control", "private, no-store");
    try {
      const { goals, entitlements } = writeUserWealthGoals(request.user, request.body || {});
      invalidateWealthCockpitCache(request.user);
      response.json({ ok: true, goals, entitlements });
    } catch (error) {
      response.status(400).json({ ok: false, error: "invalid_goals", message: error.message });
    }
  });

  app.get("/api/portfolio/manual-deposits", (request, response) => {
    response.setHeader("Cache-Control", "private, no-store");
    const data = readUserManualCashflows(request.user);
    response.json({ ok: true, ...data });
  });

  app.post("/api/portfolio/manual-deposits", (request, response) => {
    response.setHeader("Cache-Control", "private, no-store");
    try {
      const result = appendUserManualCashflow(request.user, request.body || {});
      invalidateWealthCockpitCache(request.user);
      response.status(201).json({ ok: true, ...result });
    } catch (error) {
      response.status(400).json({ ok: false, error: "invalid_cashflow", message: error.message });
    }
  });

  app.delete("/api/portfolio/manual-deposits/:id", (request, response) => {
    response.setHeader("Cache-Control", "private, no-store");
    const result = deleteUserManualCashflow(request.user, request.params.id);
    if (!result.deleted) {
      response.status(404).json({ ok: false, error: "cashflow_not_found" });
      return;
    }
    invalidateWealthCockpitCache(request.user);
    response.json({ ok: true, ...result });
  });

  app.get("/api/user/saved-fire-profile", (request, response) => {
    response.setHeader("Cache-Control", "private, no-store");
    const rec = readUserPreferenceRecord(request.user, "fire_profile");
    response.json({
      ok: true,
      configured: Boolean(rec?.value && Object.keys(rec.value).length),
      profile: rec?.value || {},
      updatedAt: rec?.updatedAt || ""
    });
  });

  app.put("/api/user/saved-fire-profile", (request, response) => {
    response.setHeader("Cache-Control", "private, no-store");
    const body = request.body && typeof request.body === "object" ? request.body : {};
    const saved = writeUserPreferenceRecord(request.user, "fire_profile", body);
    response.json({
      ok: true,
      configured: true,
      profile: saved.value,
      updatedAt: saved.updatedAt
    });
  });

  app.post("/api/user/saved-fire-profile", (request, response) => {
    response.setHeader("Cache-Control", "private, no-store");
    const body = request.body && typeof request.body === "object" ? request.body : {};
    const saved = writeUserPreferenceRecord(request.user, "fire_profile", body);
    response.json({
      ok: true,
      configured: true,
      profile: saved.value,
      updatedAt: saved.updatedAt
    });
  });
}
