import test from "node:test";
import assert from "node:assert/strict";
import fs from "node:fs";
import os from "node:os";
import path from "node:path";

const tmpRoot = fs.mkdtempSync(path.join(os.tmpdir(), "thesisforge-admin-growth-"));
process.env.USER_PORTFOLIO_DATA_DIR = path.join(tmpRoot, "portfolios");
process.env.PORTFOLIO_CREDENTIALS_KEY = "synthetic-admin-growth-console-key";
process.env.TELEMETRY_DB_PATH = path.join(tmpRoot, "retention-telemetry.sqlite");
process.env.DIGEST_DB_PATH = path.join(tmpRoot, "digest-subscribers.sqlite");

const {
  recordTelemetryEvent,
  summarizeBehaviorAnalytics,
  classifyTrafficSource,
  classifyDeviceType,
  resetTelemetryDbForTests
} = await import("./analytics/retentionTelemetry.js");
const {
  recordPortfolioUser,
  savePortfolioConnection,
  portfolioConnectionRevision,
  markPortfolioConnectionSync,
  writeUserPortfolioReport,
  brokerOwnerHash,
  closeUserPortfolioStores
} = await import("./userPortfolioStore.js");
const { writeUserWealthGoals } = await import("./portfolioGoalsRoutes.js");
const { upsertDigestSubscriber, resetDigestDbForTests } = await import("./digestSubscriptions.js");
const { buildAdminGrowthConsole } = await import("./analytics/adminGrowthConsole.js");

test("Admin growth console links UUID telemetry to user portfolios, computes returning users, feature stickiness & insights", () => {
  const userA = {
    id: "11111111-2222-3333-4444-555555555555",
    email: "alice@example.com",
    name: "Alice Investor",
    provider: "google",
    lastSignInAt: new Date().toISOString()
  };
  const userB = {
    id: "aaaaaaaa-bbbb-cccc-dddd-eeeeeeeeeeee",
    email: "bob@example.com",
    name: "Bob Planner",
    provider: "google",
    lastSignInAt: new Date().toISOString()
  };

  recordPortfolioUser(userA);
  recordPortfolioUser(userB);
  writeUserWealthGoals(userA, {
    age: 34,
    targetRetireAge: 46,
    annualDepositTargetUsd: 100000,
    targetRetirementNavUsd: 4000000,
    annualExpenseUsd: 90000,
    weeklyDigestEnabled: true
  });
  writeUserWealthGoals(userB, {
    age: 29,
    targetRetireAge: 50,
    annualDepositTargetUsd: 40000,
    targetRetirementNavUsd: 2500000,
    annualExpenseUsd: 70000
  });
  const todayStr = new Date().toISOString().slice(0, 10);
  savePortfolioConnection(userA, {
    provider: "ibkr_flex",
    accounts: [{ label: "IBKR Main", ibkrFlexToken: "DEMO_SEEDED_TOK", ibkrFlexQueryId: "123456" }]
  });
  markPortfolioConnectionSync(userA, { ok: true });
  const rev = portfolioConnectionRevision(userA);
  writeUserPortfolioReport(userA, {
    connection: { status: "linked" },
    source: { userScoped: true, mode: "multi_account_live", asOf: todayStr },
    accounts: [{ accountId: "U1001", label: "IBKR Main", nav: 620000 }],
    analysisAccounts: [
      {
        accountId: "U1001",
        reportDate: todayStr,
        reportedNav: 620000,
        positions: [
          { ticker: "QQQ", assetCategory: "STK", localValue: 450000, fxRateToBase: 1 },
          { ticker: "DBMF", assetCategory: "STK", localValue: 120000, fxRateToBase: 1 },
          { ticker: "NVDA", assetCategory: "STK", marketValueBase: 110000 },
          { ticker: "DIV.ACCRUAL", assetCategory: "ACCRUAL", localValue: 500, fxRateToBase: 1 }
        ]
      }
    ]
  }, { connectionRevision: rev });

  upsertDigestSubscriber({
    email: "reader@example.com",
    locale: "zh",
    watchedTickers: ["NVDA", "QQQ"],
    followedGurus: ["buffett"]
  });

  const today = new Date().toISOString().slice(0, 10);
  const dMinus1 = new Date(Date.now() - 86_400_000).toISOString().slice(0, 10);
  const dMinus2 = new Date(Date.now() - 2 * 86_400_000).toISOString().slice(0, 10);

  // Alice visits across 3 days (sending raw Supabase UUID — must auto-hash to match userA!)
  recordTelemetryEvent({ visitorId: "v-alice", userHash: userA.id, event: "page_view", tab: "wealth", source: "x", campaign: "x_cn_bio", device: "mobile", locale: "zh", day: dMinus2 });
  recordTelemetryEvent({ visitorId: "v-alice", userHash: userA.id, event: "ticker_lookup", tab: "smart_money", detail: "NVDA", source: "x", device: "mobile", locale: "zh", day: dMinus1 });
  recordTelemetryEvent({ visitorId: "v-alice", userHash: userA.id, event: "multiyear_schedule_open", tab: "plan", source: "x", device: "desktop", locale: "zh", day: today });
  recordTelemetryEvent({ visitorId: "v-alice", userHash: userA.id, event: "goal_saved", tab: "plan", source: "x", device: "desktop", locale: "zh", day: today });

  // Anonymous one-day bounce visitor from Search
  recordTelemetryEvent({ visitorId: "v-anon-1", event: "page_view", tab: "pulse", source: "search", device: "mobile", locale: "en", day: today });
  recordTelemetryEvent({ visitorId: "v-anon-1", event: "ticker_lookup", tab: "smart_money", detail: "NVDA", source: "search", device: "mobile", locale: "en", day: today });

  // Anonymous YouTube visitor with UTM campaign tag
  recordTelemetryEvent({ visitorId: "v-yt-1", event: "page_view", tab: "plan", source: "youtube", campaign: "yt_en_v1", device: "desktop", locale: "en", day: today });

  assert.equal(classifyTrafficSource("", "https://t.co/abc123"), "x");
  assert.equal(classifyTrafficSource("", "https://youtu.be/ctiolUhMP5s"), "youtube");
  assert.equal(classifyTrafficSource("", "https://www.youtube.com/watch?v=buH70oyjHlI"), "youtube");
  assert.equal(classifyTrafficSource("youtube", ""), "youtube");
  assert.equal(classifyTrafficSource("", "https://www.google.com/search?q=thesisforge"), "search");
  assert.equal(classifyDeviceType("", "Mozilla/5.0 (iPhone; CPU iPhone OS 18_0)"), "mobile");

  const beh = summarizeBehaviorAnalytics({ days: 7 });
  assert.equal(beh.returningSummary.totalActors, 3);
  assert.equal(beh.returningSummary.returningActors, 1);
  assert.equal(beh.returningSummary.returningRatePct, 33.3);
  assert.equal(beh.topTickers[0].symbol, "NVDA");
  assert.equal(beh.topTickers[0].uniqueUsers, 2);
  assert.ok(beh.channels.some((c) => c.key === "youtube" && c.visitors === 1));
  assert.ok(beh.campaigns.some((c) => c.key === "x_cn_bio" && c.visitors === 1));
  assert.ok(beh.campaigns.some((c) => c.key === "yt_en_v1" && c.visitors === 1));

  const aliceHash = brokerOwnerHash(userA);
  assert.equal(beh.perUserSummary[aliceHash].activeDays, 3);
  assert.equal(beh.perUserSummary[aliceHash].isReturning, true);
  assert.equal(beh.perUserSummary[aliceHash].campaign, "x_cn_bio");

  const consoleData = buildAdminGrowthConsole({ days: 30 });
  assert.equal(consoleData.ok, true);
  assert.equal(consoleData.overview.registeredUsers, 2);
  assert.equal(consoleData.overview.goalConfigured, 2);
  assert.equal(consoleData.digest.active, 1);
  assert.ok(consoleData.insights.length >= 2);
  assert.ok(consoleData.aggregateHoldings.some((h) => h.ticker === "QQQ"));
  assert.ok(consoleData.acquisition.campaigns.some((c) => c.key === "x_cn_bio"));
  assert.ok(consoleData.acquisition.campaigns.some((c) => c.key === "yt_en_v1"));

  const aliceRow = consoleData.users.find((u) => u.email === "alice@example.com");
  assert.ok(aliceRow);
  assert.equal(aliceRow.behavior.activeDays, 3);
  assert.equal(aliceRow.behavior.campaign, "x_cn_bio");
  assert.equal(aliceRow.navUsd, 620000);
  assert.equal(aliceRow.goals.targetRetirementNavUsd, 4000000);
  assert.ok(aliceRow.topHoldings.some((h) => h.ticker === "DBMF"));

  resetTelemetryDbForTests();
  resetDigestDbForTests();
  closeUserPortfolioStores();
  fs.rmSync(tmpRoot, { recursive: true, force: true });
});
