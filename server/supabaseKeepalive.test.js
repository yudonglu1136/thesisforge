import assert from "node:assert/strict";
import test, { afterEach } from "node:test";
import {
  isHtmlLikeBody,
  isTransientSupabaseStatus,
  startSupabaseKeepalive,
  warmSupabaseAuthGateway
} from "./auth/supabaseKeepalive.js";

const originalEnv = {
  SUPABASE_URL: process.env.SUPABASE_URL,
  SUPABASE_ANON_KEY: process.env.SUPABASE_ANON_KEY,
  SUPABASE_KEEPALIVE_ENABLED: process.env.SUPABASE_KEEPALIVE_ENABLED
};

afterEach(() => {
  for (const [key, value] of Object.entries(originalEnv)) {
    if (value === undefined) delete process.env[key];
    else process.env[key] = value;
  }
});

const CLOUDFLARE_526_HTML = `<!DOCTYPE html>
<html lang="en-US">
<head><title>supabase.co | 526: Invalid SSL certificate</title></head>
<body>
  <div id="cf-wrapper">
    <div id="cf-error-details">
      <span>Invalid SSL certificate</span>
      <span>Error code 526</span>
      <a href="https://www.cloudflare.com/5xx-error-landing?utm_campaign=abc.hibernation-pool-ap-northeast-2.supabase.com">cloudflare</a>
    </div>
  </div>
</body>
</html>`;

test("isTransientSupabaseStatus and isHtmlLikeBody detect Cloudflare 526 hibernation payloads", () => {
  assert.equal(isTransientSupabaseStatus(526), true);
  assert.equal(isTransientSupabaseStatus(503), true);
  assert.equal(isTransientSupabaseStatus(408), true);
  assert.equal(isTransientSupabaseStatus(401), false);
  assert.equal(isTransientSupabaseStatus(200), false);

  assert.equal(isHtmlLikeBody("text/html; charset=UTF-8", "ok"), true);
  assert.equal(isHtmlLikeBody("text/plain", CLOUDFLARE_526_HTML), true);
  assert.equal(isHtmlLikeBody("application/json", '{"name":"GoTrue"}'), false);
});

test("warmSupabaseAuthGateway retries Cloudflare 526 hibernation response and recovers cleanly", async () => {
  let calls = 0;
  const seenUrls = [];
  const result = await warmSupabaseAuthGateway({
    supabaseUrl: "https://example.supabase.co",
    anonKey: "sb_publishable_test",
    maxAttempts: 3,
    retryDelayMs: 0,
    pingSettings: true,
    fetchImpl: async (url) => {
      calls += 1;
      seenUrls.push(String(url));
      if (calls === 1) {
        return new Response(CLOUDFLARE_526_HTML, {
          status: 526,
          headers: { "content-type": "text/plain" }
        });
      }
      if (String(url).endsWith("/auth/v1/health")) {
        return new Response(JSON.stringify({ name: "GoTrue", version: "v2" }), {
          status: 200,
          headers: { "content-type": "application/json" }
        });
      }
      return new Response(JSON.stringify({ external: { google: true } }), {
        status: 200,
        headers: { "content-type": "application/json" }
      });
    }
  });

  assert.equal(result.ok, true);
  assert.equal(result.status, "ready");
  assert.equal(result.attempts, 2);
  assert.deepEqual(seenUrls, [
    "https://example.supabase.co/auth/v1/health",
    "https://example.supabase.co/auth/v1/health",
    "https://example.supabase.co/auth/v1/settings"
  ]);
});

test("warmSupabaseAuthGateway returns structured supabase_ssl_526 when 526 persists", async () => {
  let calls = 0;
  const result = await warmSupabaseAuthGateway({
    supabaseUrl: "https://example.supabase.co",
    anonKey: "sb_publishable_test",
    maxAttempts: 3,
    retryDelayMs: 0,
    fetchImpl: async () => {
      calls += 1;
      return new Response(CLOUDFLARE_526_HTML, {
        status: 526,
        headers: { "content-type": "text/html" }
      });
    }
  });

  assert.equal(calls, 3);
  assert.equal(result.ok, false);
  assert.equal(result.status, "unavailable");
  assert.equal(result.error, "supabase_ssl_526");
  assert.equal(result.upstreamStatus, 526);
  assert.equal(result.attempts, 3);
});

test("startSupabaseKeepalive executes keepalive probe and respects disable flag", async () => {
  process.env.SUPABASE_URL = "https://example.supabase.co";
  process.env.SUPABASE_ANON_KEY = "sb_publishable_test";
  process.env.SUPABASE_KEEPALIVE_ENABLED = "false";

  const disabled = startSupabaseKeepalive();
  assert.equal(disabled.enabled, false);
  disabled.stop();

  process.env.SUPABASE_KEEPALIVE_ENABLED = "true";
  const seen = [];
  const handle = startSupabaseKeepalive({
    initialDelayMs: 60_000,
    intervalMs: 60_000,
    fetchImpl: async (url) => {
      seen.push(String(url));
      return new Response(JSON.stringify({ ok: true }), {
        status: 200,
        headers: { "content-type": "application/json" }
      });
    },
    logger: { info() {}, warn() {} }
  });

  try {
    assert.equal(handle.enabled, true);
    const result = await handle.runOnce();
    assert.equal(result.ok, true);
    assert.equal(handle.getLastResult()?.status, "ready");
    assert.deepEqual(seen, [
      "https://example.supabase.co/auth/v1/health",
      "https://example.supabase.co/auth/v1/settings"
    ]);
  } finally {
    handle.stop();
  }
});
