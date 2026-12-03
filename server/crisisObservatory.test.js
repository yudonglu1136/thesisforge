import test from 'node:test';
import assert from 'node:assert/strict';
import express from 'express';
import {
  CRISIS_OBSERVATORY_VERSION,
  CRISIS_OBSERVATORY_STRATEGY_CODE,
  CRISIS_OBSERVATORY_WINDOWS,
  V2_SPLIT_TP_BENCHMARKS,
  parseFredCsvText,
  computeLiveStressIndexJS,
  evaluateV2SplitTakeProfit,
  loadCrisisObservatoryDashboard,
  loadCrisisObservatoryPitSnapshot,
  extendV2LiveFromFeed,
} from './crisisObservatory.js';
import { registerInvestmentRoutes } from './investmentRoutes.js';

test('loads clean v3.0 Double-Champion (Plan D) payload with real MIT OPRA 11Y & 5Y benchmarks and zero legacy clutter', () => {
  const doc = loadCrisisObservatoryDashboard();
  assert.equal(doc.version, CRISIS_OBSERVATORY_VERSION);
  assert.equal(doc.strategy_code, CRISIS_OBSERVATORY_STRATEGY_CODE);
  assert.equal(doc.selected_window, '11y_opra');
  assert.deepEqual(
    doc.windows_meta.map(w => w.id),
    [...CRISIS_OBSERVATORY_WINDOWS],
  );
  assert.equal(doc.pit_daily_index, undefined, 'Raw pit_daily_index must be stripped from HTTP payload');
  assert.equal(doc.live_tail_state, undefined, 'Raw live_tail_state must be stripped from HTTP payload');

  // Strict zero Wheel / Collar / Covered Call / Short Put / internal DB / char 126 hygiene
  const serialized = JSON.stringify(doc);
  assert.equal(serialized.includes(String.fromCharCode(126)), false, 'ASCII 126 must never appear');
  for (const banned of [
    'Wheel',
    'wheel',
    'Covered Call',
    'Short Put',
    '卖Call',
    '领口',
    'Core3_Adaptive',
    'U1_PureOptions',
    'FactOS',
    'FACT OS',
    'Sharadar',
    'DuckDB',
    'SQLite',
  ]) {
    assert.equal(serialized.includes(banned), false, `Forbidden legacy term found: ${banned}`);
  }

  // Verified 11Y MIT OPRA (<=2025-12-15) + OPRA-Calibrated 2026 Extension (through 2026-11-25)
  // Unified Route B (1x1.25% single-slot, ZERO stacking) + V2 Strict ITM 50/50 Split Take-Profit!
  const k11 = doc.backtest.window_kpis['11y_opra'].kpi_primary;
  const k11Opra = doc.backtest.window_kpis['11y_opra'].kpi_opra_verified_primary;
  const k11Stress = doc.backtest.window_kpis['11y_opra'].kpi_stress;
  const k11Qqq = doc.backtest.window_kpis['11y_opra'].kpi_qqq;
  assert.equal(doc.backtest.opra_provenance.quotes_count, 6382288);
  assert.equal(doc.backtest.opra_provenance.bsm_calibration.fit_quotes_count, 1500755);
  assert.equal(doc.ruleset.tier_ladder, 'M7G_single_1x125');
  assert.equal(doc.ruleset.tp_mode, 'v2_strict_itm_vix_up_split50');
  assert.equal(doc.ruleset.sleeve_b.max_slots, 1);
  assert.equal(doc.ruleset.sleeve_b.max_budget_pct_nav, 1.25);
  assert.equal(doc.ruleset.sleeve_b.no_stacking, true);
  assert.equal(k11Opra.end_nav, 822568.76);
  assert.equal(k11Opra.cagr_pct, 21.22);
  assert.equal(k11Opra.max_dd_pct, -22.44);
  assert.equal(k11Opra.calmar, 0.945);
  assert.equal(k11Opra.put_gross_turnover_pct_nav_yr, 4.95);
  assert.equal(k11Opra.put_roll_salvage_pct, 70.5);
  assert.equal(k11Opra.put_true_net_bleed_pct_nav_yr, 1.46);
  assert.equal(k11.end_nav, 880870.07);
  assert.equal(k11.cagr_pct, 20.07);
  assert.equal(k11.max_dd_pct, -22.44);
  assert.equal(k11.calmar, 0.894);
  assert.equal(k11.peak_gross_leverage, 1.2577);
  assert.equal(k11.put_trades_m4, 3);
  assert.equal(k11.cta_rotation_count, 10);
  assert.ok(k11Stress.end_nav > k11Qqq.end_nav, 'Even stress Ask/Bid + IBKR 150bp must beat QQQ');
  assert.equal(doc.backtest.active_window.crisis_comparison.length, 9);

  // Hard anti-overfitting invariant: NEVER hold >1 concurrent unique crisis tranche_id across all 12 years!
  const crisisSpans = new Map();
  for (const p of doc.backtest.active_window.put_ledger) {
    if (p.sleeve === 'crisis' || p.sleeve === 'crisis_m4') {
      const prev = crisisSpans.get(p.tranche_id);
      if (!prev) crisisSpans.set(p.tranche_id, { ed: p.entry_date, xd: p.exit_date });
      else {
        if (p.entry_date < prev.ed) prev.ed = p.entry_date;
        if (p.exit_date > prev.xd) prev.xd = p.exit_date;
      }
    }
  }
  const sortedSpans = [...crisisSpans.values()].sort((a, b) => a.ed.localeCompare(b.ed));
  for (let i = 0; i < sortedSpans.length; i += 1) {
    const ed = sortedSpans[i].ed;
    const overlap = sortedSpans.slice(0, i).filter(q => q.ed < ed && q.xd > ed);
    assert.equal(overlap.length, 0, `Multi-slot stacking detected on ${ed}: ${JSON.stringify(overlap)}`);
  }

  // Verified Zero-Splice Live window (2020.12-2026.11) + immutable real-OPRA sub-window (<=2025-12-15)
  const doc5 = loadCrisisObservatoryDashboard({ window: '5y_live' });
  assert.equal(doc5.selected_window, '5y_live');
  const k5 = doc5.backtest.active_window.kpi_primary;
  const k5Opra = doc5.backtest.active_window.kpi_opra_verified_primary;
  assert.equal(doc5.backtest.active_window.zero_splice, true);
  assert.equal(k5Opra.end_nav, 253907.69);
  assert.equal(k5Opra.cagr_pct, 20.34);
  assert.equal(k5Opra.max_dd_pct, -21.82);
  assert.equal(k5Opra.calmar, 0.932);
  assert.equal(k5.end_nav, 271903.94);
  assert.equal(k5.cagr_pct, 18.22);
  assert.equal(k5.max_dd_pct, -21.82);
  assert.equal(k5.calmar, 0.835);
  assert.equal(k5.peak_gross_leverage, 1.2426);
  assert.equal(k5.put_trades_m4, 3);
});

test('computes real-time Dual-Track Stress vs M7G Slots, Natural-Drift Box Guard, Slow-Bear +8% Latch, and CONT_2M timer accurately on live 2026-11-25 and historical crises', () => {
  const live = loadCrisisObservatoryDashboard({ asOf: '2026-11-25' });
  const c = live.live_cockpit;
  assert.equal(c.date, '2026-11-25');
  assert.equal(c.market.qqq_close, 633.93);
  assert.equal(c.market.qqq_ath_dd_pct, -16.55);
  assert.ok(c.three_pillars.live_stress_index >= 75, 'Live selloff must reflect Active Crisis stress, never 0');
  assert.ok(c.three_pillars.raw_crisis_prob >= 40, 'Raw structural alerts must light up independently of vol gate');
  assert.equal(c.three_pillars.raw_target_slots, 1, 'Route B anti-overfit cap must NEVER exceed 1 slot');
  assert.equal(c.three_pillars.m7g_ladder_and_bleed.max_slots, 1);
  assert.equal(c.three_pillars.m7g_ladder_and_bleed.max_budget_pct, 1.25);
  assert.equal(c.three_pillars.actionable_m7g_slots, 0, 'Vol-gated entry slots must block panic IV chasing');
  assert.equal(c.three_pillars.vol_gate_status, 'POST_TP_LOCKOUT', '2026-11-20 V2 Tranche-1 TP activates 6D TS < 0.90 lockout');
  assert.equal(c.three_pillars.post_tp_lockout.target_days, 6);
  assert.equal(c.dual_cta_radar.leverage_guard.daily_forced_delev_cap, false);
  assert.ok(c.dual_cta_radar.leverage_guard.live_gross_leverage > 1.2 && c.dual_cta_radar.leverage_guard.live_gross_leverage < 1.27);
  assert.ok(c.dual_cta_radar.leverage_guard.ibkr_pm_crash_cushion_pct < -70);
  assert.equal(c.dual_cta_radar.slow_bear_latch.armed, false);
  assert.equal(c.dual_cta_radar.cont_2m_timer.active, true);
  assert.equal(c.dual_cta_radar.cont_2m_timer.continuous_cal_days, 9);
  assert.equal(c.dual_cta_radar.cont_2m_timer.timer_start_date, '2026-11-16');
  assert.equal(c.dual_cta_radar.cont_2m_timer.projected_confirm_date, '2027-01-15');
  assert.equal(c.command_center.sub_engines.length, 5);
  // UNIFORM -15% OTM for BOTH Route 1 125D AND M4 90D!
  assert.equal(c.command_center.target_strikes.route1_125d_15otm.suggested_strike, Math.round(633.93 * 0.85));
  assert.equal(c.command_center.target_strikes.route2_m4_90d_15otm.suggested_strike, Math.round(633.93 * 0.85));
  assert.equal(c.command_center.target_strikes.route2_m4_90d_15otm.otm_pct, -15);
  assert.equal(c.tp_and_microstructure.option_pricing.put_90d_15otm.strike, Math.round(633.93 * 0.85));

  // Historical PIT 2022-03-18: Slow-Bear +8% Latch ARMED & M4 dead-cat bounce FIRED at Uniform -15% OTM!
  const pitM4 = loadCrisisObservatoryPitSnapshot({ date: '2022-03-18' });
  assert.equal(pitM4.date, '2022-03-18');
  assert.equal(pitM4.live_cockpit.is_pit_replay, true);
  assert.equal(pitM4.live_cockpit.dual_cta_radar.slow_bear_latch.armed, true);
  assert.equal(pitM4.live_cockpit.three_pillars.m4_entry_triggered, true);
  assert.equal(pitM4.live_cockpit.three_pillars.actionable_m7g_slots, 1);
  assert.equal(pitM4.live_cockpit.command_center.action_code, 'OPEN_SLEEVE_B_M4');
  // Slow-Bear Latch 90D->30D mandate: NO 125D allowed even on Sleeve A / Route 1 target_strikes!
  assert.equal(pitM4.live_cockpit.command_center.target_strikes.route1_125d_15otm.target_dte, 90);
  assert.equal(pitM4.live_cockpit.command_center.target_strikes.route1_125d_15otm.roll_dte, 30);
  assert.equal(pitM4.live_cockpit.command_center.target_strikes.route1_125d_15otm.slow_bear_override, true);

  // Historical PIT 2022-04-04: Slow-Bear Latch ARMED + VIX <= 20 -> Sleeve A B020 MUST strictly route 90D -> 30D (NEVER 125D)!
  const pitSbBase = loadCrisisObservatoryPitSnapshot({ date: '2022-04-04' });
  assert.equal(pitSbBase.live_cockpit.dual_cta_radar.slow_bear_latch.armed, true);
  const sleeveASb = pitSbBase.live_cockpit.command_center.sub_engines.find(e => e.id === 'sleeve_a');
  assert.equal(sleeveASb.status_code, 'OPEN_READY');
  assert.match(sleeveASb.value_en, /90D -> 30D/);
  assert.match(sleeveASb.value_zh, /90D.*30D/);
  assert.equal(pitSbBase.live_cockpit.command_center.target_strikes.route1_125d_15otm.target_dte, 90);
  assert.equal(pitSbBase.live_cockpit.command_center.target_strikes.route1_125d_15otm.roll_dte, 30);

  // Historical PIT 2022-10-20: Slow-Bear M4 90D->30D salvages cleanly at 30 DTE (3.52x)!
  const pitSbExit = loadCrisisObservatoryPitSnapshot({ date: '2022-10-20', window: '11y_opra' });
  const exits1020 = pitSbExit.pit_history.events_on_date.filter(e => e.action === 'PUT_ROLL' || e.action === 'PUT_CLOSE');
  assert.equal(exits1020.length, 1);
  assert.ok(exits1020.every(e => e.target_dte === 90 && e.roll_dte === 30 && e.exit_dte <= 35));

  // Historical PIT 2020-03-09 vs 2020-03-12 vs 2020-03-16: V2 Strict ITM + 50/50 Split TP parity in historical OPRA!
  const pit2020Early = loadCrisisObservatoryPitSnapshot({ date: '2020-03-09', window: '11y_opra' });
  assert.equal(
    pit2020Early.pit_history.events_on_date.filter(e => e.action === 'PUT_TP').length,
    0,
    '2020-03-09 must NEVER prematurely liquidate OTM puts under V2 Strict ITM guard',
  );
  const pit2020T1 = loadCrisisObservatoryPitSnapshot({ date: '2020-03-12', window: '11y_opra' });
  const t1Events = pit2020T1.pit_history.events_on_date.filter(e => e.action === 'PUT_TP');
  assert.equal(t1Events.length, 2, '2020-03-12 must harvest 50% Tranche 1 on BOTH Crisis & Base ITM puts');
  assert.ok(t1Events.every(e => e.exit_frac === 0.5) && t1Events.some(e => e.roi_mult >= 10.9));
  const pit2020T2 = loadCrisisObservatoryPitSnapshot({ date: '2020-03-16', window: '11y_opra' });
  const t2Events = pit2020T2.pit_history.events_on_date.filter(e => e.action === 'PUT_TP');
  assert.equal(t2Events.length, 2, '2020-03-16 VIX>=65 Climax must harvest remaining 50% Crash Runners');
  assert.ok(t2Events.some(e => e.roi_mult >= 13.2));

  // Historical PIT 2022-06-06: CONT_2M >= 60d confirmed & DBMF/KMLM positive since ATH!
  const pitCta = loadCrisisObservatoryPitSnapshot({ date: '2022-06-06' });
  assert.equal(pitCta.live_cockpit.dual_cta_radar.cont_2m_timer.confirmed, true);
  assert.ok(pitCta.live_cockpit.dual_cta_radar.cont_2m_timer.continuous_cal_days >= 60);
  assert.equal(pitCta.live_cockpit.dual_cta_radar.cont_2m_timer.dbmf_positive_since_ath, true);
  assert.equal(pitCta.live_cockpit.dual_cta_radar.cont_2m_timer.kmlm_positive_since_ath, true);

  // Historical PIT 2025-04-04: Real OPRA V2 Tranche-1 50% T+0 Close TP Harvest (1 M7G Crisis + 1 Base, ZERO stacking!)
  const pitOpraTp = loadCrisisObservatoryPitSnapshot({ date: '2025-04-04', window: '5y_live' });
  const op = pitOpraTp.live_cockpit.tp_and_microstructure.option_pricing;
  assert.equal(op.quote_source, 'real_opra');
  assert.ok(op.skew_ratio.opra_iv_20_10 > 1.0);
  assert.ok(op.put_125d_15otm.put_to_lot_pct > 0.5 && op.put_125d_15otm.put_to_lot_pct < 10.0);
  assert.ok(op.put_90d_15otm.put_to_lot_pct > 0.5 && op.put_90d_15otm.put_to_lot_pct < 10.0);
  assert.equal(pitOpraTp.pit_history.window_id, '5y_live');
  const tpEvents0404 = pitOpraTp.pit_history.events_on_date.filter(e => e.action === 'PUT_TP');
  assert.equal(tpEvents0404.length, 2, 'Strictly 1 M7G + 1 Base Tranche-1 50% TP on 2025-04-04');
  assert.ok(tpEvents0404.every(e => e.exit_frac === 0.5 && e.roi_mult >= 4.7));
  assert.ok(pitOpraTp.pit_history.tp_dates.some(t => t.date === '2025-04-04'));

  // Historical PIT 2025-02-20: Active open puts held prior to 2025-04-04 T+0 TP (1 Crisis + 1 Base)
  const pitActive = loadCrisisObservatoryPitSnapshot({ date: '2025-02-20', window: '11y_opra' });
  assert.equal(pitActive.pit_history.active_puts_on_date.length, 2);
  assert.ok(pitActive.pit_history.active_puts_on_date.some(p => p.eventual_exit_date === '2025-04-04'));

  // Post-OPRA 2026 OPRA-Residual-Calibrated BSM Extension PIT replay (2026-11-20 V2 Strict ITM 50% Base Put TP!)
  const pit2026Tp = loadCrisisObservatoryPitSnapshot({ date: '2026-11-20', window: '11y_opra' });
  assert.equal(pit2026Tp.pit_history.in_opra_window, true);
  assert.equal(pit2026Tp.pit_history.is_sim_extension, true);
  assert.ok(pit2026Tp.pit_history.nav_snapshot && pit2026Tp.pit_history.nav_snapshot.nav_v2 > 800000);
  assert.ok(pit2026Tp.pit_history.events_on_date.some(e => e.action === 'PUT_TP' && e.quote_source === 'BSM_SIM_2026'));
});

test('parseFredCsvText handles holiday dots and computeLiveStressIndexJS is bounded 0-100', () => {
  const parsed = parseFredCsvText('DATE,BAA10Y\n2026-11-24,1.65\n2026-11-25,.\n2026-11-26,1.72\n');
  assert.deepEqual(parsed, { '2026-11-24': 1.65, '2026-11-26': 1.72 });
  const calm = computeLiveStressIndexJS({ vxn: 14, vix_ratio: 0.85, dd_from_ath: -0.01 });
  assert.ok(calm.live_stress_index >= 0 && calm.live_stress_index < 25);
  assert.equal(calm.live_stress_level, 'calm');
});

test('live EOD stepper extends seamlessly beyond artifact cutoff date with synthetic feed', () => {
  const synthYahoo = {};
  const mapOf = (d, close) => new Map([[d, { open: close, close, adj: close }]]);
  const nextDay = '2026-11-27';
  synthYahoo.QQQ = mapOf(nextDay, 642.5);
  synthYahoo.DBMF = mapOf(nextDay, 31.7);
  synthYahoo.KMLM = mapOf(nextDay, 29.0);
  synthYahoo.VIX = mapOf(nextDay, 24.5);
  synthYahoo.VIX3M = mapOf(nextDay, 25.1);
  synthYahoo.VXN = mapOf(nextDay, 32.0);
  const extended = loadCrisisObservatoryDashboard({
    liveFeed: {
      fetchedAt: '2026-11-27T21:30:00Z',
      stamp: nextDay,
      yahoo: synthYahoo,
      fred: {},
      effr: { '2026-11-25': 0.0388 },
    },
  });
  assert.equal(extended.as_of_date, nextDay);
  assert.equal(extended.data_freshness.live_extended_days, 1);
  assert.equal(extended.live_cockpit.market.qqq_close, 642.5);
  assert.equal(extended.live_cockpit.tp_and_microstructure.option_pricing.put_90d_15otm.strike, Math.round(642.5 * 0.85));
  assert.equal(typeof extendV2LiveFromFeed, 'function');
});

test('serves both /api/investment/crisis-observatory and /api/discover/crisis-observatory with auth & legacy param safety', async t => {
  const app = express();
  app.use((req, _res, next) => {
    if (req.headers.authorization === 'Bearer test-token') {
      req.user = { id: 'user-v2' };
    }
    next();
  });
  const stubService = {
    date: v => (typeof v === 'string' && v.trim() ? v.trim() : null),
    source: { canonicalMarket: false },
  };
  registerInvestmentRoutes(app, stubService);
  const server = app.listen(0);
  t.after(() => server.close());
  const port = server.address().port;

  // Unauthenticated must return 401
  const unauth = await fetch(`http://127.0.0.1:${port}/api/discover/crisis-observatory`);
  assert.equal(unauth.status, 401);

  // Authenticated with legacy bookmarked query params still returns clean v2.0 single-strategy payload
  const res = await fetch(
    `http://127.0.0.1:${port}/api/discover/crisis-observatory?window=5y_live&co_profile=core3_adaptive&co_wcMode=wc_30d_c5s5&asOf=2026-11-25`,
    { headers: { Authorization: 'Bearer test-token' } },
  );
  assert.equal(res.status, 200);
  const body = await res.json();
  assert.equal(body.version, CRISIS_OBSERVATORY_VERSION);
  assert.equal(body.selected_window, '5y_live');
  assert.equal(body.as_of_date, '2026-11-25');

  // PIT route
  const pitRes = await fetch(
    `http://127.0.0.1:${port}/api/discover/crisis-observatory/pit?date=2022-03-18`,
    { headers: { Authorization: 'Bearer test-token' } },
  );
  assert.equal(pitRes.status, 200);
  const pitBody = await pitRes.json();
  assert.equal(pitBody.date, '2022-03-18');
  assert.equal(pitBody.live_cockpit.dual_cta_radar.slow_bear_latch.armed, true);

  // Invalid date must return 400
  const badPit = await fetch(
    `http://127.0.0.1:${port}/api/investment/crisis-observatory/pit?date=not-a-date`,
    { headers: { Authorization: 'Bearer test-token' } },
  );
  assert.equal(badPit.status, 400);
});

test('evaluateV2SplitTakeProfit enforces Strict ITM + Delayed VIX-Up 50/50 Split across all crisis regimes', () => {
  // 1) Calm Standby
  const calm = evaluateV2SplitTakeProfit({
    spot: 664,
    refStrike: 565,
    vix: 18.4,
    prevVix: 18.0,
    vixRatio: 0.908,
    dd252Pct: -8.2,
  });
  assert.equal(calm.status, 'STANDBY');
  assert.equal(calm.tranche_1_50pct.triggered, false);
  assert.equal(calm.live_telemetry.strict_itm_ok, false);
  assert.ok(calm.live_telemetry.distance_to_itm_pct > 14);
  assert.equal(calm.empirical_benchmarks.spy_18y_dual_cta_cagr_pct, V2_SPLIT_TP_BENCHMARKS.spy_18y_dual_cta_cagr_pct);

  // 2) 2008-07-14 Trap: VR > 1.10 & DD252 <= -15% & VIX rising, BUT Spot > Strike (still OTM!) -> MUST NOT trigger!
  const trap2008 = evaluateV2SplitTakeProfit({
    spot: 122.72,
    refStrike: 108.0,
    vix: 28.5,
    prevVix: 26.2,
    vixRatio: 1.14,
    dd252Pct: -21.6,
  });
  assert.equal(trap2008.status, 'ARMED');
  assert.equal(trap2008.tranche_1_50pct.triggered, false);
  assert.equal(trap2008.live_telemetry.blocked_by_otm_guard, true);

  // 3) High-VIX > 45 Trap while still OTM -> MUST NOT trigger!
  const vix45Otm = evaluateV2SplitTakeProfit({
    spot: 590,
    refStrike: 560,
    vix: 48.0,
    prevVix: 42.0,
    vixRatio: 1.22,
    dd252Pct: -19.0,
  });
  assert.equal(vix45Otm.status, 'ARMED');
  assert.equal(vix45Otm.tranche_1_50pct.triggered, false);
  assert.equal(vix45Otm.live_telemetry.blocked_by_otm_guard, true);

  // 4) Dead-Cat Bounce VIX-Down Guard: Strict ITM & panic branch lit, BUT VIX falling -> MUST NOT trigger!
  const vixDown = evaluateV2SplitTakeProfit({
    spot: 540,
    refStrike: 560,
    vix: 46.5,
    prevVix: 51.2,
    vixRatio: 1.19,
    dd252Pct: -22.0,
  });
  assert.equal(vixDown.status, 'ARMED');
  assert.equal(vixDown.tranche_1_50pct.triggered, false);
  assert.equal(vixDown.live_telemetry.blocked_by_vix_down_guard, true);

  // 5) 2020-03-12 Exact Tranche-1 Trigger: Strict ITM + Panic Branch + VIX Rising -> SELL 50%, KEEP 50% RUNNER!
  const fireT1 = evaluateV2SplitTakeProfit({
    spot: 545,
    refStrike: 560,
    vix: 53.9,
    prevVix: 47.3,
    vixRatio: 1.32,
    dd252Pct: -21.4,
  });
  assert.equal(fireT1.status, 'TRANCHE_1_TRIGGERED');
  assert.equal(fireT1.tranche_1_50pct.triggered, true);
  assert.equal(fireT1.tranche_1_50pct.split_pct, 50);
  assert.equal(fireT1.tranche_2_runner_50pct.split_pct, 50);

  // 6) Tranche-2 Runner Active -> Holds cleanly when neither Climax nor DTE<=21 nor 6d recovery fired
  const runHold = evaluateV2SplitTakeProfit({
    spot: 510,
    refStrike: 560,
    vix: 54.0,
    prevVix: 56.0,
    vixRatio: 1.18,
    dd252Pct: -24.0,
    runnerActive: true,
    runnerRemDte: 48,
    unlockStreak: 0,
  });
  assert.equal(runHold.status, 'RUNNER_ACTIVE');

  // 7) Tranche-2 Runner Climax Exit: VIX >= 65 (or Spot <= 0.85 * Strike) & VIX rising
  const runClimax = evaluateV2SplitTakeProfit({
    spot: 470,
    refStrike: 560,
    vix: 68.5,
    prevVix: 61.0,
    vixRatio: 1.35,
    dd252Pct: -28.6,
    runnerActive: true,
    runnerRemDte: 45,
  });
  assert.equal(runClimax.status, 'RUNNER_EXIT_TRIGGERED');
  assert.equal(runClimax.tranche_2_runner_50pct.climax_triggered, true);

  // 8) Tranche-2 Runner DTE <= 21 Guardrail Exit
  const runDte = evaluateV2SplitTakeProfit({
    spot: 530,
    refStrike: 560,
    vix: 30.0,
    prevVix: 32.0,
    vixRatio: 1.02,
    dd252Pct: -14.0,
    runnerActive: true,
    runnerRemDte: 21,
  });
  assert.equal(runDte.status, 'RUNNER_EXIT_TRIGGERED');
  assert.equal(runDte.tranche_2_runner_50pct.dte_exit_triggered, true);

  // 9) Tranche-2 Calm Normalization Recovery Roll (VR < 0.90 x 6 consecutive days)
  const runCalm = evaluateV2SplitTakeProfit({
    spot: 610,
    refStrike: 560,
    vix: 18.0,
    prevVix: 19.0,
    vixRatio: 0.87,
    dd252Pct: -6.0,
    runnerActive: true,
    runnerRemDte: 60,
    unlockStreak: 6,
  });
  assert.equal(runCalm.status, 'RUNNER_RECOVERY_ROLL');
  assert.equal(runCalm.tranche_2_runner_50pct.calm_recovery_triggered, true);

  // 10) Zero active Put guard: NEVER light up ARMED or TRANCHE_1_TRIGGERED when portfolio holds 0 Puts!
  const noPutPanic = evaluateV2SplitTakeProfit({
    spot: 540,
    refStrike: 560,
    vix: 48.0,
    prevVix: 42.0,
    vixRatio: 1.25,
    dd252Pct: -22.0,
    hasActiveOpenPut: false,
    runnerActive: false,
  });
  assert.equal(noPutPanic.status, 'NO_ACTIVE_PUT');
  assert.equal(noPutPanic.status_tone, 'slate');
  assert.equal(noPutPanic.tranche_1_50pct.triggered, false);

  // 11) Calm market near old strike (+3.9% OTM with VIX=18.6, VR=0.91) MUST stay STANDBY, NOT amber ARMED!
  const calmNearStrike = evaluateV2SplitTakeProfit({
    spot: 672.16,
    refStrike: 646,
    vix: 18.6,
    prevVix: 18.38,
    vixRatio: 0.91,
    dd252Pct: -11.52,
    hasActiveOpenPut: true,
    runnerActive: false,
  });
  assert.equal(calmNearStrike.status, 'STANDBY');

  // Live dashboard on 2026-11-25 holds the 50% Runner from 2026-11-20 T1 split TP -> MUST be RUNNER_ACTIVE (NOT ARMED!)
  const dash = loadCrisisObservatoryDashboard({ asOf: '2026-11-25' });
  const tpV2 = dash.live_cockpit.take_profit_v2;
  assert.equal(tpV2.version, 'v2_strict_itm_vix_up_split50');
  assert.equal(tpV2.status, 'RUNNER_ACTIVE');
  assert.equal(tpV2.tranche_2_runner_50pct.active, true);
  assert.equal(tpV2.live_telemetry.active_puts.length, 1);
  assert.equal(tpV2.live_telemetry.active_puts[0].is_runner, true);
  assert.equal(tpV2.live_telemetry.active_puts[0].t1_sold_date, '2026-11-20');
  assert.equal(dash.live_cockpit.tp_and_microstructure.v2_split_tp_engine.version, 'v2_strict_itm_vix_up_split50');
  assert.equal(tpV2.empirical_benchmarks.spy_18y_dual_cta_cagr_pct, 14.04);
  assert.equal(JSON.stringify(tpV2).includes(String.fromCharCode(126)), false);
});
