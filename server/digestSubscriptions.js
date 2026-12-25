import crypto from "node:crypto";
import fs from "node:fs";
import path from "node:path";
import { DatabaseSync } from "node:sqlite";

const EMAIL_RE = /^[^\s@]+@[^\s@]+\.[^\s@]{2,}$/;
const RATE_LIMIT_WINDOW_MS = 60_000;
const RATE_LIMIT_MAX_PER_IP = 15;

let cachedDb = null;
let cachedDbPath = null;
const ipHits = new Map();

function resolveDigestDbPath() {
  if (process.env.DIGEST_DB_PATH) return process.env.DIGEST_DB_PATH;
  const research = process.env.SQLITE_DB_PATH;
  if (research && path.isAbsolute(research)) {
    return path.join(path.dirname(research), "digest-subscribers.sqlite");
  }
  return path.resolve(process.cwd(), "server", "data", "digest-subscribers.sqlite");
}

function getDb() {
  const dbPath = resolveDigestDbPath();
  if (cachedDb && cachedDbPath === dbPath) return cachedDb;
  if (cachedDb) {
    try { cachedDb.close(); } catch {}
  }
  fs.mkdirSync(path.dirname(dbPath), { recursive: true, mode: 0o700 });
  const db = new DatabaseSync(dbPath);
  db.exec(`
    PRAGMA journal_mode = WAL;
    CREATE TABLE IF NOT EXISTS digest_subscribers (
      email TEXT PRIMARY KEY,
      locale TEXT NOT NULL DEFAULT 'zh',
      watched_tickers_json TEXT NOT NULL DEFAULT '[]',
      followed_gurus_json TEXT NOT NULL DEFAULT '[]',
      unsub_token TEXT NOT NULL,
      active INTEGER NOT NULL DEFAULT 1,
      source TEXT NOT NULL DEFAULT 'web_strip',
      created_at TEXT NOT NULL,
      updated_at TEXT NOT NULL
    );
    CREATE TABLE IF NOT EXISTS digest_dispatch_log (
      iso_week TEXT PRIMARY KEY,
      sent_count INTEGER NOT NULL DEFAULT 0,
      failed_count INTEGER NOT NULL DEFAULT 0,
      mode TEXT NOT NULL DEFAULT 'resend',
      dispatched_at TEXT NOT NULL
    );
  `);
  cachedDb = db;
  cachedDbPath = dbPath;
  return db;
}

function checkRateLimit(ip) {
  const now = Date.now();
  const key = String(ip || "unknown");
  const entry = ipHits.get(key) || { start: now, count: 0 };
  if (now - entry.start > RATE_LIMIT_WINDOW_MS) {
    entry.start = now;
    entry.count = 0;
  }
  entry.count += 1;
  ipHits.set(key, entry);
  if (ipHits.size > 4000) ipHits.clear();
  return entry.count <= RATE_LIMIT_MAX_PER_IP;
}

function sanitizeStringList(list, maxLen = 25) {
  if (!Array.isArray(list)) return [];
  return [...new Set(list.map((v) => String(v || "").trim().slice(0, 48)).filter(Boolean))].slice(0, maxLen);
}

export function upsertDigestSubscriber({
  email,
  locale = "zh",
  watchedTickers = [],
  followedGurus = [],
  source = "web_strip"
} = {}) {
  const normalized = String(email || "").trim().toLowerCase();
  if (!EMAIL_RE.test(normalized) || normalized.length > 160) {
    throw Object.assign(new Error("invalid_email"), { status: 400 });
  }
  const loc = String(locale || "zh").toLowerCase().startsWith("en") ? "en" : "zh";
  const db = getDb();
  const now = new Date().toISOString();
  const existing = db
    .prepare("SELECT watched_tickers_json, followed_gurus_json, unsub_token FROM digest_subscribers WHERE email = ?")
    .get(normalized);

  const prevTickers = existing ? JSON.parse(existing.watched_tickers_json || "[]") : [];
  const prevGurus = existing ? JSON.parse(existing.followed_gurus_json || "[]") : [];
  const mergedTickers = sanitizeStringList([...prevTickers, ...watchedTickers], 40);
  const mergedGurus = sanitizeStringList([...prevGurus, ...followedGurus], 30);
  const token = existing?.unsub_token || crypto.randomBytes(18).toString("hex");

  db.prepare(`
    INSERT INTO digest_subscribers (email, locale, watched_tickers_json, followed_gurus_json, unsub_token, active, source, created_at, updated_at)
    VALUES (?, ?, ?, ?, ?, 1, ?, ?, ?)
    ON CONFLICT(email) DO UPDATE SET
      locale = excluded.locale,
      watched_tickers_json = excluded.watched_tickers_json,
      followed_gurus_json = excluded.followed_gurus_json,
      active = 1,
      updated_at = excluded.updated_at
  `).run(
    normalized,
    loc,
    JSON.stringify(mergedTickers),
    JSON.stringify(mergedGurus),
    token,
    String(source || "web_strip").slice(0, 40),
    now,
    now
  );

  return {
    ok: true,
    subscribed: true,
    locale: loc,
    watchedCount: mergedTickers.length,
    followedGuruCount: mergedGurus.length
  };
}

export function unsubscribeByToken(token) {
  const clean = String(token || "").trim();
  if (!/^[a-f0-9]{16,64}$/.test(clean)) return false;
  const db = getDb();
  const res = db
    .prepare("UPDATE digest_subscribers SET active = 0, updated_at = ? WHERE unsub_token = ?")
    .run(new Date().toISOString(), clean);
  return Number(res.changes || 0) > 0;
}

export function listActiveDigestSubscribers() {
  try {
    const db = getDb();
    const rows = db
      .prepare(
        "SELECT email, locale, watched_tickers_json, followed_gurus_json, unsub_token, created_at FROM digest_subscribers WHERE active = 1 ORDER BY created_at ASC"
      )
      .all();
    return rows.map((r) => ({
      email: r.email,
      locale: r.locale || "zh",
      watchedTickers: JSON.parse(r.watched_tickers_json || "[]"),
      followedGurus: JSON.parse(r.followed_gurus_json || "[]"),
      unsubToken: r.unsub_token,
      createdAt: r.created_at
    }));
  } catch {
    return [];
  }
}

export function hasDigestRunBeenSent(isoWeek) {
  try {
    const db = getDb();
    const row = db
      .prepare("SELECT iso_week, sent_count, mode, dispatched_at FROM digest_dispatch_log WHERE iso_week = ?")
      .get(String(isoWeek || ""));
    return row || null;
  } catch {
    return null;
  }
}

export function recordDigestRunSent({ isoWeek, sentCount = 0, failedCount = 0, mode = "resend" } = {}) {
  const db = getDb();
  const now = new Date().toISOString();
  db.prepare(`
    INSERT INTO digest_dispatch_log (iso_week, sent_count, failed_count, mode, dispatched_at)
    VALUES (?, ?, ?, ?, ?)
    ON CONFLICT(iso_week) DO UPDATE SET
      sent_count = excluded.sent_count,
      failed_count = excluded.failed_count,
      mode = excluded.mode,
      dispatched_at = excluded.dispatched_at
  `).run(String(isoWeek), Number(sentCount || 0), Number(failedCount || 0), String(mode || "resend"), now);
}

export function summarizeDigestSubscribers() {
  try {
    const db = getDb();
    const row = db
      .prepare("SELECT COUNT(*) AS total, SUM(CASE WHEN active = 1 THEN 1 ELSE 0 END) AS active FROM digest_subscribers")
      .get();
    return {
      total: Number(row?.total || 0),
      active: Number(row?.active || 0)
    };
  } catch {
    return { total: 0, active: 0 };
  }
}

export function mountDigestSubscriptionRoutes(app) {
  app.post("/api/public/digest-subscribe", (request, response) => {
    response.setHeader("Cache-Control", "no-store");
    if (!checkRateLimit(request.ip)) {
      response.status(429).json({ ok: false, error: "rate_limited" });
      return;
    }
    try {
      const body = request.body || {};
      const result = upsertDigestSubscriber({
        email: body.email,
        locale: body.locale,
        watchedTickers: body.watchedTickers,
        followedGurus: body.followedGurus,
        source: body.source
      });
      response.status(201).json(result);
    } catch (err) {
      response.status(err?.status || 400).json({
        ok: false,
        error: err?.message || "digest_subscribe_failed"
      });
    }
  });

  for (const unsubPath of ["/api/public/digest-unsubscribe", "/api/public/digest/unsubscribe"]) {
    app.get(unsubPath, (request, response) => {
      response.setHeader("Cache-Control", "no-store");
      const ok = unsubscribeByToken(request.query?.token);
      response.setHeader("Content-Type", "text/html; charset=utf-8");
      response.status(ok ? 200 : 404).send(
        `<!DOCTYPE html><html><body style="background:#06090e;color:#edf2f7;font-family:system-ui;padding:48px;text-align:center;">
          <h2>${ok ? "已退订 ThesisForge 周五简报 · Unsubscribed" : "退订链接无效或已失效 · Invalid Link"}</h2>
          <p style="color:#9ba9b9;"><a href="https://www.thesisforge.tech" style="color:#5ce0b5;">返回 ThesisForge</a></p>
        </body></html>`
      );
    });
  }
}

export function resetDigestDbForTests() {
  if (cachedDb) {
    try { cachedDb.close(); } catch {}
  }
  cachedDb = null;
  cachedDbPath = null;
  ipHits.clear();
}
