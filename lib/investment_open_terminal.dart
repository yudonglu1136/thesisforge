part of 'main.dart';

/// Unified 4-Tab Dark-Obsidian Cinema KV v2.0 Open Terminal Shell.
///
/// Desktop (`>= 1100px`) & Mobile (`< 640px`) 100% Unified Navigation Names & Feature Parity:
///  - Tab 1 (`wealth` / `/`): 我的财富 / Wealth Home (Demo if guest, Live Wealth OS if signed in)
///  - Tab 2 (`plan` / `/?view=plan`): 退休规划 / Plan (Age · Annual Deposit · Retire Spend -> auto syncs Annual NAV Line)
///  - Tab 3 (`pulse` / `/?view=pulse`): 市场脉搏 / Pulse (Macro · CTA · Hedge Lab)
///  - Tab 4 (`smart_money` / `/?view=smart-money`): 聪明钱 / Smart Money (30 Gurus · 13F Flows)
class OpenTerminalShell extends StatefulWidget {
  const OpenTerminalShell({
    super.key,
    required this.api,
    required this.isAuthenticated,
    required this.userEmail,
    required this.userName,
    required this.language,
    required this.currency,
    required this.routeUri,
    required this.routeRevision,
    required this.onLanguage,
    required this.onCurrency,
    required this.onRequestLogin,
    required this.onLogout,
    this.onSwitchAccount,
    this.onUpdateDisplayName,
    this.onUpdatePassword,
    this.onCreatePairCode,
  });

  final ApiClient api;
  final bool isAuthenticated;
  final String userEmail;
  final String userName;
  final AppLanguage language;
  final AppCurrency currency;
  final Uri routeUri;
  final int routeRevision;
  final ValueChanged<AppLanguage> onLanguage;
  final ValueChanged<AppCurrency> onCurrency;
  final VoidCallback onRequestLogin;
  final VoidCallback onLogout;
  final VoidCallback? onSwitchAccount;
  final Future<String?> Function(String nextName)? onUpdateDisplayName;
  final Future<String?> Function(String newPassword)? onUpdatePassword;
  final Future<Map<String, dynamic>> Function()? onCreatePairCode;

  @override
  State<OpenTerminalShell> createState() => _OpenTerminalShellState();
}

class _OpenTerminalShellState extends State<OpenTerminalShell> {
  static const String _ownerAdminEmail = 'luyudong1136@gmail.com';

  final Map<String, ScrollController> _tabScrollCtrls = {
    'wealth': ScrollController(),
    'plan': ScrollController(),
    'pulse': ScrollController(),
    'smart_money': ScrollController(),
    'admin': ScrollController(),
  };
  final Set<String> _mountedTabs = {};
  late String _tab;
  late String _radarInitialEngine;
  late String _smartMoneyInitialSubTab;
  String _smartMoneyInitialGuruId = '';
  double? _syncedGoalNavUsd;
  int? _syncedGoalRetireAge;
  Map<String, dynamic>? _syncedPlan;
  int _wealthRefreshRevision = 0;
  int _planRefreshRevision = 0;
  double? _urlPlanCapUsd;
  double? _urlPlanSpendUsd;
  String? _urlPlanTaxMode;
  bool? _urlPlanFlexBear;

  Map<String, dynamic> _crisisSelection = const {};
  Map<String, dynamic> _ctaSelection = const {};
  Map<String, dynamic>? _sidebarPulse;
  Timer? _prefetchTimer;
  late final String _asOf = DateTime.now().toIso8601String().substring(0, 10);

  bool get _isAdmin =>
      widget.isAuthenticated &&
      widget.userEmail.trim().toLowerCase() == _ownerAdminEmail;

  @override
  void initState() {
    super.initState();
    _syncFromUri(widget.routeUri, initial: true);
    _mountedTabs.add(_tab);
    unawaited(_loadSidebarPulse());
    // Quietly pre-warm Plan & Pulse public JSONs after initial paint so first tab taps are instant
    _prefetchTimer = Timer(const Duration(milliseconds: 1600), () {
      if (!mounted) return;
      unawaited(widget.api.getJson('/api/public/fire-matrix').catchError((_) => <String, dynamic>{}));
      unawaited(widget.api.getJson('/api/public/us-market-quality').catchError((_) => <String, dynamic>{}));
    });
  }

  @override
  void didUpdateWidget(covariant OpenTerminalShell oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.routeRevision != widget.routeRevision ||
        oldWidget.routeUri != widget.routeUri) {
      _syncFromUri(widget.routeUri, initial: false);
    }
  }

  @override
  void dispose() {
    _prefetchTimer?.cancel();
    for (final ctrl in _tabScrollCtrls.values) {
      ctrl.dispose();
    }
    super.dispose();
  }

  Future<void> _loadSidebarPulse() async {
    try {
      final res = await widget.api.getJson('/api/public/verdict');
      if (mounted && res['ok'] == true) {
        setState(() => _sidebarPulse = asMap(asMap(res['verdict'])['telemetry']));
      }
    } catch (_) {}
  }

  void _syncFromUri(Uri uri, {required bool initial}) {
    final q = Map<String, String>.from(readBrowserQuery())
      ..addAll(uri.queryParameters);
    final view = (q['view'] ?? q['mode'] ?? '').trim().toLowerCase();
    final discoverTab = (q['discoverTab'] ?? '').trim().toLowerCase();
    final candidate = (q['candidate'] ?? q['symbol'] ?? '').trim().toUpperCase();
    final guruParam = (q['guru'] ?? '').trim();
    final aiParam = (q['ai'] ?? '').trim().toLowerCase();
    final capK = double.tryParse((q['cap'] ?? '').trim());
    final spendK = double.tryParse((q['spend'] ?? '').trim());
    final taxQ = (q['tax'] ?? '').trim().toLowerCase();
    final flexQ = (q['flex'] ?? '').trim().toLowerCase();

    var nextTab = 'wealth';
    var nextEngine = 'macro';
    var nextSmartSub = 'gurus';

    if (view == 'plan' || view == 'fire' || view == 'lifecycle') {
      nextTab = 'plan';
    } else if (view == 'pulse' || view == 'macro' || view == 'radar') {
      nextTab = 'pulse';
      nextEngine = 'macro';
    } else if (view == 'smart-money' ||
        view == 'smart_money' ||
        view == 'copycat' ||
        view == '13f' ||
        view == 'gurus' ||
        view == 'guru' ||
        view == 'insights') {
      nextTab = 'smart_money';
      nextSmartSub =
          (view == '13f' || view == 'insights' || q['sub'] == '13f')
              ? 'inst_all'
              : (q['sub'] == 'active' ? 'inst_active' : 'gurus');
    } else if (view == 'wealth' ||
        view == 'portfolio' ||
        view == 'book' ||
        view == 'holdings' ||
        view == 'income' ||
        view == 'accounts') {
      nextTab = 'wealth';
    } else if (view == 'admin' && _isAdmin) {
      nextTab = 'admin';
    } else if (discoverTab == 'copycat' ||
        discoverTab == 'gurus' ||
        discoverTab == 'managers') {
      nextTab = 'smart_money';
      nextSmartSub = discoverTab == 'gurus' ? 'inst_all' : 'gurus';
    } else if (discoverTab == 'cta_radar' ||
        discoverTab == 'dbmf_kmlm' ||
        discoverTab == 'dbmf') {
      nextTab = 'pulse';
      nextEngine = 'cta';
    } else if (discoverTab == 'crisis_observatory' || view == 'crisis') {
      nextTab = 'pulse';
      nextEngine = 'crisis';
    } else if (discoverTab.isNotEmpty) {
      nextTab = 'pulse';
      nextEngine = 'macro';
    } else {
      nextTab = 'wealth';
      nextEngine = 'macro';
    }

    if (initial) {
      _tab = nextTab;
      _radarInitialEngine = nextEngine;
      _smartMoneyInitialSubTab = nextSmartSub;
      _smartMoneyInitialGuruId = guruParam;
      if (capK != null && capK >= 100 && capK <= 20000) {
        _urlPlanCapUsd = capK * 1000.0;
      }
      if (spendK != null && spendK >= 10 && spendK <= 1000) {
        _urlPlanSpendUsd = spendK * 1000.0;
      }
      if (taxQ == 'wht10' || taxQ == 'wht30' || taxQ == 'ucits') {
        _urlPlanTaxMode = taxQ;
      }
      if (flexQ == '0' || flexQ == 'false') {
        _urlPlanFlexBear = false;
      } else if (flexQ == '1' || flexQ == 'true') {
        _urlPlanFlexBear = true;
      }
      if (q['co_window'] != null || q['co_win'] != null) {
        _crisisSelection = {'window': q['co_window'] ?? q['co_win']};
      }
      if (candidate.isNotEmpty) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) {
            _openStockSheet(candidate);
          }
        });
      } else if (aiParam == 'mcp' ||
          aiParam == 'api' ||
          aiParam == 'playground' ||
          aiParam == 'key' ||
          aiParam == 'private') {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) {
            _openMcpConnector(
              initialTab: aiParam == 'playground'
                  ? 'playground'
                  : (aiParam == 'key' || aiParam == 'private')
                      ? 'private_key'
                      : 'claude',
            );
          }
        });
      }
    } else {
      setState(() {
        _tab = nextTab;
        _mountedTabs.add(nextTab);
        _radarInitialEngine = nextEngine;
        _smartMoneyInitialSubTab = nextSmartSub;
        if (guruParam.isNotEmpty) _smartMoneyInitialGuruId = guruParam;
      });
    }
  }

  void _openMcpConnector({String initialTab = 'claude'}) {
    unawaited(
      showCinemaMcpConnectorModal(
        context,
        api: widget.api,
        initialTab: initialTab,
        isAuthenticated: widget.isAuthenticated,
        onRequestLogin: widget.onRequestLogin,
      ),
    );
  }

  void _openStockSheet(String symbol, {ValueChanged<String>? onOpenGuru}) {
    unawaited(
      showCinemaStockResearchSheet(
        context,
        api: widget.api,
        initialSymbol: symbol,
        onOpenGuru: onOpenGuru ??
            (gid) {
              setState(() {
                _smartMoneyInitialGuruId = gid;
              });
              _selectTab('smart_money', smartSub: 'gurus');
            },
      ),
    );
  }

  void _selectTab(String nextTab, {String? radarEngine, String? smartSub}) {
    final alreadyOnTab = _tab == nextTab;
    setState(() {
      _tab = nextTab;
      _mountedTabs.add(nextTab);
      if (radarEngine != null) _radarInitialEngine = radarEngine;
      if (smartSub != null) _smartMoneyInitialSubTab = smartSub;
      // Silently force-refresh Wealth cockpit whenever returning to Wealth Home while signed in
      if (!alreadyOnTab && nextTab == 'wealth' && widget.isAuthenticated) {
        _wealthRefreshRevision++;
      }
    });
    final urlView = switch (nextTab) {
      'wealth' => null,
      'smart_money' => 'smart-money',
      _ => nextTab,
    };
    replaceBrowserQuery(
      {
        'view': urlView,
        'discoverTab': null,
        'lang': appLanguageCode(widget.language),
      },
      replaceCurrent: true,
    );
    fireTelemetryEvent(
      'tab_switch',
      tab: nextTab,
      language: widget.language,
      currency: widget.currency,
    );
    final ctrl = _tabScrollCtrls[nextTab];
    if (alreadyOnTab && ctrl != null && ctrl.hasClients) {
      ctrl.animateTo(
        0,
        duration: const Duration(milliseconds: 200),
        curve: Curves.easeOutCubic,
      );
    }
  }

  List<_NavTabSpec> _tabs(BuildContext context) => [
        _NavTabSpec(
          id: 'wealth',
          icon: Icons.account_balance_wallet_outlined,
          label: context.tr('我的财富', 'Wealth'),
          desktopSubtitle: context.tr('净值 · 今年达标线 · IBKR', 'NAV · Annual Line · IBKR'),
        ),
        _NavTabSpec(
          id: 'plan',
          icon: Icons.explore_outlined,
          label: context.tr('退休规划', 'Plan'),
          desktopSubtitle: context.tr('年龄 · 入金 · 退休开销测算', 'Age · Savings · Spend Plan'),
        ),
        _NavTabSpec(
          id: 'pulse',
          icon: Icons.show_chart_rounded,
          label: context.tr('市场脉搏', 'Pulse'),
          desktopSubtitle: context.tr('宏观质量 · CTA · 危机对冲', 'Macro · CTA · Hedge'),
        ),
        _NavTabSpec(
          id: 'smart_money',
          icon: Icons.groups_outlined,
          label: context.tr('聪明钱', 'Smart Money'),
          desktopSubtitle: context.tr('30 位大师 · 13F 机构流向', '30 Gurus · 13F Flows'),
        ),
      ];

  @override
  Widget build(BuildContext context) {
    final screenW = MediaQuery.sizeOf(context).width;
    final desktop = screenW >= 1100;
    final compact = screenW < 640;
    final palette = Palette(false);
    final tabs = _tabs(context);

    return CallbackShortcuts(
      bindings: <ShortcutActivator, VoidCallback>{
        const SingleActivator(LogicalKeyboardKey.keyK, meta: true): () =>
            _openStockSheet(''),
        const SingleActivator(LogicalKeyboardKey.keyK, control: true): () =>
            _openStockSheet(''),
      },
      child: Focus(
        autofocus: true,
        child: Scaffold(
          backgroundColor: CinemaColors.bgDeep,
          body: CinemaStageBackground(
            child: SafeArea(
              bottom: false,
              child: desktop
                  ? Row(
                      children: [
                        _buildDesktopRail(context, tabs),
                        Expanded(
                          child: Column(
                            children: [
                              _buildTopUtilityBar(context, desktop: true, compact: false),
                              Expanded(child: _buildScrollableBody(context, palette, compact: false)),
                            ],
                          ),
                        ),
                      ],
                    )
                  : Stack(
                      children: [
                        Column(
                          children: [
                            _buildTopUtilityBar(context, desktop: false, compact: compact),
                            Expanded(child: _buildScrollableBody(context, palette, compact: compact)),
                          ],
                        ),
                        Positioned(
                          left: 0,
                          right: 0,
                          bottom: 0,
                          child: _buildMobileBottomNav(context, tabs),
                        ),
                      ],
                    ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildDesktopRail(BuildContext context, List<_NavTabSpec> tabs) {
    final vix = _sidebarPulse?['vix'];
    final tips = _sidebarPulse?['dfii10Pct'];
    final netBb = _sidebarPulse?['nasdaqNetBuybackPct'];

    return Container(
      width: 220,
      decoration: const BoxDecoration(
        color: Color(0xF0080D14),
        border: Border(right: BorderSide(color: CinemaColors.border)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 13),
            child: Row(
              children: [
                Container(
                  width: 32,
                  height: 32,
                  padding: const EdgeInsets.all(4),
                  decoration: BoxDecoration(
                    color: CinemaColors.bgDeep,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: CinemaColors.borderBright),
                  ),
                  child: Image.asset(
                    thesisForgeMarkAsset,
                    fit: BoxFit.contain,
                    semanticLabel: context.tr('ThesisForge 品牌标识', 'ThesisForge logo'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'ThesisForge',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: CinemaColors.text,
                          fontSize: 15,
                          fontWeight: FontWeight.w800,
                          letterSpacing: -0.3,
                        ),
                      ),
                      Text(
                        context.tr('美股个人投资终端', 'US EQUITY TERMINAL'),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: CinemaColors.mintGlow,
                          fontSize: 9.5,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 0.4,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const Divider(height: 1, color: CinemaColors.border),
          const SizedBox(height: 10),
          ...tabs.map((t) {
            final active = _tab == t.id;
            return Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
              child: InkWell(
                key: ValueKey('nav-rail-${t.id}'),
                borderRadius: BorderRadius.circular(11),
                onTap: () => _selectTab(t.id),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 10),
                  decoration: BoxDecoration(
                    color: active
                        ? CinemaColors.mintGlow.withValues(alpha: 0.13)
                        : Colors.transparent,
                    borderRadius: BorderRadius.circular(11),
                    border: Border.all(
                      color: active
                          ? CinemaColors.mintGlow.withValues(alpha: 0.42)
                          : Colors.transparent,
                    ),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        t.icon,
                        size: 18.5,
                        color: active ? CinemaColors.mintGlow : CinemaColors.muted,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              t.label,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: active ? CinemaColors.text : CinemaColors.muted,
                                fontSize: 13,
                                fontWeight: active ? FontWeight.w800 : FontWeight.w600,
                              ),
                            ),
                            Text(
                              t.desktopSubtitle,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: active
                                    ? CinemaColors.mint.withValues(alpha: 0.9)
                                    : CinemaColors.faint,
                                fontSize: 10.5,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          }),
          if (_isAdmin) ...[
            const SizedBox(height: 8),
            const Divider(height: 1, color: CinemaColors.border),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              child: InkWell(
                key: const ValueKey('nav-rail-admin'),
                borderRadius: BorderRadius.circular(10),
                onTap: () => _selectTab('admin'),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 9),
                  decoration: BoxDecoration(
                    color: _tab == 'admin'
                        ? CinemaColors.lilac.withValues(alpha: 0.16)
                        : Colors.transparent,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.admin_panel_settings_outlined,
                          size: 17, color: CinemaColors.lilac),
                      const SizedBox(width: 8),
                      Text(
                        context.tr('管理员看板', 'Admin Console'),
                        style: const TextStyle(
                          color: CinemaColors.lilac,
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
          const Spacer(),
          // Live 3-Line Market Pulse Strip (Replaces wasted empty sidebar void!)
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
            child: Container(
              padding: const EdgeInsets.all(11),
              decoration: BoxDecoration(
                color: CinemaColors.surface1,
                borderRadius: BorderRadius.circular(11),
                border: Border.all(color: CinemaColors.border),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Container(
                        width: 6,
                        height: 6,
                        decoration: const BoxDecoration(
                          color: CinemaColors.mintGlow,
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: 6),
                      Text(
                        context.tr('实时市场脉搏', 'LIVE PULSE'),
                        style: const TextStyle(
                          color: CinemaColors.muted,
                          fontSize: 10,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 0.5,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  _sidebarPulseLine(
                    'VIX',
                    vix != null ? number(vix).toStringAsFixed(1) : '—',
                    vix != null && number(vix) >= 25
                        ? CinemaColors.coral
                        : CinemaColors.sky,
                  ),
                  const SizedBox(height: 4),
                  _sidebarPulseLine(
                    '10Y TIPS',
                    tips != null ? '${number(tips).toStringAsFixed(2)}%' : '—',
                    CinemaColors.amber,
                  ),
                  const SizedBox(height: 4),
                  _sidebarPulseLine(
                    context.tr('NDX 净回购', 'NDX NetBB'),
                    netBb != null ? '${number(netBb).toStringAsFixed(2)}%' : '—',
                    CinemaColors.mintGlow,
                  ),
                  const SizedBox(height: 8),
                  const Divider(height: 1, color: CinemaColors.border),
                  const SizedBox(height: 7),
                  InkWell(
                    key: const ValueKey('sidebar-mcp-link'),
                    borderRadius: BorderRadius.circular(7),
                    onTap: () => _openMcpConnector(),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 2),
                      child: Row(
                        children: [
                          const Icon(
                            Icons.hub_outlined,
                            size: 13,
                            color: CinemaColors.mintGlow,
                          ),
                          const SizedBox(width: 5),
                          Expanded(
                            child: Text(
                              context.tr(
                                '接入 Claude / MCP →',
                                'Connect Claude / MCP →',
                              ),
                              style: const TextStyle(
                                color: CinemaColors.mintGlow,
                                fontSize: 10.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _sidebarPulseLine(String label, String val, Color tint) => Row(
    mainAxisAlignment: MainAxisAlignment.spaceBetween,
    children: [
      Text(label, style: const TextStyle(color: CinemaColors.faint, fontSize: 11)),
      Text(
        val,
        style: TextStyle(
          color: tint,
          fontSize: 11.5,
          fontWeight: FontWeight.w800,
          fontFeatures: const [FontFeature.tabularFigures()],
        ),
      ),
    ],
  );

  Widget _buildTopUtilityBar(
    BuildContext context, {
    required bool desktop,
    required bool compact,
  }) {
    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: compact ? 14 : 18,
        vertical: compact ? 10 : 9,
      ),
      decoration: BoxDecoration(
        color: desktop ? const Color(0xE8080D14) : CinemaColors.bgDeep,
        border: desktop
            ? const Border(bottom: BorderSide(color: CinemaColors.border))
            : null,
      ),
      child: Row(
        children: [
          if (!desktop) ...[
            Container(
              width: 24,
              height: 24,
              padding: const EdgeInsets.all(2.5),
              decoration: BoxDecoration(
                color: CinemaColors.surface1,
                borderRadius: BorderRadius.circular(7),
                border: Border.all(color: Colors.white.withValues(alpha: 0.1)),
              ),
              child: Image.asset(
                thesisForgeMarkAsset,
                fit: BoxFit.contain,
                semanticLabel: context.tr('ThesisForge 品牌标识', 'ThesisForge logo'),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                'ThesisForge',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: CinemaColors.text,
                  fontSize: 15.5,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.4,
                ),
              ),
            ),
          ] else ...[
            InkWell(
              key: const ValueKey('topbar-ticker-search'),
              borderRadius: BorderRadius.circular(9),
              onTap: () => _openStockSheet(''),
              child: Container(
                width: 320,
                height: 32,
                padding: const EdgeInsets.symmetric(horizontal: 11),
                decoration: BoxDecoration(
                  color: CinemaColors.surface1,
                  borderRadius: BorderRadius.circular(9),
                  border: Border.all(color: CinemaColors.border),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.search_rounded, size: 15, color: CinemaColors.mintGlow),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        context.tr(
                          '搜任意美股动态财报、股息与 13F 机构…',
                          'Search US financials, dividends & 13F…',
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(color: CinemaColors.faint, fontSize: 12),
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.06),
                        borderRadius: BorderRadius.circular(5),
                      ),
                      child: const Text(
                        '⌘K',
                        style: TextStyle(color: CinemaColors.muted, fontSize: 10.5),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 8),
            InkWell(
              key: const ValueKey('topbar-ai-mcp-btn'),
              borderRadius: BorderRadius.circular(9),
              onTap: () => _openMcpConnector(),
              child: Container(
                height: 32,
                padding: const EdgeInsets.symmetric(horizontal: 11),
                decoration: BoxDecoration(
                  color: CinemaColors.mintGlow.withValues(alpha: 0.11),
                  borderRadius: BorderRadius.circular(9),
                  border: Border.all(
                    color: CinemaColors.mintGlow.withValues(alpha: 0.42),
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.hub_outlined,
                      size: 14,
                      color: CinemaColors.mintGlow,
                    ),
                    const SizedBox(width: 6),
                    Text(
                      context.tr('接入 AI / MCP', 'Connect AI'),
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
            const Spacer(),
          ],
          if (!desktop)
            InkWell(
              key: const ValueKey('mobile-ticker-search'),
              borderRadius: BorderRadius.circular(999),
              onTap: () => _openStockSheet(''),
              child: const SizedBox(
                width: 32,
                height: 32,
                child: Icon(Icons.search_rounded, size: 19, color: CinemaColors.text),
              ),
            ),
          if (!desktop) const SizedBox(width: 2),
          if (!desktop)
            Tooltip(
              message: context.tr('接入 Claude / MCP', 'Connect AI / MCP'),
              child: InkWell(
                key: const ValueKey('mobile-ai-mcp-btn'),
                borderRadius: BorderRadius.circular(999),
                onTap: () => _openMcpConnector(),
                child: const SizedBox(
                  width: 32,
                  height: 32,
                  child: Icon(
                    Icons.auto_awesome_rounded,
                    size: 18,
                    color: CinemaColors.mintGlow,
                  ),
                ),
              ),
            ),
          if (!desktop) const SizedBox(width: 4),
          CurrencySegment(
            currency: widget.currency,
            onCurrency: widget.onCurrency,
          ),
          const SizedBox(width: 4),
          if (compact)
            InkWell(
              key: const ValueKey('mobile-lang-toggle'),
              borderRadius: BorderRadius.circular(8),
              onTap: () => widget.onLanguage(
                widget.language == AppLanguage.zh ? AppLanguage.en : AppLanguage.zh,
              ),
              child: Container(
                height: 28,
                alignment: Alignment.center,
                padding: const EdgeInsets.symmetric(horizontal: 7),
                decoration: BoxDecoration(
                  color: const Color(0xFF131B26),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  widget.language == AppLanguage.zh ? 'EN' : '中',
                  style: const TextStyle(
                    color: CinemaColors.muted,
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            )
          else
            LanguageSegment(
              language: widget.language,
              onLanguage: widget.onLanguage,
              palette: Palette(false),
            ),
          const SizedBox(width: 4),
          if (!desktop && _isAdmin) ...[
            InkWell(
              key: const ValueKey('mobile-admin-btn'),
              borderRadius: BorderRadius.circular(999),
              onTap: () => _selectTab('admin'),
              child: Container(
                width: 28,
                height: 28,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: _tab == 'admin'
                      ? CinemaColors.amber.withValues(alpha: 0.22)
                      : const Color(0xFF131B26),
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  Icons.shield_outlined,
                  size: 14.5,
                  color: _tab == 'admin' ? CinemaColors.amber : CinemaColors.muted,
                ),
              ),
            ),
            const SizedBox(width: 4),
          ],
          if (!widget.isAuthenticated)
            FilledButton.tonal(
              key: const ValueKey('topbar-login-btn'),
              style: FilledButton.styleFrom(
                backgroundColor: CinemaColors.mintGlow.withValues(alpha: 0.16),
                foregroundColor: CinemaColors.mintGlow,
                padding: EdgeInsets.symmetric(horizontal: compact ? 10 : 13),
                minimumSize: const Size(0, 28),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(999)),
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
              onPressed: widget.onRequestLogin,
              child: Text(
                context.tr('登录', 'Sign In'),
                style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800),
              ),
            )
          else
            InkWell(
              key: const ValueKey('topbar-account-pill'),
              borderRadius: BorderRadius.circular(999),
              onTap: widget.onUpdateDisplayName != null
                  ? () => _openDisplayNameDialog(context)
                  : () => _selectTab('wealth'),
              child: Container(
                height: 28,
                width: compact ? 28 : null,
                padding: EdgeInsets.symmetric(horizontal: compact ? 0 : 10),
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: CinemaColors.mintGlow.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(color: CinemaColors.mintGlow.withValues(alpha: 0.4)),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (compact)
                      Text(
                        widget.userName.isNotEmpty
                            ? widget.userName.substring(0, 1).toUpperCase()
                            : 'U',
                        style: const TextStyle(
                          color: CinemaColors.mintGlow,
                          fontSize: 11.5,
                          fontWeight: FontWeight.w900,
                        ),
                      )
                    else ...[
                      const Icon(Icons.person_outline_rounded,
                          size: 14, color: CinemaColors.mintGlow),
                      const SizedBox(width: 5),
                      Text(
                        widget.userName.length > 14
                            ? '${widget.userName.substring(0, 14)}…'
                            : widget.userName,
                        style: const TextStyle(
                          color: CinemaColors.text,
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }

  Future<void> _openDisplayNameDialog(BuildContext context) async {
    final updater = widget.onUpdateDisplayName;
    if (updater == null) return;
    final ctrl = TextEditingController(text: widget.userName);
    String? errText;
    bool saving = false;
    await showDialog<void>(
      context: context,
      builder: (dialogCtx) => StatefulBuilder(
        builder: (ctx, setDlgState) => AlertDialog(
          backgroundColor: CinemaColors.surface1,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
            side: const BorderSide(color: CinemaColors.borderBright),
          ),
          title: Text(
            context.tr('修改显示昵称', 'Edit Display Name'),
            style: const TextStyle(
              color: CinemaColors.text,
              fontSize: 15,
              fontWeight: FontWeight.w800,
            ),
          ),
          content: SizedBox(
            width: 320,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  widget.userEmail,
                  style: const TextStyle(color: CinemaColors.muted, fontSize: 11.5),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: ctrl,
                  maxLength: 40,
                  autofocus: true,
                  style: const TextStyle(color: CinemaColors.text, fontSize: 13.5),
                  decoration: InputDecoration(
                    hintText: context.tr('输入新的显示昵称', 'Enter display name'),
                    hintStyle: const TextStyle(color: CinemaColors.muted, fontSize: 12.5),
                    filled: true,
                    fillColor: CinemaColors.canvas,
                    counterText: '',
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                      borderSide: const BorderSide(color: CinemaColors.borderBright),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                      borderSide: const BorderSide(color: CinemaColors.borderBright),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                      borderSide: const BorderSide(color: CinemaColors.mintGlow),
                    ),
                  ),
                ),
                if (errText != null) ...[
                  const SizedBox(height: 6),
                  Text(
                    errText!,
                    style: const TextStyle(color: CinemaColors.coral, fontSize: 11.5),
                  ),
                ],
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: saving ? null : () => Navigator.of(dialogCtx).pop(),
              child: Text(context.tr('取消', 'Cancel')),
            ),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: CinemaColors.mintGlow,
                foregroundColor: const Color(0xFF041410),
              ),
              onPressed: saving
                  ? null
                  : () async {
                      setDlgState(() {
                        saving = true;
                        errText = null;
                      });
                      final err = await updater(ctrl.text);
                      if (!dialogCtx.mounted) return;
                      if (err != null) {
                        setDlgState(() {
                          saving = false;
                          errText = err;
                        });
                      } else {
                        Navigator.of(dialogCtx).pop();
                      }
                    },
              child: Text(saving ? context.tr('保存中…', 'Saving…') : context.tr('保存', 'Save')),
            ),
          ],
        ),
      ),
    );
    ctrl.dispose();
  }

  /// Snowball-style floating frosted-glass capsule bottom dock for Mobile.
  Widget _buildMobileBottomNav(BuildContext context, List<_NavTabSpec> tabs) {
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 0, 14, 10),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(999),
          child: BackdropFilter(
            filter: ui.ImageFilter.blur(sigmaX: 22, sigmaY: 22),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 5),
              decoration: BoxDecoration(
                color: const Color(0xDC111722),
                borderRadius: BorderRadius.circular(999),
                border: Border.all(
                  color: Colors.white.withValues(alpha: 0.13),
                  width: 0.9,
                ),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.45),
                    blurRadius: 22,
                    offset: const Offset(0, 8),
                  ),
                ],
              ),
              child: Row(
                children: tabs.map((t) {
                  final active = _tab == t.id;
                  return Expanded(
                    child: InkWell(
                      key: ValueKey('nav-mobile-${t.id}'),
                      borderRadius: BorderRadius.circular(999),
                      onTap: () => _selectTab(t.id),
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 170),
                        curve: Curves.easeOutCubic,
                        padding: const EdgeInsets.symmetric(vertical: 6),
                        decoration: BoxDecoration(
                          color: active
                              ? Colors.white.withValues(alpha: 0.11)
                              : Colors.transparent,
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              t.icon,
                              size: 20,
                              color: active ? CinemaColors.sky : CinemaColors.muted,
                            ),
                            const SizedBox(height: 2),
                            Text(
                              t.label,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: active ? CinemaColors.sky : CinemaColors.muted,
                                fontSize: 10.5,
                                fontWeight: active ? FontWeight.w800 : FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  );
                }).toList(),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _wrapTabScroll(String tabId, Widget child, bool compact) {
    return SingleChildScrollView(
      controller: _tabScrollCtrls[tabId],
      padding: EdgeInsets.fromLTRB(
        compact ? 14 : 20,
        compact ? 6 : 16,
        compact ? 14 : 20,
        compact ? 94 : 24,
      ),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1320),
          child: child,
        ),
      ),
    );
  }

  Widget _buildScrollableBody(
    BuildContext context,
    Palette palette, {
    required bool compact,
  }) {
    final tabOrder = <String>['wealth', 'plan', 'pulse', 'smart_money', 'admin'];
    final activeIndex = switch (_tab) {
      'wealth' => 0,
      'plan' => 1,
      'pulse' => 2,
      'smart_money' => 3,
      'admin' => _isAdmin ? 4 : 0,
      _ => 2,
    };
    _mountedTabs.add(tabOrder[activeIndex]);

    Widget buildSlot(String id) {
      if (!_mountedTabs.contains(id)) return const SizedBox.shrink();
      final Widget page = switch (id) {
        'wealth' => InvestmentPortfolioCinemaPage(
          key: ValueKey('wealth-tab-${widget.isAuthenticated}-${widget.userEmail}'),
          api: widget.api,
          palette: palette,
          asOf: _asOf,
          isAuthenticated: widget.isAuthenticated,
          userEmail: widget.userEmail,
          onRequestLogin: widget.onRequestLogin,
          onLogout: widget.onLogout,
          onOpenTickerSnapshot: (sym) => _openStockSheet(sym),
          onJumpToFireTab: () => _selectTab('plan'),
          onJumpToPulseTab: () => _selectTab('pulse'),
          onJumpToSmartMoneyTab: () => _selectTab('smart_money'),
          onOpenMcpConnector: () => _openMcpConnector(
            initialTab: widget.isAuthenticated ? 'private_key' : 'claude',
          ),
          onLanguage: widget.onLanguage,
          onSwitchAccount: widget.onSwitchAccount,
          onUpdatePassword: widget.onUpdatePassword,
          onCreatePairCode: widget.onCreatePairCode,
          onExploreGuru: (gid) {
            setState(() => _smartMoneyInitialGuruId = gid);
            _selectTab('smart_money', smartSub: 'gurus');
          },
          prefillTargetNavUsd: _syncedGoalNavUsd,
          prefillRetireAge: _syncedGoalRetireAge,
          syncedPlan: _syncedPlan,
          refreshRevision: _wealthRefreshRevision,
          onGoalsSaved: () {
            setState(() => _planRefreshRevision++);
          },
        ),
        'plan' => InvestmentFireLifecyclePage(
          key: const ValueKey('plan-tab'),
          api: widget.api,
          isAuthenticated: widget.isAuthenticated,
          onRequestLogin: widget.onRequestLogin,
          initialCapitalUsd: _urlPlanCapUsd,
          initialSpendUsd: _urlPlanSpendUsd,
          initialTaxMode: _urlPlanTaxMode,
          initialFlexBear: _urlPlanFlexBear,
          refreshRevision: _planRefreshRevision,
          onPlanSaved: (planMap) {
            setState(() {
              _syncedGoalNavUsd = nullableNumber(planMap['targetCapitalUsd']);
              _syncedGoalRetireAge = nullableNumber(planMap['retireAge'])?.round();
              _syncedPlan = {
                ...planMap,
                'silent': true,
                'revision': DateTime.now().millisecondsSinceEpoch,
              };
              _wealthRefreshRevision++;
            });
          },
          onSyncGoalToWealth: (targetCapitalUsd, annualSpendUsd, retireAge) {
            setState(() {
              _syncedGoalNavUsd = targetCapitalUsd;
              _syncedGoalRetireAge = retireAge;
              _syncedPlan = {
                ...?_syncedPlan,
                'targetCapitalUsd': targetCapitalUsd,
                'annualSpendUsd': annualSpendUsd,
                'retireAge': retireAge,
                'silent': false,
                'revision': DateTime.now().millisecondsSinceEpoch,
              };
              _wealthRefreshRevision++;
            });
            _selectTab('wealth');
          },
          onSyncPlanToWealth: (planMap) {
            setState(() {
              _syncedGoalNavUsd = nullableNumber(planMap['targetCapitalUsd']);
              _syncedGoalRetireAge = nullableNumber(planMap['retireAge'])?.round();
              _syncedPlan = {
                ...planMap,
                'silent': false,
                'revision': DateTime.now().millisecondsSinceEpoch,
              };
              _wealthRefreshRevision++;
            });
            _selectTab('wealth');
          },
        ),
        'smart_money' => InvestmentSmartMoneyCinemaPage(
          key: const ValueKey('smart-money-tab'),
          api: widget.api,
          asOf: _asOf,
          isAuthenticated: widget.isAuthenticated,
          initialSubTab: _smartMoneyInitialSubTab,
          initialGuruId: _smartMoneyInitialGuruId,
          onOpenStockResearch: _openStockSheet,
          onOpenPortfolioOrLogin: () {
            if (widget.isAuthenticated) {
              _selectTab('wealth');
            } else {
              widget.onRequestLogin();
            }
          },
        ),
        'admin' => _isAdmin
            ? _RetentionAdminBoard(api: widget.api, palette: palette)
            : const SizedBox.shrink(),
        _ => InvestmentRadarHomePage(
          key: const ValueKey('pulse-tab'),
          api: widget.api,
          palette: palette,
          asOf: _asOf,
          isAuthenticated: widget.isAuthenticated,
          initialEngine: _radarInitialEngine,
          onOpenTickerSnapshot: (sym) => _openStockSheet(sym),
          onJumpToFireTab: () => _selectTab('plan'),
          onOpenPortfolioOrLogin: () {
            if (widget.isAuthenticated) {
              _selectTab('wealth');
            } else {
              widget.onRequestLogin();
            }
          },
          crisisSelection: _crisisSelection,
          ctaSelection: _ctaSelection,
          onCrisisSelection: (sel) => _crisisSelection = sel,
          onCtaSelection: (sel) => _ctaSelection = sel,
        ),
      };
      return _wrapTabScroll(id, page, compact);
    }

    return IndexedStack(
      index: activeIndex,
      children: tabOrder.map(buildSlot).toList(),
    );
  }
}

class _NavTabSpec {
  const _NavTabSpec({
    required this.id,
    required this.icon,
    required this.label,
    required this.desktopSubtitle,
  });

  final String id;
  final IconData icon;
  final String label;
  final String desktopSubtitle;
}

/// Admin-Only Console (Preserves Multi-User Portfolio Viewer & Login Audit 100%):
class _RetentionAdminBoard extends StatefulWidget {
  const _RetentionAdminBoard({required this.api, required this.palette});
  final ApiClient api;
  final Palette palette;

  @override
  State<_RetentionAdminBoard> createState() => _RetentionAdminBoardState();
}

class _RetentionAdminBoardState extends State<_RetentionAdminBoard> {
  Map<String, dynamic>? _retention;
  Map<String, dynamic>? _entitlements;
  Map<String, dynamic>? _portfolioUsers;
  String? _portfolioUsersError;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    try {
      String? usersErr;
      final res = await Future.wait([
        widget.api
            .getJson('/api/admin/retention-summary')
            .catchError((_) => <String, dynamic>{}),
        widget.api
            .getJson('/api/admin/entitlements')
            .catchError((_) => <String, dynamic>{}),
        widget.api.getJson('/api/admin/portfolio-users').catchError((Object err) {
          usersErr = err.toString();
          return <String, dynamic>{};
        }),
      ]);
      if (!mounted) return;
      setState(() {
        _retention = res[0];
        _entitlements = res[1];
        _portfolioUsers = res[2].isNotEmpty ? res[2] : null;
        _portfolioUsersError = usersErr;
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _loading = false);
    }
  }

  Future<void> _refreshPortfolioUsers() async {
    try {
      final data = await widget.api.getJson('/api/admin/portfolio-users');
      if (!mounted) return;
      setState(() {
        _portfolioUsers = data;
        _portfolioUsersError = null;
      });
    } catch (err) {
      if (!mounted) return;
      setState(() => _portfolioUsersError = err.toString());
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(32),
          child: CircularProgressIndicator(color: CinemaColors.mintGlow),
        ),
      );
    }
    final r = _retention ?? const {};
    final e = _entitlements ?? const {};
    final ret = asMap(r['retention']);
    final readiness = asMap(r['monetizationReadiness']);
    final tierCounts = asMap(e['tierCounts']);
    final digestSub = asMap(r['digestSubscribers']);
    final mcpTel = asMap(r['mcpTelemetry']);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        CinemaGlassCard(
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
                      '创始人留存、邮件订阅与收费就绪看板 (Zero-PII)',
                      'Founder Retention, Digest Subscribers & Monetization',
                    ),
                    style: const TextStyle(
                      color: CinemaColors.text,
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  CinemaStatusBeacon(
                    label: 'Mode: ${text(e['billingEnforcementMode'], 'free_open')}',
                    color: CinemaColors.mintGlow,
                    compact: true,
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  SizedBox(
                    width: 170,
                    child: CinemaKpiPill(
                      label: 'DAU / WAU / MAU',
                      value: '${r['dau'] ?? 0} / ${r['wau'] ?? 0} / ${r['mau'] ?? 0}',
                      accent: CinemaColors.mintGlow,
                    ),
                  ),
                  SizedBox(
                    width: 170,
                    child: CinemaKpiPill(
                      label: 'D1 / D7 / D30',
                      value:
                          '${asMap(ret['d1'])['pct'] ?? 0}% / ${asMap(ret['d7'])['pct'] ?? 0}% / ${asMap(ret['d30'])['pct'] ?? 0}%',
                      accent: CinemaColors.sky,
                    ),
                  ),
                  SizedBox(
                    width: 170,
                    child: CinemaKpiPill(
                      label: context.tr('免登录邮件订阅', 'Email Subscribers'),
                      value: '${digestSub['activeCount'] ?? 0}',
                      subtext: context.tr(
                        '近 7 日新增 ${digestSub['newLast7d'] ?? 0}',
                        '+${digestSub['newLast7d'] ?? 0} in 7d',
                      ),
                      accent: CinemaColors.mintGlow,
                    ),
                  ),
                  SizedBox(
                    width: 170,
                    child: CinemaKpiPill(
                      label: context.tr('PQL (高黏性)', 'PQL (High-Habit)'),
                      value: '${r['pqlCount'] ?? 0} / ${readiness['targetPql'] ?? 200}',
                      accent: CinemaColors.amber,
                    ),
                  ),
                  SizedBox(
                    width: 170,
                    child: CinemaKpiPill(
                      label: context.tr('早期会员', 'Early Members'),
                      value: '${tierCounts['founding_member'] ?? 0}',
                      accent: CinemaColors.lilac,
                    ),
                  ),
                  SizedBox(
                    width: 170,
                    child: CinemaKpiPill(
                      label: context.tr('MCP 调用 (7D / 累计)', 'MCP Calls (7d / All)'),
                      value: '${mcpTel['callsLast7d'] ?? 0} / ${mcpTel['totalCalls'] ?? 0}',
                      subtext: context.tr(
                        '喂给 AI ${mcpTel['copyForClaude30d'] ?? 0} 次',
                        '${mcpTel['copyForClaude30d'] ?? 0} Claude handoffs',
                      ),
                      accent: CinemaColors.mintGlow,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        if (_portfolioUsers != null)
          AdminPortfolioDashboard(
            data: _portfolioUsers!,
            api: widget.api,
            palette: widget.palette,
            onRefresh: _refreshPortfolioUsers,
          )
        else
          CinemaGlassCard(
            child: Row(
              children: [
                const Icon(Icons.warning_amber_rounded, color: CinemaColors.amber),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    _portfolioUsersError ??
                        context.tr(
                          '暂时无法拉取用户组合目录，请重试。',
                          'Unable to load user portfolio directory right now.',
                        ),
                    style: const TextStyle(color: CinemaColors.muted, fontSize: 12.5),
                  ),
                ),
                TextButton(
                  onPressed: _refreshPortfolioUsers,
                  child: Text(context.tr('重试', 'Retry')),
                ),
              ],
            ),
          ),
        const SizedBox(height: 16),
        AdminLoginActivityPanel(
          api: widget.api,
          palette: widget.palette,
        ),
      ],
    );
  }
}
