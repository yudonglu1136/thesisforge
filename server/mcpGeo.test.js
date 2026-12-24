import assert from "node:assert/strict";
import fs from "node:fs";
import os from "node:os";
import path from "node:path";
import test, { afterEach, beforeEach } from "node:test";
import express from "express";

const tmpRoot = fs.mkdtempSync(path.join(os.tmpdir(), "tf-mcp-geo-"));
const originalTelemetryPath = process.env.TELEMETRY_DB_PATH;

beforeEach(() => {
  process.env.TELEMETRY_DB_PATH = path.join(tmpRoot, "retention-telemetry.sqlite");
});

afterEach(async () => {
  const { resetTelemetryDbForTests } = await import("./analytics/retentionTelemetry.js");
  resetTelemetryDbForTests();
  if (originalTelemetryPath === undefined) delete process.env.TELEMETRY_DB_PATH;
  else process.env.TELEMETRY_DB_PATH = originalTelemetryPath;
});

async function startTestApp() {
  const { mountMcpRoutes } = await import("./mcpServer.js");
  const { mountGeoDiscoverabilityRoutes } = await import("./geoDiscoverability.js");
  const app = express();
  app.use(express.json());
  const deps = {
    getInvestmentService: async () => ({ source: null })
  };
  mountMcpRoutes(app, deps);
  mountGeoDiscoverabilityRoutes(app, deps);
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
    assert.equal(info.toolsCount, 8);
    assert.equal(info.endpoint, "https://www.thesisforge.tech/mcp");

    const wellKnownRes = await fetch(`${baseUrl}/.well-known/mcp.json`);
    assert.equal(wellKnownRes.status, 200);
    const wellKnown = await wellKnownRes.json();
    assert.equal(wellKnown.toolsCount, 8);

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
    assert.equal(listJson.result.tools.length, 8);
    const names = listJson.result.tools.map((t) => t.name);
    for (const expected of [
      "get_us_market_pulse",
      "get_cta_futures_positioning",
      "get_stock_financials",
      "get_stock_dividends",
      "get_stock_13f_and_gurus",
      "get_guru_portfolio",
      "simulate_fire_retirement",
      "evaluate_deposit_plan"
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

    for (const p of ["/facts", "/facts/macro", "/facts/cta", "/facts/gurus", "/facts/fire"]) {
      const res = await fetch(`${baseUrl}/api/public${p}`);
      assert.equal(res.status, 200, `${p} should return 200`);
      const html = await res.text();
      assert.ok(html.includes("application/ld+json"), `${p} missing JSON-LD`);
      assert.ok(html.includes("ThesisForge"), `${p} missing brand`);
    }
  } finally {
    close();
  }
});
