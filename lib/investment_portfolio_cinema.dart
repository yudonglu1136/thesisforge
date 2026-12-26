part of 'main.dart';

/// Tab 4 · Zero-Model Personal Wealth & V5 Lifecycle Cockpit (`我的财富` v4.0).
///
/// Designed for registered users with ZERO legacy valuation model clutter:
///  - Configure 5 simple life inputs: 入金计划 / 年龄 / 收入 / 退休目标 / 退休年提取金额
///  - Automatic live tracking of:
///      1. Goal Completion (Retirement Target %, YTD Deposit Plan %, Implied SWR & 45Y Survival)
///      2. I/W Savings Engine Status (Phase 1 Accumulation vs Phase 2 Maturity Lock)
///      3. Leverage Signal (可提升杠杆 / 保持现状·禁新借 / 必须去杠杆 vs V5 Safety Cap & Dual-Gate)
///      4. Shield Signal (需要上盾 / 保持现有护盾 / 暂不上盾·抄底优先 — CTA + TIPS + Plan D)
///  - Clean Net Worth Curve (NAV vs Cumulative Net Deposits + Deposit Bars + Goal Gold Line)
///  - Clean Zero-Model Holdings List (click any stock -> Dynamic Financials & 13F),
///    Passive Income (Dividends + US TIPS Coupons + Options), and Native IBKR Flex Sync.
class InvestmentPortfolioCinemaPage extends StatefulWidget {
  const InvestmentPortfolioCinemaPage({
    super.key,
    required this.api,
    required this.palette,
    required this.asOf,
    required this.isAuthenticated,
    required this.userEmail,
    required this.onRequestLogin,
    required this.onLogout,
    required this.onOpenTickerSnapshot,
    required this.onJumpToFireTab,
    this.onJumpToPulseTab,
    this.onJumpToSmartMoneyTab,
    this.onOpenMcpConnector,
    required this.onLanguage,
    this.onSwitchAccount,
    this.onUpdatePassword,
    this.onCreatePairCode,
    this.onExploreGuru,
    this.prefillTargetNavUsd,
    this.prefillRetireAge,
    this.syncedPlan,
    this.refreshRevision = 0,
    this.onGoalsSaved,
  });

  final ApiClient api;
  final Palette palette;
  final String asOf;
  final bool isAuthenticated;
  final String userEmail;
  final VoidCallback onRequestLogin;
  final VoidCallback onLogout;
  final ValueChanged<String> onOpenTickerSnapshot;
  final VoidCallback onJumpToFireTab;
  final VoidCallback? onJumpToPulseTab;
  final VoidCallback? onJumpToSmartMoneyTab;
  final VoidCallback? onOpenMcpConnector;
  final ValueChanged<AppLanguage> onLanguage;
  final VoidCallback? onSwitchAccount;
  final Future<String?> Function(String newPassword)? onUpdatePassword;
  final Future<Map<String, dynamic>> Function()? onCreatePairCode;
  final ValueChanged<String>? onExploreGuru;
  final double? prefillTargetNavUsd;
  final int? prefillRetireAge;
  final Map<String, dynamic>? syncedPlan;
  final int refreshRevision;
  final VoidCallback? onGoalsSaved;

  @override
  State<InvestmentPortfolioCinemaPage> createState() =>
      _InvestmentPortfolioCinemaPageState();
}

class _InvestmentPortfolioCinemaPageState
    extends State<InvestmentPortfolioCinemaPage> {
  final GlobalKey _anonShareCardKey = GlobalKey();

  bool _loading = false;
  bool _syncingIbkr = false;
  String? _syncNotice;
  Map<String, dynamic>? _cockpit;
  Map<String, dynamic> _goals = {};
  List<Map<String, dynamic>> _manualDeposits = [];
  Map<String, dynamic>? _mePayload;
  Map<String, dynamic>? _ibkrConnection;
  Map<String, dynamic>? _passiveIncome;
  String _passiveCurrency = 'USD';

  String _chartRange = 'ALL'; // 'ALL' | 'YTD' | '1Y'
  String _wealthTag = 'overview'; // 'overview' | 'holdings' | 'allocation' | 'income' | 'settings'
  String _allocationGroup = 'holdings'; // 'holdings' | 'asset_class'
  String _holdingFilter = 'all'; // 'all' | 'equity' | 'cta' | 'tips' | 'options'
  final TextEditingController _holdingSearchCtrl = TextEditingController();
  String _holdingQuery = '';
  bool _hideAmounts = false;
  bool _exportingAnonPng = false;
  bool _syncedPrefillBannerDismissed = false;
  bool _showGuestSliders = false;
  bool _showFullV5Details = false;

  // Interactive Guest Home quick-tune overrides (lets cold visitors play on / in 1 second!)
  double? _demoNavOverrideUsd;
  double? _demoAnnualDepOverrideUsd;
  double? _demoRetireTargetOverrideUsd;

  // Quick 5-Input Personal Setup controllers (only used if not yet configured)
  late final _qsAgeCtrl = TextEditingController(text: '37');
  late final _qsRetireAgeCtrl = TextEditingController(
    text: '${widget.prefillRetireAge ?? 52}',
  );
  late final _qsIncomeCtrl = TextEditingController(text: '120000');
  late final _qsDepositPlanCtrl = TextEditingController(text: '60000');
  late final _qsRetireTargetCtrl = TextEditingController(
    text: widget.prefillTargetNavUsd != null
        ? widget.prefillTargetNavUsd!.round().toString()
        : '1500000',
  );
  late final _qsExpenseCtrl = TextEditingController(text: '60000');
  late final _qsCurrentNavCtrl = TextEditingController(text: '350000');
  bool _savingSetup = false;

  @override
  void initState() {
    super.initState();
    _hideAmounts = portfolioPrivacyMode.value;
    if (widget.isAuthenticated) {
      unawaited(_loadPrivateCockpit());
    } else {
      fireTelemetryEvent('portfolio_demo_view', tab: 'wealth');
    }
  }

  @override
  void didUpdateWidget(covariant InvestmentPortfolioCinemaPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.prefillTargetNavUsd != null &&
        widget.prefillTargetNavUsd != oldWidget.prefillTargetNavUsd) {
      _qsRetireTargetCtrl.text = widget.prefillTargetNavUsd!.round().toString();
      _syncedPrefillBannerDismissed = false;
    }
    if (widget.syncedPlan != null &&
        widget.syncedPlan?['revision'] != oldWidget.syncedPlan?['revision']) {
      _syncedPrefillBannerDismissed = true;
      if (widget.isAuthenticated) {
        _applyOptimisticSyncedPlan(widget.syncedPlan!);
        if (widget.syncedPlan?['silent'] != true) {
          _syncNotice = context.tr(
            '已从「退休规划」自动同步今年 NAV 达标线与入金计划 ✓',
            'Synced annual NAV target line & deposit plan from Retirement Plan',
          );
        }
        unawaited(_loadPrivateCockpit(silent: true, forceRefresh: true));
      }
    } else if (widget.isAuthenticated &&
        widget.refreshRevision != oldWidget.refreshRevision) {
      unawaited(_loadPrivateCockpit(silent: true, forceRefresh: true));
    }
    if (!oldWidget.isAuthenticated && widget.isAuthenticated) {
      unawaited(_loadPrivateCockpit());
    } else if (oldWidget.isAuthenticated && !widget.isAuthenticated) {
      setState(() {
        _cockpit = null;
        _goals = {};
        _manualDeposits = [];
        _mePayload = null;
        _ibkrConnection = null;
        _passiveIncome = null;
      });
    }
  }

  @override
  void dispose() {
    _qsAgeCtrl.dispose();
    _qsRetireAgeCtrl.dispose();
    _qsIncomeCtrl.dispose();
    _qsDepositPlanCtrl.dispose();
    _qsRetireTargetCtrl.dispose();
    _qsExpenseCtrl.dispose();
    _qsCurrentNavCtrl.dispose();
    _holdingSearchCtrl.dispose();
    super.dispose();
  }

  bool _isPassiveIncomeDisplayable(Map<String, dynamic>? pi) {
    if (pi == null || pi.isEmpty) return false;
    final st = text(pi['status']);
    if (st == 'ready' || st == 'partial') return true;
    if (asList(asMap(pi['bondSchedule'])['rows']).isNotEmpty) return true;
    if (asList(asMap(pi['pendingShortCalls'])['rows']).isNotEmpty) return true;
    if (asList(asMap(pi['pendingShortPuts'])['rows']).isNotEmpty) return true;
    return false;
  }

  void _applyOptimisticSyncedPlan(Map<String, dynamic> plan) {
    if (_cockpit == null) return;
    final nextCockpit = Map<String, dynamic>.from(_cockpit!);
    final nextSummary = Map<String, dynamic>.from(asMap(nextCockpit['summary']));
    final nextComp = Map<String, dynamic>.from(asMap(nextCockpit['completion']));
    final nextGoals = Map<String, dynamic>.from(_goals);

    final navCons = number(nextSummary['navConsolidatedUsd']) > 0
        ? number(nextSummary['navConsolidatedUsd'])
        : number(nextSummary['totalNavUsd']);
    final ytdDep = number(nextSummary['ytdDepositsUsd']);
    final targetCap = nullableNumber(plan['targetCapitalUsd']);
    final annualDep = nullableNumber(plan['annualDepositUsd']);
    final annualSpend = nullableNumber(plan['annualSpendUsd']);
    final expRet = nullableNumber(plan['expectedAnnualReturnPct']);
    final thisYearTarget = nullableNumber(plan['thisYearNavTargetUsd']);
    final futureDepCover = plan['futureDepositsCoverTarget'] == true;
    final rawThisYearTarget = nullableNumber(plan['rawThisYearNavTargetUsd']);
    final reqCagr = nullableNumber(plan['requiredCagrPct']);
    final ageVal = nullableNumber(plan['age'])?.round();
    final retireAgeVal = nullableNumber(plan['retireAge'])?.round();

    if (targetCap != null && targetCap > 0) {
      nextSummary['targetRetirementNavUsd'] = targetCap;
      nextGoals['targetRetirementNavUsd'] = targetCap;
      nextComp['retirementProgressPct'] =
          navCons > 0 ? double.parse((navCons / targetCap * 100).toStringAsFixed(1)) : 0.0;
    }
    if (annualDep != null && annualDep >= 0) {
      nextSummary['annualDepositPlanUsd'] = annualDep;
      nextGoals['annualDepositTargetUsd'] = annualDep;
      nextComp['annualDepositProgressPct'] =
          annualDep > 0 ? double.parse((ytdDep / annualDep * 100).toStringAsFixed(1)) : 0.0;
    }
    if (annualSpend != null && annualSpend > 0) {
      nextSummary['annualExpenseUsd'] = annualSpend;
      nextGoals['annualExpenseUsd'] = annualSpend;
      if (navCons > 100) {
        nextComp['currentSwrPct'] =
            double.parse((annualSpend / navCons * 100).toStringAsFixed(2));
      }
    }
    if (expRet != null) {
      nextGoals['expectedAnnualReturnPct'] = expRet;
      nextComp['expectedAnnualReturnPct'] = expRet;
      nextComp['glidepathCagrPct'] = expRet;
    }
    if (thisYearTarget != null && thisYearTarget >= 0) {
      nextComp['thisYearNavTargetUsd'] = thisYearTarget;
      nextComp['futureDepositsCoverTarget'] = futureDepCover || thisYearTarget <= 0;
      if (rawThisYearTarget != null) {
        nextComp['rawThisYearNavTargetUsd'] = rawThisYearTarget;
      }
      nextComp['thisYearNavProgressPct'] = (futureDepCover || thisYearTarget <= 0)
          ? 100.0
          : double.parse((navCons / thisYearTarget * 100).toStringAsFixed(1));
      nextComp['thisYearNavDeltaUsd'] = double.parse(
        (navCons - (rawThisYearTarget ?? thisYearTarget)).toStringAsFixed(2),
      );
    }
    if (reqCagr != null) {
      nextComp['requiredCagrPct'] = double.parse(reqCagr.toStringAsFixed(1));
    }
    if (ageVal != null) {
      nextGoals['age'] = ageVal;
      nextComp['age'] = ageVal;
    }
    if (retireAgeVal != null) {
      nextGoals['targetRetireAge'] = retireAgeVal;
      nextComp['targetRetireAge'] = retireAgeVal;
      if (ageVal != null) {
        nextComp['yearsToRetire'] = math.max(1, retireAgeVal - ageVal);
      }
    }

    nextCockpit['summary'] = nextSummary;
    nextCockpit['completion'] = nextComp;
    nextCockpit['goals'] = nextGoals;
    setState(() {
      _cockpit = nextCockpit;
      _goals = nextGoals;
    });
  }

  Future<void> _loadPrivateCockpit({
    bool silent = false,
    bool forceRefresh = false,
  }) async {
    if (!silent || _cockpit == null) {
      setState(() => _loading = true);
    }
    try {
      final cockpitPath = forceRefresh
          ? '/api/portfolio/wealth-cockpit?refresh=1'
          : '/api/portfolio/wealth-cockpit';
      final results = await Future.wait([
        widget.api
            .getJson(cockpitPath)
            .catchError((_) => <String, dynamic>{}),
        widget.api
            .getJson('/api/user/me')
            .catchError((_) => <String, dynamic>{}),
        widget.api
            .getJson('/api/portfolio/connection')
            .catchError((_) => <String, dynamic>{}),
      ]);
      if (!mounted) return;
      final ck = results[0];
      final me = results[1];
      final conn = results[2];

      Map<String, dynamic>? passive;
      String pCur = 'USD';
      final ckPassive = asMap(ck['passiveIncome']);
      if (_isPassiveIncomeDisplayable(ckPassive)) {
        passive = ckPassive;
        pCur = text(ckPassive['currency'], 'USD');
      }

      // Fallback to portfolio-analysis home group only when wealth-cockpit did not bundle passiveIncome
      if (passive == null && ck['hasIbkr'] == true) {
        final analysis = await widget.api
            .getJson(
              '/api/investment/portfolio-analysis?asOf=${widget.asOf}&riskFreeRate=0.04&scope=home',
            )
            .catchError((_) => <String, dynamic>{});
        if (!mounted) return;
        final groups = asList(analysis['groups']);
        for (final g in groups) {
          final gm = asMap(g);
          final homePi = asMap(asMap(gm['home'])['passiveIncome']);
          final pi = homePi.isNotEmpty ? homePi : asMap(gm['passiveIncome']);
          if (_isPassiveIncomeDisplayable(pi)) {
            passive = pi;
            pCur = text(gm['currency'], 'USD');
            break;
          }
        }
      }

      setState(() {
        _cockpit = ck.isNotEmpty ? ck : null;
        _goals = asMap(ck['goals']);
        _manualDeposits = asList(ck['manualDeposits']).map(asMap).toList();
        _mePayload = me.isNotEmpty ? me : null;
        _ibkrConnection = conn.isNotEmpty ? conn : null;
        _passiveIncome = passive;
        _passiveCurrency = pCur;
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _loading = false);
    }
  }

  Future<void> _syncIbkrNow() async {
    if (_syncingIbkr) return;
    setState(() {
      _syncingIbkr = true;
      _syncNotice = null;
    });
    try {
      await widget.api.postJson('/api/portfolio/sync', {});
      await _loadPrivateCockpit();
      if (!mounted) return;
      setState(() {
        _syncingIbkr = false;
        _syncNotice = context.tr('IBKR 持仓与净值已同步最新快照', 'IBKR snapshot synced');
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _syncingIbkr = false;
        _syncNotice = context.tr(
          'IBKR 同步受限或尚未配置，可在下方「券商同步」检查连接',
          'IBKR sync unavailable; check connection below',
        );
      });
    }
  }

  String _fmtMoney(
    double usd,
    AppCurrency currency,
    double usdcny, {
    bool compact = true,
    bool signed = false,
  }) {
    if (_hideAmounts) return '••••';
    return formatCinemaMoney(
      usd,
      currency,
      usdcny: usdcny,
      compact: compact,
      signed: signed,
    );
  }

  List<_WealthPoint> _buildSeries({required bool isDemo}) {
    if (isDemo) {
      return const [
        _WealthPoint('2025-09', 180000, 172000, 10000),
        _WealthPoint('2025-10', 194000, 182000, 10000),
        _WealthPoint('2025-11', 216000, 192000, 10000),
        _WealthPoint('2025-12', 238000, 204000, 12000),
        _WealthPoint('2026-01', 262000, 214000, 10000),
        _WealthPoint('2026-02', 251000, 224000, 10000),
        _WealthPoint('2026-03', 233000, 236000, 12000),
        _WealthPoint('2026-04', 254000, 248000, 12000),
        _WealthPoint('2026-05', 284000, 258000, 10000),
        _WealthPoint('2026-06', 312000, 270000, 12000),
        _WealthPoint('2026-07', 339000, 280000, 10000),
        _WealthPoint('2026-08', 328000, 290000, 10000),
        _WealthPoint('2026-09', 362000, 302000, 12000),
        _WealthPoint('2026-10', 389000, 314000, 12000),
        _WealthPoint('2026-11', 416000, 324000, 10000),
        _WealthPoint('2026-12', 442000, 336000, 12000),
      ];
    }

    final rawSeries = asList(_cockpit?['navSeries']);
    if (rawSeries.length >= 2) {
      final pts = rawSeries.map((r) {
        final m = asMap(r);
        final d = text(m['date']);
        return _WealthPoint(
          d.length >= 7 ? d.substring(0, 7) : d,
          number(m['nav']),
          number(m['cumDeposit']),
          number(m['depositBar']),
        );
      }).toList();
      return _applyRangeFilter(pts);
    }

    final pts = <_WealthPoint>[];
    final initNav = number(_goals['quickStartInitialNavUsd']);
    final initDep = number(_goals['quickStartCumulativeDepositUsd']);
    final initDate = text(_goals['quickStartDate'], widget.asOf);
    if (initNav > 0) {
      pts.add(_WealthPoint(initDate, initNav, initDep > 0 ? initDep : initNav, 0));
    }
    var runningDep = initDep > 0 ? initDep : initNav;
    var runningNav = initNav;
    for (final row in _manualDeposits) {
      final d = text(row['date']);
      final amt = number(row['amountUsd']);
      final kind = text(row['kind']);
      if (kind != 'snapshot') runningDep += amt;
      final explicitNav =
          row['navAfterUsd'] != null ? number(row['navAfterUsd']) : null;
      runningNav = (explicitNav != null && explicitNav > 0)
          ? explicitNav
          : math.max(0, runningNav + amt);
      pts.add(
        _WealthPoint(d, runningNav, runningDep, kind == 'snapshot' ? 0 : amt),
      );
    }
    if (pts.length == 1) {
      final p = pts.first;
      pts.insert(
        0,
        _WealthPoint(context.tr('期初', 'Start'), p.cumDeposit, p.cumDeposit, 0),
      );
    }
    return _applyRangeFilter(pts);
  }

  List<_WealthPoint> _applyRangeFilter(List<_WealthPoint> pts) {
    if (pts.length <= 2 || _chartRange == 'ALL') return pts;
    if (_chartRange == '1Y' && pts.length > 12) {
      return pts.sublist(pts.length - 12);
    }
    if (_chartRange == 'YTD') {
      final yr = DateTime.now().year.toString();
      final filtered = pts.where((p) => p.label.startsWith(yr)).toList();
      if (filtered.length >= 2) return filtered;
    }
    return pts;
  }

  Future<void> _submitQuickPlanSetup(
    AppCurrency currency,
    double usdcny, {
    required bool hasIbkr,
  }) async {
    double toUsd(String raw, double fallback) {
      final v = double.tryParse(raw.replaceAll(RegExp(r'[^0-9.]'), ''));
      if (v == null || !v.isFinite) return fallback;
      return currency == AppCurrency.cny ? v / usdcny : v;
    }

    final ageVal = double.tryParse(_qsAgeCtrl.text.trim()) ?? 37;
    final retireAgeVal = double.tryParse(_qsRetireAgeCtrl.text.trim()) ?? 52;
    final incomeUsd = toUsd(_qsIncomeCtrl.text, 120_000);
    final depPlanUsd = toUsd(_qsDepositPlanCtrl.text, 60_000);
    final retireTargetUsd = toUsd(_qsRetireTargetCtrl.text, 1_500_000);
    final expenseUsd = toUsd(_qsExpenseCtrl.text, 60_000);
    final initNavUsd = toUsd(_qsCurrentNavCtrl.text, 350_000);

    setState(() => _savingSetup = true);
    try {
      await widget.api.putJson('/api/portfolio/goals', {
        'age': ageVal.clamp(18, 85),
        'targetRetireAge': retireAgeVal.clamp(ageVal + 1, 95),
        'annualIncomeUsd': incomeUsd,
        'annualDepositTargetUsd': depPlanUsd,
        'monthlyDepositPlanUsd': depPlanUsd / 12.0,
        'targetRetirementNavUsd': retireTargetUsd,
        'expectedAnnualReturnPct': 10.0,
        'annualExpenseUsd': expenseUsd,
        if (!hasIbkr && initNavUsd > 0) ...{
          'quickStartInitialNavUsd': initNavUsd,
          'quickStartCumulativeDepositUsd': initNavUsd * 0.85,
          'quickStartDate': DateTime.now().toIso8601String().substring(0, 10),
        },
        'weeklyDigestEnabled': true,
      });
      fireTelemetryEvent('portfolio_quickstart', tab: 'wealth');
      fireTelemetryEvent('goal_saved', tab: 'wealth');
      if (!mounted) return;
      setState(() => _savingSetup = false);
      await _loadPrivateCockpit();
    } catch (_) {
      if (!mounted) return;
      setState(() => _savingSetup = false);
    }
  }

  Future<void> _applySyncedGoalFromPlan() async {
    if (widget.prefillTargetNavUsd == null) return;
    try {
      await widget.api.putJson('/api/portfolio/goals', {
        'targetRetirementNavUsd': widget.prefillTargetNavUsd,
        if (widget.prefillRetireAge != null)
          'targetRetireAge': widget.prefillRetireAge,
      });
      if (!mounted) return;
      setState(() => _syncedPrefillBannerDismissed = true);
      await _loadPrivateCockpit();
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final currency = context.displayCurrency;
    final usdcny = context.fxUsdCny;

    if (!widget.isAuthenticated) {
      return _buildDemoPreview(context, currency, usdcny);
    }

    if (_loading) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(42),
          child: CircularProgressIndicator(
            strokeWidth: 2.2,
            color: CinemaColors.mintGlow,
          ),
        ),
      );
    }

    final hasIbkr = _cockpit?['hasIbkr'] == true;
    final holdings = asList(_cockpit?['holdings']).map(asMap).toList();
    final hasPlanInputs =
        _goals['age'] != null ||
        _goals['annualIncomeUsd'] != null ||
        _goals['targetRetirementNavUsd'] != null ||
        _goals['annualDepositTargetUsd'] != null ||
        _goals['annualExpenseUsd'] != null;
    final wide = MediaQuery.sizeOf(context).width >= 960;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Snowball-style Horizontal Pill Tag Bar — 1 Screen = 1 Clean Focus!
        CinemaSegmentedTabs(
          selected: _wealthTag,
          items: [
            (
              id: 'overview',
              icon: Icons.dashboard_outlined,
              label: context.tr('总览', 'Overview'),
            ),
            (
              id: 'holdings',
              icon: Icons.view_list_rounded,
              label: context.tr(
                holdings.isNotEmpty ? '持仓 (${holdings.length})' : '持仓',
                holdings.isNotEmpty ? 'Holdings (${holdings.length})' : 'Holdings',
              ),
            ),
            (
              id: 'allocation',
              icon: Icons.donut_large_rounded,
              label: context.tr('配置分布', 'Allocation'),
            ),
            (
              id: 'income',
              icon: Icons.payments_outlined,
              label: context.tr('被动收入', 'Income'),
            ),
            (
              id: 'reconciliation',
              icon: Icons.fact_check_outlined,
              label: context.tr('往期对账', 'Reconcile'),
            ),
            (
              id: 'settings',
              icon: Icons.tune_rounded,
              label: context.tr('目标与同步', 'Sync & Plan'),
            ),
          ],
          onSelected: (next) {
            setState(() => _wealthTag = next);
            final ev = switch (next) {
              'holdings' => 'holdings_view',
              'allocation' => 'allocation_view',
              'income' => 'passive_income_view',
              'reconciliation' => 'reconcile_view',
              _ => null,
            };
            if (ev != null) fireTelemetryEvent(ev, tab: 'wealth');
          },
        ),
        if (_syncNotice != null) ...[
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: CinemaColors.mintGlow.withValues(alpha: 0.10),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                color: CinemaColors.mintGlow.withValues(alpha: 0.35),
              ),
            ),
            child: Text(
              _syncNotice!,
              style: const TextStyle(
                color: CinemaColors.mintGlow,
                fontSize: 12,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
        if (widget.prefillTargetNavUsd != null &&
            !_syncedPrefillBannerDismissed) ...[
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
            decoration: BoxDecoration(
              color: CinemaColors.mintGlow.withValues(alpha: 0.10),
              borderRadius: BorderRadius.circular(11),
              border: Border.all(
                color: CinemaColors.mintGlow.withValues(alpha: 0.4),
              ),
            ),
            child: Row(
              children: [
                const Icon(
                  Icons.sync_alt_rounded,
                  size: 16,
                  color: CinemaColors.mintGlow,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    context.tr(
                      '已从「退休规划」带入退休目标 ${formatCinemaMoney(widget.prefillTargetNavUsd!, currency, usdcny: usdcny, compact: true)}，是否同步应用？',
                      'Synced ${formatCinemaMoney(widget.prefillTargetNavUsd!, currency, usdcny: usdcny, compact: true)} target from Plan tab. Apply?',
                    ),
                    style: const TextStyle(
                      color: CinemaColors.text,
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: CinemaColors.mintGlow,
                    foregroundColor: const Color(0xFF04120D),
                    minimumSize: const Size(64, 30),
                  ),
                  onPressed: _applySyncedGoalFromPlan,
                  child: Text(
                    context.tr('应用目标', 'Apply'),
                    style: const TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
        const SizedBox(height: 14),

        if (_wealthTag == 'overview') ...[
          if (!hasPlanInputs) ...[
            _buildFiveInputSetupCard(context, currency, usdcny, hasIbkr: hasIbkr),
            const SizedBox(height: 14),
          ],
          _buildSnowballSignedInOverview(
            context,
            currency,
            usdcny,
            hasIbkr: hasIbkr,
            wide: wide,
          ),
        ] else if (_wealthTag == 'holdings')
          _buildCleanHoldingsSection(context, holdings, currency, usdcny)
        else if (_wealthTag == 'allocation')
          _buildSnowballAllocationSection(
            context,
            holdings,
            currency,
            usdcny,
            isDemo: false,
          )
        else if (_wealthTag == 'income')
          _buildPassiveIncomeSection(context)
        else if (_wealthTag == 'reconciliation')
          _buildReconciliationSection(
            context,
            currency,
            usdcny,
            isDemo: false,
          )
        else ...[
          _buildAccountHeaderStrip(context, hasIbkr: hasIbkr),
          const SizedBox(height: 12),
          _buildBrokerAndSettingsSection(
            context,
            currency,
            usdcny,
            hasIbkr: hasIbkr,
          ),
        ],
      ],
    );
  }

  /// Snowball-inspired ultra-clean Signed-In Wealth Overview:
  /// Flat Hero Net Worth -> 4 borderless hairline rows -> Breathing NAV Curve -> Ask Claude AI Bar.
  Widget _buildSnowballSignedInOverview(
    BuildContext context,
    AppCurrency currency,
    double usdcny, {
    required bool hasIbkr,
    required bool wide,
  }) {
    final sum = asMap(_cockpit?['summary']);
    final comp = asMap(_cockpit?['completion']);
    final iw = asMap(_cockpit?['iwStatus'] ?? _cockpit?['iw']);
    final lev = asMap(_cockpit?['leverageSignal'] ?? _cockpit?['leverage']);
    final shd = asMap(_cockpit?['shieldSignal'] ?? _cockpit?['shield']);

    final pts = _buildSeries(isDemo: false);
    final latest = pts.isNotEmpty
        ? pts.last
        : const _WealthPoint('Now', 0, 0, 0);
    final navCons = number(sum['totalNavUsd']) > 0
        ? number(sum['totalNavUsd'])
        : latest.nav;
    final profit = latest.nav - latest.cumDeposit;
    final returnPct =
        latest.cumDeposit > 0 ? (profit / latest.cumDeposit * 100) : 0.0;
    final ytdDep = number(sum['ytdDepositsUsd']);
    final planDep = number(sum['annualDepositPlanUsd']);
    final expRetPct = nullableNumber(
          comp['expectedAnnualReturnPct'] ?? _goals['expectedAnnualReturnPct'],
        ) ??
        10.0;
    final expRetLabel = expRetPct == expRetPct.roundToDouble()
        ? '${expRetPct.toStringAsFixed(0)}%'
        : '${expRetPct.toStringAsFixed(1)}%';
    final futureDepCover = comp['futureDepositsCoverTarget'] == true;
    final thisYearTargetUsd = nullableNumber(comp['thisYearNavTargetUsd']) ?? 0.0;
    final thisYearNavPct = futureDepCover || thisYearTargetUsd <= 0
        ? 100.0
        : (nullableNumber(comp['thisYearNavProgressPct']) ??
            (navCons / thisYearTargetUsd * 100));
    final depPct = number(comp['annualDepositProgressPct']);
    final iwPct = nullableNumber(iw['iwConsPct']) ??
        (planDep > 0 && navCons > 0 ? (planDep / navCons * 100.0) : 0.0);
    final curLev = nullableNumber(lev['currentLev']) ?? 1.0;
    final levTone = text(lev['tone'], 'amber');
    final levColor = levTone == 'coral'
        ? CinemaColors.coral
        : (levTone == 'mint' ? CinemaColors.mintGlow : CinemaColors.amber);
    final shdTone = text(shd['tone'], 'mint');
    final shdColor = shdTone == 'coral'
        ? CinemaColors.coral
        : (shdTone == 'amber'
            ? CinemaColors.amber
            : (shdTone == 'sky' ? CinemaColors.sky : CinemaColors.mintGlow));
    final ctaW = number(shd['ctaWeightPct']);
    final tipsW = number(shd['tipsWeightPct']);
    final passiveRawAnnual = nullableNumber(
      _passiveIncome?['totalConfirmed'] ??
          asMap(_passiveIncome?['summary'])['annualTotal'],
    );
    final tipsEstAnnual = nullableNumber(
      asMap(_passiveIncome?['bondSchedule'])['annualEstimatedCoupon'],
    );
    final passiveAnnual = passiveRawAnnual ??
        (tipsEstAnnual != null && tipsEstAnnual > 0 ? tipsEstAnnual : null);
    final passiveYield = nullableNumber(
          asMap(_passiveIncome?['summary'])['yieldPct'],
        ) ??
        (passiveAnnual != null && navCons > 0
            ? (passiveAnnual / navCons * 100.0)
            : null);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // 1. PURE FLAT SNOWBALL HERO NET WORTH (Zero heavy outer box!)
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    context.tr('当前净资产', 'Current value'),
                    style: const TextStyle(
                      color: CinemaColors.muted,
                      fontSize: 12.5,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    _fmtMoney(navCons, currency, usdcny),
                    style: const TextStyle(
                      color: CinemaColors.text,
                      fontSize: 33,
                      fontWeight: FontWeight.w900,
                      letterSpacing: -0.9,
                      height: 1.08,
                      fontFeatures: [FontFeature.tabularFigures()],
                    ),
                  ),
                ],
              ),
            ),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (hasIbkr)
                      InkWell(
                        borderRadius: BorderRadius.circular(8),
                        onTap: _syncingIbkr ? null : _syncIbkrNow,
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 4,
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              if (_syncingIbkr)
                                const SizedBox(
                                  width: 11,
                                  height: 11,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 1.8,
                                    color: CinemaColors.sky,
                                  ),
                                )
                              else
                                const Icon(
                                  Icons.sync_rounded,
                                  size: 13.5,
                                  color: CinemaColors.sky,
                                ),
                              const SizedBox(width: 4),
                              Text(
                                context.tr('立即同步', 'Sync now'),
                                style: const TextStyle(
                                  color: CinemaColors.sky,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    const SizedBox(width: 4),
                    InkWell(
                      borderRadius: BorderRadius.circular(999),
                      onTap: () {
                        setState(() => _hideAmounts = !_hideAmounts);
                        portfolioPrivacyMode.value = _hideAmounts;
                      },
                      child: Padding(
                        padding: const EdgeInsets.all(5),
                        child: Icon(
                          _hideAmounts
                              ? Icons.visibility_off_outlined
                              : Icons.visibility_outlined,
                          size: 17,
                          color: _hideAmounts
                              ? CinemaColors.lilac
                              : CinemaColors.muted,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 2),
                Text(
                  hasIbkr
                      ? context.tr('IBKR 实盘账本', 'IBKR Live Ledger')
                      : context.tr('云端财富账本', 'Cloud Ledger'),
                  style: const TextStyle(
                    color: CinemaColors.faint,
                    fontSize: 11,
                  ),
                ),
              ],
            ),
          ],
        ),
        const SizedBox(height: 10),

        // 2. RAZOR-CLEAN SNOWBALL HAIRLINE METRIC ROWS (Zero box-in-box clutter!)
        if (pts.length >= 2)
          CinemaFlatMetricRow(
            label: context.tr('累计净赚', 'Total profit'),
            value: _fmtMoney(profit, currency, usdcny, signed: true),
            valueColor: profit >= 0 ? CinemaColors.mintGlow : CinemaColors.coral,
            badge:
                '${profit >= 0 ? '▲' : '▼'} ${returnPct.abs().toStringAsFixed(2)}%',
            badgeColor: profit >= 0 ? CinemaColors.mintGlow : CinemaColors.coral,
          ),
        CinemaFlatMetricRow(
          label: context.tr(
            '今年按时退休达标线（预期 $expRetLabel 反推）',
            'On-Track Year-End NAV ($expRetLabel PV)',
          ),
          value: futureDepCover || thisYearTargetUsd <= 0
              ? context.tr('已提前达标', 'Ahead (\$0)')
              : _fmtMoney(thisYearTargetUsd, currency, usdcny),
          valueColor: futureDepCover ||
                  thisYearTargetUsd <= 0 ||
                  navCons >= thisYearTargetUsd
              ? CinemaColors.mintGlow
              : CinemaColors.amber,
          badge: futureDepCover || thisYearTargetUsd <= 0
              ? context.tr('提前锁定 ✓', 'Ahead ✓')
              : '${thisYearNavPct.toStringAsFixed(1)}%',
          badgeColor: futureDepCover ||
                  thisYearTargetUsd <= 0 ||
                  thisYearNavPct >= 100
              ? CinemaColors.mintGlow
              : CinemaColors.amber,
          onTap: widget.onJumpToFireTab,
        ),
        CinemaFlatMetricRow(
          label: context.tr('今年入金完成度', 'YTD Deposit Pace'),
          value:
              '${_fmtMoney(ytdDep, currency, usdcny)} / ${_fmtMoney(planDep, currency, usdcny)}',
          valueColor: CinemaColors.text,
          badge: '${depPct.toStringAsFixed(0)}%',
          badgeColor: CinemaColors.mintGlow,
          onTap: () => _showAddDepositDialog(context),
        ),
        CinemaFlatMetricRow(
          label: context.tr(
            '杠杆与上盾（I/W ${iwPct.toStringAsFixed(1)}%）',
            'Leverage · Shield (I/W ${iwPct.toStringAsFixed(1)}%)',
          ),
          value:
              '${curLev.toStringAsFixed(2)}x · CTA ${ctaW.toStringAsFixed(0)}%',
          valueColor: levColor,
          badge: context.tr(
            text(shd['headlineZh'], '护盾'),
            text(shd['headlineEn'], 'Shield'),
          ),
          badgeColor: shdColor,
          onTap: () => setState(() => _wealthTag = 'allocation'),
        ),
        CinemaFlatMetricRow(
          label: context.tr('被动收入（股息 + TIPS + 期权）', 'Passive income'),
          value: passiveAnnual != null
              ? _fmtMoney(
                  passiveAnnual,
                  currency,
                  usdcny,
                  signed: passiveAnnual < 0,
                )
              : 'TIPS ${tipsW.toStringAsFixed(0)}%',
          valueColor: passiveAnnual != null
              ? (passiveAnnual >= 0 ? CinemaColors.mintGlow : CinemaColors.coral)
              : CinemaColors.text,
          badge: passiveYield != null
              ? '${passiveYield.toStringAsFixed(2)}%'
              : context.tr('查看日历', 'Calendar'),
          badgeColor: passiveYield != null && passiveYield < 0
              ? CinemaColors.coral
              : CinemaColors.sky,
          showDivider: false,
          onTap: () => setState(() => _wealthTag = 'income'),
        ),
        const SizedBox(height: 14),

        // 3. BREATHING EDGE-TO-EDGE INTERACTIVE NET WORTH CURVE (Tight Y-axis + Full Hover Scrubber!)
        if (pts.length >= 2) ...[
          RepaintBoundary(
            key: _anonShareCardKey,
            child: _InteractiveWealthLedgerChart(
              points: pts,
              targetNavUsd: (!_hideAmounts && thisYearTargetUsd > 0)
                  ? thisYearTargetUsd
                  : null,
              targetLabelZh: '今年达标线',
              targetLabelEn: 'Year Line',
              currency: currency,
              usdcny: usdcny,
              hideAmounts: _hideAmounts,
              height: wide ? 315 : 255,
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              for (final r in const [
                ('YTD', 'YTD'),
                ('1Y', '1Y'),
                ('ALL', 'ALL'),
              ]) ...[
                InkWell(
                  borderRadius: BorderRadius.circular(8),
                  onTap: () => setState(() => _chartRange = r.$1),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: _chartRange == r.$1
                          ? const Color(0xFFEDF2F7)
                          : const Color(0xFF131B26),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      r.$2,
                      style: TextStyle(
                        color: _chartRange == r.$1
                            ? const Color(0xFF070C12)
                            : CinemaColors.muted,
                        fontSize: 11.5,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 7),
              ],
              const Spacer(),
              InkWell(
                key: const ValueKey('portfolio-anon-share-btn'),
                borderRadius: BorderRadius.circular(8),
                onTap: _exportingAnonPng
                    ? null
                    : () async {
                        final okMsg = context.tr(
                          '已导出脱敏净值曲线图（金额自动隐藏）',
                          'Exported anonymized wealth chart',
                        );
                        final failMsg = context.tr(
                          '当前环境不支持直接下载图片',
                          'PNG export requires browser',
                        );
                        final messenger = ScaffoldMessenger.maybeOf(context);
                        setState(() => _exportingAnonPng = true);
                        final prevHide = _hideAmounts;
                        setState(() => _hideAmounts = true);
                        await Future<void>.delayed(
                          const Duration(milliseconds: 60),
                        );
                        final ok = await exportCinemaWidgetToPng(
                          _anonShareCardKey,
                          'thesisforge-wealth-anon.png',
                        );
                        fireTelemetryEvent(
                          'share_card_export',
                          tab: 'wealth',
                          detail: 'anonymized',
                        );
                        if (!mounted) return;
                        setState(() {
                          _hideAmounts = prevHide;
                          _exportingAnonPng = false;
                        });
                        messenger?.showSnackBar(
                          SnackBar(content: Text(ok ? okMsg : failMsg)),
                        );
                      },
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                  child: Text(
                    context.tr('脱敏晒图', 'Anon PNG'),
                    style: const TextStyle(
                      color: CinemaColors.lilac,
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 4),
              InkWell(
                borderRadius: BorderRadius.circular(8),
                onTap: () => _showFivePlanSettingsDialog(context),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                  child: Text(
                    context.tr('调 5 项参数', 'Edit Plan'),
                    style: const TextStyle(
                      color: CinemaColors.muted,
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
        ],

        // 4. SNOWBALL SIGNATURE "ASK AI ABOUT YOUR PORTFOLIO >" BAR
        if (widget.onOpenMcpConnector != null) ...[
          CinemaAskAiBanner(
            label: context.tr(
              '用 Claude / MCP 审计我的组合与 13F 机构流向',
              'Ask Claude about your portfolio & 13F flows',
            ),
            subtitle: context.tr(
              '生成专属私有 Key，直连真实持仓体检（零券商凭证外泄）',
              'Personal MCP Key · Private portfolio 13F audit (zero broker tokens)',
            ),
            onTap: widget.onOpenMcpConnector!,
          ),
          const SizedBox(height: 14),
        ],

        // 5. FULL V5 LIFECYCLE COMMAND CENTER (Always open on wide Desktop; 1-tap expandable on Mobile!)
        if (!wide)
          InkWell(
            borderRadius: BorderRadius.circular(10),
            onTap: () =>
                setState(() => _showFullV5Details = !_showFullV5Details),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Row(
                children: [
                  Text(
                    context.tr(
                      '展开 V5 杠杆 / 上盾 / 下次入金详细指令',
                      'Detailed V5 Leverage, Shield & Deposit Signals',
                    ),
                    style: const TextStyle(
                      color: CinemaColors.muted,
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const Spacer(),
                  Icon(
                    _showFullV5Details
                        ? Icons.keyboard_arrow_up_rounded
                        : Icons.keyboard_arrow_down_rounded,
                    color: CinemaColors.muted,
                    size: 19,
                  ),
                ],
              ),
            ),
          ),
        if (wide || _showFullV5Details) ...[
          const SizedBox(height: 6),
          _buildAutomatedLifecycleCockpit(context, currency, usdcny),
        ],
      ],
    );
  }

  // ── GUEST DEMO PREVIEW (Snowball-Style 5-Tag Clean Showcase!) ────────────

  List<Map<String, dynamic>> _demoHoldingsForNav(double navUsd) {
    final specs = <({String t, String n, String c, double w, double pnlPct, double sh})>[
      (t: 'QQQ', n: 'Invesco QQQ Trust', c: 'equity', w: 46.0, pnlPct: 18.4, sh: 390),
      (t: 'NVDA', n: 'NVIDIA Corporation', c: 'equity', w: 16.5, pnlPct: 31.2, sh: 520),
      (t: 'MSFT', n: 'Microsoft Corporation', c: 'equity', w: 14.5, pnlPct: 14.8, sh: 150),
      (t: 'DBMF', n: 'iMGP DBi Managed Futures', c: 'cta', w: 11.0, pnlPct: 6.4, sh: 1820),
      (t: 'TIP', n: 'US Treasury TIPS 2034 (2.1%)', c: 'tips', w: 8.5, pnlPct: 3.1, sh: 350),
      (t: 'GOOGL', n: 'Alphabet Inc', c: 'equity', w: 3.5, pnlPct: 12.6, sh: 105),
    ];
    return specs.map((s) {
      final val = navUsd * (s.w / 100.0);
      final cost = val / (1.0 + s.pnlPct / 100.0);
      return <String, dynamic>{
        'ticker': s.t,
        'name': s.n,
        'assetClass': s.c,
        'marketValueUsd': val,
        'weightPct': s.w,
        'unrealizedPnlUsd': val - cost,
        'unrealizedPct': s.pnlPct,
        'quantity': s.sh,
        'couponRate': s.c == 'tips' ? 0.02125 : null,
        'maturity': s.c == 'tips' ? '2034-07-15' : '',
      };
    }).toList();
  }

  Widget _buildDemoPreview(
    BuildContext context,
    AppCurrency currency,
    double usdcny,
  ) {
    final wide = MediaQuery.sizeOf(context).width >= 900;
    final basePts = _buildSeries(isDemo: true);
    final sp = widget.syncedPlan;
    final baseLatest = basePts.last;
    final demoNavUsd = _demoNavOverrideUsd ??
        nullableNumber(sp?['currentNavUsd']) ??
        baseLatest.nav;
    final targetRetireUsd = _demoRetireTargetOverrideUsd ??
        nullableNumber(sp?['targetCapitalUsd']) ??
        widget.prefillTargetNavUsd ??
        2_500_000.0;
    final annualDepPlanUsd = _demoAnnualDepOverrideUsd ??
        nullableNumber(sp?['annualDepositUsd']) ??
        60_000.0;
    final demoExpRetPct =
        nullableNumber(sp?['expectedAnnualReturnPct']) ?? 10.0;
    final demoRetireYrs = (() {
      final a = nullableNumber(sp?['age'])?.round();
      final ra = nullableNumber(sp?['retireAge'])?.round();
      if (a != null && ra != null && ra > a) return (ra - a).clamp(1, 50);
      return 12;
    })();
    // Backward time-weighted present-value glidepath from Target Retirement NAV
    final computedYearTargetUsd = (() {
      final r = demoExpRetPct.clamp(0.0, 50.0) / 100.0;
      final tw = math.sqrt(1.0 + r);
      var req = targetRetireUsd;
      for (var i = 0; i < demoRetireYrs - 1; i++) {
        req = (req - annualDepPlanUsd * tw) / (1.0 + r);
      }
      return math.max(0.0, req.roundToDouble());
    })();
    final thisYearTargetUsd = (_demoNavOverrideUsd == null &&
            _demoAnnualDepOverrideUsd == null &&
            _demoRetireTargetOverrideUsd == null)
        ? (nullableNumber(sp?['thisYearNavTargetUsd']) ?? computedYearTargetUsd)
        : computedYearTargetUsd;
    final scaleFactor = baseLatest.nav > 0 ? demoNavUsd / baseLatest.nav : 1.0;
    final pts = scaleFactor == 1.0
        ? basePts
        : basePts
            .map(
              (p) => _WealthPoint(
                p.label,
                p.nav * scaleFactor,
                p.cumDeposit * scaleFactor,
                p.depositBar * scaleFactor,
              ),
            )
            .toList();
    final latest = pts.last;
    final demoProfit = latest.nav - latest.cumDeposit;
    final demoRetPct =
        latest.cumDeposit > 0 ? (demoProfit / latest.cumDeposit * 100.0) : 0.0;
    final demoYtdDepUsd = (annualDepPlanUsd * 0.867).roundToDouble();
    final annualNavPct = thisYearTargetUsd > 0
        ? (demoNavUsd / thisYearTargetUsd) * 100.0
        : 0.0;
    final annualDepPct = annualDepPlanUsd > 0
        ? (demoYtdDepUsd / annualDepPlanUsd) * 100.0
        : 0.0;
    final demoHoldings = _demoHoldingsForNav(demoNavUsd);
    final demoPassiveUsd = demoNavUsd * 0.0235;
    final isSyncedFromPlan = sp != null;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Snowball-style Horizontal Pill Tag Bar for instant clean browsing!
        CinemaSegmentedTabs(
          selected: _wealthTag,
          items: [
            (
              id: 'overview',
              icon: Icons.dashboard_outlined,
              label: context.tr('总览', 'Overview'),
            ),
            (
              id: 'holdings',
              icon: Icons.view_list_rounded,
              label: context.tr('持仓 (6)', 'Holdings'),
            ),
            (
              id: 'allocation',
              icon: Icons.donut_large_rounded,
              label: context.tr('配置分布', 'Allocation'),
            ),
            (
              id: 'income',
              icon: Icons.payments_outlined,
              label: context.tr('被动收入', 'Income'),
            ),
            (
              id: 'reconciliation',
              icon: Icons.fact_check_outlined,
              label: context.tr('往期对账', 'Reconcile'),
            ),
          ],
          onSelected: (next) {
            setState(() => _wealthTag = next);
            final ev = switch (next) {
              'holdings' => 'holdings_view',
              'allocation' => 'allocation_view',
              'income' => 'passive_income_view',
              'reconciliation' => 'reconcile_view',
              _ => null,
            };
            if (ev != null) fireTelemetryEvent(ev, tab: 'wealth');
          },
        ),
        const SizedBox(height: 12),

        // Compact Snowball Recap-style Top Banner (Preserves exact test keys!)
        Container(
          key: const ValueKey('portfolio-demo-banner'),
          padding: EdgeInsets.symmetric(
            horizontal: wide ? 16 : 13,
            vertical: wide ? 12 : 11,
          ),
          decoration: BoxDecoration(
            color: const Color(0xFF0E1520),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: CinemaColors.sky.withValues(alpha: 0.36),
              width: 1,
            ),
          ),
          child: Wrap(
            spacing: 10,
            runSpacing: 8,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 30,
                    height: 30,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: CinemaColors.mintGlow.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: const Icon(
                      Icons.auto_graph_rounded,
                      size: 16,
                      color: CinemaColors.mintGlow,
                    ),
                  ),
                  const SizedBox(width: 10),
                  ConstrainedBox(
                    constraints: BoxConstraints(maxWidth: wide ? 560 : 260),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          isSyncedFromPlan
                              ? context.tr(
                                  '已同步你的退休达标线 · 登录追踪真实持仓',
                                  'Retirement Plan Synced · Sign In for Real NAV',
                                )
                              : context.tr(
                                  '我的财富驾驶舱（样例演示）',
                                  'Wealth Home · Live Interactive Demo',
                                ),
                          style: const TextStyle(
                            color: CinemaColors.text,
                            fontSize: 13,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        Text(
                          context.tr(
                            '每天 3 秒看清今年 NAV 达标线、入金进度、杠杆与上盾指令',
                            'Track annual NAV line, deposit pace, leverage & shield in 3s',
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: CinemaColors.muted,
                            fontSize: 11.5,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  FilledButton(
                    key: const ValueKey('portfolio-demo-login-btn'),
                    style: FilledButton.styleFrom(
                      backgroundColor: CinemaColors.mintGlow,
                      foregroundColor: const Color(0xFF04120D),
                      padding: const EdgeInsets.symmetric(horizontal: 13),
                      minimumSize: const Size(0, 34),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(9),
                      ),
                    ),
                    onPressed: widget.onRequestLogin,
                    child: Text(
                      context.tr('登录追踪我的组合', 'Sign In Free'),
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  OutlinedButton(
                    key: const ValueKey('portfolio-demo-plan-btn'),
                    style: OutlinedButton.styleFrom(
                      side: BorderSide(
                        color: CinemaColors.sky.withValues(alpha: 0.5),
                      ),
                      foregroundColor: CinemaColors.sky,
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      minimumSize: const Size(0, 34),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(9),
                      ),
                    ),
                    onPressed: widget.onJumpToFireTab,
                    child: Text(
                      context.tr('算我的达标线 →', 'Simulate Plan →'),
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),

        if (_wealthTag == 'overview') ...[
          // 1. PURE FLAT SNOWBALL HERO NET WORTH (Zero heavy box borders!)
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      context.tr('当前净资产（样例）', 'Current value (demo)'),
                      style: const TextStyle(
                        color: CinemaColors.muted,
                        fontSize: 12.5,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      _fmtMoney(demoNavUsd, currency, usdcny),
                      style: const TextStyle(
                        color: CinemaColors.text,
                        fontSize: 33,
                        fontWeight: FontWeight.w900,
                        letterSpacing: -0.9,
                        height: 1.08,
                        fontFeatures: [FontFeature.tabularFigures()],
                      ),
                    ),
                  ],
                ),
              ),
              InkWell(
                key: const ValueKey('portfolio-guest-sliders-toggle'),
                borderRadius: BorderRadius.circular(999),
                onTap: () =>
                    setState(() => _showGuestSliders = !_showGuestSliders),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 11,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: (wide || _showGuestSliders)
                        ? CinemaColors.mintGlow.withValues(alpha: 0.14)
                        : const Color(0xFF131B26),
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(
                      color: (wide || _showGuestSliders)
                          ? CinemaColors.mintGlow.withValues(alpha: 0.45)
                          : Colors.white.withValues(alpha: 0.08),
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.tune_rounded,
                        size: 13.5,
                        color: CinemaColors.mintGlow,
                      ),
                      const SizedBox(width: 5),
                      Text(
                        context.tr('试算我的数字', 'Try My Numbers'),
                        style: const TextStyle(
                          color: CinemaColors.mintGlow,
                          fontSize: 11.5,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),

          // Expandable Interactive 3-Slider Strip (Auto-open on Desktop, 1-tap clean on Mobile!)
          if (wide || _showGuestSliders) ...[
            const SizedBox(height: 12),
            Container(
              key: const ValueKey('portfolio-guest-quick-tune'),
              padding: const EdgeInsets.fromLTRB(14, 10, 14, 6),
              decoration: BoxDecoration(
                color: const Color(0xFF0C121B),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: Colors.white.withValues(alpha: 0.07)),
              ),
              child: LayoutBuilder(
                builder: (_, c) {
                  final cols = c.maxWidth >= 740 ? 3 : 1;
                  final w = (c.maxWidth - (cols - 1) * 14) / cols;
                  return Wrap(
                    spacing: 14,
                    runSpacing: 4,
                    children: [
                      SizedBox(
                        width: w,
                        child: _guestMiniSlider(
                          label: context.tr('当前净资产', 'Current NAV'),
                          valueLabel: _fmtMoney(demoNavUsd, currency, usdcny),
                          value: demoNavUsd.clamp(50_000.0, 3_000_000.0),
                          min: 50_000.0,
                          max: 3_000_000.0,
                          divisions: 59,
                          accent: CinemaColors.mintGlow,
                          onChanged: (v) => setState(() => _demoNavOverrideUsd = v),
                        ),
                      ),
                      SizedBox(
                        width: w,
                        child: _guestMiniSlider(
                          label: context.tr('今年计划入金', 'Annual Savings'),
                          valueLabel: _fmtMoney(annualDepPlanUsd, currency, usdcny),
                          value: annualDepPlanUsd.clamp(10_000.0, 250_000.0),
                          min: 10_000.0,
                          max: 250_000.0,
                          divisions: 48,
                          accent: CinemaColors.sky,
                          onChanged: (v) =>
                              setState(() => _demoAnnualDepOverrideUsd = v),
                        ),
                      ),
                      SizedBox(
                        width: w,
                        child: _guestMiniSlider(
                          label: context.tr('目标退休本金', 'Retire Target'),
                          valueLabel: _fmtMoney(targetRetireUsd, currency, usdcny),
                          value: targetRetireUsd.clamp(500_000.0, 5_000_000.0),
                          min: 500_000.0,
                          max: 5_000_000.0,
                          divisions: 45,
                          accent: CinemaColors.amber,
                          onChanged: (v) =>
                              setState(() => _demoRetireTargetOverrideUsd = v),
                        ),
                      ),
                    ],
                  );
                },
              ),
            ),
          ],
          const SizedBox(height: 10),

          // 2. RAZOR-CLEAN SNOWBALL HAIRLINE METRIC ROWS (Zero heavy card grid!)
          CinemaFlatMetricRow(
            label: context.tr('累计净赚', 'Total profit'),
            value: _fmtMoney(demoProfit, currency, usdcny, signed: true),
            valueColor: CinemaColors.mintGlow,
            badge: '▲ ${demoRetPct.toStringAsFixed(1)}%',
            badgeColor: CinemaColors.mintGlow,
          ),
          CinemaFlatMetricRow(
            label: context.tr('今年 NAV 达标线', 'Annual NAV Target'),
            value: _fmtMoney(thisYearTargetUsd, currency, usdcny),
            valueColor: CinemaColors.amber,
            badge: '${annualNavPct.toStringAsFixed(1)}%',
            badgeColor: CinemaColors.amber,
            onTap: widget.onJumpToFireTab,
          ),
          CinemaFlatMetricRow(
            label: context.tr('今年入金完成度', 'YTD Deposit Pace'),
            value:
                '${_fmtMoney(demoYtdDepUsd, currency, usdcny)} / ${_fmtMoney(annualDepPlanUsd, currency, usdcny)}',
            valueColor: CinemaColors.text,
            badge: '${annualDepPct.toStringAsFixed(0)}%',
            badgeColor: CinemaColors.mintGlow,
          ),
          CinemaFlatMetricRow(
            label: context.tr('杠杆与上盾指令', 'Leverage · Shield'),
            value: '1.08x · CTA 11%',
            valueColor: CinemaColors.sky,
            badge: context.tr('补齐 CTA', 'Build CTA'),
            badgeColor: CinemaColors.coral,
            onTap: () => setState(() => _wealthTag = 'allocation'),
          ),
          CinemaFlatMetricRow(
            label: context.tr('被动收入（股息 + 期权 + TIPS）', 'Passive income (Div + Opt + TIPS)'),
            value: _fmtMoney(demoPassiveUsd, currency, usdcny),
            valueColor: CinemaColors.mintGlow,
            badge: '2.35%',
            badgeColor: CinemaColors.mintGlow,
            showDivider: false,
            onTap: () => setState(() => _wealthTag = 'income'),
          ),
          const SizedBox(height: 14),

          // 3. BREATHING EDGE-TO-EDGE INTERACTIVE NAV CURVE (Tight Y-axis + Full Hover Scrubber!)
          _InteractiveWealthLedgerChart(
            points: pts,
            targetNavUsd: (thisYearTargetUsd > 0 &&
                    thisYearTargetUsd <= latest.nav * 2.2)
                ? thisYearTargetUsd
                : null,
            targetLabelZh: '今年达标线',
            targetLabelEn: 'Year Line',
            currency: currency,
            usdcny: usdcny,
            hideAmounts: false,
            height: wide ? 315 : 255,
          ),
          const SizedBox(height: 16),

          // 4. SNOWBALL SIGNATURE "ASK ABOUT YOUR PORTFOLIO >" AI BAR
          if (widget.onOpenMcpConnector != null) ...[
            CinemaAskAiBanner(
              label: context.tr(
                '用 Claude / MCP 分析我的美股组合与 13F 机构',
                'Ask Claude about your portfolio & 13F flows',
              ),
              subtitle: context.tr(
                '8 大美股/13F/CTA 实时工具免登录直连 · 登录后支持私有持仓审计',
                '8 free live tools + optional Personal Key for private portfolio audit',
              ),
              onTap: widget.onOpenMcpConnector!,
            ),
            const SizedBox(height: 14),
          ],
        ] else if (_wealthTag == 'holdings')
          _buildCleanHoldingsSection(context, demoHoldings, currency, usdcny)
        else if (_wealthTag == 'allocation')
          _buildSnowballAllocationSection(
            context,
            demoHoldings,
            currency,
            usdcny,
            isDemo: true,
          )
        else if (_wealthTag == 'reconciliation')
          _buildReconciliationSection(
            context,
            currency,
            usdcny,
            isDemo: true,
          )
        else
          _buildGuestPassiveIncomePreview(
            context,
            demoPassiveUsd,
            currency,
            usdcny,
          ),
      ],
    );
  }

  /// Snowball Screen 3 (`Diversification`) Donut Ring + Thin Fill Progress Bars!
  Widget _buildSnowballAllocationSection(
    BuildContext context,
    List<Map<String, dynamic>> holdings,
    AppCurrency currency,
    double usdcny, {
    required bool isDemo,
  }) {
    const slicePalette = [
      Color(0xFF7C4DFF), // Snowball royal violet
      Color(0xFF5CE0B5), // Obsidian mint
      Color(0xFF64B5F6), // Snowball sky
      Color(0xFFA855F7), // Electric lilac
      Color(0xFFF2BC60), // Amber gold
      Color(0xFFEC7B8A), // Coral
      Color(0xFF38BDF8), // Cyan sky
      Color(0xFF34D399), // Emerald
      Color(0xFFF59E0B), // Warm amber
      Color(0xFFE879F9), // Orchid
      Color(0xFFFB7185), // Rose
      Color(0xFF94A3B8), // Cool slate
    ];

    final totalUsd = holdings.fold<double>(
      0,
      (s, h) => s + math.max(0.0, number(h['marketValueUsd'])),
    );
    final List<CinemaDonutSlice> slices = [];

    if (_allocationGroup == 'asset_class') {
      final byClass = <String, double>{};
      for (final h in holdings) {
        final cls = text(h['assetClass'], 'equity');
        byClass[cls] = (byClass[cls] ?? 0) + math.max(0.0, number(h['marketValueUsd']));
      }
      final defs = <({String k, String lbl, String sub, Color c})>[
        (k: 'equity', lbl: context.tr('权益', 'EQ'), sub: context.tr('美股核心成长与宽基', 'Core Equities & ETFs'), c: const Color(0xFF7C4DFF)),
        (k: 'cta', lbl: 'CTA', sub: context.tr('管理期货趋势对冲 (DBMF/KMLM)', 'Managed Futures Hedge'), c: CinemaColors.mintGlow),
        (k: 'tips', lbl: 'TIPS', sub: context.tr('美国抗通胀国债与固收', 'US Treasury TIPS'), c: CinemaColors.sky),
        (k: 'options', lbl: context.tr('期权', 'OPT'), sub: context.tr('尾部危机保护性 Put', 'Protective Tail Puts'), c: CinemaColors.amber),
      ];
      for (final d in defs) {
        final v = byClass[d.k] ?? 0;
        if (v <= 0) continue;
        slices.add(
          CinemaDonutSlice(
            id: d.k,
            label: d.lbl,
            subtitle: d.sub,
            valueUsd: v,
            pct: totalUsd > 0 ? (v / totalUsd * 100.0) : 0,
            color: d.c,
          ),
        );
      }
    } else {
      // Consolidate same-ticker rows defensively & show the ENTIRE holdings list (expandable when > 12)
      final byTicker = <String, ({String label, String name, double valueUsd})>{};
      for (final h in holdings) {
        final v = math.max(0.0, number(h['marketValueUsd']));
        if (v <= 0) continue;
        final tkr = text(h['ticker']).toUpperCase();
        final nm = text(h['name'], tkr);
        final key = tkr.isNotEmpty ? tkr : nm;
        final prev = byTicker[key];
        if (prev == null) {
          byTicker[key] = (label: tkr.isNotEmpty ? tkr : nm, name: nm, valueUsd: v);
        } else {
          byTicker[key] = (
            label: prev.label,
            name: prev.name.length >= nm.length ? prev.name : nm,
            valueUsd: prev.valueUsd + v,
          );
        }
      }
      final merged = byTicker.values.toList()
        ..sort((a, b) => b.valueUsd.compareTo(a.valueUsd));
      for (int i = 0; i < merged.length; i++) {
        final item = merged[i];
        slices.add(
          CinemaDonutSlice(
            id: item.label,
            label: item.label,
            subtitle: item.name,
            valueUsd: item.valueUsd,
            pct: totalUsd > 0 ? (item.valueUsd / totalUsd * 100.0) : 0,
            color: slicePalette[i % slicePalette.length],
          ),
        );
      }
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Snowball Screen 3 2-Way Segmented Pill Toggle ("By holdings" | "By asset class")
        Container(
          height: 36,
          padding: const EdgeInsets.all(3),
          decoration: BoxDecoration(
            color: const Color(0xFF131B26),
            borderRadius: BorderRadius.circular(999),
          ),
          child: Row(
            children: [
              for (final opt in [
                ('holdings', context.tr('按个股持仓', 'By holdings')),
                ('asset_class', context.tr('按资产大类', 'By asset class')),
              ])
                Expanded(
                  child: InkWell(
                    borderRadius: BorderRadius.circular(999),
                    onTap: () => setState(() => _allocationGroup = opt.$1),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 160),
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: _allocationGroup == opt.$1
                            ? Colors.white.withValues(alpha: 0.16)
                            : Colors.transparent,
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        opt.$2,
                        style: TextStyle(
                          color: _allocationGroup == opt.$1
                              ? CinemaColors.text
                              : CinemaColors.muted,
                          fontSize: 12.5,
                          fontWeight: _allocationGroup == opt.$1
                              ? FontWeight.w800
                              : FontWeight.w600,
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 18),
        if (slices.isEmpty)
          Center(
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 32),
              child: Text(
                context.tr(
                  '连接 IBKR 或录入持仓后自动展示环形分布',
                  'Connect IBKR to display portfolio diversification ring',
                ),
                style: const TextStyle(color: CinemaColors.muted, fontSize: 13),
              ),
            ),
          )
        else
          CinemaDonutAllocationView(
            slices: slices,
            centerTitle: context.tr(
              isDemo ? '样例总资产' : '总资产',
              isDemo ? 'Demo NAV' : 'Total NAV',
            ),
            centerValue: _fmtMoney(totalUsd, currency, usdcny),
            formatMoney: (v) => _fmtMoney(v, currency, usdcny),
            onSliceTap: (s) {
              if (_allocationGroup == 'holdings' &&
                  s.id != 'other' &&
                  s.id.isNotEmpty) {
                widget.onOpenTickerSnapshot(s.id);
              }
            },
          ),
      ],
    );
  }

  /// Snowball Screen 5 (`Calendar`) Clean Guest Passive Income Preview!
  /// Matches demo holdings (QQQ, NVDA, MSFT, DBMF, TIP, GOOGL) with steady
  /// dividends, TIPS coupons, Covered Call wins & Cash-Secured Put wins.
  Widget _buildGuestPassiveIncomePreview(
    BuildContext context,
    double annualUsd,
    AppCurrency currency,
    double usdcny,
  ) {
    // 12 steady positive months: (label, div+tips frac, call+put option frac) summing to 1.00
    final months = const [
      ('01', 0.032, 0.048),
      ('02', 0.012, 0.064),
      ('03', 0.056, 0.036),
      ('04', 0.034, 0.048),
      ('05', 0.014, 0.062),
      ('06', 0.058, 0.032),
      ('07', 0.044, 0.042),
      ('08', 0.012, 0.064),
      ('09', 0.056, 0.034),
      ('10', 0.034, 0.052),
      ('11', 0.014, 0.064),
      ('12', 0.064, 0.024),
    ];
    final maxFrac = months
        .map((m) => m.$2 + m.$3)
        .reduce(math.max);
    final divShare = annualUsd * 0.36;
    final callShare = annualUsd * 0.37;
    final putShare = annualUsd * 0.19;
    final tipsShare = annualUsd * 0.08;

    final sampleTrades = <({String ticker, String tagZh, String tagEn, String desc, double frac, Color color})>[
      (
        ticker: 'QQQ',
        tagZh: '卖 Call 到期赚',
        tagEn: 'Short Call Exp',
        desc: 'QQQ 715C · Covered',
        frac: 0.145,
        color: CinemaColors.mintGlow,
      ),
      (
        ticker: 'NVDA',
        tagZh: '卖 Call 止盈',
        tagEn: 'Short Call TP',
        desc: 'NVDA 165C · Covered',
        frac: 0.125,
        color: CinemaColors.mintGlow,
      ),
      (
        ticker: 'QQQ',
        tagZh: '卖 Put 到期赚',
        tagEn: 'Short Put Exp',
        desc: 'QQQ 615P · Cash-Secured',
        frac: 0.105,
        color: CinemaColors.amber,
      ),
      (
        ticker: 'GOOGL',
        tagZh: '卖 Put 止盈',
        tagEn: 'Short Put TP',
        desc: 'GOOGL 260P · Cash-Secured',
        frac: 0.085,
        color: CinemaColors.amber,
      ),
      (
        ticker: 'MSFT',
        tagZh: '卖 Call 到期赚',
        tagEn: 'Short Call Exp',
        desc: 'MSFT 495C · Covered',
        frac: 0.072,
        color: CinemaColors.mintGlow,
      ),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          context.tr('年化被动收入（样例 · 符合当前持仓）', 'Annual passive income (demo · holdings-matched)'),
          style: const TextStyle(color: CinemaColors.muted, fontSize: 12.5),
        ),
        const SizedBox(height: 3),
        Text(
          _fmtMoney(annualUsd, currency, usdcny),
          style: const TextStyle(
            color: CinemaColors.text,
            fontSize: 32,
            fontWeight: FontWeight.w900,
            letterSpacing: -0.8,
            fontFeatures: [FontFeature.tabularFigures()],
          ),
        ),
        const SizedBox(height: 10),
        CinemaFlatMetricRow(
          dotColor: CinemaColors.sky,
          label: context.tr('股票与 CTA 分红（QQQ / DBMF / MSFT）', 'Equity & CTA Dividends'),
          value: _fmtMoney(divShare, currency, usdcny),
          badge: '36%',
          badgeColor: CinemaColors.sky,
        ),
        CinemaFlatMetricRow(
          dotColor: CinemaColors.mintGlow,
          label: context.tr('卖 Call 备兑权利金（QQQ / NVDA / MSFT）', 'Covered Call Premiums'),
          value: _fmtMoney(callShare, currency, usdcny),
          badge: '37%',
          badgeColor: CinemaColors.mintGlow,
        ),
        CinemaFlatMetricRow(
          dotColor: CinemaColors.amber,
          label: context.tr('卖 Put 现金担保权利金（QQQ / NVDA / GOOGL）', 'Cash-Secured Put Premiums'),
          value: _fmtMoney(putShare, currency, usdcny),
          badge: '19%',
          badgeColor: CinemaColors.amber,
        ),
        CinemaFlatMetricRow(
          dotColor: CinemaColors.lilac,
          label: context.tr('美债 TIPS 半年票息（2034 TIPS）', 'US TIPS Coupons (2034)'),
          value: _fmtMoney(tipsShare, currency, usdcny),
          badge: '2.35% 综合',
          badgeColor: CinemaColors.mintGlow,
          showDivider: false,
        ),
        const SizedBox(height: 18),
        Row(
          children: [
            Text(
              context.tr('月度确认现金流（12 个月全正 · 稳定持续）', 'Monthly Confirmed Cashflow (12/12 Positive)'),
              style: const TextStyle(
                color: CinemaColors.muted,
                fontSize: 11.8,
                fontWeight: FontWeight.w700,
              ),
            ),
            const Spacer(),
            Container(
              width: 8,
              height: 8,
              decoration: BoxDecoration(
                color: CinemaColors.mintGlow,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            const SizedBox(width: 4),
            Text(
              context.tr('卖 Call/Put', 'Call/Put'),
              style: const TextStyle(color: CinemaColors.muted, fontSize: 10.5),
            ),
            const SizedBox(width: 10),
            Container(
              width: 8,
              height: 8,
              decoration: BoxDecoration(
                color: CinemaColors.sky,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            const SizedBox(width: 4),
            Text(
              context.tr('股息/债息', 'Div/TIPS'),
              style: const TextStyle(color: CinemaColors.muted, fontSize: 10.5),
            ),
          ],
        ),
        const SizedBox(height: 10),
        SizedBox(
          height: 146,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: months.map((m) {
              final totFrac = m.$2 + m.$3;
              final amt = annualUsd * totFrac;
              final totH = (totFrac / maxFrac * 102.0).clamp(24.0, 102.0);
              final optH = (totH * (m.$3 / totFrac)).clamp(8.0, totH - 6.0);
              final divH = math.max(6.0, totH - optH);
              return Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 2.5),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      Text(
                        _fmtMoney(amt, currency, usdcny),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: CinemaColors.faint,
                          fontSize: 9,
                          fontWeight: FontWeight.w700,
                          fontFeatures: [FontFeature.tabularFigures()],
                        ),
                      ),
                      const SizedBox(height: 4),
                      ClipRRect(
                        borderRadius: const BorderRadius.vertical(
                          top: Radius.circular(5),
                        ),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Container(
                              height: optH,
                              color: CinemaColors.mintGlow.withValues(alpha: 0.85),
                            ),
                            Container(
                              height: divH,
                              color: CinemaColors.sky.withValues(alpha: 0.78),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 5),
                      Text(
                        m.$1,
                        style: const TextStyle(
                          color: CinemaColors.muted,
                          fontSize: 10,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
              );
            }).toList(),
          ),
        ),
        const SizedBox(height: 14),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            color: const Color(0xFF0C121B),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: Colors.white.withValues(alpha: 0.06)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                context.tr('近期代表性持仓期权落袋（示例）', 'Sample Holdings-Backed Option Wins'),
                style: const TextStyle(
                  color: CinemaColors.muted,
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 8),
              for (int i = 0; i < sampleTrades.length; i++) ...[
                if (i > 0)
                  Divider(
                    height: 12,
                    color: Colors.white.withValues(alpha: 0.05),
                  ),
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: sampleTrades[i].color.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(5),
                      ),
                      child: Text(
                        context.tr(
                          sampleTrades[i].tagZh,
                          sampleTrades[i].tagEn,
                        ),
                        style: TextStyle(
                          color: sampleTrades[i].color,
                          fontSize: 10.5,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        sampleTrades[i].desc,
                        style: const TextStyle(
                          color: CinemaColors.text,
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    Text(
                      _fmtMoney(
                        annualUsd * sampleTrades[i].frac,
                        currency,
                        usdcny,
                        signed: true,
                      ),
                      style: const TextStyle(
                        color: CinemaColors.mintGlow,
                        fontSize: 12.2,
                        fontWeight: FontWeight.w800,
                        fontFeatures: [FontFeature.tabularFigures()],
                      ),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 16),
        FilledButton.tonal(
          style: FilledButton.styleFrom(
            backgroundColor: CinemaColors.mintGlow.withValues(alpha: 0.14),
            foregroundColor: CinemaColors.mintGlow,
            minimumSize: const Size(double.infinity, 42),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(11)),
          ),
          onPressed: widget.onRequestLogin,
          child: Text(
            context.tr(
              '登录后自动同步真实分红、美债 TIPS 票息与期权收入',
              'Sign In to Sync Live Dividends, US TIPS Coupons & Option Income',
            ),
            style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800),
          ),
        ),
      ],
    );
  }

  Widget _guestMiniSlider({
    required String label,
    required String valueLabel,
    required double value,
    required double min,
    required double max,
    required int divisions,
    required Color accent,
    required ValueChanged<double> onChanged,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                label,
                style: const TextStyle(
                  color: CinemaColors.muted,
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            Text(
              valueLabel,
              style: TextStyle(
                color: accent,
                fontSize: 12.5,
                fontWeight: FontWeight.w800,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ],
        ),
        SliderTheme(
          data: SliderTheme.of(context).copyWith(
            trackHeight: 3,
            activeTrackColor: accent,
            inactiveTrackColor: CinemaColors.border,
            thumbColor: accent,
            overlayColor: accent.withValues(alpha: 0.16),
            thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 6.5),
            overlayShape: const RoundSliderOverlayShape(overlayRadius: 13),
          ),
          child: Slider(
            value: value,
            min: min,
            max: max,
            divisions: divisions,
            onChanged: onChanged,
          ),
        ),
      ],
    );
  }

  // ── SIGNED-IN HEADER STRIP ─────────────────────────────────────────────────

  Widget _buildAccountHeaderStrip(
    BuildContext context, {
    required bool hasIbkr,
  }) {
    final ent = asMap(_mePayload?['entitlements']);
    final tier = text(ent['planTier'], 'free');
    final tierLabel = hasIbkr
        ? context.tr('IBKR 实盘同步', 'IBKR Live')
        : (tier == 'founding_member'
              ? context.tr('早期核心成员', 'Early Member')
              : context.tr('云端财富账本', 'Cloud Ledger'));

    return CinemaGlassCard(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      child: Wrap(
        spacing: 10,
        runSpacing: 8,
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              const Icon(
                Icons.verified_user_outlined,
                size: 16,
                color: CinemaColors.mintGlow,
              ),
              Text(
                widget.userEmail.isNotEmpty
                    ? widget.userEmail
                    : context.tr('我的财富账户', 'My Wealth Account'),
                style: const TextStyle(
                  color: CinemaColors.text,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
              CinemaStatusBeacon(
                label: tierLabel,
                color: CinemaColors.mintGlow,
                compact: true,
              ),
            ],
          ),
          Wrap(
            spacing: 7,
            runSpacing: 6,
            children: [
              OutlinedButton.icon(
                key: const ValueKey('portfolio-edit-goals-btn'),
                style: OutlinedButton.styleFrom(
                  side: BorderSide(
                    color: CinemaColors.mintGlow.withValues(alpha: 0.45),
                  ),
                  foregroundColor: CinemaColors.mintGlow,
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  minimumSize: const Size(0, 32),
                ),
                onPressed: () => _showFivePlanSettingsDialog(context),
                icon: const Icon(Icons.tune_rounded, size: 15),
                label: Text(
                  context.tr('规划参数 (5项)', '5-Input Plan'),
                  style: const TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              FilledButton.tonalIcon(
                key: const ValueKey('portfolio-add-deposit-btn'),
                style: FilledButton.styleFrom(
                  backgroundColor: CinemaColors.sky.withValues(alpha: 0.16),
                  foregroundColor: CinemaColors.sky,
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  minimumSize: const Size(0, 32),
                ),
                onPressed: () => _showAddDepositDialog(context),
                icon: const Icon(Icons.add_rounded, size: 15),
                label: Text(
                  context.tr('记一笔入金', 'Add Deposit'),
                  style: const TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              if (hasIbkr)
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    side: const BorderSide(color: CinemaColors.border),
                    foregroundColor: CinemaColors.text,
                    padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
                    minimumSize: const Size(0, 32),
                  ),
                  onPressed: _syncingIbkr ? null : _syncIbkrNow,
                  icon: _syncingIbkr
                      ? const SizedBox(
                          width: 12,
                          height: 12,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: CinemaColors.mintGlow,
                          ),
                        )
                      : const Icon(Icons.refresh_rounded, size: 15),
                  label: Text(
                    context.tr('同步', 'Sync'),
                    style: const TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              Tooltip(
                message: _hideAmounts
                    ? context.tr('显示绝对金额', 'Show amounts')
                    : context.tr('隐藏绝对金额（脱敏浏览）', 'Hide absolute amounts'),
                child: InkWell(
                  borderRadius: BorderRadius.circular(8),
                  onTap: () {
                    setState(() => _hideAmounts = !_hideAmounts);
                    portfolioPrivacyMode.value = _hideAmounts;
                  },
                  child: Container(
                    width: 32,
                    height: 32,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: _hideAmounts
                          ? CinemaColors.lilac.withValues(alpha: 0.18)
                          : CinemaColors.surface1,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                        color: _hideAmounts
                            ? CinemaColors.lilac
                            : CinemaColors.border,
                      ),
                    ),
                    child: Icon(
                      _hideAmounts
                          ? Icons.visibility_off_outlined
                          : Icons.visibility_outlined,
                      size: 16,
                      color: _hideAmounts
                          ? CinemaColors.lilac
                          : CinemaColors.muted,
                    ),
                  ),
                ),
              ),
              TextButton(
                style: TextButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  minimumSize: const Size(0, 32),
                ),
                onPressed: widget.onLogout,
                child: Text(
                  context.tr('退出', 'Sign Out'),
                  style: const TextStyle(
                    color: CinemaColors.muted,
                    fontSize: 11.5,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  // ── 5-INPUT PERSONAL SETUP CARD (Only shown inline if not configured yet) ──

  Widget _buildFiveInputSetupCard(
    BuildContext context,
    AppCurrency currency,
    double usdcny, {
    required bool hasIbkr,
  }) {
    final unit = currency == AppCurrency.cny ? '¥' : '\$';
    return CinemaGlassCard(
      key: const ValueKey('portfolio-quickstart-card'),
      accentBorder: CinemaColors.mintGlow.withValues(alpha: 0.42),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          CinemaStatusBeacon(
            label: context.tr(
              '30 秒设定 5 项人生参数 · 解锁全自动 I/W、杠杆与上盾追踪',
              '5-INPUT PERSONAL SETUP · UNLOCK AUTO I/W, LEVERAGE & SHIELD',
            ),
            color: CinemaColors.mintGlow,
            compact: true,
          ),
          const SizedBox(height: 12),
          LayoutBuilder(
            builder: (_, c) {
              final cols = c.maxWidth >= 760 ? 3 : (c.maxWidth >= 480 ? 2 : 1);
              final w = (c.maxWidth - (cols - 1) * 10) / cols;
              return Wrap(
                spacing: 10,
                runSpacing: 10,
                children: [
                  SizedBox(
                    width: w,
                    child: _darkInput(
                      _qsAgeCtrl,
                      context.tr('① 当前年龄（岁）', '1. Current Age'),
                    ),
                  ),
                  SizedBox(
                    width: w,
                    child: _darkInput(
                      _qsRetireAgeCtrl,
                      context.tr('② 目标退休年龄（岁）', '2. Target Retire Age'),
                    ),
                  ),
                  SizedBox(
                    width: w,
                    child: _darkInput(
                      _qsIncomeCtrl,
                      context.tr('③ 家庭年收入 ($unit)', '3. Annual Income ($unit)'),
                    ),
                  ),
                  SizedBox(
                    width: w,
                    child: _darkInput(
                      _qsDepositPlanCtrl,
                      context.tr('④ 年度入金计划 ($unit/年)', '4. Annual Deposit Plan ($unit)'),
                    ),
                  ),
                  SizedBox(
                    width: w,
                    child: _darkInput(
                      _qsRetireTargetCtrl,
                      context.tr('⑤ 退休目标资产 ($unit)', '5. Retirement Target ($unit)'),
                    ),
                  ),
                  SizedBox(
                    width: w,
                    child: _darkInput(
                      _qsExpenseCtrl,
                      context.tr('⑥ 退休年提取金额 ($unit/年)', '6. Annual Retirement Spend ($unit)'),
                    ),
                  ),
                  if (!hasIbkr)
                    SizedBox(
                      width: w,
                      child: _darkInput(
                        _qsCurrentNavCtrl,
                        context.tr('当前已有净资产 ($unit，连 IBKR 自动读)', 'Current Net Worth ($unit)'),
                      ),
                    ),
                ],
              );
            },
          ),
          const SizedBox(height: 12),
          Align(
            alignment: Alignment.centerLeft,
            child: FilledButton.icon(
              key: const ValueKey('portfolio-quickstart-submit'),
              style: FilledButton.styleFrom(
                backgroundColor: CinemaColors.mintGlow,
                foregroundColor: const Color(0xFF04120D),
                minimumSize: const Size(210, 40),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
              onPressed: _savingSetup
                  ? null
                  : () => _submitQuickPlanSetup(
                      currency,
                      usdcny,
                      hasIbkr: hasIbkr,
                    ),
              icon: const Icon(Icons.bolt_rounded, size: 17),
              label: Text(
                _savingSetup
                    ? context.tr('正在计算并保存…', 'Saving…')
                    : context.tr('保存并启动自动追踪', 'Save & Start Auto-Tracking'),
                style: const TextStyle(fontWeight: FontWeight.w800),
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ── AUTOMATED 4-CARD V5 LIFECYCLE COMMAND CENTER ───────────────────────────

  Widget _buildAutomatedLifecycleCockpit(
    BuildContext context,
    AppCurrency currency,
    double usdcny,
  ) {
    final sum = asMap(_cockpit?['summary']);
    final comp = asMap(_cockpit?['completion']);
    final iw = asMap(_cockpit?['iwStatus']);
    final lev = asMap(_cockpit?['leverageSignal']);
    final shd = asMap(_cockpit?['shieldSignal']);
    final depPlan = asMap(_cockpit?['depositPlan']);
    final depAlloc = asMap(depPlan['allocations']);

    final navCons = number(sum['navConsolidatedUsd']);
    final targetRetire = number(sum['targetRetirementNavUsd']);
    final ytdDep = number(sum['ytdDepositsUsd']);
    final planDep = number(sum['annualDepositPlanUsd']);
    final annualExp = number(sum['annualExpenseUsd']);
    final retPct = number(comp['retirementProgressPct']);
    final depPct = number(comp['annualDepositProgressPct']);
    final futureDepCover = comp['futureDepositsCoverTarget'] == true;
    final thisYearTargetUsd = nullableNumber(comp['thisYearNavTargetUsd']) ?? 0.0;
    final thisYearNavPct = futureDepCover || thisYearTargetUsd <= 0
        ? 100.0
        : (nullableNumber(comp['thisYearNavProgressPct']) ??
            (navCons / thisYearTargetUsd * 100));
    final thisYearNavDelta = nullableNumber(comp['thisYearNavDeltaUsd']) ??
        (navCons - thisYearTargetUsd);
    final thisYearNavOnTrack =
        futureDepCover || comp['thisYearNavOnTrack'] == true || thisYearNavDelta >= 0;
    final yearElapsedPct = nullableNumber(comp['yearElapsedPct']) ?? 50.0;
    final reqCagrPct = nullableNumber(comp['requiredCagrPct']) ?? 7.0;
    final expRetPct = nullableNumber(
          comp['expectedAnnualReturnPct'] ?? _goals['expectedAnnualReturnPct'],
        ) ??
        10.0;
    final expRetLabel = expRetPct == expRetPct.roundToDouble()
        ? '${expRetPct.toStringAsFixed(0)}%'
        : '${expRetPct.toStringAsFixed(1)}%';
    final depOnTrack = comp['annualDepositOnTrack'] == true || depPct >= yearElapsedPct * 0.9;
    final curSwr = number(comp['currentSwrPct']);
    final yrsToRet = number(comp['yearsToRetire']).round();
    final survTarget = nullableNumber(comp['fireSurvivalAtTargetPct']);

    final iwPct = number(iw['iwConsPct']);
    final iwTier = text(iw['tier'], 'healthy');
    final iwColor = switch (iwTier) {
      'strong' => CinemaColors.mintGlow,
      'phase2' => CinemaColors.coral,
      'transition' => CinemaColors.amber,
      _ => CinemaColors.sky,
    };

    final levTone = text(lev['tone'], 'amber');
    final levColor = levTone == 'coral'
        ? CinemaColors.coral
        : (levTone == 'mint' ? CinemaColors.mintGlow : CinemaColors.amber);
    final curLev = nullableNumber(lev['currentLev']) ?? 1.0;
    final capLev = nullableNumber(lev['effectiveCap']) ?? 1.0;

    final shdTone = text(shd['tone'], 'mint');
    final shdColor = shdTone == 'coral'
        ? CinemaColors.coral
        : (shdTone == 'amber'
              ? CinemaColors.amber
              : (shdTone == 'sky' ? CinemaColors.sky : CinemaColors.mintGlow));
    final ctaW = number(shd['ctaWeightPct']);
    final tipsW = number(shd['tipsWeightPct']);
    final vixVal = nullableNumber(shd['vix']) ?? 16.0;

    final nextDepUsd = number(depPlan['nextDepositUsd']);
    final aEq = number(depAlloc['equityUsd']);
    final aCta = number(depAlloc['ctaUsd']);
    final aTips = number(depAlloc['tipsUsd']);
    final aDebt = number(depAlloc['repayDebtUsd']);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Top 5-Parameter Compact Summary Strip (1-Click Edit)
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 9),
          decoration: BoxDecoration(
            color: CinemaColors.surface1,
            borderRadius: BorderRadius.circular(11),
            border: Border.all(color: CinemaColors.border),
          ),
          child: Wrap(
            spacing: 14,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              _miniParamBadge(
                context.tr('当前净资产', 'Net Worth'),
                _fmtMoney(navCons, currency, usdcny),
                CinemaColors.mintGlow,
              ),
              _miniParamBadge(
                context.tr('年龄 / 退休', 'Age / Retire'),
                '${(nullableNumber(comp['age']) ?? 36).round()} → ${(nullableNumber(comp['targetRetireAge']) ?? 52).round()}${context.tr('岁', 'y')}',
                CinemaColors.text,
              ),
              _miniParamBadge(
                context.tr('年收入', 'Income'),
                _fmtMoney(number(sum['annualIncomeUsd']), currency, usdcny),
                CinemaColors.sky,
              ),
              _miniParamBadge(
                context.tr('年入金计划', 'Deposit Plan'),
                _fmtMoney(planDep, currency, usdcny),
                CinemaColors.mintGlow,
              ),
              _miniParamBadge(
                context.tr('退休目标', 'Retire Target'),
                _fmtMoney(targetRetire, currency, usdcny),
                CinemaColors.amber,
              ),
              _miniParamBadge(
                context.tr('年提取', 'Annual Spend'),
                _fmtMoney(annualExp, currency, usdcny),
                CinemaColors.lilac,
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),

        // 4 Automated Live Decision Cards (Goal Completion · I/W · Leverage · Shield)
        LayoutBuilder(
          builder: (_, c) {
            final cols = c.maxWidth >= 900 ? 2 : 1;
            final w = (c.maxWidth - (cols - 1) * 10) / cols;
            return Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                // CARD 1: This Year's NAV Target Line & Annual Deposit Completion (Auto-Linked from Retirement Plan!)
                SizedBox(
                  width: w,
                  child: CinemaGlassCard(
                    key: const ValueKey('wealth-card-completion'),
                    padding: const EdgeInsets.all(14),
                    accentBorder: CinemaColors.mintGlow.withValues(alpha: 0.38),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Wrap(
                          spacing: 8,
                          runSpacing: 5,
                          alignment: WrapAlignment.spaceBetween,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Text(
                              context.tr(
                                '① 今年 NAV 达标线 & 入金达标完成度',
                                '1. Annual NAV Target Line & Deposit Pace',
                              ),
                              style: const TextStyle(
                                color: CinemaColors.text,
                                fontSize: 13,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            Wrap(
                              spacing: 6,
                              runSpacing: 4,
                              children: [
                                _pillTag(
                                  thisYearNavDelta >= 0
                                      ? context.tr('今年 NAV 已达标 ✓', 'NAV Target Hit ✓')
                                      : (thisYearNavOnTrack
                                            ? context.tr('进度超前', 'Ahead of Pace')
                                            : context.tr(
                                                '距今年线差 ${_fmtMoney(thisYearNavDelta.abs(), currency, usdcny)}',
                                                '${_fmtMoney(thisYearNavDelta.abs(), currency, usdcny)} to line',
                                              )),
                                  thisYearNavDelta >= 0
                                      ? CinemaColors.mintGlow
                                      : (thisYearNavOnTrack
                                            ? CinemaColors.sky
                                            : CinemaColors.amber),
                                ),
                                InkWell(
                                  borderRadius: BorderRadius.circular(999),
                                  onTap: widget.onJumpToFireTab,
                                  child: _pillTag(
                                    context.tr('调退休规划 →', 'Edit Plan →'),
                                    CinemaColors.sky,
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        _goalProgressRow(
                          futureDepCover || thisYearTargetUsd <= 0
                              ? '${context.tr('今年按时退休达标线', 'Annual PV Line')} (${context.tr('已提前锁定 · 未来入金即够', 'Ahead · Future deposits suffice')})'
                              : '${context.tr('今年按时退休达标线', 'Annual PV Line')} (${_fmtMoney(navCons, currency, usdcny)} / ${_fmtMoney(thisYearTargetUsd, currency, usdcny)})',
                          thisYearNavPct,
                          thisYearNavDelta >= 0 || futureDepCover
                              ? CinemaColors.mintGlow
                              : CinemaColors.amber,
                        ),
                        const SizedBox(height: 9),
                        _goalProgressRow(
                          '${context.tr('今年入金达标完成度', 'Annual Deposit Goal')} (${_fmtMoney(ytdDep, currency, usdcny)} / ${_fmtMoney(planDep, currency, usdcny)} · ${depOnTrack ? context.tr('超前', 'On Track') : context.tr('今年已过 ${yearElapsedPct.toStringAsFixed(0)}%', '${yearElapsedPct.toStringAsFixed(0)}% yr')})',
                          depPct,
                          CinemaColors.sky,
                        ),
                        const SizedBox(height: 9),
                        _goalProgressRow(
                          '${context.tr('退休总目标进度', 'Retirement Target')} (${_fmtMoney(navCons, currency, usdcny)} / ${_fmtMoney(targetRetire, currency, usdcny)}${survTarget != null ? ' · ${context.tr('45年存活 ${survTarget.toStringAsFixed(0)}%', '${survTarget.toStringAsFixed(0)}% 45Y')}' : ''})',
                          retPct,
                          CinemaColors.mintGlow,
                        ),
                        const SizedBox(height: 8),
                        Text(
                          context.tr(
                            '今年达标线由最终退休目标 ${_fmtMoney(targetRetire, currency, usdcny)}、未来分年时间加权入金与预期年化 $expRetLabel 折现反推；当前净资产对应所需年化 ${reqCagrPct.toStringAsFixed(1)}%/年，提取率 ${curSwr.toStringAsFixed(2)}%。',
                            'Discounted backward from ${_fmtMoney(targetRetire, currency, usdcny)} retirement goal & future time-weighted deposits at $expRetLabel exp. return; current NAV requires ${reqCagrPct.toStringAsFixed(1)}%/yr (SWR ${curSwr.toStringAsFixed(2)}%).',
                          ),
                          style: const TextStyle(
                            color: CinemaColors.muted,
                            fontSize: 11.2,
                            height: 1.38,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),

                // CARD 2: I/W Engine & Phase Status
                SizedBox(
                  width: w,
                  child: CinemaGlassCard(
                    key: const ValueKey('wealth-card-iw'),
                    padding: const EdgeInsets.all(14),
                    accentBorder: iwColor.withValues(alpha: 0.38),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Wrap(
                          spacing: 8,
                          runSpacing: 5,
                          alignment: WrapAlignment.spaceBetween,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Text(
                              context.tr('② I/W 储蓄引擎状态', '2. I/W Savings Engine'),
                              style: const TextStyle(
                                color: CinemaColors.text,
                                fontSize: 13,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            _pillTag(
                              context.tr(
                                text(iw['phaseLabelZh'], 'Phase 1 · 积累期'),
                                text(iw['phaseLabelEn'], 'Phase 1'),
                              ),
                              iwColor,
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.baseline,
                          textBaseline: TextBaseline.alphabetic,
                          children: [
                            Text(
                              '${iwPct.toStringAsFixed(1)}%',
                              style: TextStyle(
                                color: iwColor,
                                fontSize: 28,
                                fontWeight: FontWeight.w900,
                                fontFeatures: const [
                                  FontFeature.tabularFigures(),
                                ],
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                context.tr(
                                  text(iw['labelZh']),
                                  text(iw['labelEn']),
                                ),
                                style: TextStyle(
                                  color: iwColor,
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Text(
                          context.tr(
                            '年度入金计划 ÷ 净资产 = ${iwPct.toStringAsFixed(1)}%，距退休还有 $yrsToRet 年（当 I/W < 4% 或距退休 ≤ 8 年自动进入 Phase 2 锁债期）。',
                            'Annual Savings / Net Worth = ${iwPct.toStringAsFixed(1)}%, $yrsToRet yrs to retire (locks Phase 2 below 4% or ≤ 8 yrs).',
                          ),
                          style: const TextStyle(
                            color: CinemaColors.muted,
                            fontSize: 11.5,
                            height: 1.4,
                          ),
                        ),
                        ...(() {
                          final fwd = asMap(_cockpit?['forwardLifecycle']);
                          final adv = asMap(fwd['advisory']);
                          if (adv.isEmpty) return const <Widget>[];
                          final urg = text(adv['urgency'], 'on_track');
                          final aCol = urg == 'urgent'
                              ? CinemaColors.coral
                              : (urg == 'prepare'
                                    ? CinemaColors.amber
                                    : CinemaColors.sky);
                          return <Widget>[
                            const SizedBox(height: 8),
                            InkWell(
                              borderRadius: BorderRadius.circular(8),
                              onTap: widget.onJumpToFireTab,
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 9,
                                  vertical: 6,
                                ),
                                decoration: BoxDecoration(
                                  color: aCol.withValues(alpha: 0.09),
                                  borderRadius: BorderRadius.circular(8),
                                  border: Border.all(
                                    color: aCol.withValues(alpha: 0.34),
                                  ),
                                ),
                                child: Row(
                                  children: [
                                    Icon(
                                      urg == 'urgent'
                                          ? Icons.warning_amber_rounded
                                          : Icons.calendar_month_rounded,
                                      size: 13.5,
                                      color: aCol,
                                    ),
                                    const SizedBox(width: 6),
                                    Expanded(
                                      child: Text(
                                        context.tr(
                                          text(adv['headlineZh']),
                                          text(adv['headlineEn']),
                                        ),
                                        style: TextStyle(
                                          color: aCol,
                                          fontSize: 10.8,
                                          fontWeight: FontWeight.w700,
                                          height: 1.32,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 6),
                                    Text(
                                      context.tr('分年 →', 'Plan →'),
                                      style: TextStyle(
                                        color: aCol,
                                        fontSize: 10.5,
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ];
                        })(),
                      ],
                    ),
                  ),
                ),

                // CARD 3: Leverage Action Signal (提升杠杆 / 保持现状 / 去杠杆)
                SizedBox(
                  width: w,
                  child: CinemaGlassCard(
                    key: const ValueKey('wealth-card-leverage'),
                    padding: const EdgeInsets.all(14),
                    accentBorder: levColor.withValues(alpha: 0.45),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Wrap(
                          spacing: 8,
                          runSpacing: 5,
                          alignment: WrapAlignment.spaceBetween,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Text(
                              context.tr('③ 杠杆决策指令', '3. Leverage Signal'),
                              style: const TextStyle(
                                color: CinemaColors.text,
                                fontSize: 13,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            _pillTag(
                              context.tr(
                                text(lev['headlineZh'], '保持现状'),
                                text(lev['headlineEn'], 'Hold'),
                              ),
                              levColor,
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        Wrap(
                          spacing: 14,
                          runSpacing: 6,
                          crossAxisAlignment: WrapCrossAlignment.end,
                          children: [
                            Text(
                              '${curLev.toStringAsFixed(2)}x',
                              style: TextStyle(
                                color: levColor,
                                fontSize: 28,
                                fontWeight: FontWeight.w900,
                                fontFeatures: const [
                                  FontFeature.tabularFigures(),
                                ],
                              ),
                            ),
                            Padding(
                              padding: const EdgeInsets.only(bottom: 4),
                              child: Text(
                                '${context.tr('V5 安全上限', 'V5 Cap')} ${capLev.toStringAsFixed(2)}x · TIPS ${number(lev['dfii10Pct']).toStringAsFixed(2)}% · ERP ${number(lev['qqqCashErpPct']).toStringAsFixed(2)}%',
                                style: const TextStyle(
                                  color: CinemaColors.muted,
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w700,
                                  fontFeatures: [FontFeature.tabularFigures()],
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Text(
                          context.tr(
                            text(lev['detailZh']),
                            text(lev['detailEn']),
                          ),
                          style: const TextStyle(
                            color: CinemaColors.muted,
                            fontSize: 11.5,
                            height: 1.4,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),

                // CARD 4: Shield Action Signal (上盾与否：CTA + TIPS + Plan D)
                SizedBox(
                  width: w,
                  child: CinemaGlassCard(
                    key: const ValueKey('wealth-card-shield'),
                    padding: const EdgeInsets.all(14),
                    accentBorder: shdColor.withValues(alpha: 0.45),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Wrap(
                          spacing: 8,
                          runSpacing: 5,
                          alignment: WrapAlignment.spaceBetween,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Text(
                              context.tr('④ 上盾与防线指令', '4. Shield Signal'),
                              style: const TextStyle(
                                color: CinemaColors.text,
                                fontSize: 13,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            _pillTag(
                              context.tr(
                                text(shd['headlineZh'], '保持护盾'),
                                text(shd['headlineEn'], 'Hold Shield'),
                              ),
                              shdColor,
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        Wrap(
                          spacing: 12,
                          runSpacing: 6,
                          crossAxisAlignment: WrapCrossAlignment.end,
                          children: [
                            Text(
                              'CTA ${ctaW.toStringAsFixed(1)}%',
                              style: TextStyle(
                                color: shdColor,
                                fontSize: 25,
                                fontWeight: FontWeight.w900,
                                fontFeatures: const [
                                  FontFeature.tabularFigures(),
                                ],
                              ),
                            ),
                            Padding(
                              padding: const EdgeInsets.only(bottom: 3),
                              child: Text(
                                'TIPS ${tipsW.toStringAsFixed(1)}% · VIX ${vixVal.toStringAsFixed(1)} · DBMF ${number(shd['dbmfEquityNetPct']).toStringAsFixed(0)}%',
                                style: const TextStyle(
                                  color: CinemaColors.muted,
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w700,
                                  fontFeatures: [FontFeature.tabularFigures()],
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Text(
                          context.tr(
                            text(shd['detailZh']),
                            text(shd['detailEn']),
                          ),
                          style: const TextStyle(
                            color: CinemaColors.muted,
                            fontSize: 11.5,
                            height: 1.4,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            );
          },
        ),
        const SizedBox(height: 10),

        // Next Planned Deposit Exact Allocation Strip
        if (nextDepUsd > 0)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: CinemaColors.surface1,
              borderRadius: BorderRadius.circular(11),
              border: Border.all(
                color: CinemaColors.mintGlow.withValues(alpha: 0.30),
              ),
            ),
            child: Wrap(
              spacing: 12,
              runSpacing: 6,
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.playlist_add_check_rounded,
                      size: 16,
                      color: CinemaColors.mintGlow,
                    ),
                    const SizedBox(width: 6),
                    Text(
                      context.tr(
                        '下次计划入金 (${_fmtMoney(nextDepUsd, currency, usdcny)}) 建议分配：',
                        'Next Planned Deposit (${_fmtMoney(nextDepUsd, currency, usdcny)}) Split:',
                      ),
                      style: const TextStyle(
                        color: CinemaColors.text,
                        fontSize: 12,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ],
                ),
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: [
                    if (aEq > 1)
                      _pillTag(
                        '${context.tr('核心权益', 'Equities')} ${_fmtMoney(aEq, currency, usdcny)}',
                        CinemaColors.mintGlow,
                      ),
                    if (aCta > 1)
                      _pillTag(
                        '${context.tr('CTA 对冲', 'CTA')} ${_fmtMoney(aCta, currency, usdcny)}',
                        CinemaColors.sky,
                      ),
                    if (aTips > 1)
                      _pillTag(
                        '${context.tr('美债 TIPS', 'TIPS')} ${_fmtMoney(aTips, currency, usdcny)}',
                        CinemaColors.amber,
                      ),
                    if (aDebt > 1)
                      _pillTag(
                        '${context.tr('优先降债', 'Repay Debt')} ${_fmtMoney(aDebt, currency, usdcny)}',
                        CinemaColors.coral,
                      ),
                  ],
                ),
              ],
            ),
          ),
      ],
    );
  }

  Widget _miniParamBadge(String label, String value, Color accent) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          '$label ',
          style: const TextStyle(color: CinemaColors.faint, fontSize: 11),
        ),
        Text(
          value,
          style: TextStyle(
            color: accent,
            fontSize: 12,
            fontWeight: FontWeight.w800,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
      ],
    );
  }

  Widget _pillTag(String label, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: color.withValues(alpha: 0.45)),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: color,
          fontSize: 10.5,
          fontWeight: FontWeight.w800,
          fontFeatures: const [FontFeature.tabularFigures()],
        ),
      ),
    );
  }

  // ── SUB-TAB 1: ZERO-MODEL CLEAN HOLDINGS LIST ──────────────────────────────

  Widget _buildCleanHoldingsSection(
    BuildContext context,
    List<Map<String, dynamic>> holdings,
    AppCurrency currency,
    double usdcny,
  ) {
    if (holdings.isEmpty) {
      return CinemaGlassCard(
        child: Row(
          children: [
            const Icon(
              Icons.pie_chart_outline_rounded,
              color: CinemaColors.muted,
              size: 20,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                context.tr(
                  '连接 IBKR Flex 只读账户后，你的美股、ETF、CTA 对冲、抗通胀美债 TIPS 与期权持仓会自动分类汇总在此，零估值模型干扰；点击任意股票可直达 10 年财报与 13F。',
                  'Link read-only IBKR Flex to view all equities, CTA, US TIPS bonds & options cleanly with zero valuation model clutter.',
                ),
                style: const TextStyle(
                  color: CinemaColors.muted,
                  fontSize: 12.5,
                  height: 1.45,
                ),
              ),
            ),
            const SizedBox(width: 10),
            FilledButton.tonal(
              onPressed: () => setState(() => _wealthTag = 'settings'),
              child: Text(context.tr('配置 IBKR →', 'Setup IBKR →')),
            ),
          ],
        ),
      );
    }

    final q = _holdingQuery.trim().toLowerCase();
    final filtered = holdings.where((h) {
      if (_holdingFilter != 'all' && text(h['assetClass']) != _holdingFilter) {
        return false;
      }
      if (q.isNotEmpty) {
        final sym = text(h['ticker']).toLowerCase();
        final nm = text(h['name']).toLowerCase();
        if (!sym.contains(q) && !nm.contains(q)) return false;
      }
      return true;
    }).toList();

    // Snowball Screen 6: Pure borderless search + filter pills + hairline logo/name/value/gain rows!
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: SizedBox(
                height: 38,
                child: TextField(
                  controller: _holdingSearchCtrl,
                  onChanged: (v) => setState(() => _holdingQuery = v),
                  style: const TextStyle(
                    color: CinemaColors.text,
                    fontSize: 13,
                  ),
                  decoration: InputDecoration(
                    isDense: true,
                    filled: true,
                    fillColor: const Color(0xFF131B26),
                    hintText: context.tr('搜索代码或名称…', 'Search holdings…'),
                    hintStyle: const TextStyle(
                      color: CinemaColors.faint,
                      fontSize: 13,
                    ),
                    prefixIcon: const Icon(
                      Icons.search_rounded,
                      size: 17,
                      color: CinemaColors.faint,
                    ),
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(11),
                      borderSide: BorderSide.none,
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              for (final f in [
                ('all', context.tr('全部 (${holdings.length})', 'All (${holdings.length})')),
                ('equity', context.tr('核心权益', 'Equities')),
                ('cta', context.tr('CTA 对冲', 'CTA')),
                ('tips', context.tr('美债 TIPS', 'TIPS')),
                ('options', context.tr('期权', 'Options')),
              ]) ...[
                InkWell(
                  borderRadius: BorderRadius.circular(999),
                  onTap: () => setState(() => _holdingFilter = f.$1),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 11,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: _holdingFilter == f.$1
                          ? const Color(0xFFEDF2F7)
                          : const Color(0xFF131B26),
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      f.$2,
                      style: TextStyle(
                        color: _holdingFilter == f.$1
                            ? const Color(0xFF070C12)
                            : CinemaColors.muted,
                        fontSize: 11.5,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 7),
              ],
            ],
          ),
        ),
        const SizedBox(height: 10),
        for (final pos in filtered.take(40))
          Builder(
            builder: (_) {
              final sym = text(pos['ticker']);
              final name = text(pos['name'], sym);
              final cls = text(pos['assetClass'], 'equity');
              final valUsd = number(pos['marketValueUsd']);
              final wt = number(pos['weightPct']);
              final pnl = nullableNumber(pos['unrealizedPnlUsd']);
              final pnlPct = nullableNumber(pos['unrealizedPct']);
              final qty = nullableNumber(pos['quantity']);
              final coupon = nullableNumber(pos['couponRate']);
              final mat = text(pos['maturity']);

              return InkWell(
                borderRadius: BorderRadius.circular(10),
                onTap: (cls == 'equity' || cls == 'cta') && sym.isNotEmpty
                    ? () => widget.onOpenTickerSnapshot(sym)
                    : null,
                child: Container(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  decoration: BoxDecoration(
                    border: Border(
                      bottom: BorderSide(
                        color: Colors.white.withValues(alpha: 0.06),
                        width: 0.8,
                      ),
                    ),
                  ),
                  child: Row(
                    children: [
                      if (cls == 'tips')
                        Container(
                          width: 36,
                          height: 36,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: CinemaColors.amber.withValues(alpha: 0.14),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: const Icon(
                            Icons.account_balance_rounded,
                            size: 18,
                            color: CinemaColors.amber,
                          ),
                        )
                      else
                        StockLogo(
                          ticker: sym,
                          palette: widget.palette,
                          size: 36,
                        ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: CinemaColors.text,
                                fontSize: 13.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(height: 2.5),
                            Text(
                              cls == 'tips' && mat.isNotEmpty
                                  ? '$sym · ${coupon != null ? '${(coupon * 100).toStringAsFixed(2)}% · ' : ''}$mat · ${wt.toStringAsFixed(1)}%'
                                  : '$sym${qty != null && !_hideAmounts ? ' · ${qty.toStringAsFixed(qty.truncateToDouble() == qty ? 0 : 1)} ${context.tr('股', 'shares')}' : ''} · ${wt.toStringAsFixed(1)}%',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: CinemaColors.muted,
                                fontSize: 11.5,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 10),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Text(
                            _fmtMoney(valUsd, currency, usdcny),
                            style: const TextStyle(
                              color: CinemaColors.text,
                              fontSize: 13.5,
                              fontWeight: FontWeight.w800,
                              fontFeatures: [FontFeature.tabularFigures()],
                            ),
                          ),
                          const SizedBox(height: 2),
                          if (pnl != null)
                            Text(
                              '${_fmtMoney(pnl, currency, usdcny, signed: true)}${pnlPct != null ? ' ${pnlPct >= 0 ? '▲' : '▼'} ${pnlPct.abs().toStringAsFixed(1)}%' : ''}',
                              style: TextStyle(
                                color: pnl >= 0
                                    ? CinemaColors.mintGlow
                                    : CinemaColors.coral,
                                fontSize: 11.5,
                                fontWeight: FontWeight.w700,
                                fontFeatures: const [
                                  FontFeature.tabularFigures(),
                                ],
                              ),
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
      ],
    );
  }

  // ── SUB-TAB 2: PASSIVE INCOME (DIVIDENDS + TIPS COUPONS + OPTIONS) ─────────

  Widget _buildPassiveIncomeSection(BuildContext context) {
    if (_isPassiveIncomeDisplayable(_passiveIncome)) {
      return PortfolioPassiveIncomeCard(
        passiveIncome: _passiveIncome!,
        currency: _passiveCurrency,
        palette: widget.palette,
        hideAmounts: _hideAmounts,
        onCompany: (ticker, _) => widget.onOpenTickerSnapshot(ticker),
      );
    }
    final hasIbkr = _cockpit?['hasIbkr'] == true;
    return CinemaGlassCard(
      child: Row(
        children: [
          const Icon(
            Icons.payments_outlined,
            color: CinemaColors.amber,
            size: 20,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              hasIbkr
                  ? context.tr(
                      'IBKR 已连通，当前实盘账单窗口内暂无已确认的分红、TIPS 票息或期权权利金入账记录；有现金流产生后将自动汇总展示。',
                      'IBKR is synced; no confirmed dividends, US TIPS coupons, or realized option premiums were recorded in this statement window yet.',
                    )
                  : context.tr(
                      '同步 IBKR Flex 账户后，系统将自动汇总股票分红、美国通胀保值国债（TIPS）半年票息与期权权利金的月度与年度被动现金流。',
                      'Sync IBKR Flex to aggregate equity dividends, US TIPS bond coupons, and option income automatically.',
                    ),
              style: const TextStyle(
                color: CinemaColors.muted,
                fontSize: 12.5,
                height: 1.45,
              ),
            ),
          ),
          const SizedBox(width: 10),
          FilledButton.tonal(
            onPressed: hasIbkr
                ? (_syncingIbkr ? null : _syncIbkrNow)
                : () => setState(() => _wealthTag = 'settings'),
            child: Text(
              hasIbkr
                  ? context.tr('立即刷新 →', 'Refresh →')
                  : context.tr('去同步 IBKR →', 'Sync IBKR →'),
            ),
          ),
        ],
      ),
    );
  }

  // ── SUB-TAB 3: HISTORICAL ANNUAL RECONCILIATION (往期对账) ─────────────────

  List<Map<String, dynamic>> _demoReconciliationRows() {
    final curYr = DateTime.now().year;
    return [
      {
        'year': curYr,
        'startNavUsd': 320_000.0,
        'endNavUsd': 442_000.0,
        'plannedDepositUsd': 60_000.0,
        'actualDepositUsd': 52_000.0,
        'expectedReturnPct': 10.0,
        'plannedNavTargetUsd': 412_000.0,
        'navHitPct': 107.3,
        'navDeltaUsd': 30_000.0,
        'navHit': true,
        'depositHitPct': 86.7,
        'depositDeltaUsd': -8_000.0,
        'depositHit': false,
        'netProfitUsd': 70_000.0,
        'approxReturnPct': 20.2,
        'endIwPct': 11.8,
        'source': 'ibkr_snapshot',
        'locked': false,
        'isCurrentYear': true,
        'note': '本年净值提前超额达标，剩余 1 笔年终奖入金待记账',
      },
      {
        'year': curYr - 1,
        'startNavUsd': 235_000.0,
        'endNavUsd': 320_000.0,
        'plannedDepositUsd': 55_000.0,
        'actualDepositUsd': 58_000.0,
        'expectedReturnPct': 10.0,
        'plannedNavTargetUsd': 313_500.0,
        'navHitPct': 102.1,
        'navDeltaUsd': 6_500.0,
        'navHit': true,
        'depositHitPct': 105.5,
        'depositDeltaUsd': 3_000.0,
        'depositHit': true,
        'netProfitUsd': 27_000.0,
        'approxReturnPct': 10.2,
        'endIwPct': 18.1,
        'source': 'ibkr_auto',
        'locked': true,
        'isCurrentYear': false,
        'note': '年中回撤期坚持定投 QQQ + 补仓 DBMF',
      },
      {
        'year': curYr - 2,
        'startNavUsd': 168_000.0,
        'endNavUsd': 235_000.0,
        'plannedDepositUsd': 50_000.0,
        'actualDepositUsd': 50_000.0,
        'expectedReturnPct': 10.0,
        'plannedNavTargetUsd': 234_800.0,
        'navHitPct': 100.1,
        'navDeltaUsd': 200.0,
        'navHit': true,
        'depositHitPct': 100.0,
        'depositDeltaUsd': 0.0,
        'depositHit': true,
        'netProfitUsd': 17_000.0,
        'approxReturnPct': 8.8,
        'endIwPct': 21.3,
        'source': 'manual',
        'locked': true,
        'isCurrentYear': false,
        'note': '初始建仓年度，100% 兑现年度入金纪律',
      },
    ];
  }

  Widget _buildReconciliationSection(
    BuildContext context,
    AppCurrency currency,
    double usdcny, {
    required bool isDemo,
  }) {
    final recPayload = asMap(_cockpit?['reconciliation']);
    final rows = isDemo
        ? _demoReconciliationRows()
        : asList(recPayload['years']).map(asMap).toList();
    final sumMap = isDemo ? <String, dynamic>{} : asMap(recPayload['summary']);

    final totalYears = rows.length;
    final navHitYears = isDemo
        ? rows.where((r) => r['navHit'] == true).length
        : number(sumMap['navHitYears']).round();
    final totalPlanDep = isDemo
        ? rows.fold<double>(0.0, (s, r) => s + number(r['plannedDepositUsd']))
        : number(sumMap['totalPlannedDepositUsd']);
    final totalActDep = isDemo
        ? rows.fold<double>(0.0, (s, r) => s + number(r['actualDepositUsd']))
        : number(sumMap['totalActualDepositUsd']);
    final cumDepPct = totalPlanDep > 0 ? (totalActDep / totalPlanDep * 100.0) : 0.0;
    final totalProfit = isDemo
        ? rows.fold<double>(0.0, (s, r) => s + number(r['netProfitUsd']))
        : number(sumMap['cumulativeNetProfitUsd']);

    final curYearRow = rows.cast<Map<String, dynamic>?>().firstWhere(
      (r) => r?['isCurrentYear'] == true,
      orElse: () => null,
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Header + 1-Click Archive & Manual Backfill Actions
        CinemaGlassCard(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Wrap(
                spacing: 10,
                runSpacing: 8,
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        context.tr(
                          '往期年度对账 · 计划 vs 实盘永久档案',
                          'Annual Reconciliation · Plan vs Actual Permanent Archive',
                        ),
                        style: const TextStyle(
                          color: CinemaColors.text,
                          fontSize: 14.5,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        context.tr(
                          '自动保存 IBKR 历年年末净值与现金流（不因券商 365 天滚动窗口丢失），支持补录更早年份与年末结账锁定。',
                          'Auto-archives IBKR annual NAV & cashflows permanently (survives 365-day broker rolling windows). Backfill earlier years or lock year-end snapshots.',
                        ),
                        style: const TextStyle(
                          color: CinemaColors.faint,
                          fontSize: 11.3,
                        ),
                      ),
                    ],
                  ),
                  if (!isDemo)
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      children: [
                        if (curYearRow != null)
                          OutlinedButton.icon(
                            style: OutlinedButton.styleFrom(
                              side: BorderSide(
                                color: CinemaColors.amber.withValues(alpha: 0.5),
                              ),
                              foregroundColor: CinemaColors.amber,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 11,
                                vertical: 8,
                              ),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(9),
                              ),
                            ),
                            onPressed: () => unawaited(
                              _showEditReconciliationDialog(
                                context,
                                currency,
                                usdcny,
                                existing: curYearRow,
                                defaultLock: true,
                              ),
                            ),
                            icon: const Icon(Icons.lock_clock_outlined, size: 15),
                            label: Text(
                              context.tr(
                                '结账归档 ${number(curYearRow['year']).round()} 年',
                                'Archive ${number(curYearRow['year']).round()}',
                              ),
                              style: const TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                        FilledButton.icon(
                          key: const ValueKey('reconcile-add-year-btn'),
                          style: FilledButton.styleFrom(
                            backgroundColor: CinemaColors.mintGlow,
                            foregroundColor: const Color(0xFF04120D),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 8,
                            ),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(9),
                            ),
                          ),
                          onPressed: () => unawaited(
                            _showEditReconciliationDialog(
                              context,
                              currency,
                              usdcny,
                            ),
                          ),
                          icon: const Icon(Icons.add_rounded, size: 16),
                          label: Text(
                            context.tr('补录往期年份', 'Add Past Year'),
                            style: const TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                      ],
                    ),
                ],
              ),
              const SizedBox(height: 12),

              // 3-KPI Multi-Year Summary Strip
              LayoutBuilder(
                builder: (_, kc) {
                  final cols = kc.maxWidth >= 680 ? 3 : 1;
                  final kw = (kc.maxWidth - (cols - 1) * 8) / cols;
                  Widget kpiBox(String label, String val, String sub, Color col) =>
                      Container(
                        width: kw,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 9,
                        ),
                        decoration: BoxDecoration(
                          color: CinemaColors.surface1,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: CinemaColors.border),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              label,
                              style: const TextStyle(
                                color: CinemaColors.muted,
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            const SizedBox(height: 3),
                            Text(
                              val,
                              style: TextStyle(
                                color: col,
                                fontSize: 18,
                                fontWeight: FontWeight.w900,
                                fontFeatures: const [
                                  FontFeature.tabularFigures(),
                                ],
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              sub,
                              style: const TextStyle(
                                color: CinemaColors.faint,
                                fontSize: 10.5,
                              ),
                            ),
                          ],
                        ),
                      );
                  return Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      kpiBox(
                        context.tr('已存档年度 · NAV 达标', 'Archived Years · NAV Hit'),
                        '$navHitYears / $totalYears ${context.tr('年达标', 'Hit')}',
                        totalYears > 0
                            ? context.tr(
                                '历史达成率 ${(navHitYears / totalYears * 100).toStringAsFixed(0)}%',
                                '${(navHitYears / totalYears * 100).toStringAsFixed(0)}% hit rate',
                              )
                            : context.tr('暂无记录', 'No records yet'),
                        CinemaColors.mintGlow,
                      ),
                      kpiBox(
                        context.tr('累计实际入金 / 计划', 'Cumulative Deposits vs Plan'),
                        '${_fmtMoney(totalActDep, currency, usdcny)} / ${_fmtMoney(totalPlanDep, currency, usdcny)}',
                        '${context.tr('入金执行率', 'Deposit pace')} ${cumDepPct.toStringAsFixed(0)}%',
                        cumDepPct >= 99 ? CinemaColors.sky : CinemaColors.amber,
                      ),
                      kpiBox(
                        context.tr('跨年累计投资净赚', 'Cumulative Market Gain'),
                        _fmtMoney(totalProfit, currency, usdcny, signed: true),
                        context.tr(
                          '已扣除实盘净入金后的真实复利增值',
                          'Pure market return net of cashflows',
                        ),
                        totalProfit >= 0
                            ? CinemaColors.mintGlow
                            : CinemaColors.coral,
                      ),
                    ],
                  );
                },
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),

        // Year-by-Year Detailed Reconciliation Cards (Newest First)
        if (rows.isEmpty)
          CinemaGlassCard(
            child: Text(
              context.tr(
                '暂无往期年度对账记录，点击上方「补录往期年份」即可存入过往净值与入金数据。',
                'No historical years recorded yet. Click "Add Past Year" above to archive past NAV & deposits.',
              ),
              style: const TextStyle(color: CinemaColors.muted, fontSize: 12.5),
            ),
          )
        else
          for (final r in rows) ...[
            Builder(
              builder: (_) {
                final yr = number(r['year']).round();
                final isCur = r['isCurrentYear'] == true;
                final locked = r['locked'] == true;
                final src = text(r['source'], 'manual');
                final startNav = number(r['startNavUsd']);
                final endNav = number(r['endNavUsd']);
                final navTarget = number(r['plannedNavTargetUsd']);
                final navPct = number(r['navHitPct']);
                final navDelta = number(r['navDeltaUsd']);
                final navHit = r['navHit'] == true;
                final planDep = number(r['plannedDepositUsd']);
                final actDep = number(r['actualDepositUsd']);
                final depPct = number(r['depositHitPct']);
                final depHit = r['depositHit'] == true;
                final profit = number(r['netProfitUsd']);
                final approxRet = number(r['approxReturnPct']);
                final expPct = number(r['expectedReturnPct']);
                final endIw = number(r['endIwPct']);
                final note = text(r['note']);

                final srcBadge = isCur
                    ? context.tr('本年实时 YTD', 'Live YTD')
                    : (locked
                          ? context.tr('已锁定归档', 'Locked')
                          : (src.startsWith('ibkr')
                                ? context.tr('IBKR 自动存档', 'IBKR Archived')
                                : context.tr('手动存档', 'Manual')));

                return CinemaGlassCard(
                  padding: const EdgeInsets.all(14),
                  accentBorder: (navHit
                          ? CinemaColors.mintGlow
                          : CinemaColors.amber)
                      .withValues(alpha: isCur ? 0.42 : 0.22),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Wrap(
                        spacing: 8,
                        runSpacing: 6,
                        alignment: WrapAlignment.spaceBetween,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Wrap(
                            spacing: 7,
                            runSpacing: 5,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              Text(
                                '$yr ${context.tr('年度', '')}',
                                style: const TextStyle(
                                  color: CinemaColors.text,
                                  fontSize: 16,
                                  fontWeight: FontWeight.w900,
                                  fontFeatures: [FontFeature.tabularFigures()],
                                ),
                              ),
                              _pillTag(
                                srcBadge,
                                isCur
                                    ? CinemaColors.sky
                                    : (locked
                                          ? CinemaColors.mintGlow
                                          : CinemaColors.muted),
                              ),
                              _pillTag(
                                navHit
                                    ? context.tr(
                                        'NAV 达标 ${navPct.toStringAsFixed(1)}% ✓',
                                        'NAV Hit ${navPct.toStringAsFixed(1)}% ✓',
                                      )
                                    : context.tr(
                                        'NAV ${navPct.toStringAsFixed(1)}% (${_fmtMoney(navDelta, currency, usdcny, signed: true)})',
                                        'NAV ${navPct.toStringAsFixed(1)}%',
                                      ),
                                navHit ? CinemaColors.mintGlow : CinemaColors.amber,
                              ),
                              _pillTag(
                                depHit
                                    ? context.tr(
                                        '入金 ${depPct.toStringAsFixed(0)}% ✓',
                                        'Deposit ${depPct.toStringAsFixed(0)}% ✓',
                                      )
                                    : context.tr(
                                        '入金 ${depPct.toStringAsFixed(0)}%',
                                        'Deposit ${depPct.toStringAsFixed(0)}%',
                                      ),
                                depHit ? CinemaColors.sky : CinemaColors.coral,
                              ),
                            ],
                          ),
                          if (!isDemo)
                            InkWell(
                              borderRadius: BorderRadius.circular(8),
                              onTap: () => unawaited(
                                _showEditReconciliationDialog(
                                  context,
                                  currency,
                                  usdcny,
                                  existing: r,
                                ),
                              ),
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 9,
                                  vertical: 4,
                                ),
                                decoration: BoxDecoration(
                                  color: Colors.white.withValues(alpha: 0.05),
                                  borderRadius: BorderRadius.circular(8),
                                  border: Border.all(color: CinemaColors.border),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    const Icon(
                                      Icons.edit_outlined,
                                      size: 12,
                                      color: CinemaColors.muted,
                                    ),
                                    const SizedBox(width: 4),
                                    Text(
                                      context.tr('编辑 / 锁定', 'Edit / Lock'),
                                      style: const TextStyle(
                                        color: CinemaColors.muted,
                                        fontSize: 11,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      LayoutBuilder(
                        builder: (_, mc) {
                          final cols = mc.maxWidth >= 680 ? 4 : 2;
                          final mw = (mc.maxWidth - (cols - 1) * 10) / cols;
                          Widget stat(String k, String v, Color vc) => SizedBox(
                            width: mw,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  k,
                                  style: const TextStyle(
                                    color: CinemaColors.faint,
                                    fontSize: 10.5,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  v,
                                  style: TextStyle(
                                    color: vc,
                                    fontSize: 13.2,
                                    fontWeight: FontWeight.w800,
                                    fontFeatures: const [
                                      FontFeature.tabularFigures(),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          );
                          return Wrap(
                            spacing: 10,
                            runSpacing: 8,
                            children: [
                              stat(
                                context.tr('年初 → 年末净值', 'Start -> End NAV'),
                                '${_fmtMoney(startNav, currency, usdcny)} → ${_fmtMoney(endNav, currency, usdcny)}',
                                CinemaColors.text,
                              ),
                              stat(
                                context.tr(
                                  '年度达标线（预期 ${expPct.toStringAsFixed(0)}%）',
                                  'NAV Line (${expPct.toStringAsFixed(0)}% exp)',
                                ),
                                _fmtMoney(navTarget, currency, usdcny),
                                CinemaColors.amber,
                              ),
                              stat(
                                context.tr('实盘入金 / 计划', 'Actual / Plan Deposit'),
                                '${_fmtMoney(actDep, currency, usdcny)} / ${_fmtMoney(planDep, currency, usdcny)}',
                                CinemaColors.sky,
                              ),
                              stat(
                                context.tr('当年净赚（年末 I/W ${endIw.toStringAsFixed(1)}%）', 'Net Gain (I/W ${endIw.toStringAsFixed(1)}%)'),
                                '${_fmtMoney(profit, currency, usdcny, signed: true)} (${approxRet >= 0 ? '+' : ''}${approxRet.toStringAsFixed(1)}%)',
                                profit >= 0
                                    ? CinemaColors.mintGlow
                                    : CinemaColors.coral,
                              ),
                            ],
                          );
                        },
                      ),
                      const SizedBox(height: 10),
                      _goalProgressRow(
                        context.tr('年度 NAV 达标进度', 'Annual NAV Target Completion'),
                        navPct,
                        navHit ? CinemaColors.mintGlow : CinemaColors.amber,
                      ),
                      const SizedBox(height: 7),
                      _goalProgressRow(
                        context.tr('年度入金纪律完成度', 'Annual Deposit Discipline'),
                        depPct,
                        depHit ? CinemaColors.sky : CinemaColors.coral,
                      ),
                      if (note.isNotEmpty) ...[
                        const SizedBox(height: 8),
                        Text(
                          '📝 $note',
                          style: const TextStyle(
                            color: CinemaColors.muted,
                            fontSize: 11.2,
                            height: 1.35,
                          ),
                        ),
                      ],
                    ],
                  ),
                );
              },
            ),
            const SizedBox(height: 10),
          ],
      ],
    );
  }

  Future<void> _showEditReconciliationDialog(
    BuildContext context,
    AppCurrency currency,
    double usdcny, {
    Map<String, dynamic>? existing,
    bool defaultLock = false,
  }) async {
    final mult = currency == AppCurrency.cny ? usdcny : 1.0;
    final unit = currency == AppCurrency.cny ? '¥' : '\$';
    final defYear = existing != null
        ? number(existing['year']).round()
        : DateTime.now().year - 1;
    String fmtInit(dynamic v) {
      final n = nullableNumber(v);
      return n != null ? (n * mult).toStringAsFixed(0) : '';
    }

    final yearCtrl = TextEditingController(text: '$defYear');
    final startCtrl = TextEditingController(text: fmtInit(existing?['startNavUsd']));
    final endCtrl = TextEditingController(text: fmtInit(existing?['endNavUsd']));
    final planDepCtrl = TextEditingController(
      text: fmtInit(existing?['plannedDepositUsd'] ?? _goals['annualDepositTargetUsd']),
    );
    final actDepCtrl = TextEditingController(text: fmtInit(existing?['actualDepositUsd']));
    final expCtrl = TextEditingController(
      text: (nullableNumber(existing?['expectedReturnPct']) ??
              nullableNumber(_goals['expectedAnnualReturnPct']) ??
              10.0)
          .toStringAsFixed(0),
    );
    final noteCtrl = TextEditingController(text: text(existing?['note']));
    var locked = existing?['locked'] == true || defaultLock;

    await showDialog<void>(
      context: context,
      builder: (dCtx) => StatefulBuilder(
        builder: (ctx, setModalState) => AlertDialog(
          backgroundColor: CinemaColors.glassElevated,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: const BorderSide(color: CinemaColors.borderBright),
          ),
          title: Text(
            existing != null
                ? ctx.tr('编辑 / 归档 $defYear 年度对账', 'Edit / Archive $defYear Reconciliation')
                : ctx.tr('补录往期年度对账数据', 'Backfill Past Annual Record'),
            style: const TextStyle(
              color: CinemaColors.text,
              fontSize: 15,
              fontWeight: FontWeight.w800,
            ),
          ),
          content: SingleChildScrollView(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 430),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: _darkInput(
                          yearCtrl,
                          ctx.tr('年份 (如 2024)', 'Year (e.g. 2024)'),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: _darkInput(
                          expCtrl,
                          ctx.tr('当年预期回报 (%)', 'Expected Return (%)'),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: _darkInput(
                          startCtrl,
                          ctx.tr('年初净值 ($unit)', 'Start NAV ($unit)'),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: _darkInput(
                          endCtrl,
                          ctx.tr('年末净值 ($unit)', 'End NAV ($unit)'),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: _darkInput(
                          planDepCtrl,
                          ctx.tr('计划入金 ($unit)', 'Planned Deposit ($unit)'),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: _darkInput(
                          actDepCtrl,
                          ctx.tr('实际入金 ($unit)', 'Actual Deposit ($unit)'),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: noteCtrl,
                    style: const TextStyle(color: CinemaColors.text, fontSize: 13),
                    decoration: InputDecoration(
                      isDense: true,
                      filled: true,
                      fillColor: CinemaColors.bgDeep,
                      labelText: ctx.tr('年度复盘备注（选填）', 'Annual Review Note (optional)'),
                      labelStyle: const TextStyle(
                        color: CinemaColors.muted,
                        fontSize: 12,
                      ),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      CinemaMiniSwitch(
                        value: locked,
                        onChanged: (v) => setModalState(() => locked = v),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          ctx.tr(
                            '结账锁定此年记录（永久保存，不被 IBKR 滚动账单覆盖）',
                            'Lock archived record (permanent, never overwritten by broker sync)',
                          ),
                          style: const TextStyle(
                            color: CinemaColors.muted,
                            fontSize: 11.2,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          actions: [
            if (existing != null && existing['isCurrentYear'] != true)
              TextButton(
                onPressed: () async {
                  Navigator.of(dCtx).pop();
                  try {
                    await widget.api.deleteJson(
                      '/api/portfolio/reconciliation/$defYear',
                    );
                    await _loadPrivateCockpit(silent: true, forceRefresh: true);
                  } catch (_) {}
                },
                child: Text(
                  ctx.tr('删除', 'Delete'),
                  style: const TextStyle(color: CinemaColors.coral),
                ),
              ),
            TextButton(
              onPressed: () => Navigator.of(dCtx).pop(),
              child: Text(ctx.tr('取消', 'Cancel')),
            ),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: CinemaColors.mintGlow,
                foregroundColor: const Color(0xFF04120D),
              ),
              onPressed: () async {
                final yr = int.tryParse(yearCtrl.text.trim());
                if (yr == null || yr < 2000 || yr > 2100) return;
                double toUsd(String raw) {
                  final v = double.tryParse(raw.replaceAll(RegExp(r'[^0-9.-]'), '')) ?? 0.0;
                  return currency == AppCurrency.cny ? v / usdcny : v;
                }

                Navigator.of(dCtx).pop();
                try {
                  await widget.api.putJson('/api/portfolio/reconciliation/$yr', {
                    'startNavUsd': math.max(0.0, toUsd(startCtrl.text)),
                    'endNavUsd': math.max(0.0, toUsd(endCtrl.text)),
                    'plannedDepositUsd': math.max(0.0, toUsd(planDepCtrl.text)),
                    'actualDepositUsd': toUsd(actDepCtrl.text),
                    'expectedReturnPct': (double.tryParse(
                              expCtrl.text.trim().replaceAll('%', ''),
                            ) ??
                            10.0)
                        .clamp(0.0, 50.0),
                    'source': existing != null
                        ? text(existing['source'], 'manual')
                        : 'manual',
                    'locked': locked,
                    'note': noteCtrl.text.trim(),
                  });
                  await _loadPrivateCockpit(silent: true, forceRefresh: true);
                  if (mounted) {
                    setState(() {
                      _syncNotice = context.tr(
                        '已保存 $yr 年度对账档案 ✓',
                        'Saved $yr reconciliation record ✓',
                      );
                    });
                  }
                } catch (_) {}
              },
              child: Text(
                ctx.tr('保存至云端档案', 'Save Archive'),
                style: const TextStyle(fontWeight: FontWeight.w800),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ── SUB-TAB 4: NATIVE IBKR FLEX SYNC & DIGEST PREFERENCES ──────────────────

  Widget _buildBrokerAndSettingsSection(
    BuildContext context,
    AppCurrency currency,
    double usdcny, {
    required bool hasIbkr,
  }) {
    final digestEnabled = _goals['weeklyDigestEnabled'] == true;
    final conn = _ibkrConnection ?? const <String, dynamic>{};
    final registered =
        truthy(conn['registered']) || truthy(conn['configured']) || hasIbkr;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        CinemaGlassCard(
          padding: const EdgeInsets.all(14),
          child: Wrap(
            spacing: 12,
            runSpacing: 10,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  CinemaMiniSwitch(
                    value: digestEnabled,
                    onChanged: (v) async {
                      setState(
                        () => _goals = {..._goals, 'weeklyDigestEnabled': v},
                      );
                      try {
                        await widget.api.putJson('/api/portfolio/goals', {
                          'weeklyDigestEnabled': v,
                        });
                        if (v) fireTelemetryEvent('digest_opt_in', tab: 'wealth');
                      } catch (_) {}
                    },
                  ),
                  const SizedBox(width: 8),
                  Text(
                    context.tr(
                      '周五收盘 30 秒邮件简报（目标进度 · I/W · 杠杆与上盾状态）',
                      'Friday Post-Close 30s Digest (Progress · I/W · Shield)',
                    ),
                    style: const TextStyle(
                      color: CinemaColors.text,
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
              TextButton.icon(
                onPressed: widget.onJumpToFireTab,
                icon: const Icon(
                  Icons.explore_outlined,
                  size: 15,
                  color: CinemaColors.mintGlow,
                ),
                label: Text(
                  context.tr('打开 45 年退休压测 →', 'Open 45Y FIRE Lab →'),
                  style: const TextStyle(
                    color: CinemaColors.mintGlow,
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        if (conn.isNotEmpty)
          CinemaGlassCard(
            padding: const EdgeInsets.all(14),
            child: registered
                ? PortfolioConnectionStatusPanel(
                    connection: conn,
                    api: widget.api,
                    palette: widget.palette,
                    onRefresh: _loadPrivateCockpit,
                  )
                : PortfolioConnectionPanel(
                    connection: conn,
                    api: widget.api,
                    palette: widget.palette,
                    onConnected: _loadPrivateCockpit,
                  ),
          ),
      ],
    );
  }

  Widget _goalProgressRow(String label, double pct, Color color) {
    final clamped = pct.clamp(0.0, 100.0);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: CinemaColors.muted,
                  fontSize: 11.5,
                ),
              ),
            ),
            const SizedBox(width: 8),
            Text(
              '${pct.toStringAsFixed(1)}%',
              style: TextStyle(
                color: color,
                fontSize: 12,
                fontWeight: FontWeight.w800,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ],
        ),
        const SizedBox(height: 5),
        ClipRRect(
          borderRadius: BorderRadius.circular(5),
          child: Container(
            height: 7,
            color: Colors.white.withValues(alpha: 0.06),
            alignment: Alignment.centerLeft,
            child: FractionallySizedBox(
              widthFactor: (clamped / 100.0).clamp(0.02, 1.0),
              child: Container(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [color.withValues(alpha: 0.55), color],
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _darkInput(TextEditingController ctrl, String label) {
    return TextField(
      controller: ctrl,
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      style: const TextStyle(
        color: CinemaColors.text,
        fontSize: 13.5,
        fontFeatures: [FontFeature.tabularFigures()],
      ),
      decoration: InputDecoration(
        isDense: true,
        filled: true,
        fillColor: CinemaColors.bgDeep,
        labelText: label,
        labelStyle: const TextStyle(color: CinemaColors.muted, fontSize: 12),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: const BorderSide(color: CinemaColors.border),
        ),
      ),
    );
  }

  // ── 5-PARAMETER CLEAN SETTINGS MODAL ───────────────────────────────────────

  Future<void> _showFivePlanSettingsDialog(BuildContext context) async {
    final currency = context.displayCurrency;
    final usdcny = context.fxUsdCny;
    final mult = currency == AppCurrency.cny ? usdcny : 1.0;
    final unit = currency == AppCurrency.cny ? '¥' : '\$';
    final sum = asMap(_cockpit?['summary']);
    final comp = asMap(_cockpit?['completion']);

    String initAmt(dynamic usdVal, double fallbackUsd) {
      final v = nullableNumber(usdVal) ?? fallbackUsd;
      return (v * mult).toStringAsFixed(0);
    }

    final ageCtrl = TextEditingController(
      text: '${(nullableNumber(_goals['age'] ?? comp['age']) ?? 36).round()}',
    );
    final retireAgeCtrl = TextEditingController(
      text:
          '${(nullableNumber(_goals['targetRetireAge'] ?? comp['targetRetireAge']) ?? 52).round()}',
    );
    final incomeCtrl = TextEditingController(
      text: initAmt(_goals['annualIncomeUsd'] ?? sum['annualIncomeUsd'], 120000),
    );
    final depositCtrl = TextEditingController(
      text: initAmt(
        _goals['annualDepositTargetUsd'] ?? sum['annualDepositPlanUsd'],
        60000,
      ),
    );
    final retireTargetCtrl = TextEditingController(
      text: initAmt(
        _goals['targetRetirementNavUsd'] ?? sum['targetRetirementNavUsd'],
        1500000,
      ),
    );
    final expenseCtrl = TextEditingController(
      text: initAmt(_goals['annualExpenseUsd'] ?? sum['annualExpenseUsd'], 60000),
    );
    final expRetVal = nullableNumber(_goals['expectedAnnualReturnPct']) ?? 10.0;
    final expRetCtrl = TextEditingController(
      text: expRetVal.toStringAsFixed(
        expRetVal == expRetVal.roundToDouble() ? 0 : 1,
      ),
    );
    final debtCtrl = TextEditingController(
      text: initAmt(_goals['offBrokerDebtUsd'], 0),
    );

    await showDialog<void>(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        backgroundColor: CinemaColors.glassElevated,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: const BorderSide(color: CinemaColors.borderBright),
        ),
        title: Text(
          dialogCtx.tr(
            '设置我的 5 项人生财务参数',
            'Configure Your 5 Wealth Parameters',
          ),
          style: const TextStyle(
            color: CinemaColors.text,
            fontSize: 15.5,
            fontWeight: FontWeight.w800,
          ),
        ),
        content: SingleChildScrollView(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 440),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: _darkInput(
                        ageCtrl,
                        dialogCtx.tr('当前年龄', 'Current Age'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _darkInput(
                        retireAgeCtrl,
                        dialogCtx.tr('目标退休年龄', 'Retire Age'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                _darkInput(
                  incomeCtrl,
                  dialogCtx.tr('家庭年收入 ($unit/年)', 'Annual Income ($unit/yr)'),
                ),
                const SizedBox(height: 10),
                _darkInput(
                  depositCtrl,
                  dialogCtx.tr(
                    '年度入金计划 ($unit/年，决定 I/W 状态)',
                    'Annual Deposit Plan ($unit/yr · Drives I/W)',
                  ),
                ),
                const SizedBox(height: 10),
                _darkInput(
                  retireTargetCtrl,
                  dialogCtx.tr(
                    '退休目标净资产 ($unit)',
                    'Retirement Target Net Worth ($unit)',
                  ),
                ),
                const SizedBox(height: 10),
                _darkInput(
                  expenseCtrl,
                  dialogCtx.tr(
                    '退休后每年提取金额 ($unit/年)',
                    'Annual Retirement Withdrawal ($unit/yr)',
                  ),
                ),
                const SizedBox(height: 10),
                _darkInput(
                  expRetCtrl,
                  dialogCtx.tr(
                    '预期年化回报率 (%，默认 10 · 推算今年 NAV 达标线)',
                    'Expected Annual Return (%, default 10 · Annual NAV Target)',
                  ),
                ),
                const SizedBox(height: 10),
                _darkInput(
                  debtCtrl,
                  dialogCtx.tr(
                    '场外低息负债余额 ($unit，选填)',
                    'Off-Broker Debt ($unit, optional)',
                  ),
                ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogCtx).pop(),
            child: Text(dialogCtx.tr('取消', 'Cancel')),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: CinemaColors.mintGlow,
              foregroundColor: const Color(0xFF04120D),
            ),
            onPressed: () async {
              double? parseUsd(String raw) {
                final v = double.tryParse(
                  raw.replaceAll(RegExp(r'[^0-9.]'), ''),
                );
                if (v == null) return null;
                return currency == AppCurrency.cny ? v / usdcny : v;
              }

              final depUsd = parseUsd(depositCtrl.text);
              final retUsd = parseUsd(retireTargetCtrl.text);
              Navigator.of(dialogCtx).pop();
              try {
                await widget.api.putJson('/api/portfolio/goals', {
                  if (double.tryParse(ageCtrl.text.trim()) != null)
                    'age': double.parse(ageCtrl.text.trim()),
                  if (double.tryParse(retireAgeCtrl.text.trim()) != null)
                    'targetRetireAge': double.parse(retireAgeCtrl.text.trim()),
                  if (parseUsd(incomeCtrl.text) != null)
                    'annualIncomeUsd': parseUsd(incomeCtrl.text),
                  if (depUsd != null) ...{
                    'annualDepositTargetUsd': depUsd,
                    'monthlyDepositPlanUsd': depUsd / 12.0,
                  },
                  if (retUsd != null) ...{
                    'targetRetirementNavUsd': retUsd,
                    'annualNavTargetUsd': null,
                  },
                  if (double.tryParse(expRetCtrl.text.trim().replaceAll('%', '')) != null)
                    'expectedAnnualReturnPct': double.parse(
                      expRetCtrl.text.trim().replaceAll('%', ''),
                    ).clamp(0.0, 50.0),
                  if (parseUsd(expenseCtrl.text) != null)
                    'annualExpenseUsd': parseUsd(expenseCtrl.text),
                  if (parseUsd(debtCtrl.text) != null)
                    'offBrokerDebtUsd': parseUsd(debtCtrl.text),
                });
                fireTelemetryEvent('goal_saved', tab: 'wealth');
                await _loadPrivateCockpit(silent: true, forceRefresh: true);
                widget.onGoalsSaved?.call();
              } catch (_) {}
            },
            child: Text(
              dialogCtx.tr('保存并自动更新信号', 'Save & Recalculate'),
              style: const TextStyle(fontWeight: FontWeight.w800),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _showAddDepositDialog(BuildContext context) async {
    final currency = context.displayCurrency;
    final usdcny = context.fxUsdCny;
    final unit = currency == AppCurrency.cny ? '¥' : '\$';
    final amountCtrl = TextEditingController();
    final navAfterCtrl = TextEditingController();
    final noteCtrl = TextEditingController();
    String kind = 'deposit';

    await showDialog<void>(
      context: context,
      builder: (dialogCtx) => StatefulBuilder(
        builder: (ctx, setModalState) => AlertDialog(
          backgroundColor: CinemaColors.glassElevated,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: const BorderSide(color: CinemaColors.borderBright),
          ),
          title: Text(
            ctx.tr('记一笔现金流 / 净值快照', 'Log Deposit / NAV Snapshot'),
            style: const TextStyle(
              color: CinemaColors.text,
              fontSize: 15.5,
              fontWeight: FontWeight.w800,
            ),
          ),
          content: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 400),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Wrap(
                  spacing: 6,
                  children: [
                    ChoiceChip(
                      label: Text(ctx.tr('新入金 (+)', 'Deposit (+)')),
                      selected: kind == 'deposit',
                      onSelected: (_) => setModalState(() => kind = 'deposit'),
                    ),
                    ChoiceChip(
                      label: Text(ctx.tr('出金 (-)', 'Withdraw (-)')),
                      selected: kind == 'withdrawal',
                      onSelected: (_) =>
                          setModalState(() => kind = 'withdrawal'),
                    ),
                    ChoiceChip(
                      label: Text(ctx.tr('仅更新净值', 'NAV Snapshot')),
                      selected: kind == 'snapshot',
                      onSelected: (_) => setModalState(() => kind = 'snapshot'),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                if (kind != 'snapshot') ...[
                  _darkInput(
                    amountCtrl,
                    ctx.tr('本次金额 ($unit)', 'Amount ($unit)'),
                  ),
                  const SizedBox(height: 10),
                ],
                _darkInput(
                  navAfterCtrl,
                  ctx.tr(
                    '变动后最新总净值 ($unit，选填)',
                    'Updated Total NAV ($unit, optional)',
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: noteCtrl,
                  style: const TextStyle(
                    color: CinemaColors.text,
                    fontSize: 13,
                  ),
                  decoration: InputDecoration(
                    isDense: true,
                    filled: true,
                    fillColor: CinemaColors.bgDeep,
                    labelText: ctx.tr('备注（如 12月工资定投）', 'Note (optional)'),
                    labelStyle: const TextStyle(
                      color: CinemaColors.muted,
                      fontSize: 12,
                    ),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogCtx).pop(),
              child: Text(ctx.tr('取消', 'Cancel')),
            ),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: CinemaColors.mintGlow,
                foregroundColor: const Color(0xFF04120D),
              ),
              onPressed: () async {
                double toUsd(String raw) {
                  final v =
                      double.tryParse(raw.replaceAll(RegExp(r'[^0-9.]'), '')) ??
                      0;
                  return currency == AppCurrency.cny ? v / usdcny : v;
                }

                final amtUsd = toUsd(amountCtrl.text);
                final navUsd = toUsd(navAfterCtrl.text);
                Navigator.of(dialogCtx).pop();
                try {
                  await widget.api.postJson('/api/portfolio/manual-deposits', {
                    'date': DateTime.now().toIso8601String().substring(0, 10),
                    'kind': kind,
                    'amountUsd': amtUsd,
                    if (navUsd > 0) 'navAfterUsd': navUsd,
                    'note': noteCtrl.text.trim(),
                  });
                  fireTelemetryEvent(
                    'portfolio_deposit_add',
                    tab: 'wealth',
                    detail: kind,
                  );
                  await _loadPrivateCockpit();
                } catch (_) {}
              },
              child: Text(
                ctx.tr('保存', 'Save'),
                style: const TextStyle(fontWeight: FontWeight.w800),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _WealthPoint {
  const _WealthPoint(this.label, this.nav, this.cumDeposit, this.depositBar);
  final String label;
  final double nav;
  final double cumDeposit;
  final double depositBar;
}

/// Interactive Dark-Obsidian Wealth Ledger Chart with proportional tight Y-axis,
/// live hover/touch scrubber readout bar, crosshair, glowing dots & floating glass HUD.
class _InteractiveWealthLedgerChart extends StatefulWidget {
  const _InteractiveWealthLedgerChart({
    required this.points,
    required this.targetNavUsd,
    required this.currency,
    required this.usdcny,
    required this.hideAmounts,
    required this.height,
    this.targetLabelZh = '今年达标线',
    this.targetLabelEn = 'Year Line',
  });

  final List<_WealthPoint> points;
  final double? targetNavUsd;
  final AppCurrency currency;
  final double usdcny;
  final bool hideAmounts;
  final double height;
  final String targetLabelZh;
  final String targetLabelEn;

  @override
  State<_InteractiveWealthLedgerChart> createState() =>
      _InteractiveWealthLedgerChartState();
}

class _InteractiveWealthLedgerChartState
    extends State<_InteractiveWealthLedgerChart> {
  int? _hoverIdx;

  String _fmt(double v, {bool signed = false, bool compact = true}) {
    if (widget.hideAmounts) return '••••';
    return formatCinemaMoney(
      v,
      widget.currency,
      usdcny: widget.usdcny,
      signed: signed,
      compact: compact,
    );
  }

  @override
  Widget build(BuildContext context) {
    final pts = widget.points;
    if (pts.length < 2) return const SizedBox.shrink();
    final isZh = context.isChinese;

    final activeIdx = (_hoverIdx ?? (pts.length - 1)).clamp(0, pts.length - 1);
    final pt = pts[activeIdx];
    final gainUsd = pt.nav - pt.cumDeposit;
    final gainPct = pt.cumDeposit > 0 ? (gainUsd / pt.cumDeposit * 100.0) : 0.0;
    var runningPeak = 0.0;
    for (var i = 0; i <= activeIdx; i++) {
      if (pts[i].nav > runningPeak) runningPeak = pts[i].nav;
    }
    final ddPct = runningPeak > 0 ? ((pt.nav / runningPeak - 1.0) * 100.0) : 0.0;
    final isHovering = _hoverIdx != null;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
          decoration: BoxDecoration(
            color: isHovering
                ? const Color(0xFF101925)
                : CinemaColors.surface1.withValues(alpha: 0.72),
            borderRadius: BorderRadius.circular(9),
            border: Border.all(
              color: isHovering
                  ? CinemaColors.mintGlow.withValues(alpha: 0.42)
                  : CinemaColors.border,
            ),
          ),
          child: Wrap(
            spacing: 12,
            runSpacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                pt.label,
                style: const TextStyle(
                  color: CinemaColors.text,
                  fontSize: 11.5,
                  fontWeight: FontWeight.w800,
                  fontFeatures: [FontFeature.tabularFigures()],
                ),
              ),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 8,
                    height: 8,
                    decoration: const BoxDecoration(
                      color: CinemaColors.mintGlow,
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 5),
                  Text(
                    '${isZh ? '总净值' : 'NAV'} ${_fmt(pt.nav)}',
                    style: const TextStyle(
                      color: CinemaColors.mintGlow,
                      fontSize: 11.5,
                      fontWeight: FontWeight.w800,
                      fontFeatures: [FontFeature.tabularFigures()],
                    ),
                  ),
                ],
              ),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(width: 9, height: 2, color: CinemaColors.sky),
                  const SizedBox(width: 5),
                  Text(
                    '${isZh ? '累计净投入' : 'Net Deposits'} ${_fmt(pt.cumDeposit)}',
                    style: const TextStyle(
                      color: CinemaColors.sky,
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                      fontFeatures: [FontFeature.tabularFigures()],
                    ),
                  ),
                ],
              ),
              Text(
                '${isZh ? '净赚' : 'Profit'} ${_fmt(gainUsd, signed: true)} (${gainPct >= 0 ? '+' : ''}${gainPct.toStringAsFixed(1)}%)',
                style: TextStyle(
                  color: gainUsd >= 0
                      ? CinemaColors.mintGlow
                      : CinemaColors.coral,
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
              Text(
                ddPct > -0.05
                    ? (isZh ? '★ 区间新高' : '★ High')
                    : '${isZh ? '距高点' : 'DD'} ${ddPct.toStringAsFixed(1)}%',
                style: TextStyle(
                  color: ddPct > -0.05
                      ? CinemaColors.amber
                      : (ddPct <= -10
                            ? CinemaColors.coral
                            : CinemaColors.muted),
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
              if (pt.depositBar.abs() >= 1)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 1.5,
                  ),
                  decoration: BoxDecoration(
                    color:
                        (pt.depositBar >= 0
                                ? CinemaColors.mintGlow
                                : CinemaColors.coral)
                            .withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(5),
                  ),
                  child: Text(
                    '${isZh ? '当期入金' : 'Flow'} ${_fmt(pt.depositBar, signed: true)}',
                    style: TextStyle(
                      color: pt.depositBar >= 0
                          ? CinemaColors.mintGlow
                          : CinemaColors.coral,
                      fontSize: 10.5,
                      fontWeight: FontWeight.w800,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        SizedBox(
          height: widget.height,
          child: LayoutBuilder(
            builder: (_, c) {
              const padL = 56.0;
              const padR = 16.0;
              final plotW = math.max(10.0, c.maxWidth - padL - padR);

              void updateScrub(double dx) {
                final frac = ((dx - padL) / plotW).clamp(0.0, 1.0);
                final idx = (frac * (pts.length - 1)).round().clamp(
                  0,
                  pts.length - 1,
                );
                if (_hoverIdx != idx) {
                  setState(() => _hoverIdx = idx);
                }
              }

              final hoverX =
                  padL + (activeIdx / math.max(1, pts.length - 1)) * plotW;
              final showFloating = isHovering && c.maxWidth >= 320;
              const tipW = 198.0;
              final placeLeft = hoverX > c.maxWidth * 0.60;
              final tipLeft = (placeLeft ? hoverX - tipW - 14 : hoverX + 14)
                  .clamp(padL + 4, math.max(padL + 4, c.maxWidth - tipW - 8))
                  .toDouble();

              return MouseRegion(
                cursor: SystemMouseCursors.precise,
                onHover: (e) => updateScrub(e.localPosition.dx),
                onExit: (_) {
                  if (_hoverIdx != null) setState(() => _hoverIdx = null);
                },
                child: GestureDetector(
                  onTapDown: (e) => updateScrub(e.localPosition.dx),
                  onHorizontalDragUpdate: (e) => updateScrub(e.localPosition.dx),
                  onHorizontalDragEnd: (_) => setState(() => _hoverIdx = null),
                  child: Stack(
                    clipBehavior: Clip.none,
                    children: [
                      Positioned.fill(
                        child: CustomPaint(
                          key: const ValueKey('wealth-ledger-canvas'),
                          painter: _CinemaWealthLedgerPainter(
                            points: pts,
                            targetNavUsd: widget.targetNavUsd,
                            targetLabelZh: widget.targetLabelZh,
                            targetLabelEn: widget.targetLabelEn,
                            currency: widget.currency,
                            usdcny: widget.usdcny,
                            isZh: isZh,
                            activeIndex: _hoverIdx,
                            hideAmounts: widget.hideAmounts,
                          ),
                        ),
                      ),
                      if (showFloating)
                        Positioned(
                          left: tipLeft,
                          top: 12,
                          width: tipW,
                          child: IgnorePointer(
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 8,
                              ),
                              decoration: BoxDecoration(
                                color: const Color(
                                  0xFF0A111B,
                                ).withValues(alpha: 0.94),
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(
                                  color: CinemaColors.mintGlow.withValues(
                                    alpha: 0.42,
                                  ),
                                ),
                                boxShadow: [
                                  BoxShadow(
                                    color: Colors.black.withValues(alpha: 0.55),
                                    blurRadius: 16,
                                    offset: const Offset(0, 6),
                                  ),
                                ],
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Row(
                                    children: [
                                      Text(
                                        pt.label,
                                        style: const TextStyle(
                                          color: CinemaColors.text,
                                          fontSize: 11,
                                          fontWeight: FontWeight.w800,
                                          fontFeatures: [
                                            FontFeature.tabularFigures(),
                                          ],
                                        ),
                                      ),
                                      const Spacer(),
                                      Text(
                                        ddPct > -0.05
                                            ? (isZh ? '新高' : 'Peak')
                                            : '${ddPct.toStringAsFixed(1)}%',
                                        style: TextStyle(
                                          color: ddPct > -0.05
                                              ? CinemaColors.amber
                                              : CinemaColors.muted,
                                          fontSize: 10,
                                          fontWeight: FontWeight.w700,
                                          fontFeatures: const [
                                            FontFeature.tabularFigures(),
                                          ],
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 5),
                                  _tipLine(
                                    isZh ? '总净值 NAV' : 'Total NAV',
                                    _fmt(pt.nav),
                                    CinemaColors.mintGlow,
                                  ),
                                  _tipLine(
                                    isZh ? '累计净投入' : 'Net Deposits',
                                    _fmt(pt.cumDeposit),
                                    CinemaColors.sky,
                                  ),
                                  _tipLine(
                                    isZh ? '累计净赚' : 'Net Profit',
                                    '${_fmt(gainUsd, signed: true)} (${gainPct >= 0 ? '+' : ''}${gainPct.toStringAsFixed(1)}%)',
                                    gainUsd >= 0
                                        ? CinemaColors.mintGlow
                                        : CinemaColors.coral,
                                  ),
                                  if (pt.depositBar.abs() >= 1)
                                    _tipLine(
                                      isZh ? '当期净入金' : 'Period Flow',
                                      _fmt(pt.depositBar, signed: true),
                                      pt.depositBar >= 0
                                          ? CinemaColors.amber
                                          : CinemaColors.coral,
                                    ),
                                ],
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _tipLine(String k, String v, Color vc) => Padding(
    padding: const EdgeInsets.only(top: 2.5),
    child: Row(
      children: [
        Text(
          k,
          style: const TextStyle(color: CinemaColors.muted, fontSize: 10),
        ),
        const Spacer(),
        Text(
          v,
          style: TextStyle(
            color: vc,
            fontSize: 10.5,
            fontWeight: FontWeight.w800,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
      ],
    ),
  );
}

class _CinemaWealthLedgerPainter extends CustomPainter {
  _CinemaWealthLedgerPainter({
    required this.points,
    required this.targetNavUsd,
    required this.currency,
    required this.usdcny,
    required this.isZh,
    this.activeIndex,
    this.hideAmounts = false,
    this.targetLabelZh = '今年达标线',
    this.targetLabelEn = 'Year Line',
  });

  final List<_WealthPoint> points;
  final double? targetNavUsd;
  final AppCurrency currency;
  final double usdcny;
  final bool isZh;
  final int? activeIndex;
  final bool hideAmounts;
  final String targetLabelZh;
  final String targetLabelEn;

  @override
  void paint(Canvas canvas, Size size) {
    if (points.length < 2) return;
    const padL = 56.0;
    const padR = 16.0;
    const padT = 12.0;
    const padB = 24.0;
    final w = math.max(10.0, size.width - padL - padR);
    final totalH = math.max(60.0, size.height - padT - padB);
    final curveH = totalH * 0.74;
    final barTop = padT + curveH + 14;
    final barH = math.max(22.0, totalH * 0.20);

    final vals = <double>[];
    for (final p in points) {
      vals.add(p.nav);
      vals.add(p.cumDeposit);
    }
    final dataMin = vals.reduce(math.min);
    final dataMax = vals.reduce(math.max);
    final dataSpan = math.max(dataMax * 0.08, dataMax - dataMin);

    final showTargetOnAxis =
        !hideAmounts &&
        targetNavUsd != null &&
        targetNavUsd! > 0 &&
        targetNavUsd! <= dataMax * 2.2;
    if (showTargetOnAxis) vals.add(targetNavUsd!);

    // Tight Snowball-style Y-axis domain so the curve always fills ~86% of vertical
    // height (never squashed flat by coarse 100k step rounding!).
    final yMin = math.max(0.0, dataMin - dataSpan * 0.06);
    final yMax =
        (showTargetOnAxis ? math.max(dataMax, targetNavUsd!) : dataMax) +
        dataSpan * 0.08;
    final span = math.max(1.0, yMax - yMin);
    final ticks = [
      for (var t = 0; t <= 4; t++) yMin + (span * t / 4.0),
    ];

    double xOf(int i) => padL + (i / (points.length - 1)) * w;
    double yOf(double v) => padT + curveH - ((v - yMin) / span) * curveH;

    final gridPaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.06)
      ..strokeWidth = 0.8;
    for (final v in ticks) {
      final y = yOf(v);
      if (y < padT - 2 || y > padT + curveH + 2) continue;
      canvas.drawLine(Offset(padL, y), Offset(padL + w, y), gridPaint);
      _drawLbl(
        canvas,
        hideAmounts
            ? '•••'
            : formatCinemaMoney(v, currency, usdcny: usdcny, compact: true),
        Offset(2, y - 6),
        CinemaColors.faint,
        10.0,
      );
    }

    for (var i = 0; i < points.length - 1; i++) {
      final p0 = points[i];
      final p1 = points[i + 1];
      final poly = Path()
        ..moveTo(xOf(i), yOf(p0.nav))
        ..lineTo(xOf(i + 1), yOf(p1.nav))
        ..lineTo(xOf(i + 1), yOf(p1.cumDeposit))
        ..lineTo(xOf(i), yOf(p0.cumDeposit))
        ..close();
      final gain = (p0.nav + p1.nav) >= (p0.cumDeposit + p1.cumDeposit);
      canvas.drawPath(
        poly,
        Paint()
          ..color = (gain ? CinemaColors.mintGlow : CinemaColors.coral)
              .withValues(alpha: 0.15),
      );
    }

    if (showTargetOnAxis) {
      final ty = yOf(targetNavUsd!).clamp(padT, padT + curveH);
      paintCinemaGlowSeries(
        canvas,
        [Offset(padL, ty), Offset(padL + w, ty)],
        CinemaColors.amber,
        strokeWidth: 1.3,
        dashed: true,
        terminalDot: false,
      );
      final targetStr =
          '★ ${isZh ? targetLabelZh : targetLabelEn} ${formatCinemaMoney(targetNavUsd!, currency, usdcny: usdcny, compact: true)}';
      paintCinemaRefPill(
        canvas,
        targetStr,
        Offset(math.max(padL + 6, padL + w - 148), math.max(padT + 2, ty - 18)),
        CinemaColors.amber,
      );
    }

    final depPts = <Offset>[];
    for (var i = 0; i < points.length; i++) {
      if (i > 0) {
        depPts.add(Offset(xOf(i), yOf(points[i - 1].cumDeposit)));
      }
      depPts.add(Offset(xOf(i), yOf(points[i].cumDeposit)));
    }
    paintCinemaGlowSeries(
      canvas,
      depPts,
      CinemaColors.sky,
      strokeWidth: 1.8,
      dashed: true,
      terminalDot: false,
    );

    final navPts = [
      for (var i = 0; i < points.length; i++) Offset(xOf(i), yOf(points[i].nav)),
    ];
    paintCinemaGlowSeries(
      canvas,
      navPts,
      CinemaColors.mintGlow,
      strokeWidth: 2.5,
      fillBottomY: padT + curveH,
      fillTopAlpha: 0.14,
      terminalDot: activeIndex == null,
    );

    canvas.drawLine(
      Offset(padL, barTop - 4),
      Offset(padL + w, barTop - 4),
      Paint()
        ..color = Colors.white.withValues(alpha: 0.06)
        ..strokeWidth = 0.8,
    );
    canvas.drawLine(
      Offset(padL, barTop + barH),
      Offset(padL + w, barTop + barH),
      Paint()
        ..color = Colors.white.withValues(alpha: 0.14)
        ..strokeWidth = 1.0,
    );

    final maxBar = points
        .map((p) => p.depositBar.abs())
        .fold<double>(1.0, math.max);
    final barW = math.max(4.0, math.min(16.0, (w / points.length) * 0.56));
    for (var i = 0; i < points.length; i++) {
      final b = points[i].depositBar;
      if (b.abs() < 1) continue;
      final isSel = activeIndex == i;
      final bh = math.max(3.5, (b.abs() / maxBar) * barH);
      final bx = xOf(i) - barW / 2;
      final by = barTop + barH - bh;
      final barColor = b >= 0 ? CinemaColors.mintGlow : CinemaColors.coral;
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(bx, by, barW, bh),
          const Radius.circular(3.0),
        ),
        Paint()
          ..color = barColor.withValues(
            alpha: isSel ? 1.0 : (activeIndex != null ? 0.42 : 0.75),
          ),
      );
      if (isSel) {
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(bx, by, barW, bh),
            const Radius.circular(3.0),
          ),
          Paint()
            ..color = Colors.white.withValues(alpha: 0.75)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.2,
        );
      }
    }

    if (activeIndex != null &&
        activeIndex! >= 0 &&
        activeIndex! < points.length) {
      final idx = activeIndex!;
      final ax = xOf(idx);
      final ayNav = yOf(points[idx].nav);
      final ayDep = yOf(points[idx].cumDeposit);
      canvas.drawLine(
        Offset(ax, padT),
        Offset(ax, barTop + barH),
        Paint()
          ..color = Colors.white.withValues(alpha: 0.24)
          ..strokeWidth = 1.0,
      );
      canvas.drawCircle(
        Offset(ax, ayDep),
        6.5,
        Paint()..color = CinemaColors.sky.withValues(alpha: 0.24),
      );
      canvas.drawCircle(
        Offset(ax, ayDep),
        3.6,
        Paint()..color = CinemaColors.sky,
      );
      canvas.drawCircle(
        Offset(ax, ayNav),
        9.0,
        Paint()..color = CinemaColors.mintGlow.withValues(alpha: 0.24),
      );
      canvas.drawCircle(
        Offset(ax, ayNav),
        4.6,
        Paint()..color = CinemaColors.mintGlow,
      );
      canvas.drawCircle(
        Offset(ax, ayNav),
        2.0,
        Paint()..color = const Color(0xFF06100D),
      );
    }

    _drawLbl(
      canvas,
      isZh ? '入金柱' : 'Flows',
      Offset(2, barTop + barH * 0.30),
      CinemaColors.faint,
      9.5,
    );

    final xTicks = <int>{
      0,
      points.length ~/ 3,
      (points.length * 2) ~/ 3,
      points.length - 1,
    }.toList()
      ..sort();
    for (final tIdx in xTicks) {
      final lbl = points[tIdx].label;
      final tp = TextPainter(
        text: TextSpan(
          text: lbl,
          style: const TextStyle(
            color: CinemaColors.faint,
            fontSize: 10,
            fontFeatures: [FontFeature.tabularFigures()],
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      final dx = (xOf(tIdx) - tp.width / 2)
          .clamp(padL, math.max(padL, size.width - tp.width - 4))
          .toDouble();
      tp.paint(canvas, Offset(dx, size.height - 15));
    }
  }

  void _drawLbl(
    Canvas canvas,
    String s,
    Offset pos,
    Color c,
    double fs, {
    bool bold = false,
  }) {
    final tp = TextPainter(
      text: TextSpan(
        text: s,
        style: TextStyle(
          color: c,
          fontSize: fs,
          fontWeight: bold ? FontWeight.w700 : FontWeight.w500,
          fontFeatures: const [FontFeature.tabularFigures()],
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(canvas, pos);
  }

  @override
  bool shouldRepaint(covariant _CinemaWealthLedgerPainter oldDelegate) =>
      oldDelegate.points != points ||
      oldDelegate.targetNavUsd != targetNavUsd ||
      oldDelegate.currency != currency ||
      oldDelegate.usdcny != usdcny ||
      oldDelegate.isZh != isZh ||
      oldDelegate.activeIndex != activeIndex ||
      oldDelegate.hideAmounts != hideAmounts;
}
