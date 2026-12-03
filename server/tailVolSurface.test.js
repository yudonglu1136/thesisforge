import test from 'node:test';
import assert from 'node:assert/strict';
import express from 'express';
import {
  TAIL_SURFACE_SYMBOLS,
  TAIL_SURFACE_VERSION,
  normCdf,
  bsmPutPrice,
  bsmPutGreeks,
  solvePutImpliedVol,
  parseOccOptionSymbol,
  getStandardMonthlyExpiryDay,
  isStandardMonthlyExpiry,
  computeDteCalendarDays,
  scorePutContract,
  analyzeSymbolOptionChain,
  buildOverallTop3,
  clearTailVolSurfaceCache,
  getRawSymbolOptionChain,
  loadTailVolSurfaceLive,
} from './tailVolSurface.js';
import { registerInvestmentRoutes } from './investmentRoutes.js';

function makeSyntheticChain({
  symbol,
  occRoot,
  spot,
  atmIv = 0.2,
  skewSlope = 0.45,
  spreadRatio = 0.02,
  oiBase = 800,
  expiries = ['2027-03-19', '2027-04-16', '2027-05-21'],
  includeWeeklies = true,
  refDate = '2026-12-03',
  r = 0.04,
  q = 0.01,
}) {
  const options = [];
  const allExps = includeWeeklies
    ? [...expiries, '2027-03-26', '2027-04-30', '2027-04-02']
    : [...expiries];

  // Add non-standard binary root to verify strict root filtering
  options.push({
    option: `B1${occRoot}270416P00560000`,
    bid: 5.0,
    ask: 5.1,
    iv: 0.25,
    delta: -0.15,
    open_interest: 99999,
    volume: 1000,
  });

  for (const exp of allExps) {
    const yy = exp.slice(2, 4);
    const mm = exp.slice(5, 7);
    const dd = exp.slice(8, 10);
    const dte = computeDteCalendarDays(exp, refDate);
    const t = Math.max(1, dte) / 365;

    // Strikes from -22% OTM to ATM in $5 increments
    const kMin = Math.floor((spot * 0.78) / 5) * 5;
    const kMax = Math.ceil((spot * 1.02) / 5) * 5;
    for (let k = kMin; k <= kMax; k += 5) {
      const otm = k / spot - 1;
      const termAdj = dte < 110 ? 0.012 : dte > 155 ? -0.008 : 0;
      const iv = Math.max(0.08, atmIv + termAdj + Math.max(0, -otm) * skewSlope);
      const mid = bsmPutPrice(spot, k, t, r, q, iv);
      if (mid < 0.15) continue;
      const half = Math.max(0.02, (mid * spreadRatio) / 2);
      const bid = Math.round(Math.max(0.01, mid - half) * 100) / 100;
      const ask = Math.round((mid + half) * 100) / 100;
      const g = bsmPutGreeks(spot, k, t, r, q, iv);
      const kStr = String(Math.round(k * 1000)).padStart(8, '0');
      options.push({
        option: `${occRoot}${yy}${mm}${dd}P${kStr}`,
        bid,
        ask,
        last_trade_price: Math.round(mid * 100) / 100,
        iv: Math.round(iv * 10000) / 10000,
        delta: Math.round(g.delta * 10000) / 10000,
        gamma: Math.round(g.gamma * 10000) / 10000,
        vega: Math.round(g.vega * 10000) / 10000,
        theta: Math.round(g.theta * 10000) / 10000,
        open_interest: exp === '2027-04-16' ? oiBase : Math.round(oiBase * 1.4),
        volume: 120,
      });
    }
  }
  return {
    timestamp: `${refDate} 15:45:00`,
    symbol,
    data: {
      symbol,
      current_price: spot,
      close: spot,
      prev_day_close: spot * 0.998,
      iv30: atmIv * 100,
      options,
    },
  };
}

test('parseOccOptionSymbol parses valid standard symbols and rejects binary/adjusted prefixes', () => {
  const qqq = parseOccOptionSymbol('QQQ270319P00560000', 'QQQ');
  assert.deepEqual(qqq, {
    optionSymbol: 'QQQ270319P00560000',
    root: 'QQQ',
    expiry: '2027-03-19',
    type: 'P',
    strike: 560,
  });

  const xsp = parseOccOptionSymbol('XSP270416P00645500', 'XSP');
  assert.equal(xsp.strike, 645.5);
  assert.equal(xsp.expiry, '2027-04-16');

  // Reject CBOE B1 binary prefix when expecting QQQ/SPY
  assert.equal(parseOccOptionSymbol('B1QQQ261204C00610000', 'QQQ'), null);
  assert.equal(parseOccOptionSymbol('B1SPY261204P00695000', 'SPY'), null);
  // Reject invalid calendar dates
  assert.equal(parseOccOptionSymbol('QQQ270230P00500000', 'QQQ'), null);
  assert.equal(parseOccOptionSymbol('NOT_AN_OCC_SYMBOL', 'QQQ'), null);
});

test('isStandardMonthlyExpiry accepts 3rd Fridays and holiday-shifted Thursdays while rejecting weeklies', () => {
  // Standard 3rd Fridays
  assert.equal(isStandardMonthlyExpiry('2027-02-19'), true);
  assert.equal(isStandardMonthlyExpiry('2027-03-19'), true);
  assert.equal(isStandardMonthlyExpiry('2027-04-16'), true);
  assert.equal(isStandardMonthlyExpiry('2027-05-21'), true);
  assert.equal(isStandardMonthlyExpiry('2026-12-18'), true);

  // Holiday shifts: Good Friday 2025-04-18 -> shifts to Thu 2025-04-17
  assert.equal(getStandardMonthlyExpiryDay(2025, 4), 17);
  assert.equal(isStandardMonthlyExpiry('2025-04-17'), true);
  assert.equal(isStandardMonthlyExpiry('2025-04-18'), false);

  // Holiday shift: Juneteenth observed Fri 2027-06-18 (June 19 is Sat) -> shifts to Thu 2027-06-17
  assert.equal(getStandardMonthlyExpiryDay(2027, 6), 17);
  assert.equal(isStandardMonthlyExpiry('2027-06-17'), true);
  assert.equal(isStandardMonthlyExpiry('2027-06-18'), false);

  // Reject normal Thursdays & weekly/EOM expiries
  assert.equal(isStandardMonthlyExpiry('2026-12-17'), false);
  assert.equal(isStandardMonthlyExpiry('2027-02-26'), false);
  assert.equal(isStandardMonthlyExpiry('2027-03-31'), false);
  assert.equal(isStandardMonthlyExpiry('2027-04-30'), false);
  assert.equal(isStandardMonthlyExpiry('2027-05-28'), false);
});

test('Black-Scholes Put pricing, implied vol inversion, 50D salvage, and crash shock math are exact', () => {
  assert.ok(Math.abs(normCdf(0) - 0.5) < 1e-6);
  assert.ok(Math.abs(normCdf(1.96) - 0.975) < 5e-4);

  const S = 660;
  const K = 561; // -15% OTM
  const T = 125 / 365;
  const r = 0.04;
  const q = 0.006;
  const sig = 0.30;

  const px = bsmPutPrice(S, K, T, r, q, sig);
  assert.ok(px > 7 && px < 12, `Expected OTM put price in (7, 12), got ${px}`);

  const solvedIv = solvePutImpliedVol(px, S, K, T, r, q);
  assert.ok(Math.abs(solvedIv - sig) < 1e-4, `Expected IV ~0.30, got ${solvedIv}`);

  const scoredSpy = scorePutContract(
    {
      optionSymbol: 'SPY270416P00625000',
      symbol: 'SPY',
      expiry: '2027-04-16',
      dte: 134,
      strike: 625,
      bid: 6.26,
      ask: 6.37,
      iv: 0.253,
      openInterest: 500,
      volume: 40,
    },
    { spot: 736.23, atmIv: 0.168, effrPct: 4.0, dividendYield: 0.0125, qqqBeta: 0.8 },
  );

  // IBKR limit = round(6.315 + 0.15 * 0.055, 2) = 6.32
  assert.equal(scoredSpy.mid, 6.32);
  assert.equal(scoredSpy.ibkrLimitPrice, 6.32);
  assert.equal(scoredSpy.liquidityTier, 'tight');
  assert.ok(scoredSpy.skewPremiumPts > 8.0 && scoredSpy.skewPremiumPts < 9.0);
  // 50-day salvage at 134D -> 84D should be ~45%-55%
  assert.ok(scoredSpy.expected50dSalvagePct > 40 && scoredSpy.expected50dSalvagePct < 60);
  // Own -25% crash > Beta-adjusted -20% crash > 10x
  assert.ok(scoredSpy.crashScenarioMultiple > scoredSpy.betaAdjustedCrashMultiple);
  assert.ok(scoredSpy.betaAdjustedCrashMultiple > 11);
  assert.equal(scoredSpy.betaAdjustedSpotShockPct, -20);
  assert.ok(scoredSpy.convexityScore >= 60 && scoredSpy.convexityScore <= 95);
});

test('analyzeSymbolOptionChain rejects non-monthlies, deduplicates grid strikes, and buildOverallTop3 compares cross-symbol', () => {
  const qqqPayload = makeSyntheticChain({
    symbol: 'QQQ',
    occRoot: 'QQQ',
    spot: 660,
    atmIv: 0.24,
    spreadRatio: 0.025,
    oiBase: 1200,
  });
  const spyPayload = makeSyntheticChain({
    symbol: 'SPY',
    occRoot: 'SPY',
    spot: 735,
    atmIv: 0.165,
    spreadRatio: 0.014,
    oiBase: 3000,
  });
  const xspPayload = makeSyntheticChain({
    symbol: 'XSP',
    occRoot: 'XSP',
    spot: 735,
    atmIv: 0.165,
    spreadRatio: 0.035,
    oiBase: 900,
  });

  const qqq = analyzeSymbolOptionChain(
    { ...qqqPayload.data, spot: 660, quoteTimestamp: qqqPayload.timestamp },
    TAIL_SURFACE_SYMBOLS.QQQ,
    { effrPct: 4.0, refDateIso: '2026-12-03' },
  );
  const spy = analyzeSymbolOptionChain(
    { ...spyPayload.data, spot: 735, quoteTimestamp: spyPayload.timestamp },
    TAIL_SURFACE_SYMBOLS.SPY,
    { effrPct: 4.0, refDateIso: '2026-12-03' },
  );
  const xsp = analyzeSymbolOptionChain(
    { ...xspPayload.data, spot: 735, quoteTimestamp: xspPayload.timestamp },
    TAIL_SURFACE_SYMBOLS.XSP,
    { effrPct: 4.0, refDateIso: '2026-12-03' },
  );

  assert.equal(qqq.status, 'ok');
  assert.ok(qqq.stats.rejectedNonMonthly > 0, 'Should reject weekly/EOM expiries');
  assert.equal(qqq.stats.rejectedNonStandardRoot, 1, 'Should reject B1QQQ binary root');
  assert.ok(qqq.topContracts.every(c => isStandardMonthlyExpiry(c.expiry)));
  assert.ok(qqq.topContracts.every(c => c.dte >= 90 && c.dte <= 165));

  // Verify every surfaceGrid row has strictly distinct strikes across available buckets
  for (const row of spy.surfaceGrid.rows) {
    const strikes = row.cells.filter(c => c.available).map(c => c.strike);
    assert.equal(new Set(strikes).size, strikes.length, 'Grid row must not duplicate strikes');
  }

  // Cheaper SPY IV (16.5% vs QQQ 24%) should make SPY outrank QQQ even after 0.80 beta adjustment
  assert.ok(spy.topContracts[0].convexityScore > qqq.topContracts[0].convexityScore);

  const top3 = buildOverallTop3({ QQQ: qqq, SPY: spy, XSP: xsp });
  assert.equal(top3.length, 3);
  assert.deepEqual(
    top3.map(c => c.rank),
    [1, 2, 3],
  );
  assert.equal(top3[0].symbol, 'SPY');
  assert.ok(top3.some(c => c.symbol === 'XSP' && c.section1256 === true));
  assert.ok(top3.some(c => c.symbol === 'QQQ'));
});

test('10-min cache deduplicates in-flight calls and falls back cleanly to stale cache or degraded mode without throwing 500', async () => {
  clearTailVolSurfaceCache();
  let fetchCount = 0;
  const qqqJson = makeSyntheticChain({ symbol: 'QQQ', occRoot: 'QQQ', spot: 660 });
  const mockFetchOk = async () => {
    fetchCount += 1;
    await new Promise(r => setTimeout(r, 15));
    return { ok: true, status: 200, json: async () => qqqJson };
  };

  // Concurrent burst -> single upstream fetch (in-flight deduplication)
  const [a, b] = await Promise.all([
    getRawSymbolOptionChain('QQQ', { fetchImpl: mockFetchOk }),
    getRawSymbolOptionChain('QQQ', { fetchImpl: mockFetchOk }),
  ]);
  assert.equal(fetchCount, 1);
  assert.equal(a.spot, 660);
  assert.equal(b.spot, 660);

  // Subsequent warm call hits 10-min cache
  const c = await getRawSymbolOptionChain('QQQ', { fetchImpl: mockFetchOk });
  assert.equal(fetchCount, 1);
  assert.equal(c.cacheHit, true);

  // After TTL expires, upstream failure returns last-good cache marked stale: true
  const mockFetchFail = async () => {
    throw new Error('upstream_down');
  };
  const staleRes = await getRawSymbolOptionChain('QQQ', {
    fetchImpl: mockFetchFail,
    nowMs: Date.now() + 20 * 60 * 1000,
  });
  assert.equal(staleRes.stale, true);
  assert.equal(staleRes.spot, 660);

  // Cold-start complete outage returns graceful degraded payload (never throws)
  clearTailVolSurfaceCache();
  const degraded = await loadTailVolSurfaceLive({
    symbols: ['QQQ'],
    fetchImpl: mockFetchFail,
    marketFeedLoader: () => null,
  });
  assert.equal(degraded.version, TAIL_SURFACE_VERSION);
  assert.equal(degraded.status, 'degraded');
  assert.equal(degraded.stale, true);
  assert.deepEqual(degraded.overallTop3, []);
});

test('Express routes /api/investment/tail-surface and /api/discover/tail-surface enforce auth and serve HTTP 200 JSON', async t => {
  clearTailVolSurfaceCache();
  const app = express();
  app.use((req, _res, next) => {
    if (req.headers.authorization === 'Bearer valid-user') {
      req.user = { id: 'user-123' };
    }
    next();
  });

  // Prime cache with synthetic chains so route test is fast & offline-deterministic
  const mockChains = {
    QQQ: makeSyntheticChain({ symbol: 'QQQ', occRoot: 'QQQ', spot: 660, atmIv: 0.23 }),
    SPY: makeSyntheticChain({ symbol: 'SPY', occRoot: 'SPY', spot: 735, atmIv: 0.16 }),
    XSP: makeSyntheticChain({ symbol: 'XSP', occRoot: 'XSP', spot: 738, atmIv: 0.16 }),
  };
  const mockFetch = async url => {
    const key = url.includes('_XSP') ? 'XSP' : url.includes('SPY') ? 'SPY' : 'QQQ';
    return { ok: true, status: 200, json: async () => mockChains[key] };
  };
  await Promise.all([
    getRawSymbolOptionChain('QQQ', { fetchImpl: mockFetch }),
    getRawSymbolOptionChain('SPY', { fetchImpl: mockFetch }),
    getRawSymbolOptionChain('XSP', { fetchImpl: mockFetch }),
  ]);

  registerInvestmentRoutes(app, {
    date: () => '2026-12-03',
    source: { canonicalMarket: false },
  });

  const server = await new Promise(resolve => {
    const s = app.listen(0, '127.0.0.1', () => resolve(s));
  });
  t.after(() => server.close());
  const { port } = server.address();

  const unauth1 = await fetch(`http://127.0.0.1:${port}/api/investment/tail-surface`);
  assert.equal(unauth1.status, 401);

  const unauth2 = await fetch(`http://127.0.0.1:${port}/api/discover/tail-surface`);
  assert.equal(unauth2.status, 401);

  const ok1 = await fetch(`http://127.0.0.1:${port}/api/investment/tail-surface`, {
    headers: { Authorization: 'Bearer valid-user' },
  });
  assert.equal(ok1.status, 200);
  const body1 = await ok1.json();
  assert.equal(body1.version, TAIL_SURFACE_VERSION);
  assert.equal(body1.status, 'ok');
  assert.equal(body1.overallTop3.length, 3);
  assert.ok(body1.perSymbol.QQQ && body1.perSymbol.SPY && body1.perSymbol.XSP);

  const ok2 = await fetch(`http://127.0.0.1:${port}/api/discover/tail-surface?symbols=QQQ`, {
    headers: { Authorization: 'Bearer valid-user' },
  });
  assert.equal(ok2.status, 200);
  const body2 = await ok2.json();
  assert.deepEqual(body2.symbols, ['QQQ']);
});
