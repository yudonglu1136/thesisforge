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
    required this.onLanguage,
    this.onSwitchAccount,
    this.onUpdatePassword,
    this.onCreatePairCode,
    this.onExploreGuru,
    this.prefillTargetNavUsd,
    this.prefillRetireAge,
    this.syncedPlan,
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
  final ValueChanged<AppLanguage> onLanguage;
  final VoidCallback? onSwitchAccount;
  final Future<String?> Function(String newPassword)? onUpdatePassword;
  final Future<Map<String, dynamic>> Function()? onCreatePairCode;
  final ValueChanged<String>? onExploreGuru;
  final double? prefillTargetNavUsd;
  final int? prefillRetireAge;
  final Map<String, dynamic>? syncedPlan;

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
  String _bottomTab = 'holdings'; // 'holdings' | 'income' | 'broker'
  String _holdingFilter = 'all'; // 'all' | 'equity' | 'cta' | 'tips' | 'options'
  bool _hideAmounts = false;
  bool _exportingAnonPng = false;
  bool _syncedPrefillBannerDismissed = false;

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
        _syncNotice = context.tr(
          '已从「退休规划」自动同步今年 NAV 达标线与入金计划 ✓',
          'Synced annual NAV target line & deposit plan from Retirement Plan',
        );
        unawaited(_loadPrivateCockpit());
      }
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
    super.dispose();
  }

  Future<void> _loadPrivateCockpit() async {
    setState(() => _loading = true);
    try {
      final results = await Future.wait([
        widget.api
            .getJson('/api/portfolio/wealth-cockpit')
            .catchError((_) => <String, dynamic>{}),
        widget.api
            .getJson('/api/user/me')
            .catchError((_) => <String, dynamic>{}),
        widget.api
            .getJson('/api/portfolio/connection')
            .catchError((_) => <String, dynamic>{}),
        widget.api
            .getJson(
              '/api/investment/portfolio-analysis?asOf=${widget.asOf}&riskFreeRate=0.04&scope=home',
            )
            .catchError((_) => <String, dynamic>{}),
      ]);
      if (!mounted) return;
      final ck = results[0];
      final me = results[1];
      final conn = results[2];
      final analysis = results[3];

      Map<String, dynamic>? passive;
      String pCur = 'USD';
      final groups = asList(analysis['groups']);
      for (final g in groups) {
        final gm = asMap(g);
        final pi = asMap(gm['passiveIncome']);
        if (pi.isNotEmpty) {
          passive = pi;
          pCur = text(gm['currency'], 'USD');
          break;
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
        'annualNavTargetUsd': retireTargetUsd,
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
        'annualNavTargetUsd': widget.prefillTargetNavUsd,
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

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _buildAccountHeaderStrip(context, hasIbkr: hasIbkr),
        if (_syncNotice != null) ...[
          const SizedBox(height: 8),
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
        const SizedBox(height: 12),

        // Compact 5-Input Setup Card when user hasn't configured their life plan yet
        if (!hasPlanInputs) ...[
          _buildFiveInputSetupCard(context, currency, usdcny, hasIbkr: hasIbkr),
          const SizedBox(height: 14),
        ],

        // 1. AUTOMATED V5 LIFECYCLE COMMAND CENTER (Goal Completion · I/W · Leverage · Shield)
        _buildAutomatedLifecycleCockpit(context, currency, usdcny),
        const SizedBox(height: 14),

        // 2. CLEAN NET WORTH CURVE (NAV vs Cumulative Net Deposits + Deposit Bars + Goal Line)
        if (_buildSeries(isDemo: false).length >= 2) ...[
          _buildAuthenticatedWealthHeroChart(
            context,
            currency,
            usdcny,
            hasIbkr: hasIbkr,
          ),
          const SizedBox(height: 14),
        ],

        // 3. CLEAN 3 SUB-TABS (Holdings Zero-Model | Passive Income | IBKR Sync & Plan Settings)
        CinemaSegmentedTabs(
          selected: _bottomTab,
          items: [
            (
              id: 'holdings',
              icon: Icons.pie_chart_outline_rounded,
              label: context.tr(
                holdings.isNotEmpty
                    ? '持仓明细 (${holdings.length})'
                    : '持仓明细',
                holdings.isNotEmpty
                    ? 'Holdings (${holdings.length})'
                    : 'Holdings',
              ),
            ),
            (
              id: 'income',
              icon: Icons.payments_outlined,
              label: context.tr('被动收入与票息', 'Passive Income'),
            ),
            (
              id: 'broker',
              icon: Icons.sync_rounded,
              label: context.tr('IBKR 同步与设置', 'IBKR & Settings'),
            ),
          ],
          onSelected: (t) => setState(() => _bottomTab = t),
        ),
        const SizedBox(height: 12),

        if (_bottomTab == 'holdings')
          _buildCleanHoldingsSection(context, holdings, currency, usdcny)
        else if (_bottomTab == 'income')
          _buildPassiveIncomeSection(context)
        else
          _buildBrokerAndSettingsSection(context, currency, usdcny, hasIbkr: hasIbkr),
      ],
    );
  }

  // ── GUEST DEMO PREVIEW (Pre-Login Showcase of Automated 4-Signal Cockpit) ──

  Widget _buildDemoPreview(
    BuildContext context,
    AppCurrency currency,
    double usdcny,
  ) {
    final basePts = _buildSeries(isDemo: true);
    final sp = widget.syncedPlan;
    final baseLatest = basePts.last;
    final demoNavUsd = _demoNavOverrideUsd ??
        nullableNumber(sp?['currentNavUsd']) ??
        baseLatest.nav;
    final targetRetireUsd = _demoRetireTargetOverrideUsd ??
        nullableNumber(sp?['targetCapitalUsd']) ??
        widget.prefillTargetNavUsd ??
        1_500_000.0;
    final annualDepPlanUsd = _demoAnnualDepOverrideUsd ??
        nullableNumber(sp?['annualDepositUsd']) ??
        60_000.0;
    final annualSpendUsd = nullableNumber(sp?['annualSpendUsd']) ??
        (targetRetireUsd * 0.04).clamp(24_000.0, 240_000.0);
    final demoAge = nullableNumber(sp?['age'])?.round() ?? 37;
    final demoRetireAge =
        nullableNumber(sp?['retireAge'])?.round() ??
        widget.prefillRetireAge ??
        52;
    final yearsLeft = math.max(1, demoRetireAge - demoAge);
    final glideCagr = demoNavUsd > 0 && targetRetireUsd > demoNavUsd
        ? (math.pow(targetRetireUsd / demoNavUsd, 1.0 / yearsLeft) - 1.0)
            .clamp(0.04, 0.14)
        : 0.07;
    final computedYearTargetUsd = math.min(
      targetRetireUsd,
      demoNavUsd * (1.0 + glideCagr * 0.65) + annualDepPlanUsd * 0.35,
    );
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
    final demoYtdDepUsd = (annualDepPlanUsd * 0.867).roundToDouble();
    final annualNavPct = thisYearTargetUsd > 0
        ? (demoNavUsd / thisYearTargetUsd) * 100.0
        : 0.0;
    final annualDepPct = annualDepPlanUsd > 0
        ? (demoYtdDepUsd / annualDepPlanUsd) * 100.0
        : 0.0;
    final retirePct = targetRetireUsd > 0
        ? (demoNavUsd / targetRetireUsd) * 100.0
        : 0.0;
    final isSyncedFromPlan = sp != null;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        CinemaGlassCard(
          key: const ValueKey('portfolio-demo-banner'),
          accentBorder: CinemaColors.mintGlow.withValues(alpha: 0.42),
          child: Wrap(
            spacing: 12,
            runSpacing: 12,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 680),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    CinemaStatusBeacon(
                      label: isSyncedFromPlan
                          ? context.tr(
                              '已同步你的退休规划 · 登录后接入真实持仓自动追踪',
                              'PLAN SYNCED · SIGN IN TO TRACK REAL PORTFOLIO',
                            )
                          : context.tr(
                              '我的财富主页 · 每天一眼看清今年 NAV 达标线与入金进度',
                              'WEALTH HOME · TRACK ANNUAL NAV LINE & DEPOSIT PACE DAILY',
                            ),
                      color: CinemaColors.mintGlow,
                      compact: true,
                    ),
                    const SizedBox(height: 8),
                    Text(
                      context.tr(
                        '先去第 2 页「退休规划」设好年龄、年入金与退休花销，组合会自动算好你的今年 NAV 达标线、入金完成度、I/W 状态与加/去杠杆及上盾指令。',
                        'Set your age, annual savings & retirement spend in Tab 2 (Plan) — Wealth Home auto-tracks your annual NAV target line, deposit pace, I/W, leverage & shield signals.',
                      ),
                      style: const TextStyle(
                        color: CinemaColors.text,
                        fontSize: 13.2,
                        fontWeight: FontWeight.w700,
                        height: 1.4,
                      ),
                    ),
                  ],
                ),
              ),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  FilledButton.icon(
                    key: const ValueKey('portfolio-demo-login-btn'),
                    style: FilledButton.styleFrom(
                      backgroundColor: CinemaColors.mintGlow,
                      foregroundColor: const Color(0xFF04120D),
                      minimumSize: const Size(156, 40),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                    onPressed: widget.onRequestLogin,
                    icon: const Icon(Icons.login_rounded, size: 17),
                    label: Text(
                      context.tr('登录追踪我的组合', 'Sign In Free'),
                      style: const TextStyle(fontWeight: FontWeight.w800),
                    ),
                  ),
                  OutlinedButton.icon(
                    key: const ValueKey('portfolio-demo-plan-btn'),
                    style: OutlinedButton.styleFrom(
                      side: BorderSide(
                        color: CinemaColors.sky.withValues(alpha: 0.55),
                      ),
                      foregroundColor: CinemaColors.sky,
                      minimumSize: const Size(156, 40),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                    onPressed: widget.onJumpToFireTab,
                    icon: const Icon(Icons.explore_outlined, size: 16),
                    label: Text(
                      context.tr('去算我的达标线 →', 'Simulate My Plan →'),
                      style: const TextStyle(fontWeight: FontWeight.w800),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        // Interactive 1-Second Guest Quick-Tune Strip (lets visitors drag their own numbers right on Home!)
        CinemaGlassCard(
          key: const ValueKey('portfolio-guest-quick-tune'),
          padding: const EdgeInsets.fromLTRB(14, 11, 14, 10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  const Icon(
                    Icons.tune_rounded,
                    size: 15,
                    color: CinemaColors.mintGlow,
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      context.tr(
                        '免登录试算你的家庭资产（拖动滑块，下方今年 NAV 达标金线实时联动）',
                        'Try Your Own Numbers Instantly (Drag Sliders to Update Annual NAV Target Live)',
                      ),
                      style: const TextStyle(
                        color: CinemaColors.text,
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              LayoutBuilder(
                builder: (_, c) {
                  final cols = c.maxWidth >= 780 ? 3 : 1;
                  final w = (c.maxWidth - (cols - 1) * 14) / cols;
                  return Wrap(
                    spacing: 14,
                    runSpacing: 6,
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
                          onChanged: (v) => setState(() => _demoAnnualDepOverrideUsd = v),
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
                          onChanged: (v) => setState(() => _demoRetireTargetOverrideUsd = v),
                        ),
                      ),
                    ],
                  );
                },
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        // Demo 4 Automated Signal Cards Preview (Leading with Annual NAV Target Line & Deposit Completion!)
        LayoutBuilder(
          builder: (_, c) {
            final cols = c.maxWidth >= 820 ? 4 : (c.maxWidth >= 520 ? 2 : 1);
            final w = (c.maxWidth - (cols - 1) * 10) / cols;
            return Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                SizedBox(
                  width: w,
                  child: _signalPreviewCard(
                    title: context.tr('今年 NAV 达标线', 'Annual NAV Target'),
                    badge: '${annualNavPct.toStringAsFixed(1)}%',
                    bigValue:
                        '${_fmtMoney(demoNavUsd, currency, usdcny)} / ${_fmtMoney(thisYearTargetUsd, currency, usdcny)}',
                    detail: context.tr(
                      '退休规划 $demoAge→$demoRetireAge岁 · 目标 ${_fmtMoney(targetRetireUsd, currency, usdcny)}（${retirePct.toStringAsFixed(1)}%）· 退休年花 ${_fmtMoney(annualSpendUsd, currency, usdcny)}',
                      'Plan $demoAge→$demoRetireAge · Retire ${_fmtMoney(targetRetireUsd, currency, usdcny)} (${retirePct.toStringAsFixed(1)}%) · Spend ${_fmtMoney(annualSpendUsd, currency, usdcny)}/yr',
                    ),
                    accent: CinemaColors.amber,
                  ),
                ),
                SizedBox(
                  width: w,
                  child: _signalPreviewCard(
                    title: context.tr('今年入金达标完成度', 'Annual Deposit Pace'),
                    badge: '${annualDepPct.toStringAsFixed(1)}%',
                    bigValue:
                        '${_fmtMoney(demoYtdDepUsd, currency, usdcny)} / ${_fmtMoney(annualDepPlanUsd, currency, usdcny)}',
                    detail: context.tr(
                      '自动统计今年净入金 vs 年度计划 · 联动 I/W 储蓄引擎（${(annualDepPlanUsd / math.max(1, demoNavUsd) * 100).toStringAsFixed(1)}%）',
                      'Tracks YTD net deposits vs annual plan · I/W engine ${(annualDepPlanUsd / math.max(1, demoNavUsd) * 100).toStringAsFixed(1)}%',
                    ),
                    accent: CinemaColors.mintGlow,
                  ),
                ),
                SizedBox(
                  width: w,
                  child: _signalPreviewCard(
                    title: context.tr('杠杆状态指令', 'Leverage Signal'),
                    badge: context.tr('保持现状 · 禁新借', 'Hold · No New Debt'),
                    bigValue: '1.08x',
                    detail: context.tr(
                      'V5 安全上限 1.48x · 结合实时 10Y TIPS 与 Cash ERP 双门控自动判断加/去杠杆',
                      'V5 Cap 1.48x · Live 10Y TIPS & Cash ERP dual-gate',
                    ),
                    accent: CinemaColors.sky,
                  ),
                ),
                SizedBox(
                  width: w,
                  child: _signalPreviewCard(
                    title: context.tr('上盾与防线状态', 'Shield Status'),
                    badge: context.tr('需要补盾 · 配齐 CTA', 'Build CTA Shield'),
                    bigValue: 'CTA 11%',
                    detail: context.tr(
                      '自动监控 CTA / TIPS 权重与期权尾盾门控，提示何时上盾或优先抄底',
                      'Monitors CTA / TIPS weights & options shield gates',
                    ),
                    accent: CinemaColors.coral,
                  ),
                ),
              ],
            );
          },
        ),
        const SizedBox(height: 14),
        CinemaGlassCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Wrap(
                spacing: 10,
                runSpacing: 6,
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(
                    context.tr(
                      '样例净值轨迹 · 累积净投入 vs 家庭总 NAV + 今年达标金线',
                      'Demo Trajectory · Cumulative Net Deposits vs NAV + Annual Target Line',
                    ),
                    style: const TextStyle(
                      color: CinemaColors.text,
                      fontSize: 13.5,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  _pillTag(
                    '${context.tr('今年 NAV 达标线', 'Year Target')} ${_fmtMoney(thisYearTargetUsd, currency, usdcny)}',
                    CinemaColors.amber,
                  ),
                ],
              ),
              const SizedBox(height: 12),
              SizedBox(
                height: 245,
                child: CustomPaint(
                  painter: _CinemaWealthLedgerPainter(
                    points: pts,
                    targetNavUsd: thisYearTargetUsd <= latest.nav * 2.2
                        ? thisYearTargetUsd
                        : latest.nav * 1.15,
                    targetLabelZh: '今年达标线',
                    targetLabelEn: 'Year Line',
                    currency: currency,
                    usdcny: usdcny,
                    isZh: context.isChinese,
                  ),
                  size: const Size(double.infinity, 245),
                ),
              ),
              const SizedBox(height: 8),
              Text(
                context.tr(
                  '样例终值 ${_fmtMoney(latest.nav, currency, usdcny)}（净赚 ${_fmtMoney(latest.nav - latest.cumDeposit, currency, usdcny, signed: true)}）· 登录后自动接入你的真实 IBKR 持仓或手工账本。',
                  'Demo NAV ${_fmtMoney(latest.nav, currency, usdcny)} · Sign in to connect IBKR Flex or your manual ledger.',
                ),
                style: const TextStyle(color: CinemaColors.muted, fontSize: 11.5),
              ),
            ],
          ),
        ),
        if (widget.onJumpToPulseTab != null ||
            widget.onJumpToSmartMoneyTab != null) ...[
          const SizedBox(height: 12),
          CinemaGlassCard(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
            child: Wrap(
              spacing: 10,
              runSpacing: 8,
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(
                  context.tr(
                    '全站免登录开放工具：',
                    'Free Zero-Login Terminal Tools:',
                  ),
                  style: const TextStyle(
                    color: CinemaColors.muted,
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: [
                    OutlinedButton.icon(
                      onPressed: widget.onJumpToFireTab,
                      style: OutlinedButton.styleFrom(
                        side: const BorderSide(color: CinemaColors.borderBright),
                        foregroundColor: CinemaColors.mintGlow,
                        minimumSize: const Size(0, 32),
                        padding: const EdgeInsets.symmetric(horizontal: 10),
                      ),
                      icon: const Icon(Icons.explore_outlined, size: 14),
                      label: Text(
                        context.tr('退休规划', 'Retirement Plan'),
                        style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700),
                      ),
                    ),
                    if (widget.onJumpToPulseTab != null)
                      OutlinedButton.icon(
                        onPressed: widget.onJumpToPulseTab,
                        style: OutlinedButton.styleFrom(
                          side: const BorderSide(color: CinemaColors.borderBright),
                          foregroundColor: CinemaColors.sky,
                          minimumSize: const Size(0, 32),
                          padding: const EdgeInsets.symmetric(horizontal: 10),
                        ),
                        icon: const Icon(Icons.show_chart_rounded, size: 14),
                        label: Text(
                          context.tr('市场脉搏 · CTA · 期权盾', 'Market Pulse · CTA · Hedge'),
                          style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700),
                        ),
                      ),
                    if (widget.onJumpToSmartMoneyTab != null)
                      OutlinedButton.icon(
                        onPressed: widget.onJumpToSmartMoneyTab,
                        style: OutlinedButton.styleFrom(
                          side: const BorderSide(color: CinemaColors.borderBright),
                          foregroundColor: CinemaColors.amber,
                          minimumSize: const Size(0, 32),
                          padding: const EdgeInsets.symmetric(horizontal: 10),
                        ),
                        icon: const Icon(Icons.groups_outlined, size: 14),
                        label: Text(
                          context.tr('聪明钱 · 30 位大师 13F', 'Smart Money · 13F'),
                          style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700),
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ],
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

  Widget _signalPreviewCard({
    required String title,
    required String badge,
    required String bigValue,
    required String detail,
    required Color accent,
  }) {
    return CinemaGlassCard(
      padding: const EdgeInsets.all(13),
      accentBorder: accent.withValues(alpha: 0.35),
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
                title,
                style: const TextStyle(
                  color: CinemaColors.muted,
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                decoration: BoxDecoration(
                  color: accent.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(color: accent.withValues(alpha: 0.45)),
                ),
                child: Text(
                  badge,
                  style: TextStyle(
                    color: accent,
                    fontSize: 10,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            bigValue,
            style: TextStyle(
              color: accent,
              fontSize: 22,
              fontWeight: FontWeight.w900,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
          const SizedBox(height: 5),
          Text(
            detail,
            style: const TextStyle(
              color: CinemaColors.muted,
              fontSize: 11.5,
              height: 1.4,
            ),
          ),
        ],
      ),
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
    final thisYearTargetUsd = nullableNumber(comp['thisYearNavTargetUsd']) ??
        math.min(targetRetire, navCons * 1.08 + planDep);
    final thisYearNavPct = nullableNumber(comp['thisYearNavProgressPct']) ??
        (thisYearTargetUsd > 0 ? (navCons / thisYearTargetUsd * 100) : 0.0);
    final thisYearNavDelta = nullableNumber(comp['thisYearNavDeltaUsd']) ??
        (navCons - thisYearTargetUsd);
    final thisYearNavOnTrack = comp['thisYearNavOnTrack'] == true || thisYearNavDelta >= 0;
    final ytdStartNav = nullableNumber(comp['ytdStartNavUsd']) ?? navCons;
    final yearElapsedPct = nullableNumber(comp['yearElapsedPct']) ?? 50.0;
    final reqCagrPct = nullableNumber(comp['requiredCagrPct']) ?? 7.0;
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
                          '${context.tr('今年 NAV 达标线', 'Annual NAV Line')} (${_fmtMoney(navCons, currency, usdcny)} / ${_fmtMoney(thisYearTargetUsd, currency, usdcny)})',
                          thisYearNavPct,
                          thisYearNavDelta >= 0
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
                            '今年达标线由退休规划自动推算（年初 ${_fmtMoney(ytdStartNav, currency, usdcny)} · 需年化 ${reqCagrPct.toStringAsFixed(1)}%）；按退休年花 ${_fmtMoney(annualExp, currency, usdcny)} 算当前提取率 ${curSwr.toStringAsFixed(2)}%。',
                            'Auto-derived from Retirement Plan (start ${_fmtMoney(ytdStartNav, currency, usdcny)} · ${reqCagrPct.toStringAsFixed(1)}% req CAGR); current SWR ${curSwr.toStringAsFixed(2)}% at ${_fmtMoney(annualExp, currency, usdcny)}/yr.',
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

  // ── HERO NET WORTH CURVE ───────────────────────────────────────────────────

  Widget _buildAuthenticatedWealthHeroChart(
    BuildContext context,
    AppCurrency currency,
    double usdcny, {
    required bool hasIbkr,
  }) {
    final pts = _buildSeries(isDemo: false);
    final latest = pts.isNotEmpty
        ? pts.last
        : const _WealthPoint('Now', 0, 0, 0);
    final profit = latest.nav - latest.cumDeposit;
    final returnPct =
        latest.cumDeposit > 0 ? (profit / latest.cumDeposit * 100) : 0.0;
    final compMap = asMap(_cockpit?['completion']);
    final targetNav =
        nullableNumber(compMap['thisYearNavTargetUsd']) ??
        number(_goals['annualNavTargetUsd'] ?? _goals['targetRetirementNavUsd']);

    return RepaintBoundary(
      key: _anonShareCardKey,
      child: CinemaGlassCard(
        key: const ValueKey('portfolio-wealth-ledger-card'),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Wrap(
              spacing: 10,
              runSpacing: 8,
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(
                  context.tr(
                    '净值曲线 vs 累计净投入本金 + 入金柱',
                    'Total NAV vs Cumulative Net Deposits + Cashflow Bars',
                  ),
                  style: const TextStyle(
                    color: CinemaColors.text,
                    fontSize: 13.5,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                Wrap(
                  spacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    for (final r in const ['ALL', 'YTD', '1Y'])
                      InkWell(
                        borderRadius: BorderRadius.circular(7),
                        onTap: () => setState(() => _chartRange = r),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: _chartRange == r
                                ? CinemaColors.sky.withValues(alpha: 0.2)
                                : Colors.white.withValues(alpha: 0.04),
                            borderRadius: BorderRadius.circular(7),
                          ),
                          child: Text(
                            r,
                            style: TextStyle(
                              color: _chartRange == r
                                  ? CinemaColors.sky
                                  : CinemaColors.muted,
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ),
                    FilledButton.tonalIcon(
                      key: const ValueKey('portfolio-anon-share-btn'),
                      style: FilledButton.styleFrom(
                        backgroundColor: CinemaColors.lilac.withValues(
                          alpha: 0.16,
                        ),
                        foregroundColor: CinemaColors.lilac,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 9,
                          vertical: 4,
                        ),
                        minimumSize: const Size(0, 28),
                      ),
                      onPressed: _exportingAnonPng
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
                      icon: const Icon(Icons.share_rounded, size: 13),
                      label: Text(
                        context.tr('脱敏晒图', 'Anon PNG'),
                        style: const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 14,
              runSpacing: 6,
              children: [
                _miniParamBadge(
                  context.tr('当前净值', 'NAV'),
                  _fmtMoney(latest.nav, currency, usdcny),
                  CinemaColors.mintGlow,
                ),
                _miniParamBadge(
                  context.tr('累计净投入', 'Net Deposits'),
                  _fmtMoney(latest.cumDeposit, currency, usdcny),
                  CinemaColors.sky,
                ),
                _miniParamBadge(
                  context.tr('累计净赚', 'Net Profit'),
                  '${_fmtMoney(profit, currency, usdcny, signed: true)} (${returnPct >= 0 ? '+' : ''}${returnPct.toStringAsFixed(1)}%)',
                  profit >= 0 ? CinemaColors.mintGlow : CinemaColors.coral,
                ),
                if (targetNav > 0)
                  _miniParamBadge(
                    context.tr('今年达标线', 'Annual Line'),
                    _fmtMoney(targetNav, currency, usdcny),
                    CinemaColors.amber,
                  ),
              ],
            ),
            const SizedBox(height: 12),
            SizedBox(
              height: 235,
              child: CustomPaint(
                painter: _CinemaWealthLedgerPainter(
                  points: pts,
                  targetNavUsd:
                      (!_hideAmounts && targetNav > 0 && targetNav <= latest.nav * 2.5)
                          ? targetNav
                          : null,
                  targetLabelZh: '今年达标线',
                  targetLabelEn: 'Year Line',
                  currency: currency,
                  usdcny: usdcny,
                  isZh: context.isChinese,
                ),
                size: const Size(double.infinity, 235),
              ),
            ),
          ],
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
              onPressed: () => setState(() => _bottomTab = 'broker'),
              child: Text(context.tr('配置 IBKR →', 'Setup IBKR →')),
            ),
          ],
        ),
      );
    }

    final filtered = _holdingFilter == 'all'
        ? holdings
        : holdings
            .where((h) => text(h['assetClass']) == _holdingFilter)
            .toList();

    String classLabel(String c) => switch (c) {
      'cta' => context.tr('CTA 对冲', 'CTA Hedge'),
      'tips' => context.tr('美债 / TIPS', 'US TIPS'),
      'options' => context.tr('期权', 'Options'),
      _ => context.tr('核心权益', 'Equity'),
    };
    Color classColor(String c) => switch (c) {
      'cta' => CinemaColors.sky,
      'tips' => CinemaColors.amber,
      'options' => CinemaColors.lilac,
      _ => CinemaColors.mintGlow,
    };

    return CinemaGlassCard(
      padding: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: const BoxDecoration(
              color: CinemaColors.surface2,
              border: Border(bottom: BorderSide(color: CinemaColors.border)),
            ),
            child: Wrap(
              spacing: 6,
              runSpacing: 6,
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final f in [
                      ('all', context.tr('全部 (${holdings.length})', 'All (${holdings.length})')),
                      ('equity', context.tr('核心权益', 'Equities')),
                      ('cta', context.tr('CTA 对冲', 'CTA')),
                      ('tips', context.tr('美债 TIPS', 'TIPS')),
                      ('options', context.tr('期权', 'Options')),
                    ])
                      InkWell(
                        borderRadius: BorderRadius.circular(999),
                        onTap: () => setState(() => _holdingFilter = f.$1),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: _holdingFilter == f.$1
                                ? CinemaColors.mintGlow.withValues(alpha: 0.16)
                                : CinemaColors.surface1,
                            borderRadius: BorderRadius.circular(999),
                            border: Border.all(
                              color: _holdingFilter == f.$1
                                  ? CinemaColors.mintGlow
                                  : CinemaColors.border,
                            ),
                          ),
                          child: Text(
                            f.$2,
                            style: TextStyle(
                              color: _holdingFilter == f.$1
                                  ? CinemaColors.mintGlow
                                  : CinemaColors.muted,
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
                Text(
                  context.tr('点击股票查动态财报与 13F', 'Click stock for Financials & 13F'),
                  style: const TextStyle(color: CinemaColors.faint, fontSize: 11),
                ),
              ],
            ),
          ),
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
                  onTap: (cls == 'equity' || cls == 'cta') && sym.isNotEmpty
                      ? () => widget.onOpenTickerSnapshot(sym)
                      : null,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 11,
                    ),
                    decoration: const BoxDecoration(
                      border: Border(
                        bottom: BorderSide(color: CinemaColors.border),
                      ),
                    ),
                    child: Row(
                      children: [
                        if (cls == 'tips')
                          Container(
                            width: 30,
                            height: 30,
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              color: CinemaColors.amber.withValues(alpha: 0.14),
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(
                                color: CinemaColors.amber.withValues(alpha: 0.4),
                              ),
                            ),
                            child: const Icon(
                              Icons.account_balance_rounded,
                              size: 16,
                              color: CinemaColors.amber,
                            ),
                          )
                        else
                          StockLogo(
                            ticker: sym,
                            palette: widget.palette,
                            size: 30,
                          ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Wrap(
                                spacing: 6,
                                runSpacing: 3,
                                crossAxisAlignment: WrapCrossAlignment.center,
                                children: [
                                  Text(
                                    sym,
                                    style: const TextStyle(
                                      color: CinemaColors.text,
                                      fontSize: 13.5,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                  _pillTag(classLabel(cls), classColor(cls)),
                                ],
                              ),
                              const SizedBox(height: 2),
                              Text(
                                cls == 'tips' && mat.isNotEmpty
                                    ? '${coupon != null ? '${context.tr('票息', 'Coupon')} ${(coupon * 100).toStringAsFixed(2)}% · ' : ''}${context.tr('到期', 'Mat')} $mat · $name'
                                    : '${qty != null && !_hideAmounts ? '${qty.toStringAsFixed(qty.truncateToDouble() == qty ? 0 : 1)} ${context.tr('股', 'sh')} · ' : ''}$name',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: CinemaColors.muted,
                                  fontSize: 11,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            Text(
                              '${_fmtMoney(valUsd, currency, usdcny)}  (${wt.toStringAsFixed(1)}%)',
                              style: const TextStyle(
                                color: CinemaColors.text,
                                fontSize: 12.5,
                                fontWeight: FontWeight.w800,
                                fontFeatures: [FontFeature.tabularFigures()],
                              ),
                            ),
                            if (pnl != null)
                              Text(
                                '${_fmtMoney(pnl, currency, usdcny, signed: true)}${pnlPct != null ? ' (${pnlPct >= 0 ? '+' : ''}${pnlPct.toStringAsFixed(1)}%)' : ''}',
                                style: TextStyle(
                                  color: pnl >= 0
                                      ? CinemaColors.mintGlow
                                      : CinemaColors.coral,
                                  fontSize: 11,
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
      ),
    );
  }

  // ── SUB-TAB 2: PASSIVE INCOME (DIVIDENDS + TIPS COUPONS + OPTIONS) ─────────

  Widget _buildPassiveIncomeSection(BuildContext context) {
    if (_passiveIncome != null && _passiveIncome!.isNotEmpty) {
      return PortfolioPassiveIncomeCard(
        passiveIncome: _passiveIncome!,
        currency: _passiveCurrency,
        palette: widget.palette,
        hideAmounts: _hideAmounts,
        onCompany: (ticker, _) => widget.onOpenTickerSnapshot(ticker),
      );
    }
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
              context.tr(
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
            onPressed: () => setState(() => _bottomTab = 'broker'),
            child: Text(context.tr('去同步 IBKR →', 'Sync IBKR →')),
          ),
        ],
      ),
    );
  }

  // ── SUB-TAB 3: NATIVE IBKR FLEX SYNC & DIGEST PREFERENCES ──────────────────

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
                    'annualNavTargetUsd': retUsd,
                  },
                  if (parseUsd(expenseCtrl.text) != null)
                    'annualExpenseUsd': parseUsd(expenseCtrl.text),
                  if (parseUsd(debtCtrl.text) != null)
                    'offBrokerDebtUsd': parseUsd(debtCtrl.text),
                });
                fireTelemetryEvent('goal_saved', tab: 'wealth');
                await _loadPrivateCockpit();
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

class _CinemaWealthLedgerPainter extends CustomPainter {
  _CinemaWealthLedgerPainter({
    required this.points,
    required this.targetNavUsd,
    required this.currency,
    required this.usdcny,
    required this.isZh,
    this.targetLabelZh = '今年达标线',
    this.targetLabelEn = 'Year Line',
  });

  final List<_WealthPoint> points;
  final double? targetNavUsd;
  final AppCurrency currency;
  final double usdcny;
  final bool isZh;
  final String targetLabelZh;
  final String targetLabelEn;

  @override
  void paint(Canvas canvas, Size size) {
    if (points.length < 2) return;
    const padL = 56.0;
    const padR = 16.0;
    const padT = 24.0;
    const padB = 24.0;
    final w = math.max(10.0, size.width - padL - padR);
    final totalH = math.max(40.0, size.height - padT - padB);
    final curveH = totalH * 0.72;
    final barTop = padT + curveH + 10;
    final barH = math.max(16.0, totalH * 0.21);

    final vals = <double>[];
    for (final p in points) {
      vals.add(p.nav);
      vals.add(p.cumDeposit);
    }
    if (targetNavUsd != null && targetNavUsd! > 0) vals.add(targetNavUsd!);

    final rawMin = math.max(0.0, vals.reduce(math.min) * 0.90);
    final rawMax = vals.reduce(math.max) * 1.06;
    final scale = computeCinemaNiceScale(rawMin, rawMax, targetTicks: 5);
    final span = math.max(1.0, scale.max - scale.min);

    double xOf(int i) => padL + (i / (points.length - 1)) * w;
    double yOf(double v) => padT + curveH - ((v - scale.min) / span) * curveH;

    final gridPaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.06)
      ..strokeWidth = 0.8;
    for (final v in scale.ticks) {
      final y = yOf(v);
      if (y < padT - 2 || y > padT + curveH + 2) continue;
      canvas.drawLine(Offset(padL, y), Offset(padL + w, y), gridPaint);
      _drawLbl(
        canvas,
        formatCinemaMoney(v, currency, usdcny: usdcny, compact: true),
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
              .withValues(alpha: 0.14),
      );
    }

    if (targetNavUsd != null && targetNavUsd! > 0) {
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
      strokeWidth: 2.4,
      fillBottomY: padT + curveH,
      fillTopAlpha: 0.12,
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
    final barW = math.max(3.5, math.min(14.0, (w / points.length) * 0.52));
    for (var i = 0; i < points.length; i++) {
      final b = points[i].depositBar;
      if (b.abs() < 1) continue;
      final bh = math.max(3.0, (b.abs() / maxBar) * barH);
      final bx = xOf(i) - barW / 2;
      final by = barTop + barH - bh;
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(bx, by, barW, bh),
          const Radius.circular(2.5),
        ),
        Paint()
          ..color = (b >= 0 ? CinemaColors.mintGlow : CinemaColors.coral)
              .withValues(alpha: 0.72),
      );
    }

    _drawLbl(
      canvas,
      isZh ? '月度入金柱' : 'Cashflows',
      Offset(2, barTop + barH * 0.35),
      CinemaColors.faint,
      9.5,
    );
    _drawLbl(
      canvas,
      points.first.label,
      Offset(padL, size.height - 15),
      CinemaColors.faint,
      10,
    );
    _drawLbl(
      canvas,
      points[points.length ~/ 2].label,
      Offset(padL + w * 0.45, size.height - 15),
      CinemaColors.faint,
      10,
    );
    _drawLbl(
      canvas,
      points.last.label,
      Offset(padL + w - 46, size.height - 15),
      CinemaColors.faint,
      10,
    );

    _drawLegendDot(
      canvas,
      Offset(padL + 4, 8),
      CinemaColors.mintGlow,
      isZh ? '总净值 NAV' : 'Total NAV',
    );
    _drawLegendDot(
      canvas,
      Offset(padL + 104, 8),
      CinemaColors.sky,
      isZh ? '累计净投入' : 'Net Deposits',
    );
  }

  void _drawLegendDot(Canvas canvas, Offset pos, Color c, String label) {
    canvas.drawCircle(pos, 3.5, Paint()..color = c);
    _drawLbl(canvas, label, Offset(pos.dx + 7, pos.dy - 6), c, 10.5, bold: true);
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
      oldDelegate.isZh != isZh;
}
