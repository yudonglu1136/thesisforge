import test from 'node:test';
import assert from 'node:assert/strict';
import express from 'express';
import {
  TAIL_SURFACE_SYMBOLS,
  TAIL_SURFACE_VERSION,
  TAIL_SURFACE_MODES,
  normCdf,
  bsmPutPrice,
  bsmPutGreeks,
  solvePutImpliedVol,
  parseOccOptionSymbol,
  getStandardMonthlyExpiryDay,
  isStandardMonthlyExpiry,
  computeDteCalendarDays,
  computeUncappedEfficiencyPts,
  computeV2ModeScore,
  scorePutContract,
  analyzeSymbolOptionChain,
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
  spreadRatio = 0.025,
  oiBase = 900,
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

    const kMin = Math.floor((spot * 0.78) / 5) * 5;
    const kMax = Math.ceil((spot * 1.02) / 5) * 5;
    for (let k = kMin; k <= kMax; k += 5) {
      const otm = k / spot - 1;
      const termAdj = dte < 115 ? 0.012 : dte > 155 ? -0.008 : 0;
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

  assert.equal(parseOccOptionSymbol('B1QQQ261204C00610000', 'QQQ'), null);
  assert.equal(parseOccOptionSymbol('B1SPY261204P00695000', 'SPY'), null);
  assert.equal(parseOccOptionSymbol('QQQ270230P00500000', 'QQQ'), null);
  assert.equal(parseOccOptionSymbol('NOT_AN_OCC_SYMBOL', 'QQQ'), null);
});

test('isStandardMonthlyExpiry accepts 3rd Fridays and holiday-shifted Thursdays while rejecting weeklies', () => {
  assert.equal(isStandardMonthlyExpiry('2027-02-19'), true);
  assert.equal(isStandardMonthlyExpiry('2027-03-19'), true);
  assert.equal(isStandardMonthlyExpiry('2027-04-16'), true);
  assert.equal(isStandardMonthlyExpiry('2027-05-21'), true);
  assert.equal(isStandardMonthlyExpiry('2026-12-18'), true);

  assert.equal(getStandardMonthlyExpiryDay(2025, 4), 17);
  assert.equal(isStandardMonthlyExpiry('2025-04-17'), true);
  assert.equal(isStandardMonthlyExpiry('2025-04-18'), false);

  assert.equal(getStandardMonthlyExpiryDay(2027, 6), 17);
  assert.equal(isStandardMonthlyExpiry('2027-06-17'), true);
  assert.equal(isStandardMonthlyExpiry('2027-06-18'), false);

  assert.equal(isStandardMonthlyExpiry('2026-12-17'), false);
  assert.equal(isStandardMonthlyExpiry('2027-02-26'), false);
  assert.equal(isStandardMonthlyExpiry('2027-03-31'), false);
  assert.equal(isStandardMonthlyExpiry('2027-04-30'), false);
  assert.equal(isStandardMonthlyExpiry('2027-05-28'), false);
});

test('V2 uncapped log-efficiency NEVER saturates at efficiency 40 vs 80 vs 150 (strictly ascending)', () => {
  const e40 = computeUncappedEfficiencyPts(40, 70);
  const e80 = computeUncappedEfficiencyPts(80, 70);
  const e150 = computeUncappedEfficiencyPts(150, 70);
  assert.ok(e40 < e80, `Expected e40 (${e40}) < e80 (${e80})`);
  assert.ok(e80 < e150, `Expected e80 (${e80}) < e150 (${e150})`);
  assert.ok(e150 < 70, 'Must stay smoothly bounded below maxPts while strictly ascending');

  const base = { spreadPctDec: 0.03, openInterest: 1000, dte: 134, otmPctDec: -0.16, skewPremiumPts: 7.5 };
  const s40 = computeV2ModeScore({ ...base, ownRawEfficiency: 40 }, 'three_pillar');
  const s80 = computeV2ModeScore({ ...base, ownRawEfficiency: 80 }, 'three_pillar');
  const s150 = computeV2ModeScore({ ...base, ownRawEfficiency: 150 }, 'three_pillar');
  assert.ok(s40.scoreRaw < s80.scoreRaw && s80.scoreRaw < s150.scoreRaw);
  assert.ok(s40.score < s80.score && s80.score < s150.score, 'Rounded 1-dec V2 scores must also differentiate 40 vs 80 vs 150');

  const ao40 = computeV2ModeScore({ ...base, ownRawEfficiency: 40 }, 'always_on');
  const ao80 = computeV2ModeScore({ ...base, ownRawEfficiency: 80 }, 'always_on');
  const ao150 = computeV2ModeScore({ ...base, ownRawEfficiency: 150 }, 'always_on');
  assert.ok(ao40.scoreRaw < ao80.scoreRaw && ao80.scoreRaw < ao150.scoreRaw);
});

test('Black-Scholes Put pricing, implied vol inversion, 50D salvage, and own-underlying beta=1.0 shock are exact', () => {
  assert.ok(Math.abs(normCdf(0) - 0.5) < 1e-6);
  assert.ok(Math.abs(normCdf(1.96) - 0.975) < 5e-4);

  const S = 660;
  const K = 561;
  const T = 125 / 365;
  const r = 0.04;
  const q = 0.006;
  const sig = 0.30;

  const px = bsmPutPrice(S, K, T, r, q, sig);
  assert.ok(px > 7 && px < 12, `Expected OTM put price in (7, 12), got ${px}`);

  const solvedIv = solvePutImpliedVol(px, S, K, T, r, q);
  assert.ok(Math.abs(solvedIv - sig) < 1e-4, `Expected IV approx 0.30, got ${solvedIv}`);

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
    { spot: 736.23, atmIv: 0.168, effrPct: 4.0, dividendYield: 0.0125, mode: 'three_pillar' },
  );

  assert.equal(scoredSpy.mid, 6.32);
  assert.equal(scoredSpy.ibkrLimitPrice, 6.32);
  assert.equal(scoredSpy.liquidityTier, 'tight');
  assert.equal(scoredSpy.passesSpreadGuard6Pct, true);
  // Pure own-underlying -25% shock (beta = 1.0, ZERO 0.80 cross-beta distortion!)
  assert.equal(scoredSpy.betaAdjustedSpotShockPct, -25);
  assert.equal(scoredSpy.betaAdjustedCrashMultiple, scoredSpy.crashScenarioMultiple);
  assert.ok(scoredSpy.crashScenarioMultiple > 15);
  assert.ok(scoredSpy.ownRawEfficiency > 28);
  assert.ok(scoredSpy.v2Score >= 55 && scoredSpy.v2Score <= 95);
});

test('Dual V2 modes select distinct DTE/OTM sweet spots and strictly isolate per-underlying chains', () => {
  const refDate = '2026-12-03';
  // Include 2027-04-16 (134D) and 2027-05-01-like 150D monthly (use 2027-04-16=134D and 2027-05-21=169D)
  const qqqPayload = makeSyntheticChain({
    symbol: 'QQQ',
    occRoot: 'QQQ',
    spot: 660,
    atmIv: 0.23,
    spreadRatio: 0.03,
    oiBase: 1400,
    expiries: ['2027-03-19', '2027-04-16', '2027-05-21'],
    refDate,
  });
  const spyPayload = makeSyntheticChain({
    symbol: 'SPY',
    occRoot: 'SPY',
    spot: 735,
    atmIv: 0.165,
    spreadRatio: 0.018,
    oiBase: 3000,
    expiries: ['2027-03-19', '2027-04-16', '2027-05-21'],
    refDate,
  });
  const xspPayload = makeSyntheticChain({
    symbol: 'XSP',
    occRoot: 'XSP',
    spot: 738,
    atmIv: 0.164,
    spreadRatio: 0.035,
    oiBase: 1100,
    expiries: ['2027-03-19', '2027-04-16', '2027-05-21'],
    refDate,
  });

  const qqq3p = analyzeSymbolOptionChain(
    { ...qqqPayload.data, spot: 660, quoteTimestamp: qqqPayload.timestamp },
    TAIL_SURFACE_SYMBOLS.QQQ,
    { effrPct: 4.0, refDateIso: refDate, mode: 'three_pillar' },
  );
  const qqqAo = analyzeSymbolOptionChain(
    { ...qqqPayload.data, spot: 660, quoteTimestamp: qqqPayload.timestamp },
    TAIL_SURFACE_SYMBOLS.QQQ,
    { effrPct: 4.0, refDateIso: refDate, mode: 'always_on' },
  );
  const spy3p = analyzeSymbolOptionChain(
    { ...spyPayload.data, spot: 735, quoteTimestamp: spyPayload.timestamp },
    TAIL_SURFACE_SYMBOLS.SPY,
    { effrPct: 4.0, refDateIso: refDate, mode: 'three_pillar' },
  );
  const xspAo = analyzeSymbolOptionChain(
    { ...xspPayload.data, spot: 738, quoteTimestamp: xspPayload.timestamp },
    TAIL_SURFACE_SYMBOLS.XSP,
    { effrPct: 4.0, refDateIso: refDate, mode: 'always_on' },
  );

  // Strict per-underlying isolation & non-monthly / B1 root rejection
  assert.equal(qqq3p.status, 'ok');
  assert.ok(qqq3p.stats.rejectedNonMonthly > 0);
  assert.equal(qqq3p.stats.rejectedNonStandardRoot, 1);
  assert.ok(qqq3p.topContracts.every(c => c.symbol === 'QQQ' && isStandardMonthlyExpiry(c.expiry)));
  assert.ok(spy3p.topContracts.every(c => c.symbol === 'SPY'));
  assert.ok(xspAo.topContracts.every(c => c.symbol === 'XSP' && c.section1256 === true));

  // Three-Pillar strictly locks inside 120-155 DTE x -15%..-18.6% OTM (no shallow -12% drift!)
  assert.ok(qqq3p.topContracts[0].dte >= 120 && qqq3p.topContracts[0].dte <= 155);
  assert.ok(qqq3p.topContracts[0].otmPct <= -14.4 && qqq3p.topContracts[0].otmPct >= -18.6);

  // Always-On favors longer tenor (150D anchor -> 169D over 134D when 169D is closer to 150D with -18% anchor)
  assert.ok(qqqAo.topContracts[0].dte >= qqq3p.topContracts[0].dte);
  assert.ok(qqqAo.topContracts[0].otmPct <= -16.0 && qqqAo.topContracts[0].otmPct >= -19.5);
  assert.ok(xspAo.topContracts[0].dte >= 134 && xspAo.topContracts[0].otmPct <= -16.0);

  // Grid deduplication check
  for (const row of spy3p.surfaceGrid.rows) {
    const strikes = row.cells.filter(c => c.available).map(c => c.strike);
    assert.equal(new Set(strikes).size, strikes.length);
  }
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

  const [a, b] = await Promise.all([
    getRawSymbolOptionChain('QQQ', { fetchImpl: mockFetchOk }),
    getRawSymbolOptionChain('QQQ', { fetchImpl: mockFetchOk }),
  ]);
  assert.equal(fetchCount, 1);
  assert.equal(a.spot, 660);
  assert.equal(b.spot, 660);

  const c = await getRawSymbolOptionChain('QQQ', { fetchImpl: mockFetchOk });
  assert.equal(fetchCount, 1);
  assert.equal(c.cacheHit, true);

  const mockFetchFail = async () => {
    throw new Error('upstream_down');
  };
  const staleRes = await getRawSymbolOptionChain('QQQ', {
    fetchImpl: mockFetchFail,
    nowMs: Date.now() + 20 * 60 * 1000,
  });
  assert.equal(staleRes.stale, true);
  assert.equal(staleRes.spot, 660);

  clearTailVolSurfaceCache();
  const degraded = await loadTailVolSurfaceLive({
    symbols: ['QQQ'],
    fetchImpl: mockFetchFail,
    marketFeedLoader: () => null,
  });
  assert.equal(degraded.version, TAIL_SURFACE_VERSION);
  assert.equal(degraded.status, 'degraded');
  assert.equal(degraded.stale, true);
  assert.equal(degraded.crossUnderlyingRankingDisabled, true);
});

test('Express routes /api/investment/tail-surface and /api/discover/tail-surface serve BOTH V2 modes with auth and zero banned chars', async t => {
  clearTailVolSurfaceCache();
  const app = express();
  app.use((req, _res, next) => {
    if (req.headers.authorization === 'Bearer valid-user') {
      req.user = { id: 'user-123' };
    }
    next();
  });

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
  assert.equal(body1.mode, 'three_pillar');
  assert.deepEqual(body1.supportedModes, [...TAIL_SURFACE_MODES]);
  assert.equal(body1.crossUnderlyingRankingDisabled, true);
  assert.ok(body1.modes.threePillar && body1.modes.alwaysOn);
  assert.ok(body1.byUnderlying.QQQ && body1.byUnderlying.SPY && body1.byUnderlying.XSP);
  assert.ok(body1.byUnderlying.QQQ.topContracts.every(c => c.symbol === 'QQQ'));
  assert.ok(body1.byUnderlying.SPY.topContracts.every(c => c.symbol === 'SPY'));
  assert.ok(body1.byUnderlying.XSP.topContracts.every(c => c.symbol === 'XSP'));

  // Zero ASCII tilde, zero FactOS, zero Plan D
  const rawJson = JSON.stringify(body1);
  assert.equal(rawJson.includes(String.fromCharCode(126)), false, 'ASCII 126 must never appear');
  assert.equal(rawJson.includes('FactOS'), false);
  assert.equal(rawJson.includes('Plan D'), false);

  const ok2 = await fetch(`http://127.0.0.1:${port}/api/discover/tail-surface?mode=always_on&symbols=QQQ`, {
    headers: { Authorization: 'Bearer valid-user' },
  });
  assert.equal(ok2.status, 200);
  const body2 = await ok2.json();
  assert.equal(body2.mode, 'always_on');
  assert.deepEqual(body2.symbols, ['QQQ']);
});

test('QQQ static -15% OTM monthly ladder exposes >=125DTE expiries, 1-Put/1-Lot %, -15% Skew, VIX term structure & 11Y OPRA benchmarks', async () => {
  clearTailVolSurfaceCache();
  const refDate = '2026-12-03';
  const qqqPayload = makeSyntheticChain({
    symbol: 'QQQ',
    occRoot: 'QQQ',
    spot: 670,
    atmIv: 0.24,
    spreadRatio: 0.025,
    oiBase: 1500,
    expiries: ['2027-03-19', '2027-04-16', '2027-05-21', '2027-06-17', '2027-09-17', '2027-12-17'],
    refDate,
  });

  const res = await loadTailVolSurfaceLive({
    symbols: ['QQQ'],
    fetchImpl: async () => ({ ok: true, status: 200, json: async () => qqqPayload }),
    marketFeedLoader: async () => ({
      effr: { '2026-12-03': 3.88 },
      yahoo: {
        VIX9D: new Map([['2026-12-03', { close: 18.25 }]]),
        VIX: new Map([['2026-12-03', { close: 18.7 }]]),
        VIX3M: new Map([['2026-12-03', { close: 20.56 }]]),
        VIX6M: new Map([['2026-12-03', { close: 22.14 }]]),
        VXN: new Map([['2026-12-03', { close: 26.5 }]]),
      },
    }),
    refDateIso: refDate,
  });

  assert.equal(res.status, 'ok');
  assert.equal(res.vixTermStructure.vix9d, 18.25);
  assert.equal(res.vixTermStructure.vix, 18.7);
  assert.equal(res.vixTermStructure.vix3m, 20.56);
  assert.equal(res.vixTermStructure.vix6m, 22.14);
  assert.equal(res.vixTermStructure.vxn, 26.5);
  assert.equal(res.vixTermStructure.regime, 'contango');
  assert.ok(res.vixTermStructure.vixToVix3m > 0.9 && res.vixTermStructure.vixToVix3m < 0.92);
  assert.equal(res.historicalBenchmarks.p125LotPct.p50, 1.02);
  assert.equal(res.historicalBenchmarks.skew15Ratio.p50, 1.34);

  const ladder = res.byUnderlying.QQQ.static15OtmLadder;
  assert.equal(ladder.length, 6);
  assert.equal(ladder[0].expiry, '2027-03-19');
  assert.equal(ladder[0].isSlowBear90, true);
  assert.equal(ladder[1].expiry, '2027-04-16');
  assert.equal(ladder[1].isFirstGe125, true);
  assert.ok(ladder.filter(r => r.dte >= 125).length === 5);
  assert.equal(ladder[ladder.length - 1].expiry, '2027-12-17');
  for (const row of ladder) {
    assert.ok(row.otmPct >= -16.5 && row.otmPct <= -13.5);
    assert.ok(row.costPer100SharesPct > 0.5 && row.costPer100SharesPct < 6.0);
    assert.ok(row.skewRatio > 1.05 && row.skewPremiumPts > 0);
    assert.equal(row.oneLotUsd, 67000);
  }
});
