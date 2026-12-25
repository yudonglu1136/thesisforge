part of 'main.dart';

/// Tab 1 · Market Pulse (`市场脉搏` — 100% Free, Zero-Login Open Terminal).
/// Inverted above-the-fold hierarchy (Obsidian Terminal v2.0):
///  0. 2-Layer Plain-Language Market Verdict + 3 Universal Temperature Lights
///  1. 40px Zero-Login Friday 30s Market Digest Subscribe Strip
///  2. 38px Single-Row Segmented Tabs:
///     - `macro` (DEFAULT!): US Macro Quality, Net Buyback (ex-SBC) & 4-Factor Return Attribution
///     - `cta`: Institutional CTA Trend (DBMF x KMLM Daily + collapsible Carver 6-Speed EWMAC)
///     - `crisis`: Advanced Hedge Lab (Plan D Crisis Observatory — preserved 100% for power users)
class InvestmentRadarHomePage extends StatefulWidget {
  const InvestmentRadarHomePage({
    super.key,
    required this.api,
    required this.palette,
    required this.asOf,
    required this.isAuthenticated,
    required this.onOpenTickerSnapshot,
    required this.onJumpToFireTab,
    required this.onOpenPortfolioOrLogin,
    this.initialEngine = 'macro',
    this.crisisSelection = const {},
    this.ctaSelection = const {},
    this.onCrisisSelection,
    this.onCtaSelection,
  });

  final ApiClient api;
  final Palette palette;
  final String asOf;
  final bool isAuthenticated;
  final ValueChanged<String> onOpenTickerSnapshot;
  final VoidCallback onJumpToFireTab;
  final VoidCallback onOpenPortfolioOrLogin;
  final String initialEngine; // 'macro' | 'cta' | 'crisis'
  final Map<String, dynamic> crisisSelection;
  final Map<String, dynamic> ctaSelection;
  final ValueChanged<Map<String, dynamic>>? onCrisisSelection;
  final ValueChanged<Map<String, dynamic>>? onCtaSelection;

  @override
  State<InvestmentRadarHomePage> createState() =>
      _InvestmentRadarHomePageState();
}

class _InvestmentRadarHomePageState extends State<InvestmentRadarHomePage> {
  late String _activeEngine = _normalizeEngine(widget.initialEngine);
  Map<String, dynamic>? _verdictPayload;
  bool _showCarverAdvanced = false;

  // 40px Zero-Login Friday Digest Bar state
  final TextEditingController _digestEmailCtrl = TextEditingController();
  bool _digestSubmitting = false;
  bool _digestSubscribed = false;
  String? _digestError;

  String _normalizeEngine(String raw) {
    final clean = raw.trim().toLowerCase();
    if (clean == 'cta' || clean == 'cta_radar' || clean == 'dbmf' || clean == 'dbmf_kmlm') {
      return 'cta';
    }
    if (clean == 'crisis' || clean == 'hedge' || clean == 'pland') {
      return 'crisis';
    }
    return 'macro';
  }

  @override
  void initState() {
    super.initState();
    unawaited(_loadVerdict());
    fireTelemetryEvent('page_view', tab: 'pulse', detail: _activeEngine);
  }

  @override
  void didUpdateWidget(covariant InvestmentRadarHomePage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.initialEngine != widget.initialEngine) {
      _activeEngine = _normalizeEngine(widget.initialEngine);
    }
  }

  @override
  void dispose() {
    _digestEmailCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadVerdict() async {
    try {
      final res = await widget.api.getJson('/api/public/verdict');
      if (!mounted) return;
      setState(() => _verdictPayload = res);
    } catch (_) {}
  }

  Future<void> _subscribeDigest() async {
    final email = _digestEmailCtrl.text.trim();
    if (!email.contains('@') || !email.contains('.')) {
      setState(() {
        _digestError = context.tr('请输入有效邮箱地址', 'Enter a valid email');
      });
      return;
    }
    setState(() {
      _digestSubmitting = true;
      _digestError = null;
    });
    try {
      final res = await http
          .post(
            apiUri('/api/public/digest-subscribe'),
            headers: const {'content-type': 'application/json'},
            body: jsonEncode({
              'email': email,
              'locale': appLanguageCode(context.language),
              'source': 'pulse_home_bar',
            }),
          )
          .timeout(const Duration(seconds: 6));
      if (!mounted) return;
      if (res.statusCode >= 200 && res.statusCode < 300) {
        fireTelemetryEvent('digest_subscribed', tab: 'pulse', detail: 'home_bar');
        setState(() {
          _digestSubmitting = false;
          _digestSubscribed = true;
        });
      } else {
        setState(() {
          _digestSubmitting = false;
          _digestError = context.tr('订阅失败，请稍后重试', 'Subscribe failed, retry');
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _digestSubmitting = false;
          _digestError = context.tr('网络波动，请重试', 'Network error, retry');
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final compact = MediaQuery.sizeOf(context).width < 680;
    final verdict = asMap(_verdictPayload?['verdict']);
    final telemetry = asMap(verdict['telemetry']);

    final tone = text(verdict['tone'], 'mint');
    final toneColor = tone == 'coral'
        ? CinemaColors.coral
        : tone == 'amber'
            ? CinemaColors.amber
            : CinemaColors.mintGlow;

    final badgeText = verdict.isNotEmpty
        ? context.tr(text(verdict['badgeZh']), text(verdict['badgeEn']))
        : context.tr('美股实时脉搏在线', 'Live Market Pulse');
    final headlineText = verdict.isNotEmpty
        ? context.tr(text(verdict['headlineZh']), text(verdict['headlineEn']))
        : context.tr(
            '正在同步美股 PIT 盈利质量、真实净回购、DBMF × KMLM 机构期货持仓与恐慌温度…',
            'Syncing PIT US earnings quality, ex-SBC net buybacks, DBMF x KMLM institutional futures, and volatility gauges…',
          );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // 0. Ultra-Clean 2-Layer Plain-Language Market Verdict + 3 Universal Temperature Lights
        CinemaGlassCard(
          key: const ValueKey('radar-verdict-bar'),
          accentBorder: toneColor.withValues(alpha: 0.35),
          padding: EdgeInsets.symmetric(
            horizontal: compact ? 12 : 16,
            vertical: compact ? 11 : 13,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Expanded(
                    child: Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        CinemaStatusBeacon(label: badgeText, color: toneColor, compact: true),
                        if (!compact && telemetry['vix'] != null)
                          _miniTelemetryChip(
                            '${context.tr('恐慌 VIX', 'VIX')} ${number(telemetry['vix']).toStringAsFixed(1)}',
                            number(telemetry['vix']) >= 25
                                ? CinemaColors.coral
                                : CinemaColors.sky,
                          ),
                        if (!compact && telemetry['dbmfEquityNetPct'] != null)
                          _miniTelemetryChip(
                            '${context.tr('CTA 股指', 'CTA Eq')} ${number(telemetry['dbmfEquityNetPct']) >= 0 ? '+' : ''}${number(telemetry['dbmfEquityNetPct']).toStringAsFixed(0)}%',
                            number(telemetry['dbmfEquityNetPct']) >= 0
                                ? CinemaColors.mintGlow
                                : CinemaColors.coral,
                          ),
                        if (!compact && telemetry['nasdaqNetBuybackPct'] != null)
                          _miniTelemetryChip(
                            '${context.tr('NDX 净回购', 'NDX NetBB')} ${number(telemetry['nasdaqNetBuybackPct']).toStringAsFixed(2)}%',
                            number(telemetry['nasdaqNetBuybackPct']) < 0.50
                                ? CinemaColors.amber
                                : CinemaColors.mintGlow,
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  InkWell(
                    key: const ValueKey('radar-copy-claude-btn'),
                    borderRadius: BorderRadius.circular(7),
                    onTap: () async {
                      final brief = StringBuffer()
                        ..writeln('# ThesisForge Live US Market Pulse')
                        ..writeln('- Source: https://www.thesisforge.tech/?view=pulse')
                        ..writeln('- Remote MCP: https://www.thesisforge.tech/mcp')
                        ..writeln('- Regime: $badgeText')
                        ..writeln('- Summary: $headlineText')
                        ..writeln(
                          '- Telemetry: VIX=${telemetry['vix'] ?? 'N/A'}, 10Y TIPS=${telemetry['dfii10Pct'] ?? 'N/A'}%, DBMF Equity Net=${telemetry['dbmfEquityNetPct'] ?? 'N/A'}%, NDX ex-SBC Net Buyback=${telemetry['nasdaqNetBuybackPct'] ?? 'N/A'}%',
                        )
                        ..writeln(
                          context.tr(
                            '\n请结合以上实时市场脉搏（如已接入 ThesisForge MCP 请同步拉取 get_us_market_pulse 与 get_cta_futures_positioning），帮我评估当前美股风险收益比与定投/对冲仓位建议。',
                            '\nUsing this live US market pulse (and ThesisForge MCP tools get_us_market_pulse & get_cta_futures_positioning if connected), evaluate current US equity risk-reward and tactical allocation posture.',
                          ),
                        );
                      final toast = context.tr(
                        '已复制今日大盘脉搏与提示词，直接发给 Claude！',
                        'Copied live market pulse & prompt for Claude!',
                      );
                      final messenger = ScaffoldMessenger.maybeOf(context);
                      await Clipboard.setData(
                        ClipboardData(text: brief.toString()),
                      );
                      fireTelemetryEvent(
                        'copy_for_claude',
                        tab: 'pulse',
                        detail: 'verdict_bar',
                      );
                      if (!mounted) return;
                      messenger?.showSnackBar(
                        SnackBar(
                          duration: const Duration(seconds: 2),
                          content: Text(toast),
                        ),
                      );
                    },
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: CinemaColors.lilac.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(7),
                        border: Border.all(
                          color: CinemaColors.lilac.withValues(alpha: 0.42),
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            Icons.auto_awesome_rounded,
                            size: 12,
                            color: CinemaColors.lilac,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            context.tr('喂给 Claude', 'Ask Claude'),
                            style: const TextStyle(
                              color: CinemaColors.lilac,
                              fontSize: 11,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
              if (compact &&
                  (telemetry['vix'] != null ||
                      telemetry['dbmfEquityNetPct'] != null ||
                      telemetry['nasdaqNetBuybackPct'] != null)) ...[
                const SizedBox(height: 7),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    if (telemetry['vix'] != null)
                      _miniTelemetryChip(
                        '${context.tr('恐慌 VIX', 'VIX')} ${number(telemetry['vix']).toStringAsFixed(1)}',
                        number(telemetry['vix']) >= 25
                            ? CinemaColors.coral
                            : CinemaColors.sky,
                      ),
                    if (telemetry['dbmfEquityNetPct'] != null)
                      _miniTelemetryChip(
                        '${context.tr('CTA 股指', 'CTA Eq')} ${number(telemetry['dbmfEquityNetPct']) >= 0 ? '+' : ''}${number(telemetry['dbmfEquityNetPct']).toStringAsFixed(0)}%',
                        number(telemetry['dbmfEquityNetPct']) >= 0
                            ? CinemaColors.mintGlow
                            : CinemaColors.coral,
                      ),
                    if (telemetry['nasdaqNetBuybackPct'] != null)
                      _miniTelemetryChip(
                        '${context.tr('NDX 净回购', 'NDX NetBB')} ${number(telemetry['nasdaqNetBuybackPct']).toStringAsFixed(2)}%',
                        number(telemetry['nasdaqNetBuybackPct']) < 0.50
                            ? CinemaColors.amber
                            : CinemaColors.mintGlow,
                      ),
                  ],
                ),
              ],
              const SizedBox(height: 8),
              Text(
                headlineText,
                style: const TextStyle(
                  color: CinemaColors.text,
                  fontSize: 13.5,
                  fontWeight: FontWeight.w600,
                  height: 1.45,
                ),
              ),
            ],
          ),
        ),

        // 1. 40px Zero-Login Friday 30s Market Digest Capture Bar (Guests Only)
        if (!widget.isAuthenticated && !_digestSubscribed) ...[
          const SizedBox(height: 10),
          Container(
            key: const ValueKey('pulse-digest-bar'),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: CinemaColors.surface1,
              borderRadius: BorderRadius.circular(11),
              border: Border.all(
                color: CinemaColors.mintGlow.withValues(alpha: 0.25),
              ),
            ),
            child: compact
                ? Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          const Icon(
                            Icons.mail_outline_rounded,
                            size: 15,
                            color: CinemaColors.mintGlow,
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              context.tr(
                                '周五收盘 30 秒免费简报：净回购 · CTA 翻转 · 大师 13F',
                                'Free Friday 30s Brief: Net Buyback · CTA Flips · 13F Moves',
                              ),
                              style: const TextStyle(
                                color: CinemaColors.text,
                                fontSize: 11.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          Expanded(child: _digestInput()),
                          const SizedBox(width: 8),
                          _digestButton(),
                        ],
                      ),
                      if (_digestError != null) ...[
                        const SizedBox(height: 4),
                        Text(
                          _digestError!,
                          style: const TextStyle(
                            color: CinemaColors.coral,
                            fontSize: 11,
                          ),
                        ),
                      ],
                    ],
                  )
                : Row(
                    children: [
                      const Icon(
                        Icons.mail_outline_rounded,
                        size: 16,
                        color: CinemaColors.mintGlow,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          context.tr(
                            '免登录免费订阅「周五收盘 30 秒简报」：美股估值温度 · CTA 仓位翻转 · 大师 13F 调仓',
                            'Free Friday 30s Brief (No Login): US Valuation Pulse · CTA Flips · Guru 13F Moves',
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: CinemaColors.text,
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      SizedBox(width: 215, child: _digestInput()),
                      const SizedBox(width: 8),
                      _digestButton(),
                    ],
                  ),
          ),
        ] else if (_digestSubscribed) ...[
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
            child: Row(
              children: [
                const Icon(
                  Icons.check_circle_outline_rounded,
                  size: 16,
                  color: CinemaColors.mintGlow,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    context.tr(
                      '已订阅周五收盘 30 秒免费简报！您随时可一键退订。',
                      'Subscribed to the Free Friday 30s Market Brief! Unsubscribe anytime.',
                    ),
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
        ],
        const SizedBox(height: 12),

        // 2. Crisp 38px Single-Row Segmented Tabs (Default = Universal Macro Quality & Buybacks!)
        CinemaSegmentedTabs(
          selected: _activeEngine,
          items: [
            (
              id: 'macro',
              icon: Icons.bar_chart_rounded,
              label: context.tr('宏观质量与净回购', 'Macro & Net Buybacks'),
            ),
            (
              id: 'cta',
              icon: Icons.waves_rounded,
              label: context.tr('机构 CTA 趋势 (DBMF×KMLM)', 'CTA Trends (DBMF×KMLM)'),
            ),
            (
              id: 'crisis',
              icon: Icons.shield_outlined,
              label: context.tr('进阶对冲实验室 (Plan D)', 'Hedge Lab (Plan D)'),
            ),
          ],
          onSelected: (next) {
            setState(() => _activeEngine = next);
            fireTelemetryEvent('pulse_subtab_switch', tab: 'pulse', detail: next);
          },
        ),
        const SizedBox(height: 12),

        // 3. Active Engine Content
        if (_activeEngine == 'macro')
          UsMarketQualityGaugePanel(
            api: widget.api,
            onJumpToFireTab: widget.onJumpToFireTab,
            onOpenTicker: widget.onOpenTickerSnapshot,
          )
        else if (_activeEngine == 'cta') ...[
          DbmfKmlmDailyPanel(api: widget.api),
          const SizedBox(height: 12),
          // Collapsible Advanced Carver 6-Speed EWMAC Drawer (zero top-level clutter!)
          CinemaGlassCard(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                InkWell(
                  key: const ValueKey('pulse-carver-toggle'),
                  borderRadius: BorderRadius.circular(9),
                  onTap: () =>
                      setState(() => _showCarverAdvanced = !_showCarverAdvanced),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Row(
                      children: [
                        const Icon(
                          Icons.tune_rounded,
                          size: 16,
                          color: CinemaColors.mintGlow,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            context.tr(
                              '自建 CTA 资金流雷达：未来 1–2 周机构自动买/卖盘测算与逼空拐点（SPY / QQQ）',
                              'Custom CTA Flow Radar: 1–2 Week Mechanical Buy/Sell Flows & Squeeze Levels (SPY / QQQ)',
                            ),
                            style: const TextStyle(
                              color: CinemaColors.text,
                              fontSize: 12.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        Icon(
                          _showCarverAdvanced
                              ? Icons.keyboard_arrow_up_rounded
                              : Icons.keyboard_arrow_down_rounded,
                          color: CinemaColors.muted,
                        ),
                      ],
                    ),
                  ),
                ),
                if (_showCarverAdvanced) ...[
                  const SizedBox(height: 12),
                  CtaFlowRadarPanel(
                    api: widget.api,
                    palette: widget.palette,
                    asOf: widget.asOf,
                    onCompany: widget.onOpenTickerSnapshot,
                    initialSelection: widget.ctaSelection,
                    onSelection: widget.onCtaSelection,
                  ),
                ],
              ],
            ),
          ),
        ] else
          CrisisObservatoryPanel(
            api: widget.api,
            palette: widget.palette,
            asOf: widget.asOf,
            onCompany: widget.onOpenTickerSnapshot,
            initialSelection: widget.crisisSelection,
            onSelection: widget.onCrisisSelection,
          ),

        const SizedBox(height: 18),

        // 4. Clean Compliant Footer + NFA Disclosure (Zero empty-restaurant seat counters)
        CinemaExecutionToolbox(
          isAuthenticated: widget.isAuthenticated,
          onOpenPortfolioOrLogin: widget.onOpenPortfolioOrLogin,
        ),
      ],
    );
  }

  Widget _digestInput() => SizedBox(
    height: 32,
    child: TextField(
      key: const ValueKey('pulse-digest-email-input'),
      controller: _digestEmailCtrl,
      keyboardType: TextInputType.emailAddress,
      onSubmitted: (_) => unawaited(_subscribeDigest()),
      style: const TextStyle(color: CinemaColors.text, fontSize: 12),
      decoration: InputDecoration(
        isDense: true,
        filled: true,
        fillColor: CinemaColors.surface2,
        hintText: context.tr('输入邮箱接收周五简报…', 'Your email for Friday Brief…'),
        hintStyle: const TextStyle(color: CinemaColors.faint, fontSize: 11.5),
        contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(8),
          borderSide: const BorderSide(color: CinemaColors.border),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(8),
          borderSide: const BorderSide(color: CinemaColors.border),
        ),
      ),
    ),
  );

  Widget _digestButton() => FilledButton(
    key: const ValueKey('pulse-digest-submit-btn'),
    style: FilledButton.styleFrom(
      backgroundColor: CinemaColors.mintGlow,
      foregroundColor: const Color(0xFF04120D),
      minimumSize: const Size(74, 32),
      padding: const EdgeInsets.symmetric(horizontal: 12),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
    ),
    onPressed: _digestSubmitting ? null : _subscribeDigest,
    child: Text(
      _digestSubmitting
          ? context.tr('提交中', 'Saving')
          : context.tr('免费订阅', 'Subscribe'),
      style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800),
    ),
  );

  Widget _miniTelemetryChip(String textStr, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(7),
        border: Border.all(color: color.withValues(alpha: 0.3)),
      ),
      child: Text(
        textStr,
        style: TextStyle(
          color: color,
          fontSize: 11,
          fontWeight: FontWeight.w700,
          fontFeatures: const [FontFeature.tabularFigures()],
        ),
      ),
    );
  }
}
