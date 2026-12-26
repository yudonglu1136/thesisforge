import crypto from "node:crypto";
import {
  readUserPreferenceRecord,
  writeUserPreferenceRecord
} from "./userPortfolioStore.js";
import { maybeGrantFoundingMember } from "./auth/entitlements.js";
import { evaluateV5LifecyclePlan, loadFireMatrixData } from "./fireLifecycleService.js";
import { loadCrisisObservatoryDashboardLive } from "./crisisObservatory.js";
import {
  loadUsMarketQualityDashboard,
  loadUsMarketQualityDashboardLive
} from "./usMarketQuality.js";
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

function normalizeDepositSchedule(raw) {
  if (!raw || typeof raw !== "object" || Array.isArray(raw)) return {};
  const out = {};
  const keys = Object.keys(raw).sort();
  for (const k of keys) {
    const yr = Number.parseInt(String(k).trim(), 10);
    if (!Number.isInteger(yr) || yr < 2020 || yr > 2100) continue;
    const amt = finiteOrNull(raw[k], 0, 1e9);
    if (amt !== null) out[String(yr)] = Number(amt.toFixed(0));
    if (Object.keys(out).length >= 60) break;
  }
  return out;
}

export function normalizeWealthGoals(raw = {}, updatedAt = "") {
  const annualDep = finiteOrNull(raw.annualDepositTargetUsd, 0, 1e9);
  const monthlyDep =
    finiteOrNull(raw.monthlyDepositPlanUsd, 0, 1e8) ??
    (annualDep != null && annualDep > 0 ? Number((annualDep / 12).toFixed(0)) : null);
  const depositScheduleByYear = normalizeDepositSchedule(raw.depositScheduleByYear);
  const stopYrRaw = finiteOrNull(raw.depositStopYear, 2024, 2100);
  const depositStopYear = stopYrRaw != null ? Math.round(stopYrRaw) : null;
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
    depositScheduleByYear,
    depositStopYear,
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
    ...(patch.depositScheduleByYear !== undefined
      ? { depositScheduleByYear: patch.depositScheduleByYear }
      : {}),
    ...(patch.depositStopYear !== undefined ? { depositStopYear: patch.depositStopYear } : {}),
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

function normalizeReconciliationEntry(yearNum, raw = {}) {
  const yr = Number.parseInt(String(yearNum ?? raw.year ?? ""), 10);
  if (!Number.isInteger(yr) || yr < 2000 || yr > 2100) return null;
  const startNavUsd = finiteOrNull(raw.startNavUsd, 0, 1e10) ?? 0;
  const endNavUsd = finiteOrNull(raw.endNavUsd, 0, 1e10) ?? 0;
  const plannedDepositUsd = finiteOrNull(raw.plannedDepositUsd, 0, 1e9) ?? 0;
  const actualDepositUsd = finiteOrNull(raw.actualDepositUsd, -1e9, 1e9) ?? 0;
  const expectedReturnPct = finiteOrNull(raw.expectedReturnPct, 0, 50) ?? 10.0;
  const plannedNavTargetRaw = finiteOrNull(raw.plannedNavTargetUsd, 0, 1e10);
  const plannedNavTargetUsd =
    plannedNavTargetRaw != null && plannedNavTargetRaw > 0
      ? Math.round(plannedNavTargetRaw)
      : Math.max(
          Math.round(startNavUsd + plannedDepositUsd),
          Math.round(startNavUsd * (1 + expectedReturnPct / 100) + plannedDepositUsd)
        );
  const source = ["ibkr_auto", "ibkr_snapshot", "manual"].includes(String(raw.source || ""))
    ? String(raw.source)
    : "manual";
  return {
    year: yr,
    startNavUsd: Number(startNavUsd.toFixed(2)),
    endNavUsd: Number(endNavUsd.toFixed(2)),
    plannedDepositUsd: Number(plannedDepositUsd.toFixed(2)),
    actualDepositUsd: Number(actualDepositUsd.toFixed(2)),
    expectedReturnPct: Number(expectedReturnPct.toFixed(1)),
    plannedNavTargetUsd,
    source,
    locked: Boolean(raw.locked),
    note: String(raw.note || "").trim().slice(0, 240),
    updatedAt: String(raw.updatedAt || new Date().toISOString())
  };
}

export function readUserAnnualReconciliation(user) {
  const rec = readUserPreferenceRecord(user, "annual_reconciliation");
  const rawYears = rec?.value?.years && typeof rec.value.years === "object" ? rec.value.years : {};
  const years = {};
  for (const [k, v] of Object.entries(rawYears)) {
    const clean = normalizeReconciliationEntry(k, v);
    if (clean) years[String(clean.year)] = clean;
  }
  return { years, updatedAt: rec?.updatedAt || "" };
}

export function upsertUserAnnualReconciliation(user, yearNum, patch = {}) {
  const yr = Number.parseInt(String(yearNum ?? patch.year ?? ""), 10);
  if (!Number.isInteger(yr) || yr < 2000 || yr > 2100) {
    throw new Error("Valid calendar year (2000-2100) is required.");
  }
  const current = readUserAnnualReconciliation(user);
  const prev = current.years[String(yr)] || {};
  const merged = normalizeReconciliationEntry(yr, {
    ...prev,
    ...patch,
    year: yr,
    updatedAt: new Date().toISOString()
  });
  if (!merged) throw new Error("Invalid annual reconciliation payload.");
  const nextYears = { ...current.years, [String(yr)]: merged };
  const updatedAt = new Date().toISOString();
  writeUserPreferenceRecord(user, "annual_reconciliation", {
    years: nextYears,
    updatedAt
  });
  return { item: merged, years: nextYears, updatedAt };
}

export function deleteUserAnnualReconciliation(user, yearNum) {
  const yr = Number.parseInt(String(yearNum), 10);
  const current = readUserAnnualReconciliation(user);
  if (!current.years[String(yr)]) {
    return { deleted: false, years: current.years };
  }
  const nextYears = { ...current.years };
  delete nextYears[String(yr)];
  const updatedAt = new Date().toISOString();
  writeUserPreferenceRecord(user, "annual_reconciliation", {
    years: nextYears,
    updatedAt
  });
  return { deleted: true, years: nextYears, updatedAt };
}

function enrichReconciliationRow(row, currentYearNum) {
  const start = Number(row.startNavUsd) || 0;
  const end = Number(row.endNavUsd) || 0;
  const planDep = Number(row.plannedDepositUsd) || 0;
  const actDep = Number(row.actualDepositUsd) || 0;
  const expPct = Number(row.expectedReturnPct ?? 10.0);
  const navTarget =
    Number(row.plannedNavTargetUsd) > 0
      ? Number(row.plannedNavTargetUsd)
      : Math.max(Math.round(start + planDep), Math.round(start * (1 + expPct / 100) + planDep));
  const navHitPct = navTarget > 0 ? Number(((end / navTarget) * 100).toFixed(1)) : 0;
  const navDeltaUsd = Number((end - navTarget).toFixed(2));
  const depositHitPct = planDep > 0 ? Number(((actDep / planDep) * 100).toFixed(1)) : 0;
  const depositDeltaUsd = Number((actDep - planDep).toFixed(2));
  const netProfitUsd = Number((end - start - actDep).toFixed(2));
  const avgCapital = Math.max(1, start + 0.5 * actDep);
  const approxReturnPct = start > 0 || actDep > 0 ? Number(((netProfitUsd / avgCapital) * 100).toFixed(1)) : 0;
  const endIwPct = end > 0 ? Number(((Math.max(0, actDep) / end) * 100).toFixed(1)) : 0;
  return {
    ...row,
    plannedNavTargetUsd: navTarget,
    navHitPct,
    navDeltaUsd,
    navHit: navTarget > 0 && end >= navTarget * 0.995,
    depositHitPct,
    depositDeltaUsd,
    depositHit: planDep > 0 && actDep >= planDep * 0.995,
    netProfitUsd,
    approxReturnPct,
    endIwPct,
    isCurrentYear: Number(row.year) === currentYearNum
  };
}

export function buildAnnualReconciliationSummary(rows = []) {
  const sorted = [...rows].sort((a, b) => b.year - a.year);
  let totalPlannedDep = 0;
  let totalActualDep = 0;
  let totalNetProfit = 0;
  let navHitCount = 0;
  let depHitCount = 0;
  for (const r of sorted) {
    totalPlannedDep += Number(r.plannedDepositUsd) || 0;
    totalActualDep += Number(r.actualDepositUsd) || 0;
    totalNetProfit += Number(r.netProfitUsd) || 0;
    if (r.navHit) navHitCount += 1;
    if (r.depositHit) depHitCount += 1;
  }
  return {
    years: sorted,
    summary: {
      totalYears: sorted.length,
      navHitYears: navHitCount,
      depositHitYears: depHitCount,
      totalPlannedDepositUsd: Number(totalPlannedDep.toFixed(2)),
      totalActualDepositUsd: Number(totalActualDep.toFixed(2)),
      cumulativeDepositHitPct:
        totalPlannedDep > 0 ? Number(((totalActualDep / totalPlannedDep) * 100).toFixed(1)) : 0,
      cumulativeNetProfitUsd: Number(totalNetProfit.toFixed(2))
    }
  };
}

export function computeForwardLifecyclePlan({
  currentYear,
  age,
  targetRetireAge,
  currentNavUsd,
  annualDepositPlanUsd,
  expectedAnnualReturnPct = 10.0,
  depositScheduleByYear = {},
  depositStopYear = null,
  targetRetirementNavUsd = 1_500_000,
  currentLev = 1.0,
  ctaWeightPct = 0,
  tipsWeightPct = 0
} = {}) {
  const curYr = Number.isInteger(Number(currentYear)) ? Number(currentYear) : new Date().getUTCFullYear();
  const curAge = Math.max(18, Math.round(Number(age) || 36));
  const retAge = Math.max(curAge + 1, Math.round(Number(targetRetireAge) || curAge + 15));
  const yrs = Math.max(1, Math.min(50, retAge - curAge));
  const startNav = Math.max(0, Number(currentNavUsd) || 0);
  const thisYearDep = Math.max(0, Number(annualDepositPlanUsd) || 0);
  const expPct = Math.max(0, Math.min(50, Number.isFinite(Number(expectedAnnualReturnPct)) ? Number(expectedAnnualReturnPct) : 10.0));
  const expR = expPct / 100;
  const targetNav = Math.max(1000, Number(targetRetirementNavUsd) || 1_500_000);
  const sched = normalizeDepositSchedule(depositScheduleByYear);
  const stopYr = depositStopYear != null && Number.isFinite(Number(depositStopYear)) ? Math.round(Number(depositStopYear)) : null;

  const plannedDepositFor = (yOffset) => {
    const calYr = curYr + yOffset;
    if (yOffset === 0) return thisYearDep;
    if (Object.prototype.hasOwnProperty.call(sched, String(calYr))) {
      return Math.max(0, Number(sched[String(calYr)]) || 0);
    }
    if (stopYr != null && calYr >= stopYr) return 0;
    return thisYearDep;
  };

  const deposits = [];
  let hasCustomSchedule = stopYr != null && stopYr < curYr + yrs;
  for (let y = 0; y < yrs; y += 1) {
    const d = plannedDepositFor(y);
    deposits.push(d);
    if (y > 0 && Math.abs(d - thisYearDep) > 1) hasCustomSchedule = true;
  }

  // Exact backward time-weighted present-value glidepath from target retirement NAV:
  // W_{N-1}^* = T;  W_y^* = (W_{y+1}^* - D_{y+1} * sqrt(1 + r)) / (1 + r)
  // Using mid-year time-weighted factor sqrt(1 + r) for periodic investing within each year.
  const twExp = Math.sqrt(1 + expR);
  const requiredEndNavByRow = new Array(yrs).fill(0);
  requiredEndNavByRow[yrs - 1] = targetNav;
  for (let y = yrs - 2; y >= 0; y -= 1) {
    requiredEndNavByRow[y] = (requiredEndNavByRow[y + 1] - deposits[y + 1] * twExp) / (1 + expR);
  }
  const rawThisYearNavTargetUsd = requiredEndNavByRow[0];
  const thisYearNavTargetUsd = Math.max(0, Math.round(rawThisYearNavTargetUsd));
  const futureDepositsCoverTarget = rawThisYearNavTargetUsd <= 0;
  const nextYearNavTargetUsd = yrs >= 2 ? Math.max(0, Math.round(requiredEndNavByRow[1])) : Math.round(targetNav);
  const futureDepositsTotalUsd = deposits.slice(1).reduce((s, v) => s + v, 0);

  // Exact schedule-aware required CAGR from TODAY's live NAV across remaining future years (1:1 mathematical dual of W_0^*!)
  // Theorem: curr >= W_0^*(r_exp)  <=>  requiredCagr <= r_exp
  const fvAt = (r) => {
    const twR = Math.sqrt(1 + r);
    let w = startNav;
    if (yrs <= 1) return w * (1 + r) + deposits[0] * twR;
    for (let y = 1; y < yrs; y += 1) {
      w = w * (1 + r) + deposits[y] * twR;
    }
    return w;
  };
  let reqR = 0;
  if (startNav >= targetNav || fvAt(0) >= targetNav) {
    reqR = 0;
  } else if (fvAt(0.35) <= targetNav) {
    reqR = 0.35;
  } else {
    let lo = 0;
    let hi = 0.35;
    for (let i = 0; i < 36; i += 1) {
      const mid = (lo + hi) / 2;
      if (fvAt(mid) >= targetNav) hi = mid;
      else lo = mid;
    }
    reqR = hi;
  }

  const rows = [];
  let runningNav = startNav;
  let firstStopYear = null;
  let firstCutoffDropYear = null;
  let firstTransitionYear = null;
  let firstPhase2Year = null;
  let firstPhase2Reason = null;

  for (let y = 0; y < yrs; y += 1) {
    const calYr = curYr + y;
    const yrAge = curAge + y;
    const dep = deposits[y];
    const nextDep = y + 1 < yrs ? deposits[y + 1] : 0;
    const yrStartNav = runningNav;
    // Row 0 represents current year-end snapshot from live NAV; future rows compound with time-weighted deposits
    const yrEndNav = y === 0 ? startNav : Math.max(0, yrStartNav * (1 + expR) + dep * twExp);
    const reqEndNav = Math.max(0, Math.round(requiredEndNavByRow[y]));
    const iwThisYrPct = yrStartNav > 0 ? (dep / yrStartNav) * 100 : dep > 0 ? 100 : 0;
    const forwardIwPct = yrEndNav > 0 ? (nextDep / yrEndNav) * 100 : 0;
    const yrsRemainingAfter = Math.max(0, yrs - (y + 1));

    if (y > 0 && dep <= 0 && firstStopYear === null && thisYearDep > 0) {
      firstStopYear = calYr;
    }
    if (y > 0 && thisYearDep > 0 && dep <= thisYearDep * 0.5 && firstCutoffDropYear === null) {
      firstCutoffDropYear = calYr;
    }

    const isPhase2Next =
      (y + 1 < yrs && (nextDep <= 0 || forwardIwPct < 4.0 || yrsRemainingAfter <= 8)) ||
      (y === 0 && (iwThisYrPct < 4.0 || yrs <= 8));
    const isTransitionNext = !isPhase2Next && forwardIwPct < 8.0;

    if (isTransitionNext && firstTransitionYear === null) {
      firstTransitionYear = calYr + 1;
    }
    if (isPhase2Next && firstPhase2Year === null) {
      firstPhase2Year = y === 0 && (iwThisYrPct < 4.0 || yrs <= 8) ? calYr : calYr + 1;
      if (nextDep <= 0 && y + 1 < yrs) firstPhase2Reason = "stop_deposit";
      else if (forwardIwPct < 4.0 || (y === 0 && iwThisYrPct < 4.0)) firstPhase2Reason = "iw_below_4";
      else firstPhase2Reason = "retire_window_8y";
    }

    let phase = "phase1";
    let actionZh = "Phase 1 · 积累期";
    let actionEn = "Phase 1 · Accumulate";
    if (isPhase2Next) {
      phase = "phase2";
      actionZh = nextDep <= 0 && y + 1 < yrs ? "停投锁无杠杆 · 上盾" : "Phase 2 · 锁无杠杆上盾";
      actionEn = nextDep <= 0 && y + 1 < yrs ? "Post-Stop · 1.0x + Shield" : "Phase 2 · 1.0x + Shield";
    } else if (isTransitionNext) {
      phase = "transition";
      actionZh = "降杠杆过渡 · 建盾";
      actionEn = "Taper Leverage · Build Shield";
    }

    rows.push({
      year: calYr,
      age: yrAge,
      plannedDepositUsd: Number(dep.toFixed(0)),
      projectedStartNavUsd: Number(yrStartNav.toFixed(0)),
      projectedEndNavUsd: Number(yrEndNav.toFixed(0)),
      requiredEndNavUsd: reqEndNav,
      iwPct: Number(iwThisYrPct.toFixed(1)),
      forwardIwPct: Number(forwardIwPct.toFixed(1)),
      phase,
      actionZh,
      actionEn
    });
    runningNav = yrEndNav;
  }

  const effectivePhase2Year = firstPhase2Year ?? curYr + yrs;
  const yearsUntilPhase2 = Math.max(0, effectivePhase2Year - curYr);
  const deleverageStartYear = Math.max(curYr, effectivePhase2Year - 2);
  const shieldBuildStartYear = Math.max(curYr, effectivePhase2Year - 1);
  const phase2Age = curAge + (effectivePhase2Year - curYr);
  const totalPlannedDepositsUsd = deposits.reduce((s, v) => s + v, 0);
  const activeDepositYears = deposits.filter((v) => v > 0).length;

  let urgency = "on_track";
  let headlineZh = `造血护航期充裕 · 预计 ${effectivePhase2Year} 年（${phase2Age} 岁）切入 Phase 2`;
  let headlineEn = `Healthy Runway · Phase 2 Transition Projected in ${effectivePhase2Year} (Age ${phase2Age})`;
  let leverageAdviceZh = `未来 ${yearsUntilPhase2} 年仍有稳定入金缓冲，可按 V5 安全帽运行；建议自 ${deleverageStartYear} 年起逐步收敛杠杆至 1.00x。`;
  let leverageAdviceEn = `Cashflow runway spans ${yearsUntilPhase2} yrs; begin tapering leverage toward 1.00x in ${deleverageStartYear}.`;
  let shieldAdviceZh = `建议在 ${shieldBuildStartYear} 年前逐步将 CTA 补足至 15%–20%、逢高锁定 10%–12.5% 美债 TIPS 护盾。`;
  let shieldAdviceEn = `Ramp CTA to 15%–20% and lock 10%–12.5% TIPS ballast ahead of ${shieldBuildStartYear}.`;

  const triggerLabelZh =
    firstPhase2Reason === "stop_deposit"
      ? `${effectivePhase2Year} 年起计划停投（I/W 归零）`
      : firstPhase2Reason === "iw_below_4"
        ? `${effectivePhase2Year} 年预期 I/W 降至 4% 以下`
        : `${effectivePhase2Year} 年进入距退休 ≤ 8 年保护期`;
  const triggerLabelEn =
    firstPhase2Reason === "stop_deposit"
      ? `deposits stop in ${effectivePhase2Year} (I/W drops to 0%)`
      : firstPhase2Reason === "iw_below_4"
        ? `projected I/W crosses below 4% in ${effectivePhase2Year}`
        : `within 8 yrs of retirement in ${effectivePhase2Year}`;

  if (yearsUntilPhase2 <= 1) {
    urgency = "urgent";
    headlineZh = `提前降杠杆与上盾预警：${triggerLabelZh}`;
    headlineEn = `Early Deleverage & Shield Alert: ${triggerLabelEn}`;
    leverageAdviceZh =
      currentLev > 1.02
        ? `你当前合并杠杆 ${currentLev.toFixed(2)}x，但 ${triggerLabelZh} 后将失去新入金缓冲：建议立即停止新增融资，今年起优先还债压回 1.00x。`
        : `因 ${triggerLabelZh}，请提前锁定 1.00x 无杠杆安全态，严禁在停投前窗口加杠杆。`;
    shieldAdviceZh =
      ctaWeightPct < 15 || tipsWeightPct < 8
        ? `当前 CTA ${ctaWeightPct.toFixed(1)}% / TIPS ${tipsWeightPct.toFixed(1)}% 偏薄：趁今年最后高现金流窗口，优先将新入金与止盈配向 CTA（目标 15%–20%）与 TIPS（目标 10%–12.5%）。`
        : `当前护盾仓位已初步成型（CTA ${ctaWeightPct.toFixed(1)}% / TIPS ${tipsWeightPct.toFixed(1)}%），保持稳态防守即可。`;
    leverageAdviceEn =
      currentLev > 1.02
        ? `Leverage is ${currentLev.toFixed(2)}x while ${triggerLabelEn}: stop new borrowing now and deleverage to 1.00x.`
        : `Lock 1.00x unlevered posture ahead of ${effectivePhase2Year}; zero new margin.`;
    shieldAdviceEn =
      ctaWeightPct < 15 || tipsWeightPct < 8
        ? `CTA (${ctaWeightPct.toFixed(1)}%) / TIPS (${tipsWeightPct.toFixed(1)}%) are light: use final inflow window to build 15%–20% CTA & 10%–12.5% TIPS.`
        : `Shield ballast is solid (CTA ${ctaWeightPct.toFixed(1)}% / TIPS ${tipsWeightPct.toFixed(1)}%); maintain defensive posture.`;
  } else if (yearsUntilPhase2 <= 3) {
    urgency = "prepare";
    headlineZh = `近 3 年 I/W 切换窗口：${triggerLabelZh}`;
    headlineEn = `3-Year I/W Transition Window: ${triggerLabelEn}`;
    leverageAdviceZh = `距 ${effectivePhase2Year} 年（${phase2Age} 岁）仅剩 ${yearsUntilPhase2} 年，建议从 ${deleverageStartYear} 年开始逐步去杠杆，严控融资在 1.15x 以内并于 ${effectivePhase2Year} 年前归零。`;
    shieldAdviceZh = `建议用未来 ${yearsUntilPhase2} 年的剩余入金窗口，分批将 CTA 提至 15%–20%、TIPS 提至 10%–12.5%，确保进入停投/低 I/W 期时不靠割肉股票过冬。`;
    leverageAdviceEn = `Only ${yearsUntilPhase2} yrs until ${effectivePhase2Year} (Age ${phase2Age}): begin tapering leverage in ${deleverageStartYear} toward 1.00x.`;
    shieldAdviceEn = `Use the remaining ${yearsUntilPhase2}-yr deposit runway to build 15%–20% CTA and 10%–12.5% TIPS before inflows drop.`;
  }

  return {
    hasCustomSchedule,
    depositStopYear: stopYr ?? firstStopYear,
    activeDepositYears,
    totalDepositYears: yrs,
    totalPlannedDepositsUsd: Number(totalPlannedDepositsUsd.toFixed(0)),
    futureDepositsTotalUsd: Number(futureDepositsTotalUsd.toFixed(0)),
    rawThisYearNavTargetUsd: Number(rawThisYearNavTargetUsd.toFixed(0)),
    thisYearNavTargetUsd,
    nextYearNavTargetUsd,
    futureDepositsCoverTarget,
    projectedRetireNavUsd: Number(runningNav.toFixed(0)),
    scheduleRequiredCagrPct: Number((reqR * 100).toFixed(1)),
    firstStopYear,
    firstCutoffDropYear,
    firstTransitionYear,
    firstPhase2Year: effectivePhase2Year,
    phase2Age,
    yearsUntilPhase2,
    deleverageStartYear,
    shieldBuildStartYear,
    advisory: {
      urgency,
      reason: firstPhase2Reason || "retire_window_8y",
      headlineZh,
      headlineEn,
      leverageAdviceZh,
      leverageAdviceEn,
      shieldAdviceZh,
      shieldAdviceEn
    },
    rows
  };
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
  expectedAnnualReturnPct = 10.0,
  forwardLifecycle = null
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

  const expectedPct = Number.isFinite(Number(expectedAnnualReturnPct))
    ? Math.max(0, Math.min(50, Number(expectedAnnualReturnPct)))
    : 10.0;
  const expectedR = expectedPct / 100;

  const fwd =
    forwardLifecycle ||
    computeForwardLifecyclePlan({
      currentYear: refDate.getUTCFullYear(),
      age: 36,
      targetRetireAge: 36 + yrs,
      currentNavUsd: curr > 0 ? curr : start,
      annualDepositPlanUsd: dep,
      expectedAnnualReturnPct: expectedPct,
      targetRetirementNavUsd: target
    });

  // Backward present-value retirement glidepath: required year-end NAV so future time-weighted deposits + expected return hit T on time
  const rawThisYearNavTargetUsd = Number(fwd.rawThisYearNavTargetUsd ?? 0);
  const thisYearNavTargetUsd = Math.max(0, Math.round(Number(fwd.thisYearNavTargetUsd ?? 0)));
  const futureDepositsCoverTarget = Boolean(fwd.futureDepositsCoverTarget);
  const next12mNavTargetUsd = Math.max(0, Math.round(Number(fwd.nextYearNavTargetUsd ?? target)));

  const thisYearNavProgressPct = futureDepositsCoverTarget
    ? 100.0
    : thisYearNavTargetUsd > 0
      ? Number(((curr / thisYearNavTargetUsd) * 100).toFixed(1))
      : 100.0;
  const thisYearNavDeltaUsd = Number((curr - rawThisYearNavTargetUsd).toFixed(2));
  const tw = Math.sqrt(1 + expectedR);
  const thisYearStartReqUsd = Math.max(0, (rawThisYearNavTargetUsd - dep * tw) / (1 + expectedR));
  const paceNavTodayUsd = Number(
    Math.max(0, thisYearStartReqUsd + (thisYearNavTargetUsd - thisYearStartReqUsd) * (yearElapsedPct / 100)).toFixed(2)
  );
  const thisYearNavOnTrack = futureDepositsCoverTarget || curr >= paceNavTodayUsd * 0.985;

  return {
    ytdStartNavUsd: Number(start.toFixed(2)),
    rawThisYearNavTargetUsd: Number(rawThisYearNavTargetUsd.toFixed(2)),
    thisYearNavTargetUsd,
    futureDepositsCoverTarget,
    next12mNavTargetUsd,
    thisYearNavProgressPct,
    thisYearNavDeltaUsd,
    paceNavTodayUsd,
    thisYearNavOnTrack,
    yearElapsedPct,
    requiredCagrPct: Number(fwd.scheduleRequiredCagrPct ?? 0),
    expectedAnnualReturnPct: Number(expectedPct.toFixed(1)),
    glidepathCagrPct: Number(expectedPct.toFixed(1))
  };
}

export async function buildWealthCockpitPayload({ user, loadPortfolioDashboard = null } = {}) {
  const asOf = new Date().toISOString().slice(0, 10);
  const goals = readUserWealthGoals(user);
  const cashflows = readUserManualCashflows(user);

  const [portfolioRaw, crisis, dbmf, macro] = await Promise.all([
    typeof loadPortfolioDashboard === "function"
      ? Promise.resolve(loadPortfolioDashboard({ user, includeAnalytics: false })).catch(() => null)
      : Promise.resolve(null),
    loadCrisisObservatoryDashboardLive({ asOf }).catch(() => null),
    loadDbmfKmlmDaily().catch(() => null),
    loadUsMarketQualityDashboardLive().catch(() => loadUsMarketQualityDashboard())
  ]);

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

  const currentYearNum = Number.parseInt(currentYear, 10) || new Date().getUTCFullYear();
  const forwardLifecycle = computeForwardLifecyclePlan({
    currentYear: currentYearNum,
    age,
    targetRetireAge,
    currentNavUsd: navConsUsd,
    annualDepositPlanUsd,
    expectedAnnualReturnPct: goals.expectedAnnualReturnPct,
    depositScheduleByYear: goals.depositScheduleByYear,
    depositStopYear: goals.depositStopYear,
    targetRetirementNavUsd,
    currentLev,
    ctaWeightPct: v5.balanceSheet.ctaWeightPct,
    tipsWeightPct: v5.balanceSheet.tipsWeightPct
  });
  const annualGlide = computeAnnualNavGlidepath({
    startNavUsd: ytdStartNavUsd,
    currentNavUsd: navConsUsd,
    annualDepositUsd: annualDepositPlanUsd,
    targetRetirementNavUsd,
    yearsToRetire: v5.profile.yearsToRetire,
    asOfIso: asOf,
    expectedAnnualReturnPct: goals.expectedAnnualReturnPct,
    forwardLifecycle
  });
  const effectiveRequiredCagrPct = annualGlide.requiredCagrPct;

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

  // Fold forward I/W cliff / stop-deposit early warning into live Leverage & Shield directives
  if (forwardLifecycle.advisory.urgency === "urgent") {
    if (levAction === "INCREASE_OK") {
      levAction = "HOLD";
      levTone = "amber";
      levHeadlineZh = "提前停借 · 即将进入停投/低 I/W 期";
      levHeadlineEn = "Pause New Borrowing · Pre-Cutoff Window";
    }
    levDetailZh = `${levDetailZh} ${forwardLifecycle.advisory.leverageAdviceZh}`;
    levDetailEn = `${levDetailEn} ${forwardLifecycle.advisory.leverageAdviceEn}`;
    if (!v5.gates.inCrash && (ctaWeightPct < 15 || tipsWeightPct < 8)) {
      shieldAction = "ACTIVATE_SHIELD";
      if (shieldTone === "mint") shieldTone = "amber";
      shieldHeadlineZh = "提前上盾 · 停投前补齐 CTA/TIPS";
      shieldHeadlineEn = "Pre-Build Shield · Ramp CTA/TIPS Now";
      shieldDetailZh = `${forwardLifecycle.advisory.shieldAdviceZh}`;
      shieldDetailEn = `${forwardLifecycle.advisory.shieldAdviceEn}`;
    } else if (ctaWeightPct < 15 || tipsWeightPct < 8) {
      shieldDetailZh = `${shieldDetailZh} ${forwardLifecycle.advisory.shieldAdviceZh}`;
      shieldDetailEn = `${shieldDetailEn} ${forwardLifecycle.advisory.shieldAdviceEn}`;
    }
  } else if (forwardLifecycle.advisory.urgency === "prepare") {
    levDetailZh = `${levDetailZh} ${forwardLifecycle.advisory.headlineZh}。`;
    levDetailEn = `${levDetailEn} ${forwardLifecycle.advisory.headlineEn}.`;
  }

  // Build & Auto-Persist Historical Annual Reconciliation Ledger (Never lose past years when IBKR window rolls!)
  const storedRec = readUserAnnualReconciliation(user);
  const reconciledMap = new Map();
  for (const [yrKey, rec] of Object.entries(storedRec.years || {})) {
    reconciledMap.set(Number(yrKey), rec);
  }

  // Extract per-year IBKR history (past completed years auto-archived once if not yet saved)
  if (navDates.length) {
    const byYearDates = new Map();
    for (const d of navDates) {
      const yNum = Number.parseInt(d.slice(0, 4), 10);
      if (!Number.isInteger(yNum)) continue;
      if (!byYearDates.has(yNum)) byYearDates.set(yNum, []);
      byYearDates.get(yNum).push(d);
    }
    const yearsAsc = [...byYearDates.keys()].sort((a, b) => a - b);
    for (const yNum of yearsAsc) {
      if (yNum >= currentYearNum) continue;
      const prevYearDates = byYearDates.get(yNum - 1) || [];
      const curDates = byYearDates.get(yNum) || [];
      if (!curDates.length) continue;
      const startV = prevYearDates.length
        ? navByDate.get(prevYearDates[prevYearDates.length - 1])
        : navByDate.get(curDates[0]);
      const endV = navByDate.get(curDates[curDates.length - 1]);
      let yrDep = 0;
      for (const [cfDate, cfAmt] of depByDate.entries()) {
        if (cfDate.startsWith(`${yNum}-`)) yrDep += cfAmt;
      }
      const existing = reconciledMap.get(yNum);
      if (!existing) {
        const autoPlanDep =
          Number(goals.depositScheduleByYear?.[String(yNum)]) ||
          (yrDep > 0 ? Math.round(yrDep) : annualDepositPlanUsd);
        const autoItem = {
          year: yNum,
          startNavUsd: Number((startV || 0).toFixed(2)),
          endNavUsd: Number((endV || 0).toFixed(2)),
          plannedDepositUsd: Number(autoPlanDep.toFixed(2)),
          actualDepositUsd: Number(yrDep.toFixed(2)),
          expectedReturnPct: Number(goals.expectedAnnualReturnPct ?? 10.0),
          source: "ibkr_auto",
          locked: false,
          note: ""
        };
        try {
          const saved = upsertUserAnnualReconciliation(user, yNum, autoItem);
          reconciledMap.set(yNum, saved.item);
        } catch {
          reconciledMap.set(yNum, normalizeReconciliationEntry(yNum, autoItem));
        }
      } else if (!existing.locked && existing.source === "ibkr_auto" && endV > 0) {
        reconciledMap.set(yNum, {
          ...existing,
          startNavUsd: existing.startNavUsd > 0 ? existing.startNavUsd : Number((startV || 0).toFixed(2)),
          endNavUsd: Number(endV.toFixed(2)),
          actualDepositUsd: Math.abs(yrDep) > 1 ? Number(yrDep.toFixed(2)) : existing.actualDepositUsd
        });
      }
    }
  }

  // Live current year YTD reconciliation row (blended with any saved note/override)
  const curExisting = reconciledMap.get(currentYearNum);
  const liveCurrentRow = normalizeReconciliationEntry(currentYearNum, {
    ...(curExisting || {}),
    year: currentYearNum,
    startNavUsd: curExisting?.locked ? curExisting.startNavUsd : ytdStartNavUsd,
    endNavUsd: curExisting?.locked ? curExisting.endNavUsd : navConsUsd,
    plannedDepositUsd: curExisting?.locked ? curExisting.plannedDepositUsd : annualDepositPlanUsd,
    actualDepositUsd: curExisting?.locked ? curExisting.actualDepositUsd : ytdDepositsUsd,
    expectedReturnPct: curExisting?.locked ? curExisting.expectedReturnPct : annualGlide.expectedAnnualReturnPct,
    plannedNavTargetUsd: curExisting?.locked ? curExisting.plannedNavTargetUsd : annualGlide.thisYearNavTargetUsd,
    source: curExisting?.locked ? curExisting.source : (hasIbkr ? "ibkr_snapshot" : "manual"),
    locked: Boolean(curExisting?.locked),
    note: curExisting?.note || ""
  });
  if (liveCurrentRow) reconciledMap.set(currentYearNum, liveCurrentRow);

  const reconciliation = buildAnnualReconciliationSummary(
    [...reconciledMap.values()].filter(Boolean).map((r) => enrichReconciliationRow(r, currentYearNum))
  );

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
      rawThisYearNavTargetUsd: annualGlide.rawThisYearNavTargetUsd,
      thisYearNavTargetUsd: annualGlide.thisYearNavTargetUsd,
      futureDepositsCoverTarget: annualGlide.futureDepositsCoverTarget,
      next12mNavTargetUsd: annualGlide.next12mNavTargetUsd,
      thisYearNavProgressPct: annualGlide.thisYearNavProgressPct,
      thisYearNavDeltaUsd: annualGlide.thisYearNavDeltaUsd,
      paceNavTodayUsd: annualGlide.paceNavTodayUsd,
      thisYearNavOnTrack: annualGlide.thisYearNavOnTrack,
      yearElapsedPct: annualGlide.yearElapsedPct,
      requiredCagrPct: effectiveRequiredCagrPct,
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
    passiveIncome,
    forwardLifecycle,
    reconciliation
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

  app.get("/api/portfolio/reconciliation", (request, response) => {
    response.setHeader("Cache-Control", "private, no-store");
    const currentYearNum = new Date().getUTCFullYear();
    const rec = readUserAnnualReconciliation(request.user);
    const enriched = Object.values(rec.years).map((r) => enrichReconciliationRow(r, currentYearNum));
    response.json({ ok: true, ...buildAnnualReconciliationSummary(enriched), updatedAt: rec.updatedAt });
  });

  app.put("/api/portfolio/reconciliation/:year", (request, response) => {
    response.setHeader("Cache-Control", "private, no-store");
    try {
      const currentYearNum = new Date().getUTCFullYear();
      const result = upsertUserAnnualReconciliation(request.user, request.params.year, request.body || {});
      invalidateWealthCockpitCache(request.user);
      const enriched = Object.values(result.years).map((r) => enrichReconciliationRow(r, currentYearNum));
      response.json({
        ok: true,
        item: enrichReconciliationRow(result.item, currentYearNum),
        ...buildAnnualReconciliationSummary(enriched),
        updatedAt: result.updatedAt
      });
    } catch (error) {
      response.status(400).json({ ok: false, error: "invalid_reconciliation", message: error.message });
    }
  });

  app.delete("/api/portfolio/reconciliation/:year", (request, response) => {
    response.setHeader("Cache-Control", "private, no-store");
    const currentYearNum = new Date().getUTCFullYear();
    const result = deleteUserAnnualReconciliation(request.user, request.params.year);
    if (!result.deleted) {
      response.status(404).json({ ok: false, error: "reconciliation_not_found" });
      return;
    }
    invalidateWealthCockpitCache(request.user);
    const enriched = Object.values(result.years).map((r) => enrichReconciliationRow(r, currentYearNum));
    response.json({ ok: true, ...buildAnnualReconciliationSummary(enriched), updatedAt: result.updatedAt });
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
