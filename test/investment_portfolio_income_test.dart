import 'package:flutter/material.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:guru_analysis_terminal/main.dart';

final testIncome = <String, dynamic>{
  'status': 'ready',
  'fromDate': '2025-09-09',
  'toDate': '2026-09-09',
  'annualAmount': 100,
  'grossReceived': 100,
  'coveredHoldings': 3,
  'eligibleHoldings': 3,
  'unavailableTickers': <String>[],
  'byType': [
    {'id': 'dividends', 'category': 'dividends', 'amount': 100, 'weight': 1.0},
  ],
  'byInstrument': [
    {
      'id': 'div-AAA',
      'ticker': 'AAA',
      'category': 'dividends',
      'amount': 60,
      'weight': .6,
      'quantity': 100,
      'perShare': .6,
    },
    {
      'id': 'div-BBB',
      'ticker': 'BBB',
      'category': 'dividends',
      'amount': 30,
      'weight': .3,
      'quantity': 60,
      'perShare': .5,
    },
    {
      'id': 'div-CCC',
      'ticker': 'CCC',
      'category': 'dividends',
      'amount': 10,
      'weight': .1,
      'quantity': 20,
      'perShare': .5,
    },
  ],
};

Future<void> mount(
  WidgetTester t,
  Widget child, {
  Size size = const Size(900, 1000),
  AppLanguage lang = AppLanguage.en,
  double scale = 1,
}) async {
  t.view.physicalSize = size;
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.resetPhysicalSize);
  addTearDown(t.view.resetDevicePixelRatio);
  await t.pumpWidget(
    MaterialApp(
      theme: ThemeData.dark(),
      home: LanguageScope(
        language: lang,
        child: Scaffold(
          body: MediaQuery(
            data: MediaQueryData(textScaler: TextScaler.linear(scale)),
            child: SingleChildScrollView(
              child: Padding(padding: const EdgeInsets.all(16), child: child),
            ),
          ),
        ),
      ),
    ),
  );
  await t.pumpAndSettle();
}

Future<void> tap(WidgetTester t, Finder f) async {
  await t.ensureVisible(f);
  await t.tap(f);
  await t.pumpAndSettle();
}

Widget donut({bool hidden = false, Map<String, dynamic>? income}) =>
    PortfolioAllocationChart(
      palette: Palette(false),
      onHolding: (_) {},
      hideAmounts: hidden,
      group: {
        'currency': 'USD',
        'top5Weight': 1,
        'concentration': [
          {'ticker': 'AAA', 'weight': .8, 'value': 800},
          {'ticker': 'BBB', 'weight': .2, 'value': 200},
        ],
        'sectors': [
          {'name': 'Unclassified', 'weight': 1, 'value': 1000},
        ],
        'home': {'trailingDividends': income ?? testIncome},
      },
    );
String detail(WidgetTester t) => t
    .widgetList<Text>(
      find.descendant(
        of: find.byKey(const ValueKey('allocation-hover-detail')),
        matching: find.byType(Text),
      ),
    )
    .map((w) => w.data ?? '')
    .join(' ');

void main() {
  testWidgets(
    'YTD uses the data year and previous year-end NAV; P&L rebases separately',
    (t) async {
      await mount(
        t,
        PortfolioAccountValueChart(
          palette: Palette(false),
          currency: 'USD',
          hideAmounts: true,
          rows: const [
            {'date': '2023-12-29', 'nav': 1000},
            {'date': '2024-01-02', 'nav': 1050},
            {'date': '2024-02-29', 'nav': 1300},
          ],
          history: const {
            'realized': {
              'rows': [
                {'date': '2023-12-29', 'cumulativePnl': 50, 'pnl': 50},
                {'date': '2024-01-02', 'cumulativePnl': 80, 'pnl': 30},
                {'date': '2024-02-29', 'cumulativePnl': 100, 'pnl': 20},
              ],
            },
          },
        ),
      );
      await tap(t, find.byKey(const ValueKey('history-range-YTD')));
      expect(find.text('YTD 2024 · through 2024-02-29'), findsOneWidget);
      expect(find.text('2024-02-29 · +30.00%'), findsOneWidget);
      expect(find.textContaining('Partial history:'), findsNothing);
      await tap(t, find.byKey(const ValueKey('history-metric-realized')));
      expect(find.text('2024-02-29 · +5.00%'), findsOneWidget);
      expect(find.textContaining('USD 50'), findsNothing);
      expect(t.takeException(), isNull);
    },
  );
  testWidgets(
    'YTD without a year-end baseline explicitly shows partial available history',
    (t) async {
      await mount(
        t,
        PortfolioAccountValueChart(
          palette: Palette(false),
          currency: 'USD',
          rows: const [
            {'date': '2026-03-01', 'nav': 1000},
            {'date': '2026-09-01', 'nav': 1100},
          ],
        ),
      );
      await tap(t, find.byKey(const ValueKey('history-range-YTD')));
      expect(
        find.textContaining('Partial history: no year-end baseline.'),
        findsOneWidget,
      );
      expect(find.text('2026-09-01 · USD 1,100'), findsOneWidget);
    },
  );
  testWidgets(
    'TTM dividends use Sharadar holding estimates with dated provenance',
    (t) async {
      await mount(t, donut());
      expect(
        find.byKey(const ValueKey('allocation-legend-AAA')),
        findsOneWidget,
      );
      await tap(t, find.byKey(const ValueKey('allocation-income')));
      expect(find.byKey(const ValueKey('allocation-legend-AAA')), findsNothing);
      expect(
        find.byKey(const ValueKey('allocation-legend-div-AAA')),
        findsOneWidget,
      );
      expect(
        find.text(
          'Sharadar trailing 12 months · 2025-09-09 → 2026-09-09 · 3/3 holdings covered',
        ),
        findsOneWidget,
      );
      await tap(t, find.byKey(const ValueKey('allocation-legend-div-AAA')));
      expect(detail(t), contains('AAA · Dividends · 60.0% · USD 60'));
      expect(detail(t), contains('100 current shares × USD 0.60 TTM / share'));
      await tap(t, find.text('Income type'));
      expect(
        find.byKey(const ValueKey('allocation-legend-dividends')),
        findsOneWidget,
      );
      await tap(t, find.byKey(const ValueKey('allocation-position')));
      expect(
        find.byKey(const ValueKey('allocation-legend-AAA')),
        findsOneWidget,
      );
      expect(t.takeException(), isNull);
    },
  );
  testWidgets('all four allocation controls stay on one horizontal rail', (
    t,
  ) async {
    await mount(t, donut(), size: const Size(900, 1000));
    final keys = [
      const ValueKey('allocation-position'),
      const ValueKey('allocation-income'),
      const ValueKey('allocation-breakdown-primary'),
      const ValueKey('allocation-breakdown-secondary'),
    ];
    final tops = keys
        .map((key) => t.getTopLeft(find.byKey(key)).dy)
        .toList(growable: false);
    expect(tops.toSet().length, 1);
    expect(find.text('TTM dividends'), findsOneWidget);
    expect(t.takeException(), isNull);
  });
  for (final hidden in [false, true]) {
    testWidgets(
      'donut hover updates slice/readout, mouse exit restores pinned selection; privacy=$hidden',
      (t) async {
        await mount(t, donut(hidden: hidden));
        await tap(t, find.byKey(const ValueKey('allocation-income')));
        await tap(t, find.byKey(const ValueKey('allocation-legend-div-BBB')));
        final pointer = await t.createGesture(kind: PointerDeviceKind.mouse);
        await pointer.addPointer(location: Offset.zero);
        final ring = find.byKey(const ValueKey('portfolio-allocation-donut'));
        final size = t.getSize(ring).width;
        await pointer.moveTo(
          t.getCenter(ring) +
              Offset((size / 2 - 14) * .707, -(size / 2 - 14) * .707),
        );
        await t.pumpAndSettle();
        expect(detail(t), contains('AAA · Dividends · 60.0%'));
        expect(detail(t).contains('USD 60'), !hidden);
        await pointer.moveTo(const Offset(5, 5));
        await t.pumpAndSettle();
        expect(detail(t), contains('BBB · Dividends · 30.0%'));
        if (hidden) {
          expect(
            t
                .widgetList<Text>(find.byType(Text))
                .any((w) => (w.data ?? '').contains('USD')),
            false,
          );
          expect(
            t
                .widgetList<Tooltip>(find.byType(Tooltip))
                .any((w) => (w.message ?? '').contains('USD')),
            false,
          );
        }
        await pointer.removePointer();
        expect(t.takeException(), isNull);
      },
    );
  }
  testWidgets('missing and zero income states never substitute holding weights', (
    t,
  ) async {
    await mount(t, donut(income: {}));
    await tap(t, find.byKey(const ValueKey('allocation-income')));
    expect(
      find.textContaining('Trailing dividend facts are unavailable'),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('portfolio-allocation-donut')),
      findsNothing,
    );
    await mount(
      t,
      donut(
        income: {
          'status': 'ready',
          'annualAmount': 0,
          'grossReceived': 0,
          'byType': [],
          'byInstrument': [],
        },
      ),
    );
    expect(
      find.text(
        'No positive Sharadar dividend events were reported in the trailing 12 months.',
      ),
      findsOneWidget,
    );
  });
  for (final lang in AppLanguage.values) {
    testWidgets('income and source modes fit mobile 150% text ${lang.name}', (
      t,
    ) async {
      await mount(
        t,
        donut(hidden: true),
        size: const Size(390, 844),
        lang: lang,
        scale: 1.5,
      );
      await tap(t, find.byKey(const ValueKey('allocation-income')));
      await tap(t, find.byKey(const ValueKey('allocation-legend-div-BBB')));
      expect(t.takeException(), isNull);
      await tap(t, find.text(lang == AppLanguage.en ? 'Income type' : '收入类型'));
      await tap(
        t,
        find.text(lang == AppLanguage.en ? 'Dividend holdings' : '股息来源持仓'),
      );
      expect(t.takeException(), isNull);
    });
  }

  testWidgets(
    'confirmed passive income visualizes dividends and expired short calls, isolating pending short calls and respecting privacy',
    (t) async {
      final fixture = <String, dynamic>{
        'status': 'ready',
        'fromDate': '2026-01-01',
        'toDate': '2026-03-31',
        'totalConfirmed': 1000,
        'dividends': {
          'status': 'ready',
          'grossAmount': 300,
          'withholdingTax': -45,
          'netAmount': 255,
          'eventCount': 4,
        },
        'expiredCalls': {
          'status': 'ready',
          'amount': 700,
          'settlementCount': 3,
          'contractCount': 5,
        },
        'monthly': [
          {
            'month': '2026-01',
            'dividends': 100,
            'expiredCalls': 200,
            'total': 300,
            'dividendCount': 1,
            'callCount': 1,
          },
          {
            'month': '2026-02',
            'dividends': 0,
            'expiredCalls': 250,
            'total': 250,
            'dividendCount': 0,
            'callCount': 2,
          },
          {
            'month': '2026-03',
            'dividends': 200,
            'expiredCalls': 250,
            'total': 450,
            'dividendCount': 3,
            'callCount': 2,
          },
        ],
        'byTicker': [
          {
            'ticker': 'QQQ',
            'dividends': 200,
            'expiredCalls': 500,
            'total': 700,
            'share': 0.7,
          },
          {
            'ticker': 'NVDA',
            'dividends': 100,
            'expiredCalls': 200,
            'total': 300,
            'share': 0.3,
          },
        ],
        'recentEvents': [
          {
            'date': '2026-03-20',
            'ticker': 'QQQ',
            'kind': 'expired_call',
            'strike': 680,
            'amount': 250,
          },
          {
            'date': '2026-03-15',
            'ticker': 'QQQ',
            'kind': 'dividend',
            'amount': 200,
          },
        ],
        'pendingShortCalls': {
          'count': 1,
          'totalContracts': 2,
          'collectedPremium': 180,
          'confirmed': false,
          'rows': [
            {
              'ticker': 'PLTR',
              'strike': 250,
              'expiry': '2026-04-17',
              'contracts': 2,
            },
          ],
        },
      };

      await mount(
        t,
        PortfolioPassiveIncomeCard(
          passiveIncome: fixture,
          currency: 'USD',
          palette: Palette(false),
          hideAmounts: false,
        ),
      );
      expect(find.text('Confirmed passive income'), findsOneWidget);
      expect(find.text('USD 1,000'), findsOneWidget);
      expect(find.text('USD 700'), findsWidgets);
      expect(find.text('USD 300'), findsWidgets);
      expect(
        find.byKey(const ValueKey('passive-pending-short-calls')),
        findsOneWidget,
      );
      expect(find.textContaining('PLTR 250C · 2026-04-17 ×2'), findsOneWidget);

      await tap(t, find.byKey(const ValueKey('passive-income-ledger-toggle')));
      expect(find.textContaining('QQQ · Expired Short Call'), findsOneWidget);

      // Privacy mode hides all currency figures, strikes, and contract counts
      await mount(
        t,
        PortfolioPassiveIncomeCard(
          passiveIncome: fixture,
          currency: 'USD',
          palette: Palette(false),
          hideAmounts: true,
        ),
        size: const Size(390, 844),
        lang: AppLanguage.zh,
        scale: 1.4,
      );
      expect(find.text('已收被动收入（已确认）'), findsOneWidget);
      expect(find.text('70.0%'), findsWidgets);
      expect(find.text('30.0%'), findsWidgets);
      expect(find.textContaining('USD'), findsNothing);
      expect(find.textContaining('250C'), findsNothing);
      expect(t.takeException(), isNull);
    },
  );

  testWidgets(
    'annual dropdown, same-period YoY comparison, and distinct call vs dividend colors work across years',
    (t) async {
      for (final p in [Palette(false), Palette(true)]) {
        expect(passiveCallColor(p), isNot(equals(passiveDividendColor(p))));
      }

      final multiYear = {
        'status': 'ready',
        'fromDate': '2025-01-01',
        'toDate': '2026-06-30',
        'totalConfirmed': 1580,
        'dividends': {
          'status': 'ready',
          'grossAmount': 450,
          'withholdingTax': -45,
          'netAmount': 405,
          'eventCount': 3,
        },
        'expiredCalls': {
          'status': 'ready',
          'amount': 1130,
          'settlementCount': 3,
          'contractCount': 4,
        },
        'availableYears': ['2026', '2025'],
        'annual': {
          '2026': {
            'year': '2026',
            'fromDate': '2026-01-01',
            'toDate': '2026-06-30',
            'isFullYear': false,
            'isYtd': true,
            'totalConfirmed': 600,
            'dividends': {
              'grossAmount': 150,
              'withholdingTax': -15,
              'netAmount': 135,
              'eventCount': 1,
            },
            'expiredCalls': {
              'amount': 450,
              'settlementCount': 1,
              'contractCount': 2,
            },
            'monthly': [
              for (var m = 1; m <= 12; m++)
                {
                  'month': '2026-${m.toString().padLeft(2, '0')}',
                  'covered': m <= 6,
                  'dividends': m == 3 ? 150 : 0,
                  'expiredCalls': m == 2 ? 450 : 0,
                  'total': m == 2 ? 450 : (m == 3 ? 150 : 0),
                  'dividendCount': m == 3 ? 1 : 0,
                  'callCount': m == 2 ? 2 : 0,
                  'priorYearMonth': '2025-${m.toString().padLeft(2, '0')}',
                  'priorYearCovered': true,
                  'priorYearDividends': m == 3 ? 120 : 0,
                  'priorYearCalls': m == 2 ? 280 : 0,
                  'priorYearTotal': m == 2 ? 280 : (m == 3 ? 120 : 0),
                },
            ],
            'byTicker': [
              {
                'ticker': 'NVDA',
                'dividends': 0,
                'expiredCalls': 450,
                'total': 450,
                'share': 0.75,
              },
              {
                'ticker': 'QQQ',
                'dividends': 150,
                'expiredCalls': 0,
                'total': 150,
                'share': 0.25,
              },
            ],
            'recentEvents': [
              {
                'date': '2026-03-15',
                'ticker': 'QQQ',
                'kind': 'dividend',
                'amount': 150,
              },
              {
                'date': '2026-02-20',
                'ticker': 'NVDA',
                'kind': 'expired_call',
                'strike': 260,
                'amount': 450,
              },
            ],
            'yoy': {
              'status': 'full_same_period',
              'priorYear': '2025',
              'currentFrom': '2026-01-01',
              'currentTo': '2026-06-30',
              'priorFrom': '2025-01-01',
              'priorTo': '2025-06-30',
              'currentTotal': 600,
              'priorTotal': 400,
              'deltaTotal': 200,
              'pctTotal': 0.5,
              'currentCalls': 450,
              'priorCalls': 280,
              'deltaCalls': 170,
              'pctCalls': 170 / 280,
              'currentDividends': 150,
              'priorDividends': 120,
              'deltaDividends': 30,
              'pctDividends': 0.25,
            },
          },
          '2025': {
            'year': '2025',
            'fromDate': '2025-01-01',
            'toDate': '2025-12-31',
            'isFullYear': true,
            'isYtd': false,
            'totalConfirmed': 980,
            'dividends': {
              'grossAmount': 300,
              'withholdingTax': -30,
              'netAmount': 270,
              'eventCount': 2,
            },
            'expiredCalls': {
              'amount': 680,
              'settlementCount': 2,
              'contractCount': 2,
            },
            'monthly': [
              for (var m = 1; m <= 12; m++)
                {
                  'month': '2025-${m.toString().padLeft(2, '0')}',
                  'covered': true,
                  'dividends': m == 3 ? 120 : (m == 9 ? 180 : 0),
                  'expiredCalls': m == 2 ? 280 : (m == 11 ? 400 : 0),
                  'total': m == 2
                      ? 280
                      : (m == 3 ? 120 : (m == 9 ? 180 : (m == 11 ? 400 : 0))),
                  'priorYearCovered': false,
                  'priorYearTotal': 0,
                },
            ],
            'byTicker': [
              {
                'ticker': 'NVDA',
                'dividends': 0,
                'expiredCalls': 680,
                'total': 680,
                'share': 680 / 980,
              },
              {
                'ticker': 'QQQ',
                'dividends': 300,
                'expiredCalls': 0,
                'total': 300,
                'share': 300 / 980,
              },
            ],
            'recentEvents': [
              {
                'date': '2025-11-21',
                'ticker': 'NVDA',
                'kind': 'expired_call',
                'strike': 220,
                'amount': 400,
              },
            ],
            'yoy': {'status': 'prior_year_unavailable', 'priorYear': '2024'},
          },
        },
        'monthly': [
          {'month': '2025-02', 'dividends': 0, 'expiredCalls': 280, 'total': 280},
          {'month': '2025-03', 'dividends': 120, 'expiredCalls': 0, 'total': 120},
          {'month': '2025-09', 'dividends': 180, 'expiredCalls': 0, 'total': 180},
          {'month': '2025-11', 'dividends': 0, 'expiredCalls': 400, 'total': 400},
          {'month': '2026-02', 'dividends': 0, 'expiredCalls': 450, 'total': 450},
          {'month': '2026-03', 'dividends': 150, 'expiredCalls': 0, 'total': 150},
        ],
        'byTicker': [
          {
            'ticker': 'NVDA',
            'dividends': 0,
            'expiredCalls': 1130,
            'total': 1130,
            'share': 1130 / 1580,
          },
          {
            'ticker': 'QQQ',
            'dividends': 450,
            'expiredCalls': 0,
            'total': 450,
            'share': 450 / 1580,
          },
        ],
        'recentEvents': [],
        'pendingShortCalls': {'count': 0, 'rows': []},
      };

      await mount(
        t,
        PortfolioPassiveIncomeCard(
          passiveIncome: multiYear,
          currency: 'USD',
          palette: Palette(false),
          hideAmounts: false,
        ),
        lang: AppLanguage.zh,
      );

      // Defaults to 2026 (YTD) and shows +USD 200 (+50.0%) vs 2025 same period
      expect(find.text('USD 600'), findsOneWidget);
      expect(find.text('+USD 200'), findsOneWidget);
      expect(find.text('+50.0%'), findsOneWidget);
      expect(find.byKey(const ValueKey('passive-yoy-card')), findsOneWidget);

      // Switch dropdown to 2025 Full Year
      await tap(t, find.byKey(const ValueKey('passive-year-dropdown')));
      await tap(t, find.text('2025 全年').last);
      expect(find.text('USD 980'), findsOneWidget);
      expect(find.text('基准记录年'), findsOneWidget);

      // Switch dropdown to All years combined
      await tap(t, find.byKey(const ValueKey('passive-year-dropdown')));
      await tap(t, find.text('全部年份累计').last);
      expect(find.text('USD 1,580'), findsOneWidget);
      expect(find.text('共 2 个年度'), findsOneWidget);
      expect(t.takeException(), isNull);
    },
  );

  testWidgets(
    'confirmed passive income includes Call & Put TP/SL (including negative months and negative tickers)',
    (t) async {
      final tpSlFixture = <String, dynamic>{
        'status': 'ready',
        'fromDate': '2026-01-01',
        'toDate': '2026-03-31',
        'totalConfirmed': 490,
        'dividends': {
          'status': 'ready',
          'grossAmount': 115,
          'withholdingTax': -15,
          'netAmount': 100,
          'eventCount': 2,
        },
        'options': {
          'status': 'ready',
          'amount': 375,
          'callAmount': 315,
          'putAmount': 60,
          'settlementCount': 5,
          'contractCount': 7,
          'winCount': 3,
          'lossCount': 2,
        },
        'expiredCalls': {
          'status': 'ready',
          'amount': 375,
          'settlementCount': 5,
          'contractCount': 7,
        },
        'monthly': [
          {
            'month': '2026-01',
            'dividends': 115,
            'callPnl': 225,
            'putPnl': 180,
            'optionsPnl': 405,
            'expiredCalls': 405,
            'total': 520,
            'dividendCount': 2,
            'callCount': 2,
            'putCount': 1,
            'optionCount': 3,
          },
          {
            'month': '2026-02',
            'dividends': 0,
            'callPnl': 90,
            'putPnl': -120,
            'optionsPnl': -30,
            'expiredCalls': -30,
            'total': -30,
            'dividendCount': 0,
            'callCount': 1,
            'putCount': 1,
            'optionCount': 2,
          },
        ],
        'byTicker': [
          {
            'ticker': 'NVDA',
            'dividends': 0,
            'callPnl': 240,
            'putPnl': 0,
            'optionsPnl': 240,
            'total': 240,
          },
          {
            'ticker': 'SPCX',
            'dividends': 0,
            'callPnl': 0,
            'putPnl': 180,
            'optionsPnl': 180,
            'total': 180,
          },
          {
            'ticker': 'QQQ',
            'dividends': 0,
            'callPnl': -15,
            'putPnl': -120,
            'optionsPnl': -135,
            'total': -135,
          },
        ],
        'recentEvents': [
          {
            'date': '2026-02-10',
            'ticker': 'QQQ',
            'kind': 'put_sl',
            'right': 'P',
            'strike': 550,
            'amount': -120,
          },
          {
            'date': '2026-02-05',
            'ticker': 'GOOG',
            'kind': 'call_tp',
            'right': 'C',
            'strike': 400,
            'amount': 90,
          },
        ],
        'pendingShortCalls': {'count': 0, 'rows': []},
        'pendingShortPuts': {'count': 0, 'rows': []},
      };

      await mount(
        t,
        PortfolioPassiveIncomeCard(
          passiveIncome: tpSlFixture,
          currency: 'USD',
          palette: Palette(false),
          hideAmounts: false,
        ),
        lang: AppLanguage.zh,
      );

      expect(find.text('期权已实现净盈亏（Call/Put）'), findsOneWidget);
      expect(find.text('USD 490'), findsOneWidget);
      expect(find.text('USD 375'), findsOneWidget);
      expect(
        find.textContaining('Call +USD 315 · Put +USD 60'),
        findsOneWidget,
      );
      // Negative net ticker (QQQ -USD 135) must be rendered visibly, never filtered out
      expect(find.text('-USD 135'), findsOneWidget);

      await tap(t, find.byKey(const ValueKey('passive-income-ledger-toggle')));
      expect(find.text('Put 止损'), findsOneWidget);
      expect(find.text('Call 止盈'), findsOneWidget);
      expect(find.text('-USD 120'), findsOneWidget);
      expect(find.text('+USD 90'), findsOneWidget);
      expect(t.takeException(), isNull);
    },
  );

  testWidgets(
    'confirmed passive income includes net bond coupons alongside dividends and options',
    (t) async {
      final bondFixture = <String, dynamic>{
        'status': 'ready',
        'fromDate': '2026-01-01',
        'toDate': '2026-03-31',
        'totalConfirmed': 566,
        'dividends': {
          'status': 'ready',
          'grossAmount': 115,
          'withholdingTax': -15,
          'netAmount': 100,
          'eventCount': 2,
        },
        'bondInterest': {
          'status': 'ready',
          'amount': 76,
          'receivedAmount': 80,
          'paidAmount': -4,
          'netOfAccruedPaid': true,
          'eventCount': 2,
          'receivedCount': 1,
          'paidCount': 1,
        },
        'options': {
          'status': 'ready',
          'amount': 375,
          'callAmount': 315,
          'putAmount': 60,
          'settlementCount': 5,
          'contractCount': 7,
          'winCount': 3,
          'lossCount': 2,
        },
        'monthly': [
          {
            'month': '2026-01',
            'dividends': 115,
            'bondInterest': 76,
            'callPnl': 225,
            'putPnl': 180,
            'optionsPnl': 405,
            'total': 596,
            'dividendCount': 2,
            'bondInterestCount': 2,
            'callCount': 2,
            'putCount': 1,
            'optionCount': 3,
          },
          {
            'month': '2026-02',
            'dividends': 0,
            'bondInterest': 0,
            'callPnl': 90,
            'putPnl': -120,
            'optionsPnl': -30,
            'total': -30,
            'dividendCount': 0,
            'bondInterestCount': 0,
            'callCount': 1,
            'putCount': 1,
            'optionCount': 2,
          },
        ],
        'byTicker': [
          {
            'ticker': 'TII 2 3/8 02/15/55',
            'dividends': 0,
            'bondInterest': 76,
            'callPnl': 0,
            'putPnl': 0,
            'optionsPnl': 0,
            'total': 76,
          },
        ],
        'recentEvents': [
          {
            'date': '2026-02-15',
            'ticker': 'TII 2 3/8 02/15/55',
            'kind': 'bond_interest',
            'amount': 80,
          },
          {
            'date': '2026-01-10',
            'ticker': 'TII 2 3/8 02/15/55',
            'kind': 'bond_interest_paid',
            'amount': -4,
          },
        ],
        'pendingShortCalls': {'count': 0, 'rows': []},
        'pendingShortPuts': {'count': 0, 'rows': []},
      };

      await mount(
        t,
        PortfolioPassiveIncomeCard(
          passiveIncome: bondFixture,
          currency: 'USD',
          palette: Palette(false),
          hideAmounts: false,
        ),
        lang: AppLanguage.zh,
      );

      expect(find.text('股息与债券票息'), findsOneWidget);
      expect(find.text('USD 566'), findsOneWidget);
      expect(find.text('USD 191'), findsOneWidget);
      expect(find.textContaining('债券票息'), findsWidgets);
      expect(find.textContaining('债息 USD 76'), findsWidgets);

      await tap(t, find.byKey(const ValueKey('passive-income-ledger-toggle')));
      expect(find.text('债息'), findsOneWidget);
      expect(find.text('应计息'), findsOneWidget);
      expect(find.text('+USD 80'), findsOneWidget);
      expect(find.text('-USD 4'), findsOneWidget);
      expect(t.takeException(), isNull);
    },
  );

  testWidgets(
    'TIPS bond schedule renders projected passive coupons on desktop ZH and mobile 390x844 EN with zero CJK leak',
    (t) async {
      final tipsScheduleFixture = <String, dynamic>{
        'status': 'history_required',
        'pendingShortCalls': {'count': 0, 'rows': []},
        'pendingShortPuts': {'count': 0, 'rows': []},
        'bondSchedule': {
          'count': 1,
          'tipsCount': 1,
          'totalParValue': 50000,
          'totalAdjustedPrincipal': 53379,
          'totalMarketValue': 54046,
          'totalInflationAccretion': 3379,
          'annualEstimatedCoupon': 1267.75,
          'monthlyEquivalent': 105.65,
          'weightedRealCoupon': 0.02375,
          'weightedRealYtm': 0.0235,
          'nextPayout': {'date': '2027-02-15', 'amount': 633.88, 'count': 1},
          'rows': [
            {
              'ticker': 'TIPS 2.375% 2055-02',
              'displayLabel': 'TIPS 2.375% 2055-02',
              'cusip': '912810UH9',
              'isTips': true,
              'indexRatio': 1.06758,
              'realYieldToMaturity': 0.0235,
              'nextCouponDate': '2027-02-15',
              'semiannualCoupon': 633.88,
              'annualEstimatedCoupon': 1267.75,
            },
          ],
        },
      };

      // Desktop ZH
      await mount(
        t,
        PortfolioPassiveIncomeCard(
          passiveIncome: tipsScheduleFixture,
          currency: 'USD',
          palette: Palette(false),
          hideAmounts: false,
        ),
        size: const Size(1280, 900),
        lang: AppLanguage.zh,
      );
      expect(find.byKey(const ValueKey('passive-bond-schedule')), findsOneWidget);
      expect(find.textContaining('TIPS / 债券预估被动票息'), findsOneWidget);
      expect(find.textContaining('CPI ×1.0676'), findsOneWidget);
      expect(find.textContaining('2027-02-15'), findsWidgets);
      expect(t.takeException(), isNull);

      // Mobile 390x844 EN — assert zero overflow & zero CJK characters
      await mount(
        t,
        PortfolioPassiveIncomeCard(
          passiveIncome: tipsScheduleFixture,
          currency: 'USD',
          palette: Palette(false),
          hideAmounts: false,
        ),
        size: const Size(390, 844),
        lang: AppLanguage.en,
      );
      expect(find.byKey(const ValueKey('passive-bond-schedule')), findsOneWidget);
      expect(find.textContaining('TIPS & bond coupon schedule'), findsOneWidget);
      final cjk = RegExp(r'[\u4e00-\u9fff]');
      for (final widget in t.widgetList<Text>(find.byType(Text))) {
        final s = widget.data ?? '';
        expect(cjk.hasMatch(s), isFalse, reason: 'Unexpected CJK in EN mode: $s');
      }
      expect(t.takeException(), isNull);
    },
  );
}
