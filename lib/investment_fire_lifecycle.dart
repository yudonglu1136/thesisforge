part of 'main.dart';

/// Tab 2 · Retirement 45-Year Real-Index Survival & V5 Lifecycle Planner
/// (100% Free, Zero-Login Open Terminal; Logged-in users auto-save/restore cloud params).
class InvestmentFireLifecyclePage extends StatefulWidget {
  const InvestmentFireLifecyclePage({
    super.key,
    required this.api,
    required this.isAuthenticated,
    required this.onRequestLogin,
  });

  final ApiClient api;
  final bool isAuthenticated;
  final VoidCallback onRequestLogin;

  @override
  State<InvestmentFireLifecyclePage> createState() =>
      _InvestmentFireLifecyclePageState();
}

class _InvestmentFireLifecyclePageState
    extends State<InvestmentFireLifecyclePage> {
  final GlobalKey _shareCardKey = GlobalKey();

  Map<String, dynamic>? _fireData;
  bool _loadingFire = true;

  // Interactive FIRE parameters (stored in USD; rendered cleanly in USD or ¥)
  double _capitalUsd = 1_491_780; // approx ¥1,000万 baseline
  double _annualSpendUsd = 60_000; // approx ¥40万/yr
  String _taxMode = 'wht10'; // 'wht10' | 'wht30' | 'ucits'
  bool _guardrailsOn = true;
  String _selectedNightmare = 'dotcom_2000';

  // Interactive V5 Lifecycle parameters
  double _age = 37;
  double _retireAge = 52;
  double _equityUsd = 300_000;
  double _ctaUsd = 40_000;
  double _debtUsd = 30_000;
  double _annualSavingsUsd = 60_000;
  double _depositUsd = 5_000;
  Map<String, dynamic>? _v5Result;
  bool _evaluatingV5 = false;
  bool _savingCloud = false;
  bool _exportingPng = false;
  String? _cloudNotice;

  @override
  void initState() {
    super.initState();
    _loadFireMatrix();
    if (widget.isAuthenticated) {
      _loadSavedCloudProfile();
    } else {
      _evaluateV5();
    }
    fireTelemetryEvent('page_view', tab: 'fire');
  }

  @override
  void didUpdateWidget(covariant InvestmentFireLifecyclePage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!oldWidget.isAuthenticated && widget.isAuthenticated) {
      _loadSavedCloudProfile();
    }
  }

  Future<void> _loadFireMatrix() async {
    try {
      final res = await widget.api.getJson('/api/public/fire-matrix');
      if (!mounted) return;
      setState(() {
        _fireData = res;
        _loadingFire = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _loadingFire = false);
    }
  }

  Future<void> _loadSavedCloudProfile() async {
    try {
      final res = await widget.api.getJson('/api/user/saved-fire-profile');
      final p = asMap(res['profile']);
      if (mounted && res['configured'] == true && p.isNotEmpty) {
        setState(() {
          if (p['capitalUsd'] is num) _capitalUsd = (p['capitalUsd'] as num).toDouble();
          if (p['annualSpendUsd'] is num) _annualSpendUsd = (p['annualSpendUsd'] as num).toDouble();
          if (p['taxMode'] is String) _taxMode = p['taxMode'] as String;
          if (p['guardrailsOn'] is bool) _guardrailsOn = p['guardrailsOn'] as bool;
          if (p['age'] is num) _age = (p['age'] as num).toDouble();
          if (p['retireAge'] is num) _retireAge = (p['retireAge'] as num).toDouble();
          if (p['equityUsd'] is num) _equityUsd = (p['equityUsd'] as num).toDouble();
          if (p['ctaUsd'] is num) _ctaUsd = (p['ctaUsd'] as num).toDouble();
          if (p['debtUsd'] is num) _debtUsd = (p['debtUsd'] as num).toDouble();
          if (p['annualSavingsUsd'] is num) _annualSavingsUsd = (p['annualSavingsUsd'] as num).toDouble();
          if (p['depositUsd'] is num) _depositUsd = (p['depositUsd'] as num).toDouble();
        });
      }
    } catch (_) {}
    unawaited(_evaluateV5());
  }

  Future<void> _saveCloudProfile() async {
    if (!widget.isAuthenticated) {
      widget.onRequestLogin();
      return;
    }
    setState(() {
      _savingCloud = true;
      _cloudNotice = null;
    });
    try {
      await widget.api.putJson('/api/user/saved-fire-profile', {
        'capitalUsd': _capitalUsd,
        'annualSpendUsd': _annualSpendUsd,
        'taxMode': _taxMode,
        'guardrailsOn': _guardrailsOn,
        'age': _age,
        'retireAge': _retireAge,
        'equityUsd': _equityUsd,
        'ctaUsd': _ctaUsd,
        'debtUsd': _debtUsd,
        'annualSavingsUsd': _annualSavingsUsd,
        'depositUsd': _depositUsd,
      });
      if (!mounted) return;
      setState(() {
        _savingCloud = false;
        _cloudNotice = context.tr('个人压测参数已云端保存', 'Profile saved to cloud');
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _savingCloud = false;
        _cloudNotice = context.tr('云端保存失败，请重试', 'Could not save profile');
      });
    }
  }

  Future<void> _evaluateV5() async {
    setState(() => _evaluatingV5 = true);
    try {
      final res = await widget.api.postJson('/api/public/lifecycle-evaluate', {
        'age': _age.round(),
        'targetRetireAge': math.max(_age.round() + 1, _retireAge.round()),
        'equityUsd': _equityUsd,
        'ctaUsd': _ctaUsd,
        'offBrokerDebtUsd': _debtUsd,
        'annualSavingsUsd': _annualSavingsUsd,
        'depositAmount': _depositUsd,
        'depositCurrency': 'USD',
      });
      if (!mounted) return;
      setState(() {
        _v5Result = res;
        _evaluatingV5 = false;
      });
      fireTelemetryEvent('lifecycle_calc', tab: 'fire');
    } catch (_) {
      if (!mounted) return;
      setState(() => _evaluatingV5 = false);
    }
  }

  double _interpolateHeatmap(
    List<List<double>> matrix,
    List<double> colsUsd,
    List<double> rowsSpendUsd,
  ) {
    if (matrix.isEmpty || colsUsd.isEmpty || rowsSpendUsd.isEmpty) return 0;
    // Clamp into grid and bilinearly interpolate
    final cVal = _capitalUsd.clamp(colsUsd.first, colsUsd.last);
    final rVal = _annualSpendUsd.clamp(rowsSpendUsd.first, rowsSpendUsd.last);
    var c0 = 0;
    for (var i = 0; i < colsUsd.length - 1; i++) {
      if (cVal >= colsUsd[i]) c0 = i;
    }
    final c1 = math.min(colsUsd.length - 1, c0 + 1);
    final tx = colsUsd[c1] == colsUsd[c0]
        ? 0.0
        : (cVal - colsUsd[c0]) / (colsUsd[c1] - colsUsd[c0]);

    var r0 = 0;
    for (var i = 0; i < rowsSpendUsd.length - 1; i++) {
      if (rVal >= rowsSpendUsd[i]) r0 = i;
    }
    final r1 = math.min(rowsSpendUsd.length - 1, r0 + 1);
    final ty = rowsSpendUsd[r1] == rowsSpendUsd[r0]
        ? 0.0
        : (rVal - rowsSpendUsd[r0]) / (rowsSpendUsd[r1] - rowsSpendUsd[r0]);

    final v00 = matrix[r0][c0];
    final v10 = matrix[r0][c1];
    final v01 = matrix[r1][c0];
    final v11 = matrix[r1][c1];
    final top = v00 + (v10 - v00) * tx;
    final bot = v01 + (v11 - v01) * tx;
    return (top + (bot - top) * ty).clamp(0.0, 100.0);
  }

  @override
  Widget build(BuildContext context) {
    final currency = context.displayCurrency;
    final usdcny = context.fxUsdCny;
    final wide = MediaQuery.sizeOf(context).width >= 960;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Module A: 45-Year Real-Index FIRE Survival Heatmap + Nightmares
        _buildFireModule(context, currency, usdcny, wide),
        const SizedBox(height: 18),
        // Module B: V5 Lifecycle Risk-Transfer x 3%/mo CTA Valve Deposit Planner
        _buildV5LifecycleModule(context, currency, usdcny, wide),
        const SizedBox(height: 18),
        CinemaExecutionToolbox(
          isAuthenticated: widget.isAuthenticated,
          onOpenPortfolioOrLogin: widget.onRequestLogin,
        ),
      ],
    );
  }

  Widget _buildFireModule(
    BuildContext context,
    AppCurrency currency,
    double usdcny,
    bool wide,
  ) {
    if (_loadingFire || _fireData == null) {
      return CinemaGlassCard(
        child: SizedBox(
          height: 220,
          child: Center(
            child: Text(
              context.tr(
                '正在载入 50 年全实盘指数 10,000 次 45 年退休压测矩阵…',
                'Loading 50Y real-index 10,000-path 45Y FIRE survival matrix…',
              ),
              style: const TextStyle(color: CinemaColors.muted, fontSize: 12.5),
            ),
          ),
        ),
      );
    }

    List<dynamic> rawList(dynamic v) => v is List ? v : const [];

    final hm = asMap(_fireData!['heatmap_5x4']);
    final colsUsd = rawList(hm['nw_usd_m'])
        .map((e) => number(e) * 1e6)
        .toList();
    final rowsSpendUsd = rawList(hm['spend_usd_k'])
        .map((e) => number(e) * 1e3)
        .toList();

    List<List<double>> parseMatrix(String key) => rawList(hm[key])
        .map((row) => rawList(row).map(number).toList())
        .toList();

    final schdMatrix = _taxMode == 'wht30'
        ? parseMatrix('schd_wht30_cons')
        : parseMatrix('schd_cons');
    final shieldMatrix = _guardrailsOn
        ? parseMatrix('m4_cons')
        : parseMatrix('m3_cons');

    final swrPct = (_annualSpendUsd / math.max(1, _capitalUsd)) * 100.0;
    final schdLiveSurvival = _interpolateHeatmap(schdMatrix, colsUsd, rowsSpendUsd);
    final shieldBase = _interpolateHeatmap(shieldMatrix, colsUsd, rowsSpendUsd);
    final shieldLiveSurvival = _taxMode == 'ucits'
        ? (shieldBase + 0.8).clamp(0.0, 100.0)
        : shieldBase;
    final advantagePp = shieldLiveSurvival - schdLiveSurvival;

    final nightmares = asMap(_fireData!['nightmares']);
    final nightmareData = asMap(nightmares[_selectedNightmare]);

    return RepaintBoundary(
      key: _shareCardKey,
      child: CinemaGlassCard(
        key: const ValueKey('fire-45y-module'),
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
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      context.tr(
                        '模块 A · 45 年极端危机退休存活热力矩阵（10,000 次保守实盘压测）',
                        'Module A · 45-Year Extreme Crisis FIRE Survival Heatmap (10,000 Paths)',
                      ),
                      style: const TextStyle(
                        color: CinemaColors.text,
                        fontSize: 15.5,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      context.tr(
                        '1976–2026 真实指数 18M 块状自助采样 · 扣除高估偏置（QQQ -2.5%/yr、SCHD/SPY -1.0%/yr）',
                        '1976-2026 real-index 18M block bootstrap · conservative haircut (QQQ -2.5%/yr, SCHD/SPY -1.0%/yr)',
                      ),
                      style: const TextStyle(
                        color: CinemaColors.faint,
                        fontSize: 11.5,
                      ),
                    ),
                  ],
                ),
                Wrap(
                  spacing: 8,
                  children: [
                    FilledButton.tonalIcon(
                      key: const ValueKey('fire-export-share-card'),
                      style: FilledButton.styleFrom(
                        backgroundColor: CinemaColors.sky.withValues(alpha: 0.16),
                        foregroundColor: CinemaColors.sky,
                      ),
                      onPressed: _exportingPng
                          ? null
                          : () async {
                              setState(() => _exportingPng = true);
                              final ok = await exportCinemaWidgetToPng(
                                _shareCardKey,
                                'thesisforge-fire-45y-survival.png',
                              );
                              fireTelemetryEvent('share_card_export', tab: 'fire');
                              if (!context.mounted) return;
                              setState(() => _exportingPng = false);
                              ScaffoldMessenger.maybeOf(context)?.showSnackBar(
                                SnackBar(
                                  content: Text(
                                    ok
                                        ? context.tr('已导出 Cinema KV 分享图 PNG', 'Exported Cinema KV PNG share card')
                                        : context.tr('当前环境不支持直接下载图片', 'PNG export requires web browser'),
                                  ),
                                ),
                              );
                            },
                      icon: const Icon(Icons.download_rounded, size: 16),
                      label: Text(
                        context.tr('一键导出分享图', 'Export Share PNG'),
                        style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                      ),
                    ),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 14),

            // Interactive Sliders + Tax & Guardrail Controls
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: CinemaColors.glassSubtle,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: CinemaColors.border),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (wide)
                    Row(
                      children: [
                        Expanded(child: _capitalSlider(context, currency, usdcny)),
                        const SizedBox(width: 18),
                        Expanded(child: _spendSlider(context, currency, usdcny)),
                      ],
                    )
                  else ...[
                    _capitalSlider(context, currency, usdcny),
                    const SizedBox(height: 8),
                    _spendSlider(context, currency, usdcny),
                  ],
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 10,
                    runSpacing: 8,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    alignment: WrapAlignment.spaceBetween,
                    children: [
                      Wrap(
                        spacing: 6,
                        children: [
                          _taxChip('wht10', context.tr('10% 协定税', '10% Treaty WHT')),
                          _taxChip('wht30', context.tr('30% 预扣税', '30% US WHT')),
                          _taxChip('ucits', context.tr('爱尔兰 UCITS', 'Irish UCITS')),
                        ],
                      ),
                      ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 420),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Switch.adaptive(
                              value: _guardrailsOn,
                              activeThumbColor: CinemaColors.mintGlow,
                              onChanged: (v) {
                                setState(() => _guardrailsOn = v);
                                fireTelemetryEvent('fire_simulate', tab: 'fire', detail: 'guardrail_$v');
                              },
                            ),
                            Flexible(
                              child: Text(
                                context.tr('启用 Guyton-Klinger 弹性护栏 (-20% 熊市减支)', 'Enable Guyton-Klinger Guardrails (-20% bear trim)'),
                                style: const TextStyle(
                                  color: CinemaColors.text,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),

            // 4 Instant Live Interpolated KPIs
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
                        label: context.tr('初始提取率 (SWR)', 'Initial Withdrawal Rate'),
                        value: '${swrPct.toStringAsFixed(2)}%',
                        subtext: '${formatCinemaMoney(_annualSpendUsd, currency, usdcny: usdcny, compact: true)} / ${context.tr('年', 'yr')}',
                        accent: swrPct <= 4.2 ? CinemaColors.mint : CinemaColors.amber,
                      ),
                    ),
                    SizedBox(
                      width: tileW,
                      child: CinemaKpiPill(
                        label: context.tr('S4 双频盾 45 年存活率', 'S4 Dual-Shield 45Y Survival'),
                        value: '${shieldLiveSurvival.toStringAsFixed(1)}%',
                        subtext: _guardrailsOn
                            ? context.tr('67.5% QQQ + 20% CTA + 12.5% TIPS + 护栏', 'QQQ/CTA/TIPS + Guardrails')
                            : context.tr('67.5% QQQ + 20% CTA + 12.5% TIPS', 'QQQ/CTA/TIPS fixed spend'),
                        accent: shieldLiveSurvival >= 85 ? CinemaColors.mintGlow : CinemaColors.amber,
                      ),
                    ),
                    SizedBox(
                      width: tileW,
                      child: CinemaKpiPill(
                        label: context.tr('高息红利 SCHD 存活率', 'Dividend SCHD 45Y Survival'),
                        value: '${schdLiveSurvival.toStringAsFixed(1)}%',
                        subtext: _taxMode == 'wht30'
                            ? context.tr('按 30% 股息预扣税折算', '30% dividend withholding')
                            : context.tr('按 10% 协定税率折算', '10% treaty withholding'),
                        accent: schdLiveSurvival >= 80 ? CinemaColors.sky : CinemaColors.coral,
                      ),
                    ),
                    SizedBox(
                      width: tileW,
                      child: CinemaKpiPill(
                        label: context.tr('双频盾结构胜率差', 'Dual-Shield Edge'),
                        value: '${advantagePp >= 0 ? '+' : ''}${advantagePp.toStringAsFixed(1)} pp',
                        subtext: context.tr('45 年真实通胀复利差', '45Y real survival delta'),
                        accent: advantagePp >= 0 ? CinemaColors.mintGlow : CinemaColors.coral,
                      ),
                    ),
                  ],
                );
              },
            ),
            const SizedBox(height: 14),

            // Dual 5x4 Heatmaps Side-by-Side (Desktop) / Stacked (Mobile)
            if (wide)
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: _buildHeatmapGrid(
                      context,
                      title: context.tr(
                        '左镜 · 高息红利 SCHD (${_taxMode == 'wht30' ? '30% 税' : '10% 税'})',
                        'Left · Dividend SCHD (${_taxMode == 'wht30' ? '30% WHT' : '10% WHT'})',
                      ),
                      matrix: schdMatrix,
                      colsUsd: colsUsd,
                      rowsSpendUsd: rowsSpendUsd,
                      currency: currency,
                      usdcny: usdcny,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: _buildHeatmapGrid(
                      context,
                      title: context.tr(
                        '右镜 · S4 双频盾${_guardrailsOn ? ' + 弹性护栏' : ''}',
                        'Right · S4 Dual-Shield${_guardrailsOn ? ' + Guardrails' : ''}',
                      ),
                      matrix: shieldMatrix,
                      colsUsd: colsUsd,
                      rowsSpendUsd: rowsSpendUsd,
                      currency: currency,
                      usdcny: usdcny,
                    ),
                  ),
                ],
              )
            else ...[
              _buildHeatmapGrid(
                context,
                title: context.tr('S4 双频盾${_guardrailsOn ? ' + 弹性护栏' : ''}', 'S4 Dual-Shield${_guardrailsOn ? ' + Guardrails' : ''}'),
                matrix: shieldMatrix,
                colsUsd: colsUsd,
                rowsSpendUsd: rowsSpendUsd,
                currency: currency,
                usdcny: usdcny,
              ),
              const SizedBox(height: 12),
              _buildHeatmapGrid(
                context,
                title: context.tr('对照 · 高息红利 SCHD', 'Comparison · Dividend SCHD'),
                matrix: schdMatrix,
                colsUsd: colsUsd,
                rowsSpendUsd: rowsSpendUsd,
                currency: currency,
                usdcny: usdcny,
              ),
            ],
            const SizedBox(height: 14),

            // 4 Historical Nightmares Real Trajectory Comparison
            Container(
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
                    spacing: 8,
                    runSpacing: 8,
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(
                        context.tr(
                          '4 场历史极端噩梦真实购买力轨迹（¥1,000 万退休首日撞车测试）',
                          '4 Historical Crisis Nightmare Trajectories (Real Purchasing Power)',
                        ),
                        style: const TextStyle(
                          color: CinemaColors.text,
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      Wrap(
                        spacing: 6,
                        children: [
                          for (final ep in const [
                            ('stag_1976', '1976 滞胀', '1976 Stagflation'),
                            ('dotcom_2000', '2000 科网', '2000 Dot-Com'),
                            ('gfc_2007', '2007 雷曼', '2007 GFC'),
                            ('infl_2022', '2022 双杀', '2022 Dual-Kill'),
                          ])
                            InkWell(
                              borderRadius: BorderRadius.circular(8),
                              onTap: () => setState(() => _selectedNightmare = ep.$1),
                              child: Container(
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                decoration: BoxDecoration(
                                  color: _selectedNightmare == ep.$1
                                      ? CinemaColors.mint.withValues(alpha: 0.2)
                                      : Colors.white.withValues(alpha: 0.04),
                                  borderRadius: BorderRadius.circular(8),
                                  border: Border.all(
                                    color: _selectedNightmare == ep.$1
                                        ? CinemaColors.mint.withValues(alpha: 0.5)
                                        : CinemaColors.border,
                                  ),
                                ),
                                child: Text(
                                  context.tr(ep.$2, ep.$3),
                                  style: TextStyle(
                                    color: _selectedNightmare == ep.$1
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
                    ],
                  ),
                  const SizedBox(height: 10),
                  SizedBox(
                    height: 190,
                    child: CustomPaint(
                      painter: _FireNightmarePainter(nightmare: nightmareData),
                      size: const Size(double.infinity, 190),
                    ),
                  ),
                  const SizedBox(height: 4),
                  Align(
                    alignment: Alignment.centerRight,
                    child: Text(
                      context.tr(
                        'thesisforge.tech · 50 年全实盘 FIRE 压测引擎',
                        'thesisforge.tech · 50Y Real-Index FIRE Engine',
                      ),
                      style: const TextStyle(color: CinemaColors.faint, fontSize: 10),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _capitalSlider(BuildContext context, AppCurrency currency, double usdcny) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              context.tr('退休初始本金', 'Initial Retirement Capital'),
              style: const TextStyle(color: CinemaColors.muted, fontSize: 12),
            ),
            Text(
              formatCinemaMoney(_capitalUsd, currency, usdcny: usdcny, compact: true),
              style: const TextStyle(
                color: CinemaColors.mintGlow,
                fontSize: 14,
                fontWeight: FontWeight.w800,
                fontFeatures: [FontFeature.tabularFigures()],
              ),
            ),
          ],
        ),
        Slider(
          value: _capitalUsd.clamp(500_000, 4_000_000),
          min: 500_000,
          max: 4_000_000,
          divisions: 70,
          activeColor: CinemaColors.mintGlow,
          onChanged: (v) => setState(() => _capitalUsd = v),
          onChangeEnd: (_) => fireTelemetryEvent('fire_simulate', tab: 'fire', detail: 'capital'),
        ),
      ],
    );
  }

  Widget _spendSlider(BuildContext context, AppCurrency currency, double usdcny) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              context.tr('首年通胀支出（含教育/生活）', 'Annual Inflation-Adjusted Spend'),
              style: const TextStyle(color: CinemaColors.muted, fontSize: 12),
            ),
            Text(
              formatCinemaMoney(_annualSpendUsd, currency, usdcny: usdcny, compact: true),
              style: const TextStyle(
                color: CinemaColors.amber,
                fontSize: 14,
                fontWeight: FontWeight.w800,
                fontFeatures: [FontFeature.tabularFigures()],
              ),
            ),
          ],
        ),
        Slider(
          value: _annualSpendUsd.clamp(30_000, 150_000),
          min: 30_000,
          max: 150_000,
          divisions: 48,
          activeColor: CinemaColors.amber,
          onChanged: (v) => setState(() => _annualSpendUsd = v),
          onChangeEnd: (_) => fireTelemetryEvent('fire_simulate', tab: 'fire', detail: 'spend'),
        ),
      ],
    );
  }

  Widget _taxChip(String key, String label) {
    final active = _taxMode == key;
    return InkWell(
      borderRadius: BorderRadius.circular(999),
      onTap: () {
        setState(() => _taxMode = key);
        fireTelemetryEvent('fire_simulate', tab: 'fire', detail: key);
      },
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: active
              ? CinemaColors.sky.withValues(alpha: 0.2)
              : Colors.white.withValues(alpha: 0.04),
          borderRadius: BorderRadius.circular(999),
          border: Border.all(
            color: active
                ? CinemaColors.sky.withValues(alpha: 0.55)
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

  Widget _buildHeatmapGrid(
    BuildContext context, {
    required String title,
    required List<List<double>> matrix,
    required List<double> colsUsd,
    required List<double> rowsSpendUsd,
    required AppCurrency currency,
    required double usdcny,
  }) {
    Color cellColor(double pct) {
      if (pct >= 90) return CinemaColors.mintGlow.withValues(alpha: 0.26);
      if (pct >= 75) return CinemaColors.mint.withValues(alpha: 0.18);
      if (pct >= 55) return CinemaColors.amber.withValues(alpha: 0.20);
      return CinemaColors.coral.withValues(alpha: 0.26);
    }

    Color cellText(double pct) {
      if (pct >= 90) return CinemaColors.mintGlow;
      if (pct >= 75) return CinemaColors.text;
      if (pct >= 55) return CinemaColors.amber;
      return CinemaColors.coral;
    }

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: CinemaColors.glassSubtle,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: CinemaColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: const TextStyle(
              color: CinemaColors.text,
              fontSize: 12.5,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              SizedBox(
                width: 62,
                child: Text(
                  context.tr('年花 \\ 本金', 'Spend \\ Cap'),
                  style: const TextStyle(color: CinemaColors.faint, fontSize: 10),
                ),
              ),
              ...colsUsd.map(
                (c) => Expanded(
                  child: Text(
                    formatCinemaMoney(c, currency, usdcny: usdcny, compact: true),
                    textAlign: TextAlign.center,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: CinemaColors.muted,
                      fontSize: 10.5,
                      fontWeight: FontWeight.w700,
                      fontFeatures: [FontFeature.tabularFigures()],
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          for (var r = 0; r < matrix.length && r < rowsSpendUsd.length; r++)
            Padding(
              padding: const EdgeInsets.only(bottom: 5),
              child: Row(
                children: [
                  SizedBox(
                    width: 62,
                    child: Text(
                      formatCinemaMoney(rowsSpendUsd[r], currency, usdcny: usdcny, compact: true),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: CinemaColors.muted,
                        fontSize: 10.5,
                        fontWeight: FontWeight.w700,
                        fontFeatures: [FontFeature.tabularFigures()],
                      ),
                    ),
                  ),
                  for (var c = 0; c < matrix[r].length; c++)
                    Expanded(
                      child: Container(
                        margin: const EdgeInsets.symmetric(horizontal: 2),
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        decoration: BoxDecoration(
                          color: cellColor(matrix[r][c]),
                          borderRadius: BorderRadius.circular(7),
                        ),
                        child: Text(
                          '${matrix[r][c].toStringAsFixed(0)}%',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: cellText(matrix[r][c]),
                            fontSize: 11.5,
                            fontWeight: FontWeight.w800,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildV5LifecycleModule(
    BuildContext context,
    AppCurrency currency,
    double usdcny,
    bool wide,
  ) {
    final gates = asMap(_v5Result?['gates']);
    final plan = asMap(_v5Result?['plan']);
    final alloc = asMap(plan['allocations']);
    final bs = asMap(_v5Result?['balanceSheet']);
    final post = asMap(plan['postDeposit']);

    final phaseCode = text(gates['phaseCode'], 'PHASE_1_ACCUMULATION');
    final phaseColor = phaseCode == 'PHASE_3_HARVEST'
        ? CinemaColors.mintGlow
        : phaseCode == 'PHASE_2_MATURITY'
            ? CinemaColors.amber
            : CinemaColors.sky;

    return CinemaGlassCard(
      key: const ValueKey('v5-lifecycle-module'),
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
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    context.tr(
                      '模块 B · V5 生命周期风险转移 × 3%/月 CTA 极端估值阀门入金器',
                      'Module B · V5 Lifecycle Risk-Transfer x 3%/mo CTA Valve Deposit Planner',
                    ),
                    style: const TextStyle(
                      color: CinemaColors.text,
                      fontSize: 15.5,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    context.tr(
                      'Phase 1 安全帽 1.5x 与双门借贷 · Phase 2 锁债与 CAPE≥32 换 CTA · Phase 3 S9 慢熊三枪收割',
                      'Phase 1 1.5x vol cap & dual-gate · Phase 2 debt-lock & CAPE>=32 CTA valve · Phase 3 S9 180D 3-shot harvest',
                    ),
                    style: const TextStyle(color: CinemaColors.faint, fontSize: 11.5),
                  ),
                ],
              ),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (_cloudNotice != null) ...[
                    Text(
                      _cloudNotice!,
                      style: const TextStyle(color: CinemaColors.mintGlow, fontSize: 11.5),
                    ),
                    const SizedBox(width: 8),
                  ],
                  FilledButton.tonalIcon(
                    onPressed: _savingCloud ? null : _saveCloudProfile,
                    style: FilledButton.styleFrom(
                      backgroundColor: CinemaColors.mint.withValues(alpha: 0.16),
                      foregroundColor: CinemaColors.mintGlow,
                    ),
                    icon: Icon(
                      widget.isAuthenticated ? Icons.cloud_done_outlined : Icons.login_rounded,
                      size: 16,
                    ),
                    label: Text(
                      widget.isAuthenticated
                          ? context.tr('记住我的家庭参数', 'Save My Profile')
                          : context.tr('登录后云端记住参数', 'Sign In to Save'),
                      style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                    ),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 14),

          // Input sliders (2-column on desktop, stacked on mobile)
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: CinemaColors.glassSubtle,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: CinemaColors.border),
            ),
            child: LayoutBuilder(
              builder: (context, constraints) {
                final cols = constraints.maxWidth >= 700 ? 3 : 1;
                final itemW = (constraints.maxWidth - (cols - 1) * 14) / cols;
                return Wrap(
                  spacing: 14,
                  runSpacing: 6,
                  children: [
                    SizedBox(
                      width: itemW,
                      child: _v5Slider(
                        context.tr('当前年龄 / 计划退休', 'Age / Target Retire'),
                        '${_age.round()} → ${_retireAge.round()}${context.tr('岁', 'y')}',
                        _age,
                        22,
                        65,
                        (v) => setState(() {
                          _age = v;
                          if (_retireAge <= _age) _retireAge = _age + 5;
                        }),
                      ),
                    ),
                    SizedBox(
                      width: itemW,
                      child: _v5Slider(
                        context.tr('当前核心权益仓位', 'Current Equity Book'),
                        formatCinemaMoney(_equityUsd, currency, usdcny: usdcny, compact: true),
                        _equityUsd,
                        20_000,
                        2_500_000,
                        (v) => setState(() => _equityUsd = v),
                      ),
                    ),
                    SizedBox(
                      width: itemW,
                      child: _v5Slider(
                        context.tr('当前 CTA 仓位', 'Current CTA Book'),
                        formatCinemaMoney(_ctaUsd, currency, usdcny: usdcny, compact: true),
                        _ctaUsd,
                        0,
                        800_000,
                        (v) => setState(() => _ctaUsd = v),
                      ),
                    ),
                    SizedBox(
                      width: itemW,
                      child: _v5Slider(
                        context.tr('总负债（融资 + 场外低息债）', 'Total Debt (Margin + Off-Broker)'),
                        formatCinemaMoney(_debtUsd, currency, usdcny: usdcny, compact: true),
                        _debtUsd,
                        0,
                        600_000,
                        (v) => setState(() => _debtUsd = v),
                      ),
                    ),
                    SizedBox(
                      width: itemW,
                      child: _v5Slider(
                        context.tr('年化新增储蓄能力', 'Annual New Savings'),
                        formatCinemaMoney(_annualSavingsUsd, currency, usdcny: usdcny, compact: true),
                        _annualSavingsUsd,
                        5_000,
                        300_000,
                        (v) => setState(() => _annualSavingsUsd = v),
                      ),
                    ),
                    SizedBox(
                      width: itemW,
                      child: _v5Slider(
                        context.tr('本次新入金金额', 'New Deposit Amount'),
                        formatCinemaMoney(_depositUsd, currency, usdcny: usdcny, compact: true),
                        _depositUsd,
                        500,
                        100_000,
                        (v) => setState(() => _depositUsd = v),
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
          const SizedBox(height: 14),

          if (_v5Result != null) ...[
            // Live Verdict & Gates
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: phaseColor.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: phaseColor.withValues(alpha: 0.35)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      CinemaStatusBeacon(
                        label: context.tr(
                          text(gates['phaseLabelZh']),
                          text(gates['phaseLabelEn']),
                        ),
                        color: phaseColor,
                      ),
                      _gateChip(
                        context.tr(
                          '有效杠杆上限 ${number(gates['effectiveLevCap']).toStringAsFixed(2)}x',
                          'Eff Cap ${number(gates['effectiveLevCap']).toStringAsFixed(2)}x',
                        ),
                        CinemaColors.sky,
                      ),
                      _gateChip(
                        gates['dualGateOk'] == true
                            ? context.tr('借贷双门绿灯', 'Dual-Gate Open')
                            : context.tr('借贷双门关闭', 'Dual-Gate Locked'),
                        gates['dualGateOk'] == true ? CinemaColors.mint : CinemaColors.amber,
                      ),
                      _gateChip(
                        gates['extremeValveActive'] == true
                            ? context.tr('3%/月 CTA 阀门已开', '3%/mo CTA Valve ON')
                            : context.tr('3%/月阀门待机', '3%/mo Valve Standby'),
                        gates['extremeValveActive'] == true ? CinemaColors.amber : CinemaColors.muted,
                      ),
                      _gateChip(
                        gates['tipsNegativeCarry'] == true
                            ? context.tr('TIPS 负利差防火墙拦截', 'TIPS Neg-Carry Block')
                            : context.tr('TIPS 利差正常', 'TIPS Carry OK'),
                        gates['tipsNegativeCarry'] == true ? CinemaColors.coral : CinemaColors.mint,
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Text(
                    context.tr(text(plan['headlineZh']), text(plan['headlineEn'])),
                    style: const TextStyle(
                      color: CinemaColors.text,
                      fontSize: 14,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    context.tr(text(plan['reasonZh']), text(plan['reasonEn'])),
                    style: const TextStyle(
                      color: CinemaColors.muted,
                      fontSize: 12.5,
                      height: 1.45,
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
                              label: context.tr('买入核心权益 (QQQ/XNAS)', 'Buy Core Equities'),
                              value: formatCinemaMoney(number(alloc['equityUsd']), currency, usdcny: usdcny),
                              accent: CinemaColors.mintGlow,
                            ),
                          ),
                          SizedBox(
                            width: tileW,
                            child: CinemaKpiPill(
                              label: context.tr('配置 CTA (DBMF/KMLM)', 'Allocate CTA'),
                              value: formatCinemaMoney(number(alloc['ctaUsd']), currency, usdcny: usdcny),
                              subtext: context.tr(
                                '入金后占比 ${number(post['ctaWeightPct']).toStringAsFixed(1)}%',
                                'Post weight ${number(post['ctaWeightPct']).toStringAsFixed(1)}%',
                              ),
                              accent: CinemaColors.sky,
                            ),
                          ),
                          SizedBox(
                            width: tileW,
                            child: CinemaKpiPill(
                              label: context.tr('偿还债务 / 降杠杆', 'Repay Debt'),
                              value: formatCinemaMoney(number(alloc['repayDebtUsd']), currency, usdcny: usdcny),
                              subtext: context.tr(
                                '合并杠杆 ${number(bs['levTotal']).toStringAsFixed(2)}x → ${number(post['levTotal']).toStringAsFixed(2)}x',
                                'Cons Lev ${number(bs['levTotal']).toStringAsFixed(2)}x -> ${number(post['levTotal']).toStringAsFixed(2)}x',
                              ),
                              accent: CinemaColors.amber,
                            ),
                          ),
                          SizedBox(
                            width: tileW,
                            child: CinemaKpiPill(
                              label: context.tr('配置 30Y TIPS', 'Allocate 30Y TIPS'),
                              value: formatCinemaMoney(number(alloc['tipsUsd']), currency, usdcny: usdcny),
                              subtext: 'I/W ${number(bs['iwConsPct']).toStringAsFixed(1)}%',
                              accent: CinemaColors.lilac,
                            ),
                          ),
                        ],
                      );
                    },
                  ),
                ],
              ),
            ),
          ] else if (_evaluatingV5)
            const Center(
              child: Padding(
                padding: EdgeInsets.all(16),
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
            ),
        ],
      ),
    );
  }

  Widget _v5Slider(
    String label,
    String valueText,
    double value,
    double min,
    double max,
    ValueChanged<double> onChanged,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: CinemaColors.muted, fontSize: 11.5),
              ),
            ),
            const SizedBox(width: 6),
            Text(
              valueText,
              style: const TextStyle(
                color: CinemaColors.text,
                fontSize: 12,
                fontWeight: FontWeight.w800,
                fontFeatures: [FontFeature.tabularFigures()],
              ),
            ),
          ],
        ),
        SliderTheme(
          data: SliderTheme.of(context).copyWith(trackHeight: 2.5),
          child: Slider(
            value: value.clamp(min, max),
            min: min,
            max: max,
            activeColor: CinemaColors.sky,
            onChanged: onChanged,
            onChangeEnd: (_) => _evaluateV5(),
          ),
        ),
      ],
    );
  }

  Widget _gateChip(String label, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: color.withValues(alpha: 0.35)),
      ),
      child: Text(
        label,
        style: TextStyle(color: color, fontSize: 11, fontWeight: FontWeight.w700),
      ),
    );
  }
}

class _FireNightmarePainter extends CustomPainter {
  _FireNightmarePainter({required this.nightmare});
  final Map<String, dynamic> nightmare;

  @override
  void paint(Canvas canvas, Size size) {
    List<double> extractTraj(dynamic modeNode) {
      if (modeNode is List) return modeNode.map(number).toList();
      final m = asMap(modeNode);
      final raw = m['real_traj_m'];
      if (raw is List) return raw.map(number).toList();
      return const [];
    }

    final modes = asMap(nightmare['modes']);
    final m4 = extractTraj(modes['M4']);
    final schd = extractTraj(modes['SCHD']);
    final m0 = extractTraj(modes['M0']);
    final m1 = extractTraj(modes['M1']);
    if (m4.length < 2) return;

    const padL = 42.0;
    const padR = 14.0;
    const padT = 22.0;
    const padB = 22.0;
    final w = math.max(10.0, size.width - padL - padR);
    final h = math.max(10.0, size.height - padT - padB);

    final all = [...m4, ...schd, ...m0, ...m1];
    final maxV = math.max(1.5, all.reduce(math.max) * 1.08);
    const minV = 0.0;

    double yOf(double v) => padT + h - ((v - minV) / (maxV - minV)) * h;
    double xOf(int i, int n) => padL + (i / math.max(1, n - 1)) * w;

    // Grid
    final gp = Paint()
      ..color = Colors.white.withValues(alpha: 0.07)
      ..strokeWidth = 0.8;
    for (var i = 0; i <= 3; i++) {
      final v = maxV * (i / 3);
      final y = yOf(v);
      canvas.drawLine(Offset(padL, y), Offset(padL + w, y), gp);
      _paintText(canvas, '${v.toStringAsFixed(1)}M', Offset(2, y - 6), CinemaColors.faint, 9.5);
    }

    List<Offset> toPts(List<double> arr) => [
      for (var i = 0; i < arr.length; i++) Offset(xOf(i, arr.length), yOf(arr[i])),
    ];

    paintCinemaGlowSeries(canvas, toPts(m1), CinemaColors.faint, strokeWidth: 1.4, dashed: true, terminalDot: false);
    paintCinemaGlowSeries(canvas, toPts(m0), CinemaColors.lilac, strokeWidth: 1.6, terminalDot: false);
    paintCinemaGlowSeries(canvas, toPts(schd), CinemaColors.coral, strokeWidth: 1.9);
    paintCinemaGlowSeries(
      canvas,
      toPts(m4),
      CinemaColors.mintGlow,
      strokeWidth: 2.4,
      fillBottomY: padT + h,
      fillTopAlpha: 0.14,
    );

    _paintText(canvas, '● S4 Dual-Shield ${m4.last.toStringAsFixed(2)}M', const Offset(padL, 2), CinemaColors.mintGlow, 10.5, bold: true);
    if (schd.isNotEmpty) {
      _paintText(canvas, '● SCHD ${schd.last.toStringAsFixed(2)}M', const Offset(padL + 150, 2), CinemaColors.coral, 10.5, bold: true);
    }
    if (m0.isNotEmpty) {
      _paintText(canvas, '● QQQ ${m0.last.toStringAsFixed(2)}M', const Offset(padL + 250, 2), CinemaColors.lilac, 10.5, bold: true);
    }

    final rawDates = nightmare['dates'];
    final dates = rawDates is List ? rawDates : const [];
    if (dates.length >= 2) {
      _paintText(canvas, text(dates.first), Offset(padL, padT + h + 5), CinemaColors.faint, 9.5);
      _paintText(canvas, text(dates.last), Offset(padL + w - 46, padT + h + 5), CinemaColors.faint, 9.5);
    }
  }

  void _paintText(Canvas canvas, String s, Offset pos, Color c, double sz, {bool bold = false}) {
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
  bool shouldRepaint(covariant _FireNightmarePainter oldDelegate) => true;
}
