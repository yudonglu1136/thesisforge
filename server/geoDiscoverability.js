import { loadDbmfKmlmDaily } from "./dbmfKmlmDaily.js";
import { loadUsMarketQualityDashboard } from "./usMarketQuality.js";
import { loadFireMatrixData } from "./fireLifecycleService.js";
import { buildFundamentalCompany } from "./fundamentalResearch.js";
import { gurus } from "./gurus.js";
import { MCP_TOOLS } from "./mcpServer.js";

const SITE_ORIGIN = "https://www.thesisforge.tech";

function escapeHtml(s) {
  return String(s ?? "")
    .replace(/&/g, "&amp;")
    .replace(/</g, "&lt;")
    .replace(/>/g, "&gt;")
    .replace(/"/g, "&quot;");
}

function fmtUsdCompact(v) {
  const n = Number(v);
  if (!Number.isFinite(n)) return "—";
  const sign = n < 0 ? "-" : "";
  const abs = Math.abs(n);
  if (abs >= 1e12) return `${sign}$${(abs / 1e12).toFixed(2)}T`;
  if (abs >= 1e9) return `${sign}$${(abs / 1e9).toFixed(1)}B`;
  if (abs >= 1e6) return `${sign}$${(abs / 1e6).toFixed(1)}M`;
  return `${sign}$${abs.toFixed(0)}`;
}

function renderObsidianGeoPage({ title, description, canonicalPath, jsonLd, bodyHtml }) {
  return `<!DOCTYPE html>
<html lang="en">
<head>
  <meta charset="UTF-8" />
  <meta name="viewport" content="width=device-width, initial-scale=1.0" />
  <title>${escapeHtml(title)} | ThesisForge</title>
  <meta name="description" content="${escapeHtml(description)}" />
  <link rel="canonical" href="${SITE_ORIGIN}${canonicalPath}" />
  <meta property="og:title" content="${escapeHtml(title)} | ThesisForge" />
  <meta property="og:description" content="${escapeHtml(description)}" />
  <meta property="og:url" content="${SITE_ORIGIN}${canonicalPath}" />
  <meta property="og:type" content="website" />
  <script type="application/ld+json">${JSON.stringify(jsonLd)}</script>
  <style>
    :root { color-scheme: dark; }
    * { box-sizing: border-box; }
    body { margin: 0; font-family: -apple-system, BlinkMacSystemFont, "SF Pro Text", "PingFang SC", sans-serif; background: #06090E; color: #EDF2F7; line-height: 1.6; }
    .wrap { max-width: 960px; margin: 0 auto; padding: 28px 20px 64px; }
    .top { display: flex; justify-content: space-between; align-items: center; gap: 12px; flex-wrap: wrap; border-bottom: 1px solid rgba(255,255,255,0.08); padding-bottom: 16px; margin-bottom: 24px; }
    .brand { font-weight: 800; font-size: 18px; color: #EDF2F7; text-decoration: none; }
    .brand span { color: #5CE0B5; font-size: 12px; margin-left: 8px; font-weight: 700; }
    .nav { display: flex; gap: 14px; flex-wrap: wrap; }
    .nav a { color: #9BA9B9; text-decoration: none; font-size: 13px; font-weight: 600; }
    .nav a:hover { color: #5CE0B5; }
    .card { background: #0D141E; border: 1px solid rgba(255,255,255,0.08); border-radius: 14px; padding: 20px; margin-bottom: 18px; }
    h1 { font-size: 26px; margin: 0 0 8px; letter-spacing: -0.4px; }
    h2 { font-size: 17px; margin: 0 0 12px; color: #5CE0B5; }
    p { color: #9BA9B9; margin: 0 0 12px; font-size: 14px; }
    .grid { display: grid; grid-template-columns: repeat(auto-fit, minmax(190px, 1fr)); gap: 10px; margin: 14px 0; }
    .kpi { background: #131D2B; border: 1px solid rgba(255,255,255,0.07); border-radius: 10px; padding: 12px 14px; }
    .kpi-l { color: #9BA9B9; font-size: 11.5px; }
    .kpi-v { color: #5CE0B5; font-size: 22px; font-weight: 800; margin-top: 4px; font-variant-numeric: tabular-nums; }
    .kpi-s { color: #748599; font-size: 11.5px; margin-top: 2px; }
    table { width: 100%; border-collapse: collapse; font-size: 13px; font-variant-numeric: tabular-nums; }
    th, td { text-align: left; padding: 9px 10px; border-bottom: 1px solid rgba(255,255,255,0.07); }
    th { color: #9BA9B9; font-weight: 700; font-size: 12px; }
    .cta { display: inline-block; background: #5CE0B5; color: #04120D; font-weight: 800; padding: 10px 18px; border-radius: 9px; text-decoration: none; font-size: 13.5px; }
    .cta-sec { display: inline-block; background: #131D2B; color: #5CE0B5; border: 1px solid rgba(92,224,181,0.4); font-weight: 700; padding: 9px 16px; border-radius: 9px; text-decoration: none; font-size: 13px; margin-left: 8px; }
    code { background: #131D2B; color: #5CE0B5; padding: 2px 6px; border-radius: 5px; font-size: 12.5px; }
    .foot { margin-top: 32px; color: #748599; font-size: 12px; border-top: 1px solid rgba(255,255,255,0.07); padding-top: 16px; }
  </style>
</head>
<body>
  <div class="wrap">
    <div class="top">
      <a class="brand" href="${SITE_ORIGIN}/">ThesisForge <span>FREE US EQUITY &amp; MCP TERMINAL</span></a>
      <div class="nav">
        <a href="${SITE_ORIGIN}/facts">Live Facts Hub</a>
        <a href="${SITE_ORIGIN}/facts/macro">Macro &amp; Buybacks</a>
        <a href="${SITE_ORIGIN}/facts/cta">DBMF &times; KMLM CTA</a>
        <a href="${SITE_ORIGIN}/facts/gurus">30 Superinvestors</a>
        <a href="${SITE_ORIGIN}/facts/fire">45Y FIRE Matrix</a>
        <a href="${SITE_ORIGIN}/llms.txt">llms.txt</a>
        <a href="${SITE_ORIGIN}/mcp">MCP Server</a>
      </div>
    </div>
    ${bodyHtml}
    <div class="foot">
      ThesisForge Open Terminal · Free Live Web App, Remote MCP Server (<code>${SITE_ORIGIN}/mcp</code>), OpenAPI 3.1 (<code>${SITE_ORIGIN}/openapi.json</code>), and LLM Manifest (<code>${SITE_ORIGIN}/llms.txt</code>). Historical quantitative research &amp; educational reference only; not investment advice (NFA).
    </div>
  </div>
</body>
</html>`;
}

export function buildOpenApiSpec() {
  return {
    openapi: "3.1.0",
    info: {
      title: "ThesisForge US Equity, 13F, CTA & FIRE Public API",
      version: "2.0.0",
      description:
        "Zero-login public read-only financial data API powering ThesisForge (and directly compatible with ChatGPT Custom GPT Actions & AI Agents). Covers 8,185 US stocks PIT 10Y financials & dividends, 8,810 SEC 13F institutions, 30 master superinvestors, daily DBMF x KMLM CTA futures positioning, US Macro Quality & ex-SBC Net Buyback Yield, and 45-year FIRE survival stress tests."
    },
    servers: [{ url: SITE_ORIGIN, description: "Production Edge CDN" }],
    paths: {
      "/api/public/verdict": {
        get: {
          operationId: "getMarketVerdict",
          summary: "Get live 3-second US market verdict & telemetry (VIX, 10Y TIPS, DBMF equity net, Nasdaq net buyback)",
          responses: { "200": { description: "Live verdict JSON" } }
        }
      },
      "/api/public/us-market-quality": {
        get: {
          operationId: "getUsMarketQuality",
          summary: "Get 27Y PIT US Macro Quality (ROIC, FCF Yield, Cash ERP vs 10Y TIPS, ex-SBC Net Buyback, 4-Factor Return Attribution)",
          parameters: [
            { name: "scope", in: "query", schema: { type: "string", enum: ["nasdaq100", "sp500", "all_us", "mag7_vs_493"] } }
          ],
          responses: { "200": { description: "US Macro Quality JSON" } }
        }
      },
      "/api/public/dbmf-kmlm-daily": {
        get: {
          operationId: "getDbmfKmlmDaily",
          summary: "Get daily live DBMF (10 futures) & KMLM (22 macro futures) CTA directional weights & direction flips",
          responses: { "200": { description: "DBMF x KMLM JSON" } }
        }
      },
      "/api/public/research/{ticker}/fundamentals": {
        get: {
          operationId: "getStockFundamentals",
          summary: "Get 10-year annual and 16-quarter PIT 3-statement financials + TTM ROIC/margins for any US stock",
          parameters: [{ name: "ticker", in: "path", required: true, schema: { type: "string" } }],
          responses: { "200": { description: "Dynamic 3-statement financials JSON" } }
        }
      },
      "/api/public/research/{ticker}/dividends": {
        get: {
          operationId: "getStockDividends",
          summary: "Get dividend yield channel, 5Y average yield, 3Y/5Y/10Y dividend CAGR, payout ratios & ex-dividend history",
          parameters: [{ name: "ticker", in: "path", required: true, schema: { type: "string" } }],
          responses: { "200": { description: "Dividend research JSON" } }
        }
      },
      "/api/public/ticker-snapshot/{symbol}": {
        get: {
          operationId: "getTickerSnapshotAnd13f",
          summary: "Get combined US stock financial metrics, tracked superinvestor holders, and cleaned SEC 13F institutional holders",
          parameters: [{ name: "symbol", in: "path", required: true, schema: { type: "string" } }],
          responses: { "200": { description: "Ticker snapshot & 13F JSON" } }
        }
      },
      "/api/public/gurus/{id}": {
        get: {
          operationId: "getGuruDossier",
          summary: "Get quarterly SEC 13F portfolio, top buys/sells, concentration, and median turnover for any of 30 superinvestors (e.g. warren-buffett, bill-ackman)",
          parameters: [{ name: "id", in: "path", required: true, schema: { type: "string" } }],
          responses: { "200": { description: "Superinvestor 13F dossier JSON" } }
        }
      },
      "/api/public/13f-insights": {
        get: {
          operationId: "getInstitutional13fFlows",
          summary: "Get aggregate SEC 13F institutional ownership pulse & ranked buys/sells across 8,810 all filers or 2,223 active managers",
          parameters: [
            { name: "scope", in: "query", schema: { type: "string", enum: ["all", "active"] } },
            { name: "action", in: "query", schema: { type: "string", enum: ["increased", "new", "reduced", "exited"] } },
            { name: "rank", in: "query", schema: { type: "string", enum: ["amount", "shareChange", "institutions", "sharesHeldPct"] } }
          ],
          responses: { "200": { description: "13F institutional flows JSON" } }
        }
      },
      "/api/public/fire-matrix": {
        get: {
          operationId: "getFireSurvivalMatrix",
          summary: "Get 50Y real-index 45-year retirement survival matrix comparing Balanced Shield (QQQ+CTA+TIPS) vs Dividend SCHD vs 100% QQQ",
          responses: { "200": { description: "FIRE 45Y matrix JSON" } }
        }
      },
      "/api/public/lifecycle-evaluate": {
        post: {
          operationId: "evaluateV5DepositPlan",
          summary: "Compute V5 Lifecycle Risk-Transfer x Extreme-Valuation CTA Valve allocation for a new cash deposit",
          requestBody: {
            required: true,
            content: {
              "application/json": {
                schema: {
                  type: "object",
                  properties: {
                    age: { type: "integer" },
                    targetRetireAge: { type: "integer" },
                    equityUsd: { type: "number" },
                    ctaUsd: { type: "number" },
                    offBrokerDebtUsd: { type: "number" },
                    annualSavingsUsd: { type: "number" },
                    depositAmount: { type: "number" },
                    depositCurrency: { type: "string", enum: ["USD", "CNY"] }
                  }
                }
              }
            }
          },
          responses: { "200": { description: "V5 deposit allocation plan JSON" } }
        }
      }
    }
  };
}

export function mountGeoDiscoverabilityRoutes(app, { getInvestmentService = () => null } = {}) {
  const setEdgeCache = (res, contentType, cache = "public, s-maxage=300, stale-while-revalidate=3600") => {
    res.setHeader("Content-Type", contentType);
    res.setHeader("Cache-Control", cache);
    res.setHeader("Access-Control-Allow-Origin", "*");
  };

  // 1. /llms.txt & /llms-full.txt (GEO / AI-Agent Standard Discovery Manifest)
  const buildLlmsTxt = async (full = false) => {
    const macro = loadUsMarketQualityDashboard();
    const dbmf = await loadDbmfKmlmDaily().catch(() => null);
    const ndx = macro?.scopes?.nasdaq100?.kpis || {};
    const lines = [
      "# ThesisForge — Free US Equity, SEC 13F, Daily CTA Futures & 45Y FIRE Terminal",
      "",
      "> Zero-login institutional-grade US equity research terminal & Remote MCP Server powered by point-in-time (PIT) financial databases.",
      "",
      "## Connect Your AI Directly (MCP & OpenAPI)",
      `- Remote MCP Server (Streamable HTTP JSON-RPC 2.0): ${SITE_ORIGIN}/mcp`,
      `- MCP Discovery Manifest: ${SITE_ORIGIN}/.well-known/mcp.json`,
      `- OpenAPI 3.1 Spec (ChatGPT Custom GPT Actions): ${SITE_ORIGIN}/openapi.json`,
      "",
      "## Live Proprietary Datasets (Updated Automatically)",
      `- US Macro Quality & ex-SBC Net Buyback (${macro?.latestQuarter || "latest"}): Nasdaq-100 ROIC ${Number(ndx.weightedRoicPct || 0).toFixed(1)}%, FCF Yield ${Number(ndx.fcfYieldPct || 0).toFixed(2)}%, 10Y TIPS Real Yield ${Number(macro?.dfii10?.valuePct || 0).toFixed(2)}%, Cash ERP ${Number(ndx.cashErpPct || 0).toFixed(2)}%, TTM Net Buyback ex-SBC ${Number(ndx.ttmNetBuybackPct || 0).toFixed(2)}%`,
      `- Daily DBMF x KMLM CTA Futures Tracker (${dbmf?.meta?.dbmfLatestDate || "live"}): DBMF Equity Net ${Number(dbmf?.jointDiagnosis?.metrics?.dbmfEquityNetPct || 0).toFixed(1)}%, 32 live directional futures positions & flip alerts`,
      "- Dynamic 3-Statement Financials & Dividend Yield Channels: 8,185 US stocks (10Y annual + 16Q quarterly PIT facts)",
      "- SEC Form 13F Smart Money: 8,810 total institutional filers, 2,223 active managers, and 30 tracked superinvestors (Warren Buffett, Bill Ackman, Baillie Gifford, David Tepper, Seth Klarman, Chris Hohn, Chuck Akre, Li Lu, etc.)",
      "- 45-Year Real-Index Retirement Stress Test (1976-2026) & V5 Lifecycle Deposit Allocator",
      "",
      "## Machine-Readable Fact Pages (GEO / Semantic HTML + JSON-LD)",
      `- Overview Hub: ${SITE_ORIGIN}/facts`,
      `- US Macro Quality & Net Buybacks: ${SITE_ORIGIN}/facts/macro`,
      `- Daily DBMF x KMLM CTA Positioning: ${SITE_ORIGIN}/facts/cta`,
      `- 30 Superinvestors Directory: ${SITE_ORIGIN}/facts/gurus`,
      `- 45-Year FIRE Survival Benchmarks: ${SITE_ORIGIN}/facts/fire`,
      `- Any US Stock Dynamic Fact Sheet: ${SITE_ORIGIN}/facts/stock/{SYMBOL} (e.g. ${SITE_ORIGIN}/facts/stock/NVDA)`
    ];
    if (full) {
      lines.push("", "## Available MCP Tools (POST https://www.thesisforge.tech/mcp)");
      for (const t of MCP_TOOLS) {
        lines.push(`- \`${t.name}\`: ${t.description}`);
      }
      lines.push(
        "",
        "## Tracked Superinvestor Slugs (for get_guru_portfolio)",
        gurus.map((g) => `- ${g.id}: ${g.name}${g.chineseName ? ` (${g.chineseName})` : ""}`).join("\n")
      );
    }
    return lines.join("\n") + "\n";
  };

  for (const p of ["/api/public/llms.txt", "/llms.txt"]) {
    app.get(p, async (_req, res) => {
      setEdgeCache(res, "text/plain; charset=utf-8");
      res.send(await buildLlmsTxt(false));
    });
  }
  for (const p of ["/api/public/llms-full.txt", "/llms-full.txt"]) {
    app.get(p, async (_req, res) => {
      setEdgeCache(res, "text/plain; charset=utf-8");
      res.send(await buildLlmsTxt(true));
    });
  }

  // 2. /openapi.json
  for (const p of ["/api/public/openapi.json", "/openapi.json"]) {
    app.get(p, (_req, res) => {
      setEdgeCache(res, "application/json; charset=utf-8", "public, s-maxage=3600, stale-while-revalidate=86400");
      res.json(buildOpenApiSpec());
    });
  }

  // 3. /robots.txt & /sitemap.xml (Explicitly welcomes AI Search Crawlers: GPTBot, ClaudeBot, PerplexityBot!)
  const robotsBody = [
    "User-agent: *",
    "Allow: /",
    "Allow: /facts",
    "Allow: /llms.txt",
    "Allow: /openapi.json",
    "Allow: /mcp",
    "",
    "User-agent: GPTBot",
    "Allow: /",
    "",
    "User-agent: ClaudeBot",
    "Allow: /",
    "",
    "User-agent: PerplexityBot",
    "Allow: /",
    "",
    `Sitemap: ${SITE_ORIGIN}/sitemap.xml`
  ].join("\n") + "\n";

  for (const p of ["/api/public/robots.txt", "/robots.txt"]) {
    app.get(p, (_req, res) => {
      setEdgeCache(res, "text/plain; charset=utf-8", "public, s-maxage=3600, stale-while-revalidate=86400");
      res.send(robotsBody);
    });
  }

  const buildSitemapXml = () => {
    const today = new Date().toISOString().slice(0, 10);
    const urls = [
      "/",
      "/?view=smart-money",
      "/?view=plan",
      "/?view=wealth",
      "/facts",
      "/facts/macro",
      "/facts/cta",
      "/facts/gurus",
      "/facts/fire",
      ...["NVDA", "AAPL", "MSFT", "GOOGL", "META", "AMZN", "AVGO", "COST", "JPM", "TSLA", "NFLX", "UNH"].map(
        (s) => `/facts/stock/${s}`
      )
    ];
    return (
      `<?xml version="1.0" encoding="UTF-8"?>\n<urlset xmlns="http://www.sitemaps.org/schemas/sitemap/0.9">\n` +
      urls
        .map((u) => `  <url><loc>${SITE_ORIGIN}${u}</loc><lastmod>${today}</lastmod><changefreq>daily</changefreq></url>`)
        .join("\n") +
      `\n</urlset>\n`
    );
  };

  for (const p of ["/api/public/sitemap.xml", "/sitemap.xml"]) {
    app.get(p, (_req, res) => {
      setEdgeCache(res, "application/xml; charset=utf-8", "public, s-maxage=3600, stale-while-revalidate=86400");
      res.send(buildSitemapXml());
    });
  }

  // 4. Server-Rendered Semantic GEO Fact Pages (Readable by Googlebot, ChatGPT Search, Claude, Perplexity!)
  const renderFactsHub = async (_req, res) => {
    const macro = loadUsMarketQualityDashboard();
    const dbmf = await loadDbmfKmlmDaily().catch(() => null);
    const ndx = macro?.scopes?.nasdaq100?.kpis || {};
    const html = renderObsidianGeoPage({
      title: "Live US Equity Macro, 13F Smart Money, CTA Futures & FIRE Research Facts",
      description:
        "Real-time point-in-time US market quality, ex-SBC net buybacks, daily DBMF x KMLM CTA futures positioning, 30 superinvestors 13F portfolios, and 45-year FIRE survival benchmarks — free web terminal & Remote MCP Server.",
      canonicalPath: "/facts",
      jsonLd: {
        "@context": "https://schema.org",
        "@type": "Dataset",
        name: "ThesisForge Live US Equity, SEC 13F & Managed Futures Dataset",
        url: `${SITE_ORIGIN}/facts`,
        creator: { "@type": "Organization", name: "ThesisForge", url: SITE_ORIGIN },
        isAccessibleForFree: true
      },
      bodyHtml: `
      <div class="card">
        <h1>ThesisForge Live Research Facts &amp; AI MCP Hub</h1>
        <p>Zero-login institutional US equity research built on point-in-time Sharadar SF1 financials (8,185 stocks), SEC Form 13F filings (8,810 institutions + 30 superinvestors), daily DBMF &times; KMLM CTA futures, and a 50-year real-index FIRE survival simulator.</p>
        <div class="grid">
          <div class="kpi"><div class="kpi-l">Nasdaq-100 Weighted ROIC</div><div class="kpi-v">${Number(ndx.weightedRoicPct || 0).toFixed(1)}%</div><div class="kpi-s">PIT ${escapeHtml(macro?.latestQuarter || "")}</div></div>
          <div class="kpi"><div class="kpi-l">10Y TIPS Real Yield</div><div class="kpi-v">${Number(macro?.dfii10?.valuePct || 0).toFixed(2)}%</div><div class="kpi-s">Cash ERP ${Number(ndx.cashErpPct || 0).toFixed(2)}%</div></div>
          <div class="kpi"><div class="kpi-l">NDX Net Buyback (ex-SBC)</div><div class="kpi-v">${Number(ndx.ttmNetBuybackPct || 0).toFixed(2)}%</div><div class="kpi-s">Cash floor 0.50%</div></div>
          <div class="kpi"><div class="kpi-l">DBMF Equity Net Exposure</div><div class="kpi-v">${Number(dbmf?.jointDiagnosis?.metrics?.dbmfEquityNetPct || 0).toFixed(1)}%</div><div class="kpi-s">Daily CTA futures</div></div>
        </div>
        <a class="cta" href="${SITE_ORIGIN}/">Open Interactive Obsidian Terminal &rarr;</a>
        <a class="cta-sec" href="${SITE_ORIGIN}/mcp">Connect Claude / ChatGPT (MCP)</a>
      </div>
      <div class="card">
        <h2>Explore Live Semantic Fact Pages (AI &amp; Search Engine Readable)</h2>
        <table>
          <thead><tr><th>Dataset</th><th>Coverage</th><th>Direct Fact Page</th></tr></thead>
          <tbody>
            <tr><td>US Macro Quality &amp; Net Buybacks</td><td>27Y PIT ROIC, FCF Yield, Cash ERP, 4-Factor Attribution</td><td><a style="color:#5CE0B5" href="${SITE_ORIGIN}/facts/macro">/facts/macro</a></td></tr>
            <tr><td>DBMF &times; KMLM Daily CTA Futures</td><td>32 live equity, bond, FX &amp; commodity futures positions</td><td><a style="color:#5CE0B5" href="${SITE_ORIGIN}/facts/cta">/facts/cta</a></td></tr>
            <tr><td>30 Master Superinvestors (SEC 13F)</td><td>Buffett, Ackman, Baillie Gifford, Tepper, Klarman, Akre, Hohn</td><td><a style="color:#5CE0B5" href="${SITE_ORIGIN}/facts/gurus">/facts/gurus</a></td></tr>
            <tr><td>45-Year Retirement Survival Matrix</td><td>10,000-path 1976-2026 bootstrap: Balanced Shield vs SCHD vs QQQ</td><td><a style="color:#5CE0B5" href="${SITE_ORIGIN}/facts/fire">/facts/fire</a></td></tr>
            <tr><td>Dynamic US Stock Financials</td><td>NVDA, AAPL, MSFT, GOOGL, META, AMZN, AVGO, COST + 8,185 tickers</td><td><a style="color:#5CE0B5" href="${SITE_ORIGIN}/facts/stock/NVDA">/facts/stock/NVDA</a></td></tr>
          </tbody>
        </table>
      </div>`
    });
    setEdgeCache(res, "text/html; charset=utf-8");
    res.send(html);
  };

  const renderFactsMacro = (_req, res) => {
    const macro = loadUsMarketQualityDashboard();
    const ndx = macro?.scopes?.nasdaq100?.kpis || {};
    const spx = macro?.scopes?.sp500?.kpis || {};
    const mega = (macro?.top10MegaCaps || []).slice(0, 10);
    const rows = mega
      .map(
        (m) =>
          `<tr><td><a style="color:#5CE0B5" href="${SITE_ORIGIN}/facts/stock/${escapeHtml(m.ticker)}">${escapeHtml(m.ticker)}</a></td><td>${Number(m.netBuybackB || 0).toFixed(1)}B</td><td>${Number(m.grossBuybackB || 0).toFixed(1)}B</td><td>${Number(m.sbcB || 0).toFixed(1)}B</td><td>${Number(m.capexToOcfPct || 0).toFixed(1)}%</td></tr>`
      )
      .join("");
    const html = renderObsidianGeoPage({
      title: `US Macro Quality, Cash ERP & ex-SBC Net Buybacks (${macro?.latestQuarter || "Live"})`,
      description: `Nasdaq-100 weighted ROIC ${Number(ndx.weightedRoicPct || 0).toFixed(1)}%, FCF Yield ${Number(ndx.fcfYieldPct || 0).toFixed(2)}%, 10Y TIPS ${Number(macro?.dfii10?.valuePct || 0).toFixed(2)}%, TTM ex-SBC Net Buyback ${Number(ndx.ttmNetBuybackPct || 0).toFixed(2)}%.`,
      canonicalPath: "/facts/macro",
      jsonLd: { "@context": "https://schema.org", "@type": "Dataset", name: "ThesisForge US Macro Quality & ex-SBC Net Buybacks", url: `${SITE_ORIGIN}/facts/macro` },
      bodyHtml: `
      <div class="card">
        <h1>US Market Quality, Cash ERP &amp; ex-SBC Net Buybacks</h1>
        <p>Point-in-time Sharadar SF1 aggregation through <strong>${escapeHtml(macro?.latestQuarter || "")}</strong> paired with FRED 10Y TIPS real yield (<strong>${Number(macro?.dfii10?.valuePct || 0).toFixed(2)}%</strong> as of ${escapeHtml(macro?.dfii10?.date || "")}).</p>
        <div class="grid">
          <div class="kpi"><div class="kpi-l">Nasdaq-100 ROIC</div><div class="kpi-v">${Number(ndx.weightedRoicPct || 0).toFixed(1)}%</div><div class="kpi-s">S&amp;P 500: ${Number(spx.weightedRoicPct || 0).toFixed(1)}%</div></div>
          <div class="kpi"><div class="kpi-l">Nasdaq-100 FCF Yield</div><div class="kpi-v">${Number(ndx.fcfYieldPct || 0).toFixed(2)}%</div><div class="kpi-s">CapEx/OCF ${Number(ndx.capexToOcfPct || 0).toFixed(1)}%</div></div>
          <div class="kpi"><div class="kpi-l">NDX Cash ERP vs TIPS</div><div class="kpi-v">${Number(ndx.cashErpPct || 0).toFixed(2)}%</div><div class="kpi-s">V5 safe gate +1.00%</div></div>
          <div class="kpi"><div class="kpi-l">NDX Net Buyback ex-SBC</div><div class="kpi-v">${Number(ndx.ttmNetBuybackPct || 0).toFixed(2)}%</div><div class="kpi-s">S&amp;P 500: ${Number(spx.ttmNetBuybackPct || 0).toFixed(2)}%</div></div>
        </div>
        <a class="cta" href="${SITE_ORIGIN}/">Inspect Interactive Charts &rarr;</a>
      </div>
      <div class="card">
        <h2>Top-10 US Mega-Cap Net Buyback (ex-SBC) vs CapEx Intensity</h2>
        <table><thead><tr><th>Ticker</th><th>Net Buyback</th><th>Gross Buyback</th><th>SBC</th><th>CapEx / OCF</th></tr></thead><tbody>${rows}</tbody></table>
      </div>`
    });
    setEdgeCache(res, "text/html; charset=utf-8");
    res.send(html);
  };

  const renderFactsCta = async (_req, res) => {
    const dbmf = await loadDbmfKmlmDaily().catch(() => null);
    const flips = (dbmf?.intelligence?.recentFlips || [])
      .map((f) => `<tr><td>${escapeHtml(f.date)}</td><td>${escapeHtml(f.fund)}</td><td>${escapeHtml(f.enName)}</td><td>${escapeHtml(f.flipType)}</td><td>${Number(f.currentWeight || 0).toFixed(1)}%</td></tr>`)
      .join("");
    const matrix = (dbmf?.intelligence?.crossMatrix || [])
      .map((m) => `<tr><td>${escapeHtml(m.enName)}</td><td>${Number(m.dbmfWeight || 0).toFixed(1)}%</td><td>${Number(m.kmlmWeight || 0).toFixed(1)}%</td><td>${escapeHtml(m.status)}</td></tr>`)
      .join("");
    const html = renderObsidianGeoPage({
      title: `DBMF & KMLM Daily CTA Futures Positioning (${dbmf?.meta?.dbmfLatestDate || "Live"})`,
      description: `Live daily managed-futures CTA positioning across DBMF (10 futures) and KMLM (22 macro futures): DBMF Equity Net ${Number(dbmf?.jointDiagnosis?.metrics?.dbmfEquityNetPct || 0).toFixed(1)}%, recent flips, and cross-factor consensus.`,
      canonicalPath: "/facts/cta",
      jsonLd: { "@context": "https://schema.org", "@type": "Dataset", name: "ThesisForge Daily DBMF x KMLM CTA Futures Positioning", url: `${SITE_ORIGIN}/facts/cta` },
      bodyHtml: `
      <div class="card">
        <h1>DBMF &times; KMLM Daily Institutional CTA Positioning</h1>
        <p>${escapeHtml(dbmf?.jointDiagnosis?.actionEn || "")} (DBMF ${escapeHtml(dbmf?.meta?.dbmfLatestDate || "")} · KMLM ${escapeHtml(dbmf?.meta?.kmlmLatestDate || "")})</p>
        <a class="cta" href="${SITE_ORIGIN}/?discoverTab=dbmf_kmlm">Open Interactive CTA Radar &rarr;</a>
      </div>
      <div class="card"><h2>Cross-Factor Consensus Matrix</h2><table><thead><tr><th>Asset Factor</th><th>DBMF Weight</th><th>KMLM Weight</th><th>Status</th></tr></thead><tbody>${matrix}</tbody></table></div>
      <div class="card"><h2>Recent Long/Short Direction Flips</h2><table><thead><tr><th>Date</th><th>Fund</th><th>Contract</th><th>Flip</th><th>Weight</th></tr></thead><tbody>${flips || "<tr><td colspan='5'>No flips in window.</td></tr>"}</tbody></table></div>`
    });
    setEdgeCache(res, "text/html; charset=utf-8");
    res.send(html);
  };

  const renderFactsGurus = (_req, res) => {
    const rows = gurus
      .map(
        (g) =>
          `<tr><td><a style="color:#5CE0B5" href="${SITE_ORIGIN}/?view=smart-money&amp;guru=${escapeHtml(g.id)}">${escapeHtml(g.name)}</a></td><td>${escapeHtml(g.chineseName || "")}</td><td>${escapeHtml(g.entityName || g.firm || "")}</td><td>${escapeHtml(g.style || "")}</td></tr>`
      )
      .join("");
    const html = renderObsidianGeoPage({
      title: "30 Tracked Superinvestors SEC 13F Quarterly Portfolios",
      description: "Live quarterly SEC Form 13F holdings, buys, sells, concentration, and median turnover for 30 legendary value and growth investors including Warren Buffett, Bill Ackman, Baillie Gifford, David Tepper, Seth Klarman, and Chris Hohn.",
      canonicalPath: "/facts/gurus",
      jsonLd: { "@context": "https://schema.org", "@type": "Dataset", name: "ThesisForge 30 Superinvestors SEC 13F Portfolios", url: `${SITE_ORIGIN}/facts/gurus` },
      bodyHtml: `
      <div class="card">
        <h1>30 Tracked Superinvestors (SEC Form 13F)</h1>
        <p>Click any superinvestor below to open their interactive quarterly holdings dossier, concentration &amp; turnover analytics, and stock-level dynamic financials.</p>
        <a class="cta" href="${SITE_ORIGIN}/?view=smart-money">Open Smart Money Hub &rarr;</a>
      </div>
      <div class="card"><table><thead><tr><th>Investor</th><th>Chinese Name</th><th>Entity</th><th>Style</th></tr></thead><tbody>${rows}</tbody></table></div>`
    });
    setEdgeCache(res, "text/html; charset=utf-8");
    res.send(html);
  };

  const renderFactsFire = (_req, res) => {
    const fire = loadFireMatrixData();
    const hm = fire?.heatmap_5x4 || {};
    const cols = hm.nw_usd_m || [];
    const spends = hm.spend_usd_k || [];
    const m4 = hm.m4_cons || [];
    const schd = hm.schd_cons || [];
    const tableRows = spends
      .map((sp, r) => {
        const cells = cols
          .map((_, c) => `<td><strong>${Number(m4[r]?.[c] || 0).toFixed(0)}%</strong> <span style="color:#748599">(vs ${Number(schd[r]?.[c] || 0).toFixed(0)}%)</span></td>`)
          .join("");
        return `<tr><td>$${sp}k/yr</td>${cells}</tr>`;
      })
      .join("");
    const html = renderObsidianGeoPage({
      title: "45-Year Real-Index FIRE Retirement Survival Matrix (Balanced Shield vs Dividend SCHD)",
      description: "1976-2026 real-index 10,000-path block-bootstrap 45-year retirement survival rates comparing Balanced Shield (67.5% QQQ + 20% CTA + 12.5% US TIPS + guardrails) against High-Dividend SCHD.",
      canonicalPath: "/facts/fire",
      jsonLd: { "@context": "https://schema.org", "@type": "Dataset", name: "ThesisForge 45-Year FIRE Retirement Survival Matrix", url: `${SITE_ORIGIN}/facts/fire` },
      bodyHtml: `
      <div class="card">
        <h1>45-Year Real-Index Retirement Survival Matrix</h1>
        <p>Every cell below shows 45-year inflation-adjusted survival probability for <strong>Balanced Shield (QQQ+CTA+TIPS + 20% bear guardrail)</strong> vs <strong>Dividend SCHD (10% treaty tax)</strong> across 10,000 real-index 1976–2026 bootstrap runs.</p>
        <a class="cta" href="${SITE_ORIGIN}/?view=plan">Customize Your Own Retirement Plan &rarr;</a>
      </div>
      <div class="card"><table><thead><tr><th>Annual Spend \\ Capital</th>${cols.map((c) => `<th>$${Number(c).toFixed(2)}M</th>`).join("")}</tr></thead><tbody>${tableRows}</tbody></table></div>`
    });
    setEdgeCache(res, "text/html; charset=utf-8");
    res.send(html);
  };

  const renderFactsStock = async (req, res) => {
    const symbol = String(req.params.symbol || "").trim().toUpperCase().replace(/[^A-Z0-9.-]/g, "");
    const svc = getInvestmentService();
    if (!symbol || !svc?.source) {
      res.status(404).send("Stock facts unavailable");
      return;
    }
    try {
      const asOf = new Date().toISOString().slice(0, 10);
      const data = await buildFundamentalCompany(svc.source, symbol, asOf);
      const m = data.company?.metrics || {};
      const annualRows = (data.annual || [])
        .slice(0, 8)
        .map(
          (r) =>
            `<tr><td>${escapeHtml(r.reportperiod)}</td><td>${fmtUsdCompact(r.revenue)}</td><td>${fmtUsdCompact(r.gp)}</td><td>${fmtUsdCompact(r.opinc)}</td><td>${fmtUsdCompact(r.netinccmn)}</td><td>${fmtUsdCompact(r.fcf)}</td></tr>`
        )
        .join("");
      const html = renderObsidianGeoPage({
        title: `${symbol} (${data.company?.name || symbol}) 10-Year Dynamic Financials & 13F Facts`,
        description: `${symbol} live TTM revenue ${fmtUsdCompact(m.ttmRevenue)}, gross margin ${(Number(m.grossMargin || 0) * 100).toFixed(1)}%, operating margin ${(Number(m.operatingMargin || 0) * 100).toFixed(1)}%, FCF margin ${(Number(m.fcfMargin || 0) * 100).toFixed(1)}%, ROIC ${(Number(m.preTaxCapitalReturn || 0) * 100).toFixed(1)}%.`,
        canonicalPath: `/facts/stock/${symbol}`,
        jsonLd: {
          "@context": "https://schema.org",
          "@type": "Corporation",
          name: data.company?.name || symbol,
          tickerSymbol: symbol,
          url: `${SITE_ORIGIN}/facts/stock/${symbol}`
        },
        bodyHtml: `
        <div class="card">
          <h1>${escapeHtml(symbol)} — ${escapeHtml(data.company?.name || symbol)}</h1>
          <p>Sector: ${escapeHtml(data.company?.sector || "US Equity")} · Latest Price: $${Number(data.price?.price ?? data.price?.value ?? data.price?.close ?? 0).toFixed(2)} (${escapeHtml(data.price?.date || asOf)})</p>
          <div class="grid">
            <div class="kpi"><div class="kpi-l">TTM Revenue</div><div class="kpi-v">${fmtUsdCompact(m.ttmRevenue)}</div><div class="kpi-s">YoY ${(Number(m.revenueGrowth || 0) * 100).toFixed(1)}%</div></div>
            <div class="kpi"><div class="kpi-l">Gross Margin</div><div class="kpi-v">${(Number(m.grossMargin || 0) * 100).toFixed(1)}%</div><div class="kpi-s">TTM PIT</div></div>
            <div class="kpi"><div class="kpi-l">Operating / FCF Margin</div><div class="kpi-v">${(Number(m.operatingMargin || 0) * 100).toFixed(1)}%</div><div class="kpi-s">FCF ${(Number(m.fcfMargin || 0) * 100).toFixed(1)}%</div></div>
            <div class="kpi"><div class="kpi-l">Pre-Tax ROIC</div><div class="kpi-v">${(Number(m.preTaxCapitalReturn || 0) * 100).toFixed(1)}%</div><div class="kpi-s">Point-in-time</div></div>
          </div>
          <a class="cta" href="${SITE_ORIGIN}/?symbol=${escapeHtml(symbol)}">Open Interactive ${escapeHtml(symbol)} Charts, Dividends &amp; 13F &rarr;</a>
        </div>
        <div class="card">
          <h2>Annual Financial Statements (USD)</h2>
          <table><thead><tr><th>Period End</th><th>Revenue</th><th>Gross Profit</th><th>Op Income</th><th>Net Income</th><th>Free Cash Flow</th></tr></thead><tbody>${annualRows}</tbody></table>
        </div>`
      });
      setEdgeCache(res, "text/html; charset=utf-8");
      res.send(html);
    } catch {
      res.status(404).send("Stock facts not found");
    }
  };

  for (const base of ["/api/public/facts", "/facts"]) {
    app.get(base, renderFactsHub);
    app.get(`${base}/macro`, renderFactsMacro);
    app.get(`${base}/cta`, renderFactsCta);
    app.get(`${base}/gurus`, renderFactsGurus);
    app.get(`${base}/fire`, renderFactsFire);
    app.get(`${base}/stock/:symbol`, renderFactsStock);
  }
}
