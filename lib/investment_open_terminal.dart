part of 'main.dart';

/// Unified 4-Tab Dark-Obsidian Cinema KV Open Terminal Shell (2026-Q4 Relaunch).
///
/// Desktop (`>= 1100px`) & Mobile (`< 640px`) 100% Feature Parity:
///  - Tab 1 (`radar` / `/`): Home & All-Weather Risk Radar (Free, Zero-Login)
///  - Tab 2 (`fire` / `/?view=fire`): FIRE 45Y Survival + V5 Lifecycle (Free, Zero-Login)
///  - Tab 3 (`copycat` / `/?view=copycat`): Copycat Playbook & 13F Flows (Free, Zero-Login)
///  - Tab 4 (`portfolio` / `/?view=portfolio`): My Portfolio (Demo if logged out, Cloud OS if signed in)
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
  final Future<String?> Function(String newPassword)? onUpdatePassword;
  final Future<Map<String, dynamic>> Function()? onCreatePairCode;

  @override
  State<OpenTerminalShell> createState() => _OpenTerminalShellState();
}

class _OpenTerminalShellState extends State<OpenTerminalShell> {
  static const String _ownerAdminEmail = 'luyudong1136@gmail.com';

  final ScrollController _scrollCtrl = ScrollController();
  late String _tab;
  late String _radarInitialEngine;
  late String _copycatInitialSubTab;
  Map<String, dynamic> _crisisSelection = const {};
  Map<String, dynamic> _ctaSelection = const {};
  Map<String, dynamic> _copycatSelection = const {};
  late final String _asOf = DateTime.now().toIso8601String().substring(0, 10);

  bool get _isAdmin =>
      widget.isAuthenticated &&
      widget.userEmail.trim().toLowerCase() == _ownerAdminEmail;

  @override
  void initState() {
    super.initState();
    _syncFromUri(widget.routeUri, initial: true);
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
    _scrollCtrl.dispose();
    super.dispose();
  }

  void _syncFromUri(Uri uri, {required bool initial}) {
    final q = Map<String, String>.from(readBrowserQuery())
      ..addAll(uri.queryParameters);
    final view = (q['view'] ?? q['mode'] ?? '').trim().toLowerCase();
    final discoverTab = (q['discoverTab'] ?? '').trim().toLowerCase();
    final candidate = (q['candidate'] ?? '').trim().toUpperCase();

    var nextTab = 'radar';
    var nextEngine = 'crisis';
    var nextCopycat = 'copycat';

    if (view == 'fire' || view == 'lifecycle') {
      nextTab = 'fire';
    } else if (view == 'copycat' || view == '13f' || view == 'gurus' || view == 'guru') {
      nextTab = 'copycat';
      nextCopycat = view == '13f' ? '13f' : 'copycat';
    } else if (view == 'portfolio' ||
        view == 'book' ||
        view == 'holdings' ||
        view == 'income' ||
        view == 'accounts') {
      nextTab = 'portfolio';
    } else if (view == 'admin' && _isAdmin) {
      nextTab = 'admin';
    } else if (discoverTab == 'copycat' ||
        discoverTab == 'gurus' ||
        discoverTab == 'managers') {
      nextTab = 'copycat';
      nextCopycat = discoverTab == 'gurus' ? '13f' : 'copycat';
    } else if (discoverTab == 'cta_radar') {
      nextTab = 'radar';
      nextEngine = 'cta';
    } else if (discoverTab == 'dbmf_kmlm' || discoverTab == 'dbmf') {
      nextTab = 'radar';
      nextEngine = 'dbmf';
    } else {
      nextTab = 'radar';
      nextEngine = 'crisis';
    }

    if (initial) {
      _tab = nextTab;
      _radarInitialEngine = nextEngine;
      _copycatInitialSubTab = nextCopycat;
      if (q['co_window'] != null || q['co_win'] != null) {
        _crisisSelection = {'window': q['co_window'] ?? q['co_win']};
      }
      if (candidate.isNotEmpty) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) {
            showCinemaTickerSnapshotDrawer(
              context,
              api: widget.api,
              initialSymbol: candidate,
            );
          }
        });
      }
    } else {
      setState(() {
        _tab = nextTab;
        _radarInitialEngine = nextEngine;
        _copycatInitialSubTab = nextCopycat;
      });
    }
  }

  void _selectTab(String nextTab, {String? radarEngine, String? copycatSub}) {
    setState(() {
      _tab = nextTab;
      if (radarEngine != null) _radarInitialEngine = radarEngine;
      if (copycatSub != null) _copycatInitialSubTab = copycatSub;
    });
    replaceBrowserQuery(
      {
        'view': nextTab == 'radar' ? null : nextTab,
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
    if (_scrollCtrl.hasClients) {
      _scrollCtrl.animateTo(
        0,
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOutCubic,
      );
    }
  }

  List<_NavTabSpec> _tabs(BuildContext context) => [
        _NavTabSpec(
          id: 'radar',
          icon: Icons.radar_rounded,
          label: context.tr('全天候雷达', 'Radar'),
          desktopTitle: context.tr('首页 & 风控雷达', 'Risk Radar'),
          desktopSubtitle: context.tr('危机 · CTA · 宏观质量', 'Crisis · CTA · Macro'),
        ),
        _NavTabSpec(
          id: 'fire',
          icon: Icons.local_fire_department_outlined,
          label: context.tr('退休压测', 'FIRE & V5'),
          desktopTitle: context.tr('退休与生命周期', 'FIRE & V5'),
          desktopSubtitle: context.tr('45 年热力图 · V5 入金', '45Y Matrix · V5 Plan'),
        ),
        _NavTabSpec(
          id: 'copycat',
          icon: Icons.auto_awesome_outlined,
          label: context.tr('大师 13F', 'Gurus 13F'),
          desktopTitle: context.tr('大师作业 & 13F', 'Gurus & 13F'),
          desktopSubtitle: context.tr('80/20 作业 · 机构共识', '80/20 · Consensus'),
        ),
        _NavTabSpec(
          id: 'portfolio',
          icon: Icons.account_balance_wallet_outlined,
          label: context.tr('我的资产', 'Portfolio'),
          desktopTitle: context.tr('我的资产', 'My Portfolio'),
          desktopSubtitle: context.tr('净值 · 入金柱 · 目标线', 'NAV · Deposits · Goals'),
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
            showCinemaTickerSnapshotDrawer(context, api: widget.api),
        const SingleActivator(LogicalKeyboardKey.keyK, control: true): () =>
            showCinemaTickerSnapshotDrawer(context, api: widget.api),
      },
      child: Focus(
        autofocus: true,
        child: Scaffold(
          backgroundColor: CinemaColors.bgDeep,
          body: CinemaStageBackground(
            child: SafeArea(
              bottom: !desktop,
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
                  : Column(
                      children: [
                        _buildTopUtilityBar(context, desktop: false, compact: compact),
                        Expanded(child: _buildScrollableBody(context, palette, compact: compact)),
                      ],
                    ),
            ),
          ),
          bottomNavigationBar: desktop ? null : _buildMobileBottomNav(context, tabs),
        ),
      ),
    );
  }

  Widget _buildDesktopRail(BuildContext context, List<_NavTabSpec> tabs) {
    return Container(
      width: 224,
      decoration: const BoxDecoration(
        color: Color(0xE8080D14),
        border: Border(right: BorderSide(color: CinemaColors.border)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 18, 16, 14),
            child: Row(
              children: [
                Container(
                  width: 34,
                  height: 34,
                  padding: const EdgeInsets.all(4),
                  decoration: BoxDecoration(
                    color: CinemaColors.bgDeep,
                    borderRadius: BorderRadius.circular(9),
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
                          fontSize: 15.5,
                          fontWeight: FontWeight.w800,
                          letterSpacing: -0.3,
                        ),
                      ),
                      Text(
                        context.tr('免费开放投研终端', 'OPEN RISK TERMINAL'),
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
                borderRadius: BorderRadius.circular(12),
                onTap: () => _selectTab(t.id),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
                  decoration: BoxDecoration(
                    color: active
                        ? CinemaColors.mint.withValues(alpha: 0.14)
                        : Colors.transparent,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: active
                          ? CinemaColors.mint.withValues(alpha: 0.45)
                          : Colors.transparent,
                    ),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        t.icon,
                        size: 19,
                        color: active ? CinemaColors.mintGlow : CinemaColors.muted,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              t.desktopTitle,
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
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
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
                        context.tr('运营与留存看板', 'Retention Admin'),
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
          Padding(
            padding: const EdgeInsets.all(12),
            child: Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: CinemaColors.glassSubtle,
                borderRadius: BorderRadius.circular(11),
                border: Border.all(color: CinemaColors.border),
              ),
              child: Text(
                context.tr(
                  '● 100% 免费免登录开放\n登录仅用于记忆个人参数与资产目标',
                  '● 100% Free Open Terminal\nSign in only to save personal portfolio & goals',
                ),
                style: const TextStyle(
                  color: CinemaColors.faint,
                  fontSize: 10.5,
                  height: 1.45,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTopUtilityBar(
    BuildContext context, {
    required bool desktop,
    required bool compact,
  }) {
    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: compact ? 12 : 18,
        vertical: 10,
      ),
      decoration: const BoxDecoration(
        color: Color(0xDC080D14),
        border: Border(bottom: BorderSide(color: CinemaColors.border)),
      ),
      child: Row(
        children: [
          if (!desktop) ...[
            Container(
              width: 26,
              height: 26,
              padding: const EdgeInsets.all(3),
              decoration: BoxDecoration(
                color: CinemaColors.bgDeep,
                borderRadius: BorderRadius.circular(7),
                border: Border.all(color: CinemaColors.borderBright),
              ),
              child: Image.asset(
                thesisForgeMarkAsset,
                fit: BoxFit.contain,
                semanticLabel: context.tr('ThesisForge 品牌标识', 'ThesisForge logo'),
              ),
            ),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                'ThesisForge',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: CinemaColors.text,
                  fontSize: compact ? 13.5 : 14.5,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.3,
                ),
              ),
            ),
            const SizedBox(width: 6),
          ] else ...[
            InkWell(
              key: const ValueKey('topbar-ticker-search'),
              borderRadius: BorderRadius.circular(10),
              onTap: () => showCinemaTickerSnapshotDrawer(context, api: widget.api),
              child: Container(
                width: 290,
                padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
                decoration: BoxDecoration(
                  color: CinemaColors.glassSubtle,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: CinemaColors.border),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.search_rounded, size: 15, color: CinemaColors.muted),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        context.tr('搜美股快照与 13F 背书…', 'Quick ticker & 13F lookup…'),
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
            const Spacer(),
          ],
          if (!desktop)
            InkWell(
              key: const ValueKey('mobile-ticker-search'),
              borderRadius: BorderRadius.circular(8),
              onTap: () => showCinemaTickerSnapshotDrawer(context, api: widget.api),
              child: Container(
                width: 30,
                height: 30,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: CinemaColors.glassSubtle,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: CinemaColors.border),
                ),
                child: const Icon(Icons.search_rounded, size: 16, color: CinemaColors.muted),
              ),
            ),
          if (!desktop) const SizedBox(width: 5),
          CurrencySegment(
            currency: widget.currency,
            onCurrency: widget.onCurrency,
          ),
          const SizedBox(width: 5),
          if (compact)
            InkWell(
              key: const ValueKey('mobile-lang-toggle'),
              borderRadius: BorderRadius.circular(8),
              onTap: () => widget.onLanguage(
                widget.language == AppLanguage.zh ? AppLanguage.en : AppLanguage.zh,
              ),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
                decoration: BoxDecoration(
                  color: CinemaColors.glassSubtle,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: CinemaColors.border),
                ),
                child: Text(
                  widget.language == AppLanguage.zh ? 'EN' : '中文',
                  style: const TextStyle(
                    color: CinemaColors.text,
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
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
          const SizedBox(width: 6),
          if (!desktop && _isAdmin) ...[
            InkWell(
              key: const ValueKey('mobile-admin-btn'),
              borderRadius: BorderRadius.circular(8),
              onTap: () => _selectTab('admin'),
              child: Container(
                width: 30,
                height: 30,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: _tab == 'admin'
                      ? CinemaColors.amber.withValues(alpha: 0.22)
                      : CinemaColors.glassSubtle,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(
                    color: _tab == 'admin'
                        ? CinemaColors.amber.withValues(alpha: 0.55)
                        : CinemaColors.border,
                  ),
                ),
                child: Icon(
                  Icons.admin_panel_settings_outlined,
                  size: 16,
                  color: _tab == 'admin' ? CinemaColors.amber : CinemaColors.muted,
                ),
              ),
            ),
            const SizedBox(width: 5),
          ],
          if (!widget.isAuthenticated)
            FilledButton.tonal(
              key: const ValueKey('topbar-login-btn'),
              style: FilledButton.styleFrom(
                backgroundColor: CinemaColors.mint.withValues(alpha: 0.18),
                foregroundColor: CinemaColors.mintGlow,
                padding: EdgeInsets.symmetric(horizontal: compact ? 9 : 13, vertical: 5),
                minimumSize: const Size(0, 30),
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
              onPressed: widget.onRequestLogin,
              child: Text(
                context.tr('登录', 'Sign In'),
                style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800),
              ),
            )
          else
            InkWell(
              key: const ValueKey('topbar-account-pill'),
              borderRadius: BorderRadius.circular(999),
              onTap: () => _selectTab('portfolio'),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
                decoration: BoxDecoration(
                  color: CinemaColors.mint.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(color: CinemaColors.mint.withValues(alpha: 0.42)),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.person_outline_rounded,
                        size: 14, color: CinemaColors.mintGlow),
                    if (!compact) ...[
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

  Widget _buildMobileBottomNav(BuildContext context, List<_NavTabSpec> tabs) {
    return Container(
      decoration: const BoxDecoration(
        color: Color(0xF2080D14),
        border: Border(top: BorderSide(color: CinemaColors.border)),
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
          child: Row(
            children: tabs.map((t) {
              final active = _tab == t.id;
              return Expanded(
                child: InkWell(
                  key: ValueKey('nav-mobile-${t.id}'),
                  borderRadius: BorderRadius.circular(10),
                  onTap: () => _selectTab(t.id),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 5),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          t.icon,
                          size: 20,
                          color: active ? CinemaColors.mintGlow : CinemaColors.muted,
                        ),
                        const SizedBox(height: 3),
                        Text(
                          t.label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: active ? CinemaColors.mintGlow : CinemaColors.muted,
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
    );
  }

  Widget _buildScrollableBody(
    BuildContext context,
    Palette palette, {
    required bool compact,
  }) {
    Widget body;
    if (_tab == 'fire') {
      body = InvestmentFireLifecyclePage(
        api: widget.api,
        isAuthenticated: widget.isAuthenticated,
        onRequestLogin: widget.onRequestLogin,
      );
    } else if (_tab == 'copycat') {
      body = InvestmentCopycatHubPage(
        api: widget.api,
        palette: palette,
        asOf: _asOf,
        isAuthenticated: widget.isAuthenticated,
        initialSubTab: _copycatInitialSubTab,
        onOpenTickerSnapshot: (sym) => showCinemaTickerSnapshotDrawer(
          context,
          api: widget.api,
          initialSymbol: sym,
        ),
        onExploreGuru: (_) {},
        onOpenPortfolioOrLogin: () {
          if (widget.isAuthenticated) {
            _selectTab('portfolio');
          } else {
            widget.onRequestLogin();
          }
        },
        insightsBuilder: (ctx) => _Public13fConsensusBoard(
          api: widget.api,
          onSelectTicker: (sym) => showCinemaTickerSnapshotDrawer(
            ctx,
            api: widget.api,
            initialSymbol: sym,
          ),
        ),
        copycatSelection: _copycatSelection,
        onCopycatSelection: (sel) => _copycatSelection = sel,
      );
    } else if (_tab == 'portfolio') {
      body = InvestmentPortfolioCinemaPage(
        api: widget.api,
        palette: palette,
        asOf: _asOf,
        isAuthenticated: widget.isAuthenticated,
        userEmail: widget.userEmail,
        onRequestLogin: widget.onRequestLogin,
        onLogout: widget.onLogout,
        onOpenTickerSnapshot: (sym) => showCinemaTickerSnapshotDrawer(
          context,
          api: widget.api,
          initialSymbol: sym,
        ),
        onJumpToFireTab: () => _selectTab('fire'),
        onLanguage: widget.onLanguage,
        onSwitchAccount: widget.onSwitchAccount,
        onUpdatePassword: widget.onUpdatePassword,
        onCreatePairCode: widget.onCreatePairCode,
      );
    } else if (_tab == 'admin' && _isAdmin) {
      body = _RetentionAdminBoard(api: widget.api, palette: palette);
    } else {
      body = InvestmentRadarHomePage(
        api: widget.api,
        palette: palette,
        asOf: _asOf,
        isAuthenticated: widget.isAuthenticated,
        initialEngine: _radarInitialEngine,
        onOpenTickerSnapshot: (sym) => showCinemaTickerSnapshotDrawer(
          context,
          api: widget.api,
          initialSymbol: sym,
        ),
        onJumpToFireTab: () => _selectTab('fire'),
        onOpenPortfolioOrLogin: () {
          if (widget.isAuthenticated) {
            _selectTab('portfolio');
          } else {
            widget.onRequestLogin();
          }
        },
        crisisSelection: _crisisSelection,
        ctaSelection: _ctaSelection,
        onCrisisSelection: (sel) => _crisisSelection = sel,
        onCtaSelection: (sel) => _ctaSelection = sel,
      );
    }

    return SingleChildScrollView(
      controller: _scrollCtrl,
      padding: EdgeInsets.symmetric(
        horizontal: compact ? 12 : 22,
        vertical: compact ? 12 : 18,
      ),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1320),
          child: body,
        ),
      ),
    );
  }
}

class _NavTabSpec {
  const _NavTabSpec({
    required this.id,
    required this.icon,
    required this.label,
    required this.desktopTitle,
    required this.desktopSubtitle,
  });

  final String id;
  final IconData icon;
  final String label;
  final String desktopTitle;
  final String desktopSubtitle;
}

/// Lightweight Cinema KV 13F Institutional Consensus Board (powered by `/api/public/13f-insights`).
class _Public13fConsensusBoard extends StatefulWidget {
  const _Public13fConsensusBoard({
    required this.api,
    required this.onSelectTicker,
  });

  final ApiClient api;
  final ValueChanged<String> onSelectTicker;

  @override
  State<_Public13fConsensusBoard> createState() =>
      _Public13fConsensusBoardState();
}

class _Public13fConsensusBoardState extends State<_Public13fConsensusBoard> {
  Map<String, dynamic>? _data;
  bool _loading = true;
  String _actionFilter = 'all'; // 'all' | 'net_buy' | 'net_sell'

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final res = await widget.api.getJson(
        '/api/public/13f-insights?limit=30${_actionFilter == 'all' ? '' : '&action=$_actionFilter'}',
      );
      if (!mounted) return;
      setState(() {
        _data = res;
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return CinemaGlassCard(
        child: SizedBox(
          height: 200,
          child: Center(
            child: Text(
              context.tr('正在载入 8,288 家 13F 机构流向共识…', 'Loading 13F institutional consensus…'),
              style: const TextStyle(color: CinemaColors.muted, fontSize: 12.5),
            ),
          ),
        ),
      );
    }
    final rows = asList(_data?['rows'] ?? _data?['items'] ?? _data?['tickers'])
        .map(asMap)
        .toList();
    if (rows.isEmpty) {
      return CinemaGlassCard(
        child: Text(
          context.tr(
            '当前未拉取到 13F 列表快照，可使用上方「搜个股快照」按代码查询。',
            '13F consensus snapshot unavailable right now — use Quick Ticker Lookup above.',
          ),
          style: const TextStyle(color: CinemaColors.muted, fontSize: 12.5),
        ),
      );
    }

    return CinemaGlassCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 8,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                context.tr('全美 13F 机构持仓与净增减共识榜（点击代码看快照）', 'US 13F Institutional Consensus Board (Tap ticker for snapshot)'),
                style: const TextStyle(
                  color: CinemaColors.text,
                  fontSize: 13.5,
                  fontWeight: FontWeight.w800,
                ),
              ),
              Wrap(
                spacing: 6,
                children: [
                  for (final f in [
                    ('all', context.tr('全部共识', 'All')),
                    ('net_buy', context.tr('机构净买入', 'Net Buying')),
                    ('net_sell', context.tr('机构净卖出', 'Net Selling')),
                  ])
                    InkWell(
                      borderRadius: BorderRadius.circular(999),
                      onTap: () {
                        setState(() => _actionFilter = f.$1);
                        _load();
                      },
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                        decoration: BoxDecoration(
                          color: _actionFilter == f.$1
                              ? CinemaColors.sky.withValues(alpha: 0.2)
                              : Colors.white.withValues(alpha: 0.04),
                          borderRadius: BorderRadius.circular(999),
                          border: Border.all(
                            color: _actionFilter == f.$1
                                ? CinemaColors.sky.withValues(alpha: 0.55)
                                : CinemaColors.border,
                          ),
                        ),
                        child: Text(
                          f.$2,
                          style: TextStyle(
                            color: _actionFilter == f.$1 ? CinemaColors.sky : CinemaColors.muted,
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 10),
          ...rows.take(25).map((r) {
            final tk = text(r['ticker'], text(r['symbol']));
            final name = text(r['name'], text(r['companyName']));
            final holders = r['holderCount'] ?? r['holders'] ?? r['managerCount'] ?? 0;
            final buyers = r['adds'] ?? r['buyers'] ?? r['netBuyers'] ?? r['newAndIncreased'] ?? 0;
            final sellers = r['trims'] ?? r['sellers'] ?? r['netSellers'] ?? r['reducedAndExited'] ?? 0;
            final netDelta = r['netFilers'] != null
                ? number(r['netFilers'])
                : number(buyers) - number(sellers);
            return InkWell(
              onTap: () => widget.onSelectTicker(tk),
              borderRadius: BorderRadius.circular(10),
              child: Container(
                margin: const EdgeInsets.only(bottom: 6),
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                decoration: BoxDecoration(
                  color: CinemaColors.glassSubtle,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: CinemaColors.border),
                ),
                child: Row(
                  children: [
                    SizedBox(
                      width: 62,
                      child: Text(
                        tk,
                        style: const TextStyle(
                          color: CinemaColors.sky,
                          fontSize: 13,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                    Expanded(
                      child: Text(
                        name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(color: CinemaColors.text, fontSize: 12),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      '$holders ${context.tr('家', 'inst')}',
                      style: const TextStyle(
                        color: CinemaColors.muted,
                        fontSize: 11.5,
                        fontFeatures: [FontFeature.tabularFigures()],
                      ),
                    ),
                    const SizedBox(width: 10),
                    Text(
                      '${netDelta >= 0 ? '+' : ''}${netDelta.toStringAsFixed(0)} ${context.tr('净买', 'net')}',
                      style: TextStyle(
                        color: netDelta >= 0 ? CinemaColors.mintGlow : CinemaColors.coral,
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ],
                ),
              ),
            );
          }),
        ],
      ),
    );
  }
}

/// Admin-Only Console:
/// 1) Zero-PII Retention Telemetry & Entitlements (`GET /api/admin/retention-summary` & `/api/admin/entitlements`)
/// 2) Full Multi-User Read-Only Portfolio Inspector (`AdminPortfolioDashboard` via `/api/admin/portfolio-users` & `:hash`)
/// 3) Login Activity Audit (`AdminLoginActivityPanel` via `/api/admin/login-activity`)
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
    _load();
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
          child: CircularProgressIndicator(),
        ),
      );
    }
    final r = _retention ?? const {};
    final e = _entitlements ?? const {};
    final ret = asMap(r['retention']);
    final readiness = asMap(r['monetizationReadiness']);
    final tierCounts = asMap(e['tierCounts']);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        CinemaGlassCard(
          showViewfinderTicks: true,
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
                      '创始人留存黏性与收费就绪看板 (Zero-PII)',
                      'Founder Retention & Monetization Readiness',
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
                      label: context.tr('PQL (高黏性付费前置)', 'PQL (High-Habit)'),
                      value: '${r['pqlCount'] ?? 0} / ${readiness['targetPql'] ?? 200}',
                      accent: CinemaColors.amber,
                    ),
                  ),
                  SizedBox(
                    width: 170,
                    child: CinemaKpiPill(
                      label: context.tr('创世成员席位', 'Founding Members'),
                      value:
                          '${tierCounts['founding_member'] ?? 0} / ${e['foundingMemberCap'] ?? 500}',
                      accent: CinemaColors.lilac,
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
