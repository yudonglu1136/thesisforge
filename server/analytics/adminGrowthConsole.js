import {
  listAdminPortfolioUsers,
  readUserPortfolioReport,
  readUserPreferenceRecordByHash
} from "../userPortfolioStore.js";
import { loginActivityStore } from "../loginActivityStore.js";
import { normalizeWealthGoals } from "../portfolioGoalsRoutes.js";
import {
  FOUNDING_MEMBER_SEAT_CAP,
  countFoundingMembers,
  getBillingEnforcementMode
} from "../auth/entitlements.js";
import {
  listActiveDigestSubscribers,
  summarizeDigestSubscribers
} from "../digestSubscriptions.js";
import {
  summarizeBehaviorAnalytics,
  summarizeRetention
} from "./retentionTelemetry.js";

function num(v, fallback = 0) {
  const n = Number(v);
  return Number.isFinite(n) ? n : fallback;
}

function extractPortfolioSnapshotForHash(userHash) {
  try {
    const report = readUserPortfolioReport({ adminPortfolioHash: userHash });
    const payload = report?.payload;
    if (!payload || typeof payload !== "object") return null;

    const aas = Array.isArray(payload.analysisAccounts) ? payload.analysisAccounts : [];
    const positionsMap = new Map();
    let totalNav = 0;
    let totalGross = 0;
    let totalCta = 0;

    if (aas.length > 0) {
      for (const acc of aas) {
        totalNav += num(acc.reportedNav);
        const pos = Array.isArray(acc.positions) ? acc.positions : [];
        for (const p of pos) {
          const cat = String(p.assetCategory || "").trim().toUpperCase();
          if (cat === "CASH" || cat === "ACCRUAL") continue;
          const tk = String(p.ticker || p.symbol || "").trim().toUpperCase();
          if (!tk || tk.startsWith("CASH") || tk.endsWith(".ACCRUAL")) continue;
          const rawMv = p.marketValueBase ?? p.marketValue ?? p.positionValue ?? p.value;
          const fx = num(p.fxRateToBase, 1) || 1;
          const mv = rawMv != null ? num(rawMv) : num(p.localValue) * fx;
          if (mv <= 0) continue;
          totalGross += mv;
          const isCta = ["DBMF", "KMLM", "CTA", "DBMF.PA", "WTMF"].includes(tk);
          if (isCta) totalCta += mv;
          const cur = positionsMap.get(tk) || { ticker: tk, marketValueUsd: 0, isCta };
          cur.marketValueUsd += mv;
          positionsMap.set(tk, cur);
        }
      }
    }
    if (positionsMap.size === 0 && Array.isArray(payload.holdings)) {
      if (totalNav <= 0) {
        totalNav = num(payload.summary?.nav ?? payload.summary?.totalNav ?? payload.nav);
      }
      for (const h of payload.holdings) {
        const cat = String(h.assetCategory || h.sector || "").trim().toUpperCase();
        if (cat === "CASH" || cat === "ACCRUAL") continue;
        const tk = String(h.ticker || h.symbol || "").trim().toUpperCase();
        if (!tk || tk.startsWith("CASH") || tk.endsWith(".ACCRUAL")) continue;
        const rawMv = h.marketValueUsd ?? h.marketValue ?? h.value;
        const fx = num(h.fxRateToBase, 1) || 1;
        const mv = rawMv != null ? num(rawMv) : num(h.localValue) * fx;
        if (mv <= 0) continue;
        totalGross += mv;
        const isCta = ["DBMF", "KMLM", "CTA", "DBMF.PA", "WTMF"].includes(tk);
        if (isCta) totalCta += mv;
        const cur = positionsMap.get(tk) || { ticker: tk, marketValueUsd: 0, isCta };
        cur.marketValueUsd += mv;
        positionsMap.set(tk, cur);
      }
    }

    const denom = totalNav > 0 ? totalNav : totalGross;
    const topHoldings = [...positionsMap.values()]
      .sort((a, b) => b.marketValueUsd - a.marketValueUsd)
      .slice(0, 6)
      .map((h) => ({
        ticker: h.ticker,
        marketValueUsd: Math.round(h.marketValueUsd),
        weightPct: denom > 0 ? Number(((h.marketValueUsd / denom) * 100).toFixed(1)) : 0,
        isCta: h.isCta
      }));

    return {
      consolidatedNavUsd: Math.round(totalNav),
      holdingsCount: positionsMap.size,
      leverage: totalNav > 0 && totalGross > 0 ? Number((totalGross / totalNav).toFixed(2)) : 1.0,
      ctaPct: totalNav > 0 ? Number(((totalCta / totalNav) * 100).toFixed(1)) : 0,
      topHoldings,
      allTickers: [...positionsMap.keys()],
      reportUpdatedAt: String(report?.updatedAt || "")
    };
  } catch {
    return null;
  }
}

function buildActionableInsights({ retention, behavior, userStats, aggregateHoldings, billingMode }) {
  const insights = [];
  const totalVisitors = behavior.returningSummary.totalActors;
  const retRate = behavior.returningSummary.returningRatePct;

  // 1. Top stickiest feature insight
  const stickyCandidates = behavior.featureHeat.filter((f) => f.uniqueUsers >= 1);
  const topSticky = [...stickyCandidates].sort((a, b) => b.returningRatePct - a.returningRatePct || b.uniqueUsers - a.uniqueUsers)[0];
  if (topSticky) {
    insights.push({
      id: "sticky_hook",
      tone: "mint",
      tagZh: "留存引擎",
      tagEn: "Top Retention Hook",
      titleZh: `「${topSticky.labelZh}」是最能留住回头客的功能（回头率 ${topSticky.returningRatePct}%）`,
      titleEn: `"${topSticky.labelEn}" drives the strongest returning rate (${topSticky.returningRatePct}%)`,
      actionZh: `近期有 ${topSticky.uniqueUsers} 位用户用过该功能，建议把该模块的入口与分享结果卡放到首页/推文最显眼的位置，拉高整体复访率。`,
      actionEn: `${topSticky.uniqueUsers} users engaged here. Feature this workflow prominently in onboarding and X posts to lift overall return visits.`
    });
  } else {
    insights.push({
      id: "seed_traffic",
      tone: "sky",
      tagZh: "冷启动获客",
      tagEn: "Early Acquisition",
      titleZh: "当前处于免费圈人冷启动期，先通过演示视频与 13F/退休测算把首批真实访客引流进来",
      titleEn: "Early free-acquisition phase — drive initial traffic via demo videos & retirement stress tests",
      actionZh: "发出中英文实盘演示视频后，每天只需看「回头客占比」与「退休/IBKR 建档率」两个核心信号即可判断留存是否跑通。",
      actionEn: "After publishing the demo videos, watch Returning Visitor % and Plan/IBKR Setup Rate daily to validate product-market fit."
    });
  }

  // 2. Biggest funnel drop-off insight
  const fc = behavior.funnelCounts;
  if (fc.visitors >= 5 && fc.signedIn < fc.visitors * 0.2) {
    const gap = fc.visitors - fc.signedIn;
    insights.push({
      id: "funnel_login_gap",
      tone: "amber",
      tagZh: "优化优先项",
      tagEn: "Biggest Funnel Leak",
      titleZh: `访客 → 注册登录转化偏低（${fc.visitors} 访客中仅 ${fc.signedIn} 人建档，流失 ${gap} 人）`,
      titleEn: `Visitor → Sign-up conversion is low (${fc.signedIn}/${fc.visitors} signed in)`,
      actionZh: "大多数访客测完退休或看完大师持仓就离开了，建议在「45年退休评级卡」和「保存分年规划」处强化「一键登录永久保存进度 + 每周五自动发周报」。",
      actionEn: "Most visitors try calculators without saving. Add a one-click 'Save my plan + Friday report' prompt right on the 45Y Grade Card."
    });
  } else if (userStats.registeredUsers > 0 && userStats.ibkrLinked < userStats.registeredUsers * 0.4) {
    insights.push({
      id: "funnel_ibkr_gap",
      tone: "amber",
      tagZh: "激活优化",
      tagEn: "Activation Lever",
      titleZh: `已注册 ${userStats.registeredUsers} 人中，已有 ${userStats.ibkrLinked} 人连接 IBKR、${userStats.goalConfigured} 人设好退休规划`,
      titleEn: `${userStats.ibkrLinked} of ${userStats.registeredUsers} registered users linked IBKR (${userStats.goalConfigured} set retirement plans)`,
      actionZh: "对尚未连 IBKR 的注册用户，先引导他们用 30 秒手工录入建档，并在周五周报里附带 IBKR 一键同步教程，能显著提高周留存。",
      actionEn: "Nudge non-linked members with the 30-second quick-start ledger and include the IBKR Flex setup guide inside the Friday digest."
    });
  }

  // 3. Portfolio & ticker demand insight
  const topH = aggregateHoldings.slice(0, 4).map((h) => `${h.ticker}(${h.holderPct}%)`).join(" · ");
  const topT = behavior.topTickers.slice(0, 4).map((t) => t.symbol).join(" / ");
  if (topH || topT) {
    insights.push({
      id: "portfolio_demand",
      tone: "sky",
      tagZh: "持仓与选股需求",
      tagEn: "Real Portfolio Demand",
      titleZh: topH ? `实盘用户最集中持仓：${topH}` : `访客最爱搜索标的：${topT}`,
      titleEn: topH ? `Most common live holdings: ${topH}` : `Top searched tickers: ${topT}`,
      actionZh: topT
        ? `热搜标的（${topT}）叠加实盘高占比持仓，可以直接作为你接下来 X 内容选题和 Pro 深度预警（财报/分红/对冲阈值）的首发覆盖标的。`
        : "实盘用户的真实仓位结构是极佳的产品罗盘：重点围绕他们重仓标的优化被动收入日历、杠杆护盾与季度再平衡提醒。",
      actionEn: "Use these real holdings & top-searched tickers to guide your X content pipeline and prioritize Pro alert coverage."
    });
  }

  // 4. Monetization timing & pricing signal
  const wau = retention.wau;
  const pql = Math.max(retention.pqlCount, userStats.ibkrLinked + userStats.returningUsers);
  const ready = wau >= 300 && retRate >= 20 && userStats.ibkrLinked >= 20;
  insights.push({
    id: "monetization_verdict",
    tone: ready ? "mint" : "lilac",
    tagZh: "收费时机判断",
    tagEn: "Monetization Readiness",
    titleZh: ready
      ? `已具备开启首批早鸟收费条件（当前模式 ${billingMode}）`
      : `继续保持免费圈人（当前 ${billingMode} · 周活 ${wau} · 实盘连户 ${userStats.ibkrLinked} · 回头率 ${retRate}%）`,
    titleEn: ready
      ? `Ready to test Early-Bird Pro monetization (mode: ${billingMode})`
      : `Stay free-first to build habit (WAU ${wau} · IBKR linked ${userStats.ibkrLinked} · Returning ${retRate}%)`,
    actionZh: ready
      ? "建议优先对「多账户 IBKR 自动聚合 + 周五定制周报 + Claude MCP 私有持仓接口」开启 $99/年早鸟 Pro，基础退休模拟与 13F 保持永久免费获客。"
      : "建议当「周活跃 ≥ 300、回头客占比 ≥ 20%、真实连户/深度规划 ≥ 20–50 人」时再切 Pro 收费；现阶段每多留住一个真实连户回头客，后续付费转化率越高。",
    actionEn: ready
      ? "Monetize Multi-Account IBKR Aggregation + Friday Custom Digest + Private Claude MCP at $99/yr Early-Bird while keeping Retirement Simulator free."
      : "Wait until WAU ≥ 300, returning rate ≥ 20%, and ≥ 20–50 linked/planned portfolios before turning on paid gates."
  });

  return insights;
}

export function buildAdminGrowthConsole({ days = 30 } = {}) {
  const windowDays = Math.max(7, Math.min(365, Number(days) || 30));
  const retention = summarizeRetention();
  const behavior = summarizeBehaviorAnalytics({ days: windowDays });
  const portfolioDir = listAdminPortfolioUsers();
  const loginList = loginActivityStore().list({ page: 1, pageSize: 50 });
  const digestSummary = summarizeDigestSubscribers();
  const activeSubscribers = listActiveDigestSubscribers();
  const billingMode = getBillingEnforcementMode();
  const foundingCount = countFoundingMembers();

  // Merge login-activity timestamps by email for completeness
  const loginByEmail = new Map(
    (loginList.users || []).map((u) => [String(u.email || "").toLowerCase(), u])
  );

  const nowMs = Date.now();
  const sevenDaysMs = 7 * 86_400_000;
  const holdingsAcrossUsers = new Map();
  let linkedCount = 0;
  let goalCount = 0;
  let returningRegCount = 0;
  let new7dCount = 0;
  let totalAumUsd = 0;
  let digestOptInUsers = 0;
  const goalTargets = [];
  const retireAges = [];
  let leveragedUsers = 0;
  let ctaUsers = 0;

  const enrichedUsers = (portfolioDir.users || []).map((u) => {
    const hash = u.userHash;
    const emailLower = String(u.email || "").toLowerCase();
    const loginRec = loginByEmail.get(emailLower) || null;
    const goalsRec = readUserPreferenceRecordByHash(hash, "wealth_goals");
    const goals = normalizeWealthGoals(goalsRec?.value || {}, goalsRec?.updatedAt || "");
    const entRec = readUserPreferenceRecordByHash(hash, "entitlements");
    const tier = String(entRec?.value?.tier || "free");
    const snap = extractPortfolioSnapshotForHash(hash);
    const beh = behavior.perUserSummary[hash] || null;

    const firstSeenAt = u.firstSeenAt || loginRec?.firstSeenAt || beh?.firstEventDay || "";
    const lastSeenAt = [u.lastSeenAt, loginRec?.lastSeenAt, beh?.lastEventAt].filter(Boolean).sort().pop() || "";
    const lastSignInAt = u.lastSignInAt || loginRec?.lastSignInAt || "";

    const navUsd = Math.max(num(snap?.consolidatedNavUsd), num(u.nav?.latestValue), num(goals.quickStartInitialNavUsd));
    const isLinked = u.connection?.status === "linked" || num(u.connection?.accountCount) > 0;
    const hasGoals = Boolean(goals.configured);

    // Returning check: telemetry >= 2 active days OR (firstSeen & lastSeen span >= 20 hours)
    const spanMs = firstSeenAt && lastSeenAt ? Math.max(0, Date.parse(lastSeenAt) - Date.parse(firstSeenAt)) : 0;
    const isReturning = Boolean(beh?.isReturning) || spanMs >= 20 * 3600 * 1000;
    const isNew7d = firstSeenAt ? (nowMs - Date.parse(firstSeenAt)) <= sevenDaysMs : false;

    if (isLinked) linkedCount += 1;
    if (hasGoals) {
      goalCount += 1;
      if (num(goals.targetRetirementNavUsd) > 0) goalTargets.push(num(goals.targetRetirementNavUsd));
      if (num(goals.targetRetireAge) > 0) retireAges.push(num(goals.targetRetireAge));
      if (goals.weeklyDigestEnabled) digestOptInUsers += 1;
    }
    if (isReturning) returningRegCount += 1;
    if (isNew7d) new7dCount += 1;
    if (navUsd > 0) totalAumUsd += navUsd;

    if (snap && snap.holdingsCount > 0) {
      if (snap.leverage > 1.03) leveragedUsers += 1;
      if (snap.ctaPct >= 1.0) ctaUsers += 1;
      for (const h of snap.topHoldings) {
        const cur = holdingsAcrossUsers.get(h.ticker) || { ticker: h.ticker, holders: 0, totalValueUsd: 0 };
        cur.holders += 1;
        cur.totalValueUsd += h.marketValueUsd;
        holdingsAcrossUsers.set(h.ticker, cur);
      }
    }

    let segment = "one_day_risk";
    if (isLinked && isReturning) segment = "power_ibkr";
    else if (isLinked) segment = "ibkr_linked";
    else if (hasGoals && isReturning) segment = "active_planner";
    else if (isReturning) segment = "returning";
    else if (isNew7d) segment = "new_7d";

    return {
      userHash: hash,
      email: u.email || "",
      name: u.name || u.email || `User ${hash.slice(0, 6)}`,
      provider: u.provider || "",
      tier,
      segment,
      isLinked,
      hasGoals,
      isReturning,
      isNew7d,
      firstSeenAt,
      lastSeenAt,
      lastSignInAt,
      accountCount: num(u.connection?.accountCount),
      connectionStatus: String(u.connection?.status || "not_configured"),
      navUsd: Math.round(navUsd),
      leverage: snap?.leverage ?? 1.0,
      ctaPct: snap?.ctaPct ?? 0,
      holdingsCount: snap?.holdingsCount ?? 0,
      topHoldings: snap?.topHoldings || [],
      goals: {
        configured: hasGoals,
        age: goals.age,
        targetRetireAge: goals.targetRetireAge,
        annualDepositTargetUsd: goals.annualDepositTargetUsd,
        targetRetirementNavUsd: goals.targetRetirementNavUsd,
        annualExpenseUsd: goals.annualExpenseUsd,
        depositStopYear: goals.depositStopYear,
        weeklyDigestEnabled: goals.weeklyDigestEnabled
      },
      behavior: {
        activeDays: beh?.activeDays || (isReturning ? 2 : (lastSeenAt ? 1 : 0)),
        totalEvents: beh?.totalEvents || 0,
        topTab: beh?.topTab || (isLinked ? "wealth" : (hasGoals ? "plan" : "unknown")),
        recentTickers: beh?.recentTickers || [],
        usedPlan: Boolean(beh?.usedPlan || hasGoals),
        usedCrash: Boolean(beh?.usedCrash),
        usedMcp: Boolean(beh?.usedMcp),
        source: beh?.source || "direct",
        campaign: beh?.campaign || "",
        device: beh?.device || "unknown",
        locale: beh?.locale || ""
      }
    };
  });

  // Sort users: most recently active / highest intent first
  enrichedUsers.sort((a, b) => {
    const tDiff = (Date.parse(b.lastSeenAt || b.lastSignInAt || "") || 0) - (Date.parse(a.lastSeenAt || a.lastSignInAt || "") || 0);
    if (tDiff !== 0) return tDiff;
    return b.navUsd - a.navUsd;
  });

  const denomHolders = Math.max(1, linkedCount || enrichedUsers.filter((u) => u.holdingsCount > 0).length);
  const aggregateHoldings = [...holdingsAcrossUsers.values()]
    .map((h) => ({
      ticker: h.ticker,
      holders: h.holders,
      holderPct: Number(((h.holders / denomHolders) * 100).toFixed(0)),
      totalValueUsd: Math.round(h.totalValueUsd)
    }))
    .sort((a, b) => b.holders - a.holders || b.totalValueUsd - a.totalValueUsd)
    .slice(0, 12);

  const median = (arr) => {
    if (!arr.length) return 0;
    const s = [...arr].sort((a, b) => a - b);
    const m = Math.floor(s.length / 2);
    return s.length % 2 ? s[m] : (s[m - 1] + s[m]) / 2;
  };

  const userStats = {
    registeredUsers: enrichedUsers.length,
    ibkrLinked: linkedCount,
    goalConfigured: goalCount,
    returningUsers: returningRegCount,
    newLast7d: new7dCount,
    digestOptInUsers,
    totalAumUsd: Math.round(totalAumUsd),
    medianGoalUsd: Math.round(median(goalTargets)),
    medianRetireAge: Math.round(median(retireAges)),
    leveragedUsers,
    ctaUsers
  };

  const totalVisitors = Math.max(behavior.funnelCounts.visitors, enrichedUsers.length);
  const funnelSteps = [
    {
      id: "visitors",
      labelZh: "来到网站（独立访客）",
      labelEn: "Visited Site (Unique)",
      count: totalVisitors
    },
    {
      id: "engaged",
      labelZh: "深度试用（查财报 / 测退休 / 看宏观）",
      labelEn: "Engaged (Used Core Tools)",
      count: Math.max(behavior.funnelCounts.engaged, goalCount + linkedCount)
    },
    {
      id: "signed_in",
      labelZh: "登录建档（已注册账号）",
      labelEn: "Signed In (Account Created)",
      count: Math.max(behavior.funnelCounts.signedIn, enrichedUsers.length)
    },
    {
      id: "configured",
      labelZh: "深度配置（设退休目标或连 IBKR）",
      labelEn: "Configured (Plan or IBKR)",
      count: Math.max(behavior.funnelCounts.configured, Math.max(goalCount, linkedCount))
    },
    {
      id: "returning",
      labelZh: "多日回头客（跨天回访）",
      labelEn: "Returning (Multi-Day)",
      count: Math.max(behavior.funnelCounts.returning, returningRegCount)
    },
    {
      id: "pql",
      labelZh: "准付费高意向（高频 / 实盘 / 订阅）",
      labelEn: "High-Intent PQL",
      count: Math.max(retention.pqlCount, linkedCount)
    }
  ].map((step, idx, arr) => {
    const base = Math.max(1, arr[0].count);
    const prev = idx === 0 ? base : Math.max(1, arr[idx - 1].count);
    return {
      ...step,
      pctOfTop: Number(Math.min(100, (step.count / base) * 100).toFixed(1)),
      stepConversionPct: idx === 0 ? 100 : Number(Math.min(100, (step.count / prev) * 100).toFixed(1))
    };
  });

  const insights = buildActionableInsights({
    retention,
    behavior,
    userStats,
    aggregateHoldings,
    billingMode
  });

  // Digest subscriber summary with recent list (last 20)
  const sevenDaysAgoIso = new Date(nowMs - sevenDaysMs).toISOString();
  const digestNew7d = activeSubscribers.filter((s) => String(s.createdAt || "") >= sevenDaysAgoIso).length;

  return {
    ok: true,
    generatedAt: new Date().toISOString(),
    windowDays,
    billingEnforcementMode: billingMode,
    overview: {
      dau: retention.dau,
      wau: retention.wau,
      mau: retention.mau,
      wauMauRatioPct: retention.wauMauRatioPct,
      d1Pct: retention.retention.d1.pct,
      d7Pct: retention.retention.d7.pct,
      d30Pct: retention.retention.d30.pct,
      returningActors: behavior.returningSummary.returningActors,
      totalWindowActors: behavior.returningSummary.totalActors,
      returningRatePct: behavior.returningSummary.returningRatePct,
      avgActiveDays: behavior.returningSummary.avgActiveDays,
      pqlCount: Math.max(retention.pqlCount, linkedCount),
      foundingMembers: foundingCount,
      foundingCap: FOUNDING_MEMBER_SEAT_CAP,
      mcpCalls7d: retention.mcpTelemetry.callsLast7d,
      mcpTotalCalls: retention.mcpTelemetry.totalCalls,
      copyForClaude30d: retention.mcpTelemetry.copyForClaude30d,
      ...userStats
    },
    readiness: {
      targetWau: 500,
      currentWau: retention.wau,
      targetReturningPct: 20,
      currentReturningPct: behavior.returningSummary.returningRatePct,
      targetLinkedOrPlanned: 30,
      currentLinkedOrPlanned: Math.max(linkedCount, goalCount),
      targetPql: 100,
      currentPql: Math.max(retention.pqlCount, linkedCount),
      readyForProLaunch: retention.wau >= 300 && behavior.returningSummary.returningRatePct >= 20 && Math.max(linkedCount, goalCount) >= 20
    },
    dailySeries: behavior.dailySeries,
    funnel: funnelSteps,
    acquisition: {
      channels: behavior.channels,
      campaigns: behavior.campaigns,
      devices: behavior.devices,
      locales: behavior.locales
    },
    featureHeat: behavior.featureHeat,
    topTickers: behavior.topTickers,
    topGurus: behavior.topGurus,
    aggregateHoldings,
    insights,
    users: enrichedUsers,
    digest: {
      total: digestSummary.total,
      active: digestSummary.active,
      newLast7d: digestNew7d,
      recentSubscribers: activeSubscribers
        .slice(-20)
        .reverse()
        .map((s) => ({
          email: s.email,
          locale: s.locale,
          watchedTickers: s.watchedTickers,
          followedGurus: s.followedGurus,
          createdAt: s.createdAt
        }))
    }
  };
}

export function mountAdminGrowthConsoleRoutes(app) {
  app.get("/api/admin/growth-console", (request, response) => {
    response.setHeader("Cache-Control", "no-store");
    try {
      const days = Number(request.query?.days || 30);
      response.json(buildAdminGrowthConsole({ days }));
    } catch (error) {
      response.status(500).json({
        error: "admin_growth_console_failed",
        message: error?.message || "Failed to build growth console."
      });
    }
  });
}
