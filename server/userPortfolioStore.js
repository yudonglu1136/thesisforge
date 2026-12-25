import crypto from "node:crypto";
import fs from "node:fs";
import path from "node:path";
import { DatabaseSync } from "node:sqlite";
import { verifiedLoginTime } from "./auth/loginTime.js";
import { resolveUserDataPaths } from './userDataPaths.js';

const userPaths = resolveUserDataPaths();
const userPortfolioRoot = userPaths.portfolios;
const adminRegistryDbPath = userPaths.registry;
const encryptionAad = Buffer.from("thesisforge-portfolio-connection-v1");

const dbCache = new Map();
const userDbCacheMaxEntries = 128;
let adminRegistryDb = null;
const portfolioUserRecordCache = new Map();
const portfolioUserRecordTtlMs = Math.max(
  1000,
  Math.min(60_000, Number(process.env.PORTFOLIO_USER_RECORD_TTL_MS) || 5000)
);
const portfolioUserRecordCacheMaxEntries = 4096;
let portfolioUserRecordCacheHits = 0;
let portfolioUserRecordWrites = 0;
const portfolioConnectionRecoveryTtlMs = Math.max(
  60_000,
  Math.min(
    60 * 60_000,
    Number(process.env.PORTFOLIO_CONNECTION_RECOVERY_MS) || 15 * 60_000
  )
);

function encryptionSecret() {
  const secret = process.env.PORTFOLIO_CREDENTIALS_KEY || process.env.SUPABASE_JWT_SECRET || "";
  if (!secret) {
    throw new Error("PORTFOLIO_CREDENTIALS_KEY is not configured for encrypted portfolio connections.");
  }
  return secret;
}

function encryptionKey() {
  return crypto.createHash("sha256").update(encryptionSecret()).digest();
}

function userHash(userId) {
  const id = String(userId || "").trim();
  if (!id) throw new Error("Authenticated user id is required.");
  const secret = process.env.PORTFOLIO_CREDENTIALS_KEY || process.env.SUPABASE_JWT_SECRET || "local-user-hash";
  return crypto.createHmac("sha256", secret).update(id).digest("hex").slice(0, 40);
}

function userIdFromUser(user) {
  return String(user?.id || user?.sub || "").trim();
}

function cleanPortfolioHash(value) {
  const text = String(value || "").trim().toLowerCase();
  return /^[a-f0-9]{40}$/.test(text) ? text : "";
}

function userHashFromUser(user) {
  const adminHash = cleanPortfolioHash(user?.adminPortfolioHash);
  if (adminHash) return adminHash;
  return userHash(userIdFromUser(user));
}

function normalizeTicker(value) {
  return String(value || "").trim().toUpperCase().replace(/[^A-Z0-9.-]/g, "");
}

function parsePayload(value) {
  try {
    return value ? JSON.parse(value) : null;
  } catch {
    return null;
  }
}

function userDbPath(user) {
  const hash = userHashFromUser(user);
  return path.join(userPortfolioRoot, hash, "portfolio.sqlite");
}

function userDbPathForHash(hash) {
  const cleaned = cleanPortfolioHash(hash);
  if (!cleaned) throw new Error("Portfolio user hash is invalid.");
  return path.join(userPortfolioRoot, cleaned, "portfolio.sqlite");
}

function openAdminRegistryDb() {
  if (adminRegistryDb) return adminRegistryDb;
  fs.mkdirSync(userPortfolioRoot, { recursive: true, mode: 0o700 });
  const db = new DatabaseSync(adminRegistryDbPath);
  db.exec(`
    PRAGMA journal_mode = WAL;
    PRAGMA busy_timeout = 5000;

    CREATE TABLE IF NOT EXISTS portfolio_user_registry (
      user_hash TEXT PRIMARY KEY,
      user_id TEXT NOT NULL,
      email TEXT,
      name TEXT,
      avatar TEXT,
      provider TEXT,
      first_seen_at TEXT NOT NULL,
      last_seen_at TEXT NOT NULL
    );

    CREATE INDEX IF NOT EXISTS idx_portfolio_user_registry_email
      ON portfolio_user_registry (email);
  `);
  // Additive migration: an API visit/database mtime is not historical login evidence.
  if (!db.prepare("PRAGMA table_info(portfolio_user_registry)").all()
    .some((column) => column.name === "last_sign_in_at")) {
    db.exec("ALTER TABLE portfolio_user_registry ADD COLUMN last_sign_in_at TEXT");
  }
  fs.chmodSync(adminRegistryDbPath, 0o600);
  adminRegistryDb = db;
  return db;
}

function initUserDb(db) {
  db.exec(`
    PRAGMA journal_mode = WAL;
    PRAGMA busy_timeout = 5000;

    CREATE TABLE IF NOT EXISTS portfolio_connections (
      provider TEXT PRIMARY KEY,
      status TEXT,
      encrypted_json TEXT NOT NULL,
      created_at TEXT NOT NULL,
      updated_at TEXT NOT NULL,
      last_connected_at TEXT,
      last_error TEXT
    );

    CREATE TABLE IF NOT EXISTS portfolio_connection_recovery (
      provider TEXT PRIMARY KEY,
      encrypted_json TEXT NOT NULL,
      connection_created_at TEXT NOT NULL,
      deleted_at TEXT NOT NULL,
      expires_at TEXT NOT NULL
    );

    CREATE INDEX IF NOT EXISTS idx_portfolio_connection_recovery_expires_at
      ON portfolio_connection_recovery (expires_at);

    CREATE TABLE IF NOT EXISTS portfolio_nav_points (
      account_id TEXT NOT NULL,
      date TEXT NOT NULL,
      nav REAL NOT NULL,
      cash REAL,
      source TEXT,
      source_date TEXT,
      payload_json TEXT,
      updated_at TEXT NOT NULL,
      PRIMARY KEY (account_id, date)
    );

    CREATE INDEX IF NOT EXISTS idx_user_portfolio_nav_points_account_date
      ON portfolio_nav_points (account_id, date);

    CREATE TABLE IF NOT EXISTS portfolio_report_snapshots (
      provider TEXT NOT NULL,
      connection_revision TEXT NOT NULL,
      report_date TEXT NOT NULL,
      retrieved_at TEXT NOT NULL,
      payload_sha256 TEXT NOT NULL,
      encrypted_json TEXT NOT NULL,
      PRIMARY KEY (provider, connection_revision, report_date)
    );

    CREATE TABLE IF NOT EXISTS portfolio_analysis_snapshots (
      scope TEXT NOT NULL,
      input_fingerprint TEXT NOT NULL,
      connection_revision TEXT NOT NULL,
      as_of TEXT NOT NULL,
      report_date TEXT NOT NULL,
      created_at TEXT NOT NULL,
      payload_sha256 TEXT NOT NULL,
      encrypted_json TEXT NOT NULL,
      PRIMARY KEY (scope, input_fingerprint)
    );

    CREATE INDEX IF NOT EXISTS idx_portfolio_analysis_snapshots_latest
      ON portfolio_analysis_snapshots (scope, connection_revision, as_of, created_at DESC);

    CREATE TABLE IF NOT EXISTS portfolio_passive_ledgers (
      provider TEXT NOT NULL,
      connection_revision TEXT NOT NULL,
      updated_at TEXT NOT NULL,
      encrypted_json TEXT NOT NULL,
      PRIMARY KEY (provider, connection_revision)
    );

    CREATE TABLE IF NOT EXISTS portfolio_account_sync_status (
      account_id TEXT PRIMARY KEY,
      query_id TEXT NOT NULL,
      status TEXT NOT NULL,
      holdings_count INTEGER,
      last_synced_at TEXT,
      last_error TEXT,
      updated_at TEXT NOT NULL
    );

    CREATE TABLE IF NOT EXISTS user_preferences (
      key TEXT PRIMARY KEY,
      value_json TEXT NOT NULL,
      updated_at TEXT NOT NULL
    );
  `);
}

function openUserDb(user) {
  const dbPath = userDbPath(user);
  const cached = dbCache.get(dbPath);
  if (cached) {
    dbCache.delete(dbPath);
    dbCache.set(dbPath, cached);
    return cached;
  }

  fs.mkdirSync(path.dirname(dbPath), { recursive: true, mode: 0o700 });
  const db = new DatabaseSync(dbPath);
  try {
    initUserDb(db);
    fs.chmodSync(dbPath, 0o600);
  } catch (error) {
    db.close();
    throw error;
  }
  dbCache.set(dbPath, db);
  // All callers use the handle synchronously and do not retain statements or
  // transactions across awaits. Close least-recently-used idle user handles.
  while (dbCache.size > userDbCacheMaxEntries) {
    const oldest = dbCache.keys().next().value;
    const expired = dbCache.get(oldest);
    dbCache.delete(oldest);
    expired.close();
  }
  return db;
}

export function userPortfolioDbCacheStats() {
  return { entries: dbCache.size, maxEntries: userDbCacheMaxEntries };
}

const historicalAccountBackupCache = new Map();

export function closeUserPortfolioStores() {
  for (const db of dbCache.values()) db.close();
  dbCache.clear();
  adminRegistryDb?.close();
  adminRegistryDb = null;
  portfolioUserRecordCache.clear();
  historicalAccountBackupCache.clear();
}

function encryptJson(payload, aad = encryptionAad) {
  const iv = crypto.randomBytes(12);
  const cipher = crypto.createCipheriv("aes-256-gcm", encryptionKey(), iv);
  cipher.setAAD(aad);
  const ciphertext = Buffer.concat([
    cipher.update(JSON.stringify(payload), "utf8"),
    cipher.final()
  ]);
  const tag = cipher.getAuthTag();
  return [iv, tag, ciphertext].map((part) => part.toString("base64url")).join(".");
}

function decryptJson(value, aad = encryptionAad) {
  const [ivText, tagText, ciphertextText] = String(value || "").split(".");
  if (!ivText || !tagText || !ciphertextText) throw new Error("Stored connection payload is malformed.");
  const decipher = crypto.createDecipheriv("aes-256-gcm", encryptionKey(), Buffer.from(ivText, "base64url"));
  decipher.setAAD(aad);
  decipher.setAuthTag(Buffer.from(tagText, "base64url"));
  const plaintext = Buffer.concat([
    decipher.update(Buffer.from(ciphertextText, "base64url")),
    decipher.final()
  ]);
  return JSON.parse(plaintext.toString("utf8"));
}

const reportHash = value => crypto.createHash("sha256").update(value).digest("hex");
const reportAad = user => Buffer.from(`thesisforge-portfolio-report-v1:${userHashFromUser(user)}`);
const analysisAad = user => Buffer.from(`thesisforge-portfolio-analysis-v1:${userHashFromUser(user)}`);

// New broker connections coexist with IBKR; never change its revision or reports.
export function brokerOwnerHash(user) { return userHashFromUser(user); }
export function updateReadOnlyBroker(user, provider, update) {
  if (!['questrade', 'futu'].includes(provider)) throw new Error('broker_invalid');
  const db = openUserDb(user);
  db.exec(`CREATE TABLE IF NOT EXISTS readonly_brokers (
    provider TEXT PRIMARY KEY, encrypted_json TEXT NOT NULL)`);
  const aad = Buffer.from(`readonly-broker-v1:${userHashFromUser(user)}:${provider}`);
  db.exec('BEGIN IMMEDIATE');
  try {
    const row = db.prepare('SELECT encrypted_json FROM readonly_brokers WHERE provider=?').get(provider);
    const old = row ? decryptJson(row.encrypted_json, aad) : null;
    const value = update(old);
    if (value !== undefined) {
      if (value === null) db.prepare('DELETE FROM readonly_brokers WHERE provider=?').run(provider);
      else db.prepare(`INSERT INTO readonly_brokers VALUES (?,?)
        ON CONFLICT(provider) DO UPDATE SET encrypted_json=excluded.encrypted_json`)
        .run(provider, encryptJson(value, aad));
    }
    db.exec('COMMIT');
    return value === undefined ? old : value;
  } catch (error) { db.exec('ROLLBACK'); throw error; }
}
export function readReadOnlyBroker(user, provider) {
  if (!['questrade', 'futu'].includes(provider)) throw new Error('broker_invalid');
  if (!fs.existsSync(userDbPath(user))) return null;
  return updateReadOnlyBroker(user, provider, () => undefined);
}
const reportError = code => Object.assign(new Error(code), { code });
const reportDate = value => {
  if (typeof value !== "string" || !/^\d{4}-\d{2}-\d{2}$/.test(value)) return null;
  const parsed = new Date(`${value}T00:00:00Z`);
  return Number.isFinite(parsed.getTime()) && parsed.toISOString().slice(0, 10) === value ? value : null;
};

// Connection revisions are server-derived from the encrypted configuration,
// not timestamps that are changed by a normal sync. A replaced/disconnected
// connection cannot publish an in-flight old report or expose an old account.
export function portfolioConnectionRevision(user) {
  const row = openUserDb(user).prepare("SELECT encrypted_json FROM portfolio_connections WHERE provider = ?").get("ibkr_flex");
  return row ? reportHash(row.encrypted_json) : null;
}

function nextIsoDay(isoDateText) {
  const parsed = new Date(`${isoDateText}T00:00:00Z`);
  if (!Number.isFinite(parsed.getTime())) return isoDateText;
  parsed.setUTCDate(parsed.getUTCDate() + 1);
  return parsed.toISOString().slice(0, 10);
}

function dedupeByEventKey(prevRows = [], nextRows = []) {
  const byKey = new Map();
  for (const r of prevRows) if (r?.eventKey) byKey.set(r.eventKey, r);
  for (const r of nextRows) if (r?.eventKey) byKey.set(r.eventKey, r);
  return [...byKey.values()].sort((a, b) => String(a.date || "").localeCompare(String(b.date || "")));
}

function extractPassiveSlot(account, index) {
  const h = account?.historyEvidence;
  if (!h?.fromDate || !h?.toDate || h.fromDate > h.toDate || h.incomeStatus !== "ready") return null;
  const hasRealizedOptions = h.realizedOptionsStatus === "ready" && Array.isArray(h.realizedOptions);
  const hasExpiredCalls = h.expiredCallsStatus === "ready" && Array.isArray(h.expiredShortCalls);
  if (!hasRealizedOptions && !hasExpiredCalls) return null;
  const accountKey = String(account.accountId || `slot-${index}:${account.currency || ""}`);
  return {
    accountKey,
    currency: String(account.currency || ""),
    fromDate: h.fromDate,
    toDate: h.toDate,
    incomeStatus: "ready",
    dividendTaxStatus: h.dividendTaxStatus === "ready" ? "ready" : "unavailable",
    bondInterestPaidStatus: h.bondInterestPaidStatus === "ready" ? "ready" : "unavailable",
    expiredCallsStatus: hasExpiredCalls ? "ready" : "unavailable",
    realizedOptionsStatus: hasRealizedOptions ? "ready" : "unavailable",
    income: (h.income || []).filter(r => r?.eventKey && (r.category === "dividends" || r.category === "substitute_dividends" || r.category === "bond_interest")),
    dividendTaxes: h.dividendTaxStatus === "ready" ? (h.dividendTaxes || []).filter(r => r?.eventKey) : [],
    bondInterestPaid: h.bondInterestPaidStatus === "ready" ? (h.bondInterestPaid || []).filter(r => r?.eventKey) : [],
    expiredShortCalls: hasExpiredCalls ? (h.expiredShortCalls || []).filter(r => r?.eventKey) : [],
    realizedOptions: hasRealizedOptions ? (h.realizedOptions || []).filter(r => r?.eventKey) : [],
  };
}

function mergePassiveLedgerSlots(previousSlots = [], analysisAccounts = []) {
  const prevByKey = new Map((previousSlots || []).filter(s => s?.accountKey).map(s => [s.accountKey, s]));
  return (analysisAccounts || []).map((account, index) => {
    const current = extractPassiveSlot(account, index);
    const fallbackKey = String(account?.accountId || `slot-${index}:${account?.currency || ""}`);
    const prev = prevByKey.get(current?.accountKey || fallbackKey) || null;
    if (!current) return prev;
    if (!prev || prev.currency !== current.currency) return current;
    const contiguous = prev.fromDate <= nextIsoDay(current.toDate) && current.fromDate <= nextIsoDay(prev.toDate);
    if (!contiguous) return current.toDate >= prev.toDate ? current : prev;
    const taxReady = prev.dividendTaxStatus === "ready" && current.dividendTaxStatus === "ready";
    const prevHasBondBeforeCurrent = (prev.income || []).some(
      r => r?.category === "bond_interest" && r?.date && r.date < current.fromDate
    );
    const bondPaidReady = current.bondInterestPaidStatus === "ready" &&
      (prev.bondInterestPaidStatus === "ready" || !prevHasBondBeforeCurrent);
    const prevRealizedOpts = prev.realizedOptionsStatus === "ready" && Array.isArray(prev.realizedOptions)
      ? prev.realizedOptions
      : (prev.expiredShortCalls || []).filter(r => r?.date && r.date < current.fromDate);
    const curRealizedOpts = current.realizedOptionsStatus === "ready" && Array.isArray(current.realizedOptions)
      ? current.realizedOptions
      : (current.expiredShortCalls || []);
    const realizedReady = current.realizedOptionsStatus === "ready" || prev.realizedOptionsStatus === "ready";
    return {
      accountKey: current.accountKey,
      currency: current.currency,
      fromDate: prev.fromDate < current.fromDate ? prev.fromDate : current.fromDate,
      toDate: prev.toDate > current.toDate ? prev.toDate : current.toDate,
      incomeStatus: "ready",
      dividendTaxStatus: taxReady ? "ready" : "unavailable",
      bondInterestPaidStatus: bondPaidReady ? "ready" : "unavailable",
      expiredCallsStatus: "ready",
      realizedOptionsStatus: realizedReady ? "ready" : "unavailable",
      income: dedupeByEventKey(prev.income, current.income),
      dividendTaxes: taxReady ? dedupeByEventKey(prev.dividendTaxes, current.dividendTaxes) : [],
      bondInterestPaid: bondPaidReady
        ? dedupeByEventKey(prev.bondInterestPaidStatus === "ready" ? prev.bondInterestPaid : [], current.bondInterestPaid)
        : [],
      expiredShortCalls: dedupeByEventKey(prev.expiredShortCalls, current.expiredShortCalls),
      realizedOptions: realizedReady ? dedupeByEventKey(prevRealizedOpts, curRealizedOpts) : [],
    };
  }).filter(Boolean);
}

export function writeUserPortfolioReport(user, payload, { connectionRevision, now = new Date() } = {}) {
  const asOf = reportDate(payload?.source?.asOf);
  const retrievedAt = normalizedNow(now).toISOString();
  if (!payload?.source?.userScoped || !["live", "multi_account_live"].includes(payload.source.mode)
    || !["linked", "linked_empty"].includes(payload.connection?.status)
    || !asOf || asOf > retrievedAt.slice(0, 10) || !payload.accounts?.length
    || !payload.analysisAccounts?.length
    || payload.analysisAccounts.some(account => !reportDate(account.reportDate))) {
    throw reportError("portfolio_report_not_verified");
  }
  // Persist broker inputs, never credentials, connection configuration, or a
  // newly calculated market/valuation overlay. Preserve report dates verbatim.
  const stored = Object.fromEntries([
    "generatedAt", "source", "summary", "accounts", "holdings", "sectors",
    "transactions", "performance", "performanceStatus", "dividends",
    "dividendStatus", "analysisAccounts"
  ].filter(key => payload[key] !== undefined).map(key => [key, payload[key]]));
  const json = JSON.stringify(stored);
  if (Buffer.byteLength(json) > 8 * 1024 * 1024) throw reportError("portfolio_report_too_large");
  const db = openUserDb(user);
  db.exec("BEGIN IMMEDIATE");
  try {
    if (!connectionRevision || portfolioConnectionRevision(user) !== connectionRevision) throw reportError("portfolio_connection_changed");
    const previous = db.prepare("SELECT max(report_date) AS report_date FROM portfolio_report_snapshots WHERE provider = ? AND connection_revision = ?")
      .get("ibkr_flex", connectionRevision);
    if (previous.report_date && previous.report_date > asOf) throw reportError("portfolio_report_older_than_saved");
    const aad = reportAad(user);
    db.prepare(`INSERT INTO portfolio_report_snapshots
      (provider, connection_revision, report_date, retrieved_at, payload_sha256, encrypted_json)
      VALUES (?, ?, ?, ?, ?, ?)
      ON CONFLICT(provider, connection_revision, report_date) DO UPDATE SET
        retrieved_at = excluded.retrieved_at,
        payload_sha256 = excluded.payload_sha256,
        encrypted_json = excluded.encrypted_json`)
      .run("ibkr_flex", connectionRevision, asOf, retrievedAt, reportHash(json), encryptJson(stored, aad));
    const existingLedgerRow = db.prepare(`SELECT encrypted_json FROM portfolio_passive_ledgers
      WHERE provider = ? AND connection_revision = ?`).get("ibkr_flex", connectionRevision)
      ?? db.prepare(`SELECT encrypted_json FROM portfolio_passive_ledgers
      WHERE provider = ? ORDER BY updated_at DESC LIMIT 1`).get("ibkr_flex");
    const prevSlots = existingLedgerRow ? (decryptJson(existingLedgerRow.encrypted_json, aad)?.slots || []) : [];
    const mergedSlots = mergePassiveLedgerSlots(prevSlots, stored.analysisAccounts);
    if (mergedSlots.length) {
      db.prepare(`INSERT INTO portfolio_passive_ledgers (provider, connection_revision, updated_at, encrypted_json)
        VALUES (?, ?, ?, ?)
        ON CONFLICT(provider, connection_revision) DO UPDATE SET
          updated_at = excluded.updated_at,
          encrypted_json = excluded.encrypted_json`)
        .run("ibkr_flex", connectionRevision, retrievedAt, encryptJson({ version: 1, slots: mergedSlots }, aad));
    }
    db.exec("COMMIT");
    return { reportAsOf: asOf, retrievedAt };
  } catch (error) {
    db.exec("ROLLBACK");
    throw error;
  }
}

export function readUserPortfolioPassiveLedger(user) {
  const revision = portfolioConnectionRevision(user);
  if (!revision) return [];
  const db = openUserDb(user);
  const aad = reportAad(user);
  const row = db.prepare(`SELECT encrypted_json FROM portfolio_passive_ledgers
    WHERE provider = ? AND connection_revision = ?`).get("ibkr_flex", revision)
    ?? db.prepare(`SELECT encrypted_json FROM portfolio_passive_ledgers
    WHERE provider = ? ORDER BY updated_at DESC LIMIT 1`).get("ibkr_flex");
  if (row) {
    try {
      return decryptJson(row.encrypted_json, aad)?.slots || [];
    } catch {
      return [];
    }
  }
  return [];
}

export function readUserPortfolioReport(user) {
  const revision = portfolioConnectionRevision(user);
  if (!revision) return null;
  const row = openUserDb(user).prepare(`SELECT report_date, retrieved_at, payload_sha256, encrypted_json
    FROM portfolio_report_snapshots WHERE provider = ? AND connection_revision = ?
    ORDER BY report_date DESC, retrieved_at DESC LIMIT 1`).get("ibkr_flex", revision);
  if (!row) return null;
  const payload = decryptJson(row.encrypted_json, reportAad(user));
  if (reportHash(JSON.stringify(payload)) !== row.payload_sha256 || payload.source?.asOf !== row.report_date) {
    throw reportError("portfolio_report_integrity_failure");
  }
  return { payload, reportAsOf: row.report_date, retrievedAt: row.retrieved_at };
}

function analysisScope(value) {
  const scope=String(value??'');
  if (!['home','summary','detail'].includes(scope)) throw reportError('portfolio_analysis_scope_invalid');
  return scope;
}

function analysisFingerprint(value) {
  const fingerprint=String(value??'').toLowerCase();
  if (!/^[a-f0-9]{64}$/.test(fingerprint)) throw reportError('portfolio_analysis_fingerprint_invalid');
  return fingerprint;
}

// Analysis overlays are private owner data. They live beside the encrypted
// broker report and are never copied into a public Fact OS/release artifact.
export function writeUserPortfolioAnalysis(user,{scope,inputFingerprint,asOf,reportDate:sourceReportDate,payload,
  connectionRevision:expectedRevision=null,now=new Date()}={}) {
  scope=analysisScope(scope);inputFingerprint=analysisFingerprint(inputFingerprint);
  asOf=reportDate(asOf);sourceReportDate=reportDate(sourceReportDate);
  if(!asOf||!sourceReportDate||!payload||typeof payload!=='object')throw reportError('portfolio_analysis_snapshot_invalid');
  const connectionRevision=portfolioConnectionRevision(user);
  if(!connectionRevision||expectedRevision&&connectionRevision!==expectedRevision)throw reportError('portfolio_connection_changed');
  const createdAt=normalizedNow(now).toISOString(),json=JSON.stringify(payload);
  if(Buffer.byteLength(json)>24*1024*1024)throw reportError('portfolio_analysis_too_large');
  const db=openUserDb(user);
  db.exec('BEGIN IMMEDIATE');
  try{
    if(portfolioConnectionRevision(user)!==connectionRevision||expectedRevision&&connectionRevision!==expectedRevision)
      throw reportError('portfolio_connection_changed');
    db.prepare(`INSERT INTO portfolio_analysis_snapshots
      (scope,input_fingerprint,connection_revision,as_of,report_date,created_at,payload_sha256,encrypted_json)
      VALUES (?,?,?,?,?,?,?,?)
      ON CONFLICT(scope,input_fingerprint) DO UPDATE SET
        connection_revision=excluded.connection_revision,as_of=excluded.as_of,
        report_date=excluded.report_date,created_at=excluded.created_at,
        payload_sha256=excluded.payload_sha256,encrypted_json=excluded.encrypted_json`)
      .run(scope,inputFingerprint,connectionRevision,asOf,sourceReportDate,createdAt,
        reportHash(json),encryptJson(payload,analysisAad(user)));
    // Bounded retention per owner/scope. Saved broker reports remain governed
    // by their own immutable history and are not removed here.
    db.prepare(`DELETE FROM portfolio_analysis_snapshots WHERE rowid IN (
      SELECT rowid FROM portfolio_analysis_snapshots WHERE scope=? AND connection_revision=?
      ORDER BY created_at DESC LIMIT -1 OFFSET 8
    )`).run(scope,connectionRevision);
    db.exec('COMMIT');
    return {scope,inputFingerprint,asOf,reportDate:sourceReportDate,createdAt};
  }catch(error){db.exec('ROLLBACK');throw error;}
}

export function readUserPortfolioAnalysis(user,{scope,inputFingerprint,asOf}={}) {
  scope=analysisScope(scope);inputFingerprint=analysisFingerprint(inputFingerprint);asOf=reportDate(asOf);
  if(!asOf)return null;
  const connectionRevision=portfolioConnectionRevision(user);
  if(!connectionRevision)return null;
  const db=openUserDb(user);
  const exact=db.prepare(`SELECT scope,input_fingerprint,as_of,report_date,created_at,payload_sha256,encrypted_json
    FROM portfolio_analysis_snapshots WHERE scope=? AND input_fingerprint=? AND connection_revision=? LIMIT 1`)
    .get(scope,inputFingerprint,connectionRevision);
  const row=exact??db.prepare(`SELECT scope,input_fingerprint,as_of,report_date,created_at,payload_sha256,encrypted_json
    FROM portfolio_analysis_snapshots WHERE scope=? AND connection_revision=? AND as_of=?
    ORDER BY created_at DESC LIMIT 1`).get(scope,connectionRevision,asOf);
  if(!row)return null;
  const payload=decryptJson(row.encrypted_json,analysisAad(user)),json=JSON.stringify(payload);
  if(reportHash(json)!==row.payload_sha256)throw reportError('portfolio_analysis_integrity_failure');
  return {payload,scope:row.scope,inputFingerprint:row.input_fingerprint,asOf:row.as_of,
    reportDate:row.report_date,createdAt:row.created_at,exact:row.input_fingerprint===inputFingerprint};
}

function cleanString(value) {
  return String(value || "").trim();
}

function normalizedNow(value = new Date()) {
  const parsed = value instanceof Date ? value : new Date(value);
  if (Number.isNaN(parsed.getTime())) throw new Error("Portfolio recovery timestamp is invalid.");
  return parsed;
}

function purgeExpiredPortfolioConnectionRecovery(db, now = new Date()) {
  const nowIso = normalizedNow(now).toISOString();
  return db.prepare(`
    DELETE FROM portfolio_connection_recovery
    WHERE expires_at <= ?
  `).run(nowIso).changes;
}

function activePortfolioConnectionRecovery(db, now = new Date()) {
  const nowIso = normalizedNow(now).toISOString();
  purgeExpiredPortfolioConnectionRecovery(db, nowIso);
  return db.prepare(`
    SELECT provider, deleted_at, expires_at
    FROM portfolio_connection_recovery
    WHERE provider = ? AND expires_at > ?
  `).get("ibkr_flex", nowIso);
}

function cleanToken(value) {
  return cleanString(value).replace(/\s+/g, "");
}

function cleanQueryId(value) {
  return cleanString(value).replace(/\s+/g, "");
}

function maskSecret(value) {
  const text = cleanString(value);
  if (!text) return "";
  const suffix = text.slice(-4);
  return `${"*".repeat(Math.max(8, Math.min(16, text.length - 4)))}${suffix}`;
}

function accountIdFor(input = {}) {
  const explicit = cleanString(input.id || input.accountId || input.connectionId).replace(/[^A-Za-z0-9_-]/g, "");
  if (explicit) return explicit.slice(0, 64);
  const queryId = cleanQueryId(input.ibkrFlexQueryId || input.queryId || input.portfolioQueryId);
  const token = cleanToken(input.ibkrFlexToken || input.flexToken || input.token || input.ibkrToken);
  const hash = crypto.createHash("sha256").update(`${queryId}:${token}`).digest("hex").slice(0, 16);
  return `ibkr_${hash}`;
}

function normalizePortfolioAccountInput(input = {}, index = 0) {
  const ibkrFlexToken = cleanToken(
    input.ibkrFlexToken || input.flexToken || input.token || input.ibkrToken
  );
  const ibkrFlexQueryId = cleanQueryId(
    input.ibkrFlexQueryId || input.queryId || input.portfolioQueryId
  );
  const ibkrFlexHistoryQueryId = cleanQueryId(
    input.ibkrFlexHistoryQueryId || input.historyQueryId || input.navHistoryQueryId
  );

  if (!/^[A-Za-z0-9_-]{12,256}$/.test(ibkrFlexToken)) {
    throw new Error("IBKR token format looks invalid.");
  }
  if (!/^\d{4,20}$/.test(ibkrFlexQueryId)) {
    throw new Error("IBKR portfolio Query ID must be numeric.");
  }
  if (ibkrFlexHistoryQueryId && !/^\d{4,20}$/.test(ibkrFlexHistoryQueryId)) {
    throw new Error("IBKR historical NAV Query ID must be numeric.");
  }

  const now = new Date().toISOString();
  return {
    id: accountIdFor(input),
    label: cleanString(input.label || input.accountLabel || input.name) || `IBKR account ${index + 1}`,
    provider: "ibkr_flex",
    ibkrFlexToken,
    ibkrFlexQueryId,
    ibkrFlexHistoryQueryId,
    ibkrFlexBaseUrl: "https://ndcdyn.interactivebrokers.com/AccountManagement/FlexWebService",
    createdAt: cleanString(input.createdAt) || now,
    updatedAt: cleanString(input.updatedAt) || now
  };
}

export function portfolioConnectionAccounts(connection = null) {
  if (!connection) return [];
  const rawAccounts = Array.isArray(connection.accounts)
    ? connection.accounts
    : connection.ibkrFlexToken && connection.ibkrFlexQueryId
      ? [
          {
            id: connection.id || connection.accountId,
            label: connection.label || connection.accountLabel || "IBKR account 1",
            ibkrFlexToken: connection.ibkrFlexToken,
            ibkrFlexQueryId: connection.ibkrFlexQueryId,
            ibkrFlexHistoryQueryId: connection.ibkrFlexHistoryQueryId,
            ibkrFlexBaseUrl: connection.ibkrFlexBaseUrl,
            createdAt: connection.createdAt,
            updatedAt: connection.updatedAt
          }
        ]
      : [];
  return rawAccounts.map((account, index) => normalizePortfolioAccountInput(account, index));
}

export function normalizePortfolioConnectionInput(input = {}) {
  const provider = cleanString(input.provider || "ibkr_flex");
  if (provider !== "ibkr_flex") {
    throw new Error("Only IBKR Third-Party Reports / Flex tokens are enabled for user connections right now.");
  }

  const accounts = Array.isArray(input.accounts)
    ? input.accounts.map((account, index) => normalizePortfolioAccountInput(account, index))
    : [normalizePortfolioAccountInput(input, 0)];

  if (!accounts.length) throw new Error("At least one IBKR/Yodlee account is required.");
  const first = accounts[0];
  return {
    provider,
    accounts,
    ibkrFlexToken: first.ibkrFlexToken,
    ibkrFlexQueryId: first.ibkrFlexQueryId,
    ibkrFlexHistoryQueryId: first.ibkrFlexHistoryQueryId,
    ibkrFlexBaseUrl: first.ibkrFlexBaseUrl
  };
}

export function classifyIbkrSyncError(errorMessage = "") {
  const clean = cleanString(errorMessage).toLowerCase();
  if (!clean) return "";
  if (
    /\berror\s*(1012|1013|1014|1015|1025)\b/.test(clean) ||
    /token has expired|token is invalid|ip address|query is invalid|query not found|not configured|token\/query id/.test(clean)
  ) {
    return "credential";
  }
  if (
    /\berror\s*(1003|1004|1018|1019)\b/.test(clean) ||
    /statement is incomplete|statement is not available|too many requests|generation in progress|try again shortly|not ready|temporarily|http\s*(429|500|502|503|504)|timeout|timed out|econnreset|etimedout|fetch failed/.test(clean)
  ) {
    return "transient";
  }
  return "unknown";
}

function publicConnectionStatus(row, connection = null, recovery = null) {
  const accounts = portfolioConnectionAccounts(connection);
  if (!row) {
    if (recovery) {
      return {
        registered: false,
        configured: false,
        provider: "IBKR Third-Party Reports",
        institution: "Interactive Brokers",
        status: "disconnected_recoverable",
        message: "Connection disconnected. Encrypted recovery is available for a limited time.",
        storage: "per_user_encrypted_sqlite",
        accountCount: 0,
        accounts: [],
        recoverable: true,
        disconnectedAt: recovery.deleted_at,
        undoUntil: recovery.expires_at
      };
    }
    return {
      registered: false,
      configured: false,
      provider: "IBKR Third-Party Reports",
      institution: "Interactive Brokers",
      status: "not_configured",
      message: "Connect your IBKR Third-Party Reports token to load your own portfolio.",
      storage: "per_user_encrypted_sqlite",
      accountCount: 0,
      accounts: []
    };
  }

  const first = accounts[0] || {};
  return {
    registered: true,
    configured: true,
    provider: "IBKR Third-Party Reports",
    institution: "Interactive Brokers",
    status: row.status || "configured",
    message: row.last_error
      ? "Connection is saved but the latest sync failed. Check the token/query ids."
      : "Connection is saved in your encrypted user portfolio database.",
    storage: "per_user_encrypted_sqlite",
    updatedAt: row.updated_at,
    lastConnectedAt: row.last_connected_at || "",
    lastError: row.last_error || "",
    lastErrorType: classifyIbkrSyncError(row.last_error),
    accountCount: accounts.length,
    tokenPreview: first.ibkrFlexToken ? maskSecret(first.ibkrFlexToken) : "",
    queryId: first.ibkrFlexQueryId || "",
    accounts: accounts.map((account, index) => ({
      id: account.id,
      label: account.label || `IBKR account ${index + 1}`,
      provider: "IBKR Third-Party Reports",
      institution: "Interactive Brokers",
      tokenPreview: maskSecret(account.ibkrFlexToken),
      queryId: account.ibkrFlexQueryId,
      updatedAt: account.updatedAt || row.updated_at
    }))
  };
}

export function readPortfolioConnection(user) {
  const db = openUserDb(user);
  const row = db.prepare(`
    SELECT provider, status, encrypted_json, created_at, updated_at, last_connected_at, last_error
    FROM portfolio_connections
    WHERE provider = ?
  `).get("ibkr_flex");
  if (!row) {
    const recovery = activePortfolioConnectionRecovery(db);
    return {
      configured: false,
      status: publicConnectionStatus(null, null, recovery),
      config: null
    };
  }
  const config = decryptJson(row.encrypted_json);
  return {
    configured: true,
    config,
    revision: reportHash(row.encrypted_json),
    status: publicConnectionStatus(row, config)
  };
}

export function readPortfolioConnectionStatus(user) {
  const connection = readPortfolioConnection(user);
  const status = connection.status;
  if (!connection.configured) return status;
  const db = openUserDb(user);
  const nav = db.prepare(`
    SELECT COUNT(*) AS point_count, COUNT(DISTINCT account_id) AS account_count,
           MIN(date) AS start_date, MAX(date) AS end_date
    FROM portfolio_nav_points
    WHERE account_id != 'portfolio'
  `).get();
  const latestReport = connection.revision ? db.prepare(`
    SELECT report_date, retrieved_at
    FROM portfolio_report_snapshots
    WHERE provider = ? AND connection_revision = ?
    ORDER BY report_date DESC, retrieved_at DESC LIMIT 1
  `).get("ibkr_flex", connection.revision) : null;
  const accountSyncRows = db.prepare(`
    SELECT account_id, query_id, status, holdings_count, last_synced_at, last_error, updated_at
    FROM portfolio_account_sync_status
  `).all();
  const syncByAccountId = new Map(accountSyncRows.map((row) => [String(row.account_id), row]));
  const syncByQueryId = new Map(accountSyncRows.map((row) => [String(row.query_id), row]));
  const enrichedAccounts = (status.accounts || []).map((account) => {
    const syncRow = syncByAccountId.get(String(account.id)) || syncByQueryId.get(String(account.queryId)) || null;
    return {
      ...account,
      syncStatus: syncRow?.status || (status.status === "linked" || status.status === "linked_empty" ? "verified" : "pending"),
      holdingsCount: syncRow?.holdings_count ?? null,
      lastSyncAt: syncRow?.last_synced_at || "",
      lastError: syncRow?.last_error || "",
      lastErrorType: classifyIbkrSyncError(syncRow?.last_error || "")
    };
  });
  const syncState = status.status === "linked" || status.status === "linked_empty"
    ? "connected"
    : status.status === "error" || status.lastError
      ? "sync_failed"
      : "saved_needs_validation";
  return {
    ...status,
    accounts: enrichedAccounts,
    syncState,
    dailySyncEnabled: process.env.PORTFOLIO_NAV_AUTO_CAPTURE !== "false",
    latestReport: latestReport ? {
      reportDate: latestReport.report_date,
      retrievedAt: latestReport.retrieved_at
    } : null,
    navHistory: {
      pointCount: Number(nav?.point_count || 0),
      accountCount: Number(nav?.account_count || 0),
      startDate: nav?.start_date || "",
      endDate: nav?.end_date || ""
    }
  };
}

export function writePortfolioAccountSyncStatuses(user, entries = []) {
  if (!user || !Array.isArray(entries) || !entries.length) return;
  const db = openUserDb(user);
  const now = new Date().toISOString();
  const upsert = db.prepare(`
    INSERT INTO portfolio_account_sync_status (
      account_id, query_id, status, holdings_count, last_synced_at, last_error, updated_at
    ) VALUES (?, ?, ?, ?, ?, ?, ?)
    ON CONFLICT(account_id) DO UPDATE SET
      query_id = excluded.query_id,
      status = excluded.status,
      holdings_count = COALESCE(excluded.holdings_count, portfolio_account_sync_status.holdings_count),
      last_synced_at = CASE
        WHEN excluded.last_synced_at != '' THEN excluded.last_synced_at
        ELSE portfolio_account_sync_status.last_synced_at
      END,
      last_error = excluded.last_error,
      updated_at = excluded.updated_at
  `);
  db.exec("BEGIN IMMEDIATE");
  try {
    for (const entry of entries) {
      const accountId = cleanString(entry?.accountId || entry?.id);
      const queryId = cleanQueryId(entry?.queryId || entry?.ibkrFlexQueryId);
      if (!accountId) continue;
      const ok = Boolean(entry?.ok);
      upsert.run(
        accountId,
        queryId,
        ok ? "verified" : "failed",
        Number.isFinite(entry?.holdingsCount) ? Number(entry.holdingsCount) : null,
        ok ? now : "",
        ok ? "" : cleanString(entry?.error).slice(0, 500),
        now
      );
    }
    db.exec("COMMIT");
  } catch (error) {
    db.exec("ROLLBACK");
    throw error;
  }
}

export function savePortfolioConnection(user, input = {}) {
  const config = normalizePortfolioConnectionInput(input);
  const db = openUserDb(user);
  const now = new Date().toISOString();
  const existing = db.prepare(`
    SELECT created_at FROM portfolio_connections WHERE provider = ?
  `).get(config.provider);
  const encryptedJson = encryptJson(config);
  const keepAccountIds = new Set((config.accounts || []).map((acc) => String(acc.id)));
  db.exec("BEGIN IMMEDIATE");
  try {
    db.prepare(`
      INSERT INTO portfolio_connections (
        provider,
        status,
        encrypted_json,
        created_at,
        updated_at,
        last_connected_at,
        last_error
      )
      VALUES (?, ?, ?, ?, ?, ?, ?)
      ON CONFLICT(provider) DO UPDATE SET
        status = excluded.status,
        encrypted_json = excluded.encrypted_json,
        updated_at = excluded.updated_at,
        last_error = excluded.last_error
    `).run(
      config.provider,
      "configured",
      encryptedJson,
      existing?.created_at || now,
      now,
      "",
      ""
    );
    db.prepare("DELETE FROM portfolio_connection_recovery WHERE provider = ?")
      .run(config.provider);
    const existingSyncRows = db.prepare("SELECT account_id FROM portfolio_account_sync_status").all();
    const deleteSync = db.prepare("DELETE FROM portfolio_account_sync_status WHERE account_id = ?");
    for (const row of existingSyncRows) {
      if (!keepAccountIds.has(String(row.account_id))) {
        deleteSync.run(row.account_id);
      }
    }
    db.exec("COMMIT");
  } catch (error) {
    db.exec("ROLLBACK");
    throw error;
  }
  return readPortfolioConnectionStatus(user);
}

export function addPortfolioAccount(user, input = {}) {
  const db = openUserDb(user);
  const existing = readPortfolioConnection(user);
  const accounts = existing.config ? portfolioConnectionAccounts(existing.config) : [];
  const replaceTarget = cleanString(input.replaceAccountId || "");
  const replaceFailed = input.replaceFailedAccounts === true || input.replaceFailedAccounts === "true";
  const failedIds = new Set();
  const syncFailedRows = db.prepare(
    "SELECT account_id, query_id, last_synced_at, last_error FROM portfolio_account_sync_status WHERE status = 'failed'"
  ).all();
  for (const row of syncFailedRows) {
    // Never auto-replace previously verified accounts that merely hit a transient
    // IBKR maintenance / settlement-window error (Error 1003/1004/1018/1019).
    if (cleanString(row.last_synced_at) && classifyIbkrSyncError(row.last_error) === "transient") {
      continue;
    }
    if (row.account_id) failedIds.add(String(row.account_id));
    if (row.query_id) failedIds.add(String(row.query_id));
  }
  const incomingQueryId = cleanQueryId(input.ibkrFlexQueryId || input.queryId || input.portfolioQueryId);
  const incomingLabelKey = cleanString(input.label || input.accountLabel || input.name).toLowerCase();
  const isSameLabelFailedRenewal = (account) =>
    Boolean(incomingLabelKey) &&
    cleanString(account.label).toLowerCase() === incomingLabelKey &&
    (failedIds.has(account.id) || failedIds.has(account.ibkrFlexQueryId));
  const matchingIndex = accounts.findIndex(
    (account) =>
      (replaceTarget && (account.id === replaceTarget || account.ibkrFlexQueryId === replaceTarget)) ||
      account.ibkrFlexQueryId === incomingQueryId ||
      isSameLabelFailedRenewal(account)
  );
  const nextAccount = normalizePortfolioAccountInput(
    {
      ...input,
      createdAt: matchingIndex >= 0 ? accounts[matchingIndex].createdAt : input.createdAt
    },
    matchingIndex >= 0 ? matchingIndex : accounts.length
  );
  const nextAccounts = accounts.filter((account) => {
    if (account.id === nextAccount.id) return false;
    if (account.ibkrFlexQueryId === nextAccount.ibkrFlexQueryId) return false;
    if (replaceTarget && (account.id === replaceTarget || account.ibkrFlexQueryId === replaceTarget)) {
      return false;
    }
    if (isSameLabelFailedRenewal(account)) {
      return false;
    }
    if (replaceFailed && (failedIds.has(account.id) || failedIds.has(account.ibkrFlexQueryId))) {
      return false;
    }
    return true;
  });
  nextAccounts.push(nextAccount);
  const status = savePortfolioConnection(user, {
    provider: "ibkr_flex",
    accounts: nextAccounts
  });
  db.prepare(`
    UPDATE portfolio_connections
    SET last_connected_at = COALESCE(last_connected_at, '')
    WHERE provider = ?
  `).run("ibkr_flex");
  return {
    ...status,
    addedAccountId: nextAccount.id,
    addedQueryId: nextAccount.ibkrFlexQueryId
  };
}

export function removePortfolioAccount(user, accountKey = "") {
  const target = String(accountKey ?? "").trim();
  if (!target) throw new Error("Account identifier is required.");
  const existing = readPortfolioConnection(user);
  const accounts = existing.config ? portfolioConnectionAccounts(existing.config) : [];
  if (!accounts.length) throw new Error("No IBKR account is currently connected.");
  const remaining = accounts.filter(
    (acc) => acc.id !== target && acc.ibkrFlexQueryId !== target
  );
  if (remaining.length === accounts.length) {
    throw new Error("Matching IBKR account was not found.");
  }
  if (remaining.length === 0) {
    return deletePortfolioConnection(user);
  }
  return savePortfolioConnection(user, {
    provider: "ibkr_flex",
    accounts: remaining,
  });
}

export function markPortfolioConnectionSync(user, { ok, error = "" } = {}) {
  const db = openUserDb(user);
  const now = new Date().toISOString();
  db.prepare(`
    UPDATE portfolio_connections
    SET status = ?,
        last_connected_at = CASE WHEN ? != '' THEN ? ELSE last_connected_at END,
        last_error = ?,
        updated_at = ?
    WHERE provider = ?
  `).run(
    ok ? "linked" : "error",
    ok ? now : "",
    ok ? now : "",
    ok ? "" : cleanString(error).slice(0, 500),
    now,
    "ibkr_flex"
  );
}

export function deletePortfolioConnection(user, {
  now = new Date(),
  gracePeriodMs = portfolioConnectionRecoveryTtlMs
} = {}) {
  const db = openUserDb(user);
  const nowDate = normalizedNow(now);
  const nowIso = nowDate.toISOString();
  const safeGracePeriodMs = Math.max(
    60_000,
    Math.min(60 * 60_000, Number(gracePeriodMs) || portfolioConnectionRecoveryTtlMs)
  );
  const expiresAt = new Date(nowDate.getTime() + safeGracePeriodMs).toISOString();
  db.exec("BEGIN IMMEDIATE");
  try {
    purgeExpiredPortfolioConnectionRecovery(db, nowIso);
    const connection = db.prepare(`
      SELECT provider, encrypted_json, created_at
      FROM portfolio_connections
      WHERE provider = ?
    `).get("ibkr_flex");
    if (!connection) {
      const recovery = activePortfolioConnectionRecovery(db, nowIso);
      db.exec("COMMIT");
      return {
        deleted: false,
        recoverable: Boolean(recovery),
        undoUntil: recovery?.expires_at || ""
      };
    }
    db.prepare(`
      INSERT INTO portfolio_connection_recovery (
        provider,
        encrypted_json,
        connection_created_at,
        deleted_at,
        expires_at
      )
      VALUES (?, ?, ?, ?, ?)
      ON CONFLICT(provider) DO UPDATE SET
        encrypted_json = excluded.encrypted_json,
        connection_created_at = excluded.connection_created_at,
        deleted_at = excluded.deleted_at,
        expires_at = excluded.expires_at
    `).run(
      connection.provider,
      connection.encrypted_json,
      connection.created_at,
      nowIso,
      expiresAt
    );
    db.prepare("DELETE FROM portfolio_connections WHERE provider = ?")
      .run(connection.provider);
    db.exec("COMMIT");
    return { deleted: true, recoverable: true, undoUntil: expiresAt };
  } catch (error) {
    db.exec("ROLLBACK");
    throw error;
  }
}

export function restorePortfolioConnection(user, { now = new Date() } = {}) {
  const db = openUserDb(user);
  const nowIso = normalizedNow(now).toISOString();
  db.exec("BEGIN IMMEDIATE");
  try {
    purgeExpiredPortfolioConnectionRecovery(db, nowIso);
    const existing = db.prepare(`
      SELECT provider FROM portfolio_connections WHERE provider = ?
    `).get("ibkr_flex");
    if (existing) {
      db.prepare("DELETE FROM portfolio_connection_recovery WHERE provider = ?")
        .run("ibkr_flex");
      db.exec("COMMIT");
      return { restored: false, reason: "connection_exists" };
    }
    const recovery = db.prepare(`
      SELECT provider, encrypted_json, connection_created_at, expires_at
      FROM portfolio_connection_recovery
      WHERE provider = ? AND expires_at > ?
    `).get("ibkr_flex", nowIso);
    if (!recovery) {
      db.exec("COMMIT");
      return { restored: false, reason: "recovery_unavailable" };
    }
    db.prepare(`
      INSERT INTO portfolio_connections (
        provider,
        status,
        encrypted_json,
        created_at,
        updated_at,
        last_connected_at,
        last_error
      )
      VALUES (?, ?, ?, ?, ?, ?, ?)
    `).run(
      recovery.provider,
      "configured",
      recovery.encrypted_json,
      recovery.connection_created_at || nowIso,
      nowIso,
      "",
      ""
    );
    db.prepare("DELETE FROM portfolio_connection_recovery WHERE provider = ?")
      .run(recovery.provider);
    db.exec("COMMIT");
    return { restored: true, reason: "restored" };
  } catch (error) {
    db.exec("ROLLBACK");
    throw error;
  }
}

export function writeUserPortfolioNavPoint(user, point) {
  if (!point) return;
  writeUserPortfolioNavPoints(user, [point]);
}

export function writeUserPortfolioNavPoints(user, points = []) {
  if (!Array.isArray(points) || !points.length) return 0;
  const valid = [];
  for (const point of points) {
    const accountId = cleanString(point?.accountId || "portfolio") || "portfolio";
    const date = reportDate(cleanString(point?.date || ""));
    const nav = Number(point?.nav ?? point?.value);
    if (!date || !Number.isFinite(nav) || nav <= 0) continue;
    valid.push({
      accountId,
      date,
      nav,
      cash: Number.isFinite(Number(point?.cash)) ? Number(point.cash) : null,
      source: cleanString(point?.source || ""),
      sourceDate: cleanString(point?.sourceDate || date),
      payload: point?.payload && typeof point.payload === "object" ? point.payload : {}
    });
  }
  if (!valid.length) return 0;

  const db = openUserDb(user);
  const nowIso = new Date().toISOString();
  const readExistingStmt = db.prepare(
    "SELECT source, payload_json FROM portfolio_nav_points WHERE account_id = ? AND date = ?"
  );
  const upsertStmt = db.prepare(`
    INSERT INTO portfolio_nav_points (
      account_id,
      date,
      nav,
      cash,
      source,
      source_date,
      payload_json,
      updated_at
    )
    VALUES (?, ?, ?, ?, ?, ?, ?, ?)
    ON CONFLICT(account_id, date) DO UPDATE SET
      nav = excluded.nav,
      cash = COALESCE(excluded.cash, portfolio_nav_points.cash),
      source = excluded.source,
      source_date = excluded.source_date,
      payload_json = excluded.payload_json,
      updated_at = excluded.updated_at
  `);

  db.exec("BEGIN IMMEDIATE");
  let written = 0;
  try {
    for (const item of valid) {
      const existing = readExistingStmt.get(item.accountId, item.date);
      // Do not overwrite an audited broker EquitySummaryInBase NAV with an approximate holdings sum on the same date.
      if (
        existing?.source === "ibkr_equity_summary_in_base" &&
        item.source &&
        item.source !== "ibkr_equity_summary_in_base" &&
        item.source !== "owner_historical_restoration"
      ) {
        continue;
      }
      const prevPayload = existing ? (parsePayload(existing.payload_json) || {}) : {};
      const mergedPayload = {
        ...prevPayload,
        ...item.payload,
        ...(prevPayload.inceptionDate && !item.payload.inceptionDate ? { inceptionDate: prevPayload.inceptionDate } : {}),
        ...(prevPayload.dateOpened && !item.payload.dateOpened ? { dateOpened: prevPayload.dateOpened } : {})
      };
      upsertStmt.run(
        item.accountId,
        item.date,
        item.nav,
        item.cash,
        item.source,
        item.sourceDate,
        JSON.stringify(mergedPayload),
        nowIso
      );
      written += 1;
    }
    db.exec("COMMIT");
    return written;
  } catch (error) {
    db.exec("ROLLBACK");
    throw error;
  }
}

function inferBackupAccountInception(account = {}) {
  const explicit = reportDate(cleanString(account.inceptionDate || ""));
  const opened = reportDate(cleanString(account.dateOpened || ""));
  const positive = (account.navHistory || [])
    .filter((r) => reportDate(cleanString(r?.date)) && Number.isFinite(Number(r?.nav)) && Number(r.nav) > 0)
    .sort((a, b) => a.date.localeCompare(b.date));
  const firstPositiveDate = positive[0]?.date || null;
  if (explicit) return firstPositiveDate && explicit > firstPositiveDate ? firstPositiveDate : explicit;
  const h = account.historyEvidence;
  if (firstPositiveDate && h?.cashStatus === "ready" && h?.tradeStatus === "ready") {
    const fromDate = reportDate(cleanString(h.fromDate));
    const earliest = [
      firstPositiveDate,
      ...(h.realized || []).map((r) => r?.date),
      ...(h.cashFlows || []).map((r) => r?.date),
      ...(h.income || []).map((r) => r?.date)
    ].filter((d) => reportDate(cleanString(d))).sort()[0];
    if (fromDate && earliest && fromDate < earliest) return firstPositiveDate;
  }
  if (opened) return firstPositiveDate && opened > firstPositiveDate ? firstPositiveDate : opened;
  return null;
}

export function readUserHistoricalAccountBackup(user) {
  const id = userIdFromUser(user);
  const adminHash = cleanPortfolioHash(user?.adminPortfolioHash);
  if (!id && !adminHash) return new Map();
  const dbPath = userDbPath(user);
  if (!fs.existsSync(dbPath)) return new Map();
  const hash = userHashFromUser(user);
  const db = openUserDb(user);
  const meta = db.prepare(`
    SELECT COUNT(*) AS cnt, COALESCE(MAX(retrieved_at), '') AS max_ret
    FROM portfolio_report_snapshots
    WHERE provider = ?
  `).get("ibkr_flex");
  if (!meta?.cnt) return new Map();
  const signature = `${meta.cnt}:${meta.max_ret}`;
  const cached = historicalAccountBackupCache.get(hash);
  if (cached?.signature === signature) return cached.byAccount;

  const aad = reportAad(user);
  const rows = db.prepare(`
    SELECT connection_revision, report_date, retrieved_at, encrypted_json
    FROM portfolio_report_snapshots
    WHERE provider = ?
    ORDER BY report_date ASC, retrieved_at ASC
  `).all("ibkr_flex");

  const byAccount = new Map();
  for (const row of rows) {
    let payload = null;
    try {
      payload = decryptJson(row.encrypted_json, aad);
    } catch {
      continue;
    }
    const brokerAccounts = payload?.accounts || [];
    const analysisAccounts = payload?.analysisAccounts || [];
    for (let i = 0; i < analysisAccounts.length; i += 1) {
      const account = analysisAccounts[i];
      const accountId = cleanString(account?.accountId || brokerAccounts[i]?.id || "");
      const currency = cleanString(account?.currency || "");
      if (!accountId) continue;
      let entry = byAccount.get(accountId);
      if (!entry) {
        entry = {
          accountId,
          currency,
          navByDate: new Map(),
          inceptionDate: null,
          dateOpened: null,
          latestHistoryEvidenceByCurrency: new Map()
        };
        byAccount.set(accountId, entry);
      }
      if (currency && !entry.currency) entry.currency = currency;
      const opened = reportDate(cleanString(account?.dateOpened));
      if (opened && (!entry.dateOpened || opened < entry.dateOpened)) entry.dateOpened = opened;
      const inferredInc = inferBackupAccountInception(account);
      if (inferredInc) {
        const isFundedAfterOpen = opened && inferredInc > opened;
        if (!entry.inceptionDate || isFundedAfterOpen || (!entry.fundedAfterOpen && inferredInc < entry.inceptionDate)) {
          entry.inceptionDate = inferredInc;
          if (isFundedAfterOpen) entry.fundedAfterOpen = true;
        }
      }
      // Prefer multi-day broker EquitySummaryInBase snapshots over degraded fallback snapshots
      const points = Array.isArray(account?.navHistory) ? account.navHistory : [];
      const isRichHistory = points.length > 70 || account?.navHistoryStatus?.source === "broker_report";
      for (const pt of points) {
        const d = reportDate(cleanString(pt?.date));
        const nav = Number(pt?.nav ?? pt?.value);
        if (!d || !Number.isFinite(nav) || nav <= 0) continue;
        const prev = entry.navByDate.get(d);
        if (!prev || isRichHistory || (!prev.rich && d === row.report_date)) {
          entry.navByDate.set(d, {
            date: d,
            nav,
            source: isRichHistory ? "ibkr_equity_summary_in_base" : (pt?.source || "saved_report_snapshot"),
            rich: isRichHistory
          });
        }
      }
      const exactReportDate = reportDate(cleanString(account?.reportDate));
      const exactReportedNav = Number(account?.reportedNav);
      if (exactReportDate && Number.isFinite(exactReportedNav) && exactReportedNav > 0) {
        entry.navByDate.set(exactReportDate, {
          date: exactReportDate,
          nav: exactReportedNav,
          source: "ibkr_equity_summary_in_base",
          rich: true
        });
      }
      if (
        currency &&
        account?.historyEvidence?.fromDate &&
        account?.historyEvidence?.toDate &&
        account?.historyEvidenceStatus !== "retained_from_last_verified_report"
      ) {
        const prevEv = entry.latestHistoryEvidenceByCurrency.get(currency);
        if (!prevEv || account.historyEvidence.toDate >= prevEv.toDate) {
          entry.latestHistoryEvidenceByCurrency.set(currency, account.historyEvidence);
        }
      }
    }
  }

  historicalAccountBackupCache.set(hash, { signature, byAccount });
  while (historicalAccountBackupCache.size > 64) {
    historicalAccountBackupCache.delete(historicalAccountBackupCache.keys().next().value);
  }
  return byAccount;
}

export function readUserPortfolioNavPoints(user, accountId = "portfolio", limit = 5000) {
  const db = openUserDb(user);
  const normalizedAccountId = cleanString(accountId || "portfolio") || "portfolio";
  const rowLimit = Math.max(1, Math.min(10000, Number(limit) || 5000));
  return db.prepare(`
    SELECT account_id, date, nav, cash, source, source_date, updated_at, payload_json
    FROM (
      SELECT account_id, date, nav, cash, source, source_date, updated_at, payload_json
      FROM portfolio_nav_points
      WHERE account_id = ?
      ORDER BY date DESC
      LIMIT ?
    )
    ORDER BY date ASC
  `).all(normalizedAccountId, rowLimit).map((row) => ({
    accountId: row.account_id,
    date: row.date,
    value: row.nav,
    nav: row.nav,
    cash: row.cash,
    source: row.source || "",
    sourceDate: row.source_date || "",
    updatedAt: row.updated_at,
    payload: parsePayload(row.payload_json) || {}
  }));
}

export function recordPortfolioUser(user) {
  const userId = userIdFromUser(user);
  if (!userId || user.provider === "local-dev" || user.isAnonymous === true) return null;
  const email = cleanString(user?.email).toLowerCase();
  const name = cleanString(user?.name || user?.fullName || user?.user_metadata?.full_name);
  const avatar = cleanString(user?.avatar || user?.picture);
  const provider = cleanString(user?.provider);
  const nowMs = Date.now();
  const lastSignInAt = verifiedLoginTime({ lastSignInAt: user.lastSignInAt }, nowMs);
  const signature = JSON.stringify([userId, email, name, avatar, provider, lastSignInAt]);
  const cached = portfolioUserRecordCache.get(userId);
  if (
    cached?.signature === signature &&
    nowMs - cached.recordedAt < portfolioUserRecordTtlMs
  ) {
    portfolioUserRecordCacheHits += 1;
    portfolioUserRecordCache.delete(userId);
    portfolioUserRecordCache.set(userId, cached);
    return cached.result;
  }

  const hash = userHash(userId);
  const now = new Date(nowMs).toISOString();
  const db = openAdminRegistryDb();
  db.prepare(`
    INSERT INTO portfolio_user_registry (
      user_hash,
      user_id,
      email,
      name,
      avatar,
      provider,
      first_seen_at,
      last_seen_at,
      last_sign_in_at
    )
    VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)
    ON CONFLICT(user_hash) DO UPDATE SET
      user_id = excluded.user_id,
      email = excluded.email,
      name = excluded.name,
      avatar = excluded.avatar,
      provider = excluded.provider,
      last_seen_at = MAX(portfolio_user_registry.last_seen_at, excluded.last_seen_at),
      last_sign_in_at = CASE WHEN excluded.last_sign_in_at IS NOT NULL AND
        (portfolio_user_registry.last_sign_in_at IS NULL OR
          excluded.last_sign_in_at > portfolio_user_registry.last_sign_in_at)
        THEN excluded.last_sign_in_at ELSE portfolio_user_registry.last_sign_in_at END
  `).run(hash, userId, email, name, avatar, provider, now, now, lastSignInAt);
  const result = { userHash: hash, userId, email, name, avatar, provider };
  portfolioUserRecordWrites += 1;
  portfolioUserRecordCache.delete(userId);
  portfolioUserRecordCache.set(userId, {
    signature,
    recordedAt: nowMs,
    result
  });
  while (portfolioUserRecordCache.size > portfolioUserRecordCacheMaxEntries) {
    portfolioUserRecordCache.delete(portfolioUserRecordCache.keys().next().value);
  }
  return result;
}

export function portfolioUserRecordCacheStats() {
  return {
    entries: portfolioUserRecordCache.size,
    hits: portfolioUserRecordCacheHits,
    writes: portfolioUserRecordWrites,
    ttlMs: portfolioUserRecordTtlMs,
    maxEntries: portfolioUserRecordCacheMaxEntries
  };
}

export function resetPortfolioUserRecordCacheForTests() {
  portfolioUserRecordCache.clear();
  portfolioUserRecordCacheHits = 0;
  portfolioUserRecordWrites = 0;
}

function readRegistryRows() {
  const db = openAdminRegistryDb();
  return db.prepare(`
    SELECT user_hash, user_id, email, name, avatar, provider, first_seen_at, last_seen_at, last_sign_in_at
    FROM portfolio_user_registry
    ORDER BY last_seen_at DESC
  `).all();
}

export function findUserHashByEmail(email) {
  const clean = String(email || "").trim().toLowerCase();
  if (!clean) return null;
  try {
    const db = openAdminRegistryDb();
    const row = db
      .prepare(`
        SELECT user_hash, user_id, email, name
        FROM portfolio_user_registry
        WHERE lower(email) = ?
        ORDER BY last_seen_at DESC
        LIMIT 1
      `)
      .get(clean);
    if (!row?.user_hash) return null;
    return {
      userHash: row.user_hash,
      userId: row.user_id || "",
      email: row.email || clean,
      name: row.name || ""
    };
  } catch {
    return null;
  }
}

function listPortfolioHashes() {
  if (!fs.existsSync(userPortfolioRoot)) return [];
  return fs.readdirSync(userPortfolioRoot, { withFileTypes: true })
    .filter((entry) => entry.isDirectory() && cleanPortfolioHash(entry.name))
    .map((entry) => entry.name.toLowerCase());
}

function readPortfolioSummaryForHash(hash, registryRow = null) {
  const cleaned = cleanPortfolioHash(hash);
  if (!cleaned) return null;
  const dbPath = userDbPathForHash(cleaned);
  const exists = fs.existsSync(dbPath);
  const base = {
    userHash: cleaned,
    userId: cleanString(registryRow?.user_id),
    email: cleanString(registryRow?.email),
    name: cleanString(registryRow?.name),
    avatar: cleanString(registryRow?.avatar),
    provider: cleanString(registryRow?.provider),
    firstSeenAt: cleanString(registryRow?.first_seen_at),
    lastSeenAt: cleanString(registryRow?.last_seen_at),
    lastSignInAt: verifiedLoginTime({ lastSignInAt: registryRow?.last_sign_in_at }),
    databaseExists: exists,
    databaseUpdatedAt: "",
    connection: {
      registered: false,
      configured: false,
      status: exists ? "not_configured" : "no_database",
      message: exists ? "No saved IBKR/Yodlee connection." : "No user portfolio database yet.",
      accountCount: 0,
      accounts: []
    },
    nav: {
      latestDate: "",
      latestValue: 0,
      pointCount: 0,
      accountCount: 0
    }
  };

  if (!exists) return base;

  try {
    const stats = fs.statSync(dbPath);
    base.databaseUpdatedAt = stats.mtime.toISOString();
  } catch {}

  try {
    const db = openUserDb({ adminPortfolioHash: cleaned });
    const row = db.prepare(`
      SELECT provider, status, encrypted_json, created_at, updated_at, last_connected_at, last_error
      FROM portfolio_connections
      WHERE provider = ?
    `).get("ibkr_flex");
    if (row) {
      try {
        const config = decryptJson(row.encrypted_json);
        base.connection = publicConnectionStatus(row, config);
      } catch (error) {
        base.connection = {
          registered: true,
          configured: false,
          status: "decrypt_error",
          message: "Saved connection exists, but the admin key cannot decrypt it.",
          lastError: error.message,
          accountCount: 0,
          accounts: []
        };
      }
    }

    const navLatest = db.prepare(`
      SELECT account_id, date, nav, cash, updated_at
      FROM portfolio_nav_points
      ORDER BY date DESC, updated_at DESC
      LIMIT 1
    `).get();
    const navStats = db.prepare(`
      SELECT COUNT(*) AS point_count, COUNT(DISTINCT account_id) AS account_count
      FROM portfolio_nav_points
    `).get();
    base.nav = {
      latestDate: cleanString(navLatest?.date),
      latestValue: Number(navLatest?.nav || 0),
      cash: Number(navLatest?.cash || 0),
      pointCount: Number(navStats?.point_count || 0),
      accountCount: Number(navStats?.account_count || 0),
      updatedAt: cleanString(navLatest?.updated_at)
    };
  } catch (error) {
    base.connection = {
      ...base.connection,
      status: "read_error",
      message: error.message
    };
  }

  return base;
}

export function listAdminPortfolioUsers() {
  const rows = readRegistryRows();
  const rowsByHash = new Map(rows.map((row) => [cleanPortfolioHash(row.user_hash), row]));
  const hashes = new Set([...rowsByHash.keys()].filter(Boolean));
  for (const hash of listPortfolioHashes()) hashes.add(hash);
  const users = [...hashes]
    .map((hash) => readPortfolioSummaryForHash(hash, rowsByHash.get(hash)))
    .filter(Boolean)
    .map((user) => ({ ...user, portfolioRegistration: portfolioRegistration(user) }))
    .sort(compareAdminLastSignIn);
  const summary = users.reduce((acc, user) => {
    const accountCount = Number(user.connection?.accountCount || 0);
    const nav = Number(user.nav?.latestValue || 0);
    acc.users += 1;
    acc.accounts += accountCount;
    acc.linked += user.connection?.status === "linked" ? 1 : 0;
    acc.errors += String(user.connection?.status || "").includes("error") ? 1 : 0;
    acc.latestNav += Number.isFinite(nav) ? nav : 0;
    if (user.portfolioRegistration === "registered") acc.registered += 1;
    else if (user.portfolioRegistration === "not_registered") acc.notRegistered += 1;
    else acc.registrationUnknown += 1;
    return acc;
  }, { users: 0, accounts: 0, linked: 0, errors: 0, latestNav: 0,
    registered: 0, notRegistered: 0, registrationUnknown: 0 });
  return {
    generatedAt: new Date().toISOString(),
    sort: "last_sign_in_desc_nulls_last",
    coverage: "observed_authenticated_api_users_and_saved_portfolios",
    summary,
    users
  };
}

export function portfolioRegistration(user) {
  const connection = user?.connection || {};
  // A saved but broken connection is still registered. A DB or an old NAV alone is not.
  if (connection.registered === true || connection.configured === true || Number(connection.accountCount) > 0) return "registered";
  if (connection.status === "read_error") return "unknown";
  return "not_registered";
}

export function compareAdminLastSignIn(left, right) {
  const time = (user) => Date.parse(verifiedLoginTime({ lastSignInAt: user?.lastSignInAt }) || "") || 0;
  const diff = time(right) - time(left);
  if (diff !== 0) return diff;
  // Stable tie-break, not NAV updates/background visits masquerading as a login.
  return cleanString(left.email || left.name || left.userHash)
    .localeCompare(cleanString(right.email || right.name || right.userHash)) ||
    cleanString(left.userHash).localeCompare(cleanString(right.userHash));
}

export function portfolioUserForAdminHash(hash) {
  const cleaned = cleanPortfolioHash(hash);
  if (!cleaned) return null;
  const rowsByHash = new Map(readRegistryRows().map((row) => [cleanPortfolioHash(row.user_hash), row]));
  const row = rowsByHash.get(cleaned) || null;
  const summary = readPortfolioSummaryForHash(cleaned, row);
  if (!summary) return null;
  return {
    publicUser: summary,
    user: {
      id: cleanString(row?.user_id) || `admin-portfolio-${cleaned}`,
      email: cleanString(row?.email),
      name: cleanString(row?.name) || cleanString(row?.email) || `Portfolio ${cleaned.slice(0, 8)}`,
      avatar: cleanString(row?.avatar),
      provider: cleanString(row?.provider),
      adminPortfolioHash: cleaned
    }
  };
}

export function userPortfolioInfo(user) {
  const dbPath = userDbPath(user);
  const hash = userHashFromUser(user);
  return {
    userHash: hash,
    path: dbPath,
    exists: fs.existsSync(dbPath)
  };
}

export function isCashTicker(value) {
  return normalizeTicker(value).startsWith("CASH");
}

function normalizeLanguagePref(value) {
  const text = cleanString(value).toLowerCase();
  if (text === "zh" || text === "zh-cn" || text === "zh_cn" || text === "cn") return "zh";
  if (text === "en" || text === "en-us" || text === "en_us") return "en";
  return null;
}

function normalizeCurrencyPref(value) {
  const text = cleanString(value).toUpperCase();
  if (text === "USD" || text === "$") return "USD";
  if (text === "CNY" || text === "RMB" || text === "¥") return "CNY";
  return null;
}

export function readUserPreferenceRecord(user, key) {
  const cleanKey = cleanString(key);
  if (!cleanKey) return null;
  const id = userIdFromUser(user);
  const adminHash = cleanPortfolioHash(user?.adminPortfolioHash);
  if (!id && !adminHash) return null;
  const dbPath = userDbPath(user);
  if (!fs.existsSync(dbPath)) return null;
  const db = openUserDb(user);
  const row = db
    .prepare("SELECT value_json, updated_at FROM user_preferences WHERE key = ?")
    .get(cleanKey);
  if (!row) return null;
  return {
    value: parsePayload(row.value_json) || {},
    updatedAt: cleanString(row.updated_at)
  };
}

export function writeUserPreferenceRecord(user, key, payload) {
  const cleanKey = cleanString(key);
  if (!cleanKey) throw new Error("Preference key is required.");
  const id = userIdFromUser(user);
  const adminHash = cleanPortfolioHash(user?.adminPortfolioHash);
  if (!id && !adminHash) {
    throw new Error("Authenticated user id is required.");
  }
  const now = new Date().toISOString();
  const db = openUserDb(user);
  db.prepare(`
    INSERT INTO user_preferences (key, value_json, updated_at)
    VALUES (?, ?, ?)
    ON CONFLICT(key) DO UPDATE SET
      value_json = excluded.value_json,
      updated_at = excluded.updated_at
  `).run(cleanKey, JSON.stringify(payload ?? {}), now);
  return { value: payload ?? {}, updatedAt: now };
}

export function readUserPreferenceRecordByHash(userHashValue, key) {
  const hash = cleanPortfolioHash(userHashValue);
  if (!hash) return null;
  return readUserPreferenceRecord({ adminPortfolioHash: hash }, key);
}

export function writeUserPreferenceRecordByHash(userHashValue, key, payload) {
  const hash = cleanPortfolioHash(userHashValue);
  if (!hash) throw new Error("Valid user hash is required.");
  return writeUserPreferenceRecord({ adminPortfolioHash: hash }, key, payload);
}

function normalizeDisplayNamePref(value) {
  if (value === null || value === undefined) return null;
  const clean = cleanString(value).replace(/[\r\n\t]+/g, " ").replace(/\s+/g, " ").slice(0, 40).trim();
  return clean || null;
}

export function readUserPreferences(user) {
  const id = userIdFromUser(user);
  const adminHash = cleanPortfolioHash(user?.adminPortfolioHash);
  if (!id && !adminHash) {
    return { configured: false, language: null, colorBlind: null, currency: null, displayName: null, updatedAt: "" };
  }
  const dbPath = userDbPath(user);
  if (!fs.existsSync(dbPath)) {
    return { configured: false, language: null, colorBlind: null, currency: null, displayName: null, updatedAt: "" };
  }
  const db = openUserDb(user);
  const row = db.prepare("SELECT value_json, updated_at FROM user_preferences WHERE key = ?").get("ui");
  if (!row) {
    return { configured: false, language: null, colorBlind: null, currency: null, displayName: null, updatedAt: "" };
  }
  const parsed = parsePayload(row.value_json) || {};
  return {
    configured: true,
    language: normalizeLanguagePref(parsed.language),
    colorBlind: typeof parsed.colorBlind === "boolean" ? parsed.colorBlind : null,
    currency: normalizeCurrencyPref(parsed.currency),
    displayName: normalizeDisplayNamePref(parsed.displayName),
    updatedAt: cleanString(row.updated_at)
  };
}

export function writeUserPreferences(user, input = {}) {
  const id = userIdFromUser(user);
  const adminHash = cleanPortfolioHash(user?.adminPortfolioHash);
  if (!id && !adminHash) {
    throw new Error("Authenticated user id is required.");
  }
  const current = readUserPreferences(user);
  const nextLanguage = input.language !== undefined
    ? normalizeLanguagePref(input.language)
    : current.language;
  if (input.language !== undefined && !nextLanguage) {
    throw new Error("Unsupported language code. Expected 'zh' or 'en'.");
  }
  const nextCurrency = input.currency !== undefined
    ? normalizeCurrencyPref(input.currency)
    : current.currency;
  if (input.currency !== undefined && !nextCurrency) {
    throw new Error("Unsupported currency code. Expected 'USD' or 'CNY'.");
  }
  const nextColorBlind = typeof input.colorBlind === "boolean"
    ? input.colorBlind
    : current.colorBlind;
  const nextDisplayName = input.displayName !== undefined
    ? normalizeDisplayNamePref(input.displayName)
    : current.displayName;
  const payload = {
    language: nextLanguage,
    colorBlind: nextColorBlind,
    currency: nextCurrency,
    displayName: nextDisplayName
  };
  const now = new Date().toISOString();
  const db = openUserDb(user);
  db.prepare(`
    INSERT INTO user_preferences (key, value_json, updated_at)
    VALUES (?, ?, ?)
    ON CONFLICT(key) DO UPDATE SET
      value_json = excluded.value_json,
      updated_at = excluded.updated_at
  `).run("ui", JSON.stringify(payload), now);
  if (input.displayName !== undefined && nextDisplayName) {
    try {
      const hash = userHashFromUser(user);
      openAdminRegistryDb()
        .prepare("UPDATE portfolio_user_registry SET name = ? WHERE user_hash = ?")
        .run(nextDisplayName, hash);
    } catch {
      // Non-fatal if registry record is not yet present.
    }
  }
  return {
    configured: true,
    language: nextLanguage,
    colorBlind: nextColorBlind,
    currency: nextCurrency,
    displayName: nextDisplayName,
    updatedAt: now
  };
}
