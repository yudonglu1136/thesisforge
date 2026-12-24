part of 'main.dart';

/// Tab 1 · Home & All-Weather Risk Radar (100% Free, Zero-Login Open Terminal).
/// Combines:
///  0. 3-Second Plain-Language Market Verdict Bar + `?` jargon tooltips
///  1. 3 Tactical Live Engines: Crisis Observatory (Plan D) | CTA Flow Radar | DBMF x KMLM Daily
///  2. Lower Section: Design-Friendly US Macro Quality, Net Buyback (ex-SBC) & Return Attribution Gauge
///  3. Compliant Multi-Channel Execution Toolbox + Founding Member CTA + NFA Disclosure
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
    this.initialEngine = 'crisis',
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
  final String initialEngine; // 'crisis' | 'cta' | 'dbmf'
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

  String _normalizeEngine(String raw) {
    if (raw == 'cta' || raw == 'cta_radar') return 'cta';
    if (raw == 'dbmf' || raw == 'dbmf_kmlm') return 'dbmf';
    return 'crisis';
  }

  @override
  void initState() {
    super.initState();
    _loadVerdict();
    fireTelemetryEvent('page_view', tab: 'radar', detail: _activeEngine);
  }

  @override
  void didUpdateWidget(covariant InvestmentRadarHomePage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.initialEngine != widget.initialEngine) {
      _activeEngine = _normalizeEngine(widget.initialEngine);
    }
  }

  Future<void> _loadVerdict() async {
    try {
      final res = await widget.api.getJson('/api/public/verdict');
      if (!mounted) return;
      setState(() => _verdictPayload = res);
    } catch (_) {
      // Non-blocking: engines below load independently.
    }
  }

  @override
  Widget build(BuildContext context) {
    final verdict = asMap(_verdictPayload?['verdict']);
    final telemetry = asMap(verdict['telemetry']);
    final seats = asMap(_verdictPayload?['foundingSeats']);
    final seatsRemaining = seats['remaining'] is num
        ? (seats['remaining'] as num).toInt()
        : null;

    final tone = text(verdict['tone'], 'mint');
    final toneColor = tone == 'coral'
        ? CinemaColors.coral
        : tone == 'amber'
            ? CinemaColors.amber
            : CinemaColors.mintGlow;

    final badgeText = verdict.isNotEmpty
        ? context.tr(text(verdict['badgeZh']), text(verdict['badgeEn']))
        : context.tr('实时风控引擎就绪', 'Live Risk Engines Online');
    final headlineText = verdict.isNotEmpty
        ? context.tr(text(verdict['headlineZh']), text(verdict['headlineEn']))
        : context.tr(
            '正在汇总危机观测、CTA 资金流、DBMF × KMLM 期货持仓与美股 PIT 宏观质量读数…',
            'Synthesizing Crisis Observatory, CTA Flow Radar, DBMF x KMLM futures, and PIT US Macro Quality…',
          );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // 0. 3-Second Plain-Language Market Verdict Bar
        CinemaGlassCard(
          key: const ValueKey('radar-verdict-bar'),
          showViewfinderTicks: true,
          accentBorder: toneColor.withValues(alpha: 0.42),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                spacing: 8,
                runSpacing: 8,
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      CinemaStatusBeacon(label: badgeText, color: toneColor),
                      Text(
                        context.tr('今日 3 秒人话总判', '3-SECOND VERDICT'),
                        style: const TextStyle(
                          color: CinemaColors.faint,
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 0.6,
                        ),
                      ),
                    ],
                  ),
                  Wrap(
                    spacing: 10,
                    runSpacing: 6,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      if (telemetry['vix'] != null)
                        _miniTelemetryChip(
                          'VIX ${number(telemetry['vix']).toStringAsFixed(1)}',
                          number(telemetry['vix']) >= 25
                              ? CinemaColors.coral
                              : CinemaColors.sky,
                        ),
                      if (telemetry['dbmfEquityNetPct'] != null)
                        _miniTelemetryChip(
                          'DBMF ${context.tr('股指', 'Eq')} ${number(telemetry['dbmfEquityNetPct']) >= 0 ? '+' : ''}${number(telemetry['dbmfEquityNetPct']).toStringAsFixed(0)}%',
                          number(telemetry['dbmfEquityNetPct']) >= 0
                              ? CinemaColors.mint
                              : CinemaColors.coral,
                        ),
                      if (telemetry['nasdaqNetBuybackPct'] != null)
                        _miniTelemetryChip(
                          'NDX ${context.tr('净回购', 'NetBB')} ${number(telemetry['nasdaqNetBuybackPct']).toStringAsFixed(2)}%',
                          number(telemetry['nasdaqNetBuybackPct']) < 0.50
                              ? CinemaColors.amber
                              : CinemaColors.mintGlow,
                        ),
                      CinemaGlossaryTip(
                        term: 'EWMAC / 125DTE / OPRA Skew',
                        explanationZh:
                            'EWMAC 是机构 CTA 趋势动量指标；125DTE 是约 4 个月到期的保护性看跌期权；OPRA Skew 反映市场对暴跌保险的溢价贵贱。',
                        explanationEn:
                            'EWMAC tracks institutional CTA trend momentum; 125DTE refers to approx. 4-month protective puts; OPRA Skew gauges crash-insurance pricing.',
                      ),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Text(
                headlineText,
                style: const TextStyle(
                  color: CinemaColors.text,
                  fontSize: 13.5,
                  fontWeight: FontWeight.w600,
                  height: 1.48,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),

        // 1. Tactical 3-Engine Selector Strip (Crisis Observatory | CTA Flow | DBMF x KMLM)
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            _engineButton(
              context,
              id: 'crisis',
              icon: Icons.shield_outlined,
              accent: CinemaColors.mintGlow,
              title: context.tr('① 危机观测 · Plan D', '1. Crisis Observatory'),
              subtitle: context.tr('MIT OPRA 期权 × VIX 期限', 'OPRA Puts x VIX Term'),
            ),
            _engineButton(
              context,
              id: 'cta',
              icon: Icons.waves_rounded,
              accent: CinemaColors.sky,
              title: context.tr('② CTA 资金流雷达', '2. CTA Flow Radar'),
              subtitle: context.tr('Carver 6 速 EWMAC × 13F', '6-Speed EWMAC x 13F'),
            ),
            _engineButton(
              context,
              id: 'dbmf',
              icon: Icons.track_changes_rounded,
              accent: CinemaColors.amber,
              title: context.tr('③ DBMF × KMLM 每日持仓', '3. DBMF x KMLM Daily'),
              subtitle: context.tr('32 期货多空翻转 × 点位判别', '32 Futures Flips & Matrix'),
            ),
          ],
        ),
        const SizedBox(height: 14),

        // Active Tactical Engine Body
        if (_activeEngine == 'crisis')
          CrisisObservatoryPanel(
            api: widget.api,
            palette: widget.palette,
            asOf: widget.asOf,
            onCompany: widget.onOpenTickerSnapshot,
            initialSelection: widget.crisisSelection,
            onSelection: widget.onCrisisSelection,
          )
        else if (_activeEngine == 'cta')
          CtaFlowRadarPanel(
            api: widget.api,
            palette: widget.palette,
            asOf: widget.asOf,
            onCompany: widget.onOpenTickerSnapshot,
            initialSelection: widget.ctaSelection,
            onSelection: widget.onCtaSelection,
          )
        else
          DbmfKmlmDailyPanel(api: widget.api),

        const SizedBox(height: 18),

        // 2. Tab 1 Lower Section — US Macro Quality, Net Buyback & Return Attribution Gauge
        UsMarketQualityGaugePanel(
          api: widget.api,
          onJumpToFireTab: widget.onJumpToFireTab,
        ),

        const SizedBox(height: 18),

        // 3. Compliant Multi-Channel Execution Toolbox + Founding Member CTA + NFA
        CinemaExecutionToolbox(
          isAuthenticated: widget.isAuthenticated,
          foundingSeatsRemaining: seatsRemaining,
          onOpenPortfolioOrLogin: widget.onOpenPortfolioOrLogin,
        ),
      ],
    );
  }

  Widget _miniTelemetryChip(String textStr, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(8),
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

  Widget _engineButton(
    BuildContext context, {
    required String id,
    required IconData icon,
    required Color accent,
    required String title,
    required String subtitle,
  }) {
    final active = _activeEngine == id;
    return InkWell(
      key: ValueKey('radar-engine-$id'),
      borderRadius: BorderRadius.circular(13),
      onTap: () {
        setState(() => _activeEngine = id);
        fireTelemetryEvent('tab_switch', tab: 'radar', detail: id);
      },
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 10),
        decoration: BoxDecoration(
          color: active ? accent.withValues(alpha: 0.16) : CinemaColors.glass,
          borderRadius: BorderRadius.circular(13),
          border: Border.all(
            color: active ? accent.withValues(alpha: 0.62) : CinemaColors.border,
            width: active ? 1.2 : 1,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 17, color: active ? accent : CinemaColors.muted),
            const SizedBox(width: 8),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    color: active ? CinemaColors.text : CinemaColors.muted,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                Text(
                  subtitle,
                  style: TextStyle(
                    color: active ? accent.withValues(alpha: 0.9) : CinemaColors.faint,
                    fontSize: 10.5,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
