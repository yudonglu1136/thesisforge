import assert from "node:assert/strict";
import fs from "node:fs";
import os from "node:os";
import path from "node:path";
import test, { afterEach, beforeEach } from "node:test";
import express from "express";

const tmpRoot = fs.mkdtempSync(path.join(os.tmpdir(), "tf-relaunch-2026q4-"));
const originalEnv = {
  USER_PORTFOLIO_DATA_DIR: process.env.USER_PORTFOLIO_DATA_DIR,
  PORTFOLIO_CREDENTIALS_KEY: process.env.PORTFOLIO_CREDENTIALS_KEY,
  TELEMETRY_DB_PATH: process.env.TELEMETRY_DB_PATH,
  BILLING_ENFORCEMENT_MODE: process.env.BILLING_ENFORCEMENT_MODE,
  STRIPE_WEBHOOK_SECRET: process.env.STRIPE_WEBHOOK_SECRET,
  LEMONSQUEEZY_WEBHOOK_SECRET: process.env.LEMONSQUEEZY_WEBHOOK_SECRET,
  CREEM_WEBHOOK_SECRET: process.env.CREEM_WEBHOOK_SECRET
};

beforeEach(() => {
  process.env.USER_PORTFOLIO_DATA_DIR = path.join(tmpRoot, "portfolios");
  process.env.PORTFOLIO_CREDENTIALS_KEY = "a".repeat(64);
  process.env.TELEMETRY_DB_PATH = path.join(tmpRoot, "retention-telemetry.sqlite");
  delete process.env.BILLING_ENFORCEMENT_MODE;
  delete process.env.STRIPE_WEBHOOK_SECRET;
  delete process.env.LEMONSQUEEZY_WEBHOOK_SECRET;
  delete process.env.CREEM_WEBHOOK_SECRET;
});

afterEach(async () => {
  const { resetTelemetryDbForTests } = await import("./analytics/retentionTelemetry.js");
  resetTelemetryDbForTests();
  for (const [k, v] of Object.entries(originalEnv)) {
    if (v === undefined) delete process.env[k];
    else process.env[k] = v;
  }
});

test("Entitlements engine defaults to free_open, auto-grants founding_member, enforces Pro when enabled, and fails closed on billing webhook", async () => {
  const {
    evaluateFeatureAccess,
    getBillingEnforcementMode,
    getUserEntitlements,
    maybeGrantFoundingMember,
    mountBillingWebhookRoute
  } = await import("./auth/entitlements.js");
  const { recordPortfolioUser } = await import("./userPortfolioStore.js");

  const user = { id: "user-early-1", email: "early@example.com", name: "Early User" };
  recordPortfolioUser(user);

  assert.equal(getBillingEnforcementMode(), "free_open");
  const initial = getUserEntitlements(user);
  assert.equal(initial.planTier, "free");

  // Under free_open, even Pro-ready features pass freely
  const freeOpenCheck = evaluateFeatureAccess(initial, "alerts.realtime_push", "free_open");
  assert.equal(freeOpenCheck.allowed, true);
  assert.equal(freeOpenCheck.enforced, false);

  // Under enforced, free tier is blocked on pro_ready features but allowed on free_forever
  assert.equal(evaluateFeatureAccess(initial, "radar.public_dashboard", "enforced").allowed, true);
  assert.equal(evaluateFeatureAccess(initial, "alerts.realtime_push", "enforced").allowed, false);

  // Building a portfolio grants founding_member seat #1
  const granted = maybeGrantFoundingMember(user, "wealth_goals_builder");
  assert.equal(granted.planTier, "founding_member");
  assert.equal(granted.foundingSeatNumber, 1);
  assert.equal(evaluateFeatureAccess(granted, "alerts.realtime_push", "enforced").allowed, true);

  // Billing webhook returns 501 when secrets are unconfigured
  const app = express();
  app.use(express.json());
  mountBillingWebhookRoute(app);
  const server = app.listen(0);
  const { port } = server.address();
  try {
    const resp = await fetch(`http://127.0.0.1:${port}/api/billing/webhook`, {
      method: "POST",
      headers: { "content-type": "application/json" },
      body: JSON.stringify({ event: "subscription_created" })
    });
    assert.equal(resp.status, 501);
    const body = await resp.json();
    assert.equal(body.error, "billing_provider_not_configured");
  } finally {
    server.closeAllConnections?.();
    server.close();
  }
});

test("Zero-PII retention telemetry computes DAU/WAU/MAU, D1/D7 retention, and PQL cleanly", async () => {
  const { recordTelemetryEvent, summarizeRetention } = await import("./analytics/retentionTelemetry.js");

  recordTelemetryEvent({ visitorId: "v1", event: "page_view", tab: "radar", day: "2026-12-01" });
  recordTelemetryEvent({ visitorId: "v1", event: "fire_simulate", tab: "fire", day: "2026-12-02" });
  recordTelemetryEvent({ visitorId: "v1", event: "goal_saved", tab: "portfolio", day: "2026-12-08" });
  recordTelemetryEvent({ visitorId: "v2", event: "page_view", tab: "copycat", day: "2026-12-08" });

  const summary = summarizeRetention({ asOfDay: "2026-12-08" });
  assert.equal(summary.ok, true);
  assert.equal(summary.dau, 2);
  assert.equal(summary.wau, 2);
  assert.equal(summary.mau, 2);
  assert.equal(summary.retention.d1.pct, 100);
  assert.equal(summary.retention.d7.pct, 100);
  assert.equal(summary.pqlCount, 1);
});

test("DBMF x KMLM, US Macro Quality, FIRE 45Y matrix, and V5 Lifecycle math work cleanly", async () => {
  const { loadDbmfKmlmDaily } = await import("./dbmfKmlmDaily.js");
  const {
    loadUsMarketQualityDashboard,
    loadUsMarketQualityDashboardLive,
    parseLatestFredCsvObservation,
    parseLatestTreasuryRealYieldCsv,
    resetUsMarketQualityCacheForTests
  } = await import("./usMarketQuality.js");
  const { evaluateV5LifecyclePlan, loadFireMatrixData } = await import("./fireLifecycleService.js");

  const parsedFred = parseLatestFredCsvObservation(
    "observation_date,DFII10\n2026-12-23,2.41\n2026-12-24,2.15\n2026-12-25,.\n"
  );
  assert.deepEqual(parsedFred, { date: "2026-12-24", valuePct: 2.15 });

  const parsedTreasury = parseLatestTreasuryRealYieldCsv(
    'Date,"5 YR","7 YR","10 YR","20 YR","30 YR"\n12/24/2026,2.70,2.77,2.87,3.13,3.27\n12/23/2026,2.68,2.75,2.85,3.11,3.25\n'
  );
  assert.deepEqual(parsedTreasury, {
    dfii10: { date: "2026-12-24", valuePct: 2.87 },
    dfii30: { date: "2026-12-24", valuePct: 3.27 }
  });

  resetUsMarketQualityCacheForTests();
  const liveMacro = await loadUsMarketQualityDashboardLive({
    force: true,
    fetchImpl: async (url) => ({
      ok: true,
      text: async () =>
        url.includes("home.treasury.gov")
          ? 'Date,"5 YR","7 YR","10 YR","20 YR","30 YR"\n12/24/2026,2.02,2.08,2.15,2.44,2.58\n'
          : "observation_date,DFII10\n2026-12-24,2.15\n"
    })
  });
  assert.equal(liveMacro.dfii10.valuePct, 2.15);
  assert.equal(liveMacro.dfii10.date, "2026-12-24");
  assert.equal(liveMacro.dfii10.live, true);
  assert.equal(liveMacro.dfii30.valuePct, 2.58);
  const expectedErp = Number(
    (liveMacro.scopes.nasdaq100.kpis.fcfYieldPct - 2.15).toFixed(2)
  );
  assert.equal(liveMacro.scopes.nasdaq100.kpis.dfii10Pct, 2.15);
  assert.equal(liveMacro.scopes.nasdaq100.kpis.cashErpPct, expectedErp);
  resetUsMarketQualityCacheForTests();

  const dbmf = await loadDbmfKmlmDaily({ allowLiveRefresh: false });
  assert.equal(dbmf.ok, true);
  assert.ok(dbmf.dbmf.latest.positions.length > 0);
  assert.ok(dbmf.kmlm.latest.positions.length > 0);
  assert.ok(dbmf.jointDiagnosis.postureCode);
  assert.ok(
    Math.abs(dbmf.jointDiagnosis.metrics.dbmfEquityNetPct) < 150,
    `dbmfEquityNetPct must not be double-scaled: ${dbmf.jointDiagnosis.metrics.dbmfEquityNetPct}`
  );
  assert.ok(
    Math.abs(dbmf.jointDiagnosis.metrics.dbmfRatesNetPct) < 250,
    `dbmfRatesNetPct must not be double-scaled: ${dbmf.jointDiagnosis.metrics.dbmfRatesNetPct}`
  );

  const macro = loadUsMarketQualityDashboard();
  assert.equal(macro.ok, true);
  assert.ok(macro.scopes.nasdaq100.series.length > 80);
  assert.ok(macro.scopes.sp500.returnAttribution["long_cycle"]);
  assert.ok(macro.sectorContributions.length >= 10);
  assert.equal(macro.top10MegaCaps.length, 10);

  const fire = loadFireMatrixData();
  assert.ok(fire.heatmap_5x4.m4_cons.length === 4);
  assert.ok(fire.mc_45y_conservative.M4.survival_pct > 80);
  assert.equal(fire.monthly_panel.dates.length, 611);
  assert.equal(fire.monthly_panel.cpi.length, 611);
  assert.equal(fire.monthly_panel.qqq.length, 611);
  assert.equal(fire.monthly_panel.spy.length, 611);
  assert.equal(fire.monthly_panel.bnd.length, 611);
  assert.equal(fire.monthly_panel.schd_10.length, 611);

  // Phase 2 + Extreme Valuation triggers 3%/mo CTA Valve
  const phase2 = evaluateV5LifecyclePlan({
    age: 50,
    targetRetireAge: 55,
    equityUsd: 900_000,
    ctaUsd: 100_000,
    annualSavingsUsd: 20_000,
    depositAmount: 10_000,
    capeLive: 36.5,
    qqqPrice: 520,
    qqqSma200: 475,
    dd3yPct: -1.5
  });
  assert.equal(phase2.gates.phase2Active, true);
  assert.equal(phase2.gates.extremeValveActive, true);
  assert.ok(phase2.gates.monthlyTrimMaxUsd > 0);
  assert.ok(phase2.plan.allocations.ctaUsd > 0);

  // Phase 3 S9 Slow-Bear 180D Harvest unlocks after 180 days at -25% DD
  const phase3 = evaluateV5LifecyclePlan({
    age: 42,
    targetRetireAge: 55,
    equityUsd: 400_000,
    ctaUsd: 120_000,
    annualSavingsUsd: 50_000,
    depositAmount: 5_000,
    dd3yPct: -25.0,
    slowBearDays: 190,
    harvestTranchesUsed: 0
  });
  assert.equal(phase3.gates.harvestReadyNow, true);
  assert.equal(phase3.gates.phaseCode, "PHASE_3_HARVEST");
  assert.equal(phase3.plan.allocations.equityUsd, 5_000);
});

test("Wealth goals & manual cashflow ledger persist inside user_preferences without breaking backup inventory", async () => {
  const {
    appendUserManualCashflow,
    deleteUserManualCashflow,
    readUserManualCashflows,
    readUserWealthGoals,
    writeUserWealthGoals
  } = await import("./portfolioGoalsRoutes.js");
  const { recordPortfolioUser } = await import("./userPortfolioStore.js");
  const { discoverUserDatabases } = await import("./userDataBackup.js");

  const user = { id: "user-goals-1", email: "goals@example.com", name: "Goals User" };
  recordPortfolioUser(user);

  const saved = writeUserWealthGoals(user, {
    annualNavTargetUsd: 600_000,
    annualDepositTargetUsd: 100_000,
    targetRetireAge: 52,
    offBrokerDebtUsd: 40_000,
    weeklyDigestEnabled: true,
    quickStartInitialNavUsd: 350_000,
    quickStartCumulativeDepositUsd: 260_000
  });
  assert.equal(saved.goals.annualNavTargetUsd, 600_000);
  assert.equal(saved.goals.weeklyDigestEnabled, true);
  assert.equal(saved.entitlements.planTier, "founding_member");

  const reloaded = readUserWealthGoals(user);
  assert.equal(reloaded.configured, true);
  assert.equal(reloaded.offBrokerDebtUsd, 40_000);

  const added = appendUserManualCashflow(user, {
    date: "2026-12-20",
    kind: "deposit",
    amountUsd: 5_000,
    navAfterUsd: 356_000,
    note: "Monthly salary deposit"
  });
  assert.equal(added.deposits.length, 1);
  assert.equal(readUserManualCashflows(user).deposits[0].amountUsd, 5_000);

  const removed = deleteUserManualCashflow(user, added.item.id);
  assert.equal(removed.deleted, true);
  assert.equal(readUserManualCashflows(user).deposits.length, 0);

  // Verify encrypted backup inventory accepts all databases without error!
  const inventory = discoverUserDatabases({
    portfolios: path.join(tmpRoot, "portfolios"),
    registry: path.join(tmpRoot, "portfolios", "portfolio-admin.sqlite"),
    login: path.join(tmpRoot, "portfolios", "login-activity.sqlite"),
    research: path.join(tmpRoot, "research.sqlite"),
    investment: null
  });
  assert.ok(inventory.length >= 2);
});

test("Public terminal routes expose Edge CDN Cache-Control and never require login", async () => {
  const { mountPublicTerminalRoutes, PUBLIC_EDGE_CACHE_HEADER } = await import("./publicTerminalRoutes.js");
  const app = express();
  app.use(express.json());
  mountPublicTerminalRoutes(app);
  const server = app.listen(0);
  const { port } = server.address();
  try {
    for (const ep of [
      "/api/public/dbmf-kmlm-daily",
      "/api/public/us-market-quality",
      "/api/public/fire-matrix",
      "/api/public/tips-catalog"
    ]) {
      const resp = await fetch(`http://127.0.0.1:${port}${ep}`);
      assert.equal(resp.status, 200, ep);
      const cc = resp.headers.get("cache-control") || "";
      assert.ok(cc.includes("public"), `${ep} cache-control=${cc}`);
      assert.ok(cc.includes("s-maxage="), `${ep} cache-control=${cc}`);
    }
    const verResp = await fetch(`http://127.0.0.1:${port}/api/public/verdict`);
    assert.equal(verResp.status, 200);
    assert.equal(verResp.headers.get("cache-control"), PUBLIC_EDGE_CACHE_HEADER);
    const verJson = await verResp.json();
    assert.equal(verJson.ok, true);
    assert.ok(verJson.verdict.headlineZh.length > 10);

    const snapResp = await fetch(`http://127.0.0.1:${port}/api/public/ticker-snapshot/NVDA`);
    assert.equal(snapResp.status, 200);
    const snapJson = await snapResp.json();
    assert.equal(snapJson.ok, true);
    assert.equal(snapJson.symbol, "NVDA");
    assert.ok(snapJson.megaCapBuyback && snapJson.fundamentals.marketCapB > 100);

    const sub1 = await fetch(`http://127.0.0.1:${port}/api/public/digest-subscribe`, {
      method: "POST",
      headers: { "content-type": "application/json" },
      body: JSON.stringify({
        email: "investor@example.com",
        locale: "zh",
        source: "pulse_home_bar",
        watchedTickers: ["NVDA"]
      })
    });
    assert.equal(sub1.status, 201);
    assert.equal((await sub1.json()).ok, true);

    const sub2 = await fetch(`http://127.0.0.1:${port}/api/public/digest-subscribe`, {
      method: "POST",
      headers: { "content-type": "application/json" },
      body: JSON.stringify({
        email: "INVESTOR@example.com",
        watchedTickers: ["MSFT"],
        followedGurus: ["buffett"]
      })
    });
    assert.ok(sub2.status === 200 || sub2.status === 201);
    assert.equal((await sub2.json()).ok, true);

    const badSub = await fetch(`http://127.0.0.1:${port}/api/public/digest-subscribe`, {
      method: "POST",
      headers: { "content-type": "application/json" },
      body: JSON.stringify({ email: "not-an-email" })
    });
    assert.equal(badSub.status, 400);

    const { cleanInstitutionName } = await import("./publicTerminalRoutes.js");
    assert.equal(cleanInstitutionName("VANGUARD GROUP INC /ADV"), "Vanguard");
    assert.equal(cleanInstitutionName("UBS AM A DISTINCT BUSINESS UNIT OF UBS ASSET MANAGEMENT AMERICAS LLC"), "UBS AM");
    assert.equal(cleanInstitutionName("BLACKROCK INC."), "Blackrock");
  } finally {
    server.closeAllConnections?.();
    server.close();
  }
});

test("buildWealthCockpitPayload computes live passiveIncome (dividends, options & TIPS bondSchedule) directly from analysisAccounts", async () => {
  const { buildWealthCockpitPayload } = await import("./portfolioGoalsRoutes.js");
  const { recordPortfolioUser } = await import("./userPortfolioStore.js");

  const user = { id: "user-passive-cockpit-1", email: "passive@example.com", name: "Passive User" };
  recordPortfolioUser(user);

  const cockpit = await buildWealthCockpitPayload({
    user,
    loadPortfolioDashboard: async () => ({
      connection: { status: "linked" },
      analysisAccounts: [
        {
          accountId: "U1000001",
          currency: "USD",
          reportDate: "2026-12-24",
          reportedNav: 500_000,
          navHistory: [
            { date: "2026-01-02", nav: 420_000 },
            { date: "2026-12-24", nav: 500_000 }
          ],
          positions: [
            {
              ticker: "QQQ",
              name: "INVESCO QQQ TRUST",
              assetCategory: "STK",
              currency: "USD",
              quantity: 800,
              price: 525,
              localValue: 420_000,
              fxRateToBase: 1
            },
            {
              ticker: "912828N71",
              cusip: "912828N71",
              name: "TII 0.625 01/15/26",
              assetCategory: "BOND",
              currency: "USD",
              quantity: 80_000,
              price: 100,
              localValue: 80_000,
              fxRateToBase: 1
            }
          ],
          passiveHistoryEvidence: {
            accountKey: "U1000001",
            currency: "USD",
            fromDate: "2026-01-01",
            toDate: "2026-12-24",
            incomeStatus: "ready",
            dividendTaxStatus: "unavailable",
            bondInterestPaidStatus: "ready",
            expiredCallsStatus: "ready",
            realizedOptionsStatus: "ready",
            income: [
              {
                eventKey: "div-qqq-2026-06",
                date: "2026-06-30",
                ticker: "QQQ",
                assetCategory: "STK",
                category: "dividends",
                sourceCurrency: "USD",
                sourceAmount: 1250,
                fxRateToBase: 1,
                amount: 1250
              }
            ],
            dividendTaxes: [],
            bondInterestPaid: [],
            expiredShortCalls: [],
            realizedOptions: [
              {
                eventKey: "opt-qqq-2026-09",
                date: "2026-09-18",
                ticker: "QQQ",
                underlying: "QQQ",
                right: "C",
                strike: 600,
                expiry: "2026-09-18",
                contracts: 2,
                outcome: "expired",
                amount: 850
              }
            ]
          }
        }
      ]
    })
  });

  assert.equal(cockpit.ok, true);
  assert.equal(cockpit.hasIbkr, true);
  assert.ok(cockpit.passiveIncome, "wealth-cockpit must populate passiveIncome");
  assert.equal(cockpit.passiveIncome.status, "ready");
  assert.equal(cockpit.passiveIncome.currency, "USD");
  assert.equal(cockpit.passiveIncome.totalConfirmed, 2100);
  assert.equal(cockpit.passiveIncome.dividends.grossAmount, 1250);
  assert.equal(cockpit.passiveIncome.options.amount, 850);
  assert.ok(cockpit.passiveIncome.monthly.length >= 2);
});

test("buildWealthCockpitPayload consolidates identical tickers held across multiple IBKR accounts", async () => {
  const { buildWealthCockpitPayload } = await import("./portfolioGoalsRoutes.js");
  const { recordPortfolioUser } = await import("./userPortfolioStore.js");

  const user = { id: "user-merge-acct-1", email: "mergeacct@example.com", name: "Merge User" };
  recordPortfolioUser(user);

  const cockpit = await buildWealthCockpitPayload({
    user,
    loadPortfolioDashboard: async () => ({
      connection: { status: "linked" },
      analysisAccounts: [
        {
          accountId: "U111",
          currency: "USD",
          reportDate: "2026-12-24",
          reportedNav: 300_000,
          positions: [
            { ticker: "QQQ", name: "INVESCO QQQ TRUST SERIES 1", assetCategory: "STK", currency: "USD", quantity: 500, price: 600, localValue: 300_000, costBasisMoney: 250_000, fxRateToBase: 1 }
          ]
        },
        {
          accountId: "U222",
          currency: "USD",
          reportDate: "2026-12-24",
          reportedNav: 36_000,
          positions: [
            { ticker: "QQQ", name: "INVESCO QQQ TRUST SERIES 1", assetCategory: "STK", currency: "USD", quantity: 60, price: 600, localValue: 36_000, costBasisMoney: 30_000, fxRateToBase: 1 }
          ]
        }
      ]
    })
  });

  const qqqRows = cockpit.holdings.filter((h) => h.ticker === "QQQ");
  assert.equal(qqqRows.length, 1);
  assert.equal(qqqRows[0].quantity, 560);
  assert.equal(qqqRows[0].marketValueUsd, 336_000);
  assert.equal(qqqRows[0].accountCount, 2);
});

test("buildWealthCockpitPayload computes scale-invariant FIRE survival for targets beyond $2.98M / $90k", async () => {
  const { buildWealthCockpitPayload, writeUserWealthGoals } = await import("./portfolioGoalsRoutes.js");
  const { recordPortfolioUser } = await import("./userPortfolioStore.js");

  const user = { id: "user-fire-swr-1", email: "fireswr@example.com", name: "SWR User" };
  recordPortfolioUser(user);

  // $5M target / $250k spend => 5.0% SWR (~91.4% survival, NOT clamped to $2.98M/$90k = 98.4%!)
  writeUserWealthGoals(user, {
    targetRetirementNavUsd: 5_000_000,
    annualExpenseUsd: 250_000,
    quickStartInitialNavUsd: 1_000_000
  });
  const ckHighSwr = await buildWealthCockpitPayload({ user });
  assert.ok(
    ckHighSwr.completion.fireSurvivalAtTargetPct >= 89.5 &&
      ckHighSwr.completion.fireSurvivalAtTargetPct <= 93.0,
    `expected ~91.4% survival at 5.0% SWR, got ${ckHighSwr.completion.fireSurvivalAtTargetPct}`
  );

  // $3.55M target / $103k spend => 2.90% SWR (~98.6% survival)
  writeUserWealthGoals(user, {
    targetRetirementNavUsd: 3_550_000,
    annualExpenseUsd: 103_000
  });
  const ckUserTarget = await buildWealthCockpitPayload({ user });
  assert.ok(
    ckUserTarget.completion.fireSurvivalAtTargetPct >= 98.0 &&
      ckUserTarget.completion.fireSurvivalAtTargetPct <= 99.2,
    `expected ~98.6% survival at 2.90% SWR, got ${ckUserTarget.completion.fireSurvivalAtTargetPct}`
  );

  // Backward present-value retirement glidepath:
  // Target $3,585,714 in 14 yrs (M=13 future yrs) with $105k/yr time-weighted at 10% -> ~$256k required by year-end;
  // stopping deposits after 5 yrs (2026..2030, $0 from 2031) raises required year-end NAV immediately to ~$689k!
  writeUserWealthGoals(user, {
    quickStartInitialNavUsd: 538_000,
    annualDepositTargetUsd: 105_000,
    depositScheduleByYear: {},
    depositStopYear: null,
    targetRetirementNavUsd: 3_585_714,
    annualExpenseUsd: 107_500,
    age: 31,
    targetRetireAge: 45,
    expectedAnnualReturnPct: 10
  });
  const ckDef = await buildWealthCockpitPayload({ user });
  assert.equal(ckDef.completion.expectedAnnualReturnPct, 10);
  // Exact backward PV formula check: (T - sum_{k=1..13} 105k * sqrt(1.1) * 1.1^(13-k)) / 1.1^13
  const tw10 = Math.sqrt(1.1);
  let req10 = 3_585_714;
  for (let i = 0; i < 13; i += 1) req10 = (req10 - 105_000 * tw10) / 1.1;
  assert.equal(ckDef.completion.thisYearNavTargetUsd, Math.round(req10));
  assert.ok(ckDef.completion.thisYearNavTargetUsd >= 250_000 && ckDef.completion.thisYearNavTargetUsd <= 265_000);
  // Since current NAV ($538k) > required ($256k), requiredCagr must be strictly < expectedReturn (10%)!
  assert.ok(ckDef.completion.requiredCagrPct < 10.0);

  // Lower expected return (8%) raises required year-end NAV immediately (same retirement target needs more principal today)
  writeUserWealthGoals(user, { expectedAnnualReturnPct: 8 });
  const ck8 = await buildWealthCockpitPayload({ user });
  assert.equal(ck8.completion.expectedAnnualReturnPct, 8);
  assert.ok(ck8.completion.thisYearNavTargetUsd > ckDef.completion.thisYearNavTargetUsd + 150_000);

  // Stopping deposits after 5 yrs (2031 stop) at 10% raises required year-end NAV sharply (~$689k > $538k), and requiredCagr > 10%!
  writeUserWealthGoals(user, {
    expectedAnnualReturnPct: 10,
    depositStopYear: new Date().getUTCFullYear() + 5
  });
  const ckStop5 = await buildWealthCockpitPayload({
    user,
    loadPortfolioDashboard: async () => ({
      connection: { status: "linked" },
      analysisAccounts: [
        {
          accountId: "U_PARITY",
          currency: "USD",
          reportDate: "2026-12-25",
          reportedNav: 538_000,
          navHistory: [
            { date: "2025-12-31", nav: 370_322 },
            { date: "2026-12-25", nav: 538_000 }
          ],
          positions: [
            { ticker: "QQQ", name: "QQQ", assetCategory: "STK", currency: "USD", quantity: 800, price: 672.5, localValue: 538_000, fxRateToBase: 1 }
          ]
        }
      ]
    })
  });
  assert.ok(
    ckStop5.completion.thisYearNavTargetUsd >= 680_000 && ckStop5.completion.thisYearNavTargetUsd <= 700_000,
    `expected ~$689k required year-end NAV for 5y Coast-FIRE, got ${ckStop5.completion.thisYearNavTargetUsd}`
  );
  assert.ok(
    ckStop5.completion.requiredCagrPct > 10.0,
    `when NAV ($538k) < required ($689k), requiredCagr must exceed 10%, got ${ckStop5.completion.requiredCagrPct}`
  );
});

test("Weekly digest email template renders personalized Wealth Home, consolidated holdings, 3-pillar shield, and zero undefined/NaN", async () => {
  const { buildWeeklyDigestMarketSnapshot, renderWeeklyDigestHtml } = await import("./weeklyDigestService.js");
  const { buildWealthCockpitPayload, writeUserWealthGoals } = await import("./portfolioGoalsRoutes.js");
  const { recordPortfolioUser } = await import("./userPortfolioStore.js");

  const user = { id: "user-digest-1", email: "digest@example.com", name: "Digest User" };
  recordPortfolioUser(user);
  writeUserWealthGoals(user, {
    age: 31,
    targetRetireAge: 45,
    annualDepositTargetUsd: 105_000,
    targetRetirementNavUsd: 2_650_000,
    annualExpenseUsd: 82_500,
    expectedAnnualReturnPct: 10
  });
  const cockpit = await buildWealthCockpitPayload({
    user,
    loadPortfolioDashboard: async () => ({
      connection: { status: "linked" },
      analysisAccounts: [
        {
          accountId: "U1",
          currency: "USD",
          reportDate: "2026-12-24",
          reportedNav: 538_000,
          navHistory: [
            { date: "2025-12-31", nav: 370_000 },
            { date: "2026-12-24", nav: 538_000 }
          ],
          positions: [
            { ticker: "QQQ", name: "INVESCO QQQ TRUST", assetCategory: "STK", currency: "USD", quantity: 500, price: 680, localValue: 340_000, costBasisMoney: 260_000, fxRateToBase: 1 },
            { ticker: "GOOG", name: "ALPHABET INC", assetCategory: "STK", currency: "USD", quantity: 1000, price: 198, localValue: 198_000, costBasisMoney: 140_000, fxRateToBase: 1 }
          ]
        }
      ]
    })
  });

  const snapshot = await buildWeeklyDigestMarketSnapshot();
  const { renderWeeklyDigestBundle } = await import("./weeklyDigestService.js");
  const bundle = renderWeeklyDigestBundle({ snapshot, personalCockpit: cockpit, locale: "zh", chartMode: "cid" });
  const html = renderWeeklyDigestHtml({ snapshot, personalCockpit: cockpit, locale: "zh" });
  assert.ok(html.includes("我的家庭财富周报"), "must render personalized Wealth Home block");
  assert.ok(html.includes("本年 YTD 净资产走势"), "must embed YTD NAV & deposit bar chart section");
  assert.ok(html.includes("退休规划轨迹"), "must embed Retirement Glidepath & yearly deposit plan chart");
  assert.ok(html.includes("往期年度对账档案"), "must include annual reconciliation history table");
  assert.ok(html.includes("按预期 10%"), "must show custom expected return label");
  assert.ok(html.includes("合并持仓全景"), "must render consolidated holdings snapshot");
  assert.ok(html.includes("QQQ") && html.includes("GOOG"), "must include live tickers");
  assert.ok(html.includes("Plan D 三大危机支柱"), "must include 3-pillar crisis block");
  assert.equal(bundle.attachments.length, 2, "must attach both inline CID Retina PNG charts");
  assert.equal(bundle.attachments[0].content_id, "ytd_nav_chart");
  assert.equal(bundle.attachments[1].content_id, "plan_glidepath_chart");
  assert.ok(bundle.html.includes('src="cid:ytd_nav_chart"') && bundle.html.includes('src="cid:plan_glidepath_chart"'));
  assert.ok(!html.includes("NaN") && !html.includes("undefined"), "must never render NaN or undefined");
});

test("Variable yearly deposit schedule triggers early deleverage/shield warnings and historical reconciliation archives past years", async () => {
  const {
    buildWealthCockpitPayload,
    writeUserWealthGoals,
    upsertUserAnnualReconciliation,
    readUserAnnualReconciliation
  } = await import("./portfolioGoalsRoutes.js");
  const { recordPortfolioUser } = await import("./userPortfolioStore.js");

  const user = { id: "user-sched-rec-1", email: "schedrec@example.com", name: "Schedule User" };
  recordPortfolioUser(user);

  // User invests $105k this year (2026) and stops deposits in 2027 (Coast-FIRE cutoff!)
  writeUserWealthGoals(user, {
    age: 31,
    targetRetireAge: 45,
    annualDepositTargetUsd: 105_000,
    depositStopYear: 2027,
    depositScheduleByYear: { "2026": 105_000, "2027": 0, "2028": 0 },
    targetRetirementNavUsd: 3_585_714,
    annualExpenseUsd: 107_500,
    expectedAnnualReturnPct: 10
  });

  // Manually record 2024 historical reconciliation year
  upsertUserAnnualReconciliation(user, 2024, {
    startNavUsd: 210_000,
    endNavUsd: 315_000,
    plannedDepositUsd: 80_000,
    actualDepositUsd: 85_000,
    expectedReturnPct: 10,
    locked: true,
    note: "2024 超额完成入金"
  });

  const cockpit = await buildWealthCockpitPayload({
    user,
    loadPortfolioDashboard: async () => ({
      connection: { status: "linked" },
      analysisAccounts: [
        {
          accountId: "U_REC",
          currency: "USD",
          reportDate: "2026-12-25",
          reportedNav: 538_000,
          navHistory: [
            { date: "2025-01-02", nav: 315_000 },
            { date: "2025-12-31", nav: 370_322 },
            { date: "2026-12-25", nav: 538_000 }
          ],
          historyEvidence: {
            cashFlows: [
              { date: "2025-06-15", amount: 90_000 },
              { date: "2026-05-10", amount: 140_000 }
            ]
          },
          positions: [
            { ticker: "QQQ", name: "QQQ", assetCategory: "STK", currency: "USD", quantity: 800, price: 672.5, localValue: 538_000, fxRateToBase: 1 }
          ]
        }
      ]
    })
  });

  // 1. Forward lifecycle detects 2027 stop-deposit cliff -> urgent early deleverage & shield warning!
  assert.equal(cockpit.forwardLifecycle.hasCustomSchedule, true);
  assert.equal(cockpit.forwardLifecycle.firstStopYear, 2027);
  assert.equal(cockpit.forwardLifecycle.advisory.urgency, "urgent");
  assert.ok(cockpit.forwardLifecycle.scheduleRequiredCagrPct > 12.0, "stopping deposits after 1 yr must raise required CAGR");
  assert.equal(cockpit.completion.requiredCagrPct, cockpit.forwardLifecycle.scheduleRequiredCagrPct);
  assert.ok(
    cockpit.shieldSignal.detailZh.includes("CTA") && cockpit.leverageSignal.detailZh.includes("1.00x"),
    `expected proactive deleverage & shield advice, got lev=${cockpit.leverageSignal.detailZh} shd=${cockpit.shieldSignal.detailZh}`
  );

  // 2. Reconciliation merges 2024 (manual locked) + 2025 (auto-archived from IBKR!) + 2026 (live YTD)
  const years = cockpit.reconciliation.years.map((y) => y.year);
  assert.deepEqual(years, [2026, 2025, 2024]);
  const stored = readUserAnnualReconciliation(user);
  assert.ok(stored.years["2025"], "2025 IBKR history must be persisted so future rolling windows never lose it");
  assert.equal(stored.years["2025"].endNavUsd, 370322);
  assert.equal(stored.years["2024"].locked, true);
});
