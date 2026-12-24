import crypto from "node:crypto";
import {
  readUserPreferenceRecord,
  writeUserPreferenceRecord
} from "./userPortfolioStore.js";
import { maybeGrantFoundingMember } from "./auth/entitlements.js";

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
  return {
    configured: Boolean(
      raw &&
        (raw.annualNavTargetUsd != null ||
          raw.annualDepositTargetUsd != null ||
          raw.quickStartInitialNavUsd != null ||
          raw.targetRetirementNavUsd != null)
    ),
    annualNavTargetUsd: finiteOrNull(raw.annualNavTargetUsd, 0, 1e10),
    annualDepositTargetUsd: finiteOrNull(raw.annualDepositTargetUsd, 0, 1e9),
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
    ...(patch.annualNavTargetUsd !== undefined ? { annualNavTargetUsd: patch.annualNavTargetUsd } : {}),
    ...(patch.annualDepositTargetUsd !== undefined ? { annualDepositTargetUsd: patch.annualDepositTargetUsd } : {}),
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

export function mountPortfolioGoalsRoutes(app) {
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
      response.json({ ok: true, goals, entitlements });
    } catch (error) {
      response.status(400).json({ ok: false, error: "invalid_goals", message: error.message });
    }
  });

  app.post("/api/portfolio/goals", (request, response) => {
    response.setHeader("Cache-Control", "private, no-store");
    try {
      const { goals, entitlements } = writeUserWealthGoals(request.user, request.body || {});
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
