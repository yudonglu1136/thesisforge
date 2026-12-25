import assert from "node:assert/strict";
import crypto from "node:crypto";
import fs from "node:fs";
import os from "node:os";
import path from "node:path";
import test, { afterEach, beforeEach } from "node:test";
import express from "express";

const tmpRoot = fs.mkdtempSync(path.join(os.tmpdir(), "tf-mcp-geo-"));
const originalTelemetryPath = process.env.TELEMETRY_DB_PATH;
const originalMcpKeysPath = process.env.MCP_KEYS_DB_PATH;
const originalLemonSecret = process.env.LEMONSQUEEZY_WEBHOOK_SECRET;
const originalCreemSecret = process.env.CREEM_WEBHOOK_SECRET;
const originalCreemEarlyBird = process.env.CREEM_EARLYBIRD_URL;

beforeEach(() => {
  process.env.TELEMETRY_DB_PATH = path.join(tmpRoot, "retention-telemetry.sqlite");
  process.env.MCP_KEYS_DB_PATH = path.join(tmpRoot, "mcp-api-keys.sqlite");
});

afterEach(async () => {
  const { resetTelemetryDbForTests } = await import("./analytics/retentionTelemetry.js");
  const { resetMcpKeysDbForTests } = await import("./mcpApiKeys.js");
  resetTelemetryDbForTests();
  resetMcpKeysDbForTests();
  if (originalTelemetryPath === undefined) delete process.env.TELEMETRY_DB_PATH;
  else process.env.TELEMETRY_DB_PATH = originalTelemetryPath;
  if (originalMcpKeysPath === undefined) delete process.env.MCP_KEYS_DB_PATH;
  else process.env.MCP_KEYS_DB_PATH = originalMcpKeysPath;
  if (originalLemonSecret === undefined) delete process.env.LEMONSQUEEZY_WEBHOOK_SECRET;
  else process.env.LEMONSQUEEZY_WEBHOOK_SECRET = originalLemonSecret;
  if (originalCreemSecret === undefined) delete process.env.CREEM_WEBHOOK_SECRET;
  else process.env.CREEM_WEBHOOK_SECRET = originalCreemSecret;
  if (originalCreemEarlyBird === undefined) delete process.env.CREEM_EARLYBIRD_URL;
  else process.env.CREEM_EARLYBIRD_URL = originalCreemEarlyBird;
});

async function startTestApp() {
  const { mountMcpRoutes } = await import("./mcpServer.js");
  const { mountGeoDiscoverabilityRoutes } = await import("./geoDiscoverability.js");
  const { mountBillingWebhookRoute, mountPublicBillingPlansRoute } = await import("./auth/entitlements.js");
  const { mountPublicTerminalRoutes } = await import("./publicTerminalRoutes.js");
  const app = express();
  app.use(express.json({
    verify: (req, _res, buf) => {
      if (buf?.length) req.rawBody = buf.toString("utf8");
    }
  }));
  const deps = {
    getInvestmentService: () => ({ source: null }),
    loadPortfolioDashboard: async () => ({
      analysisAccounts: [
        {
          reportedNav: 450000,
          currency: "USD",
          navHistory: [
            { date: "2026-01-01", nav: 380000 },
            { date: "2026-12-25", nav: 450000 }
          ],
          positions: [
            { ticker: "NVDA", name: "NVIDIA Corp", localValue: 90000, fxRateToBase: 1, costBasisMoney: 60000 },
            { ticker: "QQQ", name: "Invesco QQQ", localValue: 260000, fxRateToBase: 1, costBasisMoney: 220000 },
            { ticker: "DBMF", name: "iMGP DBi Managed Futures", localValue: 60000, fxRateToBase: 1, costBasisMoney: 55000 }
          ]
        }
      ]
    })
  };
  mountBillingWebhookRoute(app);
  mountPublicTerminalRoutes(app, deps);
  const server = app.listen(0);
  const { port } = server.address();
  return {
    baseUrl: `http://127.0.0.1:${port}`,
    close: () => {
      server.closeAllConnections?.();
      server.close();
    }
  };
}

test("MCP discovery manifest and JSON-RPC lifecycle (initialize, ping, tools/list, tools/call) work end-to-end", async () => {
  const { baseUrl, close } = await startTestApp();
  try {
    // 1. GET /api/public/mcp & /.well-known/mcp.json
    const infoRes = await fetch(`${baseUrl}/api/public/mcp`);
    assert.equal(infoRes.status, 200);
    const info = await infoRes.json();
    assert.equal(info.ok, true);
    assert.equal(info.toolsCount, 10);
    assert.equal(info.endpoint, "https://www.thesisforge.tech/mcp");

    const wellKnownRes = await fetch(`${baseUrl}/.well-known/mcp.json`);
    assert.equal(wellKnownRes.status, 200);
    const wellKnown = await wellKnownRes.json();
    assert.equal(wellKnown.toolsCount, 10);

    // 2. JSON-RPC initialize
    const initRes = await fetch(`${baseUrl}/api/public/mcp`, {
      method: "POST",
      headers: { "content-type": "application/json" },
      body: JSON.stringify({ jsonrpc: "2.0", id: 1, method: "initialize", params: {} })
    });
    assert.equal(initRes.status, 200);
    const initJson = await initRes.json();
    assert.equal(initJson.id, 1);
    assert.equal(initJson.result.serverInfo.name, "thesisforge-us-equity-mcp");

    // 3. JSON-RPC tools/list returns all 8 proprietary tools
    const listRes = await fetch(`${baseUrl}/api/public/mcp`, {
      method: "POST",
      headers: { "content-type": "application/json" },
      body: JSON.stringify({ jsonrpc: "2.0", id: 2, method: "tools/list" })
    });
    assert.equal(listRes.status, 200);
    const listJson = await listRes.json();
    assert.equal(listJson.result.tools.length, 10);
    const names = listJson.result.tools.map((t) => t.name);
    for (const expected of [
      "get_us_market_pulse",
      "get_cta_futures_positioning",
      "get_stock_financials",
      "get_stock_dividends",
      "get_stock_13f_and_gurus",
      "get_guru_portfolio",
      "simulate_fire_retirement",
      "evaluate_deposit_plan",
      "get_my_wealth_cockpit",
      "audit_my_holdings_13f"
    ]) {
      assert.ok(names.includes(expected), `missing MCP tool ${expected}`);
    }

    // 4. JSON-RPC tools/call for snapshot/engine tools
    const callTool = async (id, name, args = {}) => {
      const r = await fetch(`${baseUrl}/api/public/mcp`, {
        method: "POST",
        headers: { "content-type": "application/json" },
        body: JSON.stringify({ jsonrpc: "2.0", id, method: "tools/call", params: { name, arguments: args } })
      });
      assert.equal(r.status, 200);
      return r.json();
    };

    const pulse = await callTool(3, "get_us_market_pulse", { scope: "nasdaq100" });
    assert.equal(pulse.result.isError, false);
    assert.equal(pulse.result.structuredContent.scope, "nasdaq100");
    assert.ok(pulse.result.structuredContent.kpis);
    assert.ok(pulse.result.structuredContent.liveRisk);

    const cta = await callTool(4, "get_cta_futures_positioning");
    assert.equal(cta.result.isError, false);
    assert.ok(Array.isArray(cta.result.structuredContent.dbmfPositions));
    assert.ok(Array.isArray(cta.result.structuredContent.kmlmPositions));

    const fire = await callTool(5, "simulate_fire_retirement", {
      capitalUsd: 1500000,
      annualSpendUsd: 60000,
      taxMode: "wht10",
      flexBearSpend: true
    });
    assert.equal(fire.result.isError, false);
    assert.ok(fire.result.structuredContent.survival45YearPct.balancedShield_QQQ_CTA_TIPS > 80);
    assert.ok(fire.result.structuredContent.interactiveUrl.includes("view=plan&cap=1500&spend=60"));

    const deposit = await callTool(6, "evaluate_deposit_plan", {
      age: 37,
      targetRetireAge: 52,
      equityUsd: 300000,
      ctaUsd: 40000,
      offBrokerDebtUsd: 0,
      annualSavingsUsd: 60000,
      depositAmountUsd: 10000
    });
    assert.equal(deposit.result.isError, false);
    assert.ok(deposit.result.structuredContent.allocations || deposit.result.structuredContent.ok);

    const gurusList = await callTool(7, "get_guru_portfolio", {});
    assert.equal(gurusList.result.isError, false);
    assert.ok(gurusList.result.structuredContent.totalTrackedGurus >= 25);

    // Verify telemetry recorded the 5 MCP tool calls
    const { summarizeRetention } = await import("./analytics/retentionTelemetry.js");
    const summary = summarizeRetention();
    assert.equal(summary.mcpTelemetry.totalCalls, 5);
    assert.equal(summary.mcpTelemetry.callsLast7d, 5);
  } finally {
    close();
  }
});

test("GEO discoverability endpoints (llms.txt, openapi.json, robots.txt, sitemap.xml, /facts/*) return valid payloads", async () => {
  const { baseUrl, close } = await startTestApp();
  try {
    const llms = await fetch(`${baseUrl}/api/public/llms.txt`);
    assert.equal(llms.status, 200);
    const llmsText = await llms.text();
    assert.ok(llmsText.includes("ThesisForge"));
    assert.ok(llmsText.includes("https://www.thesisforge.tech/mcp"));

    const llmsFull = await fetch(`${baseUrl}/api/public/llms-full.txt`);
    assert.equal(llmsFull.status, 200);
    const llmsFullText = await llmsFull.text();
    assert.ok(llmsFullText.includes("get_us_market_pulse"));
    assert.ok(llmsFullText.includes("Warren Buffett") || llmsFullText.includes("Berkshire"));

    const openapi = await fetch(`${baseUrl}/api/public/openapi.json`);
    assert.equal(openapi.status, 200);
    const spec = await openapi.json();
    assert.equal(spec.openapi, "3.1.0");
    assert.ok(spec.paths["/api/public/us-market-quality"]);
    assert.ok(spec.paths["/api/public/dbmf-kmlm-daily"]);

    const robots = await fetch(`${baseUrl}/api/public/robots.txt`);
    assert.equal(robots.status, 200);
    const robotsTxt = await robots.text();
    assert.ok(robotsTxt.includes("GPTBot"));
    assert.ok(robotsTxt.includes("ClaudeBot"));
    assert.ok(robotsTxt.includes("PerplexityBot"));
    assert.ok(robotsTxt.includes("Sitemap: https://www.thesisforge.tech/sitemap.xml"));

    const sitemap = await fetch(`${baseUrl}/api/public/sitemap.xml`);
    assert.equal(sitemap.status, 200);
    const xml = await sitemap.text();
    assert.ok(xml.includes("<urlset"));
    assert.ok(xml.includes("https://www.thesisforge.tech/facts/macro"));

    for (const p of [
      "/facts",
      "/facts/macro",
      "/facts/cta",
      "/facts/gurus",
      "/facts/guru/warren-buffett",
      "/facts/fire",
      "/facts/fire/1500k-usd",
      "/facts/fire/10m-rmb"
    ]) {
      const res = await fetch(`${baseUrl}/api/public${p}`);
      assert.equal(res.status, 200, `${p} should return 200`);
      const html = await res.text();
      assert.ok(html.includes("application/ld+json"), `${p} missing JSON-LD`);
      assert.ok(html.includes("ThesisForge"), `${p} missing brand`);
    }
    assert.ok(xml.includes("/facts/guru/warren-buffett"), "sitemap missing guru detail");
    assert.ok(xml.includes("/facts/fire/1500k-usd"), "sitemap missing fire preset");
    assert.ok(xml.includes("/facts/stock/NVDA"), "sitemap missing top stocks");
  } finally {
    close();
  }
});

test("Personal MCP API Key, private wealth tools, Lemon Squeezy webhook, CPA redirect, and Friday Digest renderer work end-to-end", async () => {
  const { baseUrl, close } = await startTestApp();
  const { rotateUserMcpKey, getUserMcpKeyStatus, revokeUserMcpKey } = await import("./mcpApiKeys.js");
  const { renderWeeklyDigestHtml } = await import("./weeklyDigestService.js");
  try {
    // 1. Unauthenticated private tool returns friendly setup guidance
    const unauthRes = await fetch(`${baseUrl}/api/public/mcp`, {
      method: "POST",
      headers: { "content-type": "application/json" },
      body: JSON.stringify({
        jsonrpc: "2.0",
        id: 10,
        method: "tools/call",
        params: { name: "get_my_wealth_cockpit", arguments: {} }
      })
    });
    const unauthJson = await unauthRes.json();
    assert.equal(unauthJson.result.structuredContent.authenticated, false);

    // 2. Mint Personal MCP API Key and call both private tools
    const testUser = { id: "user-mcp-v6-test", email: "mcp-v6@example.com" };
    const minted = rotateUserMcpKey(testUser);
    assert.ok(minted.apiKey.startsWith("tf_live_"));
    assert.equal(getUserMcpKeyStatus(testUser).hasKey, true);

    const authCockpitRes = await fetch(`${baseUrl}/api/public/mcp`, {
      method: "POST",
      headers: {
        "content-type": "application/json",
        authorization: `Bearer ${minted.apiKey}`
      },
      body: JSON.stringify({
        jsonrpc: "2.0",
        id: 11,
        method: "tools/call",
        params: { name: "get_my_wealth_cockpit", arguments: { includeHoldings: true } }
      })
    });
    const authCockpit = await authCockpitRes.json();
    assert.equal(authCockpit.result.isError, false);
    assert.equal(authCockpit.result.structuredContent.authenticated, true);
    assert.ok(authCockpit.result.structuredContent.summary);
    assert.equal(authCockpit.result.structuredContent.topHoldings.length, 3);

    const authAuditRes = await fetch(`${baseUrl}/api/public/mcp`, {
      method: "POST",
      headers: {
        "content-type": "application/json",
        authorization: `Bearer ${minted.apiKey}`
      },
      body: JSON.stringify({
        jsonrpc: "2.0",
        id: 12,
        method: "tools/call",
        params: { name: "audit_my_holdings_13f", arguments: { maxHoldings: 5 } }
      })
    });
    const authAudit = await authAuditRes.json();
    assert.equal(authAudit.result.isError, false);
    assert.equal(authAudit.result.structuredContent.authenticated, true);
    assert.ok(authAudit.result.structuredContent.auditedEquityCount >= 1);
    assert.ok(getUserMcpKeyStatus(testUser).callCount >= 2);

    // Revoke key -> subsequent call falls back to unauthenticated
    revokeUserMcpKey(testUser);
    assert.equal(getUserMcpKeyStatus(testUser).hasKey, false);

    // 3. Public billing plans & Lemon Squeezy HMAC webhook
    const plansRes = await fetch(`${baseUrl}/api/public/billing/plans`);
    assert.equal(plansRes.status, 200);
    const plansJson = await plansRes.json();
    assert.equal(plansJson.ok, true);
    assert.ok(plansJson.tiers.length >= 4);

    process.env.LEMONSQUEEZY_WEBHOOK_SECRET = "test_ls_secret_v6";
    const lsPayload = JSON.stringify({
      meta: {
        event_name: "subscription_created",
        custom_data: { user_hash: "0123456789abcdef0123456789abcdef01234567" }
      },
      data: {
        attributes: {
          status: "active",
          product_name: "ThesisForge Pro Annual",
          variant_name: "Annual",
          customer_id: 99123,
          user_email: "buyer@example.com",
          renews_at: "2027-12-25T00:00:00Z"
        }
      }
    });
    const validSig = crypto
      .createHmac("sha256", "test_ls_secret_v6")
      .update(lsPayload)
      .digest("hex");
    const badWh = await fetch(`${baseUrl}/api/billing/webhook`, {
      method: "POST",
      headers: { "content-type": "application/json", "x-signature": "deadbeef" },
      body: lsPayload
    });
    assert.equal(badWh.status, 400);

    const okWh = await fetch(`${baseUrl}/api/billing/webhook`, {
      method: "POST",
      headers: { "content-type": "application/json", "x-signature": validSig },
      body: lsPayload
    });
    assert.equal(okWh.status, 200);
    const okWhJson = await okWh.json();
    assert.equal(okWhJson.provider, "lemonsqueezy");
    assert.equal(okWhJson.applied, true);
    assert.equal(okWhJson.entitlements.planTier, "pro");

    // 3b. Creem.io MoR HMAC webhook (subscription.active + subscription.canceled + checkout.completed)
    process.env.CREEM_WEBHOOK_SECRET = "test_creem_secret_v6";
    process.env.CREEM_EARLYBIRD_URL = "https://www.creem.io/payment/prod_earlybird_test";
    const creemPlansRes = await fetch(`${baseUrl}/api/public/billing/plans`);
    const creemPlansJson = await creemPlansRes.json();
    assert.equal(creemPlansJson.billingProvider, "creem");
    assert.equal(creemPlansJson.checkoutEnabled, true);
    assert.equal(
      creemPlansJson.tiers.find((t) => t.id === "pro_earlybird")?.checkoutUrl,
      "https://www.creem.io/payment/prod_earlybird_test"
    );

    const creemSubPayload = JSON.stringify({
      id: "evt_creem_1",
      eventType: "subscription.active",
      created_at: 1798183765000,
      object: {
        id: "sub_creem_01",
        status: "active",
        customer: { id: "cust_creem_01", email: "creembuyer@example.com" },
        product: { id: "prod_eb", name: "ThesisForge Early Bird Annual", description: "Annual research subscription" },
        current_period_end_date: "2027-12-25T00:00:00.000Z",
        metadata: { user_hash: "fedcba9876543210fedcba9876543210fedcba98" }
      }
    });
    const creemSig = crypto
      .createHmac("sha256", "test_creem_secret_v6")
      .update(creemSubPayload)
      .digest("hex");
    const badCreemWh = await fetch(`${baseUrl}/api/billing/webhook`, {
      method: "POST",
      headers: { "content-type": "application/json", "creem-signature": "0000bad" },
      body: creemSubPayload
    });
    assert.equal(badCreemWh.status, 400);

    const okCreemWh = await fetch(`${baseUrl}/api/billing/webhook`, {
      method: "POST",
      headers: { "content-type": "application/json", "creem-signature": creemSig },
      body: creemSubPayload
    });
    assert.equal(okCreemWh.status, 200);
    const okCreemJson = await okCreemWh.json();
    assert.equal(okCreemJson.provider, "creem");
    assert.equal(okCreemJson.applied, true);
    assert.equal(okCreemJson.entitlements.billingProvider, "creem");
    assert.equal(okCreemJson.entitlements.planTier, "founding_member");

    const creemCancelPayload = JSON.stringify({
      id: "evt_creem_2",
      eventType: "subscription.canceled",
      object: {
        id: "sub_creem_01",
        status: "canceled",
        customer: { id: "cust_creem_01", email: "creembuyer@example.com" },
        current_period_end_date: "2027-12-25T00:00:00.000Z",
        metadata: { user_hash: "fedcba9876543210fedcba9876543210fedcba98" }
      }
    });
    const creemCancelSig = crypto
      .createHmac("sha256", "test_creem_secret_v6")
      .update(creemCancelPayload)
      .digest("hex");
    const cancelWh = await fetch(`${baseUrl}/api/billing/webhook`, {
      method: "POST",
      headers: { "content-type": "application/json", "creem-signature": creemCancelSig },
      body: creemCancelPayload
    });
    assert.equal(cancelWh.status, 200);
    const cancelJson = await cancelWh.json();
    assert.equal(cancelJson.entitlements.planStatus, "canceled");

    const creemKitPayload = JSON.stringify({
      id: "evt_creem_3",
      eventType: "checkout.completed",
      object: {
        id: "ch_creem_01",
        customer: { id: "cust_creem_02", email: "kitbuyer@example.com" },
        product: { id: "prod_kit", name: "FIRE & Options Tail-Shield Buyout Kit" },
        metadata: { user_hash: "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa" }
      }
    });
    const creemKitSig = crypto
      .createHmac("sha256", "test_creem_secret_v6")
      .update(creemKitPayload)
      .digest("hex");
    const kitWh = await fetch(`${baseUrl}/api/billing/webhook`, {
      method: "POST",
      headers: { "content-type": "application/json", "creem-signature": creemKitSig },
      body: creemKitPayload
    });
    assert.equal(kitWh.status, 200);
    const kitJson = await kitWh.json();
    assert.equal(kitJson.applied, true);
    assert.equal(kitJson.entitlements.grantReason, "creem:starter_kit_buyout");

    // 4. Tracked partner affiliate redirect
    const outRes = await fetch(`${baseUrl}/api/public/out/ibkr`, { redirect: "manual" });
    assert.equal(outRes.status, 302);
    assert.ok((outRes.headers.get("location") || "").includes("interactivebrokers.com"));

    // 5. Weekly Digest HTML Renderer
    const digestHtml = renderWeeklyDigestHtml({
      snapshot: {
        asOf: "2026-12-25",
        market: {
          vix: 15.8,
          vixRatio: 0.88,
          tipsYieldPct: 2.15,
          cashErpPct: 1.45,
          netBuybackPct: 0.92,
          dbmfEquityNetPct: 32.0,
          shieldArmed: false,
          alwaysOnQqqLabel: "QQQ 2027-05-21 $550P ($746/张)"
        },
        flips: [{ fund: "DBMF", zhName: "标普500", flipType: "FLIP_LONG", currentWeight: 22.4 }]
      },
      personalCockpit: {
        summary: {
          totalNavUsd: 450000,
          thisYearNavTargetUsd: 480000,
          thisYearNavProgressPct: 93.8,
          ytdDepositsUsd: 52000,
          annualDepositPlanUsd: 60000,
          annualDepositProgressPct: 86.7
        }
      },
      locale: "zh",
      unsubscribeUrl: "https://www.thesisforge.tech/api/public/digest/unsubscribe?token=abc123"
    });
    assert.ok(digestHtml.includes("ThesisForge"));
    assert.ok(digestHtml.includes("93.8%"));
    assert.ok(digestHtml.includes("QQQ 2027-05-21 $550P"));
  } finally {
    close();
  }
});
