import { loadCrisisObservatoryDashboardLive } from "./crisisObservatory.js";
import { loadTailVolSurfaceLive } from "./tailVolSurface.js";
import { loadDbmfKmlmDaily } from "./dbmfKmlmDaily.js";
import { loadUsMarketQualityDashboard } from "./usMarketQuality.js";
import { buildWealthCockpitPayload } from "./portfolioGoalsRoutes.js";
import { findUserHashByEmail } from "./userPortfolioStore.js";
import { renderYtdNavChartPng, renderRetirementPlanChartPng } from "./digestChartRenderer.js";
import {
  hasDigestRunBeenSent,
  listActiveDigestSubscribers,
  recordDigestRunSent,
  summarizeDigestSubscribers
} from "./digestSubscriptions.js";

const SITE_ORIGIN = "https://www.thesisforge.tech";

function escapeHtml(s) {
  return String(s ?? "")
    .replace(/&/g, "&amp;")
    .replace(/</g, "&lt;")
    .replace(/>/g, "&gt;")
    .replace(/"/g, "&quot;");
}

function fmtUsd(v, { signed = false, compact = false } = {}) {
  const n = Number(v);
  if (!Number.isFinite(n)) return "—";
  const sign = n < 0 ? "-" : (signed && n > 0 ? "+" : "");
  const abs = Math.abs(n);
  if (compact) {
    if (abs >= 1e6) return `${sign}$${(abs / 1e6).toFixed(2)}M`;
    if (abs >= 1e4) return `${sign}$${(abs / 1e3).toFixed(abs >= 1e5 ? 0 : 1)}k`;
    if (abs >= 1e3) return `${sign}$${(abs / 1e3).toFixed(1)}k`;
    return `${sign}$${Math.round(abs).toLocaleString("en-US")}`;
  }
  if (abs >= 1e6) return `${sign}$${(abs / 1e6).toFixed(2)}M`;
  if (abs >= 1e3) return `${sign}$${Math.round(abs).toLocaleString("en-US")}`;
  return `${sign}$${Math.round(abs)}`;
}

function fmtPct(v, { signed = false, decimals = 1 } = {}) {
  const n = Number(v);
  if (!Number.isFinite(n)) return "—";
  const sign = signed && n > 0 ? "+" : "";
  return `${sign}${n.toFixed(decimals)}%`;
}

function toneHex(tone) {
  if (tone === "coral") return "#EC8C98";
  if (tone === "amber") return "#F2BC60";
  if (tone === "sky") return "#7DB8F0";
  if (tone === "lilac") return "#B8A1EA";
  return "#5CE0B5";
}

function progressBarHtml(pct, fillColor) {
  const clamped = Math.max(2, Math.min(100, Number(pct) || 0));
  return `<table width="100%" cellpadding="0" cellspacing="0" role="presentation" style="border-collapse:collapse;background:#16202e;border-radius:999px;overflow:hidden;height:6px;">
    <tr>
      <td style="width:${clamped.toFixed(1)}%;height:6px;background:${fillColor};border-radius:999px;font-size:0;line-height:0;">&nbsp;</td>
      <td style="height:6px;font-size:0;line-height:0;">&nbsp;</td>
    </tr>
  </table>`;
}

export function currentIsoWeekKey(date = new Date()) {
  const d = new Date(Date.UTC(date.getUTCFullYear(), date.getUTCMonth(), date.getUTCDate()));
  const dayNum = d.getUTCDay() || 7;
  d.setUTCDate(d.getUTCDate() + 4 - dayNum);
  const yearStart = new Date(Date.UTC(d.getUTCFullYear(), 0, 1));
  const weekNo = Math.ceil((((d - yearStart) / 86400000) + 1) / 7);
  return `${d.getUTCFullYear()}-W${String(weekNo).padStart(2, "0")}`;
}

export async function buildWeeklyDigestMarketSnapshot() {
  const asOf = new Date().toISOString().slice(0, 10);
  const [crisis, dbmf, tailSurface] = await Promise.all([
    loadCrisisObservatoryDashboardLive({ asOf }).catch(() => null),
    loadDbmfKmlmDaily().catch(() => null),
    loadTailVolSurfaceLive({ symbols: "QQQ", force: false }).catch(() => null)
  ]);
  const macro = loadUsMarketQualityDashboard();
  const ndx = macro?.scopes?.nasdaq100?.kpis || {};
  const live = crisis?.live_cockpit || {};
  const mkt = live?.market || {};
  const cmd = live?.command_center || {};
  const tp = live?.three_pillars || {};

  const slots = Number(tp?.actionable_m7g_slots ?? live?.actionable_m7g_slots ?? 0);
  const rawCrisisProb = Number(tp?.raw_crisis_prob ?? 0);
  const stressIndex = Number(tp?.live_stress_index ?? 0);
  const vix = Number(mkt?.vix ?? 0);
  const vxn = Number(mkt?.vxn ?? 0);
  const vixRatio = Number(mkt?.vix_ratio ?? 0);
  const qqqClose = Number(mkt?.qqq_close ?? 0);
  const qqqDdPct = Number(mkt?.qqq_ath_dd_pct ?? mkt?.qqq_dd252_pct ?? 0);
  const tipsYield = Number(macro?.dfii10?.valuePct ?? 0);
  const cashErp = Number(ndx?.cashErpPct ?? 0);
  const netBuyback = Number(ndx?.ttmNetBuybackPct ?? 0);
  const dbmfEq = Number(dbmf?.jointDiagnosis?.metrics?.dbmfEquityNetPct ?? 0);
  const dbmfRates = Number(dbmf?.jointDiagnosis?.metrics?.dbmfRatesNetPct ?? 0);
  const flips = (dbmf?.intelligence?.recentFlips || []).slice(0, 5);

  const pillars = Array.isArray(tp?.pillars)
    ? tp.pillars.map((p) => ({
        id: String(p.id || ""),
        titleZh: String(p.title_zh || p.id || ""),
        titleEn: String(p.title_en || p.id || ""),
        rawScore: Number(p.raw_score ?? 0),
        entryScore: Number(p.entry_score ?? 0),
        maxScore: Number(p.max_score ?? 45),
        rawLit: Boolean(p.raw_alert_lit),
        entryLit: Boolean(p.entry_lit),
        volBlocked: Boolean(p.vol_blocked)
      }))
    : [];

  const qqqSurface =
    tailSurface?.byUnderlying?.QQQ ||
    tailSurface?.perSymbol?.QQQ ||
    (Array.isArray(tailSurface?.underlyings)
      ? tailSurface.underlyings.find((u) => String(u?.symbol || "").toUpperCase() === "QQQ")
      : null);
  const topPut =
    (Array.isArray(qqqSurface?.topContracts) ? qqqSurface.topContracts[0] : null) ||
    (Array.isArray(qqqSurface?.static15OtmLadder)
      ? qqqSurface.static15OtmLadder.find((r) => r.isFirstGe125) || qqqSurface.static15OtmLadder[0]
      : null);

  return {
    asOf,
    isoWeek: currentIsoWeekKey(),
    market: {
      qqqClose: Number.isFinite(qqqClose) && qqqClose > 0 ? Number(qqqClose.toFixed(2)) : null,
      qqqDdPct: Number.isFinite(qqqDdPct) ? Number(qqqDdPct.toFixed(2)) : null,
      vix: Number.isFinite(vix) && vix > 0 ? Number(vix.toFixed(1)) : null,
      vxn: Number.isFinite(vxn) && vxn > 0 ? Number(vxn.toFixed(1)) : null,
      vixRatio: Number.isFinite(vixRatio) && vixRatio > 0 ? Number(vixRatio.toFixed(2)) : null,
      tipsYieldPct: Number.isFinite(tipsYield) ? Number(tipsYield.toFixed(2)) : null,
      cashErpPct: Number.isFinite(cashErp) ? Number(cashErp.toFixed(2)) : null,
      netBuybackPct: Number.isFinite(netBuyback) ? Number(netBuyback.toFixed(2)) : null,
      roicPct: Number.isFinite(Number(ndx?.weightedRoicPct)) ? Number(Number(ndx.weightedRoicPct).toFixed(1)) : null,
      dbmfEquityNetPct: Number.isFinite(dbmfEq) ? Number(dbmfEq.toFixed(1)) : null,
      dbmfRatesNetPct: Number.isFinite(dbmfRates) ? Number(dbmfRates.toFixed(1)) : null,
      dbmfPostureZh: String(dbmf?.jointDiagnosis?.postureZh || ""),
      dbmfPostureEn: String(dbmf?.jointDiagnosis?.postureEn || ""),
      dbmfActionZh: String(dbmf?.jointDiagnosis?.actionZh || ""),
      dbmfActionEn: String(dbmf?.jointDiagnosis?.actionEn || ""),
      stressIndex: Number.isFinite(stressIndex) ? Math.round(stressIndex) : null,
      stressLabelZh: String(tp?.live_stress_label_zh || ""),
      stressLabelEn: String(tp?.live_stress_label_en || ""),
      volGateStatus: String(tp?.vol_gate_status || ""),
      volGateReasonZh: String(tp?.vol_gate_reason_zh || ""),
      volGateReasonEn: String(tp?.vol_gate_reason_en || ""),
      commandHeadlineZh: String(cmd?.headline_zh || ""),
      commandHeadlineEn: String(cmd?.headline_en || ""),
      rawCrisisProb: Number.isFinite(rawCrisisProb) ? Math.round(rawCrisisProb) : 0,
      shieldArmed: slots >= 1 || vix >= 30,
      shieldSlots: slots,
      alwaysOnQqq: topPut
        ? {
            symbol: String(topPut.optionSymbol || ""),
            expiry: String(topPut.expiry || ""),
            dte: Number.isFinite(Number(topPut.dte)) ? Number(topPut.dte) : null,
            strike: Number.isFinite(Number(topPut.strike)) ? Number(topPut.strike) : null,
            otmPct: Number.isFinite(Number(topPut.otmPct)) ? Number(topPut.otmPct) : null,
            limitPrice: Number.isFinite(Number(topPut.ibkrLimitPrice ?? topPut.mid))
              ? Number(topPut.ibkrLimitPrice ?? topPut.mid)
              : null,
            contractCostUsd: Number.isFinite(Number(topPut.contractCostUsd))
              ? Math.round(Number(topPut.contractCostUsd))
              : null,
            costPer100SharesPct: Number.isFinite(Number(topPut.costPer100SharesPct))
              ? Number(topPut.costPer100SharesPct)
              : null,
            net50dBleedPct: Number.isFinite(Number(topPut.net50dBleedPer100SharesPct))
              ? Number(topPut.net50dBleedPer100SharesPct)
              : null,
            spreadPct: Number.isFinite(Number(topPut.spreadPct)) ? Number(topPut.spreadPct) : null,
            skewPts: Number.isFinite(Number(topPut.skewPremiumPts)) ? Number(topPut.skewPremiumPts) : null
          }
        : null,
      alwaysOnQqqLabel: topPut
        ? `QQQ ${topPut.expiry || ""} $${topPut.strike || ""}P (${topPut.dte ? `${topPut.dte}DTE · ` : ""}${topPut.contractCostUsd != null ? `$${Math.round(topPut.contractCostUsd)}/张` : ""})`
        : null
    },
    pillars,
    flips
  };
}

export function renderWeeklyDigestBundle({
  snapshot,
  personalCockpit = null,
  locale = "zh",
  unsubscribeUrl = `${SITE_ORIGIN}/`,
  chartMode = "cid"
} = {}) {
  const isEn = String(locale || "zh").toLowerCase().startsWith("en");
  const m = snapshot?.market || {};
  const pillars = Array.isArray(snapshot?.pillars) ? snapshot.pillars : [];
  const flips = Array.isArray(snapshot?.flips) ? snapshot.flips : [];
  const attachments = [];

  // Extract live personal wealth cockpit fields (exact canonical schema from portfolioGoalsRoutes.js)
  const pSum = personalCockpit?.summary || null;
  const pComp = personalCockpit?.completion || null;
  const pIw = personalCockpit?.iwStatus || null;
  const pLev = personalCockpit?.leverageSignal || null;
  const pShd = personalCockpit?.shieldSignal || null;
  const pDep = personalCockpit?.depositPlan || null;
  const pHoldings = Array.isArray(personalCockpit?.holdings) ? personalCockpit.holdings : [];
  const pPassive = personalCockpit?.passiveIncome || null;
  const pNavSeries = Array.isArray(personalCockpit?.navSeries) ? personalCockpit.navSeries : [];
  const pFwd = personalCockpit?.forwardLifecycle || null;
  const pRec = personalCockpit?.reconciliation || null;
  const navUsd = Number(pSum?.navConsolidatedUsd ?? pSum?.totalNavUsd ?? 0);
  const hasPersonal = Boolean(pSum && navUsd > 0);

  const attachChartSrc = (cid, filename, pngBuf) => {
    const b64 = pngBuf.toString("base64");
    if (chartMode === "cid") {
      attachments.push({
        filename,
        content: b64,
        content_type: "image/png",
        content_id: cid
      });
      return `cid:${cid}`;
    }
    return `data:image/png;base64,${b64}`;
  };

  // Executive header verdict
  const isLocked = m.volGateStatus === "POST_TP_LOCKOUT";
  const shieldColor = m.shieldArmed ? "#EC8C98" : (isLocked ? "#F2BC60" : "#5CE0B5");
  const shieldHeadline = m.shieldArmed
    ? (isEn ? "CRISIS SHIELD ARMED · Review Protective Put & Trim Leverage" : "危机护盾已触发 · 复核保护性 Put 与杠杆防线")
    : isLocked
      ? (isEn ? "POST-TP 6D LOCKOUT · Hold Discipline, Pause New Puts" : "止盈后 6 日冷却锁仓 · 暂不追买新 Put，按纪律持有")
      : (isEn ? "ALL CLEAR · Stay Disciplined on Core DCA" : "常态安全区 · 无需额外开危机 Put，按计划定投");

  // ── SECTION 1: PERSONAL WEALTH SCORECARD + YTD NAV CURVE & DEPOSIT BARS ─────
  let personalSectionHtml = "";
  if (hasPersonal) {
    const expRetPct = Number(pComp?.expectedAnnualReturnPct ?? 10);
    const expRetTxt = Number.isInteger(expRetPct) ? `${expRetPct}%` : `${expRetPct.toFixed(1)}%`;
    const yrTargetUsd = Number(pComp?.thisYearNavTargetUsd ?? 0);
    const yrPct = Number(pComp?.thisYearNavProgressPct ?? 0);
    const ytdStartNavUsd = Number(pComp?.ytdStartNavUsd ?? 0);
    const ytdDepUsd = Number(pSum?.ytdDepositsUsd ?? 0);
    const planDepUsd = Number(pSum?.annualDepositPlanUsd ?? 0);
    const depPct = Number(pComp?.annualDepositProgressPct ?? 0);
    const retireTargetUsd = Number(pSum?.targetRetirementNavUsd ?? 0);
    const retirePct = Number(pComp?.retirementProgressPct ?? 0);
    const fireSurvPct = pComp?.fireSurvivalAtTargetPct;
    const reqCagrPct = Number(pComp?.requiredCagrPct ?? 0);
    const yrsLeft = Number(pComp?.yearsToRetire ?? 0);
    const iwPct = Number(pIw?.iwConsPct ?? 0);
    const ytdGainUsd = ytdStartNavUsd > 0 ? navUsd - ytdStartNavUsd - ytdDepUsd : null;
    const ytdAvgCap = ytdStartNavUsd > 0 ? Math.max(1, ytdStartNavUsd + 0.5 * ytdDepUsd) : 0;
    const ytdApproxRetPct = ytdGainUsd != null && ytdAvgCap > 0 ? (ytdGainUsd / ytdAvgCap) * 100 : null;

    // Render 2x Retina PNG Chart 1 (YTD NAV Curve + Net Deposits + Annual Target + Deposit Bars)
    const ytdChartBuf = renderYtdNavChartPng({
      navSeries: pNavSeries,
      thisYearNavTargetUsd: yrTargetUsd,
      currentNavUsd: navUsd,
      ytdStartNavUsd,
      asOf: snapshot?.asOf
    });
    const ytdChartSrc = attachChartSrc("ytd_nav_chart", "ytd-nav-flow.png", ytdChartBuf);

    // Render 2x Retina PNG Chart 2 (Retirement Glidepath + Yearly Planned Deposit Schedule Bars)
    let planChartHtml = "";
    if (pFwd && Array.isArray(pFwd.rows) && pFwd.rows.length >= 2) {
      const planChartBuf = renderRetirementPlanChartPng({
        forwardLifecycle: pFwd,
        targetRetirementNavUsd: retireTargetUsd,
        expectedAnnualReturnPct: expRetPct
      });
      const planChartSrc = attachChartSrc("plan_glidepath_chart", "retirement-plan-glidepath.png", planChartBuf);
      const adv = pFwd.advisory || {};
      const advCol = adv.urgency === "urgent" ? "#EC8C98" : (adv.urgency === "prepare" ? "#F2BC60" : "#7DB8F0");
      const stopTxt = pFwd.firstStopYear
        ? (isEn ? `Stop ${pFwd.firstStopYear}` : `${pFwd.firstStopYear} 年起停投`)
        : (isEn ? "Full Horizon" : "持续投至退休");
      planChartHtml = `
      <!-- SECTION 2: RETIREMENT GLIDEPATH & YEARLY DEPOSIT SCHEDULE CHART -->
      <div style="background:#0b111a;border:1px solid #1b2636;border-radius:12px;padding:16px;margin-bottom:14px;">
        <table width="100%" cellpadding="0" cellspacing="0" role="presentation" style="margin-bottom:8px;">
          <tr>
            <td style="font-size:11px;font-weight:800;letter-spacing:0.6px;color:#edf2f7;text-transform:uppercase;">
              ${isEn ? `RETIREMENT GLIDEPATH & YEARLY DEPOSIT PLAN (${pFwd.rows[0]?.year}–${pFwd.rows.at(-1)?.year})` : `退休规划轨迹 & 分年入金规划图（${pFwd.rows[0]?.year}–${pFwd.rows.at(-1)?.year}）`}
            </td>
            <td style="text-align:right;font-size:11px;color:#F2BC60;font-weight:800;font-variant-numeric:tabular-nums;">
              ${isEn ? `Goal ${fmtUsd(retireTargetUsd, { compact: true })}` : `目标 ${fmtUsd(retireTargetUsd, { compact: true })}`}
            </td>
          </tr>
        </table>
        <div style="font-size:11px;color:#9ba9b9;margin-bottom:9px;line-height:1.5;font-variant-numeric:tabular-nums;">
          <span style="color:#5CE0B5;font-weight:700;">● ${isEn ? `Projected NAV (${expRetTxt})` : `预计复利净值 (${expRetTxt})`}</span>
          &nbsp;·&nbsp;
          <span style="color:#F2BC60;font-weight:700;">┈ ${isEn ? "Backward PV Target Line" : "按时退休反推达标线"}</span>
          &nbsp;·&nbsp;
          <span style="color:#7DB8F0;font-weight:700;">▮ ${isEn ? "Planned Yearly Deposits" : "分年计划入金柱"}</span>
        </div>
        <img src="${planChartSrc}" width="628" alt="Retirement Plan & Yearly Deposit Chart" style="display:block;width:100%;max-width:628px;height:auto;border-radius:10px;border:1px solid #182436;" />
        <!-- 4 Plan KPI Chips -->
        <table width="100%" cellpadding="0" cellspacing="0" role="presentation" style="margin-top:10px;border-collapse:separate;border-spacing:6px 0;margin-left:-6px;margin-right:-6px;">
          <tr>
            <td width="25%" style="background:#0f1722;border:1px solid #1c293a;border-radius:8px;padding:8px 9px;">
              <div style="font-size:9.5px;color:#9ba9b9;">${isEn ? "ACTIVE DEPOSITS" : "活跃入金周期"}</div>
              <div style="font-size:13px;font-weight:900;color:#5CE0B5;margin-top:2px;font-variant-numeric:tabular-nums;">${pFwd.activeDepositYears}/${pFwd.totalDepositYears}${isEn ? "y" : "年"}</div>
              <div style="font-size:10px;color:#7c8da1;margin-top:1px;font-variant-numeric:tabular-nums;">${isEn ? "Sum" : "共"} ${fmtUsd(pFwd.totalPlannedDepositsUsd, { compact: true })}</div>
            </td>
            <td width="25%" style="background:#0f1722;border:1px solid #1c293a;border-radius:8px;padding:8px 9px;">
              <div style="font-size:9.5px;color:#9ba9b9;">${isEn ? "CUTOFF SCHEDULE" : "停投锁仓节点"}</div>
              <div style="font-size:13px;font-weight:900;color:${pFwd.firstStopYear ? "#EC8C98" : "#7DB8F0"};margin-top:2px;">${stopTxt}</div>
              <div style="font-size:10px;color:#7c8da1;margin-top:1px;">${isEn ? `Phase 2: ${pFwd.firstPhase2Year}` : `Phase 2: ${pFwd.firstPhase2Year}年`}</div>
            </td>
            <td width="25%" style="background:#0f1722;border:1px solid #1c293a;border-radius:8px;padding:8px 9px;">
              <div style="font-size:9.5px;color:#9ba9b9;">${isEn ? "DELEVERAGE / SHIELD" : "提前降杠杆 / 上盾"}</div>
              <div style="font-size:13px;font-weight:900;color:#F2BC60;margin-top:2px;font-variant-numeric:tabular-nums;">${pFwd.deleverageStartYear} / ${pFwd.shieldBuildStartYear}</div>
              <div style="font-size:10px;color:#7c8da1;margin-top:1px;">${isEn ? `Age ${pFwd.phase2Age} lock` : `${pFwd.phase2Age}岁锁无杠杆`}</div>
            </td>
            <td width="25%" style="background:#0f1722;border:1px solid #1c293a;border-radius:8px;padding:8px 9px;">
              <div style="font-size:9.5px;color:#9ba9b9;">${isEn ? "REQ. CAGR" : "路径所需年化"}</div>
              <div style="font-size:13px;font-weight:900;color:${reqCagrPct <= expRetPct ? "#5CE0B5" : "#EC8C98"};margin-top:2px;font-variant-numeric:tabular-nums;">${reqCagrPct.toFixed(1)}%/${isEn ? "yr" : "年"}</div>
              <div style="font-size:10px;color:#7c8da1;margin-top:1px;">${isEn ? `Proj ${fmtUsd(pFwd.projectedRetireNavUsd, { compact: true })}` : `预计 ${fmtUsd(pFwd.projectedRetireNavUsd, { compact: true })}`}</div>
            </td>
          </tr>
        </table>
        ${adv.headlineZh ? `
        <div style="margin-top:10px;padding:9px 11px;background:rgba(255,255,255,0.025);border:1px solid ${advCol};border-radius:9px;">
          <div style="font-size:11px;font-weight:800;color:${advCol};">${escapeHtml(isEn ? adv.headlineEn : adv.headlineZh)}</div>
          <div style="font-size:11px;color:#cbd5e1;margin-top:4px;line-height:1.45;">
            ${escapeHtml(isEn ? adv.leverageAdviceEn : adv.leverageAdviceZh)}
            ${escapeHtml(isEn ? ` ${adv.shieldAdviceEn}` : ` ${adv.shieldAdviceZh}`)}
          </div>
        </div>` : ""}
      </div>`;
    }

    // Annual Reconciliation History Table (2026 YTD + 2025 Locked Archive + Prior Years)
    const recYears = Array.isArray(pRec?.years) ? pRec.years : [];
    const recSum = pRec?.summary || null;
    const reconciliationHtml = recYears.length
      ? `
      <!-- SECTION 3: HISTORICAL ANNUAL RECONCILIATION LEDGER -->
      <div style="background:#0b111a;border:1px solid #1b2636;border-radius:12px;padding:15px 16px;margin-bottom:14px;">
        <table width="100%" cellpadding="0" cellspacing="0" role="presentation" style="margin-bottom:8px;">
          <tr>
            <td style="font-size:11px;font-weight:800;letter-spacing:0.6px;color:#edf2f7;text-transform:uppercase;">
              ${isEn ? `ANNUAL RECONCILIATION (${recYears.length} YRS)` : `往期年度对账档案（已存档 ${recYears.length} 年）`}
            </td>
            <td style="text-align:right;font-size:11px;color:#5CE0B5;font-weight:700;font-variant-numeric:tabular-nums;">
              ${recSum ? (isEn ? `Hit ${recSum.navHitYears}/${recSum.totalYears} · Gain ${fmtUsd(recSum.cumulativeNetProfitUsd, { compact: true, signed: true })}` : `达标 ${recSum.navHitYears}/${recSum.totalYears} 年 · 累计净赚 ${fmtUsd(recSum.cumulativeNetProfitUsd, { compact: true, signed: true })}`) : ""}
            </td>
          </tr>
        </table>
        <table width="100%" cellpadding="0" cellspacing="0" role="presentation" style="border-collapse:collapse;">
          <tr style="border-bottom:1px solid #1c293a;">
            <th align="left" style="padding:5px 0;font-size:10px;color:#7c8da1;font-weight:700;">${isEn ? "YEAR" : "年度"}</th>
            <th align="right" style="padding:5px 4px;font-size:10px;color:#7c8da1;font-weight:700;">${isEn ? "START → END" : "年初 → 年末"}</th>
            <th align="right" style="padding:5px 4px;font-size:10px;color:#7c8da1;font-weight:700;">${isEn ? "NAV LINE" : "达标线"}</th>
            <th align="right" style="padding:5px 4px;font-size:10px;color:#7c8da1;font-weight:700;">${isEn ? "DEPOSIT" : "实盘/计划入金"}</th>
            <th align="right" style="padding:5px 0;font-size:10px;color:#7c8da1;font-weight:700;">${isEn ? "GAIN" : "净赚"}</th>
          </tr>
          ${recYears
            .slice(0, 5)
            .map((yr) => {
              const hitCol = yr.navHit ? "#5CE0B5" : "#F2BC60";
              const gCol = Number(yr.netProfitUsd || 0) >= 0 ? "#5CE0B5" : "#EC8C98";
              const tag = yr.isCurrentYear
                ? (isEn ? "YTD" : "本年")
                : (yr.locked ? (isEn ? "LOCKED" : "已锁定") : "IBKR");
              return `
              <tr style="border-bottom:1px solid #16202e;">
                <td style="padding:7px 0;font-size:12px;color:#edf2f7;font-weight:800;font-variant-numeric:tabular-nums;">
                  ${yr.year} <span style="font-size:9.5px;color:#7DB8F0;font-weight:700;">${tag}</span>
                </td>
                <td align="right" style="padding:7px 4px;font-size:11.5px;color:#cbd5e1;font-variant-numeric:tabular-nums;">
                  ${fmtUsd(yr.startNavUsd, { compact: true })} → <strong style="color:#edf2f7;">${fmtUsd(yr.endNavUsd, { compact: true })}</strong>
                </td>
                <td align="right" style="padding:7px 4px;font-size:11.5px;color:${hitCol};font-weight:800;font-variant-numeric:tabular-nums;">
                  ${fmtUsd(yr.plannedNavTargetUsd, { compact: true })} (${Number(yr.navHitPct || 0).toFixed(0)}%)
                </td>
                <td align="right" style="padding:7px 4px;font-size:11.5px;color:#7DB8F0;font-variant-numeric:tabular-nums;">
                  ${fmtUsd(yr.actualDepositUsd, { compact: true })} / ${fmtUsd(yr.plannedDepositUsd, { compact: true })}
                </td>
                <td align="right" style="padding:7px 0;font-size:11.5px;color:${gCol};font-weight:800;font-variant-numeric:tabular-nums;">
                  ${fmtUsd(yr.netProfitUsd, { compact: true, signed: true })}
                </td>
              </tr>`;
            })
            .join("")}
        </table>
      </div>`
      : "";

    const levColor = toneHex(pLev?.tone || "mint");
    const shdColor = toneHex(pShd?.tone || "mint");
    const passiveTotal = pPassive && pPassive.totalConfirmed != null ? Number(pPassive.totalConfirmed) : null;
    const passiveYield = passiveTotal != null && navUsd > 0 ? (passiveTotal / navUsd) * 100 : null;
    const divGross = Number(pPassive?.dividends?.grossAmount ?? 0);
    const bondInt = Number(pPassive?.bondInterest?.amount ?? 0);
    const optNet = Number(pPassive?.options?.amount ?? 0);

    // Consolidated holdings table (top 8 or all if <= 10)
    const slicePalette = ["#7C4DFF", "#5CE0B5", "#7DB8F0", "#B8A1EA", "#F2BC60", "#EC8C98", "#38BDF8", "#34D399"];
    const posHoldings = pHoldings.filter((h) => Number(h?.marketValueUsd || 0) > 0);
    const holdingsTotalVal = posHoldings.reduce((s, h) => s + Number(h.marketValueUsd || 0), 0);
    const holdingsRowsHtml = posHoldings
      .slice(0, 10)
      .map((h, idx) => {
        const val = Number(h.marketValueUsd || 0);
        const wPct = holdingsTotalVal > 0 ? (val / holdingsTotalVal) * 100 : Number(h.weightPct || 0);
        const unrPct = h.unrealizedPct != null ? Number(h.unrealizedPct) : null;
        const unrColor = unrPct == null ? "#9ba9b9" : (unrPct >= 0 ? "#5CE0B5" : "#EC8C98");
        const dotColor = slicePalette[idx % slicePalette.length];
        const multiBadge = Number(h.accountCount || 1) > 1
          ? `<span style="display:inline-block;margin-left:5px;padding:1px 5px;border-radius:4px;background:#162231;color:#7DB8F0;font-size:9.5px;font-weight:700;">${h.accountCount}${isEn ? " accts" : "账户"}</span>`
          : "";
        return `
          <tr>
            <td style="padding:8px 6px;border-bottom:1px solid #16202e;vertical-align:middle;">
              <span style="display:inline-block;width:7px;height:7px;border-radius:99px;background:${dotColor};margin-right:6px;vertical-align:middle;"></span>
              <strong style="color:#edf2f7;font-size:12.5px;">${escapeHtml(h.ticker || "")}</strong>${multiBadge}
              <div style="color:#7c8da1;font-size:10.5px;margin-top:2px;max-width:210px;overflow:hidden;text-overflow:ellipsis;white-space:nowrap;">${escapeHtml(h.name || "")}</div>
            </td>
            <td style="padding:8px 6px;border-bottom:1px solid #16202e;vertical-align:middle;width:68px;">
              ${progressBarHtml(wPct, dotColor)}
            </td>
            <td style="padding:8px 6px;border-bottom:1px solid #16202e;text-align:right;color:#edf2f7;font-size:12.5px;font-weight:700;font-variant-numeric:tabular-nums;white-space:nowrap;">
              ${fmtUsd(val, { compact: true })}
              <div style="color:#9ba9b9;font-size:10.5px;font-weight:600;">${wPct.toFixed(1)}%</div>
            </td>
            <td style="padding:8px 6px;border-bottom:1px solid #16202e;text-align:right;color:${unrColor};font-size:12px;font-weight:700;font-variant-numeric:tabular-nums;white-space:nowrap;">
              ${unrPct != null ? fmtPct(unrPct, { signed: true, decimals: 1 }) : "—"}
            </td>
          </tr>`;
      })
      .join("");

    // V5 next deposit allocation plan
    const depAlloc = pDep?.allocations || {};
    const nextDepAmt = Number(pDep?.nextDepositUsd || 0);
    const depSplits = [
      { label: isEn ? "Core Equity (QQQ/XNAS)" : "核心权益 (QQQ/XNAS)", amt: Number(depAlloc.equityUsd || 0), color: "#5CE0B5" },
      { label: isEn ? "Trend Hedge (DBMF/KMLM)" : "趋势对冲 CTA", amt: Number(depAlloc.ctaUsd || 0), color: "#7DB8F0" },
      { label: isEn ? "30Y US TIPS" : "抗通胀美债 TIPS", amt: Number(depAlloc.tipsUsd || 0), color: "#F2BC60" },
      { label: isEn ? "Repay Debt / Margin" : "优先降杠杆还债", amt: Number(depAlloc.repayDebtUsd || 0), color: "#EC8C98" }
    ].filter((x) => x.amt > 0);

    const depPlanHtml = nextDepAmt > 0 && depSplits.length
      ? `
        <div style="background:#0b111a;border:1px solid #1b2636;border-radius:12px;padding:15px 16px;margin-bottom:14px;">
          <table width="100%" cellpadding="0" cellspacing="0" role="presentation">
            <tr>
              <td style="font-size:11px;font-weight:800;letter-spacing:0.6px;color:#7DB8F0;text-transform:uppercase;">
                ${isEn ? "NEXT DEPOSIT V5 ALLOCATION PLAN" : "下笔新入金 · V5 生命周期分流指令"}
              </td>
              <td style="text-align:right;font-size:12px;font-weight:800;color:#edf2f7;font-variant-numeric:tabular-nums;">
                ${fmtUsd(nextDepAmt)}
              </td>
            </tr>
          </table>
          <div style="font-size:13.5px;font-weight:800;color:#edf2f7;margin-top:6px;">
            ${escapeHtml(isEn ? (pDep?.headlineEn || "") : (pDep?.headlineZh || ""))}
          </div>
          <div style="font-size:12px;color:#9ba9b9;line-height:1.5;margin-top:4px;">
            ${escapeHtml(isEn ? (pDep?.reasonEn || "") : (pDep?.reasonZh || ""))}
          </div>
          <table width="100%" cellpadding="0" cellspacing="0" role="presentation" style="margin-top:10px;border-collapse:collapse;">
            ${depSplits
              .map(
                (sp) => `
              <tr>
                <td style="padding:4px 0;font-size:12px;color:#cbd5e1;">
                  <span style="display:inline-block;width:7px;height:7px;border-radius:99px;background:${sp.color};margin-right:6px;"></span>${escapeHtml(sp.label)}
                </td>
                <td style="padding:4px 0;text-align:right;font-size:12.5px;font-weight:800;color:${sp.color};font-variant-numeric:tabular-nums;">
                  ${fmtUsd(sp.amt)} (${nextDepAmt > 0 ? Math.round((sp.amt / nextDepAmt) * 100) : 0}%)
                </td>
              </tr>`
              )
              .join("")}
          </table>
        </div>`
      : "";

    personalSectionHtml = `
      <!-- SECTION 1: PERSONAL WEALTH HOME SCORECARD -->
      <div style="background:#0b111a;border:1px solid rgba(92,224,181,0.34);border-radius:14px;padding:18px;margin-bottom:14px;">
        <table width="100%" cellpadding="0" cellspacing="0" role="presentation">
          <tr>
            <td style="vertical-align:top;">
              <div style="font-size:10.5px;font-weight:800;letter-spacing:0.8px;color:#5CE0B5;text-transform:uppercase;">
                ${isEn ? "YOUR WEALTH HOME · LIVE IBKR LEDGER" : "我的家庭财富周报 · IBKR 实盘账本"}
              </div>
              <div style="font-size:32px;font-weight:900;color:#edf2f7;letter-spacing:-0.8px;margin-top:4px;font-variant-numeric:tabular-nums;">
                ${fmtUsd(navUsd, { compact: true })}
              </div>
              <div style="font-size:11.5px;color:#9ba9b9;margin-top:2px;font-variant-numeric:tabular-nums;">
                ${isEn ? "Consolidated Net Worth" : "合并净资产"}
                ${ytdStartNavUsd > 0 ? ` · ${isEn ? "YTD" : "年初至今"} ${fmtUsd(ytdStartNavUsd, { compact: true })} → ${fmtUsd(navUsd, { compact: true })}` : ""}
                ${ytdGainUsd != null ? ` · <span style="color:${ytdGainUsd >= 0 ? "#5CE0B5" : "#EC8C98"};font-weight:700;">${isEn ? "Gain" : "净赚"} ${fmtUsd(ytdGainUsd, { compact: true, signed: true })}${ytdApproxRetPct != null ? ` (${ytdApproxRetPct >= 0 ? "+" : ""}${ytdApproxRetPct.toFixed(1)}%)` : ""}</span>` : ""}
              </div>
              <div style="font-size:11px;color:#9ba9b9;margin-top:3px;">
                <span style="color:#5CE0B5;font-weight:700;">I/W ${iwPct.toFixed(1)}%</span>
                (${escapeHtml(isEn ? (pIw?.labelEn || "") : (pIw?.labelZh || ""))})
              </div>
            </td>
            <td style="text-align:right;vertical-align:top;">
              <span style="display:inline-block;padding:4px 10px;border-radius:999px;background:${yrPct >= 100 ? "rgba(92,224,181,0.16)" : "rgba(242,188,96,0.16)"};border:1px solid ${yrPct >= 100 ? "rgba(92,224,181,0.45)" : "rgba(242,188,96,0.45)"};color:${yrPct >= 100 ? "#5CE0B5" : "#F2BC60"};font-size:11px;font-weight:800;font-variant-numeric:tabular-nums;">
                ${yrPct >= 100 ? (isEn ? `✓ ${yrPct.toFixed(1)}% ON TRACK` : `✓ 今年达标 ${yrPct.toFixed(1)}%`) : `${yrPct.toFixed(1)}%`}
              </span>
              ${fireSurvPct != null ? `<div style="margin-top:8px;font-size:11px;color:#9ba9b9;">${isEn ? "45Y FIRE Survival" : "45年退休存活率"} <strong style="color:#5CE0B5;">${Number(fireSurvPct).toFixed(1)}%</strong></div>` : ""}
            </td>
          </tr>
        </table>

        <!-- HERO CHART 1: YTD NAV CURVE + CUMULATIVE DEPOSITS + ANNUAL TARGET + DEPOSIT BARS -->
        <div style="margin-top:14px;padding-top:12px;border-top:1px solid #182332;">
          <table width="100%" cellpadding="0" cellspacing="0" role="presentation" style="margin-bottom:6px;">
            <tr>
              <td style="font-size:11px;font-weight:800;color:#edf2f7;">
                ${isEn ? "YTD NET WORTH CURVE & MONTHLY DEPOSIT BARS" : "本年 YTD 净资产走势 & 入金柱"}
              </td>
              <td style="text-align:right;font-size:10.5px;color:#9ba9b9;font-variant-numeric:tabular-nums;">
                <span style="color:#5CE0B5;font-weight:700;">● NAV</span>
                &nbsp;·&nbsp;
                <span style="color:#7DB8F0;font-weight:700;">┈ ${isEn ? "Net Inflow" : "累计投入"}</span>
                ${yrTargetUsd > 0 ? `&nbsp;·&nbsp;<span style="color:#F2BC60;font-weight:700;">┈ ${isEn ? "Target" : "达标线"} ${fmtUsd(yrTargetUsd, { compact: true })}</span>` : ""}
              </td>
            </tr>
          </table>
          <img src="${ytdChartSrc}" width="628" alt="YTD Family Net Worth Curve & Deposit Bars" style="display:block;width:100%;max-width:628px;height:auto;border-radius:10px;border:1px solid #182436;" />
        </div>

        <!-- 3 Progress Bars -->
        <div style="margin-top:16px;padding-top:14px;border-top:1px solid #182332;">
          <table width="100%" cellpadding="0" cellspacing="0" role="presentation" style="margin-bottom:4px;">
            <tr>
              <td style="font-size:12px;color:#cbd5e1;font-weight:600;">
                ${isEn ? `Annual NAV Target (${expRetTxt} PV Glidepath)` : `今年按时退休 NAV 达标线（按预期 ${expRetTxt} 反推）`}
              </td>
              <td style="text-align:right;font-size:12.5px;font-weight:800;color:${yrTargetUsd <= 0 || navUsd >= yrTargetUsd ? "#5CE0B5" : "#F2BC60"};font-variant-numeric:tabular-nums;">
                ${yrTargetUsd <= 0 ? (isEn ? "Ahead of Schedule ✓" : "已提前达标 ✓") : `${fmtUsd(navUsd, { compact: true })} / ${fmtUsd(yrTargetUsd, { compact: true })} (${yrPct.toFixed(1)}%)`}
              </td>
            </tr>
          </table>
          ${progressBarHtml(yrPct, yrPct >= 100 ? "#5CE0B5" : "#F2BC60")}

          <table width="100%" cellpadding="0" cellspacing="0" role="presentation" style="margin-top:11px;margin-bottom:4px;">
            <tr>
              <td style="font-size:12px;color:#cbd5e1;font-weight:600;">
                ${isEn ? "YTD Deposit Completion" : "今年入金达标完成度"}
              </td>
              <td style="text-align:right;font-size:12.5px;font-weight:800;color:#5CE0B5;font-variant-numeric:tabular-nums;">
                ${fmtUsd(ytdDepUsd, { compact: true })} / ${fmtUsd(planDepUsd, { compact: true })} (${depPct.toFixed(0)}%)
              </td>
            </tr>
          </table>
          ${progressBarHtml(depPct, "#5CE0B5")}

          <table width="100%" cellpadding="0" cellspacing="0" role="presentation" style="margin-top:11px;margin-bottom:4px;">
            <tr>
              <td style="font-size:12px;color:#cbd5e1;font-weight:600;">
                ${isEn ? `Retirement Target (${yrsLeft}y · min ${reqCagrPct.toFixed(1)}%/yr)` : `退休目标进度（${yrsLeft}年 · 最低仅需 ${reqCagrPct.toFixed(1)}%/年）`}
              </td>
              <td style="text-align:right;font-size:12.5px;font-weight:800;color:#7DB8F0;font-variant-numeric:tabular-nums;">
                ${fmtUsd(navUsd, { compact: true })} / ${fmtUsd(retireTargetUsd, { compact: true })} (${retirePct.toFixed(1)}%)
              </td>
            </tr>
          </table>
          ${progressBarHtml(retirePct, "#7DB8F0")}
        </div>

        <!-- 3-Column Command Tiles: Leverage · Shield · Passive Income -->
        <table width="100%" cellpadding="0" cellspacing="0" role="presentation" style="margin-top:14px;border-collapse:separate;border-spacing:6px 0;margin-left:-6px;margin-right:-6px;">
          <tr>
            <td width="33.3%" style="background:#0f1722;border:1px solid #1c293a;border-radius:10px;padding:10px;vertical-align:top;">
              <div style="font-size:10px;color:#9ba9b9;font-weight:700;">${isEn ? "LEVERAGE" : "杠杆状态"}</div>
              <div style="font-size:16px;font-weight:900;color:${levColor};margin-top:3px;font-variant-numeric:tabular-nums;">
                ${Number(pLev?.currentLev ?? 1).toFixed(2)}x <span style="font-size:10.5px;color:#7c8da1;font-weight:600;">/ ${Number(pLev?.effectiveCap ?? 1.5).toFixed(2)}x</span>
              </div>
              <div style="font-size:10.5px;color:#cbd5e1;margin-top:3px;line-height:1.35;">
                ${escapeHtml(isEn ? (pLev?.headlineEn || "") : (pLev?.headlineZh || ""))}
              </div>
            </td>
            <td width="33.3%" style="background:#0f1722;border:1px solid #1c293a;border-radius:10px;padding:10px;vertical-align:top;">
              <div style="font-size:10px;color:#9ba9b9;font-weight:700;">${isEn ? "CTA & SHIELD" : "对冲与上盾"}</div>
              <div style="font-size:16px;font-weight:900;color:${shdColor};margin-top:3px;font-variant-numeric:tabular-nums;">
                CTA ${Number(pShd?.ctaWeightPct ?? 0).toFixed(1)}%
              </div>
              <div style="font-size:10.5px;color:#cbd5e1;margin-top:3px;line-height:1.35;">
                ${escapeHtml(isEn ? (pShd?.headlineEn || "") : (pShd?.headlineZh || ""))}
              </div>
            </td>
            <td width="33.3%" style="background:#0f1722;border:1px solid #1c293a;border-radius:10px;padding:10px;vertical-align:top;">
              <div style="font-size:10px;color:#9ba9b9;font-weight:700;">${isEn ? "PASSIVE INCOME" : "已确认被动收入"}</div>
              <div style="font-size:16px;font-weight:900;color:${passiveTotal != null && passiveTotal < 0 ? "#EC8C98" : "#5CE0B5"};margin-top:3px;font-variant-numeric:tabular-nums;">
                ${passiveTotal != null ? fmtUsd(passiveTotal, { compact: true, signed: passiveTotal < 0 }) : "—"}
              </div>
              <div style="font-size:10.5px;color:#9ba9b9;margin-top:3px;line-height:1.35;font-variant-numeric:tabular-nums;">
                ${passiveTotal != null
                  ? (isEn
                      ? `Yield ${passiveYield != null ? passiveYield.toFixed(2) : "0.00"}% · Div ${fmtUsd(divGross, { compact: true })}${Math.abs(optNet) > 1 ? ` · Opt ${fmtUsd(optNet, { compact: true, signed: true })}` : ""}`
                      : `股息 ${fmtUsd(divGross, { compact: true })}${bondInt > 1 ? ` · 债息 ${fmtUsd(bondInt, { compact: true })}` : ""}${Math.abs(optNet) > 1 ? ` · 期权 ${fmtUsd(optNet, { compact: true, signed: true })}` : ""}`)
                  : (isEn ? "Dividends + TIPS + Options" : "股息 + TIPS 票息 + 期权")}
              </div>
            </td>
          </tr>
        </table>
      </div>

      ${planChartHtml}

      ${reconciliationHtml}

      ${holdingsRowsHtml ? `
      <!-- SECTION 2: CONSOLIDATED HOLDINGS SNAPSHOT -->
      <div style="background:#0b111a;border:1px solid #1b2636;border-radius:12px;padding:15px 16px;margin-bottom:14px;">
        <table width="100%" cellpadding="0" cellspacing="0" role="presentation" style="margin-bottom:8px;">
          <tr>
            <td style="font-size:11px;font-weight:800;letter-spacing:0.6px;color:#edf2f7;text-transform:uppercase;">
              ${isEn ? `CONSOLIDATED HOLDINGS (${posHoldings.length})` : `合并持仓全景 (${posHoldings.length} 项 · 多账户自动去重)`}
            </td>
            <td style="text-align:right;font-size:11px;color:#9ba9b9;">
              ${isEn ? "Weight · Unr. P&L" : "权重 · 浮盈亏"}
            </td>
          </tr>
        </table>
        <table width="100%" cellpadding="0" cellspacing="0" role="presentation" style="border-collapse:collapse;">
          ${holdingsRowsHtml}
        </table>
      </div>` : ""}

      ${depPlanHtml}
    `;
  }

  // ── SECTION 3: 3-PILLAR CRISIS CHECK + TAIL PUT COST ────────────────────────
  const pillarCellsHtml = pillars.length
    ? `<table width="100%" cellpadding="0" cellspacing="0" role="presentation" style="margin-top:10px;border-collapse:separate;border-spacing:6px 0;margin-left:-6px;margin-right:-6px;">
        <tr>
          ${pillars
            .map((p) => {
              const pColor = p.entryLit ? "#EC8C98" : (p.rawLit ? "#F2BC60" : "#5CE0B5");
              const pBadge = p.entryLit
                ? (isEn ? "TRIGGERED" : "触发开盾")
                : p.volBlocked
                  ? (isEn ? "ALERT · LOCKED" : "预警·锁仓")
                  : p.rawLit
                    ? (isEn ? "WATCH" : "预警亮灯")
                    : (isEn ? "CALM" : "安全");
              return `
                <td width="33.3%" style="background:#0f1722;border:1px solid ${p.rawLit ? pColor : "#1c293a"};border-radius:9px;padding:9px;vertical-align:top;">
                  <div style="font-size:10px;color:${pColor};font-weight:800;">${escapeHtml(p.id)} · ${pBadge}</div>
                  <div style="font-size:11px;color:#cbd5e1;margin-top:3px;line-height:1.35;">${escapeHtml((isEn ? p.titleEn : p.titleZh).replace(/^P\d\s*·\s*/, ""))}</div>
                  <div style="font-size:10.5px;color:#7c8da1;margin-top:4px;font-variant-numeric:tabular-nums;">${isEn ? "Score" : "得分"} ${p.rawScore}/${p.maxScore}</div>
                </td>`;
            })
            .join("")}
        </tr>
      </table>`
    : "";

  const putRef = m.alwaysOnQqq;
  const putBlockHtml = putRef
    ? `<div style="margin-top:10px;padding:10px 12px;background:#0f1722;border:1px solid rgba(125,184,240,0.3);border-radius:9px;">
        <div style="font-size:10.5px;font-weight:800;color:#7DB8F0;">
          ${isEn ? "ALWAYS-ON 150DTE / -15% OTM PUT BENCHMARK (1 CT / 100 QQQ)" : "常态化保护性 Put 报价参考（1 张 / 100 股 QQQ · -15% 虚值）"}
        </div>
        <div style="font-size:12.5px;color:#edf2f7;font-weight:700;margin-top:4px;font-variant-numeric:tabular-nums;">
          QQQ ${escapeHtml(putRef.expiry)} $${putRef.strike}P (${putRef.dte ?? "—"}DTE) ·
          <span style="color:#5CE0B5;">${putRef.contractCostUsd != null ? `$${putRef.contractCostUsd}/张` : "—"}</span>
          ${putRef.costPer100SharesPct != null ? `<span style="color:#9ba9b9;font-weight:600;"> (${isEn ? "Cost" : "占1手"} ${putRef.costPer100SharesPct.toFixed(2)}%${putRef.net50dBleedPct != null ? ` · ${isEn ? "50D Net Bleed" : "50日净耗"} ${putRef.net50dBleedPct.toFixed(2)}%` : ""}${putRef.spreadPct != null ? ` · ${isEn ? "Spread" : "价差"} ${putRef.spreadPct.toFixed(1)}%` : ""})</span>` : ""}
        </div>
      </div>`
    : "";

  // ── SECTION 4: DBMF x KMLM CTA FLIPS ────────────────────────────────────────
  const flipRows = flips
    .map((f) => {
      const rawFlip = String(f.flipType || "").toUpperCase();
      const isLong = rawFlip.includes("TO_LONG") || rawFlip.endsWith("LONG");
      const badgeColor = isLong ? "#5CE0B5" : "#EC8C98";
      const flipLabel = rawFlip === "SHORT_TO_LONG"
        ? (isEn ? "SHORT → LONG" : "空翻多")
        : rawFlip === "LONG_TO_SHORT"
          ? (isEn ? "LONG → SHORT" : "多翻空")
          : rawFlip.replace(/_/g, " ");
      return `
        <tr>
          <td style="padding:7px 8px;border-bottom:1px solid #16202e;color:#edf2f7;font-weight:700;font-size:12px;">${escapeHtml(f.fund || "")}</td>
          <td style="padding:7px 8px;border-bottom:1px solid #16202e;color:#cbd5e1;font-size:12px;">${escapeHtml(isEn ? (f.enName || f.name) : (f.zhName || f.enName || f.name))}</td>
          <td style="padding:7px 8px;border-bottom:1px solid #16202e;color:${badgeColor};font-weight:800;font-size:11.5px;white-space:nowrap;">${escapeHtml(flipLabel)}</td>
          <td style="padding:7px 8px;border-bottom:1px solid #16202e;color:#9ba9b9;text-align:right;font-size:12px;font-variant-numeric:tabular-nums;">${Number(f.currentWeight || 0).toFixed(1)}%</td>
        </tr>`;
    })
    .join("");

  const html = `<!DOCTYPE html>
<html lang="${isEn ? "en" : "zh-CN"}">
<head>
  <meta charset="utf-8" />
  <meta name="viewport" content="width=device-width,initial-scale=1" />
  <title>ThesisForge Weekly Wealth &amp; Market Briefing</title>
</head>
<body style="margin:0;padding:0;background:#06090e;color:#edf2f7;font-family:-apple-system,BlinkMacSystemFont,'PingFang SC','SF Pro Text','Helvetica Neue',Arial,sans-serif;-webkit-font-smoothing:antialiased;">
  <table width="100%" cellpadding="0" cellspacing="0" role="presentation" style="background:#06090e;">
    <tr>
      <td align="center" style="padding:22px 12px 28px;">
        <table width="100%" cellpadding="0" cellspacing="0" role="presentation" style="max-width:640px;border-collapse:collapse;">
          <tr>
            <td>
              <!-- MASTHEAD -->
              <table width="100%" cellpadding="0" cellspacing="0" role="presentation" style="border-bottom:1px solid #1b2636;padding-bottom:14px;margin-bottom:16px;">
                <tr>
                  <td style="vertical-align:middle;">
                    <span style="display:inline-block;width:26px;height:26px;line-height:26px;text-align:center;border-radius:7px;background:#101a28;border:1px solid rgba(92,224,181,0.45);color:#5CE0B5;font-size:12px;font-weight:900;vertical-align:middle;margin-right:8px;">TF</span>
                    <span style="font-size:18px;font-weight:900;color:#edf2f7;letter-spacing:-0.3px;vertical-align:middle;">ThesisForge</span>
                  </td>
                  <td style="text-align:right;vertical-align:middle;">
                    <span style="display:inline-block;padding:3px 9px;border-radius:999px;background:#0f1722;border:1px solid #1e2d40;color:#5CE0B5;font-size:10.5px;font-weight:700;font-variant-numeric:tabular-nums;">
                      ${isEn ? "WEEKLY BRIEFING" : "家庭财富与市场周报"} · ${escapeHtml(snapshot?.isoWeek || "")} · ${escapeHtml(snapshot?.asOf || "")}
                    </span>
                  </td>
                </tr>
              </table>

              ${personalSectionHtml}

              <!-- SECTION 3: MARKET PULSE & 3-PILLAR CRISIS SHIELD -->
              <div style="background:#0b111a;border:1px solid ${shieldColor};border-radius:14px;padding:16px;margin-bottom:14px;">
                <table width="100%" cellpadding="0" cellspacing="0" role="presentation">
                  <tr>
                    <td style="font-size:10.5px;color:${shieldColor};font-weight:800;letter-spacing:0.6px;text-transform:uppercase;">
                      ${isEn ? "PLAN D CRISIS OBSERVATORY · 3-PILLAR SHIELD" : "市场脉搏 · Plan D 三大危机支柱与上盾门控"}
                    </td>
                    <td style="text-align:right;font-size:11px;font-weight:800;color:#cbd5e1;font-variant-numeric:tabular-nums;">
                      ${m.stressIndex != null ? `${isEn ? "Stress" : "压力指数"} ${m.stressIndex}/100` : ""}
                    </td>
                  </tr>
                </table>
                <div style="font-size:15.5px;font-weight:800;color:#edf2f7;margin-top:6px;line-height:1.35;">
                  ${shieldHeadline}
                </div>
                ${(isEn ? m.volGateReasonEn : m.volGateReasonZh) ? `
                <div style="font-size:12px;color:#9ba9b9;margin-top:5px;line-height:1.5;">
                  ${escapeHtml(isEn ? m.volGateReasonEn : m.volGateReasonZh)}
                </div>` : ""}
                ${pillarCellsHtml}
                ${putBlockHtml}
              </div>

              <!-- SECTION 4: 4 MACRO QUALITY & CTA TELEMETRY TILES -->
              <table width="100%" cellpadding="0" cellspacing="0" role="presentation" style="margin-bottom:14px;border-collapse:separate;border-spacing:8px 8px;margin-left:-8px;margin-right:-8px;">
                <tr>
                  <td width="50%" style="background:#0b111a;border:1px solid #1b2636;border-radius:11px;padding:12px 14px;vertical-align:top;">
                    <div style="font-size:10.5px;color:#9ba9b9;font-weight:600;">${isEn ? "VIX / Term Ratio · QQQ DD" : "VIX / 期限比 · QQQ 回撤"}</div>
                    <div style="font-size:19px;font-weight:900;color:#5CE0B5;margin-top:4px;font-variant-numeric:tabular-nums;">
                      ${m.vix ?? "—"} <span style="font-size:12px;color:#9ba9b9;font-weight:600;">(${m.vixRatio ?? "—"})</span>
                    </div>
                    <div style="font-size:11px;color:#7c8da1;margin-top:3px;font-variant-numeric:tabular-nums;">
                      QQQ ${m.qqqClose != null ? `$${m.qqqClose}` : "—"} (${m.qqqDdPct != null ? fmtPct(m.qqqDdPct, { signed: true }) : "—"} ${isEn ? "vs ATH" : "距前高"})
                    </div>
                  </td>
                  <td width="50%" style="background:#0b111a;border:1px solid #1b2636;border-radius:11px;padding:12px 14px;vertical-align:top;">
                    <div style="font-size:10.5px;color:#9ba9b9;font-weight:600;">${isEn ? "10Y TIPS Real / NDX Cash ERP" : "10Y TIPS 实息 / 纳指现金 ERP"}</div>
                    <div style="font-size:19px;font-weight:900;color:#7DB8F0;margin-top:4px;font-variant-numeric:tabular-nums;">
                      ${m.tipsYieldPct ?? "—"}% <span style="font-size:12px;color:#9ba9b9;font-weight:600;">/ ${m.cashErpPct ?? "—"}%</span>
                    </div>
                    <div style="font-size:11px;color:#7c8da1;margin-top:3px;">
                      ${isEn ? "Dual-Gate Borrow Threshold: TIPS<2.5% & ERP>=1%" : "双门控标准：实息 <2.5% 且 ERP >=1.0%"}
                    </div>
                  </td>
                </tr>
                <tr>
                  <td width="50%" style="background:#0b111a;border:1px solid #1b2636;border-radius:11px;padding:12px 14px;vertical-align:top;">
                    <div style="font-size:10.5px;color:#9ba9b9;font-weight:600;">${isEn ? "NDX100 Net Buyback (ex-SBC) · ROIC" : "纳指 100 扣 SBC 真实净回购 · ROIC"}</div>
                    <div style="font-size:19px;font-weight:900;color:#F2BC60;margin-top:4px;font-variant-numeric:tabular-nums;">
                      ${m.netBuybackPct ?? "—"}% <span style="font-size:12px;color:#9ba9b9;font-weight:600;">· ROIC ${m.roicPct ?? "—"}%</span>
                    </div>
                    <div style="font-size:11px;color:#7c8da1;margin-top:3px;">
                      ${isEn ? "US Mega-Cap Capital Return Quality" : "美股科技龙头真实股东回报质量"}
                    </div>
                  </td>
                  <td width="50%" style="background:#0b111a;border:1px solid #1b2636;border-radius:11px;padding:12px 14px;vertical-align:top;">
                    <div style="font-size:10.5px;color:#9ba9b9;font-weight:600;">${isEn ? "DBMF CTA Equity / Rates Net" : "DBMF 机构 CTA 股指 / 利率敞口"}</div>
                    <div style="font-size:19px;font-weight:900;color:${Number(m.dbmfEquityNetPct ?? 0) < 0 ? "#EC8C98" : "#5CE0B5"};margin-top:4px;font-variant-numeric:tabular-nums;">
                      ${m.dbmfEquityNetPct != null ? fmtPct(m.dbmfEquityNetPct, { signed: true }) : "—"} <span style="font-size:12px;color:#9ba9b9;font-weight:600;">/ ${m.dbmfRatesNetPct != null ? fmtPct(m.dbmfRatesNetPct, { signed: true, decimals: 0 }) : "—"}</span>
                    </div>
                    <div style="font-size:11px;color:#7c8da1;margin-top:3px;">
                      ${escapeHtml(isEn ? (m.dbmfPostureEn || "Daily Managed Futures Tracker") : (m.dbmfPostureZh || "管理期货每日持仓雷达"))}
                    </div>
                  </td>
                </tr>
              </table>

              ${flipRows ? `
              <!-- SECTION 5: DBMF x KMLM DIRECTION FLIPS -->
              <div style="background:#0b111a;border:1px solid #1b2636;border-radius:12px;padding:15px 16px;margin-bottom:16px;">
                <div style="font-size:11px;font-weight:800;letter-spacing:0.6px;color:#edf2f7;margin-bottom:4px;text-transform:uppercase;">
                  ${isEn ? "DBMF × KMLM RECENT TREND DIRECTION FLIPS" : "DBMF × KMLM 机构趋势近期翻转明细"}
                </div>
                ${(isEn ? m.dbmfActionEn : m.dbmfActionZh) ? `<div style="font-size:11.5px;color:#9ba9b9;margin-bottom:10px;line-height:1.45;">${escapeHtml(isEn ? m.dbmfActionEn : m.dbmfActionZh)}</div>` : ""}
                <table width="100%" cellpadding="0" cellspacing="0" role="presentation" style="border-collapse:collapse;">
                  ${flipRows}
                </table>
              </div>` : ""}

              <!-- SECTION 6: ONE-CLICK WORKFLOW CTAS -->
              <table width="100%" cellpadding="0" cellspacing="0" role="presentation" style="margin:18px 0 20px;">
                <tr>
                  <td align="center">
                    <a href="${SITE_ORIGIN}/" style="display:inline-block;background:#5CE0B5;color:#04120D;font-weight:900;text-decoration:none;padding:11px 22px;border-radius:9px;font-size:13px;margin:4px;">
                      ${isEn ? "Open Wealth Home →" : "打开我的财富驾驶舱 →"}
                    </a>
                    <a href="${SITE_ORIGIN}/?view=plan" style="display:inline-block;background:#111a27;color:#F2BC60;border:1px solid rgba(242,188,96,0.4);font-weight:700;text-decoration:none;padding:10px 16px;border-radius:9px;font-size:12.5px;margin:4px;">
                      ${isEn ? "45Y FIRE Lab" : "45 年退休压测"}
                    </a>
                    <a href="${SITE_ORIGIN}/?ai=mcp" style="display:inline-block;background:#111a27;color:#7DB8F0;border:1px solid rgba(125,184,240,0.4);font-weight:700;text-decoration:none;padding:10px 16px;border-radius:9px;font-size:12.5px;margin:4px;">
                      ${isEn ? "Audit via Claude MCP" : "用 Claude MCP 体检"}
                    </a>
                  </td>
                </tr>
              </table>

              <!-- FOOTER -->
              <div style="font-size:11px;color:#64748b;border-top:1px solid #1b2636;padding-top:14px;line-height:1.65;">
                ${isEn
                  ? "ThesisForge Quantitative Research Terminal · All figures are derived from live IBKR Flex ledgers, SEC 13F filings, US Treasury / FRED, and public ETF disclosures. Educational & research reference only; not investment advice (NFA)."
                  : "ThesisForge 个人量化投资终端 · 全部数据源自实盘 IBKR 账本、SEC 13F 申报、美联储 FRED 与公开 ETF 日频持仓，仅供独立研究与教育参考，不构成任何证券买卖建议（NFA）。"}<br/>
                <a href="${escapeHtml(unsubscribeUrl)}" style="color:#9ba9b9;text-decoration:underline;">${isEn ? "One-click unsubscribe from weekly reports" : "一键退订每周简报"}</a>
                &nbsp;·&nbsp;
                <a href="${SITE_ORIGIN}/" style="color:#9ba9b9;text-decoration:underline;">www.thesisforge.tech</a>
              </div>
            </td>
          </tr>
        </table>
      </td>
    </tr>
  </table>
</body>
</html>`;
  return { html, attachments };
}

export function renderWeeklyDigestHtml(opts = {}) {
  return renderWeeklyDigestBundle({ ...opts, chartMode: "data_uri" }).html;
}

export async function sendEmailViaResend({ to, subject, html, attachments = [] } = {}) {
  const apiKey = String(process.env.RESEND_API_KEY || "").trim();
  const from = String(process.env.DIGEST_FROM_EMAIL || "ThesisForge <digest@thesisforge.tech>").trim();
  if (!apiKey) {
    return {
      ok: true,
      dryRun: true,
      provider: "resend",
      recipient: to,
      reason: "resend_api_key_not_configured"
    };
  }
  const payload = {
    from,
    to: [to],
    subject,
    html,
    ...(Array.isArray(attachments) && attachments.length ? { attachments } : {})
  };
  const res = await fetch("https://api.resend.com/emails", {
    method: "POST",
    headers: {
      Authorization: `Bearer ${apiKey}`,
      "Content-Type": "application/json"
    },
    body: JSON.stringify(payload)
  });
  const body = await res.json().catch(() => ({}));
  if (!res.ok) {
    return {
      ok: false,
      dryRun: false,
      provider: "resend",
      status: res.status,
      error: body?.message || body?.name || "resend_send_failed"
    };
  }
  return {
    ok: true,
    dryRun: false,
    provider: "resend",
    id: body?.id || null,
    recipient: to
  };
}

export async function dispatchWeeklyDigest({
  dryRun = false,
  testRecipient = null,
  locale = "zh",
  loadPortfolioDashboard = null
} = {}) {
  const snapshot = await buildWeeklyDigestMarketSnapshot();
  const subjectFor = (loc, cockpit = null) => {
    const navStr = cockpit?.summary?.navConsolidatedUsd
      ? ` · NAV ${fmtUsd(cockpit.summary.navConsolidatedUsd, { compact: true })}`
      : "";
    const pctStr = cockpit?.completion?.thisYearNavProgressPct != null
      ? ` (${Number(cockpit.completion.thisYearNavProgressPct).toFixed(0)}%)`
      : "";
    return String(loc || "zh").startsWith("en")
      ? `ThesisForge Weekly Brief (${snapshot.asOf})${navStr}${pctStr} · VIX ${snapshot.market.vix ?? "—"} & Shield`
      : `ThesisForge 周度财富与市场报告 (${snapshot.asOf})${navStr}${pctStr} · VIX ${snapshot.market.vix ?? "—"} 与上盾指令`;
  };

  if (testRecipient) {
    const cleanEmail = String(testRecipient).trim().toLowerCase();
    const matched = findUserHashByEmail(cleanEmail);
    const personalCockpit = matched
      ? await buildWealthCockpitPayload({
          user: { id: matched.userId, email: matched.email, adminPortfolioHash: matched.userHash },
          loadPortfolioDashboard
        }).catch(() => null)
      : null;
    const { html, attachments } = renderWeeklyDigestBundle({
      snapshot,
      personalCockpit,
      locale,
      unsubscribeUrl: `${SITE_ORIGIN}/api/public/digest/unsubscribe?token=preview`,
      chartMode: "cid"
    });
    const subject = subjectFor(locale, personalCockpit);
    if (dryRun) {
      return { ok: true, dryRun: true, recipient: cleanEmail, subject, htmlBytes: html.length, chartsCount: attachments.length };
    }
    const sent = await sendEmailViaResend({ to: cleanEmail, subject, html, attachments });
    return { ...sent, isoWeek: snapshot.isoWeek, subject, chartsCount: attachments.length };
  }

  const subscribers = listActiveDigestSubscribers();
  let sentCount = 0;
  let failedCount = 0;
  let dryRunMode = dryRun || !String(process.env.RESEND_API_KEY || "").trim();

  for (const sub of subscribers) {
    const matched = findUserHashByEmail(sub.email);
    const personalCockpit = matched
      ? await buildWealthCockpitPayload({
          user: { id: matched.userId, email: matched.email, adminPortfolioHash: matched.userHash },
          loadPortfolioDashboard
        }).catch(() => null)
      : null;
    const { html, attachments } = renderWeeklyDigestBundle({
      snapshot,
      personalCockpit,
      locale: sub.locale || "zh",
      unsubscribeUrl: `${SITE_ORIGIN}/api/public/digest/unsubscribe?token=${encodeURIComponent(sub.unsubToken)}`,
      chartMode: "cid"
    });
    const subject = subjectFor(sub.locale || "zh", personalCockpit);
    if (dryRunMode) {
      sentCount += 1;
      continue;
    }
    const r = await sendEmailViaResend({
      to: sub.email,
      subject,
      html,
      attachments
    });
    if (r.ok) sentCount += 1;
    else failedCount += 1;
  }

  if (!dryRunMode && subscribers.length > 0) {
    recordDigestRunSent({
      isoWeek: snapshot.isoWeek,
      sentCount,
      failedCount,
      mode: "resend"
    });
  }

  return {
    ok: true,
    isoWeek: snapshot.isoWeek,
    dryRun: dryRunMode,
    subscribersCount: subscribers.length,
    sentCount,
    failedCount
  };
}

export function mountAdminDigestRoutes(app, { loadPortfolioDashboard = null } = {}) {
  app.get("/api/admin/digest/preview", async (request, response) => {
    response.setHeader("Cache-Control", "no-store");
    try {
      const locale = String(request.query?.locale || "zh");
      const snapshot = await buildWeeklyDigestMarketSnapshot();
      const personalCockpit = request.user
        ? await buildWealthCockpitPayload({ user: request.user, loadPortfolioDashboard }).catch(() => null)
        : null;
      const html = renderWeeklyDigestHtml({
        snapshot,
        personalCockpit,
        locale,
        unsubscribeUrl: `${SITE_ORIGIN}/api/public/digest/unsubscribe?token=preview`
      });
      if (request.query?.format === "json") {
        response.json({
          ok: true,
          resendConfigured: Boolean(String(process.env.RESEND_API_KEY || "").trim()),
          subscribers: summarizeDigestSubscribers(),
          lastSentWeek: hasDigestRunBeenSent(snapshot.isoWeek),
          snapshot,
          html
        });
        return;
      }
      response.setHeader("Content-Type", "text/html; charset=utf-8");
      response.send(html);
    } catch (err) {
      response.status(500).json({ ok: false, error: "digest_preview_failed", message: err?.message });
    }
  });

  app.post("/api/admin/digest/send-test", async (request, response) => {
    response.setHeader("Cache-Control", "no-store");
    try {
      const recipient = String(request.body?.email || request.user?.email || "").trim();
      if (!recipient) {
        response.status(400).json({ ok: false, error: "recipient_email_required" });
        return;
      }
      const result = await dispatchWeeklyDigest({
        dryRun: Boolean(request.body?.dryRun),
        testRecipient: recipient,
        locale: request.body?.locale || "zh",
        loadPortfolioDashboard
      });
      response.json(result);
    } catch (err) {
      response.status(500).json({ ok: false, error: "digest_test_failed", message: err?.message });
    }
  });

  app.post("/api/admin/digest/run-now", async (request, response) => {
    response.setHeader("Cache-Control", "no-store");
    try {
      const result = await dispatchWeeklyDigest({
        dryRun: request.body?.dryRun !== false,
        loadPortfolioDashboard
      });
      response.json(result);
    } catch (err) {
      response.status(500).json({ ok: false, error: "digest_run_failed", message: err?.message });
    }
  });
}

export function startWeeklyDigestScheduler({ loadPortfolioDashboard = null } = {}) {
  if (process.env.ENABLE_WEEKLY_DIGEST_CRON === "false") return null;
  const CHECK_INTERVAL_MS = 20 * 60 * 1000;
  const tick = async () => {
    try {
      if (!String(process.env.RESEND_API_KEY || "").trim()) return;
      const now = new Date();
      // Dispatch Friday >= 21:15 UTC (15 minutes after US market close)
      if (now.getUTCDay() !== 5) return;
      if (now.getUTCHours() < 21 || (now.getUTCHours() === 21 && now.getUTCMinutes() < 15)) return;
      const isoWeek = currentIsoWeekKey(now);
      if (hasDigestRunBeenSent(isoWeek)) return;
      const res = await dispatchWeeklyDigest({ dryRun: false, loadPortfolioDashboard });
      console.log("[weekly-digest] automated Friday dispatch completed:", JSON.stringify(res));
    } catch (err) {
      console.warn("[weekly-digest] automated dispatch failed:", err?.message || err);
    }
  };
  const timer = setInterval(tick, CHECK_INTERVAL_MS);
  timer.unref?.();
  return timer;
}
