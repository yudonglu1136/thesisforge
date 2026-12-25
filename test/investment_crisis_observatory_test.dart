import 'dart:convert';
import 'dart:io';
import 'dart:ui' show PointerDeviceKind;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:guru_analysis_terminal/main.dart';

class CrisisObservatoryFixtureApi extends ApiClient {
  CrisisObservatoryFixtureApi() : super(() => 'test');

  static final Map<String, Map<String, dynamic>> _nodeCache = {};
  final calls = <String>[];

  static Map<String, dynamic> _callBackend(String path) {
    final uri = Uri.parse(path);
    final isPit = uri.path.endsWith('/pit');
    final isTailSurface = uri.path.endsWith('/tail-surface');
    final cacheKey = isTailSurface ? '/api/investment/tail-surface' : path;
    final cached = _nodeCache[cacheKey];
    if (cached != null) return cached;

    final script = isTailSurface
        ? '''
import {
  TAIL_SURFACE_SYMBOLS,
  TAIL_SURFACE_VERSION,
  bsmPutPrice,
  bsmPutGreeks,
  computeDteCalendarDays,
  loadTailVolSurfaceLive,
} from './server/tailVolSurface.js';
function mkRaw(symbol, root, spot, atmIv, spr, oi) {
  const options = [];
  const ref = '2026-12-03';
  for (const exp of ['2027-03-19', '2027-04-16', '2027-05-21', '2027-06-17', '2027-09-17', '2027-12-17']) {
    const yy = exp.slice(2,4), mm = exp.slice(5,7), dd = exp.slice(8,10);
    const dte = computeDteCalendarDays(exp, ref);
    const t = dte / 365;
    for (let k = Math.floor((spot*0.79)/5)*5; k <= Math.ceil(spot/5)*5; k += 5) {
      const otm = k / spot - 1;
      const iv = atmIv + Math.max(0, -otm) * 0.48 + (dte < 115 ? 0.012 : 0);
      const mid = bsmPutPrice(spot, k, t, 0.04, 0.01, iv);
      if (mid < 0.2) continue;
      const half = Math.max(0.02, mid * spr / 2);
      const g = bsmPutGreeks(spot, k, t, 0.04, 0.01, iv);
      options.push({
        option: root + yy + mm + dd + 'P' + String(Math.round(k*1000)).padStart(8,'0'),
        bid: Math.round((mid - half)*100)/100,
        ask: Math.round((mid + half)*100)/100,
        iv: Math.round(iv*10000)/10000,
        delta: Math.round(g.delta*10000)/10000,
        gamma: Math.round(g.gamma*10000)/10000,
        vega: Math.round(g.vega*10000)/10000,
        theta: Math.round(g.theta*10000)/10000,
        open_interest: exp === '2027-04-16' ? 59 : oi,
        volume: 85,
      });
    }
  }
  return {
    timestamp: '2026-12-03 15:45:00',
    data: { current_price: spot, close: spot, iv30: atmIv * 100, options },
  };
}
const payloads = {
  QQQ: mkRaw('QQQ', 'QQQ', 672.0, 0.24, 0.025, 1800),
  SPY: mkRaw('SPY', 'SPY', 736.23, 0.165, 0.016, 3200),
  _XSP: mkRaw('XSP', 'XSP', 740.13, 0.164, 0.034, 2037),
};
const fetchImpl = async url => {
  const sym = url.includes('/_XSP.json') ? '_XSP' : url.includes('/SPY.json') ? 'SPY' : 'QQQ';
  return { ok: true, status: 200, async json() { return payloads[sym]; } };
};
const res = await loadTailVolSurfaceLive({
  symbols: ['QQQ'],
  fetchImpl,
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
  refDateIso: '2026-12-03',
});
process.stdout.write(JSON.stringify(res));
'''
        : isPit
        ? '''
import { loadCrisisObservatoryPitSnapshot } from './server/crisisObservatory.js';
const date = process.env.TF_PIT_DATE || '2022-03-18';
const win = process.env.TF_WIN || '11y_opra';
process.stdout.write(JSON.stringify(loadCrisisObservatoryPitSnapshot({ date, window: win })));
'''
        : '''
import { loadCrisisObservatoryDashboard } from './server/crisisObservatory.js';
const win = process.env.TF_WIN || '11y_opra';
const asOf = process.env.TF_ASOF || null;
process.stdout.write(JSON.stringify(loadCrisisObservatoryDashboard({ window: win, asOf })));
''';

    final res = Process.runSync(
      'node',
      ['--input-type=module', '-e', script],
      environment: {
        ...Platform.environment,
        if (uri.queryParameters['date'] != null)
          'TF_PIT_DATE': uri.queryParameters['date']!,
        if (uri.queryParameters['window'] != null)
          'TF_WIN': uri.queryParameters['window']!,
        if (uri.queryParameters['asOf'] != null &&
            uri.queryParameters['asOf']!.isNotEmpty)
          'TF_ASOF': uri.queryParameters['asOf']!,
      },
    );
    if (res.exitCode != 0) {
      throw StateError('Node fixture failed: ${res.stderr}');
    }
    final decoded =
        jsonDecode(res.stdout as String) as Map<String, dynamic>;
    _nodeCache[cacheKey] = decoded;
    return decoded;
  }

  @override
  Future<Map<String, dynamic>> getJson(String path) async {
    calls.add(path);
    return _callBackend(path);
  }
}

Widget _wrapPanel({
  required ApiClient api,
  required Locale locale,
  String asOf = '2026-11-25',
  Map<String, dynamic> initialSelection = const {},
  ValueChanged<Map<String, dynamic>>? onSelection,
}) {
  final lang = locale.languageCode == 'zh' ? AppLanguage.zh : AppLanguage.en;
  return LanguageScope(
    language: lang,
    child: MaterialApp(
      locale: locale,
      home: Scaffold(
        body: SingleChildScrollView(
          child: CrisisObservatoryPanel(
            api: api,
            palette: Palette(false),
            asOf: asOf,
            onCompany: (_) {},
            initialSelection: initialSelection,
            onSelection: onSelection,
          ),
        ),
      ),
    ),
  );
}

void main() {
  testWidgets(
    'renders streamlined 3-Step Daily Workflow on 1280x900 desktop in ZH with drawers collapsed by default and zero clutter',
    (tester) async {
      tester.view.physicalSize = const Size(1280, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final api = CrisisObservatoryFixtureApi();
      Map<String, dynamic>? latestSel;
      await tester.pumpWidget(
        _wrapPanel(
          api: api,
          locale: const Locale('zh'),
          onSelection: (sel) => latestSel = sel,
        ),
      );
      await tester.pumpAndSettle();

      // Verify clean 3-Step Workflow + 2 Collapsed Drawers are rendered
      expect(find.byKey(const ValueKey('crisis-v2-hero')), findsOneWidget);
      expect(
        find.byKey(const ValueKey('crisis-v2-action-directive')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('crisis-shield-verdict-banner')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('crisis-v2-workflow-grid')),
        findsOneWidget,
      );
      expect(find.byKey(const ValueKey('crisis-wf-base')), findsOneWidget);
      expect(find.byKey(const ValueKey('crisis-wf-crisis')), findsOneWidget);
      expect(find.byKey(const ValueKey('crisis-wf-tp')), findsOneWidget);
      expect(find.byKey(const ValueKey('crisis-wf-cta')), findsOneWidget);
      expect(find.byKey(const ValueKey('crisis-v2-pillars-strip')), findsOneWidget);
      expect(find.byKey(const ValueKey('crisis-pillar-card-P1')), findsOneWidget);
      expect(find.byKey(const ValueKey('crisis-pillar-card-P2')), findsOneWidget);
      expect(find.byKey(const ValueKey('crisis-pillar-card-P3')), findsOneWidget);
      for (final sid in ['M0', 'M6', 'M2', 'M5', 'M4', 'M3']) {
        expect(find.byKey(ValueKey('crisis-sensor-status-$sid')), findsOneWidget);
      }
      expect(find.byKey(const ValueKey('crisis-v2-sizer')), findsOneWidget);
      expect(
        find.byKey(const ValueKey('crisis-tail-surface-section')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('crisis-always-on-put-spotlight')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('qqq-put-valuation-grid')),
        findsOneWidget,
      );
      expect(find.byKey(const ValueKey('qqq-val-lot-card')), findsOneWidget);
      expect(find.byKey(const ValueKey('qqq-val-skew-card')), findsOneWidget);
      expect(find.byKey(const ValueKey('qqq-val-vix-card')), findsOneWidget);
      expect(find.byKey(const ValueKey('qqq-val-term-card')), findsOneWidget);
      expect(
        find.byKey(const ValueKey('qqq-125d-contracts-table')),
        findsOneWidget,
      );
      expect(find.byKey(const ValueKey('crisis-v2-backtest')), findsOneWidget);
      expect(find.byKey(const ValueKey('crisis-v2-chart')), findsOneWidget);
      expect(
        find.byKey(const ValueKey('crisis-v3-diagnostics-drawer')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('crisis-v3-playbook-manual')),
        findsOneWidget,
      );

      // Verify eliminated clutter & default-collapsed drawers stay absent initially
      expect(find.byKey(const ValueKey('tail-surface-top3-grid')), findsNothing);
      expect(find.byKey(const ValueKey('tail-surface-matrix')), findsNothing);
      expect(find.byKey(const ValueKey('tail-surface-mode-alwaysOn')), findsNothing);
      expect(find.byKey(const ValueKey('tail-surface-filter-XSP')), findsNothing);
      expect(
        find.byKey(const ValueKey('crisis-v2-bsm-calibration-note')),
        findsNothing,
      );
      expect(find.byKey(const ValueKey('crisis-v2-split-tp-card')), findsNothing);
      expect(find.byKey(const ValueKey('crisis-v2-pillars')), findsNothing);
      expect(find.byKey(const ValueKey('crisis-v2-dualcta-radar')), findsNothing);

      // Verify Step 01 + Step 03 headline live & OPRA verified numbers appear cleanly
      expect(find.textContaining('第一步'), findsOneWidget);
      expect(find.textContaining('第二步'), findsOneWidget);
      expect(find.textContaining('第三步'), findsOneWidget);
      expect(find.textContaining('\$880,870'), findsWidgets);
      expect(find.textContaining('20.07%'), findsWidgets);
      expect(find.textContaining('\$822,569'), findsWidgets);
      expect(find.textContaining('21.22%'), findsWidgets);
      expect(find.textContaining('1.46%'), findsWidgets);
      expect(find.textContaining('9 / 60'), findsWidgets);
      // On 2026-11-25, 2026-11-20 already sold 50% T1 leaving the 50% Runner (27-02-19 $646P) -> MUST show RUNNER_ACTIVE, NOT amber ARMED!
      expect(find.textContaining('第二批 Runner 持有中 (50%)'), findsWidgets);
      expect(find.textContaining('27-02-19 \$646 P'), findsWidgets);
      expect(find.textContaining('警戒 ARMED'), findsNothing);

      // Verify ZERO Wheel / Covered Call / Short Put / Plan D / Multi-Slot / unrelated LambdaClass clutter
      for (final banned in [
        'Wheel',
        '卖Call',
        '领口',
        'Covered Call',
        'Short Put',
        'Core-3',
        '多策略切换',
        'Plan D',
        'PLAN D',
        '3.75%',
        '45/65',
        'LambdaClass',
        '13.00%',
        '14.04%',
      ]) {
        expect(find.textContaining(banned), findsNothing);
      }

      // Switch to 6Y Zero-Splice window (2020.12-2026.11)
      final win5Btn = find.byKey(const ValueKey('crisis-v2-win-5y_live'));
      await tester.ensureVisible(win5Btn);
      await tester.tap(win5Btn);
      await tester.pumpAndSettle();

      expect(latestSel?['window'], '5y_live');
      expect(find.textContaining('\$271,904'), findsWidgets);
      expect(find.textContaining('18.22%'), findsWidgets);
      expect(find.textContaining('20.34%'), findsWidgets);

      // Expand Step 03 Audit & Ledger drawer -> Stress table, BSM calibration note, 9-Crisis & Ledger appear
      final ledgerToggle = find.byKey(
        const ValueKey('crisis-v2-ledger-toggle'),
      );
      await tester.ensureVisible(ledgerToggle);
      await tester.tap(ledgerToggle);
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('crisis-v2-bsm-calibration-note')),
        findsOneWidget,
      );
      expect(find.textContaining('M4 90D -15%'), findsWidgets);

      // Interactive NAV Sizer update
      final navInput = find.byKey(const ValueKey('crisis-v2-nav-input'));
      await tester.ensureVisible(navInput);
      await tester.enterText(navInput, '250000');
      await tester.pumpAndSettle();
      expect(find.textContaining('\$250,000'), findsWidgets);

      // Verify time-range brush bar + preset zoom + drag + rebase toggle
      expect(find.byKey(const ValueKey('crisis-v2-range-brush')), findsOneWidget);
      final preset2025 = find.byKey(const ValueKey('crisis-v2-range-preset-2025'));
      await tester.ensureVisible(preset2025);
      await tester.tap(preset2025);
      await tester.pumpAndSettle();
      expect(find.textContaining('2024-12-16 -> 2025-07-31'), findsOneWidget);
      expect(find.textContaining('起点归一=100'), findsOneWidget);

      // Toggle Base=100 <-> Abs NAV ($)
      final rebaseBtn = find.byKey(
        const ValueKey('crisis-v2-range-preset-rebase_toggle'),
      );
      await tester.tap(rebaseBtn);
      await tester.pumpAndSettle();
      expect(find.textContaining('绝对净值(\$)'), findsOneWidget);

      // Reset to full window via '全部' preset
      final presetAll = find.byKey(const ValueKey('crisis-v2-range-preset-all'));
      await tester.tap(presetAll);
      await tester.pumpAndSettle();
      expect(find.textContaining('起点归一=100'), findsNothing);

      // Drag across the brush track -> creates custom sub-range via brush/handle drag
      final brushTrack = find.byKey(const ValueKey('crisis-v2-range-track'));
      await tester.ensureVisible(brushTrack);
      await tester.pumpAndSettle();
      final trackRect = tester.getRect(brushTrack);
      await tester.dragFrom(
        Offset(trackRect.left + 48, trackRect.center.dy),
        const Offset(220, 0),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(
        find.byKey(const ValueKey('crisis-v2-range-preset-rebase_toggle')),
        findsOneWidget,
      );

      // Verify 2026 Calibrated BSM Extension preset & hover trade-detail tooltip on 2026-11-06 Put TP
      final preset2026 = find.byKey(const ValueKey('crisis-v2-range-preset-2026'));
      await tester.ensureVisible(preset2026);
      await tester.tap(preset2026);
      await tester.pumpAndSettle();
      expect(find.textContaining('2025-12-16 -> 2026-11-25'), findsOneWidget);

      final chartCanvas = find.byKey(const ValueKey('crisis-v2-chart-canvas'));
      await tester.ensureVisible(chartCanvas);
      await tester.pumpAndSettle();
      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      addTearDown(mouse.removePointer);
      await mouse.addPointer(location: Offset.zero);
      await tester.pump();

      Offset chartPointAtFrac(double frac) {
        final rect = tester.getRect(chartCanvas);
        final plotW = rect.width - 54.0 - 14.0;
        return Offset(rect.left + 54.0 + frac * plotW, rect.top + 80.0);
      }

      // Hover over 2026-11-20 (V2 Strict ITM 50% T+0 Close Put TP day in 5y_live 2026 slice: 234/237)
      await mouse.moveTo(chartPointAtFrac(234 / 237));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.byKey(const ValueKey('crisis-v2-hover-tooltip')), findsOneWidget);
      expect(find.textContaining('◆ 止盈卖出'), findsWidgets);
      expect(find.textContaining('QQQ 27-02-19 \$646 Put'), findsOneWidget);
      expect(find.textContaining('数量 0.30 张'), findsOneWidget);
      expect(find.textContaining('卖出金额 \$1,845'), findsOneWidget);

      // Zoom into 2022 Slow-Bear -> hover Dual-CTA rotation (2022-06-07), Slow-Bear 30DTE Salvage (2022-10-20), & Put Open (2022-12-01)
      final preset2022 = find.byKey(const ValueKey('crisis-v2-range-preset-2022'));
      await tester.ensureVisible(preset2022);
      await tester.tap(preset2022);
      await tester.pumpAndSettle();
      await tester.ensureVisible(chartCanvas);
      await tester.pumpAndSettle();

      await mouse.moveTo(chartPointAtFrac(150 / 417));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.byKey(const ValueKey('crisis-v2-hover-tooltip')), findsOneWidget);
      expect(find.textContaining('■ 卖CTA买QQQ'), findsWidgets);
      expect(find.textContaining('卖出 DBMF -> 买入 QQQ'), findsOneWidget);
      expect(find.textContaining('卖出金额 \$2,843'), findsOneWidget);

      await mouse.moveTo(chartPointAtFrac(244 / 417));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.byKey(const ValueKey('crisis-v2-hover-tooltip')), findsOneWidget);
      expect(find.textContaining('▼ 30D 残值收回'), findsWidgets);
      expect(find.textContaining('QQQ 22-11-18 \$280 Put'), findsWidgets);
      expect(find.textContaining('数量 3.26 张'), findsOneWidget);
      expect(find.textContaining('卖出金额 \$5,232'), findsOneWidget);
      expect(find.textContaining('3.52x'), findsWidgets);

      await mouse.moveTo(chartPointAtFrac(273 / 417));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.byKey(const ValueKey('crisis-v2-hover-tooltip')), findsOneWidget);
      expect(find.textContaining('▲ 买入开仓'), findsWidgets);
      expect(find.textContaining('QQQ 23-03-17 \$250 Put'), findsOneWidget);
      expect(find.textContaining('数量 3.23 张'), findsOneWidget);
      expect(find.textContaining('买入金额 \$1,394'), findsOneWidget);

      // Move pointer off chart so hover cleanly dismisses
      await mouse.moveTo(Offset.zero);
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('crisis-v2-hover-tooltip')), findsNothing);

      // Verify V2 Strict ITM 50/50 Split TP chips: NO premature 2020-03-09; 2025-04-04 50% TP works cleanly
      expect(find.textContaining('◆ 2020-03-09'), findsNothing);
      final tpChip = find.textContaining('◆ 2025-04-04').first;
      await tester.ensureVisible(tpChip);
      await tester.tap(tpChip);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.byKey(const ValueKey('crisis-v2-pit-inspector')), findsOneWidget);
      expect(find.textContaining('PIT · 2025-04-04'), findsOneWidget);
      expect(find.textContaining('OPRA 偏度比 Skew Ratio'), findsOneWidget);
      expect(find.textContaining('1张 Put / 1手 QQQ'), findsWidgets);
      expect(find.textContaining('QQQ \$422.67'), findsWidgets);
      expect(find.textContaining('◆ PUT 止盈兑现'), findsWidgets);
      expect(find.textContaining('4.74x'), findsWidgets);

      // Verify Step 02 QQQ -15% Put Valuation & >=125DTE Monthly Contract Board (zero SPY/XSP/Always-On clutter)
      expect(
        find.byKey(const ValueKey('tail-surface-discipline-footer')),
        findsOneWidget,
      );
      expect(
        find.textContaining('常态化买哪张期权？多贵？（1 张 / 100 股 QQQ）'),
        findsOneWidget,
      );
      expect(find.textContaining('一张占一手 QQQ 比例'), findsOneWidget);
      expect(find.textContaining('-15% Skew 偏度'), findsWidgets);
      expect(find.textContaining('VIX 期限结构'), findsOneWidget);
      expect(find.textContaining('2027-04-16 · 134D'), findsOneWidget);
      expect(find.textContaining('2027-05-21 · 169D'), findsOneWidget);
      expect(find.textContaining('2027-06-17 · 196D'), findsOneWidget);
      expect(find.textContaining('2027-09-17 · 288D'), findsOneWidget);
      expect(find.textContaining('2027-12-17 · 379D'), findsOneWidget);
      expect(find.textContaining('OI 59 (偏薄)'), findsOneWidget);
      // 90D Slow-Bear ref row hidden until toggled when Latch is OFF
      expect(find.textContaining('2027-03-19 · 106D'), findsNothing);
      final toggle90d = find.byKey(const ValueKey('qqq-include-90d-toggle'));
      await tester.ensureVisible(toggle90d);
      await tester.tap(toggle90d);
      await tester.pumpAndSettle();
      expect(find.textContaining('2027-03-19 · 106D'), findsOneWidget);
      expect(find.text('慢熊 90D'), findsOneWidget);

      // Click Refresh -> triggers symbols=QQQ&force=1
      final refreshBtn = find.byKey(const ValueKey('tail-surface-refresh-btn'));
      await tester.ensureVisible(refreshBtn);
      await tester.tap(refreshBtn);
      await tester.pumpAndSettle();
      expect(
        api.calls.any(
          (p) =>
              p.contains('/api/investment/tail-surface') &&
              p.contains('symbols=QQQ') &&
              p.contains('force=1'),
        ),
        isTrue,
      );

      // Expand Drawer A (Deep Signal & Risk Diagnostics) -> V2 Split TP Gates, 3 Pillars, Dual-CTA Radar appear cleanly WITHOUT LambdaClass/18Y benchmark clutter
      final diagToggle = find.byKey(
        const ValueKey('crisis-v3-diagnostics-toggle'),
      );
      await tester.ensureVisible(diagToggle);
      await tester.tap(diagToggle);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.byKey(const ValueKey('crisis-v2-split-tp-card')), findsOneWidget);
      expect(find.byKey(const ValueKey('crisis-v2-split-tp-action')), findsOneWidget);
      expect(
        find.byKey(const ValueKey('crisis-v2-split-tp-benchmarks')),
        findsNothing,
      );
      expect(find.byKey(const ValueKey('crisis-v2-pillars')), findsOneWidget);
      expect(find.byKey(const ValueKey('crisis-v2-dualcta-radar')), findsOneWidget);
      expect(find.byKey(const ValueKey('crisis-v2-latch-card')), findsOneWidget);
      expect(find.byKey(const ValueKey('crisis-v2-timer-card')), findsOneWidget);
      expect(find.textContaining('第一批 50% · T+0 尾盘止盈并全额抄底'), findsOneWidget);
      expect(find.textContaining('第二批 50% · 暴跌主浪 Runner 与双重护栏'), findsOneWidget);
      expect(find.textContaining('LambdaClass'), findsNothing);

      // Expand Drawer B (v3.0 Double-Champion full strategy operating manual)
      final manualToggle = find.byKey(
        const ValueKey('crisis-v3-playbook-toggle'),
      );
      await tester.ensureVisible(manualToggle);
      await tester.tap(manualToggle);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.textContaining('真实净磨损审计'), findsOneWidget);
      expect(find.textContaining('IBKR 实盘下单纪律'), findsOneWidget);
    },
  );

  testWidgets(
    'renders cleanly in English on 390x844 mobile viewport with zero overflow and zero CJK leakage',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final api = CrisisObservatoryFixtureApi();
      await tester.pumpWidget(
        _wrapPanel(api: api, locale: const Locale('en')),
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.textContaining('Daily Action Cockpit'), findsOneWidget);
      expect(
        find.textContaining('Always-On Put: Which Contract & Cost (1 Ct / 100 QQQ)'),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('crisis-shield-verdict-banner')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('crisis-always-on-put-spotlight')),
        findsOneWidget,
      );
      expect(find.textContaining('Historical OPRA Replay'), findsOneWidget);
      expect(find.textContaining('Plan D'), findsNothing);
      expect(find.textContaining('PLAN D'), findsNothing);
      expect(find.textContaining('LambdaClass'), findsNothing);
      expect(find.byKey(const ValueKey('crisis-v2-workflow-grid')), findsOneWidget);
      expect(find.byKey(const ValueKey('crisis-v2-pillars-strip')), findsOneWidget);
      expect(find.byKey(const ValueKey('qqq-put-valuation-grid')), findsOneWidget);
      expect(find.byKey(const ValueKey('qqq-125d-contracts-table')), findsOneWidget);
      expect(find.textContaining('9D 18.3 -> 30D 18.7 -> 3M 20.6 -> 6M 22.1'), findsOneWidget);
      expect(find.textContaining('\$880,870'), findsWidgets);
      expect(find.textContaining('21.22%'), findsWidgets);
      expect(find.textContaining('Stress 87/100'), findsWidgets);

      // Toggle 90D Slow-Bear reference row on mobile EN -> verify zero overflow & zero CJK
      final en90dToggle = find.byKey(const ValueKey('qqq-include-90d-toggle'));
      await tester.ensureVisible(en90dToggle);
      await tester.tap(en90dToggle);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.textContaining('2027-03-19 · 106D'), findsOneWidget);

      // Zoom into 2025 Tariff via range brush preset on mobile EN -> verify hover tooltip zero overflow & zero CJK
      expect(find.byKey(const ValueKey('crisis-v2-range-brush')), findsOneWidget);
      final enPreset2025 = find.byKey(const ValueKey('crisis-v2-range-preset-2025'));
      await tester.ensureVisible(enPreset2025);
      await tester.tap(enPreset2025);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.textContaining('Base = 100'), findsOneWidget);

      final enCanvas = find.byKey(const ValueKey('crisis-v2-chart-canvas'));
      await tester.ensureVisible(enCanvas);
      await tester.pumpAndSettle();
      final enMouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      addTearDown(enMouse.removePointer);
      await enMouse.addPointer(location: Offset.zero);
      await tester.pump();
      final enRect = tester.getRect(enCanvas);
      final enPlotW = enRect.width - 54.0 - 14.0;
      await enMouse.moveTo(
        Offset(enRect.left + 54.0 + (74 / 154) * enPlotW, enRect.top + 80.0),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.byKey(const ValueKey('crisis-v2-hover-tooltip')), findsOneWidget);
      expect(find.textContaining('◆ SELL TP'), findsWidgets);
      expect(find.textContaining('Qty 5.76 cts'), findsOneWidget);
      expect(find.textContaining('Sell \$19,054'), findsOneWidget);
      expect(find.textContaining('Sell \$3,049'), findsOneWidget);

      // Click 2025-04-04 T+0 Put TP badge on mobile EN -> verify PIT inspector renders cleanly with zero overflow & zero CJK
      final enTpChip = find.textContaining('◆ 2025-04-04').first;
      await tester.ensureVisible(enTpChip);
      await tester.tap(enTpChip);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.byKey(const ValueKey('crisis-v2-pit-inspector')), findsOneWidget);
      expect(find.textContaining('OPRA Skew Ratio (125D)'), findsOneWidget);
      expect(find.textContaining('1 Put / 100 QQQ'), findsWidgets);
      expect(find.textContaining('QQQ \$422.67'), findsWidgets);
      expect(find.textContaining('◆ PUT TAKE-PROFIT'), findsWidgets);

      // Expand Audit & Ledger drawer on mobile EN -> verify BSM calibration note & zero overflow
      final enLedgerToggle = find.byKey(const ValueKey('crisis-v2-ledger-toggle'));
      await tester.ensureVisible(enLedgerToggle);
      await tester.tap(enLedgerToggle);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.byKey(const ValueKey('crisis-v2-bsm-calibration-note')), findsOneWidget);

      // Expand Diagnostics drawer on mobile EN -> verify V2 TP, 3 Pillars & Dual-CTA Radar with zero overflow
      final enDiagToggle = find.byKey(const ValueKey('crisis-v3-diagnostics-toggle'));
      await tester.ensureVisible(enDiagToggle);
      await tester.tap(enDiagToggle);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.byKey(const ValueKey('crisis-v2-split-tp-card')), findsOneWidget);
      expect(find.textContaining('Slow-Bear +8% Hysteresis Latch'), findsWidgets);
      expect(find.textContaining('2-Month Continuous Bear Timer'), findsOneWidget);
      expect(find.textContaining('Track A · Stress'), findsOneWidget);
      expect(find.textContaining('Track B · Actionable'), findsOneWidget);

      // Expand v3.0 Double-Champion full operating manual on mobile EN -> verify zero overflow & zero CJK
      final enManualToggle = find.byKey(
        const ValueKey('crisis-v3-playbook-toggle'),
      );
      await tester.ensureVisible(enManualToggle);
      await tester.tap(enManualToggle);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.textContaining('True Roll Cost vs Gross Turnover'), findsOneWidget);

      // Ensure zero CJK characters appear in English mode (with ALL drawers + PIT inspector expanded)
      final cjkRegex = RegExp(r'[\u4E00-\u9FFF]');
      for (final widget in tester.widgetList<Text>(find.byType(Text))) {
        final s = widget.data ?? '';
        expect(
          cjkRegex.hasMatch(s),
          isFalse,
          reason: 'Unexpected CJK string in English mode: "$s"',
        );
      }
    },
  );
}
