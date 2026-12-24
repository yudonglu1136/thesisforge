import crypto from "node:crypto";
import fs from "node:fs";
import path from "node:path";
import { DatabaseSync } from "node:sqlite";
import { resolveUserDataPaths } from "../userDataPaths.js";
import { summarizeDigestSubscribers } from "../digestSubscriptions.js";

const ALLOWED_EVENTS = new Set([
  "page_view",
  "tab_switch",
  "macro_view_toggle",
  "macro_scope_switch",
  "fire_simulate",
  "fire_preset",
  "planner_mode_switch",
  "lifecycle_calc",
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
  "fire_grade_export"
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
const RATE_WINDOW_MS = 60_000;
const MAX_EVENTS_PER_MIN = 80;

let cachedDbPath = "";
let cachedDb = null;
const rateBuckets = new Map();

function resolveTelemetryDbPath() {
  if (process.env.TELEMETRY_DB_PATH) {
    return path.resolve(process.env.TELEMETRY_DB_PATH);
  }
  const paths = resolveUserDataPaths();
  // Always keep telemetry SQLite outside `paths.portfolios` so encrypted
  // user-data backup inventory (`server/userDataBackup.js`) stays pristine.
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
      created_at TEXT NOT NULL
    );
    CREATE INDEX IF NOT EXISTS idx_telemetry_day ON telemetry_events(day);
    CREATE INDEX IF NOT EXISTS idx_telemetry_visitor_day ON telemetry_events(visitor_id, day);
    CREATE INDEX IF NOT EXISTS idx_telemetry_event_day ON telemetry_events(event, day);
  `);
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
  const cleanUserHash = /^[a-f0-9]{40}$/i.test(String(userHash || ""))
    ? String(userHash).toLowerCase()
    : null;

  const db = openTelemetryDb();
  db.prepare(`
    INSERT INTO telemetry_events (day, visitor_id, user_hash, event, tab, detail, locale, currency, created_at)
    VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)
  `).run(
    day,
    String(visitorId || "anon").slice(0, 32),
    cleanUserHash,
    cleanEvent,
    cleanTab,
    cleanDetail,
    cleanLocale,
    cleanCurrency,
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

  // Cohort retention D1, D7, D30 based on first-seen day within last 60 days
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

  // Module heat in last 30 days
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

  // PQL (Product Qualified Leads): active >= 3 distinct days in last 28d OR saved goals OR added >= 2 deposits
  const pqlRows = db.prepare(`
    SELECT COALESCE(user_hash, visitor_id) AS actor,
           COUNT(DISTINCT day) AS active_days,
           SUM(CASE WHEN event = 'goal_saved' THEN 1 ELSE 0 END) AS goal_saves,
           SUM(CASE WHEN event = 'portfolio_deposit_add' THEN 1 ELSE 0 END) AS deposits,
           SUM(CASE WHEN event = 'digest_opt_in' THEN 1 ELSE 0 END) AS digest_optins
    FROM telemetry_events
    WHERE day >= ? AND day <= ?
    GROUP BY actor
  `).all(day28Start, asOfDay);

  let pqlCount = 0;
  for (const r of pqlRows) {
    if (Number(r.active_days) >= 3 || Number(r.goal_saves) >= 1 || Number(r.deposits) >= 2) {
      pqlCount += 1;
    }
  }

  const mcpTotalRow = db.prepare(`
    SELECT COUNT(*) AS n
    FROM telemetry_events
    WHERE event = 'mcp_tool_call'
  `).get();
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

export function mountPublicTelemetryRoutes(app) {
  app.post("/api/public/telemetry/event", (request, response) => {
    response.setHeader("Cache-Control", "no-store");
    const ip = clientIp(request);
    if (!checkRateLimit(ip)) {
      response.status(429).json({ ok: false, error: "rate_limited" });
      return;
    }
    const day = utcDay();
    const visitorId = buildAnonymousVisitorId({
      ip,
      userAgent: request.headers?.["user-agent"] || "",
      clientVisitorId: request.body?.visitorId,
      day
    });
    const result = recordTelemetryEvent({
      visitorId,
      userHash: request.body?.userHash || null,
      event: request.body?.event,
      tab: request.body?.tab,
      detail: request.body?.detail,
      locale: request.body?.locale,
      currency: request.body?.currency,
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
