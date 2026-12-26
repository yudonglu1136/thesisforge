import crypto from "node:crypto";
import fs from "node:fs";
import path from "node:path";
import { DatabaseSync } from "node:sqlite";
import { resolveUserDataPaths } from "../userDataPaths.js";
import { summarizeDigestSubscribers } from "../digestSubscriptions.js";
import { brokerOwnerHash } from "../userPortfolioStore.js";

const ALLOWED_EVENTS = new Set([
  "page_view",
  "tab_switch",
  "macro_view_toggle",
  "macro_scope_switch",
  "fire_simulate",
  "fire_preset",
  "planner_mode_switch",
  "lifecycle_calc",
  "v5_import_ibkr",
  "multiyear_schedule_open",
  "crash_replay_open",
  "safety_matrix_open",
  "holdings_view",
  "allocation_view",
  "passive_income_view",
  "reconcile_view",
  "ibkr_connected",
  "ibkr_sync_success",
  "copycat_view",
  "ticker_lookup",
  "dynamic_financials_view",
  "stock_financials_open",
  "smart_money_tab",
  "pulse_subtab_switch",
  "guru_dossier_open",
  "plan_sync_goal",
  "guru_follow",
  "ticker_watch",
  "toolbox_click",
  "digest_subscribe",
  "digest_subscribed",
  "fire_to_portfolio_sync",
  "plan_d_lab_open",
  "portfolio_demo_view",
  "portfolio_quickstart",
  "portfolio_deposit_add",
  "goal_saved",
  "share_card_export",
  "digest_opt_in",
  "login_success",
  "mcp_tool_call",
  "mcp_modal_open",
  "copy_for_claude",
  "share_link_copied",
  "fire_grade_export",
  "pricing_intent_click"
]);

const ALLOWED_TABS = new Set([
  "pulse",
  "smart_money",
  "plan",
  "wealth",
  "mcp",
  "radar",
  "fire",
  "copycat",
  "portfolio",
  "admin",
  "unknown"
]);

const ALLOWED_SOURCES = new Set(["x", "youtube", "search", "direct", "mcp", "referral", "other"]);
const ALLOWED_DEVICES = new Set(["mobile", "desktop", "unknown"]);
const RATE_WINDOW_MS = 60_000;
const MAX_EVENTS_PER_MIN = 100;

let cachedDbPath = "";
let cachedDb = null;
const rateBuckets = new Map();

function resolveTelemetryDbPath() {
  if (process.env.TELEMETRY_DB_PATH) {
    return path.resolve(process.env.TELEMETRY_DB_PATH);
  }
  const paths = resolveUserDataPaths();
  return path.join(path.dirname(paths.research), "retention-telemetry.sqlite");
}

function openTelemetryDb() {
  const dbPath = resolveTelemetryDbPath();
  if (cachedDb && cachedDbPath === dbPath) return cachedDb;
  if (cachedDb) {
    try { cachedDb.close(); } catch {}
    cachedDb = null;
  }
  fs.mkdirSync(path.dirname(dbPath), { recursive: true });
  const db = new DatabaseSync(dbPath);
  db.exec(`
    PRAGMA journal_mode = WAL;
    PRAGMA synchronous = NORMAL;
    CREATE TABLE IF NOT EXISTS telemetry_events (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      day TEXT NOT NULL,
      visitor_id TEXT NOT NULL,
      user_hash TEXT,
      event TEXT NOT NULL,
      tab TEXT NOT NULL,
      detail TEXT,
      locale TEXT,
      currency TEXT,
      source TEXT DEFAULT '',
      campaign TEXT DEFAULT '',
      device TEXT DEFAULT '',
      created_at TEXT NOT NULL
    );
    CREATE INDEX IF NOT EXISTS idx_telemetry_day ON telemetry_events(day);
    CREATE INDEX IF NOT EXISTS idx_telemetry_visitor_day ON telemetry_events(visitor_id, day);
    CREATE INDEX IF NOT EXISTS idx_telemetry_event_day ON telemetry_events(event, day);
    CREATE INDEX IF NOT EXISTS idx_telemetry_user_hash_day ON telemetry_events(user_hash, day);
  `);
  // Non-breaking additive migration for older SQLite databases
  const cols = new Set(
    db.prepare("PRAGMA table_info(telemetry_events)").all().map((c) => String(c.name || "").toLowerCase())
  );
  if (!cols.has("source")) {
    try { db.exec("ALTER TABLE telemetry_events ADD COLUMN source TEXT DEFAULT ''"); } catch {}
  }
  if (!cols.has("campaign")) {
    try { db.exec("ALTER TABLE telemetry_events ADD COLUMN campaign TEXT DEFAULT ''"); } catch {}
  }
  if (!cols.has("device")) {
    try { db.exec("ALTER TABLE telemetry_events ADD COLUMN device TEXT DEFAULT ''"); } catch {}
  }
  cachedDb = db;
  cachedDbPath = dbPath;
  return db;
}

export function resetTelemetryDbForTests() {
  if (cachedDb) {
    try { cachedDb.close(); } catch {}
    cachedDb = null;
    cachedDbPath = "";
  }
  rateBuckets.clear();
}

function clientIp(request) {
  const fwd = String(request.headers?.["x-forwarded-for"] || "").split(",")[0].trim();
  return fwd || String(request.ip || request.socket?.remoteAddress || "unknown");
}

function checkRateLimit(ip, nowMs = Date.now()) {
  const existing = rateBuckets.get(ip);
  if (!existing || existing.resetAt <= nowMs) {
    rateBuckets.set(ip, { count: 1, resetAt: nowMs + RATE_WINDOW_MS });
    if (rateBuckets.size > 4096) {
      for (const [k, v] of rateBuckets.entries()) {
        if (v.resetAt <= nowMs) rateBuckets.delete(k);
      }
    }
    return true;
  }
  existing.count += 1;
  return existing.count <= MAX_EVENTS_PER_MIN;
}

function utcDay(date = new Date()) {
  return date.toISOString().slice(0, 10);
}

function shiftUtcDay(dayStr, deltaDays) {
  const d = new Date(`${dayStr}T00:00:00Z`);
  d.setUTCDate(d.getUTCDate() + deltaDays);
  return d.toISOString().slice(0, 10);
}

export function normalizeTelemetryUserHash(raw) {
  const s = String(raw || "").trim();
  if (!s) return null;
  if (/^[a-f0-9]{40}$/i.test(s)) return s.toLowerCase();
  // Frontend passes Supabase user UUID — hash it identically to portfolio-admin.sqlite user_hash!
  try {
    return brokerOwnerHash({ id: s });
  } catch {
    return null;
  }
}

export function sanitizeTrafficCampaign(rawCampaign = "") {
  return String(rawCampaign || "")
    .trim()
    .toLowerCase()
    .replace(/[^a-z0-9_.-]/g, "")
    .slice(0, 48);
}

export function classifyTrafficSource(rawSource = "", refererHeader = "") {
  const s = String(rawSource || "").trim().toLowerCase();
  if (ALLOWED_SOURCES.has(s)) return s;
  const hay = `${s} ${String(refererHeader || "").toLowerCase()}`;
  if (/(x\.com|twitter\.com|t\.co|utm_source=x|source=x)/.test(hay)) return "x";
  if (/(youtube\.com|youtu\.be|utm_source=youtube|source=youtube|\byoutube\b|\byt\b)/.test(hay)) return "youtube";
  if (/(google\.|bing\.|duckduckgo\.|baidu\.|chatgpt\.|perplexity\.|claude\.ai)/.test(hay)) return "search";
  if (/(mcp|smithery|glama|pulsemcp|cursor)/.test(hay)) return "mcp";
  if (/https?:\/\//.test(hay) && !hay.includes("thesisforge.tech") && !hay.includes("127.0.0.1") && !hay.includes("localhost")) {
    return "referral";
  }
  return "direct";
}

export function classifyDeviceType(rawDevice = "", userAgent = "") {
  const d = String(rawDevice || "").trim().toLowerCase();
  if (ALLOWED_DEVICES.has(d) && d !== "unknown") return d;
  const ua = String(userAgent || "").toLowerCase();
  if (!ua) return "unknown";
  if (/(iphone|ipad|ipod|android|mobile|harmonyos|micromessenger)/.test(ua)) return "mobile";
  return "desktop";
}

export function buildAnonymousVisitorId({ ip, userAgent, clientVisitorId, day }) {
  const salt = String(process.env.TELEMETRY_HASH_SALT || "thesisforge-open-terminal-v1");
  const stableClient = String(clientVisitorId || "").trim().slice(0, 64);
  const material = stableClient
    ? `cid:${stableClient}`
    : `day:${day}|ip:${ip}|ua:${String(userAgent || "").slice(0, 120)}`;
  return crypto.createHash("sha256").update(`${salt}|${material}`).digest("hex").slice(0, 24);
}

export function recordTelemetryEvent({
  visitorId,
  userHash = null,
  event,
  tab = "unknown",
  detail = "",
  locale = "",
  currency = "",
  source = "",
  campaign = "",
  device = "",
  day = utcDay(),
  createdAt = new Date().toISOString()
}) {
  const cleanEvent = String(event || "").trim().toLowerCase();
  if (!ALLOWED_EVENTS.has(cleanEvent)) {
    return { ok: false, error: "unsupported_event" };
  }
  const cleanTab = ALLOWED_TABS.has(String(tab || "").trim().toLowerCase())
    ? String(tab).trim().toLowerCase()
    : "unknown";
  const cleanDetail = String(detail || "").replace(/[^a-zA-Z0-9_.:/-]/g, "").slice(0, 64);
  const cleanLocale = ["zh", "en"].includes(String(locale || "").toLowerCase())
    ? String(locale).toLowerCase()
    : "";
  const cleanCurrency = ["USD", "CNY"].includes(String(currency || "").toUpperCase())
    ? String(currency).toUpperCase()
    : "";
  const cleanUserHash = normalizeTelemetryUserHash(userHash);
  const cleanSource = ALLOWED_SOURCES.has(String(source || "").toLowerCase())
    ? String(source).toLowerCase()
    : "";
  const cleanCampaign = sanitizeTrafficCampaign(campaign);
  const cleanDevice = ALLOWED_DEVICES.has(String(device || "").toLowerCase())
    ? String(device).toLowerCase()
    : "";

  const db = openTelemetryDb();
  db.prepare(`
    INSERT INTO telemetry_events (day, visitor_id, user_hash, event, tab, detail, locale, currency, source, campaign, device, created_at)
    VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
  `).run(
    day,
    String(visitorId || "anon").slice(0, 32),
    cleanUserHash,
    cleanEvent,
    cleanTab,
    cleanDetail,
    cleanLocale,
    cleanCurrency,
    cleanSource,
    cleanCampaign,
    cleanDevice,
    createdAt
  );
  return { ok: true };
}

export function summarizeRetention({ asOfDay = utcDay() } = {}) {
  const db = openTelemetryDb();
  const day7Start = shiftUtcDay(asOfDay, -6);
  const day28Start = shiftUtcDay(asOfDay, -27);
  const day30Start = shiftUtcDay(asOfDay, -29);

  const distinctVisitors = (startDay, endDay) =>
    Number(
      db.prepare(`
        SELECT COUNT(DISTINCT COALESCE(user_hash, visitor_id)) AS n
        FROM telemetry_events
        WHERE day >= ? AND day <= ?
      `).get(startDay, endDay)?.n || 0
    );

  const dau = distinctVisitors(asOfDay, asOfDay);
  const wau = distinctVisitors(day7Start, asOfDay);
  const mau = distinctVisitors(day30Start, asOfDay);
  const wauMauRatioPct = mau > 0 ? Number(((wau / mau) * 100).toFixed(1)) : 0;

  const cohortWindowStart = shiftUtcDay(asOfDay, -60);
  const rows = db.prepare(`
    SELECT COALESCE(user_hash, visitor_id) AS actor, day
    FROM telemetry_events
    WHERE day >= ? AND day <= ?
    GROUP BY actor, day
  `).all(cohortWindowStart, asOfDay);

  const actorDays = new Map();
  for (const row of rows) {
    if (!actorDays.has(row.actor)) actorDays.set(row.actor, new Set());
    actorDays.get(row.actor).add(row.day);
  }

  function computeDayRetention(offsetDays) {
    let eligible = 0;
    let retained = 0;
    for (const daysSet of actorDays.values()) {
      const sorted = [...daysSet].sort();
      const firstDay = sorted[0];
      const targetDay = shiftUtcDay(firstDay, offsetDays);
      if (targetDay > asOfDay) continue;
      eligible += 1;
      if (daysSet.has(targetDay)) retained += 1;
    }
    return {
      eligible,
      retained,
      pct: eligible > 0 ? Number(((retained / eligible) * 100).toFixed(1)) : 0
    };
  }

  const d1 = computeDayRetention(1);
  const d7 = computeDayRetention(7);
  const d30 = computeDayRetention(30);

  const tabRows = db.prepare(`
    SELECT tab, COUNT(*) AS events, COUNT(DISTINCT COALESCE(user_hash, visitor_id)) AS actors
    FROM telemetry_events
    WHERE day >= ? AND day <= ?
    GROUP BY tab
    ORDER BY events DESC
  `).all(day30Start, asOfDay);

  const eventRows = db.prepare(`
    SELECT event, COUNT(*) AS events, COUNT(DISTINCT COALESCE(user_hash, visitor_id)) AS actors
    FROM telemetry_events
    WHERE day >= ? AND day <= ?
    GROUP BY event
    ORDER BY events DESC
  `).all(day30Start, asOfDay);

  const eventMap = Object.fromEntries(eventRows.map((r) => [r.event, { events: Number(r.events), actors: Number(r.actors) }]));

  const pqlRows = db.prepare(`
    SELECT COALESCE(user_hash, visitor_id) AS actor,
           COUNT(DISTINCT day) AS active_days,
           SUM(CASE WHEN event = 'goal_saved' THEN 1 ELSE 0 END) AS goal_saves,
           SUM(CASE WHEN event = 'portfolio_deposit_add' THEN 1 ELSE 0 END) AS deposits,
           SUM(CASE WHEN event = 'ibkr_connected' THEN 1 ELSE 0 END) AS ibkr_links
    FROM telemetry_events
    WHERE day >= ? AND day <= ?
    GROUP BY actor
  `).all(day28Start, asOfDay);

  let pqlCount = 0;
  for (const r of pqlRows) {
    if (Number(r.active_days) >= 3 || Number(r.goal_saves) >= 1 || Number(r.deposits) >= 2 || Number(r.ibkr_links) >= 1) {
      pqlCount += 1;
    }
  }

  const mcpTotalRow = db.prepare(`SELECT COUNT(*) AS n FROM telemetry_events WHERE event = 'mcp_tool_call'`).get();
  const mcp7dRow = db.prepare(`
    SELECT COUNT(*) AS n, COUNT(DISTINCT COALESCE(user_hash, visitor_id)) AS actors
    FROM telemetry_events
    WHERE event = 'mcp_tool_call' AND day >= ? AND day <= ?
  `).get(day7Start, asOfDay);

  return {
    ok: true,
    asOfDay,
    dau,
    wau,
    mau,
    wauMauRatioPct,
    retention: { d1, d7, d30 },
    moduleHeat: tabRows.map((r) => ({
      tab: r.tab,
      events: Number(r.events),
      uniqueActors: Number(r.actors)
    })),
    events30d: eventMap,
    mcpTelemetry: {
      totalCalls: Number(mcpTotalRow?.n || 0),
      callsLast7d: Number(mcp7dRow?.n || 0),
      actorsLast7d: Number(mcp7dRow?.actors || 0),
      copyForClaude30d: eventMap.copy_for_claude?.events || 0,
      shareLinks30d: eventMap.share_link_copied?.events || 0
    },
    funnel30d: {
      uniqueVisitors: mau,
      loginSuccess: eventMap.login_success?.actors || 0,
      portfolioQuickstart: eventMap.portfolio_quickstart?.actors || 0,
      goalSaved: eventMap.goal_saved?.actors || 0,
      depositAdded: eventMap.portfolio_deposit_add?.actors || 0,
      shareCardExport: eventMap.share_card_export?.actors || 0,
      fireGradeExport: eventMap.fire_grade_export?.actors || 0,
      copyForClaude: eventMap.copy_for_claude?.actors || 0,
      mcpModalOpen: eventMap.mcp_modal_open?.actors || 0,
      digestOptIn: eventMap.digest_opt_in?.actors || 0,
      digestSubscribe: eventMap.digest_subscribe?.actors || 0
    },
    digestSubscribers: summarizeDigestSubscribers(),
    pqlCount,
    monetizationReadiness: {
      targetWau: 1000,
      targetD30Pct: 25,
      targetPql: 200,
      wauProgressPct: Number(Math.min(100, (wau / 1000) * 100).toFixed(1)),
      pqlProgressPct: Number(Math.min(100, (pqlCount / 200) * 100).toFixed(1)),
      readyForPaidActivation: wau >= 1000 && d30.pct >= 25 && pqlCount >= 200
    }
  };
}

const FEATURE_BUCKETS = [
  {
    id: "wealth_ledger",
    labelZh: "我的财富 · IBKR 账户与持仓",
    labelEn: "Wealth Ledger & IBKR Holdings",
    match: (r) => r.tab === "wealth" || r.tab === "portfolio" || ["portfolio_quickstart", "portfolio_deposit_add", "holdings_view", "allocation_view", "reconcile_view", "ibkr_connected", "ibkr_sync_success"].includes(r.event)
  },
  {
    id: "retirement_plan",
    labelZh: "退休规划 · 分年反推与 I/W",
    labelEn: "Retirement Plan & Multi-Year I/W",
    match: (r) => ["fire_simulate", "fire_preset", "planner_mode_switch", "lifecycle_calc", "plan_sync_goal", "multiyear_schedule_open", "goal_saved", "v5_import_ibkr"].includes(r.event) || r.tab === "plan" || r.tab === "fire"
  },
  {
    id: "crash_matrix",
    labelZh: "股灾回放 · 45年安全矩阵",
    labelEn: "Crash Replay & 45Y Safety Matrix",
    match: (r) => ["crash_replay_open", "safety_matrix_open", "fire_grade_export"].includes(r.event) || (r.event === "planner_mode_switch" && /crash|matrix/i.test(r.detail || ""))
  },
  {
    id: "ticker_financials",
    labelZh: "个股搜索 · 动态财报与股息",
    labelEn: "Stock Search & Dynamic Financials",
    match: (r) => ["ticker_lookup", "stock_financials_open", "dynamic_financials_view", "ticker_watch"].includes(r.event)
  },
  {
    id: "smart_money_13f",
    labelZh: "聪明钱 · 30位大师与 13F",
    labelEn: "Smart Money · 30 Gurus & 13F",
    match: (r) => r.tab === "smart_money" || r.tab === "copycat" || ["smart_money_tab", "guru_dossier_open", "guru_follow", "copycat_view"].includes(r.event)
  },
  {
    id: "pulse_cta",
    labelZh: "市场脉搏 · 宏观质量与 CTA",
    labelEn: "Market Pulse · Macro & CTA Radar",
    match: (r) => r.tab === "pulse" || r.tab === "radar" || ["pulse_subtab_switch", "macro_view_toggle", "macro_scope_switch", "plan_d_lab_open"].includes(r.event)
  },
  {
    id: "passive_income",
    labelZh: "被动收入 · 股息与 TIPS 日历",
    labelEn: "Passive Income · Div & TIPS",
    match: (r) => r.event === "passive_income_view"
  },
  {
    id: "ai_mcp",
    labelZh: "AI / Claude MCP 接入",
    labelEn: "AI / Claude MCP Integration",
    match: (r) => r.tab === "mcp" || ["mcp_tool_call", "mcp_modal_open", "copy_for_claude"].includes(r.event)
  },
  {
    id: "share_digest",
    labelZh: "周五周报订阅与晒图分享",
    labelEn: "Weekly Digest & Share Cards",
    match: (r) => ["digest_subscribe", "digest_subscribed", "digest_opt_in", "share_card_export", "share_link_copied"].includes(r.event)
  }
];

export function summarizeBehaviorAnalytics({ asOfDay = utcDay(), days = 30 } = {}) {
  const db = openTelemetryDb();
  const windowDays = Math.max(7, Math.min(365, Number(days) || 30));
  const startDay = shiftUtcDay(asOfDay, -(windowDays - 1));

  // Earliest known day per actor across all history so "returning" vs "new" on any day is exact!
  const firstDayRows = db.prepare(`
    SELECT COALESCE(user_hash, visitor_id) AS actor, MIN(day) AS first_day
    FROM telemetry_events
    GROUP BY actor
  `).all();
  const firstDayByActor = new Map(firstDayRows.map((r) => [r.actor, r.first_day]));

  const rows = db.prepare(`
    SELECT day, visitor_id, user_hash, event, tab, detail, locale, currency,
           COALESCE(source, '') AS source, COALESCE(campaign, '') AS campaign,
           COALESCE(device, '') AS device, created_at
    FROM telemetry_events
    WHERE day >= ? AND day <= ? AND tab != 'admin'
    ORDER BY id ASC
  `).all(startDay, asOfDay);

  // Build day buckets
  const dayList = [];
  for (let i = windowDays - 1; i >= 0; i -= 1) {
    dayList.push(shiftUtcDay(asOfDay, -i));
  }
  const dayBuckets = new Map(
    dayList.map((d) => [d, { day: d, activeSet: new Set(), newSet: new Set(), returningSet: new Set(), signupSet: new Set(), totalEvents: 0 }])
  );

  const actorWindowDays = new Map();
  const actorMeta = new Map();
  const engagedActors = new Set();
  const loginActors = new Set();
  const setupActors = new Set();

  const channelActors = new Map();
  const campaignActors = new Map();
  const deviceActors = new Map();
  const localeActors = new Map();
  const tickerCounts = new Map();
  const guruCounts = new Map();
  const featureStats = new Map(FEATURE_BUCKETS.map((b) => [b.id, { ...b, events: 0, actors: new Set() }]));
  const perUserHash = new Map();

  const DEEP_EVENTS = new Set([
    "fire_simulate", "fire_preset", "planner_mode_switch", "lifecycle_calc", "multiyear_schedule_open",
    "crash_replay_open", "safety_matrix_open", "ticker_lookup", "stock_financials_open",
    "guru_dossier_open", "pulse_subtab_switch", "macro_view_toggle", "holdings_view",
    "passive_income_view", "reconcile_view", "mcp_modal_open", "copy_for_claude", "goal_saved", "portfolio_quickstart"
  ]);
  const SETUP_EVENTS = new Set(["goal_saved", "portfolio_quickstart", "portfolio_deposit_add", "ibkr_connected", "plan_sync_goal", "digest_opt_in", "digest_subscribe", "digest_subscribed"]);

  for (const r of rows) {
    const actor = r.user_hash || r.visitor_id;
    const firstDay = firstDayByActor.get(actor) || r.day;
    const isReturningOnDay = firstDay < r.day;

    const dbucket = dayBuckets.get(r.day);
    if (dbucket) {
      dbucket.activeSet.add(actor);
      if (isReturningOnDay) dbucket.returningSet.add(actor);
      else dbucket.newSet.add(actor);
      if (r.event === "login_success") dbucket.signupSet.add(actor);
      dbucket.totalEvents += 1;
    }

    if (!actorWindowDays.has(actor)) actorWindowDays.set(actor, new Set());
    actorWindowDays.get(actor).add(r.day);

    if (!actorMeta.has(actor)) {
      actorMeta.set(actor, {
        source: r.source || "direct",
        campaign: r.campaign || "",
        device: r.device || "unknown",
        locale: r.locale || ""
      });
    } else {
      const m = actorMeta.get(actor);
      if ((!m.source || m.source === "direct") && r.source) m.source = r.source;
      if (!m.campaign && r.campaign) m.campaign = r.campaign;
      if ((!m.device || m.device === "unknown") && r.device) m.device = r.device;
      if (!m.locale && r.locale) m.locale = r.locale;
    }

    if (DEEP_EVENTS.has(r.event)) engagedActors.add(actor);
    if (r.event === "login_success" || r.user_hash) loginActors.add(actor);
    if (SETUP_EVENTS.has(r.event)) setupActors.add(actor);

    for (const bucket of FEATURE_BUCKETS) {
      if (bucket.match(r)) {
        const fsEntry = featureStats.get(bucket.id);
        fsEntry.events += 1;
        fsEntry.actors.add(actor);
      }
    }

    if (["ticker_lookup", "stock_financials_open", "dynamic_financials_view", "ticker_watch"].includes(r.event)) {
      const sym = String(r.detail || "").trim().toUpperCase();
      if (/^[A-Z0-9.-]{1,10}$/.test(sym)) {
        if (!tickerCounts.has(sym)) tickerCounts.set(sym, { symbol: sym, views: 0, actors: new Set() });
        const tc = tickerCounts.get(sym);
        tc.views += 1;
        tc.actors.add(actor);
      }
    }
    if (["guru_dossier_open", "guru_follow"].includes(r.event)) {
      const g = String(r.detail || "").trim();
      if (g) {
        if (!guruCounts.has(g)) guruCounts.set(g, { guru: g, views: 0, actors: new Set() });
        const gc = guruCounts.get(g);
        gc.views += 1;
        gc.actors.add(actor);
      }
    }

    if (r.user_hash) {
      let u = perUserHash.get(r.user_hash);
      if (!u) {
        u = {
          days: new Set(),
          totalEvents: 0,
          firstEventDay: r.day,
          lastEventDay: r.day,
          lastEventAt: r.created_at,
          tabCounts: {},
          tickers: new Set(),
          usedPlan: false,
          usedCrash: false,
          usedMcp: false,
          savedGoal: false,
          source: r.source || "direct",
          campaign: r.campaign || "",
          device: r.device || "unknown",
          locale: r.locale || ""
        };
        perUserHash.set(r.user_hash, u);
      }
      u.days.add(r.day);
      u.totalEvents += 1;
      if (r.day < u.firstEventDay) u.firstEventDay = r.day;
      if (r.day >= u.lastEventDay) {
        u.lastEventDay = r.day;
        u.lastEventAt = r.created_at;
      }
      if (r.tab && r.tab !== "unknown") {
        u.tabCounts[r.tab] = (u.tabCounts[r.tab] || 0) + 1;
      }
      if (["ticker_lookup", "stock_financials_open"].includes(r.event) && r.detail) {
        u.tickers.add(String(r.detail).toUpperCase());
      }
      if (["fire_simulate", "goal_saved", "multiyear_schedule_open", "plan_sync_goal"].includes(r.event) || r.tab === "plan") u.usedPlan = true;
      if (["crash_replay_open", "safety_matrix_open"].includes(r.event)) u.usedCrash = true;
      if (["mcp_modal_open", "mcp_tool_call", "copy_for_claude"].includes(r.event)) u.usedMcp = true;
      if (["goal_saved", "portfolio_quickstart", "plan_sync_goal"].includes(r.event)) u.savedGoal = true;
      if ((!u.source || u.source === "direct") && r.source) u.source = r.source;
      if (!u.campaign && r.campaign) u.campaign = r.campaign;
      if ((!u.device || u.device === "unknown") && r.device) u.device = r.device;
      if (!u.locale && r.locale) u.locale = r.locale;
    }
  }

  // Returning classification across the window (visited >= 2 distinct days in window OR visited prior to window)
  const returningActorSet = new Set();
  const powerActorSet = new Set();
  let totalActiveDaySum = 0;
  for (const [actor, dset] of actorWindowDays.entries()) {
    totalActiveDaySum += dset.size;
    const first = firstDayByActor.get(actor) || asOfDay;
    const isReturning = dset.size >= 2 || first < startDay;
    if (isReturning) returningActorSet.add(actor);
    if (dset.size >= 3) powerActorSet.add(actor);

    const meta = actorMeta.get(actor) || { source: "direct", campaign: "", device: "unknown", locale: "" };
    const srcKey = meta.source || "direct";
    const devKey = meta.device || "unknown";
    const locKey = meta.locale || "zh";

    for (const [mapObj, key] of [[channelActors, srcKey], [deviceActors, devKey], [localeActors, locKey]]) {
      if (!mapObj.has(key)) mapObj.set(key, { key, actors: 0, returning: 0 });
      const e = mapObj.get(key);
      e.actors += 1;
      if (isReturning) e.returning += 1;
    }
    if (meta.campaign) {
      if (!campaignActors.has(meta.campaign)) {
        campaignActors.set(meta.campaign, { key: meta.campaign, actors: 0, returning: 0 });
      }
      const ce = campaignActors.get(meta.campaign);
      ce.actors += 1;
      if (isReturning) ce.returning += 1;
    }
  }

  const totalActors = actorWindowDays.size;
  const returningActors = returningActorSet.size;
  const returningRatePct = totalActors > 0 ? Number(((returningActors / totalActors) * 100).toFixed(1)) : 0;
  const avgActiveDays = totalActors > 0 ? Number((totalActiveDaySum / totalActors).toFixed(2)) : 0;

  const dailySeries = dayList.map((d) => {
    const b = dayBuckets.get(d);
    const total = b.activeSet.size;
    const ret = b.returningSet.size;
    return {
      day: d,
      totalActive: total,
      newVisitors: b.newSet.size,
      returningVisitors: ret,
      returningPct: total > 0 ? Number(((ret / total) * 100).toFixed(1)) : 0,
      signups: b.signupSet.size,
      totalEvents: b.totalEvents
    };
  });

  const featureHeat = [...featureStats.values()]
    .map((f) => {
      const users = f.actors.size;
      let retCount = 0;
      for (const a of f.actors) {
        if (returningActorSet.has(a)) retCount += 1;
      }
      return {
        id: f.id,
        labelZh: f.labelZh,
        labelEn: f.labelEn,
        events: f.events,
        uniqueUsers: users,
        sharePct: totalActors > 0 ? Number(((users / totalActors) * 100).toFixed(1)) : 0,
        returningUsers: retCount,
        returningRatePct: users > 0 ? Number(((retCount / users) * 100).toFixed(1)) : 0
      };
    })
    .sort((a, b) => b.uniqueUsers - a.uniqueUsers || b.events - a.events);

  const fmtBreakdown = (m) =>
    [...m.values()]
      .map((x) => ({
        key: x.key,
        visitors: x.actors,
        sharePct: totalActors > 0 ? Number(((x.actors / totalActors) * 100).toFixed(1)) : 0,
        returning: x.returning,
        returningRatePct: x.actors > 0 ? Number(((x.returning / x.actors) * 100).toFixed(1)) : 0
      }))
      .sort((a, b) => b.visitors - a.visitors);

  const perUserSummary = {};
  for (const [h, u] of perUserHash.entries()) {
    const topTab = Object.entries(u.tabCounts).sort((a, b) => b[1] - a[1])[0]?.[0] || "wealth";
    const firstEver = firstDayByActor.get(h) || u.firstEventDay;
    perUserSummary[h] = {
      activeDays: u.days.size,
      totalEvents: u.totalEvents,
      firstEventDay: firstEver,
      lastEventDay: u.lastEventDay,
      lastEventAt: u.lastEventAt,
      isReturning: u.days.size >= 2 || firstEver < startDay,
      topTab,
      recentTickers: [...u.tickers].slice(0, 8),
      usedPlan: u.usedPlan,
      usedCrash: u.usedCrash,
      usedMcp: u.usedMcp,
      savedGoal: u.savedGoal,
      source: u.source,
      campaign: u.campaign || "",
      device: u.device,
      locale: u.locale
    };
  }

  return {
    windowDays,
    startDay,
    asOfDay,
    returningSummary: {
      totalActors,
      returningActors,
      powerActors: powerActorSet.size,
      oneDayActors: Math.max(0, totalActors - returningActors),
      returningRatePct,
      avgActiveDays
    },
    funnelCounts: {
      visitors: totalActors,
      engaged: engagedActors.size,
      signedIn: loginActors.size,
      configured: setupActors.size,
      returning: returningActors,
      power: powerActorSet.size
    },
    dailySeries,
    channels: fmtBreakdown(channelActors),
    campaigns: fmtBreakdown(campaignActors),
    devices: fmtBreakdown(deviceActors),
    locales: fmtBreakdown(localeActors),
    featureHeat,
    topTickers: [...tickerCounts.values()]
      .map((t) => ({ symbol: t.symbol, views: t.views, uniqueUsers: t.actors.size }))
      .sort((a, b) => b.uniqueUsers - a.uniqueUsers || b.views - a.views)
      .slice(0, 15),
    topGurus: [...guruCounts.values()]
      .map((g) => ({ guru: g.guru, views: g.views, uniqueUsers: g.actors.size }))
      .sort((a, b) => b.uniqueUsers - a.uniqueUsers || b.views - a.views)
      .slice(0, 10),
    perUserSummary
  };
}

export function mountPublicTelemetryRoutes(app) {
  app.post("/api/public/telemetry/event", (request, response) => {
    response.setHeader("Cache-Control", "no-store");
    const ip = clientIp(request);
    if (!checkRateLimit(ip)) {
      response.status(429).json({ ok: false, error: "rate_limited" });
      return;
    }
    const day = utcDay();
    const userAgent = request.headers?.["user-agent"] || "";
    const visitorId = buildAnonymousVisitorId({
      ip,
      userAgent,
      clientVisitorId: request.body?.visitorId,
      day
    });
    const source = classifyTrafficSource(request.body?.source, request.headers?.referer || request.headers?.referrer || "");
    const campaign = sanitizeTrafficCampaign(request.body?.campaign || "");
    const device = classifyDeviceType(request.body?.device, userAgent);
    const result = recordTelemetryEvent({
      visitorId,
      userHash: request.body?.userHash || request.body?.userId || null,
      event: request.body?.event,
      tab: request.body?.tab,
      detail: request.body?.detail,
      locale: request.body?.locale,
      currency: request.body?.currency,
      source,
      campaign,
      device,
      day
    });
    if (!result.ok) {
      response.status(400).json(result);
      return;
    }
    response.status(202).json({ ok: true });
  });
}

export function mountAdminTelemetryRoutes(app) {
  app.get("/api/admin/retention-summary", (request, response) => {
    response.setHeader("Cache-Control", "no-store");
    const asOfDay = /^\d{4}-\d{2}-\d{2}$/.test(String(request.query?.asOf || ""))
      ? String(request.query.asOf)
      : utcDay();
    response.json(summarizeRetention({ asOfDay }));
  });
}
