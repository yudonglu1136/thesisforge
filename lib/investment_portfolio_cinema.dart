part of 'main.dart';

/// Tab 4 · My Wealth OS (`我的财富` — Obsidian Terminal v2.0).
///  - Guest: Zero-PII realistic 16-month Cinema KV Demo Preview (with -11% pullback) + Sign-In CTA
///  - Signed-in:
///     1. Unified Hero 3-in-1 Wealth Chart automatically driven by IBKR Flex live `navHistory`
///        when connected (with toggle to Manual Ledger), or 30-second Quick Start
///     2. Clean Segmented Sub-Tabs:
///        - `goals`: Annual Goals, Anonymized Share Card & Friday Digest Toggle
///        - `holdings`: Live IBKR Holdings Table (click any stock -> Dynamic Financials & 13F!)
///        - `broker`: Full IBKR Flex Multi-Account Sync + US TIPS + Passive Income Ledger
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
    required this.onLanguage,
    this.onSwitchAccount,
    this.onUpdatePassword,
    this.onCreatePairCode,
    this.onExploreGuru,
    this.prefillTargetNavUsd,
    this.prefillRetireAge,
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
  final ValueChanged<AppLanguage> onLanguage;
  final VoidCallback? onSwitchAccount;
  final Future<String?> Function(String newPassword)? onUpdatePassword;
  final Future<Map<String, dynamic>> Function()? onCreatePairCode;
  final ValueChanged<String>? onExploreGuru;
  final double? prefillTargetNavUsd;
  final int? prefillRetireAge;

  @override
  State<InvestmentPortfolioCinemaPage> createState() =>
      _InvestmentPortfolioCinemaPageState();
}

class _InvestmentPortfolioCinemaPageState
    extends State<InvestmentPortfolioCinemaPage> {
  final GlobalKey _anonShareCardKey = GlobalKey();

  bool _loading = false;
  Map<String, dynamic> _goals = {};
  List<Map<String, dynamic>> _manualDeposits = [];
  Map<String, dynamic>? _mePayload;
  Map<String, dynamic>? _livePortfolio;
  String _chartRange = 'ALL'; // 'ALL' | 'YTD' | '1Y'
  String _dataSource = 'auto'; // 'auto' | 'ibkr' | 'manual'
  String _bottomTab = 'goals'; // 'goals' | 'holdings' | 'broker'
  bool _exportingAnonPng = false;
  bool _syncedPrefillBannerDismissed = false;

  // 30-Second Quick Onboarding controllers
  late final _qsNavCtrl = TextEditingController(text: '350000');
  late final _qsDepositCtrl = TextEditingController(text: '280000');
  late final _qsAnnualNavTargetCtrl = TextEditingController(
    text: widget.prefillTargetNavUsd != null
        ? widget.prefillTargetNavUsd!.round().toString()
        : '500000',
  );
  late final _qsAnnualDepositTargetCtrl = TextEditingController(text: '80000');
  bool _savingQuickStart = false;

  @override
  void initState() {
    super.initState();
    if (widget.isAuthenticated) {
      unawaited(_loadPrivatePortfolioState());
    } else {
      fireTelemetryEvent('portfolio_demo_view', tab: 'wealth');
    }
  }

  @override
  void didUpdateWidget(covariant InvestmentPortfolioCinemaPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.prefillTargetNavUsd != null &&
        widget.prefillTargetNavUsd != oldWidget.prefillTargetNavUsd) {
      _qsAnnualNavTargetCtrl.text = widget.prefillTargetNavUsd!.round().toString();
      _syncedPrefillBannerDismissed = false;
    }
    if (!oldWidget.isAuthenticated && widget.isAuthenticated) {
      unawaited(_loadPrivatePortfolioState());
    } else if (oldWidget.isAuthenticated && !widget.isAuthenticated) {
      setState(() {
        _goals = {};
        _manualDeposits = [];
        _mePayload = null;
        _livePortfolio = null;
      });
    }
  }

  @override
  void dispose() {
    _qsNavCtrl.dispose();
    _qsDepositCtrl.dispose();
    _qsAnnualNavTargetCtrl.dispose();
    _qsAnnualDepositTargetCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadPrivatePortfolioState() async {
    setState(() => _loading = true);
    try {
      final results = await Future.wait([
        widget.api
            .getJson('/api/portfolio/goals')
            .catchError((_) => <String, dynamic>{}),
        widget.api
            .getJson('/api/user/me')
            .catchError((_) => <String, dynamic>{}),
        widget.api
            .getJson('/api/portfolio')
            .catchError((_) => <String, dynamic>{}),
      ]);
      if (!mounted) return;
      final goalsRes = results[0];
      final meRes = results[1];
      final portRes = results[2];
      setState(() {
        _goals = asMap(goalsRes['goals']);
        _manualDeposits =
            asList(goalsRes['manualDeposits']).map(asMap).toList();
        _mePayload = meRes.isNotEmpty ? meRes : null;
        _livePortfolio = portRes.isNotEmpty ? portRes : null;
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _loading = false);
    }
  }

  /// Extract live aggregated IBKR Flex `navHistory` points when connected.
  List<_WealthPoint> _extractIbkrSeries() {
    final p = _livePortfolio;
    if (p == null) return const [];
    final accounts = asList(p['accounts']);
    final byDate = <String, ({double nav, double dep})>{};

    for (final acc in accounts) {
      final hist = asList(acc['navHistory']);
      for (final row in hist) {
        final d = text(row['date']);
        final nav = nullableNumber(row['nav'] ?? row['value']);
        if (d.isEmpty || nav == null || nav <= 0) continue;
        final dep = nullableNumber(row['deposits'] ?? row['netDeposits']) ?? 0.0;
        final prev = byDate[d];
        byDate[d] = (
          nav: (prev?.nav ?? 0.0) + nav,
          dep: (prev?.dep ?? 0.0) + dep,
        );
      }
    }
    if (byDate.length < 2) return const [];

    final sortedDates = byDate.keys.toList()..sort();
    // Sample to max 36 clean points for crisp visual readability
    final step = sortedDates.length > 36 ? (sortedDates.length / 36).ceil() : 1;
    final sampled = <String>[];
    for (var i = 0; i < sortedDates.length; i += step) {
      sampled.add(sortedDates[i]);
    }
    if (sampled.last != sortedDates.last) sampled.add(sortedDates.last);

    final initDepositBaseline =
        number(_goals['quickStartCumulativeDepositUsd']) > 0
            ? number(_goals['quickStartCumulativeDepositUsd'])
            : byDate[sampled.first]!.nav * 0.88;
    var runningDep = initDepositBaseline;

    final pts = <_WealthPoint>[];
    for (var i = 0; i < sampled.length; i++) {
      final d = sampled[i];
      final rec = byDate[d]!;
      final bar = rec.dep;
      if (bar.abs() > 1) runningDep += bar;
      pts.add(_WealthPoint(
        d.length >= 7 ? d.substring(0, 7) : d,
        rec.nav,
        runningDep,
        bar,
      ));
    }
    return pts;
  }

  List<Map<String, dynamic>> _extractIbkrPositions() {
    final p = _livePortfolio;
    if (p == null) return const [];
    final direct = asList(p['positions']);
    if (direct.isNotEmpty) return direct;
    final merged = <Map<String, dynamic>>[];
    for (final acc in asList(p['accounts'])) {
      merged.addAll(asList(acc['positions']));
    }
    return merged;
  }

  Future<void> _submitQuickStart(AppCurrency currency, double usdcny) async {
    double parseToUsd(String raw) {
      final cleaned = raw.replaceAll(RegExp(r'[^0-9.]'), '');
      final v = double.tryParse(cleaned) ?? 0;
      return currency == AppCurrency.cny ? v / usdcny : v;
    }

    final navUsd = parseToUsd(_qsNavCtrl.text);
    final depUsd = parseToUsd(_qsDepositCtrl.text);
    final targetNavUsd = parseToUsd(_qsAnnualNavTargetCtrl.text);
    final targetDepUsd = parseToUsd(_qsAnnualDepositTargetCtrl.text);
    if (navUsd <= 0) return;

    setState(() => _savingQuickStart = true);
    try {
      final res = await widget.api.putJson('/api/portfolio/goals', {
        'quickStartInitialNavUsd': navUsd,
        'quickStartCumulativeDepositUsd': depUsd > 0 ? depUsd : navUsd,
        'quickStartDate': DateTime.now().toIso8601String().substring(0, 10),
        'annualNavTargetUsd': targetNavUsd > 0 ? targetNavUsd : navUsd * 1.25,
        'annualDepositTargetUsd': targetDepUsd > 0 ? targetDepUsd : 60000,
        if (widget.prefillRetireAge != null)
          'targetRetireAge': widget.prefillRetireAge,
        'weeklyDigestEnabled': true,
      });
      fireTelemetryEvent('portfolio_quickstart', tab: 'wealth');
      fireTelemetryEvent('goal_saved', tab: 'wealth');
      if (!mounted) return;
      setState(() {
        _goals = asMap(res['goals']);
        _savingQuickStart = false;
      });
      await _loadPrivatePortfolioState();
    } catch (_) {
      if (!mounted) return;
      setState(() => _savingQuickStart = false);
    }
  }

  Future<void> _applySyncedGoalFromPlan() async {
    if (widget.prefillTargetNavUsd == null) return;
    try {
      await widget.api.putJson('/api/portfolio/goals', {
        'annualNavTargetUsd': widget.prefillTargetNavUsd,
        if (widget.prefillRetireAge != null)
          'targetRetireAge': widget.prefillRetireAge,
      });
      if (!mounted) return;
      setState(() => _syncedPrefillBannerDismissed = true);
      await _loadPrivatePortfolioState();
    } catch (_) {}
  }

  List<_WealthPoint> _buildSeries({required bool isDemo}) {
    if (isDemo) {
      // Realistic 16-month trajectory including an authentic -11% market pullback & recovery
      return const [
        _WealthPoint('2025-09', 180000, 172000, 10000),
        _WealthPoint('2025-10', 194000, 182000, 10000),
        _WealthPoint('2025-11', 216000, 192000, 10000),
        _WealthPoint('2025-12', 238000, 204000, 12000),
        _WealthPoint('2026-01', 262000, 214000, 10000),
        _WealthPoint('2026-02', 251000, 224000, 10000),
        _WealthPoint('2026-03', 233000, 236000, 12000), // -11% market correction + disciplined deposit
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

    final ibkrPts = _extractIbkrSeries();
    if (_dataSource == 'ibkr' || (_dataSource == 'auto' && ibkrPts.length >= 2)) {
      return _applyRangeFilter(ibkrPts);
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
      if (kind != 'snapshot') {
        runningDep += amt;
      }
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
          padding: EdgeInsets.all(40),
          child: CircularProgressIndicator(
            strokeWidth: 2.2,
            color: CinemaColors.mintGlow,
          ),
        ),
      );
    }

    final ibkrPts = _extractIbkrSeries();
    final hasIbkr = ibkrPts.length >= 2;
    final hasWealthProfile =
        hasIbkr || _goals['configured'] == true || _manualDeposits.isNotEmpty;
    final positions = _extractIbkrPositions();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _buildAccountHeaderStrip(context, hasIbkr: hasIbkr),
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
                      '已从「退休规划」带入目标净资产 ${formatCinemaMoney(widget.prefillTargetNavUsd!, currency, usdcny: usdcny, compact: true)}，是否更新为你的年度目标线？',
                      'Synced ${formatCinemaMoney(widget.prefillTargetNavUsd!, currency, usdcny: usdcny, compact: true)} target from Plan tab. Apply to your goal line?',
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
        if (!hasWealthProfile) ...[
          _buildQuickStartCard(context, currency, usdcny),
          const SizedBox(height: 14),
        ] else ...[
          _buildAuthenticatedWealthHeroChart(
            context,
            currency,
            usdcny,
            hasIbkr: hasIbkr,
          ),
          const SizedBox(height: 14),
        ],

        // Clean Unified Bottom Segmented Tabs (Goals | Holdings & 13F | IBKR & Passive Income)
        CinemaSegmentedTabs(
          selected: _bottomTab,
          items: [
            (
              id: 'goals',
              icon: Icons.flag_outlined,
              label: context.tr('目标与周五简报', 'Goals & Digest'),
            ),
            (
              id: 'holdings',
              icon: Icons.pie_chart_outline_rounded,
              label: context.tr(
                positions.isNotEmpty
                    ? '持仓与 13F 体检 (${positions.length})'
                    : '持仓与 13F 体检',
                positions.isNotEmpty
                    ? 'Holdings & 13F (${positions.length})'
                    : 'Holdings & 13F',
              ),
            ),
            (
              id: 'broker',
              icon: Icons.account_balance_outlined,
              label: context.tr('IBKR 同步与被动收入', 'IBKR & Passive Income'),
            ),
          ],
          onSelected: (t) => setState(() => _bottomTab = t),
        ),
        const SizedBox(height: 12),

        if (_bottomTab == 'goals')
          _buildGoalsAndShareCard(context, currency, usdcny)
        else if (_bottomTab == 'holdings')
          _buildHoldingsInspectionCard(context, positions, currency, usdcny)
        else
          PortfolioResearchPanel(
            api: widget.api,
            palette: widget.palette,
            asOf: widget.asOf,
            onCompany: (ticker, _) => widget.onOpenTickerSnapshot(ticker),
            onGuru: (id, _) => (widget.onExploreGuru ?? (_) {})(id),
            userEmail: widget.userEmail,
            onLanguage: widget.onLanguage,
            onLogout: widget.onLogout,
          ),

        const SizedBox(height: 16),
        const CinemaExecutionToolbox(isAuthenticated: true),
      ],
    );
  }

  Widget _buildDemoPreview(
    BuildContext context,
    AppCurrency currency,
    double usdcny,
  ) {
    final pts = _buildSeries(isDemo: true);
    const targetNavUsd = 500_000.0;
    final latest = pts.last;
    final profit = latest.nav - latest.cumDeposit;
    final progressPct = (latest.nav / targetNavUsd * 100).clamp(0.0, 150.0);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        CinemaGlassCard(
          key: const ValueKey('portfolio-demo-banner'),
          accentBorder: CinemaColors.mintGlow.withValues(alpha: 0.4),
          child: Wrap(
            spacing: 12,
            runSpacing: 12,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  CinemaStatusBeacon(
                    label: context.tr('脱敏模拟演示态 · 100% 免费云端账本', 'DEMO PREVIEW · FREE CLOUD WEALTH OS'),
                    color: CinemaColors.mintGlow,
                    compact: true,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    context.tr(
                      '登录即可 30 秒建立自己的家庭净值驾驶舱：自定义年度目标线、定投入金柱与 IBKR 只读同步',
                      'Sign in to build your private Wealth OS in 30s: NAV curve, deposit bars, annual goals & IBKR Flex sync',
                    ),
                    style: const TextStyle(
                      color: CinemaColors.text,
                      fontSize: 13.5,
                      fontWeight: FontWeight.w700,
                      height: 1.4,
                    ),
                  ),
                ],
              ),
              FilledButton.icon(
                key: const ValueKey('portfolio-demo-login-btn'),
                style: FilledButton.styleFrom(
                  backgroundColor: CinemaColors.mintGlow,
                  foregroundColor: const Color(0xFF04120D),
                  minimumSize: const Size(168, 42),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
                onPressed: widget.onRequestLogin,
                icon: const Icon(Icons.login_rounded, size: 17),
                label: Text(
                  context.tr('免费登录开启我的财富', 'Sign In Free'),
                  style: const TextStyle(fontWeight: FontWeight.w800),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        CinemaGlassCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                context.tr(
                  '样例预览 · 累积净投入 vs 家庭总 NAV 曲线 + 入金柱 + 年度目标线',
                  'Demo Preview · Cumulative Net Deposits vs Total NAV + Cashflow Bars + Annual Target',
                ),
                style: const TextStyle(
                  color: CinemaColors.text,
                  fontSize: 14,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 12),
              LayoutBuilder(
                builder: (context, constraints) {
                  final cols = constraints.maxWidth >= 680 ? 4 : 2;
                  final tileW = (constraints.maxWidth - (cols - 1) * 8) / cols;
                  return Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      SizedBox(
                        width: tileW,
                        child: CinemaKpiPill(
                          label: context.tr('样例总净值 (NAV)', 'Demo Total NAV'),
                          value: formatCinemaMoney(latest.nav, currency, usdcny: usdcny, compact: true),
                          accent: CinemaColors.mintGlow,
                        ),
                      ),
                      SizedBox(
                        width: tileW,
                        child: CinemaKpiPill(
                          label: context.tr('累计净投入本金', 'Cumulative Net Deposits'),
                          value: formatCinemaMoney(latest.cumDeposit, currency, usdcny: usdcny, compact: true),
                          accent: CinemaColors.sky,
                        ),
                      ),
                      SizedBox(
                        width: tileW,
                        child: CinemaKpiPill(
                          label: context.tr('累计投资净赚', 'Cumulative Net Profit'),
                          value: formatCinemaMoney(profit, currency, usdcny: usdcny, compact: true, signed: true),
                          accent: CinemaColors.mint,
                        ),
                      ),
                      SizedBox(
                        width: tileW,
                        child: CinemaKpiPill(
                          label: context.tr('年度净资产目标进度', 'Annual NAV Target'),
                          value: '${progressPct.toStringAsFixed(1)}%',
                          subtext: formatCinemaMoney(targetNavUsd, currency, usdcny: usdcny, compact: true),
                          accent: CinemaColors.amber,
                        ),
                      ),
                    ],
                  );
                },
              ),
              const SizedBox(height: 14),
              SizedBox(
                height: 255,
                child: CustomPaint(
                  painter: _CinemaWealthLedgerPainter(
                    points: pts,
                    targetNavUsd: targetNavUsd,
                    currency: currency,
                    usdcny: usdcny,
                    isZh: context.isChinese,
                  ),
                  size: const Size(double.infinity, 255),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildAccountHeaderStrip(
    BuildContext context, {
    required bool hasIbkr,
  }) {
    final ent = asMap(_mePayload?['entitlements']);
    final tier = text(ent['planTier'], 'free');
    final tierLabel = tier == 'founding_member'
        ? context.tr('早期核心成员', 'Early Member')
        : tier == 'pro'
            ? 'Pro'
            : context.tr('免费云端账户', 'Free Cloud Account');

    return CinemaGlassCard(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      child: Wrap(
        spacing: 10,
        runSpacing: 8,
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.verified_user_outlined,
                  size: 16, color: CinemaColors.mintGlow),
              const SizedBox(width: 8),
              Text(
                widget.userEmail.isNotEmpty
                    ? widget.userEmail
                    : context.tr('已登录云端账户', 'Signed-in Account'),
                style: const TextStyle(
                  color: CinemaColors.text,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(width: 8),
              CinemaStatusBeacon(
                label: hasIbkr
                    ? context.tr('IBKR 实盘已连', 'IBKR Live Sync')
                    : tierLabel,
                color: CinemaColors.mintGlow,
                compact: true,
              ),
            ],
          ),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              FilledButton.tonalIcon(
                key: const ValueKey('portfolio-add-deposit-btn'),
                style: FilledButton.styleFrom(
                  backgroundColor: CinemaColors.mintGlow.withValues(alpha: 0.16),
                  foregroundColor: CinemaColors.mintGlow,
                ),
                onPressed: () => _showAddDepositDialog(context),
                icon: const Icon(Icons.add_rounded, size: 16),
                label: Text(
                  context.tr('记一笔入金', 'Add Deposit'),
                  style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                ),
              ),
              OutlinedButton.icon(
                key: const ValueKey('portfolio-edit-goals-btn'),
                style: OutlinedButton.styleFrom(
                  side: const BorderSide(color: CinemaColors.borderBright),
                  foregroundColor: CinemaColors.amber,
                ),
                onPressed: () => _showEditGoalsDialog(context),
                icon: const Icon(Icons.flag_outlined, size: 15),
                label: Text(
                  context.tr('编辑年度目标', 'Edit Goals'),
                  style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                ),
              ),
              TextButton.icon(
                onPressed: widget.onLogout,
                icon: const Icon(Icons.logout_rounded, size: 15, color: CinemaColors.muted),
                label: Text(
                  context.tr('退出', 'Sign Out'),
                  style: const TextStyle(color: CinemaColors.muted, fontSize: 12),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildQuickStartCard(
    BuildContext context,
    AppCurrency currency,
    double usdcny,
  ) {
    final unit = currency == AppCurrency.cny ? '¥' : '\$';
    return CinemaGlassCard(
      key: const ValueKey('portfolio-quickstart-card'),
      accentBorder: CinemaColors.mintGlow.withValues(alpha: 0.4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          CinemaStatusBeacon(
            label: context.tr('30 秒极速开账', '30-SECOND QUICK START'),
            color: CinemaColors.mintGlow,
            compact: true,
          ),
          const SizedBox(height: 10),
          Text(
            context.tr(
              '无需立刻配置 IBKR Token：填下核心基线数字，马上生成你的 Obsidian 净值对比主图与年度目标线（也可随时在下方切至「IBKR 同步」直连券商）。',
              'No broker token needed on Day 1: enter baseline numbers to render your wealth curve & annual goal line (or link IBKR Flex anytime below).',
            ),
            style: const TextStyle(color: CinemaColors.muted, fontSize: 12.5, height: 1.45),
          ),
          const SizedBox(height: 14),
          LayoutBuilder(
            builder: (context, constraints) {
              final cols = constraints.maxWidth >= 680 ? 2 : 1;
              final w = (constraints.maxWidth - (cols - 1) * 12) / cols;
              return Wrap(
                spacing: 12,
                runSpacing: 10,
                children: [
                  SizedBox(
                    width: w,
                    child: _darkInput(
                      _qsNavCtrl,
                      context.tr('① 当前总净资产 ($unit)', '1. Current Total NAV ($unit)'),
                    ),
                  ),
                  SizedBox(
                    width: w,
                    child: _darkInput(
                      _qsDepositCtrl,
                      context.tr('② 历史累计净投入本金 ($unit)', '2. Cumulative Net Deposits ($unit)'),
                    ),
                  ),
                  SizedBox(
                    width: w,
                    child: _darkInput(
                      _qsAnnualNavTargetCtrl,
                      context.tr('③ 今年净资产目标线 ($unit)', '3. Annual NAV Target ($unit)'),
                    ),
                  ),
                  SizedBox(
                    width: w,
                    child: _darkInput(
                      _qsAnnualDepositTargetCtrl,
                      context.tr('④ 今年新入金储蓄目标 ($unit)', '4. Annual New Deposit Goal ($unit)'),
                    ),
                  ),
                ],
              );
            },
          ),
          const SizedBox(height: 14),
          Align(
            alignment: Alignment.centerLeft,
            child: FilledButton.icon(
              key: const ValueKey('portfolio-quickstart-submit'),
              style: FilledButton.styleFrom(
                backgroundColor: CinemaColors.mintGlow,
                foregroundColor: const Color(0xFF04120D),
                minimumSize: const Size(210, 42),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
              ),
              onPressed: _savingQuickStart
                  ? null
                  : () => _submitQuickStart(currency, usdcny),
              icon: const Icon(Icons.bolt_rounded, size: 17),
              label: Text(
                _savingQuickStart
                    ? context.tr('生成中…', 'Creating…')
                    : context.tr('立即生成我的净值主图', 'Generate My Wealth Chart'),
                style: const TextStyle(fontWeight: FontWeight.w800),
              ),
            ),
          ),
        ],
      ),
    );
  }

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
    final offDebt = number(_goals['offBrokerDebtUsd']);
    final consNav = math.max(0.0, latest.nav - offDebt);
    final profit = latest.nav - latest.cumDeposit;
    final returnPct =
        latest.cumDeposit > 0 ? (profit / latest.cumDeposit * 100) : 0.0;
    final targetNav = number(_goals['annualNavTargetUsd']);
    final navProgress = targetNav > 0 ? (latest.nav / targetNav * 100) : 0.0;

    return CinemaGlassCard(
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
                  '全周期 · 累积入金线 vs 总 NAV 曲线 + 入金柱 + 年度目标线',
                  'Full-Cycle · Net Deposits vs Total NAV + Cashflow Bars + Annual Target',
                ),
                style: const TextStyle(
                  color: CinemaColors.text,
                  fontSize: 14,
                  fontWeight: FontWeight.w800,
                ),
              ),
              Wrap(
                spacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  if (hasIbkr) ...[
                    for (final src in [
                      ('ibkr', context.tr('IBKR 实盘', 'IBKR Live')),
                      ('manual', context.tr('手工账本', 'Manual')),
                    ])
                      InkWell(
                        borderRadius: BorderRadius.circular(7),
                        onTap: () => setState(() => _dataSource = src.$1),
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                          decoration: BoxDecoration(
                            color: (_dataSource == src.$1 ||
                                    (_dataSource == 'auto' && src.$1 == 'ibkr'))
                                ? CinemaColors.mintGlow.withValues(alpha: 0.16)
                                : Colors.white.withValues(alpha: 0.04),
                            borderRadius: BorderRadius.circular(7),
                          ),
                          child: Text(
                            src.$2,
                            style: TextStyle(
                              color: (_dataSource == src.$1 ||
                                      (_dataSource == 'auto' && src.$1 == 'ibkr'))
                                  ? CinemaColors.mintGlow
                                  : CinemaColors.muted,
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ),
                  ],
                  for (final r in const ['ALL', 'YTD', '1Y'])
                    InkWell(
                      borderRadius: BorderRadius.circular(7),
                      onTap: () => setState(() => _chartRange = r),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                        decoration: BoxDecoration(
                          color: _chartRange == r
                              ? CinemaColors.sky.withValues(alpha: 0.2)
                              : Colors.white.withValues(alpha: 0.04),
                          borderRadius: BorderRadius.circular(7),
                        ),
                        child: Text(
                          r,
                          style: TextStyle(
                            color: _chartRange == r ? CinemaColors.sky : CinemaColors.muted,
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ),
                  FilledButton.tonalIcon(
                    key: const ValueKey('portfolio-anon-share-btn'),
                    style: FilledButton.styleFrom(
                      backgroundColor: CinemaColors.lilac.withValues(alpha: 0.16),
                      foregroundColor: CinemaColors.lilac,
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                      minimumSize: const Size(0, 30),
                    ),
                    onPressed: _exportingAnonPng
                        ? null
                        : () async {
                            setState(() => _exportingAnonPng = true);
                            final ok = await exportCinemaWidgetToPng(
                              _anonShareCardKey,
                              'thesisforge-portfolio-progress-anon.png',
                            );
                            fireTelemetryEvent('share_card_export', tab: 'wealth', detail: 'anonymized');
                            if (!context.mounted) return;
                            setState(() => _exportingAnonPng = false);
                            ScaffoldMessenger.maybeOf(context)?.showSnackBar(
                              SnackBar(
                                content: Text(
                                  ok
                                      ? context.tr('已导出脱敏进度分享图（已自动隐藏全部绝对金额）', 'Exported anonymized share card')
                                      : context.tr('当前环境不支持直接下载图片', 'PNG export requires web browser'),
                                ),
                              ),
                            );
                          },
                    icon: const Icon(Icons.share_rounded, size: 14),
                    label: Text(
                      context.tr('脱敏晒图', 'Anon Share'),
                      style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700),
                    ),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 12),
          LayoutBuilder(
            builder: (context, constraints) {
              final cols = constraints.maxWidth >= 700 ? 4 : 2;
              final tileW = (constraints.maxWidth - (cols - 1) * 8) / cols;
              return Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  SizedBox(
                    width: tileW,
                    child: CinemaKpiPill(
                      label: context.tr('当前总净值 (NAV)', 'Total NAV'),
                      value: formatCinemaMoney(latest.nav, currency, usdcny: usdcny, compact: true),
                      subtext: offDebt > 0
                          ? '${context.tr('扣债净资产', 'Net of Debt')} ${formatCinemaMoney(consNav, currency, usdcny: usdcny, compact: true)}'
                          : null,
                      accent: CinemaColors.mintGlow,
                    ),
                  ),
                  SizedBox(
                    width: tileW,
                    child: CinemaKpiPill(
                      label: context.tr('累计净投入本金', 'Cumulative Net Deposits'),
                      value: formatCinemaMoney(latest.cumDeposit, currency, usdcny: usdcny, compact: true),
                      accent: CinemaColors.sky,
                    ),
                  ),
                  SizedBox(
                    width: tileW,
                    child: CinemaKpiPill(
                      label: context.tr('累计投资净赚', 'Cumulative Net Profit'),
                      value: formatCinemaMoney(profit, currency, usdcny: usdcny, compact: true, signed: true),
                      subtext: '${returnPct >= 0 ? '+' : ''}${returnPct.toStringAsFixed(1)}%',
                      accent: profit >= 0 ? CinemaColors.mintGlow : CinemaColors.coral,
                    ),
                  ),
                  SizedBox(
                    width: tileW,
                    child: CinemaKpiPill(
                      label: context.tr('年度净资产目标', 'Annual NAV Target'),
                      value: targetNav > 0 ? '${navProgress.toStringAsFixed(1)}%' : '--',
                      subtext: targetNav > 0
                          ? formatCinemaMoney(targetNav, currency, usdcny: usdcny, compact: true)
                          : context.tr('点击右上角设置目标', 'Set target above'),
                      accent: CinemaColors.amber,
                    ),
                  ),
                ],
              );
            },
          ),
          const SizedBox(height: 14),
          SizedBox(
            height: 255,
            child: CustomPaint(
              painter: _CinemaWealthLedgerPainter(
                points: pts,
                targetNavUsd: targetNav > 0 ? targetNav : null,
                currency: currency,
                usdcny: usdcny,
                isZh: context.isChinese,
              ),
              size: const Size(double.infinity, 255),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildGoalsAndShareCard(
    BuildContext context,
    AppCurrency currency,
    double usdcny,
  ) {
    final pts = _buildSeries(isDemo: false);
    final latestNav = pts.isNotEmpty ? pts.last.nav : 0.0;
    final targetNav = number(_goals['annualNavTargetUsd']);
    final targetDep = number(_goals['annualDepositTargetUsd']);
    final navProgress = targetNav > 0 ? (latestNav / targetNav * 100) : 0.0;
    final ytdYear = DateTime.now().year.toString();
    final ytdDeposits = _manualDeposits
        .where((r) => text(r['date']).startsWith(ytdYear) && text(r['kind']) != 'snapshot')
        .fold<double>(0.0, (sum, r) => sum + number(r['amountUsd']));
    final depProgress = targetDep > 0 ? (ytdDeposits / targetDep * 100) : 0.0;
    final digestEnabled = _goals['weeklyDigestEnabled'] == true;

    return RepaintBoundary(
      key: _anonShareCardKey,
      child: CinemaGlassCard(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const Icon(Icons.privacy_tip_outlined, size: 15, color: CinemaColors.lilac),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    context.tr(
                      '年度目标进度 & 脱敏分享卡（已隐藏绝对金额 · 仅展示百分比）',
                      'Annual Goals & Anonymized Share Card (Amounts Hidden)',
                    ),
                    style: const TextStyle(
                      color: CinemaColors.text,
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                const Text(
                  'thesisforge.tech',
                  style: TextStyle(color: CinemaColors.faint, fontSize: 10.5),
                ),
              ],
            ),
            const SizedBox(height: 10),
            _goalProgressRow(
              context.tr('年度净资产目标完成度', 'Annual NAV Target Completion'),
              navProgress,
              CinemaColors.amber,
            ),
            const SizedBox(height: 8),
            _goalProgressRow(
              context.tr('年度新入金储蓄节奏', 'Annual New Deposit Pace'),
              depProgress,
              CinemaColors.mintGlow,
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 10,
              runSpacing: 8,
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    CinemaMiniSwitch(
                      value: digestEnabled,
                      onChanged: (v) async {
                        setState(() => _goals = {..._goals, 'weeklyDigestEnabled': v});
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
                        '周五收盘 30 秒风控与目标进度邮件简报',
                        'Friday Post-Close 30s Signal & Goal Digest Email',
                      ),
                      style: const TextStyle(color: CinemaColors.text, fontSize: 12),
                    ),
                  ],
                ),
                TextButton.icon(
                  onPressed: widget.onJumpToFireTab,
                  icon: const Icon(Icons.calculate_outlined, size: 15, color: CinemaColors.mintGlow),
                  label: Text(
                    context.tr('按 V5 规则测算本次新入金 →', 'Run V5 New Deposit Plan →'),
                    style: const TextStyle(
                      color: CinemaColors.mintGlow,
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildHoldingsInspectionCard(
    BuildContext context,
    List<Map<String, dynamic>> positions,
    AppCurrency currency,
    double usdcny,
  ) {
    if (positions.isEmpty) {
      return CinemaGlassCard(
        child: Row(
          children: [
            const Icon(Icons.pie_chart_outline_rounded, color: CinemaColors.muted, size: 20),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                context.tr(
                  '连接 IBKR Flex 只读账户后，所有美股/ETF/期权/美债 TIPS 持仓将自动汇总在此，点击任意股票即可一键查看动态财报与 13F 机构共识。',
                  'Link your read-only IBKR Flex account in the next tab to list all equity/ETF/options/TIPS positions with 1-click dynamic financials & 13F lookup.',
                ),
                style: const TextStyle(color: CinemaColors.muted, fontSize: 12.5, height: 1.4),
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

    final sorted = List<Map<String, dynamic>>.from(positions)
      ..sort(
        (a, b) => (nullableNumber(b['marketValue'] ?? b['value']) ?? 0)
            .abs()
            .compareTo(
              (nullableNumber(a['marketValue'] ?? a['value']) ?? 0).abs(),
            ),
      );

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
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    context.tr('持仓标的（点击查动态财报与 13F 背书）', 'Holding (Click for Financials & 13F)'),
                    style: const TextStyle(
                      color: CinemaColors.muted,
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                Text(
                  context.tr('持仓市值 / 盈亏', 'Market Value / P&L'),
                  style: const TextStyle(
                    color: CinemaColors.muted,
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          ),
          for (final pos in sorted.take(30))
            Builder(
              builder: (_) {
                final sym = text(pos['ticker'], text(pos['symbol']));
                final name = text(pos['name'], text(pos['description'], sym));
                final val = nullableNumber(pos['marketValue'] ?? pos['value']) ?? 0;
                final pnl = nullableNumber(pos['unrealizedPnl'] ?? pos['pnl']);
                return InkWell(
                  onTap: sym.isNotEmpty
                      ? () => widget.onOpenTickerSnapshot(sym)
                      : null,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                    decoration: const BoxDecoration(
                      border: Border(bottom: BorderSide(color: CinemaColors.border)),
                    ),
                    child: Row(
                      children: [
                        StockLogo(ticker: sym, palette: widget.palette, size: 28),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                sym,
                                style: const TextStyle(
                                  color: CinemaColors.text,
                                  fontSize: 13,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                              Text(
                                name,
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
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            Text(
                              formatCinemaMoney(val, currency, usdcny: usdcny, compact: true),
                              style: const TextStyle(
                                color: CinemaColors.text,
                                fontSize: 12.5,
                                fontWeight: FontWeight.w800,
                                fontFeatures: [FontFeature.tabularFigures()],
                              ),
                            ),
                            if (pnl != null)
                              Text(
                                formatCinemaMoney(pnl, currency, usdcny: usdcny, compact: true, signed: true),
                                style: TextStyle(
                                  color: pnl >= 0 ? CinemaColors.mintGlow : CinemaColors.coral,
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                  fontFeatures: const [FontFeature.tabularFigures()],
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

  Widget _goalProgressRow(String label, double pct, Color color) {
    final clamped = pct.clamp(0.0, 100.0);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(label, style: const TextStyle(color: CinemaColors.muted, fontSize: 11.5)),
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
            height: 8,
            color: Colors.white.withValues(alpha: 0.06),
            alignment: Alignment.centerLeft,
            child: FractionallySizedBox(
              widthFactor: (clamped / 100.0).clamp(0.02, 1.0),
              child: Container(
                decoration: BoxDecoration(
                  gradient: LinearGradient(colors: [color.withValues(alpha: 0.55), color]),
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
            ctx.tr('5 秒记一笔现金流 / 净值快照', 'Log Deposit / NAV Snapshot'),
            style: const TextStyle(color: CinemaColors.text, fontSize: 15.5, fontWeight: FontWeight.w800),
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
                      onSelected: (_) => setModalState(() => kind = 'withdrawal'),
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
                  _darkInput(amountCtrl, ctx.tr('本次金额 ($unit)', 'Amount ($unit)')),
                  const SizedBox(height: 10),
                ],
                _darkInput(navAfterCtrl, ctx.tr('变动后最新总净值 ($unit，选填)', 'Updated Total NAV ($unit, optional)')),
                const SizedBox(height: 10),
                TextField(
                  controller: noteCtrl,
                  style: const TextStyle(color: CinemaColors.text, fontSize: 13),
                  decoration: InputDecoration(
                    isDense: true,
                    filled: true,
                    fillColor: CinemaColors.bgDeep,
                    labelText: ctx.tr('备注（如 12月工资定投）', 'Note (optional)'),
                    labelStyle: const TextStyle(color: CinemaColors.muted, fontSize: 12),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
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
                  final v = double.tryParse(raw.replaceAll(RegExp(r'[^0-9.]'), '')) ?? 0;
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
                  fireTelemetryEvent('portfolio_deposit_add', tab: 'wealth', detail: kind);
                  await _loadPrivatePortfolioState();
                } catch (_) {}
              },
              child: Text(ctx.tr('保存', 'Save'), style: const TextStyle(fontWeight: FontWeight.w800)),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _showEditGoalsDialog(BuildContext context) async {
    final currency = context.displayCurrency;
    final usdcny = context.fxUsdCny;
    final mult = currency == AppCurrency.cny ? usdcny : 1.0;
    final unit = currency == AppCurrency.cny ? '¥' : '\$';

    final navCtrl = TextEditingController(
      text: _goals['annualNavTargetUsd'] != null
          ? (number(_goals['annualNavTargetUsd']) * mult).toStringAsFixed(0)
          : '',
    );
    final depCtrl = TextEditingController(
      text: _goals['annualDepositTargetUsd'] != null
          ? (number(_goals['annualDepositTargetUsd']) * mult).toStringAsFixed(0)
          : '',
    );
    final debtCtrl = TextEditingController(
      text: (number(_goals['offBrokerDebtUsd']) * mult).toStringAsFixed(0),
    );
    final retireAgeCtrl = TextEditingController(
      text: _goals['targetRetireAge'] != null
          ? number(_goals['targetRetireAge']).toStringAsFixed(0)
          : '52',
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
          dialogCtx.tr('编辑我的年度财富目标与负债', 'Edit Annual Wealth Goals & Off-Broker Debt'),
          style: const TextStyle(color: CinemaColors.text, fontSize: 15.5, fontWeight: FontWeight.w800),
        ),
        content: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              _darkInput(navCtrl, dialogCtx.tr('年度净资产目标线 ($unit)', 'Annual NAV Target ($unit)')),
              const SizedBox(height: 10),
              _darkInput(depCtrl, dialogCtx.tr('年度新入金/储蓄目标 ($unit)', 'Annual Deposit Goal ($unit)')),
              const SizedBox(height: 10),
              _darkInput(debtCtrl, dialogCtx.tr('场外低息负债余额 ($unit)', 'Off-Broker Low-Rate Debt ($unit)')),
              const SizedBox(height: 10),
              _darkInput(retireAgeCtrl, dialogCtx.tr('目标退休年龄', 'Target Retirement Age')),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogCtx).pop(),
            child: Text(dialogCtx.tr('取消', 'Cancel')),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: CinemaColors.amber,
              foregroundColor: const Color(0xFF04120D),
            ),
            onPressed: () async {
              double? parseUsd(String raw) {
                final v = double.tryParse(raw.replaceAll(RegExp(r'[^0-9.]'), ''));
                if (v == null) return null;
                return currency == AppCurrency.cny ? v / usdcny : v;
              }
              Navigator.of(dialogCtx).pop();
              try {
                await widget.api.putJson('/api/portfolio/goals', {
                  if (parseUsd(navCtrl.text) != null) 'annualNavTargetUsd': parseUsd(navCtrl.text),
                  if (parseUsd(depCtrl.text) != null) 'annualDepositTargetUsd': parseUsd(depCtrl.text),
                  if (parseUsd(debtCtrl.text) != null) 'offBrokerDebtUsd': parseUsd(debtCtrl.text),
                  if (double.tryParse(retireAgeCtrl.text) != null)
                    'targetRetireAge': double.parse(retireAgeCtrl.text),
                });
                fireTelemetryEvent('goal_saved', tab: 'wealth');
                await _loadPrivatePortfolioState();
              } catch (_) {}
            },
            child: Text(dialogCtx.tr('保存目标', 'Save Goals'), style: const TextStyle(fontWeight: FontWeight.w800)),
          ),
        ],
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
  });

  final List<_WealthPoint> points;
  final double? targetNavUsd;
  final AppCurrency currency;
  final double usdcny;
  final bool isZh;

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

    // Nice grid lines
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

    // Spread fill between NAV and Cumulative Deposit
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

    // Editable Annual Target Horizontal Gold Dashed Line + Opaque Pill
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
          '★ ${isZh ? '目标' : 'Target'} ${formatCinemaMoney(targetNavUsd!, currency, usdcny: usdcny, compact: true)}';
      paintCinemaRefPill(
        canvas,
        targetStr,
        Offset(math.max(padL + 6, padL + w - 122), math.max(padT + 2, ty - 18)),
        CinemaColors.amber,
      );
    }

    // Cumulative Deposit Step Line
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

    // Total NAV Glow Curve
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

    // Explicit 1px baseline under Cashflow Bars
    canvas.drawLine(
      Offset(padL, barTop + barH),
      Offset(padL + w, barTop + barH),
      Paint()
        ..color = Colors.white.withValues(alpha: 0.14)
        ..strokeWidth = 1.0,
    );

    // Bottom Periodic Deposit / Withdrawal Bars
    final maxBar = math.max(
      1000.0,
      points.map((p) => p.depositBar.abs()).reduce(math.max),
    );
    final barW = math.max(4.0, math.min(18.0, w / points.length * 0.52));
    for (var i = 0; i < points.length; i++) {
      final b = points[i].depositBar;
      if (b.abs() < 1) continue;
      final bh = math.max(3.0, (b.abs() / maxBar) * barH);
      final c = b >= 0 ? CinemaColors.mintGlow : CinemaColors.coral;
      canvas.drawRRect(
        RRect.fromRectAndCorners(
          Rect.fromLTWH(xOf(i) - barW / 2, barTop + barH - bh, barW, bh),
          topLeft: const Radius.circular(3),
          topRight: const Radius.circular(3),
        ),
        Paint()..color = c.withValues(alpha: 0.72),
      );
    }

    // Bilingual Legend Strip
    _drawLbl(
      canvas,
      isZh ? '● 总净值 NAV' : '● Total NAV',
      const Offset(padL, 2),
      CinemaColors.mintGlow,
      10.5,
      bold: true,
    );
    _drawLbl(
      canvas,
      isZh ? '--- 累计净投入' : '--- Net Deposits',
      Offset(padL + (isZh ? 84 : 80), 2),
      CinemaColors.sky,
      10.5,
      bold: true,
    );
    _drawLbl(
      canvas,
      isZh ? '▮ 现金流柱' : '▮ Cashflow Bars',
      Offset(padL + (isZh ? 174 : 186), 2),
      CinemaColors.mint,
      10.5,
      bold: true,
    );

    // X-axis date ticks (up to 4 ticks)
    final xIdxs = <int>{
      0,
      points.length ~/ 3,
      (points.length * 2) ~/ 3,
      points.length - 1,
    }.toList()
      ..sort();
    for (final idx in xIdxs) {
      final lx = (xOf(idx) - 18).clamp(padL, size.width - 44);
      _drawLbl(canvas, points[idx].label, Offset(lx, barTop + barH + 5), CinemaColors.faint, 10.0);
    }
  }

  void _drawLbl(
    Canvas canvas,
    String s,
    Offset pos,
    Color c,
    double sz, {
    bool bold = false,
  }) {
    final tp = TextPainter(
      text: TextSpan(
        text: s,
        style: TextStyle(
          color: c,
          fontSize: sz,
          fontWeight: bold ? FontWeight.w700 : FontWeight.w500,
          fontFeatures: const [FontFeature.tabularFigures()],
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(canvas, pos);
  }

  @override
  bool shouldRepaint(covariant _CinemaWealthLedgerPainter oldDelegate) => true;
}
