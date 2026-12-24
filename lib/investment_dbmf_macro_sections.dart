part of 'main.dart';

// ---------------------------------------------------------------------------
// 1. DBMF x KMLM Daily Holdings & CTA Position Tracker (Tab 1)
// ---------------------------------------------------------------------------

class DbmfKmlmDailyPanel extends StatefulWidget {
  const DbmfKmlmDailyPanel({
    super.key,
    required this.api,
    this.initialData,
  });

  final ApiClient api;
  final Map<String, dynamic>? initialData;

  @override
  State<DbmfKmlmDailyPanel> createState() => _DbmfKmlmDailyPanelState();
}

class _DbmfKmlmDailyPanelState extends State<DbmfKmlmDailyPanel> {
  Map<String, dynamic>? _data;
  bool _loading = true;
  String? _error;
  String _selectedFund = 'BOTH'; // 'BOTH' | 'DBMF' | 'KMLM'

  @override
  void initState() {
    super.initState();
    if (widget.initialData != null) {
      _data = widget.initialData;
      _loading = false;
    } else {
      _load();
    }
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final res = await widget.api.getJson('/api/public/dbmf-kmlm-daily');
      if (!mounted) return;
      setState(() {
        _data = res;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = '$e';
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return CinemaGlassCard(
        child: SizedBox(
          height: 220,
          child: Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const SizedBox(
                  width: 24,
                  height: 24,
                  child: CircularProgressIndicator(
                    strokeWidth: 2.2,
                    color: CinemaColors.mintGlow,
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  context.tr(
                    '正在载入 DBMF × KMLM 每日实盘期货持仓…',
                    'Loading DBMF x KMLM daily futures positioning…',
                  ),
                  style: const TextStyle(color: CinemaColors.muted, fontSize: 12),
                ),
              ],
            ),
          ),
        ),
      );
    }

    if (_error != null || _data == null || _data!['ok'] != true) {
      return CinemaGlassCard(
        child: Row(
          children: [
            const Icon(Icons.warning_amber_rounded, color: CinemaColors.amber),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                context.tr(
                  'DBMF × KMLM 持仓数据暂时不可用，请稍后重试。',
                  'DBMF x KMLM positioning snapshot is temporarily unavailable.',
                ),
                style: const TextStyle(color: CinemaColors.muted, fontSize: 12.5),
              ),
            ),
            TextButton(
              onPressed: _load,
              child: Text(context.tr('重试', 'Retry')),
            ),
          ],
        ),
      );
    }

    final meta = asMap(_data!['meta']);
    final diag = asMap(_data!['jointDiagnosis']);
    final diagMetrics = asMap(diag['metrics']);
    final intel = asMap(_data!['intelligence']);
    final flips = asList(intel['recentFlips']).map(asMap).toList();
    final crossMatrix = asList(intel['crossMatrix']).map(asMap).toList();
    final dbmfLatest = asMap(asMap(_data!['dbmf'])['latest']);
    final kmlmLatest = asMap(asMap(_data!['kmlm'])['latest']);
    final dbmfPos = asList(dbmfLatest['positions']).map(asMap).toList();
    final kmlmPos = asList(kmlmLatest['positions']).map(asMap).toList();

    final postureCode = text(diag['postureCode']);
    final postureColor = postureCode == 'SLOW_BEAR_HARVEST_WATCH'
        ? CinemaColors.mintGlow
        : postureCode == 'DEFENSIVE_FLIP_ACTIVE'
            ? CinemaColors.coral
            : CinemaColors.sky;

    final wide = MediaQuery.sizeOf(context).width >= 900;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Joint CTA Diagnosis Card
        CinemaGlassCard(
          showViewfinderTicks: true,
          accentBorder: postureColor.withValues(alpha: 0.35),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                spacing: 10,
                runSpacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                alignment: WrapAlignment.spaceBetween,
                children: [
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      CinemaStatusBeacon(
                        label: context.tr(
                          text(diag['postureZh'], 'CTA 实时态势'),
                          text(diag['postureEn'], 'Live CTA Posture'),
                        ),
                        color: postureColor,
                      ),
                      const SizedBox(width: 8),
                      CinemaGlossaryTip(
                        term: 'DBMF × KMLM',
                        explanationZh:
                            '全球最具代表性的两只趋势跟踪 CTA ETF：DBMF 追踪 10 大期货（含股指），KMLM 专注 22 大商品/外汇/主权债纯宏观趋势（不含股指）。',
                        explanationEn:
                            'Flagship managed-futures CTA ETFs: DBMF tracks 10 futures including equities; KMLM tracks 22 pure macro commodity/FX/sovereign-bond trends.',
                      ),
                    ],
                  ),
                  Text(
                    'DBMF ${text(meta['dbmfLatestDate'])} · KMLM ${text(meta['kmlmLatestDate'])}',
                    style: const TextStyle(
                      color: CinemaColors.faint,
                      fontSize: 11,
                      fontFeatures: [FontFeature.tabularFigures()],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Text(
                context.tr(
                  text(diag['actionZh']),
                  text(diag['actionEn']),
                ),
                style: const TextStyle(
                  color: CinemaColors.text,
                  fontSize: 13,
                  height: 1.45,
                ),
              ),
              const SizedBox(height: 12),
              LayoutBuilder(
                builder: (context, constraints) {
                  final cols = constraints.maxWidth >= 680 ? 4 : 2;
                  final tileW = (constraints.maxWidth - (cols - 1) * 8) / cols;
                  final dbmfEq = number(diagMetrics['dbmfEquityNetPct']);
                  final kmlmCmd = number(diagMetrics['kmlmCommoditiesNetPct']);
                  final dbmf60 = diagMetrics['dbmf60dReturnPct'];
                  final spy60 = diagMetrics['spy60dReturnPct'];
                  return Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      SizedBox(
                        width: tileW,
                        child: CinemaKpiPill(
                          label: context.tr('DBMF 股指净敞口', 'DBMF Equity Net'),
                          value: '${dbmfEq >= 0 ? '+' : ''}${dbmfEq.toStringAsFixed(1)}%',
                          subtext: context.tr(
                            '总杠杆 ${number(dbmfLatest['grossExposure']).toStringAsFixed(0)}%',
                            'Gross ${number(dbmfLatest['grossExposure']).toStringAsFixed(0)}%',
                          ),
                          accent: dbmfEq >= 0 ? CinemaColors.mint : CinemaColors.coral,
                        ),
                      ),
                      SizedBox(
                        width: tileW,
                        child: CinemaKpiPill(
                          label: context.tr('KMLM 商品净敞口', 'KMLM Commodities'),
                          value: '${kmlmCmd >= 0 ? '+' : ''}${kmlmCmd.toStringAsFixed(1)}%',
                          subtext: context.tr(
                            '${kmlmPos.length} 合约活跃',
                            '${kmlmPos.length} active futures',
                          ),
                          accent: CinemaColors.amber,
                        ),
                      ),
                      SizedBox(
                        width: tileW,
                        child: CinemaKpiPill(
                          label: context.tr('DBMF 60D vs SPY', 'DBMF 60D vs SPY'),
                          value: dbmf60 != null
                              ? '${number(dbmf60) >= 0 ? '+' : ''}${number(dbmf60).toStringAsFixed(1)}%'
                              : '--',
                          subtext: spy60 != null
                              ? 'SPY ${number(spy60) >= 0 ? '+' : ''}${number(spy60).toStringAsFixed(1)}%'
                              : '',
                          accent: CinemaColors.sky,
                        ),
                      ),
                      SizedBox(
                        width: tileW,
                        child: CinemaKpiPill(
                          label: context.tr('近期多空翻转', 'Recent Direction Flips'),
                          value: '${flips.length}',
                          subtext: context.tr(
                            '空翻多 / 多翻空监控',
                            'Long/Short flip monitor',
                          ),
                          accent: flips.isNotEmpty ? CinemaColors.amber : CinemaColors.mint,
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

        // Recent Flips Strip (only if flips exist)
        if (flips.isNotEmpty) ...[
          CinemaGlassCard(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  context.tr('近期方向翻转警报（空翻多 / 多翻空）', 'Recent Direction Flip Alerts'),
                  style: const TextStyle(
                    color: CinemaColors.text,
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: flips.take(6).map((f) {
                    final ft = text(f['flipType']);
                    final isBull = ft == 'SHORT_TO_LONG' || ft == 'NEW_POSITION';
                    final c = isBull ? CinemaColors.mintGlow : CinemaColors.coral;
                    final label = ft == 'SHORT_TO_LONG'
                        ? context.tr('空翻多', 'Short->Long')
                        : ft == 'LONG_TO_SHORT'
                            ? context.tr('多翻空', 'Long->Short')
                            : ft == 'NEW_POSITION'
                                ? context.tr('新开仓', 'New')
                                : context.tr('清仓', 'Closed');
                    final curPct = number(f['currentWeight']).toStringAsFixed(1);
                    final rawDate = text(f['date']);
                    final shortDate = rawDate.length >= 10
                        ? rawDate.substring(5, 10)
                        : rawDate;
                    return Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                      decoration: BoxDecoration(
                        color: c.withValues(alpha: 0.11),
                        borderRadius: BorderRadius.circular(9),
                        border: Border.all(color: c.withValues(alpha: 0.35)),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (shortDate.isNotEmpty) ...[
                            Text(
                              shortDate,
                              style: const TextStyle(
                                color: CinemaColors.faint,
                                fontSize: 10.5,
                                fontWeight: FontWeight.w700,
                                fontFeatures: [FontFeature.tabularFigures()],
                              ),
                            ),
                            const SizedBox(width: 6),
                          ],
                          Text(
                            '${text(f['fund'])} · ${context.tr(text(f['zhName']), text(f['enName']))}',
                            style: const TextStyle(
                              color: CinemaColors.text,
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(width: 6),
                          Text(
                            '$label ($curPct%)',
                            style: TextStyle(
                              color: c,
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                              fontFeatures: const [FontFeature.tabularFigures()],
                            ),
                          ),
                        ],
                      ),
                    );
                  }).toList(),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
        ],

        // 5-Factor Cross Matrix
        if (crossMatrix.isNotEmpty) ...[
          CinemaGlassCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  context.tr(
                    'DBMF × KMLM 宏观因子共识与分歧矩阵',
                    'DBMF x KMLM Cross-Factor Consensus Matrix',
                  ),
                  style: const TextStyle(
                    color: CinemaColors.text,
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 10),
                ...crossMatrix.map((row) {
                  final dbmfW = number(row['dbmfWeight']);
                  final kmlmW = number(row['kmlmWeight']);
                  final status = text(row['status']);
                  final sc = status == 'CONSENSUS_LONG'
                      ? CinemaColors.mint
                      : status == 'CONSENSUS_SHORT'
                          ? CinemaColors.coral
                          : status == 'DIVERGENCE'
                              ? CinemaColors.amber
                              : CinemaColors.muted;
                  final statusLabel = status == 'CONSENSUS_LONG'
                      ? context.tr('共识做多', 'Consensus Long')
                      : status == 'CONSENSUS_SHORT'
                          ? context.tr('共识做空', 'Consensus Short')
                          : status == 'DIVERGENCE'
                              ? context.tr('双雄分歧', 'Divergence')
                              : context.tr('中性观望', 'Neutral');
                  return Container(
                    margin: const EdgeInsets.only(bottom: 8),
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                    decoration: BoxDecoration(
                      color: CinemaColors.glassSubtle,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: CinemaColors.border),
                    ),
                    child: Row(
                      children: [
                        SizedBox(
                          width: wide ? 155 : 104,
                          child: Text(
                            context.tr(text(row['zhName']), text(row['enName'])),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: CinemaColors.text,
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Column(
                            children: [
                              _divergingFactorBar('DBMF', dbmfW, CinemaColors.mintGlow),
                              const SizedBox(height: 4),
                              _divergingFactorBar('KMLM', kmlmW, CinemaColors.sky),
                            ],
                          ),
                        ),
                        const SizedBox(width: 10),
                        Container(
                          width: 78,
                          alignment: Alignment.center,
                          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 4),
                          decoration: BoxDecoration(
                            color: sc.withValues(alpha: 0.14),
                            borderRadius: BorderRadius.circular(7),
                            border: Border.all(color: sc.withValues(alpha: 0.4)),
                          ),
                          child: Text(
                            statusLabel,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: sc,
                              fontSize: 10.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ],
                    ),
                  );
                }),
              ],
            ),
          ),
          const SizedBox(height: 12),
        ],

        // Futures Positions Breakdown
        CinemaGlassCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                spacing: 8,
                runSpacing: 8,
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(
                    context.tr(
                      '实盘期货明细（多空仓位权重）',
                      'Live Futures Positioning (Directional Weights)',
                    ),
                    style: const TextStyle(
                      color: CinemaColors.text,
                      fontSize: 13.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  Wrap(
                    spacing: 6,
                    children: [
                      _fundFilterChip('BOTH', context.tr('双基金对照', 'Both')),
                      _fundFilterChip('DBMF', 'DBMF (${dbmfPos.length})'),
                      _fundFilterChip('KMLM', 'KMLM (${kmlmPos.length})'),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 12),
              if (wide && _selectedFund == 'BOTH')
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: _positionsList(
                        context,
                        'DBMF · ${context.tr('10 大核心期货', 'Core Futures')}',
                        dbmfPos,
                        CinemaColors.mint,
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: _positionsList(
                        context,
                        'KMLM · ${context.tr('22 大宏观期货', 'Macro Futures')}',
                        kmlmPos,
                        CinemaColors.sky,
                      ),
                    ),
                  ],
                )
              else ...[
                if (_selectedFund == 'BOTH' || _selectedFund == 'DBMF')
                  _positionsList(
                    context,
                    'DBMF · ${context.tr('10 大核心期货', 'Core Futures')}',
                    dbmfPos,
                    CinemaColors.mint,
                  ),
                if (_selectedFund == 'BOTH') const SizedBox(height: 14),
                if (_selectedFund == 'BOTH' || _selectedFund == 'KMLM')
                  _positionsList(
                    context,
                    'KMLM · ${context.tr('22 大宏观期货', 'Macro Futures')}',
                    kmlmPos,
                    CinemaColors.sky,
                  ),
              ],
            ],
          ),
        ),
      ],
    );
  }

  Widget _divergingFactorBar(String label, double weightPct, Color bullColor) {
    final color = weightPct >= 0 ? bullColor : CinemaColors.coral;
    final frac = (weightPct.abs() / 100.0).clamp(0.0, 1.0);
    return Row(
      children: [
        SizedBox(
          width: 38,
          child: Text(
            label,
            style: const TextStyle(
              color: CinemaColors.faint,
              fontSize: 10,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
        Expanded(
          child: SizedBox(
            height: 7,
            child: Row(
              children: [
                Expanded(
                  child: Container(
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.04),
                      borderRadius: const BorderRadius.horizontal(
                        left: Radius.circular(3),
                      ),
                    ),
                    alignment: Alignment.centerRight,
                    child: weightPct < 0
                        ? FractionallySizedBox(
                            widthFactor: frac.clamp(0.06, 1.0),
                            child: Container(
                              decoration: BoxDecoration(
                                color: color,
                                borderRadius: const BorderRadius.horizontal(
                                  left: Radius.circular(3),
                                ),
                              ),
                            ),
                          )
                        : null,
                  ),
                ),
                Container(width: 1, color: Colors.white.withValues(alpha: 0.25)),
                Expanded(
                  child: Container(
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.04),
                      borderRadius: const BorderRadius.horizontal(
                        right: Radius.circular(3),
                      ),
                    ),
                    alignment: Alignment.centerLeft,
                    child: weightPct > 0
                        ? FractionallySizedBox(
                            widthFactor: frac.clamp(0.06, 1.0),
                            child: Container(
                              decoration: BoxDecoration(
                                color: color,
                                borderRadius: const BorderRadius.horizontal(
                                  right: Radius.circular(3),
                                ),
                              ),
                            ),
                          )
                        : null,
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(width: 6),
        SizedBox(
          width: 58,
          child: Text(
            '${weightPct >= 0 ? '+' : ''}${weightPct.toStringAsFixed(1)}%',
            maxLines: 1,
            textAlign: TextAlign.right,
            style: TextStyle(
              color: color,
              fontSize: 10.5,
              fontWeight: FontWeight.w700,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ),
      ],
    );
  }

  Widget _fundFilterChip(String code, String label) {
    final active = _selectedFund == code;
    return InkWell(
      borderRadius: BorderRadius.circular(999),
      onTap: () => setState(() => _selectedFund = code),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: active
              ? CinemaColors.sky.withValues(alpha: 0.2)
              : CinemaColors.glassSubtle,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(
            color: active
                ? CinemaColors.sky.withValues(alpha: 0.6)
                : CinemaColors.border,
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            color: active ? CinemaColors.sky : CinemaColors.muted,
            fontSize: 11.5,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
    );
  }

  Widget _positionsList(
    BuildContext context,
    String title,
    List<Map<String, dynamic>> rows,
    Color longColor,
  ) {
    final sorted = List<Map<String, dynamic>>.from(rows)
      ..sort((a, b) => number(b['weight']).abs().compareTo(number(a['weight']).abs()));
    final maxAbs = sorted.isEmpty
        ? 20.0
        : math.max(15.0, number(sorted.first['weight']).abs());

    return Column(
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
        ...sorted.take(12).map((p) {
          final w = number(p['weight']);
          final pct = w;
          final barFrac = (w.abs() / maxAbs).clamp(0.04, 1.0);
          final color = w >= 0 ? longColor : CinemaColors.coral;
          return Padding(
            padding: const EdgeInsets.only(bottom: 7),
            child: Row(
              children: [
                SizedBox(
                  width: 116,
                  child: Text(
                    context.tr(text(p['zhName']), text(p['enName'])),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: CinemaColors.text,
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(4),
                    child: Container(
                      height: 8,
                      color: Colors.white.withValues(alpha: 0.05),
                      alignment: Alignment.centerLeft,
                      child: FractionallySizedBox(
                        widthFactor: barFrac,
                        child: Container(
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              colors: [
                                color.withValues(alpha: 0.5),
                                color,
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                SizedBox(
                  width: 56,
                  child: Text(
                    '${pct >= 0 ? '+' : ''}${pct.toStringAsFixed(1)}%',
                    textAlign: TextAlign.right,
                    style: TextStyle(
                      color: color,
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ),
              ],
            ),
          );
        }),
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// 2. Design-Friendly US Macro Quality, Net Buyback & Return Attribution Gauge
//    (Tab 1 Lower Section — Strictly 2 Charts Visible via In-Stage Toggle)
// ---------------------------------------------------------------------------

class UsMarketQualityGaugePanel extends StatefulWidget {
  const UsMarketQualityGaugePanel({
    super.key,
    required this.api,
    this.onJumpToFireTab,
    this.onOpenTicker,
  });

  final ApiClient api;
  final VoidCallback? onJumpToFireTab;
  final ValueChanged<String>? onOpenTicker;

  @override
  State<UsMarketQualityGaugePanel> createState() =>
      _UsMarketQualityGaugePanelState();
}

class _UsMarketQualityGaugePanelState extends State<UsMarketQualityGaugePanel> {
  Map<String, dynamic>? _data;
  bool _loading = true;
  String _scope = 'nasdaq100'; // 'all_us' | 'nasdaq100' | 'sp500' | 'mag7_vs_493'
  String _perspective = 'quality'; // 'quality' (View A) | 'buyback' (View B)
  bool _showFcfMargin = false; // View A left chart overlay toggle
  String _attrWindow = 'long_cycle'; // '1Y' | '3Y' | '5Y' | 'long_cycle'
  bool _drawerOpen = false;
  String _drawerTab = 'sectors'; // 'sectors' | 'megacaps'

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final res = await widget.api.getJson('/api/public/us-market-quality');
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
          height: 220,
          child: Center(
            child: Text(
              context.tr(
                '正在载入美股宏观质量与 PIT 净回购温度计…',
                'Loading US Macro Quality & PIT Net Buyback Gauge…',
              ),
              style: const TextStyle(color: CinemaColors.muted, fontSize: 12),
            ),
          ),
        ),
      );
    }
    if (_data == null || _data!['ok'] != true) {
      return const SizedBox.shrink();
    }

    final scopes = asMap(_data!['scopes']);
    final scopeData = asMap(scopes[_scope]);
    final kpis = asMap(scopeData['kpis']);
    final series = asList(scopeData['series']).map(asMap).toList();
    final attrAll = asMap(scopeData['returnAttribution']);
    final attr = asMap(attrAll[_attrWindow] ?? attrAll['long_cycle']);
    final sectors = asList(_data!['sectorContributions']).map(asMap).toList();
    final megacaps = asList(_data!['top10MegaCaps']).map(asMap).toList();
    final dfii10Info = asMap(_data!['dfii10']);

    final roic = number(kpis['weightedRoicPct']);
    final roicPctile = number(kpis['roicPercentile']);
    final fcfYield = number(kpis['fcfYieldPct']);
    final cashErp = number(kpis['cashErpPct']);
    final netBb = number(kpis['ttmNetBuybackPct']);
    final belowFloor = kpis['netBuybackBelowFloor'] == true;
    final statusCode = text(kpis['statusCode']);
    final statusColor = statusCode == 'cheap_accumulate'
        ? CinemaColors.mintGlow
        : statusCode == 'capex_valuation_caution'
            ? CinemaColors.coral
            : CinemaColors.amber;

    final wide = MediaQuery.sizeOf(context).width >= 960;

    return CinemaGlassCard(
      key: const ValueKey('us-macro-quality-gauge'),
      showViewfinderTicks: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Header + 4-Scope Segmented Pill + Status Beacon
          Wrap(
            spacing: 10,
            runSpacing: 10,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(
                        context.tr(
                          '美股宏观质量、净回购与涨幅归因温度计',
                          'US Macro Quality, Net Buyback & Return Attribution Gauge',
                        ),
                        style: const TextStyle(
                          color: CinemaColors.text,
                          fontSize: 15.5,
                          fontWeight: FontWeight.w800,
                          letterSpacing: -0.2,
                        ),
                      ),
                      CinemaGlossaryTip(
                        term: 'PIT SF1 + DFII10',
                        explanationZh:
                            '基于 Sharadar SF1 无前视季报与 10Y TIPS 实际利率（DFII10），实时追踪美股盈利质量、AI CapEx 吞噬与扣 SBC 真实净回购。',
                        explanationEn:
                            'Point-in-time Sharadar SF1 quarterly financials paired with FRED 10Y TIPS real yield (DFII10) tracking ROIC, CapEx intensity, and ex-SBC net buybacks.',
                      ),
                    ],
                  ),
                  const SizedBox(height: 3),
                  Text(
                    context.tr(
                      '季度 PIT 财报截至 ${text(_data!['latestQuarter'])} · 10Y TIPS 实际利率 ${number(dfii10Info['valuePct']).toStringAsFixed(2)}% (${text(dfii10Info['date'])})',
                      'PIT Financials thru ${text(_data!['latestQuarter'])} · 10Y TIPS Real Yield ${number(dfii10Info['valuePct']).toStringAsFixed(2)}% (${text(dfii10Info['date'])})',
                    ),
                    style: const TextStyle(
                      color: CinemaColors.faint,
                      fontSize: 11.5,
                      fontFeatures: [FontFeature.tabularFigures()],
                    ),
                  ),
                ],
              ),
              CinemaStatusBeacon(
                label: context.tr(text(kpis['statusZh']), text(kpis['statusEn'])),
                color: statusColor,
              ),
            ],
          ),
          const SizedBox(height: 12),

          // Scope Switcher + In-Stage 2-Perspective Toggle
          Wrap(
            spacing: 10,
            runSpacing: 8,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  _scopeChip('all_us', context.tr('全美股', 'All US')),
                  _scopeChip('nasdaq100', context.tr('纳指 100', 'Nasdaq-100')),
                  _scopeChip('sp500', context.tr('标普 500', 'S&P 500')),
                  _scopeChip('mag7_vs_493', context.tr('Mag7 vs 其余 493', 'Mag7 vs 493')),
                ],
              ),
              Container(
                padding: const EdgeInsets.all(3),
                decoration: BoxDecoration(
                  color: CinemaColors.bgDeep,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: CinemaColors.border),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _viewTabBtn(
                      'quality',
                      context.tr('视角 A · 质量与估值', 'View A · Quality & ERP'),
                    ),
                    const SizedBox(width: 4),
                    _viewTabBtn(
                      'buyback',
                      context.tr('视角 B · 净回购与涨幅归因', 'View B · Buyback & Attribution'),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),

          // 4 Equal-Width KPI Pills (4x1 Desktop / 2x2 Mobile)
          LayoutBuilder(
            builder: (context, constraints) {
              final cols = constraints.maxWidth >= 720 ? 4 : 2;
              final tileW = (constraints.maxWidth - (cols - 1) * 8) / cols;
              return Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  SizedBox(
                    width: tileW,
                    child: CinemaKpiPill(
                      label: context.tr('市值加权 ROIC', 'Weighted ROIC'),
                      value: '${roic.toStringAsFixed(1)}%',
                      subtext: context.tr(
                        '27 年分位 ${roicPctile.toStringAsFixed(0)}%',
                        '27Y pctile ${roicPctile.toStringAsFixed(0)}%',
                      ),
                      accent: CinemaColors.mintGlow,
                    ),
                  ),
                  SizedBox(
                    width: tileW,
                    child: CinemaKpiPill(
                      label: context.tr('加权 FCF Yield', 'Weighted FCF Yield'),
                      value: '${fcfYield.toStringAsFixed(2)}%',
                      subtext: context.tr(
                        'CapEx/OCF ${number(kpis['capexToOcfPct']).toStringAsFixed(1)}%',
                        'CapEx/OCF ${number(kpis['capexToOcfPct']).toStringAsFixed(1)}%',
                      ),
                      accent: CinemaColors.sky,
                    ),
                  ),
                  SizedBox(
                    width: tileW,
                    child: CinemaKpiPill(
                      label: context.tr('Cash ERP (对 10Y TIPS)', 'Cash ERP vs TIPS'),
                      value: '${cashErp >= 0 ? '+' : ''}${cashErp.toStringAsFixed(2)}%',
                      subtext: cashErp >= 1.0
                          ? context.tr('高于 V5 +1.00% 双门线', 'Above V5 +1.00% gate')
                          : context.tr('低于 V5 +1.00% 警戒线', 'Below V5 +1.00% gate'),
                      accent: cashErp >= 1.0 ? CinemaColors.mint : CinemaColors.coral,
                      warningBorder: cashErp < 1.0,
                      glossaryTerm: 'Cash ERP',
                      glossaryZh:
                          '自由现金流收益率减去 10 年期抗通胀国债实际利率（DFII10），衡量股票真实超额现金回报；低于 +1.00% 时 V5 引擎禁止新借杠杆。',
                      glossaryEn:
                          'Aggregate FCF Yield minus 10Y TIPS real yield (DFII10). Below +1.00%, V5 Lifecycle blocks new margin borrowing.',
                    ),
                  ),
                  SizedBox(
                    width: tileW,
                    child: CinemaKpiPill(
                      label: context.tr('TTM 净回购率（扣 SBC）', 'TTM Net Buyback ex-SBC'),
                      value: '${netBb >= 0 ? '+' : ''}${netBb.toStringAsFixed(2)}%',
                      subtext: belowFloor
                          ? context.tr('已跌穿 0.50% 压舱石警戒', 'Below 0.50% cash-floor alert')
                          : context.tr('高于 0.50% 压舱石安全线', 'Above 0.50% cash-floor line'),
                      accent: belowFloor ? CinemaColors.coral : CinemaColors.mintGlow,
                      warningBorder: belowFloor,
                      glossaryTerm: 'Net Buyback ex-SBC',
                      glossaryZh:
                          '股票回购净流出扣除员工股权激励（SBC）后的真实股东缩股率；历史上高于 0.50% 时未来 1 年正收益胜率达 87.5%。',
                      glossaryEn:
                          'Cash share repurchases net of stock-based compensation (SBC) as % of market cap; historically >0.50% delivered 87.5% 1Y win rate.',
                    ),
                  ),
                ],
              );
            },
          ),
          const SizedBox(height: 14),

          // In-Stage Strictly 2 Charts Side-by-Side (Desktop) / Stacked (Mobile)
          if (_perspective == 'quality')
            wide
                ? Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(child: _buildQualityChartCard(context, series)),
                      const SizedBox(width: 12),
                      Expanded(child: _buildErpChartCard(context, series)),
                    ],
                  )
                : Column(
                    children: [
                      _buildQualityChartCard(context, series),
                      const SizedBox(height: 12),
                      _buildErpChartCard(context, series),
                    ],
                  )
          else
            wide
                ? Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(child: _buildBuybackChartCard(context, series)),
                      const SizedBox(width: 12),
                      Expanded(child: _buildAttributionChartCard(context, attr)),
                    ],
                  )
                : Column(
                    children: [
                      _buildBuybackChartCard(context, series),
                      const SizedBox(height: 12),
                      _buildAttributionChartCard(context, attr),
                    ],
                  ),

          const SizedBox(height: 12),

          // Collapsed-by-Default Dual-Tab Drawer (11 Sectors | Top-10 Mega-Cap Divergence)
          Container(
            decoration: BoxDecoration(
              color: CinemaColors.glassSubtle,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: CinemaColors.border),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                InkWell(
                  key: const ValueKey('macro-drawer-toggle'),
                  borderRadius: BorderRadius.circular(12),
                  onTap: () => setState(() => _drawerOpen = !_drawerOpen),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                    child: Row(
                      children: [
                        const Icon(
                          Icons.layers_outlined,
                          size: 16,
                          color: CinemaColors.lilac,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            context.tr(
                              '展开深度拆解：11 大行业 ROIC×FCF 贡献 ｜ 权重巨头净回购撕裂榜',
                              'Expand Deep Breakdown: 11-Sector ROIC x FCF (+pp) | Top-10 Mega-Cap Buyback Divergence',
                            ),
                            style: const TextStyle(
                              color: CinemaColors.text,
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        Icon(
                          _drawerOpen
                              ? Icons.keyboard_arrow_up_rounded
                              : Icons.keyboard_arrow_down_rounded,
                          color: CinemaColors.muted,
                          size: 19,
                        ),
                      ],
                    ),
                  ),
                ),
                if (_drawerOpen) ...[
                  Padding(
                    padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Wrap(
                          spacing: 6,
                          children: [
                            _drawerTabChip(
                              'sectors',
                              context.tr('11 大行业贡献 (+pp)', '11 Sectors (+pp)'),
                            ),
                            _drawerTabChip(
                              'megacaps',
                              context.tr('权重巨头净回购撕裂榜', 'Top-10 Mega-Cap Buybacks'),
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        if (_drawerTab == 'sectors')
                          _buildSectorContribList(context, sectors)
                        else
                          _buildMegaCapDivergenceList(context, megacaps),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _scopeChip(String key, String label) {
    final active = _scope == key;
    return InkWell(
      key: ValueKey('macro-scope-$key'),
      borderRadius: BorderRadius.circular(999),
      onTap: () {
        setState(() => _scope = key);
        fireTelemetryEvent('macro_scope_switch', tab: 'radar', detail: key);
      },
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
        decoration: BoxDecoration(
          color: active
              ? CinemaColors.mint.withValues(alpha: 0.18)
              : CinemaColors.glassSubtle,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(
            color: active
                ? CinemaColors.mint.withValues(alpha: 0.55)
                : CinemaColors.border,
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            color: active ? CinemaColors.mintGlow : CinemaColors.muted,
            fontSize: 12,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
    );
  }

  Widget _viewTabBtn(String key, String label) {
    final active = _perspective == key;
    return InkWell(
      key: ValueKey('macro-view-$key'),
      borderRadius: BorderRadius.circular(8),
      onTap: () {
        setState(() => _perspective = key);
        fireTelemetryEvent('macro_view_toggle', tab: 'radar', detail: key);
      },
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
        decoration: BoxDecoration(
          color: active ? const Color(0xFF1A2637) : Colors.transparent,
          borderRadius: BorderRadius.circular(8),
        ),
        child: Text(
          label,
          style: TextStyle(
            color: active ? CinemaColors.text : CinemaColors.muted,
            fontSize: 11.5,
            fontWeight: active ? FontWeight.w700 : FontWeight.w500,
          ),
        ),
      ),
    );
  }

  Widget _drawerTabChip(String key, String label) {
    final active = _drawerTab == key;
    return InkWell(
      borderRadius: BorderRadius.circular(8),
      onTap: () => setState(() => _drawerTab = key),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: active
              ? CinemaColors.lilac.withValues(alpha: 0.18)
              : Colors.transparent,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color: active
                ? CinemaColors.lilac.withValues(alpha: 0.45)
                : CinemaColors.border,
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            color: active ? CinemaColors.lilac : CinemaColors.muted,
            fontSize: 11.5,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
    );
  }

  Widget _buildQualityChartCard(
    BuildContext context,
    List<Map<String, dynamic>> series,
  ) {
    final secondaryKey = _showFcfMargin ? 'fcfMarginPct' : 'capexToOcfPct';
    final secondaryColor = _showFcfMargin ? CinemaColors.sky : CinemaColors.amber;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: CinemaColors.glassSubtle,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: CinemaColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  _showFcfMargin
                      ? context.tr('A. 盈利质量 ROIC vs FCF 利润率', 'A. ROIC vs FCF Margin')
                      : context.tr('A. 盈利质量 ROIC vs CapEx/OCF 吞噬', 'A. ROIC vs CapEx / OCF'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: CinemaColors.text,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              InkWell(
                borderRadius: BorderRadius.circular(6),
                onTap: () => setState(() => _showFcfMargin = !_showFcfMargin),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.06),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    _showFcfMargin
                        ? context.tr('切 CapEx/OCF', 'Show CapEx/OCF')
                        : context.tr('切 FCF 利润率', 'Show FCF Margin'),
                    style: const TextStyle(
                      color: CinemaColors.muted,
                      fontSize: 10.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          SizedBox(
            height: 210,
            child: CustomPaint(
              painter: _DualSeriesCinemaPainter(
                series: series,
                keyA: 'weightedRoicPct',
                keyB: secondaryKey,
                colorA: CinemaColors.mintGlow,
                colorB: secondaryColor,
                labelA: 'ROIC',
                labelB: _showFcfMargin ? 'FCF Margin' : 'CapEx/OCF',
                suffix: '%',
              ),
              size: const Size(double.infinity, 210),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildErpChartCard(
    BuildContext context,
    List<Map<String, dynamic>> series,
  ) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: CinemaColors.glassSubtle,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: CinemaColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  context.tr(
                    'B. FCF Yield vs 10Y TIPS (Cash ERP 温度计)',
                    'B. FCF Yield vs 10Y TIPS (Cash ERP)',
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: CinemaColors.text,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              if (widget.onJumpToFireTab != null)
                InkWell(
                  borderRadius: BorderRadius.circular(6),
                  onTap: widget.onJumpToFireTab,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                    decoration: BoxDecoration(
                      color: CinemaColors.amber.withValues(alpha: 0.16),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      context.tr('去测 V5 仓位 →', 'V5 Planner →'),
                      style: const TextStyle(
                        color: CinemaColors.amber,
                        fontSize: 10.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 10),
          SizedBox(
            height: 210,
            child: CustomPaint(
              painter: _DualSeriesCinemaPainter(
                series: series,
                keyA: 'fcfYieldPct',
                keyB: 'dfii10Pct',
                colorA: CinemaColors.sky,
                colorB: CinemaColors.coral,
                labelA: 'FCF Yield',
                labelB: '10Y TIPS',
                suffix: '%',
                dashedB: true,
                refLineY: 1.0,
                refLineLabel: 'V5 +1.0% ERP',
                refLineColor: CinemaColors.amber,
                liveSpotB: nullableNumber(asMap(_data?['dfii10'])['valuePct']),
                liveSpotLabelB: context.tr('现货', 'Spot'),
              ),
              size: const Size(double.infinity, 210),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBuybackChartCard(
    BuildContext context,
    List<Map<String, dynamic>> series,
  ) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: CinemaColors.glassSubtle,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: CinemaColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            context.tr(
              'A. 27 年 PIT 真实净回购率（扣 SBC）vs 季度 CapEx 挤压',
              'A. 27Y PIT Net Buyback (ex-SBC) vs Quarterly CapEx',
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: CinemaColors.text,
              fontSize: 12.5,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 10),
          SizedBox(
            height: 210,
            child: CustomPaint(
              painter: _BuybackCapexCinemaPainter(series: series),
              size: const Size(double.infinity, 210),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildAttributionChartCard(
    BuildContext context,
    Map<String, dynamic> attr,
  ) {
    final total = number(attr['totalCagrPct']);
    final bars = <(String, double, Color)>[
      (context.tr('盈利增长 (EPS)', 'EPS Growth'), number(attr['epsGrowthPp']), CinemaColors.mintGlow),
      (context.tr('估值扩张 (PE)', 'Multiple (PE)'), number(attr['multipleExpansionPp']), CinemaColors.lilac),
      (context.tr('真实净缩股 (扣SBC)', 'Net Buyback'), number(attr['netShareShrinkPp']), CinemaColors.sky),
      (context.tr('股息贡献 (Div)', 'Dividends'), number(attr['dividendPp']), CinemaColors.amber),
    ];
    final maxMag = math.max(
      12.0,
      bars.map((e) => e.$2.abs()).fold<double>(0, math.max),
    );

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: CinemaColors.glassSubtle,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: CinemaColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 6,
            runSpacing: 6,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                context.tr(
                  'B. 指数上涨四因子拆解 (年化 ${total >= 0 ? '+' : ''}${total.toStringAsFixed(1)}%)',
                  'B. 4-Factor Return Attribution (${total >= 0 ? '+' : ''}${total.toStringAsFixed(1)}%/yr)',
                ),
                style: const TextStyle(
                  color: CinemaColors.text,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
              Wrap(
                spacing: 4,
                children: [
                  for (final w in const [
                    ('1Y', '1Y'),
                    ('3Y', '3Y'),
                    ('5Y', '5Y'),
                    ('long_cycle', '2010–25'),
                  ])
                    InkWell(
                      borderRadius: BorderRadius.circular(6),
                      onTap: () => setState(() => _attrWindow = w.$1),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                        decoration: BoxDecoration(
                          color: _attrWindow == w.$1
                              ? CinemaColors.sky.withValues(alpha: 0.22)
                              : Colors.white.withValues(alpha: 0.04),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          w.$2,
                          style: TextStyle(
                            color: _attrWindow == w.$1
                                ? CinemaColors.sky
                                : CinemaColors.muted,
                            fontSize: 10.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 16),
          ...bars.map((item) {
            final frac = (item.$2.abs() / maxMag).clamp(0.03, 1.0);
            final neg = item.$2 < 0;
            final c = neg ? CinemaColors.coral : item.$3;
            final sharePct = total.abs() > 0.5 ? (item.$2 / total * 100) : 0.0;
            return Padding(
              padding: const EdgeInsets.only(bottom: 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          item.$1,
                          style: const TextStyle(
                            color: CinemaColors.text,
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      Text(
                        '${item.$2 >= 0 ? '+' : ''}${item.$2.toStringAsFixed(2)} pp (${sharePct.toStringAsFixed(0)}%)',
                        style: TextStyle(
                          color: c,
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 5),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(5),
                    child: Container(
                      height: 10,
                      color: Colors.white.withValues(alpha: 0.05),
                      alignment: Alignment.centerLeft,
                      child: FractionallySizedBox(
                        widthFactor: frac,
                        child: Container(
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              colors: [c.withValues(alpha: 0.5), c],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            );
          }),
        ],
      ),
    );
  }

  Widget _buildSectorContribList(
    BuildContext context,
    List<Map<String, dynamic>> sectors,
  ) {
    final maxPp = sectors.isEmpty
        ? 10.0
        : math.max(1.0, number(sectors.first['roicContribPp']).abs());
    return Column(
      children: sectors.map((s) {
        final roicPp = number(s['roicContribPp']);
        final fcfPp = number(s['fcfContribPp']);
        final w = number(s['weightPct']);
        final frac = (roicPp.abs() / maxPp).clamp(0.04, 1.0);
        return Padding(
          padding: const EdgeInsets.only(bottom: 7),
          child: Row(
            children: [
              SizedBox(
                width: 96,
                child: Text(
                  context.tr(text(s['labelZh']), text(s['sector'])),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: CinemaColors.text,
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: Container(
                    height: 8,
                    color: Colors.white.withValues(alpha: 0.05),
                    alignment: Alignment.centerLeft,
                    child: FractionallySizedBox(
                      widthFactor: frac,
                      child: Container(color: CinemaColors.mint),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              SizedBox(
                width: 140,
                child: Text(
                  'ROIC +${roicPp.toStringAsFixed(1)}pp · FCF +${fcfPp.toStringAsFixed(2)}pp (${w.toStringAsFixed(0)}%)',
                  textAlign: TextAlign.right,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: CinemaColors.muted,
                    fontSize: 10.5,
                    fontFeatures: [FontFeature.tabularFigures()],
                  ),
                ),
              ),
            ],
          ),
        );
      }).toList(),
    );
  }

  Widget _buildMegaCapDivergenceList(
    BuildContext context,
    List<Map<String, dynamic>> megacaps,
  ) {
    final maxNet = megacaps.isEmpty
        ? 50.0
        : math.max(
            10.0,
            megacaps.map((m) => number(m['netBuybackB']).abs()).reduce(math.max),
          );
    return Column(
      children: megacaps.map((m) {
        final netB = number(m['netBuybackB']);
        final grossB = number(m['grossBuybackB']);
        final sbcB = number(m['sbcB']);
        final capexOcf = number(m['capexToOcfPct']);
        final color = netB >= 0 ? CinemaColors.mintGlow : CinemaColors.coral;
        final frac = (netB.abs() / maxNet).clamp(0.04, 1.0);
        final ticker = text(m['ticker']);
        return InkWell(
          borderRadius: BorderRadius.circular(6),
          onTap: ticker.isNotEmpty && widget.onOpenTicker != null
              ? () => widget.onOpenTicker!(ticker)
              : null,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Row(
              children: [
                SizedBox(
                  width: 54,
                  child: Text(
                    ticker,
                    style: const TextStyle(
                      color: CinemaColors.mintGlow,
                      fontSize: 12,
                      fontWeight: FontWeight.w800,
                      decoration: TextDecoration.underline,
                      decorationColor: Color(0x555CE0B5),
                    ),
                  ),
                ),
              Expanded(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: Container(
                    height: 8,
                    color: Colors.white.withValues(alpha: 0.05),
                    alignment: Alignment.centerLeft,
                    child: FractionallySizedBox(
                      widthFactor: frac,
                      child: Container(color: color),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              SizedBox(
                width: 175,
                child: Text(
                  '${netB >= 0 ? '+' : ''}\$${netB.toStringAsFixed(1)}B (${context.tr('毛', 'G')}\$${grossB.toStringAsFixed(0)}B / SBC \$${sbcB.toStringAsFixed(0)}B · CapEx ${capexOcf.toStringAsFixed(0)}%)',
                  textAlign: TextAlign.right,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: color,
                    fontSize: 10.5,
                    fontWeight: FontWeight.w600,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ),
            ],
          ),
        ),
        );
      }).toList(),
    );
  }
}

class _DualSeriesCinemaPainter extends CustomPainter {
  _DualSeriesCinemaPainter({
    required this.series,
    required this.keyA,
    required this.keyB,
    required this.colorA,
    required this.colorB,
    required this.labelA,
    required this.labelB,
    this.suffix = '%',
    this.dashedB = false,
    this.refLineY,
    this.refLineLabel,
    this.refLineColor,
    this.liveSpotB,
    this.liveSpotLabelB,
  });

  final List<Map<String, dynamic>> series;
  final String keyA;
  final String keyB;
  final Color colorA;
  final Color colorB;
  final String labelA;
  final String labelB;
  final String suffix;
  final bool dashedB;
  final double? refLineY;
  final String? refLineLabel;
  final Color? refLineColor;
  final double? liveSpotB;
  final String? liveSpotLabelB;

  @override
  void paint(Canvas canvas, Size size) {
    if (series.length < 2) return;
    const padL = 44.0;
    const padR = 16.0;
    const padT = 22.0;
    const padB = 24.0;
    final w = math.max(10.0, size.width - padL - padR);
    final h = math.max(10.0, size.height - padT - padB);

    final vals = <double>[];
    for (final row in series) {
      if (row[keyA] != null) vals.add(number(row[keyA]));
      if (row[keyB] != null) vals.add(number(row[keyB]));
    }
    if (refLineY != null) vals.add(refLineY!);
    if (liveSpotB != null) vals.add(liveSpotB!);
    if (vals.isEmpty) return;

    final scale = computeCinemaNiceScale(
      vals.reduce(math.min),
      vals.reduce(math.max),
      targetTicks: 5,
    );
    final span = math.max(1e-6, scale.max - scale.min);

    double yOf(double v) => padT + h - ((v - scale.min) / span) * h;
    double xOf(int idx) => padL + (idx / (series.length - 1)) * w;

    // Nice grid lines
    final gridPaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.06)
      ..strokeWidth = 0.8;
    for (final v in scale.ticks) {
      final y = yOf(v);
      if (y < padT - 2 || y > padT + h + 2) continue;
      canvas.drawLine(Offset(padL, y), Offset(padL + w, y), gridPaint);
      _drawText(
        canvas,
        '${v.toStringAsFixed(span > 15 ? 0 : 1)}$suffix',
        Offset(2, y - 6),
        CinemaColors.faint,
        10.0,
      );
    }

    // Reference threshold line with opaque pill callout
    if (refLineY != null && refLineColor != null) {
      final ry = yOf(refLineY!).clamp(padT, padT + h);
      paintCinemaGlowSeries(
        canvas,
        [Offset(padL, ry), Offset(padL + w, ry)],
        refLineColor!,
        strokeWidth: 1.1,
        dashed: true,
        terminalDot: false,
      );
      if (refLineLabel != null) {
        paintCinemaRefPill(
          canvas,
          refLineLabel!,
          Offset(padL + 6, math.max(padT + 2, ry - 18)),
          refLineColor!,
        );
      }
    }

    final ptsA = <Offset>[];
    final ptsB = <Offset>[];
    for (var i = 0; i < series.length; i++) {
      final row = series[i];
      if (row[keyA] != null) ptsA.add(Offset(xOf(i), yOf(number(row[keyA]))));
      if (row[keyB] != null) ptsB.add(Offset(xOf(i), yOf(number(row[keyB]))));
    }

    paintCinemaGlowSeries(
      canvas,
      ptsA,
      colorA,
      strokeWidth: 2.2,
      fillBottomY: padT + h,
      fillTopAlpha: 0.14,
    );
    paintCinemaGlowSeries(
      canvas,
      ptsB,
      colorB,
      strokeWidth: 1.9,
      dashed: dashedB,
    );

    // Optional live spot dot for Series B (e.g. live 10Y TIPS spot vs quarterly Q3 print)
    if (liveSpotB != null && ptsB.isNotEmpty) {
      final spotOffset = Offset(padL + w, yOf(liveSpotB!).clamp(padT, padT + h));
      canvas.drawCircle(
        spotOffset,
        5.5,
        Paint()..color = colorB.withValues(alpha: 0.25),
      );
      canvas.drawCircle(spotOffset, 3.0, Paint()..color = colorB);
    }

    // Legend strip top-left
    final lastA = series.last[keyA] != null ? number(series.last[keyA]).toStringAsFixed(1) : '--';
    final lastB = series.last[keyB] != null ? number(series.last[keyB]).toStringAsFixed(2) : '--';
    final spotSuffix = (liveSpotB != null && liveSpotLabelB != null)
        ? ' (${liveSpotLabelB!} ${liveSpotB!.toStringAsFixed(2)}$suffix)'
        : '';
    _drawText(canvas, '● $labelA $lastA$suffix', Offset(padL, 2), colorA, 10.5, bold: true);
    _drawText(canvas, '● $labelB $lastB$suffix$spotSuffix', Offset(padL + 114, 2), colorB, 10.5, bold: true);

    // 5 X-axis years
    final yearIdxs = <int>{
      0,
      (series.length * 0.25).floor(),
      (series.length * 0.5).floor(),
      (series.length * 0.75).floor(),
      series.length - 1,
    }.toList()
      ..sort();
    for (final idx in yearIdxs) {
      final yr = text(series[idx]['date']).split('-').first;
      final lx = (xOf(idx) - 12).clamp(padL, size.width - 30);
      _drawText(canvas, yr, Offset(lx, padT + h + 6), CinemaColors.faint, 10.0);
    }
  }

  @override
  bool shouldRepaint(covariant _DualSeriesCinemaPainter oldDelegate) => true;
}

class _BuybackCapexCinemaPainter extends CustomPainter {
  _BuybackCapexCinemaPainter({required this.series});
  final List<Map<String, dynamic>> series;

  @override
  void paint(Canvas canvas, Size size) {
    if (series.length < 2) return;
    const padL = 44.0;
    const padR = 14.0;
    const padT = 22.0;
    const padB = 24.0;
    final w = math.max(10.0, size.width - padL - padR);
    final h = math.max(10.0, size.height - padT - padB);

    final bbVals = series
        .where((r) => r['ttmNetBuybackPct'] != null)
        .map((r) => number(r['ttmNetBuybackPct']))
        .toList();
    if (bbVals.isEmpty) return;
    final scale = computeCinemaNiceScale(
      math.min(0.0, bbVals.reduce(math.min)),
      math.max(2.5, bbVals.reduce(math.max)),
      targetTicks: 5,
    );
    final span = math.max(1e-6, scale.max - scale.min);
    final maxCapex = math.max(
      10.0,
      series.map((r) => number(r['quarterlyCapexUsdB'])).reduce(math.max),
    );

    double yOf(double v) => padT + h - ((v - scale.min) / span) * h;
    double xOf(int idx) => padL + (idx / (series.length - 1)) * w;

    for (final v in scale.ticks) {
      final y = yOf(v);
      if (y < padT - 2 || y > padT + h + 2) continue;
      canvas.drawLine(
        Offset(padL, y),
        Offset(padL + w, y),
        Paint()
          ..color = Colors.white.withValues(alpha: 0.06)
          ..strokeWidth = 0.8,
      );
      _drawText(canvas, '${v.toStringAsFixed(1)}%', Offset(2, y - 6), CinemaColors.faint, 10.0);
    }

    // Background CapEx bars (amber translucent)
    final barW = math.max(1.5, w / series.length * 0.65);
    final barPaint = Paint()..color = CinemaColors.amber.withValues(alpha: 0.24);
    for (var i = 0; i < series.length; i++) {
      final capex = number(series[i]['quarterlyCapexUsdB']);
      if (capex <= 0) continue;
      final bh = (capex / maxCapex) * (h * 0.62);
      canvas.drawRect(
        Rect.fromLTWH(xOf(i) - barW / 2, padT + h - bh, barW, bh),
        barPaint,
      );
    }

    // 0.50% floor line with pill callout
    final floorY = yOf(0.50).clamp(padT, padT + h);
    paintCinemaGlowSeries(
      canvas,
      [Offset(padL, floorY), Offset(padL + w, floorY)],
      CinemaColors.coral,
      strokeWidth: 1.2,
      dashed: true,
      terminalDot: false,
    );
    paintCinemaRefPill(
      canvas,
      '0.50% Floor',
      Offset(padL + 6, math.max(padT + 2, floorY - 18)),
      CinemaColors.coral,
    );

    // Net buyback glow curve
    final pts = <Offset>[];
    for (var i = 0; i < series.length; i++) {
      if (series[i]['ttmNetBuybackPct'] != null) {
        pts.add(Offset(xOf(i), yOf(number(series[i]['ttmNetBuybackPct']))));
      }
    }
    paintCinemaGlowSeries(
      canvas,
      pts,
      CinemaColors.mintGlow,
      strokeWidth: 2.2,
      fillBottomY: padT + h,
      fillTopAlpha: 0.12,
    );

    final lastBb = number(series.last['ttmNetBuybackPct']).toStringAsFixed(2);
    final lastCap = number(series.last['quarterlyCapexUsdB']).toStringAsFixed(0);
    _drawText(canvas, '● Net Buyback $lastBb%', const Offset(padL, 2), CinemaColors.mintGlow, 10.5, bold: true);
    _drawText(canvas, '▮ Q-CapEx \$$lastCap B', const Offset(padL + 150, 2), CinemaColors.amber, 10.5, bold: true);

    final yearIdxs = <int>{
      0,
      (series.length * 0.25).floor(),
      (series.length * 0.5).floor(),
      (series.length * 0.75).floor(),
      series.length - 1,
    }.toList()
      ..sort();
    for (final idx in yearIdxs) {
      final yr = text(series[idx]['date']).split('-').first;
      final lx = (xOf(idx) - 12).clamp(padL, size.width - 30);
      _drawText(canvas, yr, Offset(lx, padT + h + 6), CinemaColors.faint, 10.0);
    }
  }

  @override
  bool shouldRepaint(covariant _BuybackCapexCinemaPainter oldDelegate) => true;
}

void _drawText(
  Canvas canvas,
  String textStr,
  Offset offset,
  Color color,
  double fontSize, {
  bool bold = false,
}) {
  final tp = TextPainter(
    text: TextSpan(
      text: textStr,
      style: TextStyle(
        color: color,
        fontSize: fontSize,
        fontWeight: bold ? FontWeight.w700 : FontWeight.w500,
        fontFeatures: const [FontFeature.tabularFigures()],
      ),
    ),
    textDirection: TextDirection.ltr,
  )..layout();
  tp.paint(canvas, offset);
}
