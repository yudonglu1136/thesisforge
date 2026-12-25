part of 'main.dart';

class CtaFlowRadarPanel extends StatefulWidget {
  const CtaFlowRadarPanel({
    super.key,
    required this.api,
    required this.palette,
    required this.asOf,
    required this.onCompany,
    this.initialSelection = const {},
    this.onSelection,
  });

  final ApiClient api;
  final Palette palette;
  final String asOf;
  final ValueChanged<String> onCompany;
  final Map<String, dynamic> initialSelection;
  final ValueChanged<Map<String, dynamic>>? onSelection;

  @override
  State<CtaFlowRadarPanel> createState() => _CtaFlowRadarPanelState();
}

class _CtaFlowRadarPanelState extends State<CtaFlowRadarPanel> {
  static const Color _obsidian = Color(0xFF080B0F);
  static const Color _surface = Color(0xFF0E141B);
  static const Color _surfaceRaised = Color(0xFF131B24);
  static const Color _hairline = Color(0xFF25313B);
  static const Color _mint = Color(0xFF80C6A8);
  static const Color _sky = Color(0xFF7DB8F0);
  static const Color _amber = Color(0xFFF2BC60);
  static const Color _lilac = Color(0xFFB8A1EA);
  static const Color _coral = Color(0xFFEC8C98);

  Map<String, dynamic>? data;
  bool loading = true;
  String? error;

  String selectedAsset = 'SPY';
  String selectedHorizon = '10D';
  String selectedEpisodeId = '2026_11_live';
  String selectedBtRegimeId = 'exhaustion_convexity';
  String selectedDipModeId = 'dip_0pct';
  bool showAllBacktestEpisodes = false;
  bool showMethodology = false;
  bool showQuantDetails = false;
  int hoverCurveIndex = -1;
  int loadSerial = 0;

  Palette get p => widget.palette;
  String w(String en, String zh) => context.tr(zh, en);

  @override
  void initState() {
    super.initState();
    final initAsset = text(widget.initialSelection['asset']).toUpperCase();
    if (initAsset == 'SPY' || initAsset == 'QQQ') {
      selectedAsset = initAsset;
    }
    final initHorizon = text(widget.initialSelection['horizon']).toUpperCase();
    if (initHorizon == '5D' || initHorizon == '10D') {
      selectedHorizon = initHorizon;
    }
    unawaited(_loadRadar());
  }

  @override
  void didUpdateWidget(covariant CtaFlowRadarPanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.asOf != widget.asOf || oldWidget.api != widget.api) {
      unawaited(_loadRadar());
    }
  }

  void _emitSelection() {
    widget.onSelection?.call({
      'asset': selectedAsset,
      'horizon': selectedHorizon,
    });
  }

  Future<void> _loadRadar() async {
    final serial = ++loadSerial;
    setState(() {
      loading = true;
      error = null;
    });
    try {
      final uri = Uri(
        path: '/api/investment/cta-flow-radar',
        queryParameters: {
          'asOf': widget.asOf,
          'asset': selectedAsset,
          'horizon': selectedHorizon,
        },
      );
      final res = await widget.api.getJson(uri.toString());
      if (!mounted || serial != loadSerial) return;
      final assetMap = asMap(asMap(res['assets'])[selectedAsset]);
      final timeline = asList(assetMap['historicalTimeline']);
      var nextEpisode = selectedEpisodeId;
      if (timeline.isNotEmpty &&
          !timeline.any((e) => text(e['id']) == nextEpisode)) {
        nextEpisode = text(timeline.last['id']);
      }
      setState(() {
        data = res;
        selectedEpisodeId = nextEpisode;
        hoverCurveIndex = -1;
        loading = false;
      });
    } catch (e) {
      if (!mounted || serial != loadSerial) return;
      setState(() {
        error = e.toString();
        loading = false;
      });
    }
  }

  void _selectAsset(String asset) {
    if (asset == selectedAsset) return;
    final assetMap = asMap(asMap(data?['assets'])[asset]);
    final timeline = asList(assetMap['historicalTimeline']);
    var nextEpisode = selectedEpisodeId;
    if (timeline.isNotEmpty &&
        !timeline.any((e) => text(e['id']) == nextEpisode)) {
      nextEpisode = text(timeline.last['id']);
    }
    setState(() {
      selectedAsset = asset;
      selectedEpisodeId = nextEpisode;
      showAllBacktestEpisodes = false;
      hoverCurveIndex = -1;
    });
    _emitSelection();
  }

  void _selectHorizon(String horizon) {
    if (horizon == selectedHorizon) return;
    setState(() {
      selectedHorizon = horizon;
      hoverCurveIndex = -1;
    });
    _emitSelection();
  }

  String _fmtSignedB(dynamic v, {int decimals = 2}) {
    final n = nullableNumber(v);
    if (n == null) return '—';
    final sign = n > 0 ? '+' : (n < 0 ? '-' : '');
    return '$sign\$${n.abs().toStringAsFixed(decimals)}B';
  }

  String _fmtPrice(dynamic v) {
    final n = nullableNumber(v);
    if (n == null) return '—';
    return '\$${n.toStringAsFixed(2)}';
  }

  String _fmtSignedPct(dynamic v, {int decimals = 2}) {
    final n = nullableNumber(v);
    if (n == null) return '—';
    final sign = n > 0 ? '+' : '';
    return '$sign${n.toStringAsFixed(decimals)}%';
  }

  String _fmtPVal(dynamic v) {
    final n = nullableNumber(v);
    if (n == null) return '—';
    if (n < 0.0001) return '<0.0001';
    return n.toStringAsFixed(4);
  }

  @override
  Widget build(BuildContext context) {
    if (loading && data == null) {
      return Container(
        padding: const EdgeInsets.all(28),
        decoration: BoxDecoration(
          color: _surface,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: _hairline),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const LinearProgressIndicator(minHeight: 2),
            const SizedBox(height: 14),
            Text(
              w(
                'Calibrating Rob Carver 6-speed EWMAC & Vol-Control flow surface...',
                '正在校准 Rob Carver 六速 EWMAC 与波动率目标资金流曲面…',
              ),
              style: TextStyle(color: p.muted, fontSize: 13),
            ),
          ],
        ),
      );
    }

    if (error != null && data == null) {
      return Container(
        padding: const EdgeInsets.all(22),
        decoration: BoxDecoration(
          color: _surface,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: _coral.withValues(alpha: 0.45)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              w(
                'Unable to load CTA Flow Radar snapshot.',
                '暂时无法加载 CTA 系统化资金流雷达数据。',
              ),
              style: TextStyle(
                color: p.text,
                fontSize: 15,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              error!,
              style: TextStyle(color: p.muted, fontSize: 12),
            ),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: _loadRadar,
              icon: const Icon(Icons.refresh_rounded, size: 16),
              label: Text(w('Retry', '重试')),
            ),
          ],
        ),
      );
    }

    final doc = data ?? const <String, dynamic>{};
    final assets = asMap(doc['assets']);
    final assetData = asMap(assets[selectedAsset]);
    final live = asMap(assetData['liveState']);
    final signals = asMap(assetData['signals']);
    final pitScale = asMap(doc['pit13fScale']);
    final evalWindow = asMap(doc['evaluationWindow']);
    final asOfDate = text(live['asOfDate'], text(doc['asOfDate']));

    return LayoutBuilder(
      builder: (context, constraints) {
        final compact = constraints.maxWidth < 760;
        final wide = constraints.maxWidth >= 1080;
        return Column(
          key: const ValueKey('cta-flow-radar-root'),
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (loading)
              const Padding(
                padding: EdgeInsets.only(bottom: 8),
                child: LinearProgressIndicator(minHeight: 2),
              ),
            _buildHeroControlStrip(
              compact: compact,
              asOfDate: asOfDate,
              assetData: assetData,
              live: live,
              pitScale: pitScale,
              liveExtended: doc['liveExtended'] == true,
            ),
            const SizedBox(height: 12),
            _buildPlainVerdictBanner(
              compact: compact,
              assetData: assetData,
              live: live,
              signals: signals,
            ),
            const SizedBox(height: 12),
            _buildPlainKpiCards(
              compact: compact,
              assetData: assetData,
              live: live,
            ),
            const SizedBox(height: 12),
            _buildPlainScenarioBars(
              compact: compact,
              assetData: assetData,
              live: live,
            ),
            const SizedBox(height: 14),
            _buildQuantDetailsDrawer(
              compact: compact,
              wide: wide,
              assetData: assetData,
              live: live,
              signals: signals,
              pitScale: pitScale,
              evalWindow: evalWindow,
            ),
          ],
        );
      },
    );
  }

  Widget _buildHeroControlStrip({
    required bool compact,
    required String asOfDate,
    required Map<String, dynamic> assetData,
    required Map<String, dynamic> live,
    required Map<String, dynamic> pitScale,
    required bool liveExtended,
  }) {
    final instCount = number(pitScale['trackedInstitutionCount']).round();
    final horizonLabel = selectedHorizon == '5D'
        ? w('1W (5D)', '1 周 (5D)')
        : w('2W (10D)', '2 周 (10D)');

    return Container(
      padding: EdgeInsets.all(compact ? 14 : 16),
      decoration: BoxDecoration(
        color: _obsidian,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: _hairline),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: _mint.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(5),
                  border: Border.all(color: _mint.withValues(alpha: 0.4)),
                ),
                child: Text(
                  w(
                    'CUSTOM CTA FLOW RADAR · $instCount 13F FUNDS',
                    '自建 CTA 资金流雷达 · $instCount 家 13F 机构口径',
                  ),
                  style: const TextStyle(
                    color: _mint,
                    fontSize: 10.5,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.3,
                  ),
                ),
              ),
              if (liveExtended)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: _sky.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(5),
                    border: Border.all(color: _sky.withValues(alpha: 0.4)),
                  ),
                  child: Text(
                    w('LIVE MARKET EXTENDED', '实时行情更新'),
                    style: const TextStyle(
                      color: _sky,
                      fontSize: 10.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 10),
          if (compact) ...[
            _buildHeroTitleBlock(
              compact: compact,
              asOfDate: asOfDate,
              horizonLabel: horizonLabel,
            ),
            const SizedBox(height: 12),
            _buildHeroSwitchWrap(),
          ] else
            Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Expanded(
                  child: _buildHeroTitleBlock(
                    compact: compact,
                    asOfDate: asOfDate,
                    horizonLabel: horizonLabel,
                  ),
                ),
                const SizedBox(width: 16),
                _buildHeroSwitchWrap(),
              ],
            ),
        ],
      ),
    );
  }

  Widget _buildHeroTitleBlock({
    required bool compact,
    required String asOfDate,
    required String horizonLabel,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Flexible(
              child: Text(
                w(
                  'CTA Flow Radar',
                  'CTA 系统化资金流雷达',
                ),
                style: TextStyle(
                  color: p.text,
                  fontSize: compact ? 18 : 21,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.3,
                ),
              ),
            ),
            const SizedBox(width: 10),
            InkWell(
              key: ValueKey('cta-open-company-$selectedAsset'),
              borderRadius: BorderRadius.circular(6),
              onTap: () => widget.onCompany(selectedAsset),
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 8,
                  vertical: 3,
                ),
                decoration: BoxDecoration(
                  color: _surfaceRaised,
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(color: _hairline),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      selectedAsset,
                      style: const TextStyle(
                        color: _sky,
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(width: 4),
                    const Icon(
                      Icons.open_in_new_rounded,
                      size: 12,
                      color: _sky,
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 4),
        Text(
          w(
            'Estimates mechanical institutional buying & selling over the next $horizonLabel · As of $asOfDate',
            '测算趋势基金与波动率基金未来 $horizonLabel 的机械买盘 / 卖盘与翻多拐点 · 截至 $asOfDate',
          ),
          style: TextStyle(
            color: p.muted,
            fontSize: 12.2,
            height: 1.35,
          ),
        ),
      ],
    );
  }

  Map<String, dynamic> _curvePointForMove(
    Map<String, dynamic> assetData,
    num movePct,
  ) {
    final curve = asList(assetData['flowCurve']);
    for (final raw in curve) {
      final m = asMap(raw);
      if ((number(m['movePct']) - movePct).abs() < 0.01) {
        return m;
      }
    }
    return const {};
  }

  double _scenarioFlowB(Map<String, dynamic> pt, {bool carverOnly = false}) {
    final is5d = selectedHorizon == '5D';
    final key = carverOnly
        ? (is5d ? 'carver5dB' : 'carver10dB')
        : (is5d ? 'combined5dB' : 'combined10dB');
    return number(pt[key]).toDouble();
  }

  Widget _buildPlainVerdictBanner({
    required bool compact,
    required Map<String, dynamic> assetData,
    required Map<String, dynamic> live,
    required Map<String, dynamic> signals,
  }) {
    final primary = asMap(signals['primaryExhaustionBuy']);
    final primaryActive = primary['active'] == true;
    final triggerRank = nullableNumber(primary['currentTriggerRank'])?.round();
    final fCarver = number(live['fCarver']);
    final pctile = number(live['carverForecast12YrPercentile']);
    final asym3 = number(live['marginalAsymmetry3Pct5d']);
    final vixInverted = live['vixBackwardation'] == true;
    final vixRatio = number(live['vixVix3mRatio']);

    final is5d = selectedHorizon == '5D';
    final flipPx = is5d
        ? live['zeroNetFlowBreakeven5dPx']
        : live['zeroNetFlowBreakeven10dPx'];

    final ptFlat = _curvePointForMove(assetData, 0);
    final ptUp3 = _curvePointForMove(assetData, 3);
    final ptDrop3 = _curvePointForMove(assetData, -3);
    final flatComb = ptFlat.isNotEmpty
        ? _scenarioFlowB(ptFlat)
        : number(
            is5d ? live['flatInertia5dCombinedB'] : live['flatInertia10dCombinedB'],
          ).toDouble();
    final up3Comb = _scenarioFlowB(ptUp3);
    final drop3Comb = _scenarioFlowB(ptDrop3);

    final Color accent;
    final IconData icon;
    final String badgeText;
    final String headline;
    final String plainReason;

    if (vixInverted) {
      accent = _coral;
      icon = Icons.warning_amber_rounded;
      badgeText = w('VIX INVERTED · CAUTION', '波动倒挂 · 慎接飞刀');
      headline = w(
        'VIX term structure inverted (${vixRatio.toStringAsFixed(2)}) — systematic selling can cascade fast',
        '波动率期现倒挂（比值 ${vixRatio.toStringAsFixed(2)}），下跌时机构抛盘易共振放大',
      );
      plainReason = w(
        'If $selectedAsset drops -3% over $selectedHorizon, systematic flow hits ${_fmtSignedB(drop3Comb, decimals: 1)}. Cap leverage and scale in slowly instead of catching a falling knife.',
        '若未来 $selectedHorizon 续跌 -3%，系统化资金流预计 ${_fmtSignedB(drop3Comb, decimals: 1)}；建议控制总杠杆、分批承接，切勿一次性重仓抄底。',
      );
    } else if (primaryActive) {
      accent = _mint;
      icon = Icons.bolt_rounded;
      badgeText = w(
        'SQUEEZE ACTIVE · #${triggerRank ?? 1} SIGNAL',
        '空头耗尽 · 逼空信号已亮（第 ${triggerRank ?? 1} 次）',
      );
      headline = w(
        'Institutional selling is nearly exhausted — upside short-covering is ${asym3.toStringAsFixed(1)}x downside supply',
        '机构机械卖盘接近耗尽，向上逼空买盘是向下卖盘的 ${asym3.toStringAsFixed(1)} 倍',
      );
      plainReason = w(
        'Positioning sits at the ${pctile.toStringAsFixed(0)}th 12Y percentile. A +3% rebound over $selectedHorizon pulls in ${_fmtSignedB(up3Comb, decimals: 1)} of buying vs ${_fmtSignedB(drop3Comb, decimals: 1)} on -3%.',
        '趋势仓位已压至 12 年 ${pctile.toStringAsFixed(0)}% 低位；未来 $selectedHorizon 若涨 +3% 预计引发 ${_fmtSignedB(up3Comb, decimals: 1)} 买盘，跌 -3% 仅 ${_fmtSignedB(drop3Comb, decimals: 1)}。',
      );
    } else if (flatComb > 0 && drop3Comb >= 0) {
      accent = _mint;
      icon = Icons.trending_up_rounded;
      badgeText = w('BUYING TAILWIND · VIX SAFE', '机构回补顺风 · VIX 安全');
      headline = w(
        'Systematic funds auto-buy on flat or up markets — even a -3% dip triggers no forced stampede',
        '横盘和上涨都在自动买入，小跌 -3% 也不易引发机构踩踏抛售',
      );
      plainReason = w(
        'Over the next $selectedHorizon: flat (0%) brings ${_fmtSignedB(flatComb, decimals: 1)}, +3% brings ${_fmtSignedB(up3Comb, decimals: 1)}, and -3% still stays at ${_fmtSignedB(drop3Comb, decimals: 1)}.',
        '未来 $selectedHorizon 即使横盘（0%）机构也将自动净买 ${_fmtSignedB(flatComb, decimals: 1)}，涨 +3% 买盘扩至 ${_fmtSignedB(up3Comb, decimals: 1)}，跌 -3% 仍为 ${_fmtSignedB(drop3Comb, decimals: 1)}。',
      );
    } else if (fCarver < -3 && asym3 >= 1.8) {
      accent = _amber;
      icon = Icons.track_changes_rounded;
      badgeText = w('LIGHT POSITIONING · ASYMMETRIC UP', '仓位偏轻 · 涨易引发回补');
      headline = w(
        'CTA positioning is light (${pctile.toStringAsFixed(0)}th pct) — upside buying beats downside selling by ${asym3.toStringAsFixed(1)}x',
        '机构仓位偏轻（12 年 ${pctile.toStringAsFixed(0)}% 分位），上涨触发的回补买盘远大于下跌抛压',
      );
      plainReason = w(
        'Next $selectedHorizon: +3% triggers ${_fmtSignedB(up3Comb, decimals: 1)} vs -3% ${_fmtSignedB(drop3Comb, decimals: 1)}. Breaking ${nullableNumber(flipPx) != null ? _fmtPrice(flipPx) : 'the flip price'} flips flow sustainably positive.',
        '未来 $selectedHorizon 涨 +3% 净流 ${_fmtSignedB(up3Comb, decimals: 1)}，跌 -3% 净流 ${_fmtSignedB(drop3Comb, decimals: 1)}（买卖比 ${asym3.toStringAsFixed(1)}x）；突破 ${nullableNumber(flipPx) != null ? _fmtPrice(flipPx) : '翻多价'} 后转持续买盘。',
      );
    } else if (fCarver < 0) {
      accent = _amber;
      icon = Icons.balance_rounded;
      badgeText = w('DEFENSIVE BIAS · WATCH FLIP', '机构偏保守 · 关注翻多价');
      headline = w(
        'Trend funds remain cautious — watch for price breaking above the net-buy flip level',
        '趋势基金整体偏保守，需反弹站上翻多价才会开启连续回补',
      );
      plainReason = w(
        'Next $selectedHorizon: flat ${_fmtSignedB(flatComb, decimals: 1)}, +3% ${_fmtSignedB(up3Comb, decimals: 1)}, -3% ${_fmtSignedB(drop3Comb, decimals: 1)}.',
        '未来 $selectedHorizon 预估：横盘 ${_fmtSignedB(flatComb, decimals: 1)} · 涨 +3% ${_fmtSignedB(up3Comb, decimals: 1)} · 跌 -3% ${_fmtSignedB(drop3Comb, decimals: 1)}。',
      );
    } else {
      accent = _sky;
      icon = Icons.verified_outlined;
      badgeText = w('STEADY UPTREND · SUPPORTIVE', '多头平稳 · 机构托底');
      headline = w(
        'Trend funds sit comfortably long — mechanical buying supports normal pullbacks',
        '机构处于顺势多头区间，VIX 升水安全，正常波动下买盘托底',
      );
      plainReason = w(
        'Next $selectedHorizon: flat ${_fmtSignedB(flatComb, decimals: 1)}, +3% ${_fmtSignedB(up3Comb, decimals: 1)}, -3% ${_fmtSignedB(drop3Comb, decimals: 1)}.',
        '未来 $selectedHorizon 预估：横盘 ${_fmtSignedB(flatComb, decimals: 1)} · 涨 +3% ${_fmtSignedB(up3Comb, decimals: 1)} · 跌 -3% ${_fmtSignedB(drop3Comb, decimals: 1)}。',
      );
    }

    return Container(
      key: const ValueKey('cta-plain-verdict-banner'),
      padding: EdgeInsets.all(compact ? 13 : 16),
      decoration: BoxDecoration(
        color: accent.withValues(alpha: 0.09),
        borderRadius: BorderRadius.circular(13),
        border: Border.all(color: accent.withValues(alpha: 0.5), width: 1.2),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                decoration: BoxDecoration(
                  color: accent.withValues(alpha: 0.18),
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(color: accent.withValues(alpha: 0.65)),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(icon, size: 13.5, color: accent),
                    const SizedBox(width: 5),
                    Text(
                      badgeText,
                      style: TextStyle(
                        color: accent,
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ],
                ),
              ),
              Text(
                w('3-Second Plain Verdict', '一句话结论'),
                style: TextStyle(
                  color: p.muted,
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            headline,
            style: TextStyle(
              color: p.text,
              fontSize: compact ? 14.5 : 16,
              fontWeight: FontWeight.w800,
              height: 1.32,
            ),
          ),
          const SizedBox(height: 5),
          Text(
            plainReason,
            style: TextStyle(
              color: p.muted,
              fontSize: 12.2,
              height: 1.42,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPlainKpiCards({
    required bool compact,
    required Map<String, dynamic> assetData,
    required Map<String, dynamic> live,
  }) {
    final spot = _fmtPrice(live['spotClose']);
    final posComb = _fmtSignedB(live['posCombinedSysB'], decimals: 1);
    final delev = _fmtSignedB(live['recentCumDeleveragingB'], decimals: 1);
    final fCarver = number(live['fCarver']);
    final pctile = number(live['carverForecast12YrPercentile']);
    final vixRatio = number(live['vixVix3mRatio']);
    final vixInverted = live['vixBackwardation'] == true;
    final vixClose = number(live['vixClose']);
    final asym3 = number(live['marginalAsymmetry3Pct5d']);

    final is5d = selectedHorizon == '5D';
    final flipPx = is5d
        ? live['zeroNetFlowBreakeven5dPx']
        : live['zeroNetFlowBreakeven10dPx'];
    final flipPct = is5d
        ? live['zeroNetFlowBreakeven5dPct']
        : live['zeroNetFlowBreakeven10dPct'];
    final flatComb = is5d
        ? live['flatInertia5dCombinedB']
        : live['flatInertia10dCombinedB'];

    final up3Comb = _scenarioFlowB(_curvePointForMove(assetData, 3));
    final drop3Comb = _scenarioFlowB(_curvePointForMove(assetData, -3));

    final String stanceTag;
    final Color stanceCol;
    if (fCarver <= -10) {
      stanceTag = w('Deep Short', '深度超卖');
      stanceCol = _mint;
    } else if (fCarver < -2) {
      stanceTag = w('Light / Cautious', '仓位偏轻');
      stanceCol = _amber;
    } else if (fCarver <= 2) {
      stanceTag = w('Neutral / Turning', '低位企稳');
      stanceCol = _sky;
    } else {
      stanceTag = w('Long Trend', '顺势多头');
      stanceCol = _mint;
    }

    Widget cardShell({
      required String title,
      required Widget hero,
      required String line1,
      required String line2,
      Color? borderColor,
    }) {
      return Container(
        padding: const EdgeInsets.all(13),
        decoration: BoxDecoration(
          color: _surface,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: borderColor ?? _hairline),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              title,
              style: TextStyle(
                color: p.muted,
                fontSize: 11.2,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 7),
            hero,
            const SizedBox(height: 7),
            Text(
              line1,
              style: TextStyle(
                color: p.text,
                fontSize: 11.6,
                fontWeight: FontWeight.w600,
                height: 1.35,
              ),
            ),
            const SizedBox(height: 3),
            Text(
              line2,
              style: TextStyle(
                color: p.muted,
                fontSize: 11,
                height: 1.32,
              ),
            ),
          ],
        ),
      );
    }

    final c1 = cardShell(
      title: w('1. Current CTA Positioning', '1. 现在机构仓位多重？'),
      hero: Wrap(
        spacing: 8,
        runSpacing: 4,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Text(
            posComb,
            style: TextStyle(
              color: p.text,
              fontSize: 20,
              fontWeight: FontWeight.w800,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
          _statPill(stanceTag, stanceCol),
        ],
      ),
      line1: w(
        '$selectedAsset $spot · Trend ${fCarver.toStringAsFixed(2)} (${pctile.toStringAsFixed(0)}th 12Y pct)',
        '$selectedAsset 现价 $spot · 趋势值 ${fCarver.toStringAsFixed(2)}（12年 ${pctile.toStringAsFixed(0)}% 分位）',
      ),
      line2: w(
        '25D net flow change: $delev',
        '近 25 个交易日机构净调仓：$delev',
      ),
    );

    final c2 = cardShell(
      title: w(
        '2. Up +3% vs Down -3% ($selectedHorizon)',
        '2. 涨 3% vs 跌 3% 谁力气更大？（$selectedHorizon）',
      ),
      borderColor: asym3 >= 1.8 ? _mint.withValues(alpha: 0.45) : _hairline,
      hero: Wrap(
        spacing: 8,
        runSpacing: 6,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          _statPill(
            w(
              '+3%: ${_fmtSignedB(up3Comb, decimals: 1)}',
              '涨+3% ${_fmtSignedB(up3Comb, decimals: 1)}',
            ),
            up3Comb >= 0 ? _mint : _coral,
          ),
          _statPill(
            w(
              '-3%: ${_fmtSignedB(drop3Comb, decimals: 1)}',
              '跌-3% ${_fmtSignedB(drop3Comb, decimals: 1)}',
            ),
            drop3Comb >= 0 ? _sky : _coral,
          ),
        ],
      ),
      line1: w(
        'Pure CTA Buy/Sell Convexity: ${asym3.toStringAsFixed(2)}x',
        '纯 CTA 涨买 / 跌卖弹性比：${asym3.toStringAsFixed(2)}x',
      ),
      line2: asym3 >= 1.8
          ? w(
              'Upside short-covering clearly outweighs downside selling',
              '向上触发的回补买盘远大于向下砸盘力量',
            )
          : w(
              'Upside and downside mechanical flows are balanced',
              '上涨买盘与下跌卖盘力道大致对称',
            ),
    );

    final c3 = cardShell(
      title: w('3. Net-Buy Flip & VIX Guard', '3. 翻多拐点 & VIX 安不安全？'),
      borderColor: vixInverted ? _coral.withValues(alpha: 0.5) : _hairline,
      hero: Wrap(
        spacing: 8,
        runSpacing: 4,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Text(
            'VIX ${vixClose.toStringAsFixed(1)}',
            style: TextStyle(
              color: vixInverted ? _coral : _mint,
              fontSize: 20,
              fontWeight: FontWeight.w800,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
          _statPill(
            vixInverted
                ? w('Inverted Lock', '倒挂警戒')
                : w('Contango Safe', '升水安全'),
            vixInverted ? _coral : _mint,
          ),
        ],
      ),
      line1: w(
        'Net-Buy Flip: ${nullableNumber(flipPx) != null ? '${_fmtPrice(flipPx)} (${_fmtSignedPct(flipPct)})' : 'Above +8%'}',
        '净买盘翻转价：${nullableNumber(flipPx) != null ? '${_fmtPrice(flipPx)} (${_fmtSignedPct(flipPct)})' : '高于 +8%'}',
      ),
      line2: w(
        '0% flat flow: ${_fmtSignedB(flatComb, decimals: 1)} · VIX/VIX3M ${vixRatio.toStringAsFixed(3)}',
        '横盘 0% 预计净流 ${_fmtSignedB(flatComb, decimals: 1)} · 期限比 ${vixRatio.toStringAsFixed(3)}',
      ),
    );

    return LayoutBuilder(
      key: const ValueKey('cta-plain-kpi-strip'),
      builder: (_, c) {
        final cols = c.maxWidth >= 880 ? 3 : 1;
        final cardW = (c.maxWidth - (cols - 1) * 10) / cols;
        return Wrap(
          spacing: 10,
          runSpacing: 10,
          children: [
            SizedBox(width: cardW, child: c1),
            SizedBox(width: cardW, child: c2),
            SizedBox(width: cardW, child: c3),
          ],
        );
      },
    );
  }

  Widget _buildPlainScenarioBars({
    required bool compact,
    required Map<String, dynamic> assetData,
    required Map<String, dynamic> live,
  }) {
    final moves = <int>[-5, -3, 0, 3, 5];
    final rows = <(int, double, double, double)>[];
    double maxAbs = 10.0;
    for (final mv in moves) {
      final pt = _curvePointForMove(assetData, mv);
      if (pt.isEmpty) continue;
      final px = number(pt['targetPrice']).toDouble();
      final comb = _scenarioFlowB(pt);
      final carv = _scenarioFlowB(pt, carverOnly: true);
      maxAbs = math.max(maxAbs, comb.abs());
      rows.add((mv, px, comb, carv));
    }
    if (rows.isEmpty) return const SizedBox.shrink();

    String scenarioLabel(int mv) {
      if (mv == -5) return w('Drop -5%', '大跌 -5%');
      if (mv == -3) return w('Dip -3%', '回调 -3%');
      if (mv == 0) return w('Flat 0%', '横盘 0%');
      if (mv == 3) return w('Rally +3%', '反弹 +3%');
      return w('Surge +5%', '大涨 +5%');
    }

    return Container(
      key: const ValueKey('cta-plain-scenario-bars'),
      padding: EdgeInsets.all(compact ? 12 : 15),
      decoration: BoxDecoration(
        color: _obsidian,
        borderRadius: BorderRadius.circular(13),
        border: Border.all(color: _hairline),
      ),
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
                w(
                  'Next $selectedHorizon Scenarios: Automatic Buy vs Sell Flow ($selectedAsset)',
                  '未来 $selectedHorizon 情景推演：市场涨跌时机构自动买 / 卖多少？（$selectedAsset）',
                ),
                style: TextStyle(
                  color: p.text,
                  fontSize: compact ? 13 : 14.2,
                  fontWeight: FontWeight.w800,
                ),
              ),
              Wrap(
                spacing: 8,
                runSpacing: 4,
                children: [
                  _statPill(w('Green -> Auto Buy', '绿向右 = 自动买入'), _mint),
                  _statPill(w('Red <- Auto Sell', '红向左 = 自动卖出'), _coral),
                ],
              ),
            ],
          ),
          const SizedBox(height: 11),
          for (final item in rows)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Row(
                children: [
                  SizedBox(
                    width: compact ? 86 : 124,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          scenarioLabel(item.$1),
                          style: TextStyle(
                            color: item.$1 == 0
                                ? _amber
                                : (item.$1 > 0 ? _mint : _coral),
                            fontSize: 11.5,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        Text(
                          '\$${item.$2.toStringAsFixed(1)}',
                          style: TextStyle(
                            color: p.muted,
                            fontSize: 10.5,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                      ],
                    ),
                  ),
                  Expanded(
                    child: SizedBox(
                      height: 22,
                      child: LayoutBuilder(
                        builder: (_, bc) {
                          final halfW = bc.maxWidth / 2;
                          final frac = (item.$3.abs() / maxAbs).clamp(0.04, 1.0);
                          final barW = math.max(4.0, (halfW - 2) * frac);
                          final isBuy = item.$3 >= 0;
                          final barCol = isBuy ? _mint : _coral;
                          return Stack(
                            alignment: Alignment.center,
                            children: [
                              Container(
                                height: 14,
                                decoration: BoxDecoration(
                                  color: _surfaceRaised,
                                  borderRadius: BorderRadius.circular(5),
                                ),
                              ),
                              Positioned(
                                left: halfW - 0.75,
                                top: 1,
                                bottom: 1,
                                child: Container(
                                  width: 1.5,
                                  color: _hairline,
                                ),
                              ),
                              Positioned(
                                left: isBuy ? halfW : halfW - barW,
                                child: Container(
                                  width: barW,
                                  height: 14,
                                  decoration: BoxDecoration(
                                    gradient: LinearGradient(
                                      colors: isBuy
                                          ? [
                                              barCol.withValues(alpha: 0.55),
                                              barCol,
                                            ]
                                          : [
                                              barCol,
                                              barCol.withValues(alpha: 0.55),
                                            ],
                                    ),
                                    borderRadius: BorderRadius.circular(4),
                                  ),
                                ),
                              ),
                            ],
                          );
                        },
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  SizedBox(
                    width: compact ? 96 : 148,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text(
                          '${_fmtSignedB(item.$3, decimals: 1)} ${item.$3 >= 0 ? w('Buy', '买入') : w('Sell', '卖出')}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: item.$3 >= 0 ? _mint : _coral,
                            fontSize: 11.8,
                            fontWeight: FontWeight.w800,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                        Text(
                          w(
                            'CTA ${_fmtSignedB(item.$4, decimals: 1)}',
                            '纯CTA ${_fmtSignedB(item.$4, decimals: 1)}',
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: p.muted,
                            fontSize: 10,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildQuantDetailsDrawer({
    required bool compact,
    required bool wide,
    required Map<String, dynamic> assetData,
    required Map<String, dynamic> live,
    required Map<String, dynamic> signals,
    required Map<String, dynamic> pitScale,
    required Map<String, dynamic> evalWindow,
  }) {
    return Container(
      decoration: BoxDecoration(
        color: _surface,
        borderRadius: BorderRadius.circular(13),
        border: Border.all(color: _hairline),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          InkWell(
            key: const ValueKey('cta-quant-details-toggle'),
            borderRadius: BorderRadius.circular(13),
            onTap: () => setState(() => showQuantDetails = !showQuantDetails),
            child: Padding(
              padding: EdgeInsets.symmetric(
                horizontal: compact ? 13 : 16,
                vertical: 12,
              ),
              child: Row(
                children: [
                  const Icon(
                    Icons.analytics_outlined,
                    size: 16,
                    color: _sky,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          showQuantDetails
                              ? w(
                                  'Hide Institutional Quant Details (Curves, 12Y Backtest & 13F Scale)',
                                  '收起量化专业明细（双轨敏感度曲线 · 12 年信号回测 · 历史战例 · 13F 校准）',
                                )
                              : w(
                                  'Expand Institutional Quant Details (Curves, 12Y Backtest & 13F Scale)',
                                  '展开量化专业明细（双轨敏感度曲线 · 12 年信号回测 · 历史战例 · 13F 校准）',
                                ),
                          style: TextStyle(
                            color: p.text,
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          w(
                            'Carver 6-speed EWMAC forecast, p-values, dip-entry DCA simulator & 2022 slow-bear audit',
                            '含 Carver 6 速 EWMAC 原始指标、分批抄底回测、2022 慢熊警示与 31 家 13F 机构口径',
                          ),
                          style: TextStyle(color: p.muted, fontSize: 10.8),
                        ),
                      ],
                    ),
                  ),
                  Icon(
                    showQuantDetails
                        ? Icons.keyboard_arrow_up_rounded
                        : Icons.keyboard_arrow_down_rounded,
                    color: p.muted,
                  ),
                ],
              ),
            ),
          ),
          if (showQuantDetails)
            Padding(
              padding: EdgeInsets.fromLTRB(
                compact ? 10 : 14,
                0,
                compact ? 10 : 14,
                compact ? 12 : 16,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Divider(color: _hairline, height: 18),
                  _buildKpiStrip(compact: compact, live: live),
                  const SizedBox(height: 14),
                  _buildSignalBeacons(
                    compact: compact,
                    signals: signals,
                    live: live,
                  ),
                  const SizedBox(height: 16),
                  _buildModuleASurfaceAndMatrix(
                    compact: compact,
                    wide: wide,
                    assetData: assetData,
                    live: live,
                  ),
                  const SizedBox(height: 16),
                  _buildSignalBacktestSection(
                    compact: compact,
                    wide: wide,
                    assetData: assetData,
                  ),
                  const SizedBox(height: 16),
                  _buildModuleBScorecardAndTimeline(
                    compact: compact,
                    wide: wide,
                    assetData: assetData,
                    evalWindow: evalWindow,
                  ),
                  const SizedBox(height: 16),
                  _buildMethodologyDrawer(
                    compact: compact,
                    wide: wide,
                    assetData: assetData,
                    pitScale: pitScale,
                    evalWindow: evalWindow,
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildHeroSwitchWrap() {
    return Wrap(
      spacing: 10,
      runSpacing: 8,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        _buildSegmentedSwitch(
          options: [
            (
              'SPY',
              w('SPY · S&P 500', 'SPY · 标普500'),
              const ValueKey('cta-asset-SPY'),
            ),
            (
              'QQQ',
              w('QQQ · Nasdaq-100', 'QQQ · 纳指100'),
              const ValueKey('cta-asset-QQQ'),
            ),
          ],
          current: selectedAsset,
          activeColor: _mint,
          onSelect: _selectAsset,
        ),
        _buildSegmentedSwitch(
          options: [
            (
              '5D',
              w('5D (1W)', '5D（1周）'),
              const ValueKey('cta-horizon-5D'),
            ),
            (
              '10D',
              w('10D (2W)', '10D（2周）'),
              const ValueKey('cta-horizon-10D'),
            ),
          ],
          current: selectedHorizon,
          activeColor: _sky,
          onSelect: _selectHorizon,
        ),
      ],
    );
  }

  Widget _buildSegmentedSwitch({
    required List<(String, String, Key)> options,
    required String current,
    required Color activeColor,
    required ValueChanged<String> onSelect,
  }) {
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: _surfaceRaised,
        borderRadius: BorderRadius.circular(9),
        border: Border.all(color: _hairline),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final opt in options)
            Flexible(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 1),
                child: InkWell(
                  key: opt.$3,
                  borderRadius: BorderRadius.circular(6),
                  onTap: () => onSelect(opt.$1),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 9,
                      vertical: 7,
                    ),
                    decoration: BoxDecoration(
                      color: current == opt.$1
                          ? activeColor.withValues(alpha: 0.18)
                          : Colors.transparent,
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(
                        color: current == opt.$1
                            ? activeColor.withValues(alpha: 0.65)
                            : Colors.transparent,
                      ),
                    ),
                    child: Text(
                      opt.$2,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: current == opt.$1 ? p.text : p.muted,
                        fontSize: 12,
                        fontWeight: current == opt.$1
                            ? FontWeight.w700
                            : FontWeight.w500,
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildKpiStrip({
    required bool compact,
    required Map<String, dynamic> live,
  }) {
    final spot = _fmtPrice(live['spotClose']);
    final posComb = _fmtSignedB(live['posCombinedSysB']);
    final delev = _fmtSignedB(live['recentCumDeleveragingB']);
    final fCarver = number(live['fCarver']);
    final fSma = number(live['fSma']);
    final pctile = number(live['carverForecast12YrPercentile']);
    final vixRatio = number(live['vixVix3mRatio']);
    final vixInverted = live['vixBackwardation'] == true;
    final vixClose = number(live['vixClose']);
    final vix3mClose = number(live['vix3mClose']);
    final asym3 = number(live['marginalAsymmetry3Pct5d']);
    final asym5 = number(live['marginalAsymmetry5Pct5d']);

    final is5d = selectedHorizon == '5D';
    final flipPx = is5d
        ? live['zeroNetFlowBreakeven5dPx']
        : live['zeroNetFlowBreakeven10dPx'];
    final flipPct = is5d
        ? live['zeroNetFlowBreakeven5dPct']
        : live['zeroNetFlowBreakeven10dPct'];
    final flatComb = is5d
        ? live['flatInertia5dCombinedB']
        : live['flatInertia10dCombinedB'];

    final cards = <Widget>[
      _buildKpiTile(
        eyebrow: w('$selectedAsset SPOT CLOSE', '$selectedAsset 最新收盘价'),
        value: spot,
        accent: p.text,
        subtext: w(
          'Sys Exposure $posComb · 25D Deleveraging $delev',
          '当前系统化净敞口 $posComb · 近 25 日已去杠杆 $delev',
        ),
      ),
      _buildKpiTile(
        eyebrow: w('CARVER FORECAST (F)', 'CARVER 连续趋势强度 (F)'),
        value: fCarver.toStringAsFixed(2),
        accent: fCarver <= -10
            ? _mint
            : (fCarver < 0 ? _coral : _sky),
        subtext: w(
          '12Y ${pctile.toStringAsFixed(1)}%ile · Binary SMA F = ${fSma.toStringAsFixed(1)}',
          '12 年历史 ${pctile.toStringAsFixed(1)}% 分位 · 传统均线 F = ${fSma.toStringAsFixed(1)}',
        ),
      ),
      _buildKpiTile(
        eyebrow: w('VIX / VIX3M TERM LOCK', 'VIX / VIX3M 期现结构锁'),
        value: vixRatio.toStringAsFixed(3),
        accent: vixInverted ? _amber : _mint,
        subtext: vixInverted
            ? w(
                'BACKWARDATION (${vixClose.toStringAsFixed(2)} / ${vix3mClose.toStringAsFixed(2)}) · Lock ON',
                '期现倒挂（${vixClose.toStringAsFixed(2)} / ${vix3mClose.toStringAsFixed(2)}）· 风控锁激活',
              )
            : w(
                'CONTANGO (${vixClose.toStringAsFixed(2)} / ${vix3mClose.toStringAsFixed(2)}) · Clear',
                '正向升水（${vixClose.toStringAsFixed(2)} / ${vix3mClose.toStringAsFixed(2)}）· 常态波动',
              ),
      ),
      _buildKpiTile(
        eyebrow: w('MARGINAL CONVEXITY (+3%/-3%)', '纯价格边际凸性比 (+3%/-3%)'),
        value: '${asym3.toStringAsFixed(2)}x',
        accent: asym3 >= 1.8 ? _mint : _sky,
        subtext: w(
          '+5% / -5% Convexity: ${asym5.toStringAsFixed(2)}x (Threshold >= 1.80x)',
          '+5% / -5% 边际凸性比：${asym5.toStringAsFixed(2)}x（触发阈值 >= 1.80x）',
        ),
      ),
      _buildKpiTile(
        eyebrow: w(
          '$selectedHorizon \$0B BREAKEVEN FLIP',
          '$selectedHorizon 净流归零翻转价 (\$0B)',
        ),
        value: nullableNumber(flipPx) != null
            ? '${_fmtPrice(flipPx)} (${_fmtSignedPct(flipPct)})'
            : w('Beyond +8%', '高于 +8%'),
        accent: _amber,
        subtext: w(
          '0% Flat Inertia Flow: ${_fmtSignedB(flatComb)} ($selectedHorizon)',
          '0% 横盘惯性净流：${_fmtSignedB(flatComb)}（$selectedHorizon 窗口）',
        ),
      ),
    ];

    if (compact) {
      return Column(
        children: [
          for (var i = 0; i < cards.length; i++) ...[
            if (i > 0) const SizedBox(height: 8),
            cards[i],
          ],
        ],
      );
    }

    return LayoutBuilder(
      builder: (context, c) {
        if (c.maxWidth < 1180) {
          final halfW = (c.maxWidth - 10) / 2;
          return Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              for (var i = 0; i < cards.length; i++)
                SizedBox(
                  width: i == cards.length - 1 ? c.maxWidth : halfW,
                  child: cards[i],
                ),
            ],
          );
        }
        return IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (var i = 0; i < cards.length; i++) ...[
                if (i > 0) const SizedBox(width: 10),
                Expanded(child: cards[i]),
              ],
            ],
          ),
        );
      },
    );
  }

  Widget _buildKpiTile({
    required String eyebrow,
    required String value,
    required Color accent,
    required String subtext,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 12),
      decoration: BoxDecoration(
        color: _surface,
        borderRadius: BorderRadius.circular(11),
        border: Border.all(color: _hairline),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            eyebrow,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: p.muted,
              fontSize: 10.5,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.35,
            ),
          ),
          const SizedBox(height: 6),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              value,
              style: TextStyle(
                color: accent,
                fontSize: 19,
                fontWeight: FontWeight.w800,
                letterSpacing: -0.3,
              ),
            ),
          ),
          const SizedBox(height: 5),
          Text(
            subtext,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: p.muted,
              fontSize: 11.2,
              height: 1.3,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSignalBeacons({
    required bool compact,
    required Map<String, dynamic> signals,
    required Map<String, dynamic> live,
  }) {
    final primary = asMap(signals['primaryExhaustionBuy']);
    final vixGuard = asMap(signals['vixBackwardationGuardrail']);

    final primaryActive = primary['active'] == true;
    final triggerRank = nullableNumber(primary['triggerRank'])?.round();
    final completedEps = number(primary['completedEpisodes']).round();
    final curF = number(primary['currentF']);
    final curConv3 = number(primary['currentConvexity3Pct']);
    final oos = asMap(primary['oosStats']);
    final h5 = asMap(oos['5D']);
    final h21 = asMap(oos['21D']);
    final h63 = asMap(oos['63D']);

    final vixInverted = vixGuard['vixInverted'] == true;
    final vixRatio = number(vixGuard['vixRatio']);
    final invDropRate = number(vixGuard['inverted10dDropGe2PctRate']);
    final calmDropRate = number(vixGuard['calm10dDropGe2PctRate']);
    final invRvol = number(vixGuard['inverted5dRvolPct']);
    final baseRvol = number(vixGuard['base5dRvolPct']);
    final pVol = vixGuard['pValVol5d'];
    final recentBreach = text(vixGuard['recentCliffBreachDate']);

    final buyCard = Container(
      key: const ValueKey('cta-signal-exhaustion'),
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(
        color: primaryActive
            ? _mint.withValues(alpha: 0.08)
            : _surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: primaryActive
              ? _mint.withValues(alpha: 0.65)
              : _hairline,
          width: primaryActive ? 1.4 : 1.0,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                primaryActive
                    ? Icons.radar_rounded
                    : Icons.track_changes_rounded,
                size: 17,
                color: primaryActive ? _mint : _sky,
              ),
              const SizedBox(width: 7),
              Expanded(
                child: Text(
                  w(
                    'PRIMARY ALPHA SIGNAL · Carver Marginal Short Exhaustion',
                    '核心左侧买点信号 · Carver 深度空头边际耗尽反转',
                  ),
                  style: TextStyle(
                    color: p.text,
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: primaryActive
                      ? _mint.withValues(alpha: 0.2)
                      : _amber.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(
                    color: primaryActive ? _mint : _amber.withValues(alpha: 0.5),
                  ),
                ),
                child: Text(
                  primaryActive
                      ? w(
                          'ACTIVE · #${triggerRank ?? (completedEps + 1)} Trigger',
                          '已触发 · 历史第 ${triggerRank ?? (completedEps + 1)} 次',
                        )
                      : w(
                          'DEEP SHORT WATCH (${curConv3.toStringAsFixed(2)}x / 1.80x)',
                          '深度超卖观察（凸性 ${curConv3.toStringAsFixed(2)}x / 1.80x）',
                        ),
                  style: TextStyle(
                    color: primaryActive ? _mint : _amber,
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            w(
              'Rule: Carver F <= -10.0 (now ${curF.toStringAsFixed(2)}) AND +3%/-3% Pure Marginal Convexity >= 1.80x (now ${curConv3.toStringAsFixed(2)}x). Captures mechanical selling exhaustion where upside short-covering dwarfs residual downside supply.',
              '触发条件：Carver F <= -10.0（当前 ${curF.toStringAsFixed(2)}）且 +3%/-3% 纯价格边际凸性比 >= 1.80x（当前 ${curConv3.toStringAsFixed(2)}x），识别机械去杠杆尾声的非对称逼空赔率。',
            ),
            style: TextStyle(color: p.muted, fontSize: 12, height: 1.4),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              _statPill(
                w(
                  '+5D Win ${number(h5['winRatePct']).toStringAsFixed(1)}% (${_fmtSignedPct(h5['meanRetPct'])})',
                  '+5D 胜率 ${number(h5['winRatePct']).toStringAsFixed(1)}%（均值 ${_fmtSignedPct(h5['meanRetPct'])}）',
                ),
                _mint,
              ),
              _statPill(
                w(
                  '+21D Win ${number(h21['winRatePct']).toStringAsFixed(1)}% (${_fmtSignedPct(h21['meanRetPct'])})',
                  '+21D 胜率 ${number(h21['winRatePct']).toStringAsFixed(1)}%（均值 ${_fmtSignedPct(h21['meanRetPct'])}）',
                ),
                _sky,
              ),
              _statPill(
                w(
                  '+63D ${number(h63['winCount']).round()}/${number(h63['nEp']).round()} (${number(h63['winRatePct']).toStringAsFixed(0)}% Win · ${_fmtSignedPct(h63['meanRetPct'])} · p=${_fmtPVal(h63['pValRet'])})',
                  '+63D ${number(h63['winCount']).round()}/${number(h63['nEp']).round()} 胜（胜率 ${number(h63['winRatePct']).toStringAsFixed(0)}% · 均值 ${_fmtSignedPct(h63['meanRetPct'])} · p=${_fmtPVal(h63['pValRet'])}）',
                ),
                _mint,
              ),
            ],
          ),
        ],
      ),
    );

    final vixCard = Container(
      key: const ValueKey('cta-signal-vix-lock'),
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(
        color: vixInverted
            ? _amber.withValues(alpha: 0.08)
            : _surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: vixInverted
              ? _amber.withValues(alpha: 0.65)
              : _hairline,
          width: vixInverted ? 1.4 : 1.0,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                vixInverted
                    ? Icons.warning_amber_rounded
                    : Icons.shield_outlined,
                size: 17,
                color: vixInverted ? _amber : _mint,
              ),
              const SizedBox(width: 7),
              Expanded(
                child: Text(
                  w(
                    'RISK-OFF GUARDRAIL · VIX Backwardation Cliff Lock',
                    '右侧风控护栏 · VIX 期现倒挂破崖波动率锁',
                  ),
                  style: TextStyle(
                    color: p.text,
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: vixInverted
                      ? _amber.withValues(alpha: 0.2)
                      : _mint.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(
                    color: vixInverted ? _amber : _mint.withValues(alpha: 0.5),
                  ),
                ),
                child: Text(
                  vixInverted
                      ? w(
                          'LOCK ACTIVE (${vixRatio.toStringAsFixed(3)} >= 1.00)',
                          '倒挂锁开启（${vixRatio.toStringAsFixed(3)} >= 1.00）',
                        )
                      : w(
                          'CONTANGO CLEAR (${vixRatio.toStringAsFixed(3)})',
                          '常态升水（${vixRatio.toStringAsFixed(3)}）',
                        ),
                  style: TextStyle(
                    color: vixInverted ? _amber : _mint,
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            w(
              'Never short an unconditional CTA cliff breach in VIX contango (high V-whipsaw risk). When VIX/VIX3M >= 1.00, Vol-Control + CTA deleveraging resonance triples cascade probability — cap gross beta & scale in rather than chasing leverage.',
              '严禁在 VIX 正向升水期盲目追空破位（极易遭遇 V 型逼空打脸）；仅当 VIX/VIX3M >= 1.00 期现倒挂时，波动率基金与 CTA 抛盘形成流动性共振，须严控总杠杆并分批左侧承接。',
            ),
            style: TextStyle(color: p.muted, fontSize: 12, height: 1.4),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              _statPill(
                w(
                  '10D Drop >= 2%: ${calmDropRate.toStringAsFixed(1)}% -> ${invDropRate.toStringAsFixed(1)}%',
                  '10D 续跌 >= 2% 概率：${calmDropRate.toStringAsFixed(1)}% -> ${invDropRate.toStringAsFixed(1)}%',
                ),
                _amber,
              ),
              _statPill(
                w(
                  '5D RVol: ${baseRvol.toStringAsFixed(1)}% -> ${invRvol.toStringAsFixed(1)}% (p=${_fmtPVal(pVol)})',
                  '5D 实现波动率：${baseRvol.toStringAsFixed(1)}% -> ${invRvol.toStringAsFixed(1)}%（p=${_fmtPVal(pVol)}）',
                ),
                _coral,
              ),
              if (recentBreach.isNotEmpty)
                _statPill(
                  w(
                    'Recent Cliff Alert: $recentBreach',
                    '近期破崖预警日：$recentBreach',
                  ),
                  _lilac,
                ),
            ],
          ),
        ],
      ),
    );

    if (compact) {
      return Column(
        children: [
          buyCard,
          const SizedBox(height: 10),
          vixCard,
        ],
      );
    }
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(child: buyCard),
        const SizedBox(width: 12),
        Expanded(child: vixCard),
      ],
    );
  }

  Widget _statPill(String label, Color accent) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: accent.withValues(alpha: 0.11),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: accent.withValues(alpha: 0.35)),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: accent,
          fontSize: 11,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }

  Widget _buildModuleASurfaceAndMatrix({
    required bool compact,
    required bool wide,
    required Map<String, dynamic> assetData,
    required Map<String, dynamic> live,
  }) {
    final curve = asList(assetData['flowCurve']);
    final is5d = selectedHorizon == '5D';
    final matrix = asList(is5d ? assetData['matrix5d'] : assetData['matrix10d']);
    final flipPct = nullableNumber(
      is5d
          ? live['zeroNetFlowBreakeven5dPct']
          : live['zeroNetFlowBreakeven10dPct'],
    );
    final flipPx = nullableNumber(
      is5d
          ? live['zeroNetFlowBreakeven5dPx']
          : live['zeroNetFlowBreakeven10dPx'],
    );

    final activeIdx = (hoverCurveIndex >= 0 && hoverCurveIndex < curve.length)
        ? hoverCurveIndex
        : curve.indexWhere((pt) => number(pt['movePct']).abs() < 1e-6);
    final inspectPt = (activeIdx >= 0 && activeIdx < curve.length)
        ? curve[activeIdx]
        : const <String, dynamic>{};

    final margKey = is5d ? 'marginalCarver5dB' : 'marginalCarver10dB';
    final combKey = is5d ? 'combined5dB' : 'combined10dB';
    final carvKey = is5d ? 'carver5dB' : 'carver10dB';
    final vcKey = is5d ? 'vc5dB' : 'vc10dB';

    final chartCard = Container(
      padding: EdgeInsets.all(compact ? 14 : 16),
      decoration: BoxDecoration(
        color: _obsidian,
        borderRadius: BorderRadius.circular(13),
        border: Border.all(color: _hairline),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            w(
              'A. Dual-Track Price-Shock Flow Sensitivity Curve ($selectedAsset · $selectedHorizon)',
              'A. 价格冲击双轨资金流敏感度曲线（$selectedAsset · $selectedHorizon）',
            ),
            style: TextStyle(
              color: p.text,
              fontSize: 15,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            w(
              'Solid curve isolates Pure Price Marginal Impulse vs 0% Flat; dashed curve shows Combined Net Flow (incl. T-3 inertia & Vol-Control).',
              '实线剥离横盘惯性、刻画纯价格变动激发的边际冲量；虚线展示含 T-3 缓冲惯性与波动率目标基金在内的系统化总净流向。',
            ),
            style: TextStyle(color: p.muted, fontSize: 12, height: 1.35),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 14,
            runSpacing: 6,
            children: [
              _legendItem(
                color: _mint,
                dashed: false,
                label: w(
                  'Pure Marginal Impulse vs 0% Flat (\$B)',
                  '纯价格边际冲量（相对 0% 横盘，\$B）',
                ),
              ),
              _legendItem(
                color: _sky,
                dashed: true,
                label: w(
                  'Combined Net Systematic Flow (\$B)',
                  '系统化合并总净流（CTA + Vol-Control，\$B）',
                ),
              ),
              if (flipPx != null && flipPct != null)
                _legendItem(
                  color: _amber,
                  dashed: false,
                  diamond: true,
                  label: w(
                    '\$0B Flip: ${_fmtPrice(flipPx)} (${_fmtSignedPct(flipPct)})',
                    '\$0B 净流归零点：${_fmtPrice(flipPx)}（${_fmtSignedPct(flipPct)}）',
                  ),
                ),
            ],
          ),
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
            decoration: BoxDecoration(
              color: _surface,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: _hairline),
            ),
            child: Wrap(
              spacing: 14,
              runSpacing: 4,
              children: [
                Text(
                  w(
                    'Shock: ${_fmtSignedPct(inspectPt['movePct'])} (${_fmtPrice(inspectPt['targetPrice'])})',
                    '冲击幅度：${_fmtSignedPct(inspectPt['movePct'])}（目标价 ${_fmtPrice(inspectPt['targetPrice'])}）',
                  ),
                  style: TextStyle(
                    color: p.text,
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                Text(
                  w(
                    'Pure Marginal: ${_fmtSignedB(inspectPt[margKey])}',
                    '纯边际冲量：${_fmtSignedB(inspectPt[margKey])}',
                  ),
                  style: TextStyle(
                    color: number(inspectPt[margKey]) >= 0 ? _mint : _coral,
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                Text(
                  w(
                    'Combined Net: ${_fmtSignedB(inspectPt[combKey])}',
                    '合并总净流：${_fmtSignedB(inspectPt[combKey])}',
                  ),
                  style: const TextStyle(
                    color: _sky,
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                Text(
                  w(
                    'Carver CTA: ${_fmtSignedB(inspectPt[carvKey])} · Vol-Ctrl: ${_fmtSignedB(inspectPt[vcKey])}',
                    'Carver CTA：${_fmtSignedB(inspectPt[carvKey])} · 波动率基金：${_fmtSignedB(inspectPt[vcKey])}',
                  ),
                  style: TextStyle(color: p.muted, fontSize: 11.5),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          SizedBox(
            height: compact ? 245 : 295,
            child: LayoutBuilder(
              builder: (context, box) {
                void updateHover(Offset localPos) {
                  if (curve.isEmpty) return;
                  const padLeft = 52.0;
                  const padRight = 16.0;
                  final plotW = math.max(1.0, box.maxWidth - padLeft - padRight);
                  final rel = ((localPos.dx - padLeft) / plotW).clamp(0.0, 1.0);
                  final idx = (rel * (curve.length - 1)).round();
                  if (idx != hoverCurveIndex) {
                    setState(() => hoverCurveIndex = idx);
                  }
                }

                return MouseRegion(
                  onHover: (ev) => updateHover(ev.localPosition),
                  onExit: (_) => setState(() => hoverCurveIndex = -1),
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTapDown: (ev) => updateHover(ev.localPosition),
                    onHorizontalDragUpdate: (ev) =>
                        updateHover(ev.localPosition),
                    child: CustomPaint(
                      key: const ValueKey('cta-dual-track-curve-canvas'),
                      size: Size(box.maxWidth, compact ? 245 : 295),
                      painter: _CtaDualTrackCurvePainter(
                        curve: curve,
                        marginalKey: margKey,
                        combinedKey: combKey,
                        flipPct: flipPct,
                        hoverIndex: activeIdx,
                        textColor: p.text,
                        mutedColor: p.muted,
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );

    final matrixCard = Container(
      padding: EdgeInsets.all(compact ? 14 : 16),
      decoration: BoxDecoration(
        color: _obsidian,
        borderRadius: BorderRadius.circular(13),
        border: Border.all(color: _hairline),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            w(
              'Exact Price-Trigger Flow Matrix ($selectedAsset · $selectedHorizon)',
              '精确点位触发资金流矩阵（$selectedAsset · $selectedHorizon）',
            ),
            style: TextStyle(
              color: p.text,
              fontSize: 15,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            w(
              'Amber row pinpoints exact \$0B net-flow breakeven price where upside short-covering offsets T-3 inertia.',
              '琥珀色高亮行标定空头回补完全抵消横盘惯性抛盘的 \$0B 净流翻转目标价。',
            ),
            style: TextStyle(color: p.muted, fontSize: 12, height: 1.35),
          ),
          const SizedBox(height: 10),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minWidth: 520),
              child: Table(
                columnWidths: const {
                  0: FlexColumnWidth(1.25),
                  1: FlexColumnWidth(1.15),
                  2: FlexColumnWidth(1.25),
                  3: FlexColumnWidth(1.15),
                  4: FlexColumnWidth(1.10),
                  5: FlexColumnWidth(1.25),
                  6: FlexColumnWidth(0.90),
                },
                defaultVerticalAlignment: TableCellVerticalAlignment.middle,
                children: [
                  TableRow(
                    decoration: const BoxDecoration(
                      border: Border(bottom: BorderSide(color: _hairline)),
                    ),
                    children: [
                      _th(w('Move', '涨跌幅'), alignLeft: true),
                      _th(w('Price', '目标价')),
                      _th(w('Marginal', '纯边际')),
                      _th(w('Carver CTA', 'CTA 流')),
                      _th(w('Vol-Ctrl', '波动率流')),
                      _th(w('Combined', '合并净流')),
                      _th(w('End F', '期末 F')),
                    ],
                  ),
                  for (final row in matrix) _buildMatrixTableRow(row),
                ],
              ),
            ),
          ),
        ],
      ),
    );

    if (!wide) {
      return Column(
        children: [
          chartCard,
          const SizedBox(height: 14),
          matrixCard,
        ],
      );
    }
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(flex: 11, child: chartCard),
        const SizedBox(width: 14),
        Expanded(flex: 10, child: matrixCard),
      ],
    );
  }

  TableRow _buildMatrixTableRow(Map<String, dynamic> row) {
    final isBreakeven = row['isBreakevenRow'] == true;
    final isBaseline = row['isBaselineRow'] == true;
    final movePct = number(row['movePct']);
    final margB = number(row['marginalCarverFlowB']);
    final combB = number(row['combinedFlowB']);

    final bg = isBreakeven
        ? _amber.withValues(alpha: 0.14)
        : (isBaseline
              ? _surfaceRaised
              : Colors.transparent);

    final moveLabel = isBreakeven
        ? '${_fmtSignedPct(movePct)} ★'
        : (isBaseline ? '0.00% (Flat)' : _fmtSignedPct(movePct));

    return TableRow(
      decoration: BoxDecoration(
        color: bg,
        border: Border(
          bottom: BorderSide(
            color: isBreakeven
                ? _amber.withValues(alpha: 0.45)
                : _hairline.withValues(alpha: 0.55),
          ),
        ),
      ),
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 7, horizontal: 6),
          child: Text(
            moveLabel,
            style: TextStyle(
              color: isBreakeven
                  ? _amber
                  : (isBaseline ? p.text : p.muted),
              fontSize: 11.5,
              fontWeight: (isBreakeven || isBaseline)
                  ? FontWeight.w800
                  : FontWeight.w600,
            ),
          ),
        ),
        _td(_fmtPrice(row['targetPrice']), highlight: isBreakeven ? _amber : p.text),
        _td(
          _fmtSignedB(margB),
          highlight: margB > 0.05 ? _mint : (margB < -0.05 ? _coral : p.muted),
          bold: true,
        ),
        _td(_fmtSignedB(row['carverCtaFlowB'])),
        _td(_fmtSignedB(row['volControlFlowB'])),
        _td(
          isBreakeven ? '\$0.00B' : _fmtSignedB(combB),
          highlight: isBreakeven
              ? _amber
              : (combB > 0.05 ? _mint : (combB < -0.05 ? _sky : p.text)),
          bold: true,
        ),
        _td(number(row['projectedCarverForecast']).toStringAsFixed(1)),
      ],
    );
  }

  Widget _th(String label, {bool alignLeft = false}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 7, horizontal: 6),
      child: Text(
        label,
        textAlign: alignLeft ? TextAlign.left : TextAlign.right,
        style: TextStyle(
          color: p.muted,
          fontSize: 10.8,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }

  Widget _td(String value, {Color? highlight, bool bold = false}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 7, horizontal: 6),
      child: Text(
        value,
        textAlign: TextAlign.right,
        style: TextStyle(
          color: highlight ?? p.muted,
          fontSize: 11.5,
          fontWeight: bold ? FontWeight.w700 : FontWeight.w500,
        ),
      ),
    );
  }

  Widget _legendItem({
    required Color color,
    required bool dashed,
    required String label,
    bool diamond = false,
  }) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (diamond)
          Icon(Icons.diamond_rounded, size: 12, color: color)
        else
          Container(
            width: 18,
            height: 2.5,
            decoration: BoxDecoration(
              color: dashed ? Colors.transparent : color,
              border: dashed
                  ? Border(bottom: BorderSide(color: color, width: 2))
                  : null,
            ),
          ),
        const SizedBox(width: 6),
        Flexible(
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: p.muted,
              fontSize: 11.2,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildModuleBScorecardAndTimeline({
    required bool compact,
    required bool wide,
    required Map<String, dynamic> assetData,
    required Map<String, dynamic> evalWindow,
  }) {
    final score = asMap(assetData['empiricalScorecard']);
    final r2 = number(score['flowSurfaceEndpointR2']);
    final uncond = asMap(score['unconditionalCliffBreach']);
    final uncondCarver = asMap(uncond['carver']);
    final uncondSma = asMap(uncond['sma']);
    final whipCarver = asMap(uncondCarver['whipsaw']);
    final whipSma = asMap(uncondSma['whipsaw']);
    final c21 = asMap(asMap(uncondCarver['horizons'])['21D']);

    final vixCliff = asMap(score['vixBackwardationCliff']);
    final vixInv = asMap(vixCliff['inverted']);
    final vixCalm = asMap(vixCliff['contango']);
    final inv5 = asMap(asMap(vixInv['horizons'])['5D']);
    final whipInv = asMap(vixInv['whipsaw']);
    final whipCalm = asMap(vixCalm['whipsaw']);

    final alpha = asMap(score['shortExhaustionAlpha']);
    final carvMarg = asMap(alpha['carverMarginal']);
    final smaExh = asMap(alpha['smaExhaustion']);
    final cm63 = asMap(asMap(carvMarg['horizons'])['63D']);
    final sm63 = asMap(asMap(smaExh['horizons'])['63D']);

    final timeline = asList(assetData['historicalTimeline']);
    final selectedEp = timeline.firstWhere(
      (e) => text(e['id']) == selectedEpisodeId,
      orElse: () => timeline.isNotEmpty ? timeline.last : const <String, dynamic>{},
    );

    final startDt = text(evalWindow['start'], '2014-01-02');
    final endDt = text(evalWindow['end'], '2026-11-20');
    final nDays = number(evalWindow['tradingDays']).round();

    final verdictCards = <Widget>[
      _buildVerdictCard(
        badge: w('FORBIDDEN MYTH · p = ${_fmtPVal(c21['pValRet'])}', '证伪陷阱 · p = ${_fmtPVal(c21['pValRet'])}'),
        badgeColor: _coral,
        title: w(
          '1. Never Short Unconditional Breakdowns',
          '1. 严禁无条件追空破位“抛压崖”',
        ),
        body: w(
          'Shorting mechanical CTA cliff breaches or SMA50/100 crosses fails OOS: ${number(whipCarver['whipsawRally21dGt2PctRate']).toStringAsFixed(1)}% (Carver) and ${number(whipSma['whipsawRally21dGt2PctRate']).toStringAsFixed(1)}% (SMA) suffer >+2% V-reversal squeezes within 21D.',
          '盲目在破位日追空极易被机构限价买盘反杀：Carver 破崖后 21 日内遭遇 >+2% V 型逼空的比例高达 ${number(whipCarver['whipsawRally21dGt2PctRate']).toStringAsFixed(1)}%（传统均线破位更高达 ${number(whipSma['whipsawRally21dGt2PctRate']).toStringAsFixed(1)}%），无显著做空超额收益。',
        ),
      ),
      _buildVerdictCard(
        badge: w('VOLATILITY FILTER · p = ${_fmtPVal(inv5['pValVol'])}', '波动率分水岭 · p = ${_fmtPVal(inv5['pValVol'])}'),
        badgeColor: _amber,
        title: w(
          '2. VIX Backwardation Separates Cascades',
          '2. VIX 期现倒挂区分真雪崩与假摔',
        ),
        body: w(
          'Conditioning cliff breaches on VIX/VIX3M >= 1.00 lifts 10D >=2% follow-through drops from ${number(whipCalm['furtherDrop10dGe2PctRate']).toStringAsFixed(1)}% to ${number(whipInv['furtherDrop10dGe2PctRate']).toStringAsFixed(1)}% and 5D RVol to ${number(inv5['fwdRvolMeanPct']).toStringAsFixed(1)}%.',
          '叠加 VIX/VIX3M >= 1.00 期现倒挂过滤后，破崖后 10 日续跌 >=2% 概率从升水期的 ${number(whipCalm['furtherDrop10dGe2PctRate']).toStringAsFixed(1)}% 跃升至 ${number(whipInv['furtherDrop10dGe2PctRate']).toStringAsFixed(1)}%，5D 实现波动率飙升至 ${number(inv5['fwdRvolMeanPct']).toStringAsFixed(1)}%。',
        ),
      ),
      _buildVerdictCard(
        badge: w('PROVEN ALPHA · p = ${_fmtPVal(cm63['pValRet'])}', '高显著性买点 · p = ${_fmtPVal(cm63['pValRet'])}'),
        badgeColor: _mint,
        title: w(
          '3. Carver Continuous Exhaustion Beats SMA',
          '3. Carver 边际耗尽完胜传统均线择时',
        ),
        body: w(
          'Carver marginal exhaustion delivers ${number(cm63['winCount']).round()}/${number(cm63['nEp']).round()} (${number(cm63['winRatePct']).toStringAsFixed(0)}%) +63D win rate and ${_fmtSignedPct(cm63['meanRetPct'])} mean return vs noisy binary SMA exhaustion (p=${_fmtPVal(sm63['pValRet'])}).',
          'Carver 连续边际耗尽信号在 +63D 窗口录得 ${number(cm63['winCount']).round()}/${number(cm63['nEp']).round()}（${number(cm63['winRatePct']).toStringAsFixed(0)}% 胜率、均值 ${_fmtSignedPct(cm63['meanRetPct'])}），显著优于频繁反复的传统均线（p=${_fmtPVal(sm63['pValRet'])}）。',
        ),
      ),
    ];

    return Container(
      padding: EdgeInsets.all(compact ? 14 : 18),
      decoration: BoxDecoration(
        color: _obsidian,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: _hairline),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 10,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                w(
                  'B. 12-Year Out-of-Sample Empirical Scorecard & Battleground Timeline ($selectedAsset)',
                  'B. 12 年样本外实证计分卡与六大历史极端行情复盘（$selectedAsset）',
                ),
                style: TextStyle(
                  color: p.text,
                  fontSize: 15.5,
                  fontWeight: FontWeight.w800,
                ),
              ),
              _statPill(
                w(
                  '$startDt -> $endDt ($nDays Days) · 5D Flow Surface R² = ${(r2 * 100).toStringAsFixed(1)}%',
                  '$startDt 至 $endDt（$nDays 交易日）· 5D 资金流曲面拟合优度 R² = ${(r2 * 100).toStringAsFixed(1)}%',
                ),
                _sky,
              ),
            ],
          ),
          const SizedBox(height: 12),
          if (!wide)
            Column(
              children: [
                for (var i = 0; i < verdictCards.length; i++) ...[
                  if (i > 0) const SizedBox(height: 10),
                  verdictCards[i],
                ],
              ],
            )
          else
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (var i = 0; i < verdictCards.length; i++) ...[
                  if (i > 0) const SizedBox(width: 12),
                  Expanded(child: verdictCards[i]),
                ],
              ],
            ),
          const SizedBox(height: 16),
          Text(
            w(
              'Interactive Regime Battlegrounds (incl. 2022 Slow-Bear Model Caveat)',
              '六大历史典型战役逐日检验（含 2022 加息慢熊盲区诚实披露）',
            ),
            style: TextStyle(
              color: p.text,
              fontSize: 13.5,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final ep in timeline) _buildEpisodeChip(ep),
            ],
          ),
          if (selectedEp.isNotEmpty) ...[
            const SizedBox(height: 12),
            _buildSelectedEpisodeDetail(selectedEp, compact: compact),
          ],
        ],
      ),
    );
  }

  Widget _buildVerdictCard({
    required String badge,
    required Color badgeColor,
    required String title,
    required String body,
  }) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: _surface,
        borderRadius: BorderRadius.circular(11),
        border: Border.all(color: _hairline),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
            decoration: BoxDecoration(
              color: badgeColor.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(5),
              border: Border.all(color: badgeColor.withValues(alpha: 0.4)),
            ),
            child: Text(
              badge,
              style: TextStyle(
                color: badgeColor,
                fontSize: 10.5,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            title,
            style: TextStyle(
              color: p.text,
              fontSize: 13.5,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            body,
            style: TextStyle(
              color: p.muted,
              fontSize: 11.8,
              height: 1.42,
            ),
          ),
        ],
      ),
    );
  }

  Color _verdictColor(String verdict) {
    switch (verdict) {
      case 'HIT':
      case 'LIVE_ACTIVE':
        return _mint;
      case 'CAVEAT':
        return _coral;
      case 'PARTIAL':
      case 'LIVE_WATCH':
        return _amber;
      default:
        return _sky;
    }
  }

  String _verdictLabel(String verdict) {
    switch (verdict) {
      case 'HIT':
        return w('VALIDATED HIT', '精准命中');
      case 'CAVEAT':
        return w('SLOW-BEAR CAVEAT', '慢熊盲区披露');
      case 'PARTIAL':
        return w('CLIFF HIT · V-BOUNCE', '预警命中 · 未触极值');
      case 'LIVE_ACTIVE':
        return w('LIVE · BUY TRIGGERED', '实时 · 买点已触发');
      case 'LIVE_WATCH':
        return w('LIVE · OVERSOLD WATCH', '实时 · 深度超卖观察');
      default:
        return verdict;
    }
  }

  Widget _buildEpisodeChip(Map<String, dynamic> ep) {
    final id = text(ep['id']);
    final selected = id == selectedEpisodeId;
    final verdict = text(ep['verdict']);
    final accent = _verdictColor(verdict);
    return InkWell(
      key: ValueKey('cta-episode-$id'),
      borderRadius: BorderRadius.circular(8),
      onTap: () => setState(() => selectedEpisodeId = id),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
        decoration: BoxDecoration(
          color: selected ? accent.withValues(alpha: 0.16) : _surface,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color: selected ? accent : _hairline,
            width: selected ? 1.3 : 1.0,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 7,
              height: 7,
              decoration: BoxDecoration(color: accent, shape: BoxShape.circle),
            ),
            const SizedBox(width: 7),
            Text(
              w(text(ep['titleEn']), text(ep['titleZh'])),
              style: TextStyle(
                color: selected ? p.text : p.muted,
                fontSize: 12,
                fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSelectedEpisodeDetail(
    Map<String, dynamic> ep, {
    required bool compact,
  }) {
    final verdict = text(ep['verdict']);
    final accent = _verdictColor(verdict);
    final cliffDates = (ep['cliffBreachDates'] as List? ?? const [])
        .map((e) => e.toString())
        .toList();
    final exhDates = (ep['exhaustionBuyDates'] as List? ?? const [])
        .map((e) => e.toString())
        .toList();

    return Container(
      key: ValueKey('cta-episode-detail-${text(ep['id'])}'),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: _surface,
        borderRadius: BorderRadius.circular(11),
        border: Border.all(color: accent.withValues(alpha: 0.5)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 10,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                w(text(ep['titleEn']), text(ep['titleZh'])),
                style: TextStyle(
                  color: p.text,
                  fontSize: 14,
                  fontWeight: FontWeight.w800,
                ),
              ),
              _statPill(_verdictLabel(verdict), accent),
              Text(
                text(ep['window']),
                style: TextStyle(color: p.muted, fontSize: 11.5),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            w(text(ep['summaryEn']), text(ep['summaryZh'])),
            style: TextStyle(color: p.text, fontSize: 12.5, height: 1.4),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 10,
            runSpacing: 6,
            children: [
              _statPill(
                w(
                  'Window Max DD: ${_fmtSignedPct(ep['windowMaxDdPct'])}',
                  '区间最大回撤：${_fmtSignedPct(ep['windowMaxDdPct'])}',
                ),
                _coral,
              ),
              _statPill(
                w(
                  'Sys Deleveraging: ${_fmtSignedB(ep['deleveragingB'])}',
                  '系统化去杠杆规模：${_fmtSignedB(ep['deleveragingB'])}',
                ),
                _sky,
              ),
              _statPill(
                w(
                  'Min Carver F: ${number(ep['minCarverForecast']).toStringAsFixed(2)}',
                  '最低 Carver F：${number(ep['minCarverForecast']).toStringAsFixed(2)}',
                ),
                _lilac,
              ),
              _statPill(
                cliffDates.isEmpty
                    ? w('Cliff Alerts: None', '破崖预警日：无')
                    : w(
                        'Cliff Alerts: ${cliffDates.join(", ")}',
                        '破崖预警日：${cliffDates.join("、")}',
                      ),
                _amber,
              ),
              _statPill(
                exhDates.isEmpty
                    ? w('Exhaustion Buys: None', '空头耗尽买点：未触发')
                    : w(
                        'Exhaustion Buys: ${exhDates.join(", ")}',
                        '空头耗尽买点日：${exhDates.join("、")}',
                      ),
                _mint,
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildMethodologyDrawer({
    required bool compact,
    required bool wide,
    required Map<String, dynamic> assetData,
    required Map<String, dynamic> pitScale,
    required Map<String, dynamic> evalWindow,
  }) {
    final quarters = asList(pitScale['quarters']);
    final reps = (pitScale['representativeInstitutions'] as List? ?? const [])
        .map((e) => e.toString())
        .toList();
    final ewmacRows = asList(assetData['ewmacComponents']);
    final smaRows = asList(assetData['smaComponents']);
    final q14 = number(pitScale['q1_2014CtaTrendCoreB']);
    final qLatest = number(pitScale['latestCtaTrendCoreB']);
    final mult = number(pitScale['scaleGrowthMultiplier']);
    final latestQuarter = text(pitScale['latestQuarter']);

    return Container(
      decoration: BoxDecoration(
        color: _obsidian,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: _hairline),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          InkWell(
            key: const ValueKey('cta-methodology-toggle'),
            borderRadius: BorderRadius.circular(14),
            onTap: () => setState(() => showMethodology = !showMethodology),
            child: Padding(
              padding: EdgeInsets.all(compact ? 14 : 16),
              child: Row(
                children: [
                  const Icon(
                    Icons.account_balance_outlined,
                    size: 18,
                    color: _mint,
                  ),
                  const SizedBox(width: 9),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          w(
                            'Methodology, 6-Speed EWMAC Sub-Signals & 31-Institution SEC Form 13F PIT Calibration',
                            '算法架构、六速 EWMAC 子信号明细与 31 家 SEC 13F 趋势机构规模校准（点击展开）',
                          ),
                          style: TextStyle(
                            color: p.text,
                            fontSize: 13.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          w(
                            '2014-Q1 \$${q14.toStringAsFixed(1)}B -> $latestQuarter \$${qLatest.toStringAsFixed(1)}B (${mult.toStringAsFixed(2)}x expansion · strict T+45 statutory filing lag)',
                            '2014-Q1 \$${q14.toStringAsFixed(1)}B -> $latestQuarter \$${qLatest.toStringAsFixed(1)}B（扩容 ${mult.toStringAsFixed(2)} 倍 · 严格执行 T+45 法定披露滞后）',
                          ),
                          style: TextStyle(color: p.muted, fontSize: 11.5),
                        ),
                      ],
                    ),
                  ),
                  Icon(
                    showMethodology
                        ? Icons.keyboard_arrow_up_rounded
                        : Icons.keyboard_arrow_down_rounded,
                    color: p.muted,
                  ),
                ],
              ),
            ),
          ),
          if (showMethodology) ...[
            const Divider(height: 1, color: _hairline),
            Padding(
              padding: EdgeInsets.all(compact ? 14 : 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    w(
                      'SEC Form 13F Point-in-Time Trend-Following Core Equity Scale (54 Quarters · 2014–2026)',
                      '31 家趋势跟踪/系统化宏观机构 SEC 13F 权益底仓时点演进（54 个季度 · 2014–2026）',
                    ),
                    style: TextStyle(
                      color: p.text,
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 8),
                  SizedBox(
                    height: 145,
                    child: CustomPaint(
                      key: const ValueKey('cta-13f-pit-scale-canvas'),
                      size: const Size(double.infinity, 145),
                      painter: _Cta13fScaleBarPainter(
                        quarters: quarters,
                        mutedColor: p.muted,
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    w(
                      'Representative Filers: ${reps.join(" · ")}',
                      '代表性校准机构：${reps.join(" · ")}',
                    ),
                    style: TextStyle(color: p.muted, fontSize: 11.3, height: 1.35),
                  ),
                  const SizedBox(height: 14),
                  if (!wide)
                    Column(
                      children: [
                        _buildEwmacBreakdownTable(ewmacRows),
                        const SizedBox(height: 12),
                        _buildSmaBreakdownTable(smaRows),
                      ],
                    )
                  else
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          flex: 12,
                          child: _buildEwmacBreakdownTable(ewmacRows),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          flex: 10,
                          child: _buildSmaBreakdownTable(smaRows),
                        ),
                      ],
                    ),
                  const SizedBox(height: 14),
                  Text(
                    w(
                      'Provenance & Specification: Continuous forecast F combines EWMAC(2/8, 4/16, 8/32, 16/64, 32/128, 64/256) normalized by blended 36D/2520D volatility, scaled by FDM=1.26, capped at [-20, +20], and executed through a 10% no-trade buffer with 3-day smoothing alongside RV20/RV60 volatility-targeting funds. Calibrated strictly point-in-time from public SEC Form 13F filings (45-day statutory lag), U.S. exchange daily closes, and CBOE VIX/VIX3M term structure.',
                      '数据溯源与模型规范：连续信号 F 融合 EWMAC(2/8, 4/16, 8/32, 16/64, 32/128, 64/256) 六组跨周期指数均线，经 36D/2520D 混合波动率标准化与组合乘数 FDM=1.26 缩放并截断于 [-20, +20]，叠加 10% 惯性免交易缓冲带、3 日平滑执行及 RV20/RV60 波动率目标基金联动。全程采用 SEC Form 13F 公开申报（严格遵守 T+45 法定披露滞后）、美股交易所日线收盘及 CBOE VIX/VIX3M 期限结构校准，零前视偏差。',
                    ),
                    style: TextStyle(
                      color: p.muted,
                      fontSize: 11.2,
                      height: 1.42,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildEwmacBreakdownTable(List<Map<String, dynamic>> rows) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: _surface,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: _hairline),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            w(
              'Rob Carver 6-Speed EWMAC Sub-Forecasts ($selectedAsset)',
              'Rob Carver 六速 EWMAC 子信号与单日翻转价（$selectedAsset）',
            ),
            style: TextStyle(
              color: p.text,
              fontSize: 12.5,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 6),
          Table(
            columnWidths: const {
              0: FlexColumnWidth(1.35),
              1: FlexColumnWidth(1.05),
              2: FlexColumnWidth(1.05),
              3: FlexColumnWidth(0.95),
              4: FlexColumnWidth(1.30),
            },
            children: [
              TableRow(
                decoration: const BoxDecoration(
                  border: Border(bottom: BorderSide(color: _hairline)),
                ),
                children: [
                  _th(w('Rule', '规则'), alignLeft: true),
                  _th(w('Fast EMA', '快线')),
                  _th(w('Slow EMA', '慢线')),
                  _th(w('Sub F', '子信号')),
                  _th(w('1D Flip', '单日翻转价')),
                ],
              ),
              for (final r in rows)
                TableRow(
                  children: [
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        vertical: 6,
                        horizontal: 6,
                      ),
                      child: Text(
                        text(r['rule']),
                        style: TextStyle(
                          color: p.text,
                          fontSize: 11.2,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    _td(_fmtPrice(r['emaFast'])),
                    _td(_fmtPrice(r['emaSlow'])),
                    _td(
                      number(r['forecast']).toStringAsFixed(2),
                      highlight: number(r['forecast']) >= 0 ? _mint : _coral,
                      bold: true,
                    ),
                    _td(
                      '${_fmtPrice(r['flip1dPrice'])} (${_fmtSignedPct(r['pctTo1dFlip'], decimals: 1)})',
                    ),
                  ],
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildSmaBreakdownTable(List<Map<String, dynamic>> rows) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: _surface,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: _hairline),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            w(
              'Traditional 5-Window Binary SMA Benchmark ($selectedAsset)',
              '传统五周期二元均线对照组状态（$selectedAsset）',
            ),
            style: TextStyle(
              color: p.text,
              fontSize: 12.5,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 6),
          Table(
            columnWidths: const {
              0: FlexColumnWidth(1.1),
              1: FlexColumnWidth(0.85),
              2: FlexColumnWidth(1.15),
              3: FlexColumnWidth(1.15),
              4: FlexColumnWidth(0.95),
            },
            children: [
              TableRow(
                decoration: const BoxDecoration(
                  border: Border(bottom: BorderSide(color: _hairline)),
                ),
                children: [
                  _th(w('Window', '均线'), alignLeft: true),
                  _th(w('Weight', '权重')),
                  _th(w('Level', '点位')),
                  _th(w('Distance', '偏离度')),
                  _th(w('State', '方向')),
                ],
              ),
              for (final r in rows)
                TableRow(
                  children: [
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        vertical: 6,
                        horizontal: 6,
                      ),
                      child: Text(
                        text(r['ma']),
                        style: TextStyle(
                          color: p.text,
                          fontSize: 11.2,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    _td('${(number(r['weight']) * 100).toStringAsFixed(0)}%'),
                    _td(_fmtPrice(r['level'])),
                    _td(_fmtSignedPct(r['pctDistanceFromSpot'])),
                    _td(
                      text(r['state']) == 'LONG'
                          ? w('LONG', '多头')
                          : w('SHORT', '空头'),
                      highlight: text(r['state']) == 'LONG' ? _mint : _coral,
                      bold: true,
                    ),
                  ],
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildSignalBacktestSection({
    required bool compact,
    required bool wide,
    required Map<String, dynamic> assetData,
  }) {
    final sigBt = asMap(assetData['signalBacktest']);
    final regimes = asMap(sigBt['regimes']);
    if (regimes.isEmpty) return const SizedBox.shrink();

    final regimeOrder = (sigBt['regimeOrder'] as List? ??
            const [
              'exhaustion_convexity',
              'quadrant2_combo',
              'vix_backwardation_lock',
            ])
        .map((e) => e.toString())
        .toList();

    final activeRegime = asMap(regimes[selectedBtRegimeId]).isNotEmpty
        ? asMap(regimes[selectedBtRegimeId])
        : asMap(regimes['exhaustion_convexity']);

    final postDd = asMap(activeRegime['postSignalDrawdown']);
    final dd10 = asMap(postDd['10D']);
    final dd20 = asMap(postDd['20D']);
    final dd60 = asMap(postDd['60D']);
    final fwdHorizons = asMap(activeRegime['forwardHorizons']);
    final dipMatrix = asList(activeRegime['dipEntryMatrix']);
    final episodes = asList(activeRegime['episodes']);

    final activeDipRow = dipMatrix.firstWhere(
      (r) => text(r['id']) == selectedDipModeId,
      orElse: () =>
          dipMatrix.isNotEmpty ? dipMatrix.first : const <String, dynamic>{},
    );
    final isSignalCloseMode = text(activeDipRow['id']) == 'dip_0pct';
    final isDcaMode = text(activeDipRow['id']) == 'dca_3tranche';

    final nComp20 = number(activeRegime['completedEpisodes20d']).round();
    final livePending = number(activeRegime['livePendingCount']).round();
    final smallCaveat = activeRegime['smallSampleCaveat'] == true;
    final cooldownDays =
        nullableNumber(sigBt['cooldownTradingDays'])?.round() ?? 20;

    return Container(
      key: const ValueKey('cta-signal-backtest-section'),
      padding: EdgeInsets.all(compact ? 14 : 18),
      decoration: BoxDecoration(
        color: _obsidian,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: _hairline),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: _mint.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(5),
                  border: Border.all(color: _mint.withValues(alpha: 0.42)),
                ),
                child: Text(
                  w(
                    'SIGNAL BACKTEST & DIP-ENTRY SIMULATOR · 2014–2026',
                    '信号历史回测 · 后续最大再跌与 10/20/60/120 日涨幅',
                  ),
                  style: const TextStyle(
                    color: _mint,
                    fontSize: 10.5,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.35,
                  ),
                ),
              ),
              _statPill(
                livePending > 0
                    ? w(
                        'N = $nComp20 Completed + $livePending LIVE (>=${cooldownDays}D Cooldown)',
                        '样本 N = $nComp20 笔已完结 + $livePending 笔实盘待验（>=${cooldownDays}D 冷却去重）',
                      )
                    : w(
                        'N = $nComp20 Completed Episodes (>=${cooldownDays}D Cooldown)',
                        '样本 N = $nComp20 笔已完结（>=${cooldownDays}D 冷却去重）',
                      ),
                _sky,
              ),
              if (smallCaveat)
                _statPill(
                  w(
                    'RARE REGIME · N = $nComp20 (Interpret Dispersion)',
                    '极值罕见样本 N = $nComp20（请结合逐笔区间审视）',
                  ),
                  _amber,
                ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            w(
              '$selectedAsset Post-Signal Max Further Drawdown & +10 / +20 / +60 / +120D Forward Returns',
              '$selectedAsset 信号触发后最大再跌幅度与买入后 10 / 20 / 60 / 120 日涨幅实证',
            ),
            style: TextStyle(
              color: p.text,
              fontSize: compact ? 16.5 : 18.5,
              fontWeight: FontWeight.w800,
              letterSpacing: -0.3,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            w(
              '${text(activeRegime['ruleEn'])} · ${text(sigBt['priceMethodologyEn'])}',
              '${text(activeRegime['ruleZh'])} · ${text(sigBt['priceMethodologyZh'])}',
            ),
            style: TextStyle(
              color: p.muted,
              fontSize: 11.8,
              height: 1.38,
            ),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final regId in regimeOrder)
                if (asMap(regimes[regId]).isNotEmpty)
                  _buildBtRegimePill(regId, asMap(regimes[regId])),
            ],
          ),
          const SizedBox(height: 14),
          _buildBacktestSummaryStrip(
            compact: compact,
            dd10: dd10,
            dd20: dd20,
            fwdHorizons: fwdHorizons,
            activeDipRow: activeDipRow,
            isSignalCloseMode: isSignalCloseMode,
            isDcaMode: isDcaMode,
          ),
          const SizedBox(height: 14),
          if (!wide) ...[
            _buildDipEntrySimulatorCard(
              compact: compact,
              dipMatrix: dipMatrix,
              activeDipRow: activeDipRow,
              dd20: dd20,
            ),
            const SizedBox(height: 14),
            _buildHorizonVisualAndDrawdownCard(
              compact: compact,
              dd10: dd10,
              dd20: dd20,
              dd60: dd60,
              fwdHorizons: fwdHorizons,
              activeDipRow: activeDipRow,
              isSignalCloseMode: isSignalCloseMode,
            ),
          ] else
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  flex: 13,
                  child: _buildDipEntrySimulatorCard(
                    compact: compact,
                    dipMatrix: dipMatrix,
                    activeDipRow: activeDipRow,
                    dd20: dd20,
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  flex: 9,
                  child: _buildHorizonVisualAndDrawdownCard(
                    compact: compact,
                    dd10: dd10,
                    dd20: dd20,
                    dd60: dd60,
                    fwdHorizons: fwdHorizons,
                    activeDipRow: activeDipRow,
                    isSignalCloseMode: isSignalCloseMode,
                  ),
                ),
              ],
            ),
          const SizedBox(height: 14),
          _buildEpisodeLedgerCard(
            compact: compact,
            episodes: episodes,
          ),
        ],
      ),
    );
  }

  Widget _buildBtRegimePill(String regId, Map<String, dynamic> reg) {
    final selected = selectedBtRegimeId == regId;
    final activeToday = reg['activeToday'] == true;
    final nComp = number(reg['completedEpisodes20d']).round();
    final liveCnt = number(reg['livePendingCount']).round();
    final accent = regId == 'exhaustion_convexity'
        ? _mint
        : (regId == 'quadrant2_combo' ? _sky : _amber);

    final countBadge = liveCnt > 0
        ? w('${nComp}Ep + LIVE', '$nComp笔 + 实盘')
        : w('${nComp}Ep', '$nComp笔');

    return InkWell(
      key: ValueKey('cta-bt-regime-$regId'),
      borderRadius: BorderRadius.circular(9),
      onTap: () {
        if (selectedBtRegimeId == regId) return;
        setState(() {
          selectedBtRegimeId = regId;
          showAllBacktestEpisodes = false;
        });
      },
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: selected ? accent.withValues(alpha: 0.16) : _surface,
          borderRadius: BorderRadius.circular(9),
          border: Border.all(
            color: selected ? accent : _hairline,
            width: selected ? 1.3 : 1.0,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 7,
              height: 7,
              decoration: BoxDecoration(
                color: activeToday ? _mint : (selected ? accent : p.muted),
                shape: BoxShape.circle,
              ),
            ),
            const SizedBox(width: 7),
            Flexible(
              child: Text(
                w(text(reg['titleEn']), text(reg['titleZh'])),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: selected ? p.text : p.muted,
                  fontSize: 12,
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                ),
              ),
            ),
            const SizedBox(width: 7),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
              decoration: BoxDecoration(
                color: _obsidian.withValues(alpha: 0.7),
                borderRadius: BorderRadius.circular(4),
                border: Border.all(
                  color: selected
                      ? accent.withValues(alpha: 0.45)
                      : _hairline,
                ),
              ),
              child: Text(
                countBadge,
                style: TextStyle(
                  color: activeToday ? _mint : (selected ? accent : p.muted),
                  fontSize: 10.3,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildBacktestSummaryStrip({
    required bool compact,
    required Map<String, dynamic> dd10,
    required Map<String, dynamic> dd20,
    required Map<String, dynamic> fwdHorizons,
    required Map<String, dynamic> activeDipRow,
    required bool isSignalCloseMode,
    required bool isDcaMode,
  }) {
    final dipHorizons = asMap(activeDipRow['horizons']);
    final modeLabel = w(
      text(activeDipRow['labelEn']),
      text(activeDipRow['labelZh']),
    );

    final maeTile = isSignalCloseMode
        ? _buildKpiTile(
            eyebrow: w(
              'POST-SIGNAL 20D MAX FURTHER DROP',
              '信号后 20D 最大再跌幅度',
            ),
            value: _fmtSignedPct(dd20['medianDropPct']),
            accent: _coral,
            subtext: w(
              '10D Med ${_fmtSignedPct(dd10['medianDropPct'])} · Worst ${_fmtSignedPct(dd20['worstDropPct'])} · Med ${number(dd20['medianDaysToTrough']).toStringAsFixed(1)}D to trough (${number(dd20['zeroFurtherDropCount']).round()}/${number(dd20['nCompleted']).round()} 0% V-bottoms)',
              '10D 中位 ${_fmtSignedPct(dd10['medianDropPct'])} · 最深 ${_fmtSignedPct(dd20['worstDropPct'])} · 中位 ${number(dd20['medianDaysToTrough']).toStringAsFixed(1)} 天见底（${number(dd20['zeroFurtherDropCount']).round()}/${number(dd20['nCompleted']).round()} 次零再跌 V 底）',
            ),
          )
        : _buildKpiTile(
            eyebrow: w(
              'POST-ENTRY 20D RESIDUAL MAE',
              '挂单成交后 20D 剩余最大再跌',
            ),
            value: _fmtSignedPct(activeDipRow['postEntry20dMaeMedianPct']),
            accent: _amber,
            subtext: w(
              '$modeLabel · Fill ${_fmtSignedPct(activeDipRow['fillRatePct'], decimals: 1).replaceFirst("+", "")} (${number(activeDipRow['filledCount']).round()}/${number(activeDipRow['eligibleEpisodes']).round()}) · Worst ${_fmtSignedPct(activeDipRow['postEntry20dMaeWorstPct'])}',
              '$modeLabel · 成交率 ${number(activeDipRow['fillRatePct']).toStringAsFixed(1)}%（${number(activeDipRow['filledCount']).round()}/${number(activeDipRow['eligibleEpisodes']).round()}）· 最深 ${_fmtSignedPct(activeDipRow['postEntry20dMaeWorstPct'])}',
            ),
          );

    Widget buildHorizonTile(String hKey, String labelEn, String labelZh) {
      final baseH = asMap(fwdHorizons[hKey]);
      final dipH = asMap(dipHorizons[hKey]);
      final useMap = isSignalCloseMode ? baseH : dipH;

      final med = nullableNumber(useMap['medianRetPct']);
      final mean = nullableNumber(useMap['meanRetPct']);
      final winRate = nullableNumber(useMap['winRatePct']);
      final winCnt = number(useMap['winCount']).round();
      final denom = number(
        isSignalCloseMode ? baseH['nCompleted'] : dipH['nFilled'],
      ).round();
      final pVal = nullableNumber(baseH['pValVsBaseline']);
      final baseMed = nullableNumber(baseH['baselineMedianRetPct']);
      final depMed = nullableNumber(dipH['deployedMedianRetPct']);

      final valStr = med != null
          ? '${_fmtSignedPct(med)} · ${winRate != null ? "${winRate.toStringAsFixed(0)}%" : "—"}'
          : '—';

      String sub;
      if (isSignalCloseMode) {
        final pSuffix = pVal != null ? ' · p=${_fmtPVal(pVal)}' : '';
        sub = w(
          'Win $winCnt/$denom · Mean ${_fmtSignedPct(mean)} (vs Base ${_fmtSignedPct(baseMed)}$pSuffix)',
          '胜率 $winCnt/$denom · 均值 ${_fmtSignedPct(mean)}（全市场基准 ${_fmtSignedPct(baseMed)}$pSuffix）',
        );
      } else if (isDcaMode && depMed != null) {
        sub = w(
          'Win $winCnt/$denom · Total Cap Mean ${_fmtSignedPct(mean)} · Deployed Med ${_fmtSignedPct(depMed)}',
          '胜率 $winCnt/$denom · 总资金均值 ${_fmtSignedPct(mean)} · 已投仓位中位 ${_fmtSignedPct(depMed)}',
        );
      } else {
        sub = w(
          'Filled Win $winCnt/$denom · Mean ${_fmtSignedPct(mean)} · Range [${_fmtSignedPct(useMap['minRetPct'])}, ${_fmtSignedPct(useMap['maxRetPct'])}]',
          '成交胜率 $winCnt/$denom · 均值 ${_fmtSignedPct(mean)} · 区间 [${_fmtSignedPct(useMap['minRetPct'])}, ${_fmtSignedPct(useMap['maxRetPct'])}]',
        );
      }

      return _buildKpiTile(
        eyebrow: w(labelEn, labelZh),
        value: valStr,
        accent: (med ?? 0) > 0 ? _mint : _coral,
        subtext: sub,
      );
    }

    final tiles = <Widget>[
      maeTile,
      buildHorizonTile(
        '10D',
        '+10D FORWARD RETURN (2W)',
        '买入后 +10D 涨幅（约 2 周）',
      ),
      buildHorizonTile(
        '20D',
        '+20D FORWARD RETURN (1M)',
        '买入后 +20D 涨幅（约 1 月）',
      ),
      buildHorizonTile(
        '60D',
        '+60D FORWARD RETURN (3M)',
        '买入后 +60D 涨幅（约 1 季）',
      ),
      buildHorizonTile(
        '120D',
        '+120D FORWARD RETURN (6M)',
        '买入后 +120D 涨幅（约半年）',
      ),
    ];

    if (compact) {
      return Column(
        children: [
          for (var i = 0; i < tiles.length; i++) ...[
            if (i > 0) const SizedBox(height: 8),
            tiles[i],
          ],
        ],
      );
    }

    return LayoutBuilder(
      builder: (context, c) {
        if (c.maxWidth < 1160) {
          final halfW = (c.maxWidth - 10) / 2;
          return Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              for (var i = 0; i < tiles.length; i++)
                SizedBox(
                  width: i == tiles.length - 1 ? c.maxWidth : halfW,
                  child: tiles[i],
                ),
            ],
          );
        }
        return IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (var i = 0; i < tiles.length; i++) ...[
                if (i > 0) const SizedBox(width: 10),
                Expanded(child: tiles[i]),
              ],
            ],
          ),
        );
      },
    );
  }

  Widget _buildDipEntrySimulatorCard({
    required bool compact,
    required List<Map<String, dynamic>> dipMatrix,
    required Map<String, dynamic> activeDipRow,
    required Map<String, dynamic> dd20,
  }) {
    final row0 = dipMatrix.firstWhere(
      (r) => text(r['id']) == 'dip_0pct',
      orElse: () => const <String, dynamic>{},
    );
    final row2 = dipMatrix.firstWhere(
      (r) => text(r['id']) == 'dip_2pct',
      orElse: () => const <String, dynamic>{},
    );
    final rowDca = dipMatrix.firstWhere(
      (r) => text(r['id']) == 'dca_3tranche',
      orElse: () => const <String, dynamic>{},
    );

    final fill2 = nullableNumber(row2['fillRatePct']);
    final miss60 = nullableNumber(row2['missed60dMeanRetPct']);
    final missCnt2 = number(row2['missedCount']).round();
    final mae0 = nullableNumber(row0['postEntry20dMaeMedianPct']);
    final maeDca = nullableNumber(rowDca['postEntry20dMaeMedianPct']);
    final depDca = nullableNumber(rowDca['avgDeployedCapitalPct']);

    return Container(
      padding: EdgeInsets.all(compact ? 12 : 15),
      decoration: BoxDecoration(
        color: _surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: _hairline),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  w(
                    'Interactive Dip-Entry Limit Simulator (20D Wait Window · Click Row to Inspect)',
                    '挂单抄底对比模拟器（信号后 20D 挂单窗口 · 点击任意行切换上方指标卡）',
                  ),
                  style: TextStyle(
                    color: p.text,
                    fontSize: 13.5,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              if (selectedDipModeId != 'dip_0pct')
                InkWell(
                  key: const ValueKey('cta-dip-reset-0pct'),
                  borderRadius: BorderRadius.circular(5),
                  onTap: () => setState(() => selectedDipModeId = 'dip_0pct'),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 7,
                      vertical: 3,
                    ),
                    child: Text(
                      w('Reset to 0%', '重置为信号即买'),
                      style: const TextStyle(
                        color: _sky,
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 3),
          Text(
            w(
              'Should you buy signal close immediately or wait for an extra -2% / -3% / -5% pullback? Forward returns measured strictly from actual fill close.',
              '信号触发后该收盘直接买，还是挂单等再跌 -2% / -3% / -5%？下表按实际成交收盘价严算买后剩余再跌、各周期中位涨幅与踏空机会成本。',
            ),
            style: TextStyle(color: p.muted, fontSize: 11.4, height: 1.35),
          ),
          const SizedBox(height: 10),
          LayoutBuilder(
            builder: (context, box) {
              final tableW = math.max(box.maxWidth, 690.0);
              return SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: SizedBox(
                  width: tableW,
                  child: Column(
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                          vertical: 7,
                          horizontal: 8,
                        ),
                        decoration: const BoxDecoration(
                          border: Border(bottom: BorderSide(color: _hairline)),
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              flex: 25,
                              child: Text(
                                w('Entry Rule (20D)', '买入策略（20D内）'),
                                style: TextStyle(
                                  color: p.muted,
                                  fontSize: 10.8,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                            Expanded(
                              flex: 14,
                              child: Text(
                                w('Fill Rate', '成交率'),
                                textAlign: TextAlign.right,
                                style: TextStyle(
                                  color: p.muted,
                                  fontSize: 10.8,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                            Expanded(
                              flex: 13,
                              child: Text(
                                w('20D MAE', '买后再跌'),
                                textAlign: TextAlign.right,
                                style: TextStyle(
                                  color: p.muted,
                                  fontSize: 10.8,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                            Expanded(
                              flex: 11,
                              child: Text(
                                '+10D',
                                textAlign: TextAlign.right,
                                style: TextStyle(
                                  color: p.muted,
                                  fontSize: 10.8,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                            Expanded(
                              flex: 11,
                              child: Text(
                                '+20D',
                                textAlign: TextAlign.right,
                                style: TextStyle(
                                  color: p.muted,
                                  fontSize: 10.8,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                            Expanded(
                              flex: 15,
                              child: Text(
                                w('+60D (Win)', '+60D（胜率）'),
                                textAlign: TextAlign.right,
                                style: TextStyle(
                                  color: p.muted,
                                  fontSize: 10.8,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                            Expanded(
                              flex: 11,
                              child: Text(
                                '+120D',
                                textAlign: TextAlign.right,
                                style: TextStyle(
                                  color: p.muted,
                                  fontSize: 10.8,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                            Expanded(
                              flex: 16,
                              child: Text(
                                w('Missed +60D', '踏空 +60D'),
                                textAlign: TextAlign.right,
                                style: TextStyle(
                                  color: p.muted,
                                  fontSize: 10.8,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      for (final row in dipMatrix) _buildDipMatrixRow(row),
                    ],
                  ),
                ),
              );
            },
          ),
          if (fill2 != null && mae0 != null && maeDca != null) ...[
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 9),
              decoration: BoxDecoration(
                color: _obsidian,
                borderRadius: BorderRadius.circular(9),
                border: Border.all(color: _mint.withValues(alpha: 0.35)),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Padding(
                    padding: EdgeInsets.only(top: 1.5),
                    child: Icon(
                      Icons.insights_rounded,
                      size: 15,
                      color: _mint,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      miss60 != null && missCnt2 > 0
                          ? w(
                              'Execution Tradeoff: Waiting for -2% only filled ${fill2.toStringAsFixed(0)}% of signals and missed $missCnt2 V-shaped bottoms that rallied ${_fmtSignedPct(miss60)} over +60D. Splitting into 3-Tranche DCA (0% / -2% / -5%) keeps 100% V-bottom participation (${depDca?.toStringAsFixed(1) ?? "—"}% avg capital deployed) while cutting post-entry 20D median drawdown from ${_fmtSignedPct(mae0)} to ${_fmtSignedPct(maeDca)}.',
                              '实操权衡结论：死等再跌 -2% 仅成交 ${fill2.toStringAsFixed(0)}%，踏空了 $missCnt2 次直接 V 型反转（踏空样本 +60D 平均大涨 ${_fmtSignedPct(miss60)}）。采用「分 3 批阶梯买（收盘买 1/3 + -2% 买 1/3 + -5% 买 1/3）」既保留 100% 上车率（平均动用 ${depDca?.toStringAsFixed(1) ?? "—"}% 计划仓位），又将买后 20D 中位再跌从 ${_fmtSignedPct(mae0)} 压缩至 ${_fmtSignedPct(maeDca)}。',
                            )
                          : w(
                              '3-Tranche DCA (0% / -2% / -5%) maintains 100% signal participation while smoothing post-entry 20D median drawdown from ${_fmtSignedPct(mae0)} to ${_fmtSignedPct(maeDca)}.',
                              '分 3 批阶梯买（0% / -2% / -5%）保持 100% 信号参与率，并将买后 20D 中位再跌从 ${_fmtSignedPct(mae0)} 平滑至 ${_fmtSignedPct(maeDca)}。',
                            ),
                      style: TextStyle(
                        color: p.text,
                        fontSize: 11.4,
                        height: 1.4,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildDipMatrixRow(Map<String, dynamic> row) {
    final rowId = text(row['id']);
    final selected = selectedDipModeId == rowId;
    final isDca = rowId == 'dca_3tranche';
    final horizons = asMap(row['horizons']);
    final h10 = asMap(horizons['10D']);
    final h20 = asMap(horizons['20D']);
    final h60 = asMap(horizons['60D']);
    final h120 = asMap(horizons['120D']);

    final fillRate = nullableNumber(row['fillRatePct']);
    final filledCnt = number(row['filledCount']).round();
    final eligCnt = number(row['eligibleEpisodes']).round();
    final avgDep = nullableNumber(row['avgDeployedCapitalPct']);
    final missedCnt = number(row['missedCount']).round();
    final miss60 = nullableNumber(row['missed60dMeanRetPct']);

    final fillText = fillRate == null
        ? '—'
        : (isDca && avgDep != null
              ? '${fillRate.toStringAsFixed(0)}% (${avgDep.toStringAsFixed(0)}% ${w("cap", "均仓")})'
              : '${fillRate.toStringAsFixed(0)}% ($filledCnt/$eligCnt)');

    final med60 = nullableNumber(h60['medianRetPct']);
    final win60 = nullableNumber(h60['winRatePct']);
    final cell60 = med60 != null
        ? '${_fmtSignedPct(med60)} (${win60?.toStringAsFixed(0) ?? "—"}%)'
        : '—';

    final missText = missedCnt == 0 || miss60 == null
        ? w('0 missed', '0 踏空')
        : '${_fmtSignedPct(miss60)} (${missedCnt}x)';

    final accent = isDca ? _mint : _sky;

    return InkWell(
      key: ValueKey('cta-dip-row-$rowId'),
      onTap: () => setState(() => selectedDipModeId = rowId),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 8.5, horizontal: 8),
        decoration: BoxDecoration(
          color: selected
              ? accent.withValues(alpha: 0.14)
              : (isDca ? _mint.withValues(alpha: 0.05) : Colors.transparent),
          border: Border(
            left: BorderSide(
              color: selected ? accent : Colors.transparent,
              width: 2.5,
            ),
            bottom: BorderSide(color: _hairline.withValues(alpha: 0.55)),
          ),
        ),
        child: Row(
          children: [
            Expanded(
              flex: 25,
              child: Text(
                w(text(row['labelEn']), text(row['labelZh'])),
                style: TextStyle(
                  color: selected ? p.text : (isDca ? _mint : p.text),
                  fontSize: 11.5,
                  fontWeight:
                      (selected || isDca) ? FontWeight.w700 : FontWeight.w600,
                ),
              ),
            ),
            Expanded(
              flex: 14,
              child: Text(
                fillText,
                textAlign: TextAlign.right,
                style: TextStyle(
                  color: (fillRate ?? 0) >= 99.9
                      ? _mint
                      : ((fillRate ?? 0) < 40 ? _amber : p.text),
                  fontSize: 11.2,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            Expanded(
              flex: 13,
              child: Text(
                _fmtSignedPct(row['postEntry20dMaeMedianPct']),
                textAlign: TextAlign.right,
                style: const TextStyle(
                  color: _coral,
                  fontSize: 11.2,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            Expanded(
              flex: 11,
              child: Text(
                _fmtSignedPct(h10['medianRetPct']),
                textAlign: TextAlign.right,
                style: TextStyle(
                  color: (nullableNumber(h10['medianRetPct']) ?? 0) >= 0
                      ? _mint
                      : _coral,
                  fontSize: 11.2,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            Expanded(
              flex: 11,
              child: Text(
                _fmtSignedPct(h20['medianRetPct']),
                textAlign: TextAlign.right,
                style: TextStyle(
                  color: (nullableNumber(h20['medianRetPct']) ?? 0) >= 0
                      ? _mint
                      : _coral,
                  fontSize: 11.2,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            Expanded(
              flex: 15,
              child: Text(
                cell60,
                textAlign: TextAlign.right,
                style: TextStyle(
                  color: (med60 ?? 0) >= 0 ? _mint : _coral,
                  fontSize: 11.3,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            Expanded(
              flex: 11,
              child: Text(
                _fmtSignedPct(h120['medianRetPct']),
                textAlign: TextAlign.right,
                style: TextStyle(
                  color: (nullableNumber(h120['medianRetPct']) ?? 0) >= 0
                      ? _mint
                      : _coral,
                  fontSize: 11.2,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            Expanded(
              flex: 16,
              child: Text(
                missText,
                textAlign: TextAlign.right,
                style: TextStyle(
                  color: missedCnt > 0 ? _amber : p.muted,
                  fontSize: 11.0,
                  fontWeight:
                      missedCnt > 0 ? FontWeight.w700 : FontWeight.w500,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildHorizonVisualAndDrawdownCard({
    required bool compact,
    required Map<String, dynamic> dd10,
    required Map<String, dynamic> dd20,
    required Map<String, dynamic> dd60,
    required Map<String, dynamic> fwdHorizons,
    required Map<String, dynamic> activeDipRow,
    required bool isSignalCloseMode,
  }) {
    final dipHorizons = asMap(activeDipRow['horizons']);
    final bars = <Map<String, dynamic>>[
      {
        'label': w('20D Drop', '20D 再跌'),
        'signalPct': number(
          isSignalCloseMode
              ? dd20['medianDropPct']
              : activeDipRow['postEntry20dMaeMedianPct'],
        ),
        'basePct': null,
        'isDrawdown': true,
      },
      for (final h in const ['10D', '20D', '60D', '120D'])
        {
          'label': '+$h',
          'signalPct': number(
            isSignalCloseMode
                ? asMap(fwdHorizons[h])['medianRetPct']
                : asMap(dipHorizons[h])['medianRetPct'],
          ),
          'basePct': nullableNumber(
            asMap(fwdHorizons[h])['baselineMedianRetPct'],
          ),
          'isDrawdown': false,
        },
    ];

    return Container(
      padding: EdgeInsets.all(compact ? 12 : 15),
      decoration: BoxDecoration(
        color: _surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: _hairline),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            w(
              'Median Trajectory vs All-Day Baseline ($selectedAsset)',
              '中位收益路径 vs 全市场任意日基准（$selectedAsset）',
            ),
            style: TextStyle(
              color: p.text,
              fontSize: 13.5,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 3),
          Text(
            isSignalCloseMode
                ? w(
                    'Mint = Signal Close Median · Amber tick = All-Day Unconditional Median · Coral = 20D Max Further Drop',
                    '薄荷绿 = 信号收盘买入中位数 · 琥珀竖线 = 12 年任意交易日中位数 · 珊瑚红 = 信号后 20D 中位再跌',
                  )
                : w(
                    'Showing selected entry: ${text(activeDipRow['labelEn'])} vs All-Day Baseline',
                    '当前展示策略：${text(activeDipRow['labelZh'])} vs 12 年任意交易日中位数',
                  ),
            style: TextStyle(color: p.muted, fontSize: 11.2, height: 1.35),
          ),
          const SizedBox(height: 10),
          SizedBox(
            height: 182,
            child: CustomPaint(
              key: const ValueKey('cta-signal-horizon-bars-canvas'),
              size: const Size(double.infinity, 182),
              painter: _CtaSignalHorizonBarPainter(
                bars: bars,
                textColor: p.text,
                mutedColor: p.muted,
              ),
            ),
          ),
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            decoration: BoxDecoration(
              color: _obsidian,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: _hairline),
            ),
            child: Wrap(
              spacing: 12,
              runSpacing: 6,
              children: [
                Text(
                  w(
                    '10D Drop Med: ${_fmtSignedPct(dd10['medianDropPct'])}',
                    '10D 中位再跌：${_fmtSignedPct(dd10['medianDropPct'])}',
                  ),
                  style: TextStyle(color: p.muted, fontSize: 11.2),
                ),
                Text(
                  w(
                    '20D Drop Med: ${_fmtSignedPct(dd20['medianDropPct'])} (Drop >=2%: ${number(dd20['dropGe2PctCount']).round()}/${number(dd20['nCompleted']).round()})',
                    '20D 中位再跌：${_fmtSignedPct(dd20['medianDropPct'])}（再跌>=2%：${number(dd20['dropGe2PctCount']).round()}/${number(dd20['nCompleted']).round()} 笔）',
                  ),
                  style: TextStyle(color: p.muted, fontSize: 11.2),
                ),
                Text(
                  w(
                    '60D Worst Drop Med: ${_fmtSignedPct(dd60['medianDropPct'])}',
                    '60D 中位再跌：${_fmtSignedPct(dd60['medianDropPct'])}',
                  ),
                  style: TextStyle(color: p.muted, fontSize: 11.2),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildEpisodeLedgerCard({
    required bool compact,
    required List<Map<String, dynamic>> episodes,
  }) {
    final reversed = episodes.reversed.toList();
    final hasMore = reversed.length > 12;
    final visibleRows = (!showAllBacktestEpisodes && hasMore)
        ? reversed.sublist(0, 12)
        : reversed;

    return Container(
      padding: EdgeInsets.all(compact ? 12 : 15),
      decoration: BoxDecoration(
        color: _surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: _hairline),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      w(
                        'Episode-by-Episode Historical Trigger Ledger (Newest First · Zero Lookahead)',
                        '逐笔历史信号触发战绩台账（最新置顶 · 零前视实证）',
                      ),
                      style: TextStyle(
                        color: p.text,
                        fontSize: 13.5,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      w(
                        'Every de-clustered trigger since 2014: exact signal close, Carver F, convexity, VIX/VIX3M, post-signal 10D/20D max further drop, +10/+20/+60/+120D total returns, and 20D limit fills.',
                        '完整列出 2014 年以来每一次独立触发：当日收盘价、Carver F、凸性比、VIX/VIX3M、后续 10D/20D 最大再跌与见底天数、+10/+20/+60/+120D 全收益涨幅及挂单命中情况。',
                      ),
                      style: TextStyle(color: p.muted, fontSize: 11.3),
                    ),
                  ],
                ),
              ),
              if (hasMore)
                OutlinedButton(
                  key: const ValueKey('cta-bt-episodes-toggle'),
                  onPressed: () => setState(
                    () => showAllBacktestEpisodes = !showAllBacktestEpisodes,
                  ),
                  child: Text(
                    showAllBacktestEpisodes
                        ? w('Show Latest 12', '收起至最新 12 笔')
                        : w(
                            'Show All ${reversed.length} Episodes',
                            '展开全部 ${reversed.length} 笔记录',
                          ),
                    style: const TextStyle(fontSize: 11.5),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 10),
          LayoutBuilder(
            builder: (context, box) {
              final tableW = math.max(box.maxWidth, 980.0);
              return SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: SizedBox(
                  width: tableW,
                  child: Column(
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                          vertical: 7,
                          horizontal: 8,
                        ),
                        decoration: const BoxDecoration(
                          border: Border(bottom: BorderSide(color: _hairline)),
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              flex: 23,
                              child: Text(
                                w('# · Signal Date', '序号 · 触发日期'),
                                style: TextStyle(
                                  color: p.muted,
                                  fontSize: 10.8,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                            Expanded(
                              flex: 10,
                              child: Text(
                                w('Close', '收盘价'),
                                textAlign: TextAlign.right,
                                style: TextStyle(
                                  color: p.muted,
                                  fontSize: 10.8,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                            Expanded(
                              flex: 20,
                              child: Text(
                                w('F · Conv · VIX/3M', 'F · 凸性 · VIX比'),
                                textAlign: TextAlign.right,
                                style: TextStyle(
                                  color: p.muted,
                                  fontSize: 10.8,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                            Expanded(
                              flex: 18,
                              child: Text(
                                w('10D / 20D Drop (Trough)', '10D / 20D 最大再跌'),
                                textAlign: TextAlign.right,
                                style: TextStyle(
                                  color: p.muted,
                                  fontSize: 10.8,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                            Expanded(
                              flex: 10,
                              child: Text(
                                '+10D',
                                textAlign: TextAlign.right,
                                style: TextStyle(
                                  color: p.muted,
                                  fontSize: 10.8,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                            Expanded(
                              flex: 10,
                              child: Text(
                                '+20D',
                                textAlign: TextAlign.right,
                                style: TextStyle(
                                  color: p.muted,
                                  fontSize: 10.8,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                            Expanded(
                              flex: 10,
                              child: Text(
                                '+60D',
                                textAlign: TextAlign.right,
                                style: TextStyle(
                                  color: p.muted,
                                  fontSize: 10.8,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                            Expanded(
                              flex: 10,
                              child: Text(
                                '+120D',
                                textAlign: TextAlign.right,
                                style: TextStyle(
                                  color: p.muted,
                                  fontSize: 10.8,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                            Expanded(
                              flex: 15,
                              child: Text(
                                w('20D Dip Fills', '20D 挂单触发'),
                                textAlign: TextAlign.right,
                                style: TextStyle(
                                  color: p.muted,
                                  fontSize: 10.8,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      for (final ep in visibleRows) _buildEpisodeLedgerRow(ep),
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

  Widget _buildEpisodeLedgerRow(Map<String, dynamic> ep) {
    final status = text(ep['status']);
    final isLive = status == 'LIVE';
    final rank = number(ep['rank']).round();
    final dt = text(ep['date']);
    final daysElapsed = number(ep['daysElapsed']).round();

    final dd10 = nullableNumber(ep['maxDrop10dPct']);
    final dd20 = nullableNumber(ep['maxDrop20dPct']);
    final troughD20 = nullableNumber(ep['daysToTrough20d'])?.round();
    final liveRet = nullableNumber(ep['liveRunningRetPct']);
    final liveDrop = nullableNumber(ep['liveRunningMaxDropPct']);

    String dropCell;
    if (dd20 != null) {
      if (dd20 >= -0.001) {
        dropCell = w('0.00% (0D V-Bottom)', '0.00%（0天 V底）');
      } else {
        dropCell =
            '${_fmtSignedPct(dd10)} / ${_fmtSignedPct(dd20)} (${troughD20 ?? 0}D)';
      }
    } else if (daysElapsed >= 1 && liveDrop != null) {
      dropCell = w(
        '${_fmtSignedPct(liveDrop)} (${daysElapsed}D so far)',
        '${_fmtSignedPct(liveDrop)}（已运行${daysElapsed}D）',
      );
    } else {
      dropCell = w('LIVE · Day 0', '实盘首日待验');
    }

    Widget retCell(String key) {
      final v = nullableNumber(ep[key]);
      if (v == null) {
        if (key == 'ret10dPct' && isLive && daysElapsed >= 1 && liveRet != null) {
          return Text(
            '${_fmtSignedPct(liveRet)} (${daysElapsed}D)',
            textAlign: TextAlign.right,
            style: TextStyle(
              color: liveRet >= 0 ? _mint : _coral,
              fontSize: 11.0,
              fontWeight: FontWeight.w700,
            ),
          );
        }
        return Text(
          isLive ? w('LIVE', '待验证') : '—',
          textAlign: TextAlign.right,
          style: TextStyle(
            color: isLive ? _amber : p.muted,
            fontSize: 10.8,
            fontWeight: isLive ? FontWeight.w700 : FontWeight.w500,
          ),
        );
      }
      return Text(
        _fmtSignedPct(v),
        textAlign: TextAlign.right,
        style: TextStyle(
          color: v >= 0 ? _mint : _coral,
          fontSize: 11.3,
          fontWeight: FontWeight.w700,
        ),
      );
    }

    final f2 = ep['filledDip2Pct'];
    final f3 = ep['filledDip3Pct'];
    final f5 = ep['filledDip5Pct'];
    String fillBadges;
    Color fillColor;
    if (f2 == null) {
      fillBadges = w('Pending 20D', '20D 观察中');
      fillColor = _amber;
    } else if (f5 == true) {
      fillBadges = '-2% · -3% · -5%';
      fillColor = _mint;
    } else if (f3 == true) {
      fillBadges = '-2% · -3%';
      fillColor = _sky;
    } else if (f2 == true) {
      fillBadges = '-2% only';
      fillColor = _sky;
    } else {
      fillBadges = w('0% V-Bottom', '仅 0% 成交');
      fillColor = p.muted;
    }

    return Container(
      key: ValueKey('cta-bt-ep-$rank-$dt'),
      padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 8),
      decoration: BoxDecoration(
        color: isLive ? _mint.withValues(alpha: 0.10) : Colors.transparent,
        border: Border(
          left: BorderSide(
            color: isLive ? _mint : Colors.transparent,
            width: 2.5,
          ),
          bottom: BorderSide(color: _hairline.withValues(alpha: 0.55)),
        ),
      ),
      child: Row(
        children: [
          Expanded(
            flex: 23,
            child: Row(
              children: [
                Flexible(
                  child: Text(
                    '#$rank $dt',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: p.text,
                      fontSize: 11.4,
                      fontWeight: isLive ? FontWeight.w800 : FontWeight.w600,
                    ),
                  ),
                ),
                if (isLive) ...[
                  const SizedBox(width: 6),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 5,
                      vertical: 1,
                    ),
                    decoration: BoxDecoration(
                      color: _mint.withValues(alpha: 0.2),
                      borderRadius: BorderRadius.circular(4),
                      border: Border.all(color: _mint),
                    ),
                    child: Text(
                      w('LIVE', '实盘'),
                      style: const TextStyle(
                        color: _mint,
                        fontSize: 9.5,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
          Expanded(
            flex: 10,
            child: Text(
              _fmtPrice(ep['signalClose']),
              textAlign: TextAlign.right,
              style: TextStyle(
                color: p.text,
                fontSize: 11.3,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          Expanded(
            flex: 20,
            child: Text(
              '${number(ep['fCarver']).toStringAsFixed(1)} · ${number(ep['convexity3Pct']).toStringAsFixed(2)}x · ${number(ep['vixRatio']).toStringAsFixed(2)}',
              textAlign: TextAlign.right,
              style: TextStyle(color: p.muted, fontSize: 11.0),
            ),
          ),
          Expanded(
            flex: 18,
            child: Text(
              dropCell,
              textAlign: TextAlign.right,
              style: TextStyle(
                color: (dd20 != null && dd20 >= -0.001) ? _mint : _coral,
                fontSize: 11.1,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          Expanded(flex: 10, child: retCell('ret10dPct')),
          Expanded(flex: 10, child: retCell('ret20dPct')),
          Expanded(flex: 10, child: retCell('ret60dPct')),
          Expanded(flex: 10, child: retCell('ret120dPct')),
          Expanded(
            flex: 15,
            child: Text(
              fillBadges,
              textAlign: TextAlign.right,
              style: TextStyle(
                color: fillColor,
                fontSize: 10.9,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _CtaDualTrackCurvePainter extends CustomPainter {
  const _CtaDualTrackCurvePainter({
    required this.curve,
    required this.marginalKey,
    required this.combinedKey,
    required this.flipPct,
    required this.hoverIndex,
    required this.textColor,
    required this.mutedColor,
  });

  final List<Map<String, dynamic>> curve;
  final String marginalKey;
  final String combinedKey;
  final double? flipPct;
  final int hoverIndex;
  final Color textColor;
  final Color mutedColor;

  static const Color _hairline = Color(0xFF25313B);
  static const Color _mint = Color(0xFF80C6A8);
  static const Color _sky = Color(0xFF7DB8F0);
  static const Color _amber = Color(0xFFF2BC60);
  static const Color _coral = Color(0xFFEC8C98);

  @override
  void paint(Canvas canvas, Size size) {
    if (curve.length < 2) return;
    const padLeft = 52.0;
    const padRight = 16.0;
    const padTop = 14.0;
    const padBottom = 28.0;

    final plotW = math.max(1.0, size.width - padLeft - padRight);
    final plotH = math.max(1.0, size.height - padTop - padBottom);
    final rect = Rect.fromLTWH(padLeft, padTop, plotW, plotH);

    final minX = number(curve.first['movePct']);
    final maxX = number(curve.last['movePct']);
    final spanX = math.max(1e-6, maxX - minX);

    var minY = -10.0;
    var maxY = 10.0;
    for (final pt in curve) {
      final m = number(pt[marginalKey]);
      final c = number(pt[combinedKey]);
      if (m < minY) minY = m;
      if (c < minY) minY = c;
      if (m > maxY) maxY = m;
      if (c > maxY) maxY = c;
    }
    final padY = math.max(4.0, (maxY - minY) * 0.12);
    minY -= padY;
    maxY += padY;
    final spanY = math.max(1e-6, maxY - minY);

    double xOf(double pct) => rect.left + ((pct - minX) / spanX) * rect.width;
    double yOf(double valB) =>
        rect.bottom - ((valB - minY) / spanY) * rect.height;

    final gridPaint = Paint()
      ..color = _hairline.withValues(alpha: 0.7)
      ..strokeWidth = 1.0;

    for (var i = 0; i <= 4; i++) {
      final v = minY + (spanY * i / 4.0);
      final y = yOf(v);
      canvas.drawLine(Offset(rect.left, y), Offset(rect.right, y), gridPaint);
      final label = '${v >= 0 ? "+" : "-"}\$${v.abs().toStringAsFixed(0)}B';
      final tp = TextPainter(
        text: TextSpan(
          text: label,
          style: TextStyle(color: mutedColor, fontSize: 10),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, Offset(rect.left - tp.width - 6, y - tp.height / 2));
    }

    for (final tickPct in const [-6.0, -4.0, -2.0, 0.0, 2.0, 4.0, 6.0]) {
      if (tickPct < minX || tickPct > maxX) continue;
      final x = xOf(tickPct);
      canvas.drawLine(
        Offset(x, rect.top),
        Offset(x, rect.bottom),
        Paint()
          ..color = tickPct == 0.0
              ? mutedColor.withValues(alpha: 0.45)
              : _hairline.withValues(alpha: 0.45)
          ..strokeWidth = tickPct == 0.0 ? 1.2 : 0.8,
      );
      final tp = TextPainter(
        text: TextSpan(
          text: '${tickPct > 0 ? "+" : ""}${tickPct.toStringAsFixed(0)}%',
          style: TextStyle(
            color: tickPct == 0.0 ? textColor : mutedColor,
            fontSize: 10,
            fontWeight: tickPct == 0.0 ? FontWeight.w700 : FontWeight.w500,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, Offset(x - tp.width / 2, rect.bottom + 6));
    }

    if (minY <= 0 && maxY >= 0) {
      final yZero = yOf(0.0);
      canvas.drawLine(
        Offset(rect.left, yZero),
        Offset(rect.right, yZero),
        Paint()
          ..color = _amber.withValues(alpha: 0.55)
          ..strokeWidth = 1.2,
      );
    }

    // Combined Net Flow dashed curve (Sky Blue)
    final combPts = [
      for (final pt in curve)
        Offset(xOf(number(pt['movePct'])), yOf(number(pt[combinedKey]))),
    ];
    final dashPaint = Paint()
      ..color = _sky
      ..strokeWidth = 2.1
      ..style = PaintingStyle.stroke;
    for (var i = 0; i < combPts.length - 1; i++) {
      final a = combPts[i];
      final b = combPts[i + 1];
      final mid = Offset((a.dx + b.dx) / 2, (a.dy + b.dy) / 2);
      canvas.drawLine(a, mid, dashPaint);
    }

    // Pure Price Marginal Impulse solid curve (Coral on negative shock, Mint on positive shock)
    final negPath = Path();
    final posPath = Path();
    var negStarted = false;
    var posStarted = false;
    for (final pt in curve) {
      final pct = number(pt['movePct']);
      final o = Offset(xOf(pct), yOf(number(pt[marginalKey])));
      if (pct <= 0.001) {
        if (!negStarted) {
          negPath.moveTo(o.dx, o.dy);
          negStarted = true;
        } else {
          negPath.lineTo(o.dx, o.dy);
        }
      }
      if (pct >= -0.001) {
        if (!posStarted) {
          posPath.moveTo(o.dx, o.dy);
          posStarted = true;
        } else {
          posPath.lineTo(o.dx, o.dy);
        }
      }
    }
    canvas.drawPath(
      negPath,
      Paint()
        ..color = _coral
        ..strokeWidth = 2.6
        ..style = PaintingStyle.stroke,
    );
    canvas.drawPath(
      posPath,
      Paint()
        ..color = _mint
        ..strokeWidth = 2.8
        ..style = PaintingStyle.stroke,
    );

    // Highlighted Amber Diamond at $0B Net-Flow Breakeven Flip
    if (flipPct != null && flipPct! >= minX && flipPct! <= maxX) {
      final fx = xOf(flipPct!);
      final fy = yOf(0.0);
      final diamond = Path()
        ..moveTo(fx, fy - 6.5)
        ..lineTo(fx + 6.5, fy)
        ..lineTo(fx, fy + 6.5)
        ..lineTo(fx - 6.5, fy)
        ..close();
      canvas.drawPath(diamond, Paint()..color = _amber);
      canvas.drawPath(
        diamond,
        Paint()
          ..color = const Color(0xFF080B0F)
          ..strokeWidth = 1.4
          ..style = PaintingStyle.stroke,
      );
    }

    // Interactive hover crosshair & dots
    if (hoverIndex >= 0 && hoverIndex < curve.length) {
      final pt = curve[hoverIndex];
      final hx = xOf(number(pt['movePct']));
      final hyMarg = yOf(number(pt[marginalKey]));
      final hyComb = yOf(number(pt[combinedKey]));

      canvas.drawLine(
        Offset(hx, rect.top),
        Offset(hx, rect.bottom),
        Paint()
          ..color = textColor.withValues(alpha: 0.35)
          ..strokeWidth = 1.0,
      );
      canvas.drawCircle(
        Offset(hx, hyComb),
        4.2,
        Paint()..color = _sky,
      );
      canvas.drawCircle(
        Offset(hx, hyMarg),
        4.8,
        Paint()..color = number(pt[marginalKey]) >= 0 ? _mint : _coral,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _CtaDualTrackCurvePainter oldDelegate) {
    return oldDelegate.curve != curve ||
        oldDelegate.marginalKey != marginalKey ||
        oldDelegate.combinedKey != combinedKey ||
        oldDelegate.flipPct != flipPct ||
        oldDelegate.hoverIndex != hoverIndex;
  }
}

class _Cta13fScaleBarPainter extends CustomPainter {
  const _Cta13fScaleBarPainter({
    required this.quarters,
    required this.mutedColor,
  });

  final List<Map<String, dynamic>> quarters;
  final Color mutedColor;

  static const Color _hairline = Color(0xFF25313B);
  static const Color _mint = Color(0xFF80C6A8);
  static const Color _sky = Color(0xFF7DB8F0);

  @override
  void paint(Canvas canvas, Size size) {
    if (quarters.isEmpty) return;
    const padLeft = 46.0;
    const padRight = 10.0;
    const padTop = 10.0;
    const padBottom = 22.0;

    final plotW = math.max(1.0, size.width - padLeft - padRight);
    final plotH = math.max(1.0, size.height - padTop - padBottom);
    final rect = Rect.fromLTWH(padLeft, padTop, plotW, plotH);

    var maxB = 100.0;
    for (final q in quarters) {
      final v = number(q['ctaTrendCoreB']);
      if (v > maxB) maxB = v;
    }
    maxB *= 1.08;

    for (var i = 0; i <= 2; i++) {
      final v = maxB * (i / 2.0);
      final y = rect.bottom - (v / maxB) * rect.height;
      canvas.drawLine(
        Offset(rect.left, y),
        Offset(rect.right, y),
        Paint()
          ..color = _hairline.withValues(alpha: 0.65)
          ..strokeWidth = 0.9,
      );
      final tp = TextPainter(
        text: TextSpan(
          text: '\$${v.toStringAsFixed(0)}B',
          style: TextStyle(color: mutedColor, fontSize: 9.5),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, Offset(rect.left - tp.width - 5, y - tp.height / 2));
    }

    final n = quarters.length;
    final slotW = rect.width / n;
    final barW = math.max(2.0, slotW * 0.72);

    for (var i = 0; i < n; i++) {
      final v = number(quarters[i]['ctaTrendCoreB']);
      final h = (v / maxB) * rect.height;
      final x = rect.left + i * slotW + (slotW - barW) / 2;
      final r = RRect.fromRectAndRadius(
        Rect.fromLTWH(x, rect.bottom - h, barW, h),
        const Radius.circular(2),
      );
      canvas.drawRRect(
        r,
        Paint()..color = i == n - 1 ? _mint : _sky.withValues(alpha: 0.72),
      );
    }

    final midIdx = (n / 2).floor();
    for (final idx in [0, midIdx, n - 1]) {
      if (idx < 0 || idx >= n) continue;
      final qDt = text(quarters[idx]['quarterDate']);
      final x = rect.left + (idx + 0.5) * slotW;
      final tp = TextPainter(
        text: TextSpan(
          text: qDt.length >= 7 ? qDt.substring(0, 7) : qDt,
          style: TextStyle(color: mutedColor, fontSize: 9.5),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      final clampedX = (x - tp.width / 2).clamp(
        rect.left,
        rect.right - tp.width,
      );
      tp.paint(canvas, Offset(clampedX, rect.bottom + 4));
    }
  }

  @override
  bool shouldRepaint(covariant _Cta13fScaleBarPainter oldDelegate) {
    return oldDelegate.quarters != quarters;
  }
}

class _CtaSignalHorizonBarPainter extends CustomPainter {
  const _CtaSignalHorizonBarPainter({
    required this.bars,
    required this.textColor,
    required this.mutedColor,
  });

  final List<Map<String, dynamic>> bars;
  final Color textColor;
  final Color mutedColor;

  static const Color _hairline = Color(0xFF25313B);
  static const Color _mint = Color(0xFF80C6A8);
  static const Color _amber = Color(0xFFF2BC60);
  static const Color _coral = Color(0xFFEC8C98);

  @override
  void paint(Canvas canvas, Size size) {
    if (bars.isEmpty) return;
    const padLeft = 64.0;
    const padRight = 68.0;
    const padTop = 8.0;
    const padBottom = 22.0;

    final plotW = math.max(20.0, size.width - padLeft - padRight);
    final plotH = math.max(20.0, size.height - padTop - padBottom);
    final rect = Rect.fromLTWH(padLeft, padTop, plotW, plotH);

    var minX = -6.0;
    var maxX = 18.0;
    for (final b in bars) {
      final s = number(b['signalPct']);
      final base = nullableNumber(b['basePct']);
      if (s < minX) minX = s;
      if (s > maxX) maxX = s;
      if (base != null) {
        if (base < minX) minX = base;
        if (base > maxX) maxX = base;
      }
    }
    minX = math.min(minX * 1.15, -5.0);
    maxX = math.max(maxX * 1.15, 10.0);
    final spanX = math.max(1e-6, maxX - minX);

    double xOf(double pct) => rect.left + ((pct - minX) / spanX) * rect.width;
    final xZero = xOf(0.0);

    // Subtle vertical gridlines
    for (final tick in const [-10.0, -5.0, 0.0, 5.0, 10.0, 15.0, 20.0]) {
      if (tick < minX || tick > maxX) continue;
      final x = xOf(tick);
      canvas.drawLine(
        Offset(x, rect.top),
        Offset(x, rect.bottom),
        Paint()
          ..color = tick == 0.0
              ? mutedColor.withValues(alpha: 0.55)
              : _hairline.withValues(alpha: 0.50)
          ..strokeWidth = tick == 0.0 ? 1.3 : 0.8,
      );
      final tp = TextPainter(
        text: TextSpan(
          text: '${tick > 0 ? "+" : ""}${tick.toStringAsFixed(0)}%',
          style: TextStyle(
            color: tick == 0.0 ? textColor : mutedColor,
            fontSize: 9.5,
            fontWeight: tick == 0.0 ? FontWeight.w700 : FontWeight.w500,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      final tx = (x - tp.width / 2).clamp(rect.left, rect.right - tp.width);
      tp.paint(canvas, Offset(tx, rect.bottom + 4));
    }

    final rowH = rect.height / bars.length;
    final barH = math.min(16.0, rowH * 0.52);

    for (var i = 0; i < bars.length; i++) {
      final b = bars[i];
      final label = text(b['label']);
      final sig = number(b['signalPct']);
      final base = nullableNumber(b['basePct']);
      final isDd = b['isDrawdown'] == true;
      final cy = rect.top + (i + 0.5) * rowH;

      // Left row label
      final lTp = TextPainter(
        text: TextSpan(
          text: label,
          style: TextStyle(
            color: isDd ? _coral : textColor,
            fontSize: 11.0,
            fontWeight: FontWeight.w700,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      lTp.paint(canvas, Offset(rect.left - lTp.width - 8, cy - lTp.height / 2));

      // Track background
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(rect.left, cy - barH / 2, rect.width, barH),
          const Radius.circular(4),
        ),
        Paint()..color = _hairline.withValues(alpha: 0.25),
      );

      // Signal bar from xZero to xSig
      final xSig = xOf(sig);
      final left = math.min(xZero, xSig);
      final width = math.max(2.0, (xSig - xZero).abs());
      final barColor = isDd ? _coral : (sig >= 0 ? _mint : _coral);
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(left, cy - barH / 2, width, barH),
          const Radius.circular(4),
        ),
        Paint()..color = barColor.withValues(alpha: 0.86),
      );

      // All-day unconditional baseline tick in Amber
      if (base != null) {
        final xb = xOf(base);
        canvas.drawLine(
          Offset(xb, cy - barH * 0.72),
          Offset(xb, cy + barH * 0.72),
          Paint()
            ..color = _amber
            ..strokeWidth = 2.2,
        );
      }

      // Right value label
      final sign = sig > 0 ? '+' : '';
      final vTp = TextPainter(
        text: TextSpan(
          text: '$sign${sig.toStringAsFixed(2)}%',
          style: TextStyle(
            color: barColor,
            fontSize: 11.0,
            fontWeight: FontWeight.w800,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      vTp.paint(canvas, Offset(rect.right + 8, cy - vTp.height / 2));
    }
  }

  @override
  bool shouldRepaint(covariant _CtaSignalHorizonBarPainter oldDelegate) {
    return oldDelegate.bars != bars;
  }
}
