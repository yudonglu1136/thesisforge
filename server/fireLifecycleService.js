import fs from "node:fs";
import path from "node:path";
import { fileURLToPath } from "node:url";

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const FIRE_MATRIX_PATH = path.join(__dirname, "config", "fire-45y-matrix-v3.json");

let cachedFireMatrix = null;

export function loadFireMatrixData() {
  if (cachedFireMatrix) return cachedFireMatrix;
  if (!fs.existsSync(FIRE_MATRIX_PATH)) {
    return null;
  }
  cachedFireMatrix = JSON.parse(fs.readFileSync(FIRE_MATRIX_PATH, "utf8"));
  return cachedFireMatrix;
}

function clamp(v, lo, hi) {
  return Math.max(lo, Math.min(hi, v));
}

function num(v, fallback = 0) {
  const n = Number(v);
  return Number.isFinite(n) ? n : fallback;
}

/**
 * Faithful Node port of `/Users/yudonglu/Documents/gemini/family-asset-dashboard/lifecycle_cta_engine.py`
 * V5 Lifecycle Risk-Transfer x Extreme-Valuation 3%/mo CTA Valve Engine.
 */
export function evaluateV5LifecyclePlan(input = {}, liveMarket = {}) {
  const usdcny = num(input.usdcny ?? liveMarket.usdcny, 7.12);
  const age = clamp(num(input.age, 36), 18, 85);
  const targetRetireAge = clamp(num(input.targetRetireAge, 55), age + 1, 95);
  const yearsToRetire = clamp(
    num(input.yearsToRetire, targetRetireAge - age),
    0,
    60
  );

  const equityUsd = Math.max(0, num(input.equityUsd, 280_000));
  const ctaUsd = Math.max(0, num(input.ctaUsd, 30_000));
  const tipsUsd = Math.max(0, num(input.tipsUsd, 0));
  const cashUsd = Math.max(0, num(input.cashUsd, 10_000));
  const ibkrMarginUsd = Math.max(0, num(input.ibkrMarginUsd, 0));
  const offBrokerDebtUsd = Math.max(0, num(input.offBrokerDebtUsd, 0));
  const annualSavingsUsd = Math.max(0, num(input.annualSavingsUsd, 60_000));
  const depositAmount = Math.max(0, num(input.depositAmount, 5_000));
  const depositCurrency = String(input.depositCurrency || "USD").trim().toUpperCase();
  const depositUsd = depositCurrency === "CNY" || depositCurrency === "RMB"
    ? depositAmount / usdcny
    : depositAmount;

  const grossSecUsd = equityUsd + ctaUsd + tipsUsd;
  const navIbkrUsd = Math.max(1, grossSecUsd + cashUsd - ibkrMarginUsd);
  const totalDebtUsd = ibkrMarginUsd + offBrokerDebtUsd;
  const navConsolidatedUsd = Math.max(1, navIbkrUsd - offBrokerDebtUsd);
  const levTotal = grossSecUsd / navConsolidatedUsd;
  const levIbkr = grossSecUsd / navIbkrUsd;
  const iwConsPct = (annualSavingsUsd / navConsolidatedUsd) * 100;
  const iwIbkrPct = (annualSavingsUsd / navIbkrUsd) * 100;
  const minIwPct = Math.min(iwConsPct, num(input.minIwObservedPct, iwConsPct));
  const ctaWeightPct = (ctaUsd / navConsolidatedUsd) * 100;
  const tipsWeightPct = (tipsUsd / navConsolidatedUsd) * 100;

  // Market telemetry (auto-filled from live Crisis Observatory / Macro Quality or defaults)
  const qqqPrice = num(input.qqqPrice ?? liveMarket.qqqPrice, 515);
  const qqqSma200 = num(input.qqqSma200 ?? liveMarket.qqqSma200, 480);
  const dd3yPct = num(input.dd3yPct ?? liveMarket.dd3yPct, -2.5);
  const vol1yPct = num(input.vol1yPct ?? liveMarket.vol1yPct, 21.5);
  const dfii10Pct = num(input.dfii10Pct ?? liveMarket.dfii10Pct, 2.05);
  const dfii30Pct = num(input.dfii30Pct ?? liveMarket.dfii30Pct, 2.45);
  const tnxPct = num(input.tnxPct ?? liveMarket.tnxPct, 4.45);
  const qqqCashErpPct = num(input.qqqCashErpPct ?? liveMarket.qqqCashErpPct, 1.35);
  const capeLive = num(input.capeLive ?? liveMarket.capeLive, 35.8);
  const qqqPeLive = num(input.qqqPeLive ?? liveMarket.qqqPeLive, 34.2);
  const ibkrAprPct = num(input.ibkrAprPct ?? liveMarket.ibkrAprPct, 5.8);
  const slowBearDays = Math.max(0, Math.round(num(input.slowBearDays, 0)));
  const harvestTranchesUsed = clamp(Math.round(num(input.harvestTranchesUsed, 0)), 0, 3);
  const inLockup = Boolean(input.inLockup);

  const bias200Pct = qqqSma200 > 0 ? ((qqqPrice / qqqSma200) - 1) * 100 : 0;
  const inCrash = dd3yPct <= -10.0 || qqqPrice < qqqSma200;
  const inDeepDiscount = dd3yPct <= -15.0;

  // Phase determination (V5)
  const phase2Active = Boolean(input.phase2Locked) || iwConsPct < 4.0 || yearsToRetire <= 8.0;
  const borrowLocked = phase2Active;
  const minIwFrac = minIwPct / 100;
  const v5TheoreticalLev = phase2Active
    ? 1.0
    : minIwFrac >= 0.50
      ? 2.0
      : 1.40 + clamp((minIwFrac - 0.10) / 0.40, 0, 1) * 0.60;
  const volCapActive = vol1yPct >= 24.0;
  const personalSafeLevCap = volCapActive ? 1.50 : 2.00;
  const effectiveLevCap = phase2Active ? 1.00 : Math.min(v5TheoreticalLev, personalSafeLevCap);
  const crashRepayLevThreshold = iwConsPct < 10.0 ? 1.40 : 1.50;

  // Dual-Gate Borrow Filter
  const dfii10Ok = dfii10Pct < 2.50;
  const cashErpOk = qqqCashErpPct >= 1.00;
  const dualGateOk = dfii10Ok && cashErpOk && !borrowLocked && !inCrash && !volCapActive;

  // Extreme Valuation 3%/mo CTA Valve (Phase 2)
  const ecyLive = capeLive > 0 ? (100 / capeLive) - dfii10Pct : 2.0;
  const valuationExtremeRaw = capeLive >= 32.0 || ecyLive <= 1.50 || qqqPeLive >= 35.0;
  const extremeValveActive =
    phase2Active && !inLockup && !inCrash && bias200Pct > 0 && valuationExtremeRaw;
  const ctaCapPct = phase2Active ? 35.0 : 20.0;
  const ctaGapToCapUsd = Math.max(0, (ctaCapPct / 100) * navConsolidatedUsd - ctaUsd);
  const monthlyTrimMaxUsd = extremeValveActive
    ? Math.min(
        equityUsd * 0.5,
        navConsolidatedUsd * 0.03,
        totalDebtUsd + ctaGapToCapUsd
      )
    : 0;

  // Phase 3 S9 Slow-Bear 180D 3-Shot Harvest
  const slowBearActive = dd3yPct <= -20.0;
  const slowBearUnlocked = slowBearActive && slowBearDays >= 180;
  const harvestFractions = [1 / 3, 0.5, 1.0];
  const nextHarvestFraction =
    harvestTranchesUsed < 3 ? harvestFractions[harvestTranchesUsed] : 0;
  const harvestReadyNow = slowBearUnlocked && harvestTranchesUsed < 3 && ctaUsd > 100 && !inLockup;

  // 30Y TIPS Negative-Spread Firewall
  const tipsRateGreen = dfii30Pct >= 3.00;
  const breakevenEst = Math.max(0.5, Number((tnxPct - dfii10Pct).toFixed(2)));
  const tips30NominalYtmEst = Number((dfii30Pct + breakevenEst).toFixed(2));
  const tipsCarrySpreadPct = Number((tips30NominalYtmEst - ibkrAprPct).toFixed(2));
  const tipsNegativeCarry = ibkrMarginUsd > 100 && tipsCarrySpreadPct < 0;
  const tipsBuyEligible = tipsRateGreen && !tipsNegativeCarry && tipsWeightPct < 10.0;

  // Compute concrete new-deposit allocation plan
  let allocEquityUsd = 0;
  let allocCtaUsd = 0;
  let allocTipsUsd = 0;
  let allocRepayDebtUsd = 0;
  let planHeadlineZh = "";
  let planHeadlineEn = "";
  let planReasonZh = "";
  let planReasonEn = "";

  if (harvestReadyNow) {
    allocRepayDebtUsd = Math.min(depositUsd, Math.max(0, grossSecUsd - 1.40 * navConsolidatedUsd));
    allocEquityUsd = Math.max(0, depositUsd - allocRepayDebtUsd);
    planHeadlineZh = `S9 慢熊三枪收割窗口已解锁（第 ${harvestTranchesUsed + 1}/3 枪）`;
    planHeadlineEn = `S9 Slow-Bear Harvest Unlocked (Shot ${harvestTranchesUsed + 1}/3)`;
    planReasonZh =
      `QQQ 深度回撤且满 180 天：新入金优先还高息融资至 1.40x 下方，其余 100% 买入折价核心权益（XNAS.L / QQQ），并可同步兑现 ${(nextHarvestFraction * 100).toFixed(0)}% CTA 仓位，触发 365 天防踏空锁仓。`;
    planReasonEn =
      `QQQ deep drawdown past 180 days: repay margin below 1.40x first, deploy remainder 100% into discounted core equities (XNAS.L / QQQ), and harvest ${(nextHarvestFraction * 100).toFixed(0)}% of CTA with a 365-day lockup.`;
  } else if (inCrash) {
    if (levTotal > crashRepayLevThreshold && totalDebtUsd > 0) {
      allocRepayDebtUsd = Math.min(depositUsd, totalDebtUsd);
      allocEquityUsd = Math.max(0, depositUsd - allocRepayDebtUsd);
      planHeadlineZh = "回撤降杠杆防御 · 新入金优先偿还融资";
      planHeadlineEn = "Drawdown De-Risking · Repay Margin First";
      planReasonZh =
        `大盘处于回调区且合并杠杆 ${levTotal.toFixed(2)}x 高于安全阈值 ${crashRepayLevThreshold.toFixed(2)}x，新资金优先削减融资确保零强平风险。`;
      planReasonEn =
        `Market is in drawdown while consolidated leverage (${levTotal.toFixed(2)}x) exceeds ${crashRepayLevThreshold.toFixed(2)}x threshold; repay margin first.`;
    } else {
      allocEquityUsd = depositUsd;
      planHeadlineZh = inDeepDiscount
        ? "深度折价抄底区 · 100% 买入核心权益"
        : "回调买点 · 100% 买入核心权益";
      planHeadlineEn = inDeepDiscount
        ? "Deep Discount Window · 100% Core Equities"
        : "Pullback Entry · 100% Core Equities";
      planReasonZh =
        `合并杠杆 ${levTotal.toFixed(2)}x 安全可控，暂停购买对冲品，100% 新入金低吸核心成长权益（QQQ / XNAS.L）。`;
      planReasonEn =
        `Consolidated leverage (${levTotal.toFixed(2)}x) is safe; pause hedges and deploy 100% of new deposits into discounted core equities.`;
    }
  } else if (phase2Active) {
    if (totalDebtUsd > 0) {
      allocRepayDebtUsd = Math.min(depositUsd, totalDebtUsd);
    }
    let rem = Math.max(0, depositUsd - allocRepayDebtUsd);
    if (rem > 0 && tipsBuyEligible) {
      const tipsRoom = Math.max(0, 0.10 * navConsolidatedUsd - tipsUsd);
      allocTipsUsd = Math.min(rem * 0.25, tipsRoom);
      rem -= allocTipsUsd;
    }
    if (rem > 0 && !inLockup && ctaWeightPct < ctaCapPct) {
      const ctaShare = valuationExtremeRaw ? 0.65 : 0.35;
      allocCtaUsd = Math.min(rem * ctaShare, ctaGapToCapUsd);
      rem -= allocCtaUsd;
    }
    allocEquityUsd = Math.max(0, rem);
    planHeadlineZh = extremeValveActive
      ? "Phase 2 成熟期 + 极端估值 3%/月 CTA 阀门已激活"
      : "Phase 2 成熟期 · 去杠杆与稳态扩充防线";
    planHeadlineEn = extremeValveActive
      ? "Phase 2 Maturity + Extreme-Valuation 3%/mo CTA Valve Active"
      : "Phase 2 Maturity · Debt-Free Ballast Building";
    planReasonZh = extremeValveActive
      ? `CAPE ${capeLive.toFixed(1)} / QQQ PE ${qqqPeLive.toFixed(1)} 触发极端估值阀门：新入金清债并补 CTA（DBMF / KMLM）至 35% 上限，且每月可减持最多 $${Math.round(monthlyTrimMaxUsd).toLocaleString()} 权益换入 CTA 锁定高估值红利。`
      : `距退休 ${yearsToRetire.toFixed(0)} 年或储蓄比 I/W ${iwConsPct.toFixed(1)}% < 4%：永久锁定 1.00x 无杠杆，新入金优先清债并稳步补足 CTA / TIPS 护城河。`;
    planReasonEn = extremeValveActive
      ? `CAPE ${capeLive.toFixed(1)} / QQQ PE ${qqqPeLive.toFixed(1)} triggers the extreme-valuation valve: direct deposits to debt/CTA up to 35% cap, plus optional monthly equity-to-CTA trim up to $${Math.round(monthlyTrimMaxUsd).toLocaleString()}.`
      : `${yearsToRetire.toFixed(0)} yrs to retire or I/W ${iwConsPct.toFixed(1)}% < 4%: permanently locked at 1.00x unlevered; prioritize debt clearance and CTA/TIPS ballast.`;
  } else {
    // Phase 1 Accumulation
    if (levTotal > effectiveLevCap && totalDebtUsd > 0) {
      allocRepayDebtUsd = Math.min(depositUsd, totalDebtUsd);
      allocEquityUsd = Math.max(0, depositUsd - allocRepayDebtUsd);
      planHeadlineZh = `Phase 1 积累期 · 杠杆超安全帽 (${effectiveLevCap.toFixed(2)}x) 优先降债`;
      planHeadlineEn = `Phase 1 Accumulation · Trim Leverage Below ${effectiveLevCap.toFixed(2)}x Cap`;
      planReasonZh =
        `当前合并杠杆 ${levTotal.toFixed(2)}x 超出有效安全上限 ${effectiveLevCap.toFixed(2)}x，新入金先降债再买核心权益。`;
      planReasonEn =
        `Consolidated leverage (${levTotal.toFixed(2)}x) exceeds ${effectiveLevCap.toFixed(2)}x effective cap; repay debt before adding equities.`;
    } else if (!dualGateOk && ctaWeightPct < ctaCapPct && !inLockup) {
      allocCtaUsd = Math.min(depositUsd * 0.30, ctaGapToCapUsd);
      allocEquityUsd = Math.max(0, depositUsd - allocCtaUsd);
      planHeadlineZh = "Phase 1 积累期（双门警戒）· 70% 核心权益 + 30% CTA 压舱";
      planHeadlineEn = "Phase 1 Accumulation (Dual-Gate Cautious) · 70% Core Equity + 30% CTA";
      planReasonZh =
        `10Y TIPS 实际利率 ${dfii10Pct.toFixed(2)}% 或 Cash ERP ${qqqCashErpPct.toFixed(2)}% 未满足加杠杆双门：严禁新借融资，新入金以 70% 权益 + 30% CTA（上限 20%）稳健推进。`;
      planReasonEn =
        `DFII10 (${dfii10Pct.toFixed(2)}%) or Cash ERP (${qqqCashErpPct.toFixed(2)}%) blocks new borrowing: deploy 70% into core equities and 30% into CTA (up to 20% cap).`;
    } else {
      const wantCta = ctaWeightPct < 15.0 && !inLockup ? Math.min(depositUsd * 0.20, ctaGapToCapUsd) : 0;
      allocCtaUsd = wantCta;
      allocEquityUsd = Math.max(0, depositUsd - allocCtaUsd);
      planHeadlineZh = "Phase 1 积累期（绿灯复利）· 权益为主 + 均衡 CTA 底座";
      planHeadlineEn = "Phase 1 Accumulation (Green Compounding) · Equity Core + Balanced CTA";
      planReasonZh =
        `I/W 储蓄引擎 ${iwConsPct.toFixed(1)}% 强劲、双门估值合理且杠杆安全：新入金主力增持核心成长权益（QQQ / XNAS.L），按需补足 CTA 底座至 15–20%。`;
      planReasonEn =
        `Strong I/W savings engine (${iwConsPct.toFixed(1)}%) with healthy dual-gate valuation: deploy primarily into core growth equities while maintaining 15-20% CTA ballast.`;
    }
  }

  const postNavConsUsd = navConsolidatedUsd + depositUsd;
  const postDebtUsd = Math.max(0, totalDebtUsd - allocRepayDebtUsd);
  const postGrossSecUsd = grossSecUsd + allocEquityUsd + allocCtaUsd + allocTipsUsd;
  const postLevTotal = postGrossSecUsd / Math.max(1, postNavConsUsd);

  return {
    ok: true,
    asOf: new Date().toISOString().slice(0, 10),
    strategyVersion: "v5-lifecycle-cta-valve",
    profile: {
      age,
      targetRetireAge,
      yearsToRetire,
      usdcny,
      depositInputAmount: depositAmount,
      depositCurrency,
      depositUsd: Number(depositUsd.toFixed(2))
    },
    balanceSheet: {
      equityUsd,
      ctaUsd,
      tipsUsd,
      cashUsd,
      ibkrMarginUsd,
      offBrokerDebtUsd,
      totalDebtUsd,
      navIbkrUsd: Number(navIbkrUsd.toFixed(2)),
      navConsolidatedUsd: Number(navConsolidatedUsd.toFixed(2)),
      levIbkr: Number(levIbkr.toFixed(2)),
      levTotal: Number(levTotal.toFixed(2)),
      iwConsPct: Number(iwConsPct.toFixed(2)),
      iwIbkrPct: Number(iwIbkrPct.toFixed(2)),
      ctaWeightPct: Number(ctaWeightPct.toFixed(1)),
      tipsWeightPct: Number(tipsWeightPct.toFixed(1))
    },
    market: {
      qqqPrice,
      qqqSma200,
      bias200Pct: Number(bias200Pct.toFixed(2)),
      dd3yPct,
      vol1yPct,
      dfii10Pct,
      dfii30Pct,
      tnxPct,
      qqqCashErpPct,
      capeLive,
      qqqPeLive,
      ecyLive: Number(ecyLive.toFixed(2)),
      ibkrAprPct
    },
    gates: {
      phaseCode: harvestReadyNow
        ? "PHASE_3_HARVEST"
        : phase2Active
          ? "PHASE_2_MATURITY"
          : "PHASE_1_ACCUMULATION",
      phaseLabelZh: harvestReadyNow
        ? "Phase 3 · S9 慢熊收割"
        : phase2Active
          ? "Phase 2 · 成熟锁债与 CTA 阀门"
          : "Phase 1 · 积累复利期",
      phaseLabelEn: harvestReadyNow
        ? "Phase 3 · S9 Slow-Bear Harvest"
        : phase2Active
          ? "Phase 2 · Maturity & CTA Valve"
          : "Phase 1 · Accumulation",
      phase2Active,
      borrowLocked,
      v5TheoreticalLev: Number(v5TheoreticalLev.toFixed(2)),
      personalSafeLevCap: Number(personalSafeLevCap.toFixed(2)),
      effectiveLevCap: Number(effectiveLevCap.toFixed(2)),
      volCapActive,
      inCrash,
      inDeepDiscount,
      dfii10Ok,
      cashErpOk,
      dualGateOk,
      valuationExtremeRaw,
      extremeValveActive,
      ctaCapPct,
      monthlyTrimMaxUsd: Number(monthlyTrimMaxUsd.toFixed(2)),
      slowBearActive,
      slowBearDays,
      slowBearUnlocked,
      harvestTranchesUsed,
      harvestReadyNow,
      nextHarvestFraction,
      inLockup,
      tipsRateGreen,
      tipsCarrySpreadPct,
      tipsNegativeCarry,
      tipsBuyEligible
    },
    plan: {
      headlineZh: planHeadlineZh,
      headlineEn: planHeadlineEn,
      reasonZh: planReasonZh,
      reasonEn: planReasonEn,
      allocations: {
        equityUsd: Number(allocEquityUsd.toFixed(2)),
        ctaUsd: Number(allocCtaUsd.toFixed(2)),
        tipsUsd: Number(allocTipsUsd.toFixed(2)),
        repayDebtUsd: Number(allocRepayDebtUsd.toFixed(2))
      },
      postDeposit: {
        navConsolidatedUsd: Number(postNavConsUsd.toFixed(2)),
        totalDebtUsd: Number(postDebtUsd.toFixed(2)),
        levTotal: Number(postLevTotal.toFixed(2)),
        ctaWeightPct: Number((((ctaUsd + allocCtaUsd) / Math.max(1, postNavConsUsd)) * 100).toFixed(1)),
        tipsWeightPct: Number((((tipsUsd + allocTipsUsd) / Math.max(1, postNavConsUsd)) * 100).toFixed(1))
      }
    }
  };
}
