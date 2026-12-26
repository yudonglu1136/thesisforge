part of 'main.dart';

/// Founder Growth, Behavior, Returning-User & Portfolio Console (Dark-Obsidian Cinema KV).
/// Replaces legacy AdminPortfolioDashboard + AdminLoginActivityPanel clutter with a
/// clean 4-tab operating cockpit tailored for free-user acquisition, retention optimization,
/// real portfolio inspection, and monetization readiness.
class AdminGrowthConsoleScreen extends StatefulWidget {
  const AdminGrowthConsoleScreen({
    super.key,
    required this.api,
    required this.palette,
  });

  final ApiClient api;
  final Palette palette;

  @override
  State<AdminGrowthConsoleScreen> createState() =>
      _AdminGrowthConsoleScreenState();
}

class _AdminGrowthConsoleScreenState extends State<AdminGrowthConsoleScreen> {
  String _subTab = 'overview'; // 'overview' | 'insights' | 'users' | 'ops'
  int _windowDays = 30;
  bool _loading = true;
  String? _error;
  Map<String, dynamic>? _console;

  // Users tab state
  String _segmentFilter = 'all';
  final TextEditingController _userSearchCtrl = TextEditingController();
  String _selectedUserHash = '';
  bool _detailLoading = false;
  String? _detailError;
  Map<String, dynamic>? _selectedDetail;
  int _detailRequestId = 0;

  // Ops tab lazy health state
  Map<String, dynamic>? _systemHealth;
  bool _healthLoading = false;

  @override
  void initState() {
    super.initState();
    unawaited(_loadConsole());
  }

  @override
  void dispose() {
    _userSearchCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadConsole({bool silent = false}) async {
    if (!silent) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    try {
      final data = await widget.api.getJson(
        '/api/admin/growth-console?days=$_windowDays',
      );
      if (!mounted) return;
      final users = asList(data['users']);
      String nextHash = _selectedUserHash;
      if (nextHash.isEmpty ||
          !users.any((u) => text(u['userHash']) == nextHash)) {
        nextHash = users.isNotEmpty ? text(users.first['userHash']) : '';
      }
      setState(() {
        _console = data;
        _loading = false;
        _error = null;
        _selectedUserHash = nextHash;
      });
      if (_subTab == 'users' && nextHash.isNotEmpty) {
        unawaited(_loadUserDetail(nextHash));
      }
    } catch (err) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = err.toString();
      });
    }
  }

  Future<void> _loadUserDetail(String hash, {bool forceRefresh = false}) async {
    final clean = hash.trim();
    if (clean.isEmpty) return;
    final reqId = ++_detailRequestId;
    setState(() {
      _selectedUserHash = clean;
      _detailLoading = true;
      _detailError = null;
    });
    try {
      final suffix = forceRefresh ? '?refresh=1' : '';
      final res = await widget.api.getJson(
        '/api/admin/portfolio-users/$clean$suffix',
      );
      if (!mounted || reqId != _detailRequestId) return;
      setState(() {
        _selectedDetail = res;
        _detailLoading = false;
      });
    } catch (err) {
      if (!mounted || reqId != _detailRequestId) return;
      setState(() {
        _detailError = err.toString();
        _detailLoading = false;
      });
    }
  }

  Future<void> _loadHealthIfNeeded({bool force = false}) async {
    if (_healthLoading || (!force && _systemHealth != null)) return;
    setState(() => _healthLoading = true);
    try {
      final res = await widget.api.getJson('/api/admin/system-health');
      if (!mounted) return;
      setState(() {
        _systemHealth = res;
        _healthLoading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _healthLoading = false);
    }
  }

  String _fmtUsd(num? raw) {
    final v = (raw ?? 0).toDouble();
    if (!v.isFinite || v <= 0) return '—';
    if (v >= 1e6) return '\$${(v / 1e6).toStringAsFixed(2)}M';
    if (v >= 1e3) return '\$${(v / 1e3).toStringAsFixed(v >= 1e5 ? 0 : 1)}k';
    return '\$${v.toStringAsFixed(0)}';
  }

  String _fmtShortTime(String raw, BuildContext context) {
    final dt = DateTime.tryParse(raw);
    if (dt == null) return context.tr('未记录', 'Never');
    final diff = DateTime.now().difference(dt.toLocal());
    if (diff.inMinutes < 2) return context.tr('刚刚', 'Just now');
    if (diff.inMinutes < 60) {
      return context.tr('${diff.inMinutes} 分钟前', '${diff.inMinutes}m ago');
    }
    if (diff.inHours < 24) {
      return context.tr('${diff.inHours} 小时前', '${diff.inHours}h ago');
    }
    if (diff.inDays < 14) {
      return context.tr('${diff.inDays} 天前', '${diff.inDays}d ago');
    }
    final local = dt.toLocal();
    return '${local.month.toString().padLeft(2, '0')}-${local.day.toString().padLeft(2, '0')}';
  }

  String _channelLabel(BuildContext context, String key) {
    return switch (key) {
      'x' => 'X / Twitter',
      'youtube' => 'YouTube',
      'search' => context.tr('搜索 (Google / Bing / AI)', 'Search / AI'),
      'mcp' => 'Claude / MCP',
      'referral' => context.tr('外部引荐', 'Referral'),
      _ => context.tr('直接访问', 'Direct'),
    };
  }

  String _campaignLabel(BuildContext context, String key) {
    return switch (key) {
      'x_cn_bio' => context.tr('X 中文主页 (x_cn_bio)', 'X CN Bio (x_cn_bio)'),
      'x_en_bio' => context.tr('X 英文主页 (x_en_bio)', 'X EN Bio (x_en_bio)'),
      'yt_cn_v1' => context.tr('YouTube 中文 (yt_cn_v1)', 'YouTube CN (yt_cn_v1)'),
      'yt_en_v1' => context.tr('YouTube 英文 (yt_en_v1)', 'YouTube EN (yt_en_v1)'),
      _ => key,
    };
  }

  String _deviceLabel(BuildContext context, String key) {
    return switch (key) {
      'mobile' => context.tr('手机端', 'Mobile'),
      'desktop' => context.tr('电脑端', 'Desktop'),
      _ => context.tr('未识别', 'Other'),
    };
  }

  String _localeLabel(BuildContext context, String key) {
    return switch (key) {
      'en' => 'English',
      'zh' => context.tr('中文', 'Chinese'),
      _ => key.isEmpty ? context.tr('中文', 'Chinese') : key.toUpperCase(),
    };
  }

  (String, Color) _segmentMeta(BuildContext context, String seg) {
    return switch (seg) {
      'power_ibkr' => (
        context.tr('实盘回头客', 'Live Returning'),
        CinemaColors.mintGlow,
      ),
      'ibkr_linked' => (
        context.tr('已连 IBKR', 'IBKR Linked'),
        CinemaColors.sky,
      ),
      'active_planner' => (
        context.tr('规划回头客', 'Active Planner'),
        CinemaColors.amber,
      ),
      'returning' => (
        context.tr('多日回头客', 'Returning'),
        CinemaColors.mint,
      ),
      'new_7d' => (
        context.tr('近 7 天新客', 'New (7d)'),
        CinemaColors.lilac,
      ),
      _ => (context.tr('单次易流失', '1-Day Risk'), CinemaColors.coral),
    };
  }

  @override
  Widget build(BuildContext context) {
    final compact = MediaQuery.sizeOf(context).width < 820;
    final data = _console;
    final mode = text(data?['billingEnforcementMode'], 'free_open');

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // ── CLEAN HEADER BAR ─────────────────────────────────────────────────
        Wrap(
          spacing: 12,
          runSpacing: 10,
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  context.tr('增长与商业化指挥台', 'Growth & Monetization Console'),
                  style: TextStyle(
                    color: CinemaColors.text,
                    fontSize: compact ? 20 : 23,
                    fontWeight: FontWeight.w900,
                    letterSpacing: -0.5,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  context.tr(
                    '免费圈人期核心看：回头客占比、功能粘性、用户实盘组合与收费时机',
                    'Track returning users, feature stickiness, live portfolios & monetization readiness',
                  ),
                  style: const TextStyle(
                    color: CinemaColors.muted,
                    fontSize: 12.5,
                  ),
                ),
              ],
            ),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                _buildWindowToggle(context),
                CinemaStatusBeacon(
                  label: mode == 'free_open'
                      ? context.tr('免费获客期 · free_open', 'Free Open')
                      : 'Mode: $mode',
                  color: CinemaColors.mintGlow,
                  compact: true,
                ),
                IconButton(
                  tooltip: context.tr('刷新数据', 'Refresh'),
                  onPressed: _loading ? null : () => unawaited(_loadConsole()),
                  style: IconButton.styleFrom(
                    backgroundColor: CinemaColors.surface2,
                    side: const BorderSide(color: CinemaColors.border),
                  ),
                  icon: const Icon(
                    Icons.refresh_rounded,
                    size: 18,
                    color: CinemaColors.mintGlow,
                  ),
                ),
              ],
            ),
          ],
        ),
        const SizedBox(height: 14),

        // ── 4 CLEAN SNOWBALL-STYLE SUBTABS ───────────────────────────────────
        CinemaSegmentedTabs(
          selected: _subTab,
          items: [
            (
              id: 'overview',
              icon: Icons.insights_rounded,
              label: context.tr('活跃与回头客', 'Retention'),
            ),
            (
              id: 'insights',
              icon: Icons.local_fire_department_rounded,
              label: context.tr('行为与收费决策', 'Insights & Pricing'),
            ),
            (
              id: 'users',
              icon: Icons.groups_rounded,
              label: context.tr(
                '用户与实盘组合 (${asList(data?['users']).length})',
                'Users & Portfolios (${asList(data?['users']).length})',
              ),
            ),
            (
              id: 'ops',
              icon: Icons.mail_outline_rounded,
              label: context.tr('简报与系统', 'Digest & Ops'),
            ),
          ],
          onSelected: (next) {
            setState(() => _subTab = next);
            if (next == 'users' &&
                _selectedUserHash.isNotEmpty &&
                _selectedDetail == null) {
              unawaited(_loadUserDetail(_selectedUserHash));
            }
            if (next == 'ops') {
              unawaited(_loadHealthIfNeeded());
            }
          },
        ),
        const SizedBox(height: 16),

        if (_loading)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 64),
            child: Center(
              child: CircularProgressIndicator(color: CinemaColors.mintGlow),
            ),
          )
        else if (_error != null || data == null)
          CinemaGlassCard(
            child: Row(
              children: [
                const Icon(
                  Icons.warning_amber_rounded,
                  color: CinemaColors.amber,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    _error ??
                        context.tr(
                          '暂时无法加载增长后台，请点击重试。',
                          'Unable to load growth console.',
                        ),
                    style: const TextStyle(
                      color: CinemaColors.muted,
                      fontSize: 13,
                    ),
                  ),
                ),
                FilledButton(
                  onPressed: () => unawaited(_loadConsole()),
                  style: FilledButton.styleFrom(
                    backgroundColor: CinemaColors.mintGlow,
                    foregroundColor: const Color(0xFF04120D),
                  ),
                  child: Text(context.tr('重试', 'Retry')),
                ),
              ],
            ),
          )
        else ...[
          if (_subTab == 'overview')
            _buildOverviewTab(context, data, compact)
          else if (_subTab == 'insights')
            _buildInsightsTab(context, data, compact)
          else if (_subTab == 'users')
            _buildUsersTab(context, data, compact)
          else
            _buildOpsTab(context, data, compact),
        ],
      ],
    );
  }

  Widget _buildWindowToggle(BuildContext context) {
    final options = [
      (7, context.tr('7天', '7D')),
      (30, context.tr('30天', '30D')),
      (90, context.tr('90天', '90D')),
    ];
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: CinemaColors.surface1,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: CinemaColors.border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final opt in options)
            InkWell(
              borderRadius: BorderRadius.circular(8),
              onTap: () {
                if (_windowDays == opt.$1) return;
                setState(() => _windowDays = opt.$1);
                unawaited(_loadConsole());
              },
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 5,
                ),
                decoration: BoxDecoration(
                  color: _windowDays == opt.$1
                      ? CinemaColors.text
                      : Colors.transparent,
                  borderRadius: BorderRadius.circular(7),
                ),
                child: Text(
                  opt.$2,
                  style: TextStyle(
                    color: _windowDays == opt.$1
                        ? CinemaColors.bgDeep
                        : CinemaColors.muted,
                    fontSize: 11.5,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  // ===========================================================================
  // TAB 1: OVERVIEW & RETURNING USERS
  // ===========================================================================
  Widget _buildOverviewTab(
    BuildContext context,
    Map<String, dynamic> data,
    bool compact,
  ) {
    final ov = asMap(data['overview']);
    final readiness = asMap(data['readiness']);
    final daily = asList(data['dailySeries']);
    final funnel = asList(data['funnel']);
    final acq = asMap(data['acquisition']);

    final dau = number(ov['dau']).toInt();
    final wau = number(ov['wau']).toInt();
    final mau = number(ov['mau']).toInt();
    final retRate = number(ov['returningRatePct']);
    final retActors = number(ov['returningActors']).toInt();
    final avgDays = number(ov['avgActiveDays']);
    final d1 = number(ov['d1Pct']);
    final d7 = number(ov['d7Pct']);
    final d30 = number(ov['d30Pct']);
    final pql = number(ov['pqlCount']).toInt();
    final pqlTarget = math.max(1, number(readiness['targetPql']).toInt());
    final ibkrLinked = number(ov['ibkrLinked']).toInt();
    final goalConf = number(ov['goalConfigured']).toInt();

    final retHealthy = retRate >= 25;
    final retTone = retHealthy
        ? CinemaColors.mintGlow
        : (retRate >= 12 ? CinemaColors.amber : CinemaColors.coral);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // 4 PLAIN-LANGUAGE HERO CARDS
        LayoutBuilder(
          builder: (ctx, c) {
            final cols = c.maxWidth >= 960
                ? 4
                : (c.maxWidth >= 520 ? 2 : 1);
            final cardW = (c.maxWidth - (cols - 1) * 12) / cols;
            return Wrap(
              spacing: 12,
              runSpacing: 12,
              children: [
                SizedBox(
                  width: cardW,
                  child: _heroMetricCard(
                    title: context.tr('今日活跃人数', 'Active Today'),
                    value: '$dau',
                    unit: context.tr('人', ''),
                    accent: CinemaColors.mintGlow,
                    badge: context.tr('本周 $wau · 30天 $mau', '7D $wau · 30D $mau'),
                    hint: context.tr(
                      '包含免登录试用访客与已登录用户',
                      'Anonymous visitors + signed-in users',
                    ),
                  ),
                ),
                SizedBox(
                  width: cardW,
                  child: _heroMetricCard(
                    title: context.tr('回头客占比（核心指标）', 'Returning Visitors'),
                    value: '${retRate.toStringAsFixed(1)}%',
                    unit: '',
                    accent: retTone,
                    badge: context.tr(
                      '$retActors 位多日回访 · 人均 ${avgDays.toStringAsFixed(1)} 天',
                      '$retActors multi-day · ${avgDays.toStringAsFixed(1)}d avg',
                    ),
                    hint: context.tr(
                      '来过 2 天以上的真回头客，≥25% 说明产品粘性强',
                      'Visited ≥2 days; ≥25% signals strong habit',
                    ),
                  ),
                ),
                SizedBox(
                  width: cardW,
                  child: _heroMetricCard(
                    title: context.tr('次日 / 7 日留存率', 'D1 / D7 Retention'),
                    value: '${d1.toStringAsFixed(0)}% / ${d7.toStringAsFixed(0)}%',
                    unit: '',
                    accent: CinemaColors.sky,
                    badge: context.tr(
                      '30 日留存 ${d30.toStringAsFixed(0)}%',
                      'D30 ${d30.toStringAsFixed(0)}%',
                    ),
                    hint: context.tr(
                      '首次来访后第 1 天、第 7 天还回来的比例',
                      'Share returning on day 1 and day 7',
                    ),
                  ),
                ),
                SizedBox(
                  width: cardW,
                  child: _heroMetricCard(
                    title: context.tr('高意向准付费用户', 'High-Intent Users'),
                    value: '$pql',
                    unit: ' / $pqlTarget',
                    accent: CinemaColors.amber,
                    badge: context.tr(
                      '连 IBKR $ibkrLinked · 设规划 $goalConf',
                      'IBKR $ibkrLinked · Plans $goalConf',
                    ),
                    hint: context.tr(
                      '高频回访、连了实盘或设过退休规划，是最可能付费的人',
                      'Repeat users with live IBKR or saved plans',
                    ),
                  ),
                ),
              ],
            );
          },
        ),
        const SizedBox(height: 16),

        // INTERACTIVE GLOWING DAILY TREND CHART (TOTAL ACTIVE VS RETURNING)
        CinemaGlassCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Wrap(
                spacing: 12,
                runSpacing: 8,
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        context.tr(
                          '近 $_windowDays 天活跃趋势与回头客走势',
                          'Last ${_windowDays}D Daily Active vs Returning Trend',
                        ),
                        style: const TextStyle(
                          color: CinemaColors.text,
                          fontSize: 15,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        context.tr(
                          '绿线 = 每天总来访人数；金色柱 = 其中以前来过的回头客（悬停看单日明细）',
                          'Mint line = total daily visitors; Gold bars = returning visitors (hover for details)',
                        ),
                        style: const TextStyle(
                          color: CinemaColors.muted,
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                  Wrap(
                    spacing: 12,
                    children: [
                      _legendDot(
                        CinemaColors.mintGlow,
                        context.tr('每日总活跃', 'Total Active'),
                      ),
                      _legendDot(
                        CinemaColors.amber,
                        context.tr('其中回头客', 'Returning'),
                      ),
                      _legendDot(
                        CinemaColors.sky,
                        context.tr('新登录建档', 'Sign-ups'),
                      ),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 14),
              _AdminGrowthTrendChart(series: daily),
            ],
          ),
        ),
        const SizedBox(height: 16),

        // CONVERSION FUNNEL + CHANNELS / DEVICES / LOCALES
        if (!compact)
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(flex: 6, child: _buildFunnelCard(context, funnel)),
              const SizedBox(width: 14),
              Expanded(
                flex: 5,
                child: _buildAcquisitionCard(context, acq),
              ),
            ],
          )
        else ...[
          _buildFunnelCard(context, funnel),
          const SizedBox(height: 14),
          _buildAcquisitionCard(context, acq),
        ],
      ],
    );
  }

  Widget _heroMetricCard({
    required String title,
    required String value,
    required String unit,
    required Color accent,
    required String badge,
    required String hint,
  }) {
    return CinemaGlassCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: const TextStyle(
              color: CinemaColors.muted,
              fontSize: 12,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 8),
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Text(
                value,
                style: TextStyle(
                  color: accent,
                  fontSize: 28,
                  fontWeight: FontWeight.w900,
                  letterSpacing: -0.7,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
              if (unit.isNotEmpty) ...[
                const SizedBox(width: 4),
                Text(
                  unit,
                  style: const TextStyle(
                    color: CinemaColors.muted,
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
            decoration: BoxDecoration(
              color: accent.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(999),
              border: Border.all(color: accent.withValues(alpha: 0.30)),
            ),
            child: Text(
              badge,
              style: TextStyle(
                color: accent,
                fontSize: 11,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            hint,
            style: const TextStyle(
              color: CinemaColors.faint,
              fontSize: 11.2,
              height: 1.35,
            ),
          ),
        ],
      ),
    );
  }

  Widget _legendDot(Color color, String label) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 5),
        Text(
          label,
          style: const TextStyle(
            color: CinemaColors.muted,
            fontSize: 11.5,
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    );
  }

  Widget _buildFunnelCard(BuildContext context, List<dynamic> funnel) {
    final colors = [
      CinemaColors.sky,
      CinemaColors.mint,
      CinemaColors.mintGlow,
      CinemaColors.amber,
      CinemaColors.lilac,
      CinemaColors.mintGlow,
    ];
    return CinemaGlassCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            context.tr('用户转化漏斗（看清在哪一步流失）', 'Conversion Funnel (Spot Drop-offs)'),
            style: const TextStyle(
              color: CinemaColors.text,
              fontSize: 14.5,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            context.tr(
              '一步步看：从打开网页 → 玩功能 → 登录建档 → 变成回头客与准付费用户',
              'From landing → deep trial → sign-up → returning → high-intent PQL',
            ),
            style: const TextStyle(color: CinemaColors.muted, fontSize: 11.8),
          ),
          const SizedBox(height: 14),
          for (int i = 0; i < funnel.length; i++) ...[
            if (i > 0) const SizedBox(height: 10),
            Builder(
              builder: (_) {
                final step = asMap(funnel[i]);
                final count = number(step['count']).toInt();
                final pctTop = number(step['pctOfTop']).clamp(0.0, 100.0);
                final stepConv = number(step['stepConversionPct']);
                final c = colors[i % colors.length];
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            context.tr(
                              text(step['labelZh']),
                              text(step['labelEn']),
                            ),
                            style: const TextStyle(
                              color: CinemaColors.text,
                              fontSize: 12.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        Text(
                          '$count',
                          style: TextStyle(
                            color: c,
                            fontSize: 13.5,
                            fontWeight: FontWeight.w900,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: CinemaColors.surface2,
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            i == 0
                                ? '100%'
                                : context.tr(
                                    '上步转化 ${stepConv.toStringAsFixed(0)}%',
                                    '${stepConv.toStringAsFixed(0)}% step',
                                  ),
                            style: const TextStyle(
                              color: CinemaColors.muted,
                              fontSize: 10.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 5),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(999),
                      child: Container(
                        height: 8,
                        color: CinemaColors.surface2,
                        alignment: Alignment.centerLeft,
                        child: FractionallySizedBox(
                          widthFactor: math.max(0.03, pctTop / 100.0),
                          child: Container(
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                colors: [c.withValues(alpha: 0.7), c],
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                );
              },
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildAcquisitionCard(
    BuildContext context,
    Map<String, dynamic> acq,
  ) {
    final channels = asList(acq['channels']);
    final campaigns = asList(acq['campaigns']);
    final devices = asList(acq['devices']);
    final locales = asList(acq['locales']);

    Widget section(
      String title,
      List<dynamic> items,
      String Function(String) labelFn,
      Color accent, {
      String? emptyHint,
      int maxItems = 5,
    }) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: const TextStyle(
              color: CinemaColors.muted,
              fontSize: 11.8,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 8),
          if (items.isEmpty)
            Text(
              emptyHint ??
                  context.tr('暂无新采集数据（部署后自动开始统计）', 'Collecting after deploy...'),
              style: const TextStyle(color: CinemaColors.faint, fontSize: 11.5),
            )
          else
            for (final raw in items.take(maxItems)) ...[
              Builder(
                builder: (_) {
                  final m = asMap(raw);
                  final k = text(m['key']);
                  final vis = number(m['visitors']).toInt();
                  final share = number(m['sharePct']).clamp(0.0, 100.0);
                  final retPct = number(m['returningRatePct']);
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 7),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                labelFn(k),
                                style: const TextStyle(
                                  color: CinemaColors.text,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                            Text(
                              '$vis (${share.toStringAsFixed(0)}%)',
                              style: const TextStyle(
                                color: CinemaColors.text,
                                fontSize: 11.8,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            const SizedBox(width: 8),
                            Text(
                              context.tr(
                                '回头 ${retPct.toStringAsFixed(0)}%',
                                '${retPct.toStringAsFixed(0)}% ret',
                              ),
                              style: TextStyle(
                                color: retPct >= 25
                                    ? CinemaColors.mintGlow
                                    : CinemaColors.muted,
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(999),
                          child: Container(
                            height: 5,
                            color: CinemaColors.surface2,
                            alignment: Alignment.centerLeft,
                            child: FractionallySizedBox(
                              widthFactor: math.max(0.04, share / 100.0),
                              child: Container(color: accent),
                            ),
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),
            ],
        ],
      );
    }

    return CinemaGlassCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            context.tr('流量来源 · 设备 · 语言画像', 'Channels · Devices · Languages'),
            style: const TextStyle(
              color: CinemaColors.text,
              fontSize: 14.5,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            context.tr(
              '一眼看清 X / YouTube / 搜索及各账号 UTM 标签带来的真回头客与设备占比',
              'Compare X, YouTube, Search, per-account UTM campaigns & device split',
            ),
            style: const TextStyle(color: CinemaColors.muted, fontSize: 11.8),
          ),
          const SizedBox(height: 14),
          section(
            context.tr('流量来源', 'Traffic Source'),
            channels,
            (k) => _channelLabel(context, k),
            CinemaColors.mintGlow,
            maxItems: 6,
          ),
          const Divider(color: CinemaColors.border, height: 18),
          section(
            context.tr('细分账号 / 活动标签 (utm_campaign)', 'Account / Campaign Tags (UTM)'),
            campaigns,
            (k) => _campaignLabel(context, k),
            CinemaColors.lilac,
            maxItems: 8,
            emptyHint: context.tr(
              '给各账号主页链接带上 ?utm_source=x&utm_campaign=x_cn_bio 即可自动区分中英账号与单条视频引流',
              'Tag links with ?utm_source=x&utm_campaign=x_cn_bio to split accounts & videos',
            ),
          ),
          const Divider(color: CinemaColors.border, height: 18),
          section(
            context.tr('访问设备', 'Device'),
            devices,
            (k) => _deviceLabel(context, k),
            CinemaColors.sky,
          ),
          const Divider(color: CinemaColors.border, height: 18),
          section(
            context.tr('语言偏好', 'Language'),
            locales,
            (k) => _localeLabel(context, k),
            CinemaColors.amber,
          ),
        ],
      ),
    );
  }

  // ===========================================================================
  // TAB 2: BEHAVIOR INSIGHTS, POPULAR STOCKS & MONETIZATION READINESS
  // ===========================================================================
  Widget _buildInsightsTab(
    BuildContext context,
    Map<String, dynamic> data,
    bool compact,
  ) {
    final insights = asList(data['insights']);
    final features = asList(data['featureHeat']);
    final topTickers = asList(data['topTickers']);
    final topGurus = asList(data['topGurus']);
    final aggHoldings = asList(data['aggregateHoldings']);
    final readiness = asMap(data['readiness']);
    final ov = asMap(data['overview']);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // 1. AUTO-GENERATED PLAIN-LANGUAGE FOUNDER RECOMMENDATIONS
        CinemaGlassCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Icon(
                    Icons.auto_awesome_rounded,
                    size: 18,
                    color: CinemaColors.mintGlow,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      context.tr(
                        '基于真实用户行为的优化与收费建议',
                        'Actionable Product & Pricing Diagnosis',
                      ),
                      style: const TextStyle(
                        color: CinemaColors.text,
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              for (int i = 0; i < insights.length; i++) ...[
                if (i > 0) const SizedBox(height: 10),
                Builder(
                  builder: (_) {
                    final ins = asMap(insights[i]);
                    final tone = text(ins['tone'], 'mint');
                    final accent = switch (tone) {
                      'amber' => CinemaColors.amber,
                      'sky' => CinemaColors.sky,
                      'lilac' => CinemaColors.lilac,
                      'coral' => CinemaColors.coral,
                      _ => CinemaColors.mintGlow,
                    };
                    return Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: CinemaColors.surface2.withValues(alpha: 0.72),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: accent.withValues(alpha: 0.32),
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: accent.withValues(alpha: 0.14),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              context.tr(
                                text(ins['tagZh']),
                                text(ins['tagEn']),
                              ),
                              style: TextStyle(
                                color: accent,
                                fontSize: 11,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                          const SizedBox(height: 7),
                          Text(
                            context.tr(
                              text(ins['titleZh']),
                              text(ins['titleEn']),
                            ),
                            style: const TextStyle(
                              color: CinemaColors.text,
                              fontSize: 13.8,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          const SizedBox(height: 5),
                          Text(
                            context.tr(
                              text(ins['actionZh']),
                              text(ins['actionEn']),
                            ),
                            style: const TextStyle(
                              color: CinemaColors.muted,
                              fontSize: 12.2,
                              height: 1.45,
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 16),

        // 2. FEATURE POPULARITY × STICKINESS MATRIX
        CinemaGlassCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                context.tr(
                  '功能热度 × 回头客贡献榜（决定下一步重点打磨什么、拿什么收费）',
                  'Feature Popularity × Returning-User Stickiness',
                ),
                style: const TextStyle(
                  color: CinemaColors.text,
                  fontSize: 14.5,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                context.tr(
                  '同时看「用的人多不多」和「用过这个功能的人回头率高不高」——高回头率功能最适合做付费点',
                  'High usage + high returning rate = your strongest candidates for Pro monetization',
                ),
                style: const TextStyle(
                  color: CinemaColors.muted,
                  fontSize: 11.8,
                ),
              ),
              const SizedBox(height: 14),
              for (int i = 0; i < features.length; i++) ...[
                if (i > 0) const SizedBox(height: 10),
                Builder(
                  builder: (_) {
                    final f = asMap(features[i]);
                    final users = number(f['uniqueUsers']).toInt();
                    final events = number(f['events']).toInt();
                    final share = number(f['sharePct']).clamp(0.0, 100.0);
                    final retPct = number(f['returningRatePct']);
                    final retColor = retPct >= 35
                        ? CinemaColors.mintGlow
                        : (retPct >= 15
                              ? CinemaColors.amber
                              : CinemaColors.muted);
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                context.tr(
                                  text(f['labelZh']),
                                  text(f['labelEn']),
                                ),
                                style: const TextStyle(
                                  color: CinemaColors.text,
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                            Text(
                              context.tr(
                                '$users 人 · $events 次',
                                '$users users · $events hits',
                              ),
                              style: const TextStyle(
                                color: CinemaColors.muted,
                                fontSize: 11.8,
                                fontFeatures: [FontFeature.tabularFigures()],
                              ),
                            ),
                            const SizedBox(width: 10),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 7,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: retColor.withValues(alpha: 0.13),
                                borderRadius: BorderRadius.circular(999),
                                border: Border.all(
                                  color: retColor.withValues(alpha: 0.35),
                                ),
                              ),
                              child: Text(
                                context.tr(
                                  '回头率 ${retPct.toStringAsFixed(0)}%',
                                  '${retPct.toStringAsFixed(0)}% ret',
                                ),
                                style: TextStyle(
                                  color: retColor,
                                  fontSize: 10.8,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 5),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(999),
                          child: Container(
                            height: 7,
                            color: CinemaColors.surface2,
                            alignment: Alignment.centerLeft,
                            child: FractionallySizedBox(
                              widthFactor: users == 0
                                  ? 0.0
                                  : math.max(0.04, share / 100.0),
                              child: Container(
                                decoration: BoxDecoration(
                                  gradient: LinearGradient(
                                    colors: [
                                      CinemaColors.sky.withValues(alpha: 0.8),
                                      CinemaColors.mintGlow,
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    );
                  },
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 16),

        // 3. REAL PORTFOLIO HOLDINGS ACROSS USERS vs TOP SEARCHED TICKERS
        if (!compact)
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: _buildAggregateHoldingsCard(context, aggHoldings, ov),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: _buildTopSearchesCard(context, topTickers, topGurus),
              ),
            ],
          )
        else ...[
          _buildAggregateHoldingsCard(context, aggHoldings, ov),
          const SizedBox(height: 14),
          _buildTopSearchesCard(context, topTickers, topGurus),
        ],
        const SizedBox(height: 16),

        // 4. MONETIZATION READINESS SCORECARD
        _buildMonetizationReadinessCard(context, readiness, ov),
      ],
    );
  }

  Widget _buildAggregateHoldingsCard(
    BuildContext context,
    List<dynamic> holdings,
    Map<String, dynamic> ov,
  ) {
    return CinemaGlassCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            context.tr('用户真实持仓偏好 TOP 12', 'Most Held Tickers Across Users'),
            style: const TextStyle(
              color: CinemaColors.text,
              fontSize: 14.2,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            context.tr(
              '中位退休目标 ${_fmtUsd(number(ov['medianGoalUsd']))} · 中位退休年龄 ${number(ov['medianRetireAge']).toInt() > 0 ? '${number(ov['medianRetireAge']).toInt()}岁' : '—'} · 含杠杆 ${number(ov['leveragedUsers']).toInt()} 户 · 含 CTA ${number(ov['ctaUsers']).toInt()} 户',
              'Median goal ${_fmtUsd(number(ov['medianGoalUsd']))} · Leveraged ${number(ov['leveragedUsers']).toInt()} · CTA ${number(ov['ctaUsers']).toInt()}',
            ),
            style: const TextStyle(color: CinemaColors.muted, fontSize: 11.5),
          ),
          const SizedBox(height: 12),
          if (holdings.isEmpty)
            Text(
              context.tr(
                '暂无已同步实盘持仓，首批用户连入 IBKR 后自动汇总',
                'No synced holdings yet.',
              ),
              style: const TextStyle(color: CinemaColors.faint, fontSize: 12),
            )
          else
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final raw in holdings)
                  Builder(
                    builder: (_) {
                      final h = asMap(raw);
                      final tk = text(h['ticker']);
                      final pct = number(h['holderPct']).toInt();
                      final holders = number(h['holders']).toInt();
                      return Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 7,
                        ),
                        decoration: BoxDecoration(
                          color: CinemaColors.surface2,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color: CinemaColors.mintGlow.withValues(
                              alpha: 0.25,
                            ),
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              tk,
                              style: const TextStyle(
                                color: CinemaColors.text,
                                fontSize: 12.5,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            const SizedBox(width: 6),
                            Text(
                              '$holders户 ($pct%)',
                              style: const TextStyle(
                                color: CinemaColors.mintGlow,
                                fontSize: 11.2,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
              ],
            ),
        ],
      ),
    );
  }

  Widget _buildTopSearchesCard(
    BuildContext context,
    List<dynamic> tickers,
    List<dynamic> gurus,
  ) {
    return CinemaGlassCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            context.tr('访客热搜美股 & 热门大师', 'Top Searched Stocks & Gurus'),
            style: const TextStyle(
              color: CinemaColors.text,
              fontSize: 14.2,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            context.tr(
              '直接反映 X 粉丝最想看哪只票的财报与机构动向，反哺内容选题',
              'Shows exact tickers & gurus users look up — fuel for your X posts & alerts',
            ),
            style: const TextStyle(color: CinemaColors.muted, fontSize: 11.5),
          ),
          const SizedBox(height: 12),
          if (tickers.isEmpty && gurus.isEmpty)
            Text(
              context.tr(
                '暂无搜索记录，放量引流后实时汇总热搜榜',
                'No lookup events yet in this window.',
              ),
              style: const TextStyle(color: CinemaColors.faint, fontSize: 12),
            )
          else ...[
            if (tickers.isNotEmpty)
              Wrap(
                spacing: 7,
                runSpacing: 7,
                children: [
                  for (final raw in tickers.take(12))
                    Builder(
                      builder: (_) {
                        final t = asMap(raw);
                        return Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 9,
                            vertical: 6,
                          ),
                          decoration: BoxDecoration(
                            color: CinemaColors.sky.withValues(alpha: 0.11),
                            borderRadius: BorderRadius.circular(9),
                            border: Border.all(
                              color: CinemaColors.sky.withValues(alpha: 0.30),
                            ),
                          ),
                          child: Text(
                            '${text(t['symbol'])} · ${number(t['views']).toInt()}',
                            style: const TextStyle(
                              color: CinemaColors.sky,
                              fontSize: 12,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        );
                      },
                    ),
                ],
              ),
            if (gurus.isNotEmpty) ...[
              const SizedBox(height: 12),
              Text(
                context.tr('热门大师档案', 'Top Viewed Gurus'),
                style: const TextStyle(
                  color: CinemaColors.muted,
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 6),
              Wrap(
                spacing: 7,
                runSpacing: 7,
                children: [
                  for (final raw in gurus.take(8))
                    Builder(
                      builder: (_) {
                        final g = asMap(raw);
                        return Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 9,
                            vertical: 5,
                          ),
                          decoration: BoxDecoration(
                            color: CinemaColors.amber.withValues(alpha: 0.11),
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(
                              color: CinemaColors.amber.withValues(alpha: 0.30),
                            ),
                          ),
                          child: Text(
                            '${text(g['guru'])} (${number(g['views']).toInt()})',
                            style: const TextStyle(
                              color: CinemaColors.amber,
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        );
                      },
                    ),
                ],
              ),
            ],
          ],
        ],
      ),
    );
  }

  Widget _buildMonetizationReadinessCard(
    BuildContext context,
    Map<String, dynamic> readiness,
    Map<String, dynamic> ov,
  ) {
    final ready = readiness['readyForProLaunch'] == true;
    final gauges = [
      (
        context.tr('周活跃规模 (WAU)', 'Weekly Active (WAU)'),
        number(readiness['currentWau']),
        math.max(1.0, number(readiness['targetWau'])),
        '${number(readiness['currentWau']).toInt()} / ${number(readiness['targetWau']).toInt()}',
        CinemaColors.mintGlow,
      ),
      (
        context.tr('回头客占比', 'Returning Rate'),
        number(readiness['currentReturningPct']),
        math.max(1.0, number(readiness['targetReturningPct'])),
        '${number(readiness['currentReturningPct']).toStringAsFixed(1)}% / ${number(readiness['targetReturningPct']).toInt()}%',
        CinemaColors.sky,
      ),
      (
        context.tr('已连 IBKR 或设退休规划', 'Linked IBKR / Planned'),
        number(readiness['currentLinkedOrPlanned']),
        math.max(1.0, number(readiness['targetLinkedOrPlanned'])),
        '${number(readiness['currentLinkedOrPlanned']).toInt()} / ${number(readiness['targetLinkedOrPlanned']).toInt()}',
        CinemaColors.amber,
      ),
      (
        context.tr('准付费高意向池 (PQL)', 'High-Intent PQL Pool'),
        number(readiness['currentPql']),
        math.max(1.0, number(readiness['targetPql'])),
        '${number(readiness['currentPql']).toInt()} / ${number(readiness['targetPql']).toInt()}',
        CinemaColors.lilac,
      ),
    ];

    return CinemaGlassCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 10,
            runSpacing: 6,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                context.tr('成熟收费准备度体检', 'Monetization Readiness Scorecard'),
                style: const TextStyle(
                  color: CinemaColors.text,
                  fontSize: 14.5,
                  fontWeight: FontWeight.w800,
                ),
              ),
              CinemaStatusBeacon(
                label: ready
                    ? context.tr('可试水早鸟 Pro (\$99/年)', 'Ready for Early-Bird Pro')
                    : context.tr(
                        '早期免费会员已发 ${number(ov['foundingMembers']).toInt()} / ${number(ov['foundingCap']).toInt()}',
                        'Founding Seats ${number(ov['foundingMembers']).toInt()} / ${number(ov['foundingCap']).toInt()}',
                      ),
                color: ready ? CinemaColors.mintGlow : CinemaColors.amber,
                compact: true,
              ),
            ],
          ),
          const SizedBox(height: 14),
          LayoutBuilder(
            builder: (ctx, c) {
              final cols = c.maxWidth >= 760 ? 2 : 1;
              final w = (c.maxWidth - (cols - 1) * 14) / cols;
              return Wrap(
                spacing: 14,
                runSpacing: 12,
                children: [
                  for (final g in gauges)
                    SizedBox(
                      width: w,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  g.$1,
                                  style: const TextStyle(
                                    color: CinemaColors.text,
                                    fontSize: 12.2,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                              Text(
                                g.$4,
                                style: TextStyle(
                                  color: g.$5,
                                  fontSize: 12.2,
                                  fontWeight: FontWeight.w800,
                                  fontFeatures: const [
                                    FontFeature.tabularFigures(),
                                  ],
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          ClipRRect(
                            borderRadius: BorderRadius.circular(999),
                            child: Container(
                              height: 8,
                              color: CinemaColors.surface2,
                              alignment: Alignment.centerLeft,
                              child: FractionallySizedBox(
                                widthFactor: (g.$2 / g.$3).clamp(0.03, 1.0),
                                child: Container(color: g.$5),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              );
            },
          ),
        ],
      ),
    );
  }

  // ===========================================================================
  // TAB 3: UNIFIED USER CRM + READ-ONLY PORTFOLIO & GOALS INSPECTOR
  // ===========================================================================
  Widget _buildUsersTab(
    BuildContext context,
    Map<String, dynamic> data,
    bool compact,
  ) {
    final ov = asMap(data['overview']);
    final allUsers = asList(data['users']).map(asMap).toList();
    final q = _userSearchCtrl.text.trim().toLowerCase();

    final filtered = allUsers.where((u) {
      if (_segmentFilter == 'returning' && u['isReturning'] != true) {
        return false;
      }
      if (_segmentFilter == 'ibkr' && u['isLinked'] != true) return false;
      if (_segmentFilter == 'goals' && u['hasGoals'] != true) return false;
      if (_segmentFilter == 'new_7d' && u['isNew7d'] != true) return false;
      if (_segmentFilter == 'risk' && text(u['segment']) != 'one_day_risk') {
        return false;
      }
      if (q.isNotEmpty) {
        final holdingsStr = asList(u['topHoldings'])
            .map((h) => text(asMap(h)['ticker']))
            .join(' ')
            .toLowerCase();
        final hay =
            '${text(u['name'])} ${text(u['email'])} $holdingsStr'.toLowerCase();
        if (!hay.contains(q)) return false;
      }
      return true;
    }).toList();

    final selectedSummary = filtered.firstWhere(
      (u) => text(u['userHash']) == _selectedUserHash,
      orElse: () => allUsers.firstWhere(
        (u) => text(u['userHash']) == _selectedUserHash,
        orElse: () => filtered.isNotEmpty ? filtered.first : <String, dynamic>{},
      ),
    );

    final filterPills = [
      ('all', context.tr('全部 (${allUsers.length})', 'All (${allUsers.length})')),
      (
        'returning',
        context.tr(
          '回头客 (${number(ov['returningUsers']).toInt()})',
          'Returning (${number(ov['returningUsers']).toInt()})',
        ),
      ),
      (
        'ibkr',
        context.tr(
          '已连 IBKR (${number(ov['ibkrLinked']).toInt()})',
          'IBKR (${number(ov['ibkrLinked']).toInt()})',
        ),
      ),
      (
        'goals',
        context.tr(
          '设了规划 (${number(ov['goalConfigured']).toInt()})',
          'Planned (${number(ov['goalConfigured']).toInt()})',
        ),
      ),
      (
        'new_7d',
        context.tr(
          '近 7 天新客 (${number(ov['newLast7d']).toInt()})',
          'New 7d (${number(ov['newLast7d']).toInt()})',
        ),
      ),
      ('risk', context.tr('仅看一次', '1-Day Only')),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // SUMMARY STRIP
        Wrap(
          spacing: 10,
          runSpacing: 10,
          children: [
            SizedBox(
              width: compact ? 155 : 180,
              child: CinemaKpiPill(
                label: context.tr('总注册用户', 'Registered Users'),
                value: '${number(ov['registeredUsers']).toInt()}',
                accent: CinemaColors.text,
              ),
            ),
            SizedBox(
              width: compact ? 155 : 180,
              child: CinemaKpiPill(
                label: context.tr('已连 IBKR 实盘', 'IBKR Linked'),
                value: '${number(ov['ibkrLinked']).toInt()}',
                accent: CinemaColors.mintGlow,
              ),
            ),
            SizedBox(
              width: compact ? 155 : 180,
              child: CinemaKpiPill(
                label: context.tr('已设退休规划', 'Retirement Plans'),
                value: '${number(ov['goalConfigured']).toInt()}',
                accent: CinemaColors.sky,
              ),
            ),
            SizedBox(
              width: compact ? 155 : 180,
              child: CinemaKpiPill(
                label: context.tr('多日回头客', 'Returning Users'),
                value: '${number(ov['returningUsers']).toInt()}',
                accent: CinemaColors.amber,
              ),
            ),
            SizedBox(
              width: compact ? 165 : 200,
              child: CinemaKpiPill(
                label: context.tr('合计追踪净资产', 'Total Tracked NAV'),
                value: _fmtUsd(number(ov['totalAumUsd'])),
                accent: CinemaColors.mintGlow,
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),

        // FILTER PILLS + SEARCH
        Wrap(
          spacing: 8,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            for (final fp in filterPills)
              InkWell(
                borderRadius: BorderRadius.circular(999),
                onTap: () => setState(() => _segmentFilter = fp.$1),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 11,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: _segmentFilter == fp.$1
                        ? CinemaColors.text
                        : CinemaColors.surface1,
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(
                      color: _segmentFilter == fp.$1
                          ? CinemaColors.text
                          : CinemaColors.border,
                    ),
                  ),
                  child: Text(
                    fp.$2,
                    style: TextStyle(
                      color: _segmentFilter == fp.$1
                          ? CinemaColors.bgDeep
                          : CinemaColors.muted,
                      fontSize: 11.8,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
            SizedBox(
              width: compact ? double.infinity : 250,
              height: 34,
              child: TextField(
                controller: _userSearchCtrl,
                onChanged: (_) => setState(() {}),
                style: const TextStyle(color: CinemaColors.text, fontSize: 12.5),
                decoration: InputDecoration(
                  isDense: true,
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 8,
                  ),
                  prefixIcon: const Icon(
                    Icons.search_rounded,
                    size: 16,
                    color: CinemaColors.muted,
                  ),
                  hintText: context.tr('搜邮箱 / 昵称 / 持仓标的', 'Search email / ticker'),
                  hintStyle: const TextStyle(
                    color: CinemaColors.faint,
                    fontSize: 12,
                  ),
                  filled: true,
                  fillColor: CinemaColors.surface1,
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10),
                    borderSide: const BorderSide(color: CinemaColors.border),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10),
                    borderSide: const BorderSide(color: CinemaColors.mintGlow),
                  ),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),

        // MASTER-DETAIL USER LIST + 360° PORTFOLIO INSPECTOR
        if (!compact)
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                flex: 5,
                child: _buildUserListCard(context, filtered),
              ),
              const SizedBox(width: 14),
              Expanded(
                flex: 6,
                child: _buildUserDetailCard(context, selectedSummary),
              ),
            ],
          )
        else ...[
          _buildUserListCard(context, filtered),
          const SizedBox(height: 14),
          _buildUserDetailCard(context, selectedSummary),
        ],
      ],
    );
  }

  Widget _buildUserListCard(
    BuildContext context,
    List<Map<String, dynamic>> users,
  ) {
    return CinemaGlassCard(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            context.tr('用户列表（点选查看行为与完整持仓）', 'Users (Tap to Inspect)'),
            style: const TextStyle(
              color: CinemaColors.text,
              fontSize: 13.5,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 10),
          if (users.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 28),
              child: Center(
                child: Text(
                  context.tr('当前筛选下没有用户', 'No matching users.'),
                  style: const TextStyle(color: CinemaColors.muted),
                ),
              ),
            )
          else
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 620),
              child: ListView.separated(
                shrinkWrap: true,
                primary: false,
                itemCount: users.length,
                separatorBuilder: (_, _) => const SizedBox(height: 8),
                itemBuilder: (ctx, i) {
                  final u = users[i];
                  final hash = text(u['userHash']);
                  final selected = hash == _selectedUserHash;
                  final seg = _segmentMeta(ctx, text(u['segment']));
                  final nav = number(u['navUsd']);
                  final beh = asMap(u['behavior']);
                  final goals = asMap(u['goals']);
                  final topH = asList(u['topHoldings']);
                  return InkWell(
                    borderRadius: BorderRadius.circular(12),
                    onTap: () => unawaited(_loadUserDetail(hash)),
                    child: Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: selected
                            ? CinemaColors.mintGlow.withValues(alpha: 0.09)
                            : CinemaColors.surface2.withValues(alpha: 0.65),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: selected
                              ? CinemaColors.mintGlow.withValues(alpha: 0.65)
                              : CinemaColors.border,
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  text(u['name'], text(u['email'])),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    color: CinemaColors.text,
                                    fontSize: 13.2,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 6),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 7,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: seg.$2.withValues(alpha: 0.14),
                                  borderRadius: BorderRadius.circular(999),
                                  border: Border.all(
                                    color: seg.$2.withValues(alpha: 0.4),
                                  ),
                                ),
                                child: Text(
                                  seg.$1,
                                  style: TextStyle(
                                    color: seg.$2,
                                    fontSize: 10.2,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          if (text(u['email']).isNotEmpty &&
                              text(u['email']) != text(u['name']))
                            Padding(
                              padding: const EdgeInsets.only(top: 2),
                              child: Text(
                                text(u['email']),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: CinemaColors.faint,
                                  fontSize: 11.2,
                                ),
                              ),
                            ),
                          const SizedBox(height: 8),
                          Wrap(
                            spacing: 10,
                            runSpacing: 4,
                            children: [
                              Text(
                                'NAV ${_fmtUsd(nav)}',
                                style: TextStyle(
                                  color: nav > 0
                                      ? CinemaColors.mintGlow
                                      : CinemaColors.muted,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w800,
                                  fontFeatures: const [
                                    FontFeature.tabularFigures(),
                                  ],
                                ),
                              ),
                              if (number(u['accountCount']).toInt() > 0)
                                Text(
                                  'IBKR ×${number(u['accountCount']).toInt()}',
                                  style: const TextStyle(
                                    color: CinemaColors.sky,
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              if (goals['configured'] == true &&
                                  number(goals['targetRetirementNavUsd']) > 0)
                                Text(
                                  context.tr(
                                    '目标 ${_fmtUsd(number(goals['targetRetirementNavUsd']))}',
                                    'Goal ${_fmtUsd(number(goals['targetRetirementNavUsd']))}',
                                  ),
                                  style: const TextStyle(
                                    color: CinemaColors.amber,
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              Text(
                                context.tr(
                                  '活跃 ${number(beh['activeDays']).toInt()}天 · ${_fmtShortTime(text(u['lastSeenAt']), ctx)}',
                                  '${number(beh['activeDays']).toInt()}d active · ${_fmtShortTime(text(u['lastSeenAt']), ctx)}',
                                ),
                                style: const TextStyle(
                                  color: CinemaColors.muted,
                                  fontSize: 11.2,
                                ),
                              ),
                            ],
                          ),
                          if (topH.isNotEmpty) ...[
                            const SizedBox(height: 7),
                            Wrap(
                              spacing: 5,
                              runSpacing: 5,
                              children: [
                                for (final rawH in topH.take(5))
                                  Builder(
                                    builder: (_) {
                                      final h = asMap(rawH);
                                      return Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 6,
                                          vertical: 2,
                                        ),
                                        decoration: BoxDecoration(
                                          color: CinemaColors.surface1,
                                          borderRadius: BorderRadius.circular(6),
                                          border: Border.all(
                                            color: CinemaColors.border,
                                          ),
                                        ),
                                        child: Text(
                                          '${text(h['ticker'])} ${number(h['weightPct']).toStringAsFixed(0)}%',
                                          style: const TextStyle(
                                            color: CinemaColors.muted,
                                            fontSize: 10.5,
                                            fontWeight: FontWeight.w700,
                                          ),
                                        ),
                                      );
                                    },
                                  ),
                              ],
                            ),
                          ],
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildUserDetailCard(
    BuildContext context,
    Map<String, dynamic> summary,
  ) {
    if (summary.isEmpty) {
      return CinemaGlassCard(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 42),
          child: Center(
            child: Text(
              context.tr('请选择左侧一位用户查看其组合与行为画像', 'Select a user to inspect.'),
              style: const TextStyle(color: CinemaColors.muted),
            ),
          ),
        ),
      );
    }

    final hash = text(summary['userHash']);
    final beh = asMap(summary['behavior']);
    final detailGoals = asMap(_selectedDetail?['goals']).isNotEmpty
        ? asMap(_selectedDetail?['goals'])
        : asMap(summary['goals']);
    final portfolio = asMap(_selectedDetail?['portfolio']);
    final holdings = _extractHoldingsFromDetail(portfolio, summary);

    return CinemaGlassCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      text(summary['name'], text(summary['email'])),
                      style: const TextStyle(
                        color: CinemaColors.text,
                        fontSize: 16.5,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${text(summary['email'])} · ${context.tr('只读透视（凭证全程加密隔离）', 'Read-only view (credentials encrypted)')}',
                      style: const TextStyle(
                        color: CinemaColors.faint,
                        fontSize: 11.2,
                      ),
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: context.tr('刷新该用户最新组合', 'Refresh portfolio'),
                onPressed: _detailLoading
                    ? null
                    : () => unawaited(
                        _loadUserDetail(hash, forceRefresh: true),
                      ),
                icon: const Icon(
                  Icons.sync_rounded,
                  size: 18,
                  color: CinemaColors.mintGlow,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),

          // A. BEHAVIOR PROFILE STRIP
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: CinemaColors.surface2.withValues(alpha: 0.7),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: CinemaColors.border),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  context.tr('用户活跃与行为画像', 'Behavior & Habit Profile'),
                  style: const TextStyle(
                    color: CinemaColors.mintGlow,
                    fontSize: 11.5,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 16,
                  runSpacing: 8,
                  children: [
                    _miniStat(
                      context.tr('活跃天数', 'Active Days'),
                      '${number(beh['activeDays']).toInt()} 天',
                    ),
                    _miniStat(
                      context.tr('交互次数', 'Events'),
                      '${number(beh['totalEvents']).toInt()}',
                    ),
                    _miniStat(
                      context.tr('来源 / 设备', 'Source / Device'),
                      text(beh['campaign']).isNotEmpty
                          ? '${_channelLabel(context, text(beh['source'], 'direct'))} · ${text(beh['campaign'])} · ${_deviceLabel(context, text(beh['device']))}'
                          : '${_channelLabel(context, text(beh['source'], 'direct'))} · ${_deviceLabel(context, text(beh['device']))}',
                    ),
                    _miniStat(
                      context.tr('最近来访', 'Last Seen'),
                      _fmtShortTime(text(summary['lastSeenAt']), context),
                    ),
                    _miniStat(
                      context.tr('周五周报', 'Friday Digest'),
                      detailGoals['weeklyDigestEnabled'] == true
                          ? context.tr('已开启', 'On')
                          : context.tr('未开', 'Off'),
                    ),
                  ],
                ),
                if (asList(beh['recentTickers']).isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Text(
                    '${context.tr('最近搜索股票：', 'Recent lookups: ')}${asList(beh['recentTickers']).join(' · ')}',
                    style: const TextStyle(
                      color: CinemaColors.sky,
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 12),

          // B. RETIREMENT GOALS SNAPSHOT
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: CinemaColors.surface2.withValues(alpha: 0.7),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: CinemaColors.border),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  context.tr('退休与财富规划参数', 'Retirement & Savings Plan'),
                  style: const TextStyle(
                    color: CinemaColors.amber,
                    fontSize: 11.5,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 8),
                if (detailGoals['configured'] != true)
                  Text(
                    context.tr('该用户尚未保存退休规划参数', 'No retirement plan saved yet.'),
                    style: const TextStyle(
                      color: CinemaColors.faint,
                      fontSize: 12,
                    ),
                  )
                else
                  Wrap(
                    spacing: 16,
                    runSpacing: 8,
                    children: [
                      _miniStat(
                        context.tr('年龄 → 退休', 'Age → Retire'),
                        '${number(detailGoals['age']).toInt()} → ${number(detailGoals['targetRetireAge']).toInt()}',
                      ),
                      _miniStat(
                        context.tr('年入金计划', 'Annual Deposit'),
                        _fmtUsd(number(detailGoals['annualDepositTargetUsd'])),
                      ),
                      _miniStat(
                        context.tr('退休目标', 'Target NAV'),
                        _fmtUsd(number(detailGoals['targetRetirementNavUsd'])),
                      ),
                      _miniStat(
                        context.tr('退休年花', 'Annual Spend'),
                        _fmtUsd(number(detailGoals['annualExpenseUsd'])),
                      ),
                      if (number(detailGoals['depositStopYear']).toInt() > 0)
                        _miniStat(
                          context.tr('停投年份', 'Stop Year'),
                          '${number(detailGoals['depositStopYear']).toInt()}',
                        ),
                    ],
                  ),
              ],
            ),
          ),
          const SizedBox(height: 12),

          // C. LIVE PORTFOLIO HOLDINGS (READ-ONLY)
          Row(
            children: [
              Expanded(
                child: Text(
                  context.tr('实盘组合与持仓明细', 'Portfolio Holdings (Read-Only)'),
                  style: const TextStyle(
                    color: CinemaColors.text,
                    fontSize: 13.5,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              Text(
                'NAV ${_fmtUsd(number(summary['navUsd']))} · ${number(summary['leverage']).toStringAsFixed(2)}x · CTA ${number(summary['ctaPct']).toStringAsFixed(1)}%',
                style: const TextStyle(
                  color: CinemaColors.mintGlow,
                  fontSize: 11.8,
                  fontWeight: FontWeight.w800,
                  fontFeatures: [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          if (_detailLoading)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 20),
              child: Center(
                child: SizedBox(
                  width: 22,
                  height: 22,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: CinemaColors.mintGlow,
                  ),
                ),
              ),
            )
          else if (_detailError != null)
            Text(
              _detailError!,
              style: const TextStyle(color: CinemaColors.coral, fontSize: 12),
            )
          else if (holdings.isEmpty)
            Text(
              context.tr(
                '尚未同步 IBKR 持仓（可重点引导该用户完成 30 秒建档或连只读 Flex）',
                'No IBKR holdings synced yet.',
              ),
              style: const TextStyle(color: CinemaColors.faint, fontSize: 12),
            )
          else
            Column(
              children: [
                for (int i = 0; i < math.min(12, holdings.length); i++) ...[
                  if (i > 0)
                    const Divider(color: CinemaColors.border, height: 1),
                  Builder(
                    builder: (_) {
                      final h = holdings[i];
                      final tk = text(h['ticker']);
                      final mv = number(h['marketValueUsd']);
                      final w = number(h['weightPct']);
                      final pnl = nullableNumber(h['unrealizedPnlPct']);
                      return Padding(
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        child: Row(
                          children: [
                            SizedBox(
                              width: 72,
                              child: Text(
                                tk,
                                style: const TextStyle(
                                  color: CinemaColors.text,
                                  fontSize: 12.8,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                            Expanded(
                              child: ClipRRect(
                                borderRadius: BorderRadius.circular(999),
                                child: Container(
                                  height: 6,
                                  color: CinemaColors.surface2,
                                  alignment: Alignment.centerLeft,
                                  child: FractionallySizedBox(
                                    widthFactor: (w / 100.0).clamp(0.03, 1.0),
                                    child: Container(
                                      color: tk == 'DBMF' || tk == 'KMLM'
                                          ? CinemaColors.sky
                                          : CinemaColors.mintGlow,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(width: 10),
                            SizedBox(
                              width: 52,
                              child: Text(
                                '${w.toStringAsFixed(1)}%',
                                textAlign: TextAlign.right,
                                style: const TextStyle(
                                  color: CinemaColors.muted,
                                  fontSize: 11.8,
                                  fontWeight: FontWeight.w700,
                                  fontFeatures: [FontFeature.tabularFigures()],
                                ),
                              ),
                            ),
                            SizedBox(
                              width: 74,
                              child: Text(
                                _fmtUsd(mv),
                                textAlign: TextAlign.right,
                                style: const TextStyle(
                                  color: CinemaColors.text,
                                  fontSize: 12.2,
                                  fontWeight: FontWeight.w800,
                                  fontFeatures: [FontFeature.tabularFigures()],
                                ),
                              ),
                            ),
                            if (pnl != null)
                              SizedBox(
                                width: 58,
                                child: Text(
                                  '${pnl >= 0 ? '+' : ''}${pnl.toStringAsFixed(0)}%',
                                  textAlign: TextAlign.right,
                                  style: TextStyle(
                                    color: pnl >= 0
                                        ? CinemaColors.mintGlow
                                        : CinemaColors.coral,
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w800,
                                    fontFeatures: const [
                                      FontFeature.tabularFigures(),
                                    ],
                                  ),
                                ),
                              ),
                          ],
                        ),
                      );
                    },
                  ),
                ],
              ],
            ),
        ],
      ),
    );
  }

  List<Map<String, dynamic>> _extractHoldingsFromDetail(
    Map<String, dynamic> portfolio,
    Map<String, dynamic> summary,
  ) {
    final merged = <String, Map<String, dynamic>>{};
    double navTotal = 0;
    final aas = asList(portfolio['analysisAccounts']);
    if (aas.isNotEmpty) {
      for (final rawAcc in aas) {
        final acc = asMap(rawAcc);
        navTotal += number(acc['reportedNav']);
        for (final rawPos in asList(acc['positions'])) {
          final p = asMap(rawPos);
          final cat = text(p['assetCategory']).toUpperCase();
          if (cat == 'CASH' || cat == 'ACCRUAL') continue;
          final tk = text(p['ticker'], text(p['symbol'])).toUpperCase();
          if (tk.isEmpty || tk.startsWith('CASH') || tk.endsWith('.ACCRUAL')) {
            continue;
          }
          final fx = nullableNumber(p['fxRateToBase']) ?? 1.0;
          final safeFx = fx > 0 ? fx : 1.0;
          final rawMv = p['marketValueBase'] ??
              p['marketValue'] ??
              p['positionValue'] ??
              p['value'];
          final mv = rawMv != null
              ? number(rawMv)
              : number(p['localValue']) * safeFx;
          if (mv <= 0) continue;
          final rawCost = p['costBasisBase'] ?? p['costBasis'];
          final cost = rawCost != null
              ? number(rawCost)
              : number(p['costBasisMoney']) * safeFx;
          final cur = merged.putIfAbsent(
            tk,
            () => {'ticker': tk, 'marketValueUsd': 0.0, 'costBasisUsd': 0.0},
          );
          cur['marketValueUsd'] = number(cur['marketValueUsd']) + mv;
          cur['costBasisUsd'] = number(cur['costBasisUsd']) + cost;
        }
      }
    }
    if (merged.isEmpty) {
      for (final rawH in asList(portfolio['holdings'])) {
        final h = asMap(rawH);
        final cat = text(h['assetCategory'], text(h['sector'])).toUpperCase();
        if (cat == 'CASH' || cat == 'ACCRUAL') continue;
        final tk = text(h['ticker'], text(h['symbol'])).toUpperCase();
        if (tk.isEmpty || tk.startsWith('CASH') || tk.endsWith('.ACCRUAL')) {
          continue;
        }
        final fx = nullableNumber(h['fxRateToBase']) ?? 1.0;
        final safeFx = fx > 0 ? fx : 1.0;
        final rawMv = h['marketValueUsd'] ?? h['marketValue'] ?? h['value'];
        final mv = rawMv != null
            ? number(rawMv)
            : number(h['localValue']) * safeFx;
        if (mv <= 0) continue;
        final cost = number(h['costBasis'] ?? h['costBasisBase']);
        final cur = merged.putIfAbsent(
          tk,
          () => {'ticker': tk, 'marketValueUsd': 0.0, 'costBasisUsd': 0.0},
        );
        cur['marketValueUsd'] = number(cur['marketValueUsd']) + mv;
        cur['costBasisUsd'] = number(cur['costBasisUsd']) + cost;
      }
    }
    if (merged.isEmpty) {
      return asList(summary['topHoldings']).map(asMap).toList();
    }
    final denom = navTotal > 0 ? navTotal : number(summary['navUsd']);
    final list = merged.values.map((m) {
      final mv = number(m['marketValueUsd']);
      final cost = number(m['costBasisUsd']);
      return {
        'ticker': m['ticker'],
        'marketValueUsd': mv,
        'weightPct': denom > 0 ? (mv / denom) * 100.0 : 0.0,
        if (cost > 0) 'unrealizedPnlPct': ((mv - cost) / cost) * 100.0,
      };
    }).toList()
      ..sort(
        (a, b) =>
            number(b['marketValueUsd']).compareTo(number(a['marketValueUsd'])),
      );
    return list;
  }

  Widget _miniStat(String label, String value) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          label,
          style: const TextStyle(color: CinemaColors.faint, fontSize: 10.8),
        ),
        const SizedBox(height: 2),
        Text(
          value,
          style: const TextStyle(
            color: CinemaColors.text,
            fontSize: 12.5,
            fontWeight: FontWeight.w800,
            fontFeatures: [FontFeature.tabularFigures()],
          ),
        ),
      ],
    );
  }

  // ===========================================================================
  // TAB 4: FRIDAY DIGEST SUBSCRIBERS & COMPACT SYSTEM OPS
  // ===========================================================================
  Widget _buildOpsTab(
    BuildContext context,
    Map<String, dynamic> data,
    bool compact,
  ) {
    final digest = asMap(data['digest']);
    final subs = asList(digest['recentSubscribers']);
    final ov = asMap(data['overview']);
    final health = _systemHealth;
    final dbMap = asMap(health?['database']);
    final jobs = asList(health?['jobs']);
    final okJobs = jobs
        .where((j) => text(asMap(j)['status']).toLowerCase() == 'ok')
        .length;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // DIGEST SUBSCRIBERS CARD
        CinemaGlassCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                spacing: 12,
                runSpacing: 8,
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        context.tr('周五自动简报与 AI / MCP 活跃', 'Friday Digest & AI / MCP'),
                        style: const TextStyle(
                          color: CinemaColors.text,
                          fontSize: 15,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        context.tr(
                          '免登录留邮箱的潜在回头客 + 已开启周报的实盘用户',
                          'Email digest leads + signed-in members subscribed to weekly reports',
                        ),
                        style: const TextStyle(
                          color: CinemaColors.muted,
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                  OutlinedButton.icon(
                    onPressed: () => openExternalUrl(
                      apiUri('/api/admin/digest/preview').toString(),
                    ),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: CinemaColors.mintGlow,
                      side: BorderSide(
                        color: CinemaColors.mintGlow.withValues(alpha: 0.45),
                      ),
                    ),
                    icon: const Icon(Icons.visibility_outlined, size: 16),
                    label: Text(context.tr('预览本周简报', 'Preview Digest')),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Wrap(
                spacing: 10,
                runSpacing: 10,
                children: [
                  SizedBox(
                    width: 175,
                    child: CinemaKpiPill(
                      label: context.tr('免登录邮箱订阅', 'Email Subscribers'),
                      value: '${number(digest['active']).toInt()}',
                      subtext: context.tr(
                        '近 7 天 +${number(digest['newLast7d']).toInt()}',
                        '+${number(digest['newLast7d']).toInt()} in 7d',
                      ),
                      accent: CinemaColors.mintGlow,
                    ),
                  ),
                  SizedBox(
                    width: 175,
                    child: CinemaKpiPill(
                      label: context.tr('实盘周报开启', 'Live Digest Opt-In'),
                      value: '${number(ov['digestOptInUsers']).toInt()}',
                      accent: CinemaColors.sky,
                    ),
                  ),
                  SizedBox(
                    width: 190,
                    child: CinemaKpiPill(
                      label: context.tr('Claude / MCP 调用', 'MCP Calls (7d / All)'),
                      value:
                          '${number(ov['mcpCalls7d']).toInt()} / ${number(ov['mcpTotalCalls']).toInt()}',
                      subtext: context.tr(
                        '喂给 AI ${number(ov['copyForClaude30d']).toInt()} 次',
                        '${number(ov['copyForClaude30d']).toInt()} AI handoffs',
                      ),
                      accent: CinemaColors.lilac,
                    ),
                  ),
                ],
              ),
              if (subs.isNotEmpty) ...[
                const SizedBox(height: 14),
                const Divider(color: CinemaColors.border, height: 1),
                const SizedBox(height: 10),
                Text(
                  context.tr('最近订阅邮箱', 'Recent Digest Subscribers'),
                  style: const TextStyle(
                    color: CinemaColors.muted,
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 8),
                for (final raw in subs.take(12))
                  Builder(
                    builder: (_) {
                      final s = asMap(raw);
                      final tickers = asList(s['watchedTickers']).join(', ');
                      return Padding(
                        padding: const EdgeInsets.symmetric(vertical: 5),
                        child: Row(
                          children: [
                            Expanded(
                              child: Text(
                                text(s['email']),
                                style: const TextStyle(
                                  color: CinemaColors.text,
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                            if (tickers.isNotEmpty)
                              Padding(
                                padding: const EdgeInsets.only(right: 10),
                                child: Text(
                                  tickers,
                                  style: const TextStyle(
                                    color: CinemaColors.sky,
                                    fontSize: 11.5,
                                  ),
                                ),
                              ),
                            Text(
                              text(s['locale'], 'zh').toUpperCase(),
                              style: const TextStyle(
                                color: CinemaColors.muted,
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 16),

        // COMPACT 1-CARD SYSTEM HEALTH SUMMARY
        CinemaGlassCard(
          child: Row(
            children: [
              Icon(
                Icons.verified_user_outlined,
                color: _healthLoading
                    ? CinemaColors.muted
                    : CinemaColors.mintGlow,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      context.tr('底层数据库与行情同步状态', 'API & Data Pipeline Health'),
                      style: const TextStyle(
                        color: CinemaColors.text,
                        fontSize: 13.5,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      _healthLoading
                          ? context.tr('正在检测后台服务状态…', 'Checking system health…')
                          : health == null
                          ? context.tr('点击右侧刷新获取状态', 'Tap refresh to check status.')
                          : context.tr(
                              '数据库更新 ${_fmtShortTime(text(dbMap['updatedAt']), context)} · 后台任务正常 $okJobs / ${jobs.length} · 收费开关 ${text(data['billingEnforcementMode'], 'free_open')}',
                              'DB updated ${_fmtShortTime(text(dbMap['updatedAt']), context)} · Jobs $okJobs/${jobs.length} healthy · Mode ${text(data['billingEnforcementMode'], 'free_open')}',
                            ),
                      style: const TextStyle(
                        color: CinemaColors.muted,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ),
              IconButton(
                onPressed: _healthLoading
                    ? null
                    : () => unawaited(_loadHealthIfNeeded(force: true)),
                icon: const Icon(
                  Icons.refresh_rounded,
                  size: 18,
                  color: CinemaColors.muted,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// Interactive Glowing Daily Active (Mint line) vs Returning Visitors (Gold bars) chart.
class _AdminGrowthTrendChart extends StatefulWidget {
  const _AdminGrowthTrendChart({required this.series});
  final List<dynamic> series;

  @override
  State<_AdminGrowthTrendChart> createState() => _AdminGrowthTrendChartState();
}

class _AdminGrowthTrendChartState extends State<_AdminGrowthTrendChart> {
  int? _hoverIdx;

  @override
  Widget build(BuildContext context) {
    final pts = widget.series.map(asMap).toList();
    if (pts.isEmpty) {
      return SizedBox(
        height: 180,
        child: Center(
          child: Text(
            context.tr('暂无趋势数据', 'No daily data yet.'),
            style: const TextStyle(color: CinemaColors.faint),
          ),
        ),
      );
    }

    final activeIdx =
        (_hoverIdx != null && _hoverIdx! >= 0 && _hoverIdx! < pts.length)
        ? _hoverIdx!
        : pts.length - 1;
    final cur = pts[activeIdx];
    final dayLabel = text(cur['day']);
    final tot = number(cur['totalActive']).toInt();
    final ret = number(cur['returningVisitors']).toInt();
    final nw = number(cur['newVisitors']).toInt();
    final retPct = number(cur['returningPct']);
    final evs = number(cur['totalEvents']).toInt();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Live hover readout strip
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
          decoration: BoxDecoration(
            color: CinemaColors.surface2.withValues(alpha: 0.72),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: CinemaColors.border),
          ),
          child: Wrap(
            spacing: 14,
            runSpacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                dayLabel,
                style: const TextStyle(
                  color: CinemaColors.text,
                  fontSize: 12,
                  fontWeight: FontWeight.w800,
                  fontFeatures: [FontFeature.tabularFigures()],
                ),
              ),
              Text(
                context.tr('总活跃 $tot 人', 'Total $tot'),
                style: const TextStyle(
                  color: CinemaColors.mintGlow,
                  fontSize: 12,
                  fontWeight: FontWeight.w800,
                ),
              ),
              Text(
                context.tr(
                  '回头客 $ret 人 (${retPct.toStringAsFixed(0)}%)',
                  'Returning $ret (${retPct.toStringAsFixed(0)}%)',
                ),
                style: const TextStyle(
                  color: CinemaColors.amber,
                  fontSize: 12,
                  fontWeight: FontWeight.w800,
                ),
              ),
              Text(
                context.tr('新访客 $nw 人 · $evs 次交互', 'New $nw · $evs events'),
                style: const TextStyle(
                  color: CinemaColors.muted,
                  fontSize: 11.8,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        SizedBox(
          height: 205,
          child: LayoutBuilder(
            builder: (ctx, c) {
              void updateIdx(double localX) {
                const padL = 36.0;
                const padR = 14.0;
                final plotW = math.max(1.0, c.maxWidth - padL - padR);
                final frac = ((localX - padL) / plotW).clamp(0.0, 1.0);
                final idx = (frac * math.max(1, pts.length - 1)).round().clamp(
                  0,
                  pts.length - 1,
                );
                if (idx != _hoverIdx) setState(() => _hoverIdx = idx);
              }

              return MouseRegion(
                onHover: (e) => updateIdx(e.localPosition.dx),
                onExit: (_) => setState(() => _hoverIdx = null),
                child: GestureDetector(
                  onTapDown: (d) => updateIdx(d.localPosition.dx),
                  onHorizontalDragUpdate: (d) => updateIdx(d.localPosition.dx),
                  child: CustomPaint(
                    size: Size(c.maxWidth, 205),
                    painter: _AdminTrendPainter(
                      points: pts,
                      hoverIdx: _hoverIdx,
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}

class _AdminTrendPainter extends CustomPainter {
  const _AdminTrendPainter({required this.points, required this.hoverIdx});
  final List<Map<String, dynamic>> points;
  final int? hoverIdx;

  @override
  void paint(Canvas canvas, Size size) {
    const padL = 36.0;
    const padR = 14.0;
    const padT = 14.0;
    const padB = 26.0;
    final plotW = math.max(1.0, size.width - padL - padR);
    final plotH = math.max(1.0, size.height - padT - padB);
    final bottomY = padT + plotH;

    double maxVal = 4.0;
    for (final p in points) {
      maxVal = math.max(maxVal, number(p['totalActive']));
    }
    final nice = computeCinemaNiceScale(0, maxVal, targetTicks: 4);
    final yMax = math.max(1.0, nice.max);

    final gridPaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.06)
      ..strokeWidth = 1;
    for (final tick in nice.ticks) {
      final y = bottomY - (tick / yMax) * plotH;
      canvas.drawLine(Offset(padL, y), Offset(size.width - padR, y), gridPaint);
      final tp = TextPainter(
        text: TextSpan(
          text: tick.round().toString(),
          style: const TextStyle(color: CinemaColors.faint, fontSize: 10),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, Offset(padL - tp.width - 6, y - tp.height / 2));
    }

    final n = points.length;
    double xAt(int i) =>
        n <= 1 ? padL + plotW / 2 : padL + (i / (n - 1)) * plotW;
    double yAt(double v) => bottomY - (v.clamp(0.0, yMax) / yMax) * plotH;

    // 1. Returning visitors gold bars
    final barW = math.min(14.0, math.max(3.0, (plotW / math.max(1, n)) * 0.48));
    final barPaint = Paint()
      ..color = CinemaColors.amber.withValues(alpha: 0.45);
    for (int i = 0; i < n; i++) {
      final ret = number(points[i]['returningVisitors']);
      if (ret <= 0) continue;
      final x = xAt(i);
      final y = yAt(ret);
      canvas.drawRRect(
        RRect.fromRectAndCorners(
          Rect.fromLTRB(x - barW / 2, y, x + barW / 2, bottomY),
          topLeft: const Radius.circular(3),
          topRight: const Radius.circular(3),
        ),
        barPaint,
      );
    }

    // 2. Total daily active glowing Mint curve
    final activeOffsets = <Offset>[
      for (int i = 0; i < n; i++)
        Offset(xAt(i), yAt(number(points[i]['totalActive']))),
    ];
    paintCinemaGlowSeries(
      canvas,
      activeOffsets,
      CinemaColors.mintGlow,
      strokeWidth: 2.3,
      fillBottomY: bottomY,
      fillTopAlpha: 0.20,
      terminalDot: true,
    );

    // 3. Sign-up sky dots
    final dotPaint = Paint()..color = CinemaColors.sky;
    for (int i = 0; i < n; i++) {
      final s = number(points[i]['signups']);
      if (s > 0) {
        canvas.drawCircle(Offset(xAt(i), yAt(s)), 3.2, dotPaint);
      }
    }

    // 4. X-axis date labels (start, mid, end)
    final labelIdx = <int>{0, n ~/ 2, n - 1};
    for (final idx in labelIdx) {
      if (idx < 0 || idx >= n) continue;
      final raw = text(points[idx]['day']);
      final short = raw.length >= 10 ? raw.substring(5) : raw;
      final tp = TextPainter(
        text: TextSpan(
          text: short,
          style: const TextStyle(color: CinemaColors.faint, fontSize: 10),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      final x = (xAt(idx) - tp.width / 2).clamp(
        padL,
        size.width - padR - tp.width,
      );
      tp.paint(canvas, Offset(x, bottomY + 7));
    }

    // 5. Hover crosshair
    if (hoverIdx != null && hoverIdx! >= 0 && hoverIdx! < n) {
      final hx = xAt(hoverIdx!);
      final hy = activeOffsets[hoverIdx!].dy;
      canvas.drawLine(
        Offset(hx, padT),
        Offset(hx, bottomY),
        Paint()
          ..color = Colors.white.withValues(alpha: 0.22)
          ..strokeWidth = 1,
      );
      canvas.drawCircle(
        Offset(hx, hy),
        5.5,
        Paint()..color = CinemaColors.mintGlow.withValues(alpha: 0.30),
      );
      canvas.drawCircle(
        Offset(hx, hy),
        3.2,
        Paint()..color = CinemaColors.mintGlow,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _AdminTrendPainter oldDelegate) =>
      oldDelegate.points != points || oldDelegate.hoverIdx != hoverIdx;
}
