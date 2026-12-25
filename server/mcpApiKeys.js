import crypto from "node:crypto";
import fs from "node:fs";
import path from "node:path";
import { DatabaseSync } from "node:sqlite";
import { resolveUserDataPaths } from "./userDataPaths.js";
import { brokerOwnerHash } from "./userPortfolioStore.js";

const KEY_PREFIX = "tf_live_";
export const MCP_ANON_RATE_LIMIT_PER_MIN = 45;
export const MCP_AUTH_RATE_LIMIT_PER_MIN = 240;

let cachedDb = null;
let cachedDbPath = "";

function resolveMcpKeysDbPath() {
  if (process.env.MCP_KEYS_DB_PATH) {
    return path.resolve(process.env.MCP_KEYS_DB_PATH);
  }
  const paths = resolveUserDataPaths();
  return path.join(path.dirname(paths.research), "mcp-api-keys.sqlite");
}

function openMcpKeysDb() {
  const dbPath = resolveMcpKeysDbPath();
  if (cachedDb && cachedDbPath === dbPath) return cachedDb;
  if (cachedDb) {
    try { cachedDb.close(); } catch {}
    cachedDb = null;
  }
  fs.mkdirSync(path.dirname(dbPath), { recursive: true });
  const db = new DatabaseSync(dbPath);
  db.exec(`
    PRAGMA journal_mode = WAL;
    PRAGMA busy_timeout = 5000;
    CREATE TABLE IF NOT EXISTS mcp_api_keys (
      user_hash TEXT PRIMARY KEY,
      user_id TEXT NOT NULL,
      email TEXT,
      key_hash TEXT NOT NULL UNIQUE,
      key_prefix TEXT NOT NULL,
      key_suffix TEXT NOT NULL,
      created_at TEXT NOT NULL,
      last_used_at TEXT,
      call_count INTEGER NOT NULL DEFAULT 0
    );
    CREATE UNIQUE INDEX IF NOT EXISTS idx_mcp_api_keys_hash ON mcp_api_keys(key_hash);
  `);
  try { fs.chmodSync(dbPath, 0o600); } catch {}
  cachedDb = db;
  cachedDbPath = dbPath;
  return db;
}

export function resetMcpKeysDbForTests() {
  if (cachedDb) {
    try { cachedDb.close(); } catch {}
    cachedDb = null;
    cachedDbPath = "";
  }
}

function sha256Hex(raw) {
  return crypto.createHash("sha256").update(String(raw || "")).digest("hex");
}

function formatKeyPreview(prefix, suffix) {
  if (!prefix || !suffix) return null;
  return `${prefix}••••••••${suffix}`;
}

export function getUserMcpKeyStatus(user) {
  const userHash = brokerOwnerHash(user);
  const db = openMcpKeysDb();
  const row = db
    .prepare(
      "SELECT key_prefix, key_suffix, created_at, last_used_at, call_count FROM mcp_api_keys WHERE user_hash = ?"
    )
    .get(userHash);
  if (!row) {
    return {
      ok: true,
      hasKey: false,
      keyPreview: null,
      createdAt: null,
      lastUsedAt: null,
      callCount: 0,
      rateLimitPerMin: MCP_AUTH_RATE_LIMIT_PER_MIN,
      endpoint: "https://www.thesisforge.tech/mcp"
    };
  }
  return {
    ok: true,
    hasKey: true,
    keyPreview: formatKeyPreview(row.key_prefix, row.key_suffix),
    createdAt: row.created_at || null,
    lastUsedAt: row.last_used_at || null,
    callCount: Number(row.call_count || 0),
    rateLimitPerMin: MCP_AUTH_RATE_LIMIT_PER_MIN,
    endpoint: "https://www.thesisforge.tech/mcp"
  };
}

export function rotateUserMcpKey(user) {
  const userHash = brokerOwnerHash(user);
  const userId = String(user?.id || user?.sub || userHash).trim();
  const email = String(user?.email || "").trim().toLowerCase() || null;
  const rawSecret = crypto.randomBytes(24).toString("hex");
  const apiKey = `${KEY_PREFIX}${rawSecret}`;
  const keyHash = sha256Hex(apiKey);
  const keyPrefix = apiKey.slice(0, 12);
  const keySuffix = apiKey.slice(-4);
  const now = new Date().toISOString();

  const db = openMcpKeysDb();
  db.prepare(`
    INSERT INTO mcp_api_keys (user_hash, user_id, email, key_hash, key_prefix, key_suffix, created_at, last_used_at, call_count)
    VALUES (?, ?, ?, ?, ?, ?, ?, NULL, 0)
    ON CONFLICT(user_hash) DO UPDATE SET
      user_id = excluded.user_id,
      email = excluded.email,
      key_hash = excluded.key_hash,
      key_prefix = excluded.key_prefix,
      key_suffix = excluded.key_suffix,
      created_at = excluded.created_at,
      last_used_at = NULL,
      call_count = 0
  `).run(userHash, userId, email, keyHash, keyPrefix, keySuffix, now);

  return {
    ok: true,
    hasKey: true,
    apiKey,
    keyPreview: formatKeyPreview(keyPrefix, keySuffix),
    createdAt: now,
    rateLimitPerMin: MCP_AUTH_RATE_LIMIT_PER_MIN,
    endpoint: "https://www.thesisforge.tech/mcp"
  };
}

export function revokeUserMcpKey(user) {
  const userHash = brokerOwnerHash(user);
  const db = openMcpKeysDb();
  const res = db.prepare("DELETE FROM mcp_api_keys WHERE user_hash = ?").run(userHash);
  return {
    ok: true,
    hasKey: false,
    revoked: Number(res?.changes || 0) > 0
  };
}

export function resolveMcpKeyBearer(authHeader) {
  const raw = String(authHeader || "").trim();
  const match = raw.match(/^Bearer\s+(tf_live_[a-f0-9]{32,96})$/i);
  if (!match) return null;
  const token = match[1];
  const keyHash = sha256Hex(token);
  try {
    const db = openMcpKeysDb();
    const row = db
      .prepare("SELECT user_hash, user_id, email, key_prefix, key_suffix FROM mcp_api_keys WHERE key_hash = ?")
      .get(keyHash);
    if (!row) return null;
    const now = new Date().toISOString();
    try {
      db.prepare(
        "UPDATE mcp_api_keys SET last_used_at = ?, call_count = call_count + 1 WHERE key_hash = ?"
      ).run(now, keyHash);
    } catch {}
    return {
      userHash: row.user_hash,
      keyHash,
      keyPreview: formatKeyPreview(row.key_prefix, row.key_suffix),
      user: {
        id: row.user_id,
        email: row.email || null,
        adminPortfolioHash: row.user_hash
      }
    };
  } catch {
    return null;
  }
}

export function mountUserMcpKeyRoutes(app) {
  app.get("/api/user/mcp-key", (request, response) => {
    response.setHeader("Cache-Control", "private, no-store");
    try {
      response.json(getUserMcpKeyStatus(request.user));
    } catch (err) {
      response.status(400).json({ ok: false, error: "mcp_key_status_failed", message: err?.message });
    }
  });

  app.post("/api/user/mcp-key", (request, response) => {
    response.setHeader("Cache-Control", "private, no-store");
    try {
      response.status(201).json(rotateUserMcpKey(request.user));
    } catch (err) {
      response.status(400).json({ ok: false, error: "mcp_key_rotate_failed", message: err?.message });
    }
  });

  app.delete("/api/user/mcp-key", (request, response) => {
    response.setHeader("Cache-Control", "private, no-store");
    try {
      response.json(revokeUserMcpKey(request.user));
    } catch (err) {
      response.status(400).json({ ok: false, error: "mcp_key_revoke_failed", message: err?.message });
    }
  });
}
