import { loadCrisisObservatoryDashboardLive } from "./crisisObservatory.js";
import { loadTailVolSurfaceLive } from "./tailVolSurface.js";
import { loadDbmfKmlmDaily } from "./dbmfKmlmDaily.js";
import { loadUsMarketQualityDashboard } from "./usMarketQuality.js";
import { buildWealthCockpitPayload } from "./portfolioGoalsRoutes.js";
import { findUserHashByEmail } from "./userPortfolioStore.js";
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

function fmtUsd(v) {
  const n = Number(v);
  if (!Number.isFinite(n)) return "—";
  if (Math.abs(n) >= 1e6) return `$${(n / 1e6).toFixed(2)}M`;
  if (Math.abs(n) >= 1e3) return `$${Math.round(n).toLocaleString("en-US")}`;
  return `$${n.toFixed(0)}`;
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
    loadTailVolSurfaceLive({ symbols: "QQQ,SPY", force: false }).catch(() => null)
  ]);
  const macro = loadUsMarketQualityDashboard();
  const ndx = macro?.scopes?.nasdaq100?.kpis || {};
  const live = crisis?.live_cockpit || {};
  const mkt = live?.market || {};
  const slots = Number(live?.actionable_m7g_slots ?? 0);
  const vix = Number(mkt?.vix ?? 0);
  const vixRatio = Number(mkt?.vix_ratio ?? 0);
  const tipsYield = Number(macro?.dfii10?.valuePct ?? 0);
  const cashErp = Number(ndx?.cashErpPct ?? 0);
  const netBuyback = Number(ndx?.ttmNetBuybackPct ?? 0);
  const dbmfEq = Number(dbmf?.jointDiagnosis?.metrics?.dbmfEquityNetPct ?? 0);
  const flips = (dbmf?.intelligence?.recentFlips || []).slice(0, 5);

  const qqqSurface = (tailSurface?.underlyings || []).find((u) => String(u?.symbol || "").toUpperCase() === "QQQ");
  const alwaysOnContract =
    qqqSurface?.always_on_otm_10pct ||
    qqqSurface?.always_on_150dte ||
    (Array.isArray(qqqSurface?.contracts) ? qqqSurface.contracts[0] : null);

  return {
    asOf,
    isoWeek: currentIsoWeekKey(),
    market: {
      vix: Number.isFinite(vix) ? Number(vix.toFixed(1)) : null,
      vixRatio: Number.isFinite(vixRatio) ? Number(vixRatio.toFixed(2)) : null,
      tipsYieldPct: Number.isFinite(tipsYield) ? Number(tipsYield.toFixed(2)) : null,
      cashErpPct: Number.isFinite(cashErp) ? Number(cashErp.toFixed(2)) : null,
      netBuybackPct: Number.isFinite(netBuyback) ? Number(netBuyback.toFixed(2)) : null,
      roicPct: Number(ndx?.weightedRoicPct ?? 0).toFixed(1),
      dbmfEquityNetPct: Number.isFinite(dbmfEq) ? Number(dbmfEq.toFixed(1)) : null,
      shieldArmed: slots >= 1 || vix >= 30,
      shieldSlots: slots,
      alwaysOnQqqLabel: alwaysOnContract
        ? `QQQ ${alwaysOnContract.expiry || ""} $${alwaysOnContract.strike || ""}P (${alwaysOnContract.mid_cost_usd != null ? `$${Math.round(alwaysOnContract.mid_cost_usd)}/张` : ""})`
        : null
    },
    flips
  };
}

export function renderWeeklyDigestHtml({
  snapshot,
  personalCockpit = null,
  locale = "zh",
  unsubscribeUrl = `${SITE_ORIGIN}/`
} = {}) {
  const isEn = String(locale || "zh").toLowerCase().startsWith("en");
  const m = snapshot?.market || {};
  const shieldColor = m.shieldArmed ? "#EC8C98" : "#5CE0B5";
  const shieldText = m.shieldArmed
    ? (isEn ? "SHIELD ARMED · Review Protective Put / Trim Leverage" : "危机门控触发 · 检查上盾与严控杠杆")
    : (isEn ? "ALL CLEAR · Stay Disciplined on Core DCA" : "常态安全 · 无需额外开危机 Put，按计划定投");

  const flipRows = (snapshot?.flips || [])
    .map(
      (f) => `
      <tr>
        <td style="padding:8px 10px;border-bottom:1px solid #1e293b;color:#edf2f7;">${escapeHtml(f.fund || "")}</td>
        <td style="padding:8px 10px;border-bottom:1px solid #1e293b;color:#edf2f7;">${escapeHtml(isEn ? (f.enName || f.name) : (f.zhName || f.enName || f.name))}</td>
        <td style="padding:8px 10px;border-bottom:1px solid #1e293b;color:${String(f.flipType || "").includes("LONG") ? "#5CE0B5" : "#EC8C98"};font-weight:700;">${escapeHtml(f.flipType || "")}</td>
        <td style="padding:8px 10px;border-bottom:1px solid #1e293b;color:#9ba9b9;text-align:right;">${Number(f.currentWeight || 0).toFixed(1)}%</td>
      </tr>`
    )
    .join("");

  const pSum = personalCockpit?.summary || null;
  const personalBlock = pSum && Number(pSum.totalNavUsd || 0) > 0
    ? `
      <div style="background:#0d141e;border:1px solid rgba(242,188,96,0.38);border-radius:12px;padding:16px;margin-bottom:16px;">
        <div style="font-size:11px;letter-spacing:0.6px;color:#F2BC60;font-weight:800;margin-bottom:8px;">
          ${isEn ? "YOUR WEALTH HOME CHECK-IN" : "你的家庭财富本周打卡"}
        </div>
        <table width="100%" cellpadding="0" cellspacing="0" style="border-collapse:collapse;">
          <tr>
            <td style="padding:4px 0;color:#9ba9b9;font-size:13px;">${isEn ? "Annual NAV Target Line" : "今年 NAV 达标线进度"}</td>
            <td style="padding:4px 0;color:#F2BC60;font-size:14px;font-weight:800;text-align:right;">
              ${fmtUsd(pSum.totalNavUsd)} / ${fmtUsd(pSum.thisYearNavTargetUsd)} (${Number(pSum.thisYearNavProgressPct || 0).toFixed(1)}%)
            </td>
          </tr>
          <tr>
            <td style="padding:4px 0;color:#9ba9b9;font-size:13px;">${isEn ? "YTD Deposit Completion" : "今年入金达标完成度"}</td>
            <td style="padding:4px 0;color:#5CE0B5;font-size:14px;font-weight:800;text-align:right;">
              ${fmtUsd(pSum.ytdDepositsUsd)} / ${fmtUsd(pSum.annualDepositPlanUsd)} (${Number(pSum.annualDepositProgressPct || 0).toFixed(1)}%)
            </td>
          </tr>
        </table>
      </div>`
    : "";

  return `<!DOCTYPE html>
<html>
<body style="margin:0;padding:0;background:#06090e;color:#edf2f7;font-family:-apple-system,BlinkMacSystemFont,'PingFang SC','SF Pro Text',sans-serif;">
  <div style="max-width:620px;margin:0 auto;padding:24px 16px;">
    <div style="border-bottom:1px solid #1e293b;padding-bottom:14px;margin-bottom:18px;">
      <span style="font-size:18px;font-weight:800;color:#edf2f7;">ThesisForge</span>
      <span style="font-size:11px;color:#5CE0B5;font-weight:700;margin-left:8px;">${isEn ? "FRIDAY 30s BRIEF" : "周五盘后 30 秒简报"} · ${escapeHtml(snapshot?.asOf || "")}</span>
    </div>

    ${personalBlock}

    <div style="background:#0d141e;border:1px solid ${shieldColor};border-radius:12px;padding:16px;margin-bottom:16px;">
      <div style="font-size:11px;color:${shieldColor};font-weight:800;letter-spacing:0.5px;">${isEn ? "TODAY'S SHIELD & RISK SIGNAL" : "本周上盾与风控信号"}</div>
      <div style="font-size:16px;font-weight:800;color:#edf2f7;margin-top:6px;">${shieldText}</div>
      ${m.alwaysOnQqqLabel ? `<div style="font-size:12px;color:#9ba9b9;margin-top:6px;">${isEn ? "Always-On 1 Ct / 100 Shares Ref" : "常态化 1 张/100 股参考"}: <strong style="color:#7DB8F0;">${escapeHtml(m.alwaysOnQqqLabel)}</strong></div>` : ""}
    </div>

    <table width="100%" cellpadding="0" cellspacing="8" style="margin-bottom:12px;">
      <tr>
        <td style="background:#0d141e;border:1px solid #1e293b;border-radius:10px;padding:12px;width:50%;">
          <div style="font-size:11px;color:#9ba9b9;">VIX / ${isEn ? "Term Ratio" : "期限比"}</div>
          <div style="font-size:20px;font-weight:800;color:#5CE0B5;margin-top:4px;">${m.vix ?? "—"} <span style="font-size:12px;color:#9ba9b9;">(${m.vixRatio ?? "—"})</span></div>
        </td>
        <td style="background:#0d141e;border:1px solid #1e293b;border-radius:10px;padding:12px;width:50%;">
          <div style="font-size:11px;color:#9ba9b9;">${isEn ? "10Y TIPS / NDX Cash ERP" : "10Y TIPS 实息 / 纳指 ERP"}</div>
          <div style="font-size:20px;font-weight:800;color:#7DB8F0;margin-top:4px;">${m.tipsYieldPct ?? "—"}% <span style="font-size:12px;color:#9ba9b9;">/ ${m.cashErpPct ?? "—"}%</span></div>
        </td>
      </tr>
      <tr>
        <td style="background:#0d141e;border:1px solid #1e293b;border-radius:10px;padding:12px;width:50%;">
          <div style="font-size:11px;color:#9ba9b9;">${isEn ? "NDX ex-SBC Net Buyback" : "纳指扣 SBC 真实净回购"}</div>
          <div style="font-size:20px;font-weight:800;color:#F2BC60;margin-top:4px;">${m.netBuybackPct ?? "—"}%</div>
        </td>
        <td style="background:#0d141e;border:1px solid #1e293b;border-radius:10px;padding:12px;width:50%;">
          <div style="font-size:11px;color:#9ba9b9;">${isEn ? "DBMF CTA Equity Net" : "DBMF CTA 股指净敞口"}</div>
          <div style="font-size:20px;font-weight:800;color:#5CE0B5;margin-top:4px;">${m.dbmfEquityNetPct ?? "—"}%</div>
        </td>
      </tr>
    </table>

    ${flipRows ? `
    <div style="background:#0d141e;border:1px solid #1e293b;border-radius:12px;padding:14px;margin-bottom:16px;">
      <div style="font-size:12px;font-weight:800;color:#edf2f7;margin-bottom:8px;">${isEn ? "DBMF x KMLM Recent CTA Direction Flips" : "DBMF × KMLM 近期机构趋势翻转"}</div>
      <table width="100%" cellpadding="0" cellspacing="0" style="border-collapse:collapse;font-size:12.5px;">
        ${flipRows}
      </table>
    </div>` : ""}

    <div style="text-align:center;margin:20px 0;">
      <a href="${SITE_ORIGIN}/" style="display:inline-block;background:#5CE0B5;color:#04120D;font-weight:800;text-decoration:none;padding:11px 22px;border-radius:9px;font-size:13.5px;">
        ${isEn ? "Open Wealth Home & Live Charts →" : "打开我的财富与实时终端 →"}
      </a>
      <a href="${SITE_ORIGIN}/?ai=mcp" style="display:inline-block;background:#131d2b;color:#5CE0B5;border:1px solid rgba(92,224,181,0.4);font-weight:700;text-decoration:none;padding:10px 16px;border-radius:9px;font-size:12.5px;margin-left:8px;">
        ${isEn ? "Ask Claude via MCP" : "用 Claude MCP 分析持仓"}
      </a>
    </div>

    <div style="font-size:11px;color:#64748b;border-top:1px solid #1e293b;padding-top:14px;line-height:1.6;">
      ${isEn
        ? "Historical quantitative research & educational reference only; not financial advice (NFA)."
        : "本站及本简报所有数据与模型仅供独立研究与教育参考，不构成任何投资建议（NFA）。"}<br/>
      <a href="${escapeHtml(unsubscribeUrl)}" style="color:#9ba9b9;">${isEn ? "One-click unsubscribe" : "一键退订周五简报"}</a>
    </div>
  </div>
</body>
</html>`;
}

export async function sendEmailViaResend({ to, subject, html } = {}) {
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
  const res = await fetch("https://api.resend.com/emails", {
    method: "POST",
    headers: {
      Authorization: `Bearer ${apiKey}`,
      "Content-Type": "application/json"
    },
    body: JSON.stringify({ from, to: [to], subject, html })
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
  const subjectFor = (loc) =>
    String(loc || "zh").startsWith("en")
      ? `ThesisForge Friday Brief (${snapshot.asOf}) · VIX ${snapshot.market.vix ?? "—"} & CTA Signals`
      : `ThesisForge 周五 30 秒简报 (${snapshot.asOf}) · VIX ${snapshot.market.vix ?? "—"} 与上盾/CTA 信号`;

  if (testRecipient) {
    const cleanEmail = String(testRecipient).trim().toLowerCase();
    const matched = findUserHashByEmail(cleanEmail);
    const personalCockpit = matched
      ? await buildWealthCockpitPayload({
          user: { id: matched.userId, email: matched.email, adminPortfolioHash: matched.userHash },
          loadPortfolioDashboard
        }).catch(() => null)
      : null;
    const html = renderWeeklyDigestHtml({
      snapshot,
      personalCockpit,
      locale,
      unsubscribeUrl: `${SITE_ORIGIN}/api/public/digest/unsubscribe?token=preview`
    });
    if (dryRun) {
      return { ok: true, dryRun: true, recipient: cleanEmail, subject: subjectFor(locale), htmlBytes: html.length };
    }
    const sent = await sendEmailViaResend({ to: cleanEmail, subject: subjectFor(locale), html });
    return { ...sent, isoWeek: snapshot.isoWeek, subject: subjectFor(locale) };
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
    const html = renderWeeklyDigestHtml({
      snapshot,
      personalCockpit,
      locale: sub.locale || "zh",
      unsubscribeUrl: `${SITE_ORIGIN}/api/public/digest/unsubscribe?token=${encodeURIComponent(sub.unsubToken)}`
    });
    if (dryRunMode) {
      sentCount += 1;
      continue;
    }
    const r = await sendEmailViaResend({
      to: sub.email,
      subject: subjectFor(sub.locale || "zh"),
      html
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
