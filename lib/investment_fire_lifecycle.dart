part of 'main.dart';

/// Tab 2 · Human-First Retirement Stress Test & Life-Stage Deposit Planner.
/// 100% Free, Zero-Login Open Terminal; Logged-in users can save personal parameters to cloud.
class InvestmentFireLifecyclePage extends StatefulWidget {
  const InvestmentFireLifecyclePage({
    super.key,
    required this.api,
    required this.isAuthenticated,
    required this.onRequestLogin,
    this.onSyncGoalToWealth,
    this.onSyncPlanToWealth,
    this.initialCapitalUsd,
    this.initialSpendUsd,
    this.initialTaxMode,
    this.initialFlexBear,
  });

  final ApiClient api;
  final bool isAuthenticated;
  final VoidCallback onRequestLogin;
  final void Function(double targetCapitalUsd, double annualSpendUsd, int retireAge)?
  onSyncGoalToWealth;
  final ValueChanged<Map<String, dynamic>>? onSyncPlanToWealth;
  final double? initialCapitalUsd;
  final double? initialSpendUsd;
  final String? initialTaxMode;
  final bool? initialFlexBear;

  @override
  State<InvestmentFireLifecyclePage> createState() =>
      _InvestmentFireLifecyclePageState();
}

class _InvestmentFireLifecyclePageState
    extends State<InvestmentFireLifecyclePage> {
  final GlobalKey _shareCardKey = GlobalKey();

  // Guided 2-mode focus (one clear real-life question at a time)
  String _mode = 'retire'; // 'retire' | 'deposit'

  Map<String, dynamic>? _fireData;
  bool _loadingFire = true;

  // Mode 1: Retirement Stress Test parameters (stored in USD, rendered in USD or ¥)
  double _capitalUsd = 1_500_000;
  double _annualSpendUsd = 60_000;
  String _taxMode = 'wht10'; // 'wht10' | 'wht30' | 'ucits'
  bool _flexBearSpend = true;
  String _selectedCrisis = 'dotcom_2000';
  bool _showFullGrid = false;
  bool _exportingPng = false;

  // Mode 2: Payday / New Deposit Allocator & Unified Life-Stage parameters
  double _age = 37;
  double _retireAge = 52;
  double _currentWealthUsd = 450_000;
  double _equityUsd = 300_000;
  double _ctaUsd = 40_000;
  double _debtUsd = 30_000;
  double _annualSavingsUsd = 60_000;
  double _depositUsd = 10_000;
  bool _syncingToWealth = false;
  Map<String, dynamic>? _v5Result;
  bool _evaluatingV5 = false;
  bool _savingCloud = false;
  bool _showRiskChecks = false;
  String? _cloudNotice;
  String _allocTemplate = 'v5'; // 'balanced_80_20' | 'growth_cta' | 'v5'

  @override
  void initState() {
    super.initState();
    if (widget.initialCapitalUsd != null) {
      _capitalUsd = widget.initialCapitalUsd!.clamp(500_000, 4_000_000);
    }
    if (widget.initialSpendUsd != null) {
      _annualSpendUsd = widget.initialSpendUsd!.clamp(30_000, 150_000);
    }
    if (widget.initialTaxMode != null) {
      _taxMode = widget.initialTaxMode!;
    }
    if (widget.initialFlexBear != null) {
      _flexBearSpend = widget.initialFlexBear!;
    }
    _loadFireMatrix();
    final hasUrlOverride = widget.initialCapitalUsd != null ||
        widget.initialSpendUsd != null ||
        widget.initialTaxMode != null ||
        widget.initialFlexBear != null;
    if (widget.isAuthenticated && !hasUrlOverride) {
      _loadSavedCloudProfile();
    } else {
      _evaluateV5();
    }
    fireTelemetryEvent('page_view', tab: 'fire');
  }

  String _currentShareUrl() {
    final capK = (_capitalUsd / 1000).round();
    final spendK = (_annualSpendUsd / 1000).round();
    final flexBit = _flexBearSpend ? 1 : 0;
    return 'https://www.thesisforge.tech/?view=plan&cap=$capK&spend=$spendK&tax=$_taxMode&flex=$flexBit';
  }

  void _syncPlanUrl() {
    replaceBrowserQuery(
      {
        'view': 'plan',
        'cap': '${(_capitalUsd / 1000).round()}',
        'spend': '${(_annualSpendUsd / 1000).round()}',
        'tax': _taxMode,
        'flex': _flexBearSpend ? '1' : '0',
      },
      replaceCurrent: true,
    );
  }

  @override
  void didUpdateWidget(covariant InvestmentFireLifecyclePage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!oldWidget.isAuthenticated && widget.isAuthenticated) {
      _loadSavedCloudProfile();
    }
  }

  List<dynamic> _rawList(dynamic v) => v is List ? v : const [];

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
      final results = await Future.wait([
        widget.api
            .getJson('/api/user/saved-fire-profile')
            .catchError((_) => <String, dynamic>{}),
        widget.api
            .getJson('/api/portfolio/wealth-cockpit')
            .catchError((_) => <String, dynamic>{}),
      ]);
      final res = results[0];
      final ck = results[1];
      final p = asMap(res['profile']);
      final goals = asMap(ck['goals']);
      final sum = asMap(ck['summary']);
      final liveNav = nullableNumber(sum['navConsolidatedUsd']);
      if (mounted) {
        setState(() {
          if (liveNav != null && liveNav >= 5_000) {
            _currentWealthUsd = liveNav.clamp(10_000, 20_000_000);
          } else if (p['currentWealthUsd'] is num) {
            _currentWealthUsd = (p['currentWealthUsd'] as num).toDouble();
          }
          if (goals['age'] is num) {
            _age = (goals['age'] as num).toDouble().clamp(18, 80);
          } else if (p['age'] is num) {
            _age = (p['age'] as num).toDouble().clamp(18, 80);
          }
          if (goals['targetRetireAge'] is num) {
            _retireAge = (goals['targetRetireAge'] as num).toDouble().clamp(25, 90);
          } else if (p['retireAge'] is num) {
            _retireAge = (p['retireAge'] as num).toDouble().clamp(25, 90);
          }
          if (goals['annualDepositTargetUsd'] is num &&
              (goals['annualDepositTargetUsd'] as num) > 0) {
            _annualSavingsUsd = (goals['annualDepositTargetUsd'] as num)
                .toDouble()
                .clamp(0, 1_000_000);
          } else if (p['annualSavingsUsd'] is num) {
            _annualSavingsUsd = (p['annualSavingsUsd'] as num).toDouble();
          }
          if (goals['annualExpenseUsd'] is num &&
              (goals['annualExpenseUsd'] as num) > 0) {
            _annualSpendUsd = (goals['annualExpenseUsd'] as num)
                .toDouble()
                .clamp(15_000, 500_000);
          } else if (p['annualSpendUsd'] is num) {
            _annualSpendUsd = (p['annualSpendUsd'] as num).toDouble();
          }
          if (goals['targetRetirementNavUsd'] is num &&
              (goals['targetRetirementNavUsd'] as num) > 0) {
            _capitalUsd = (goals['targetRetirementNavUsd'] as num)
                .toDouble()
                .clamp(200_000, 10_000_000);
          } else if (p['capitalUsd'] is num) {
            _capitalUsd = (p['capitalUsd'] as num).toDouble();
          }
          if (p['taxMode'] is String) _taxMode = p['taxMode'] as String;
          if (p['guardrailsOn'] is bool) _flexBearSpend = p['guardrailsOn'] as bool;
          if (p['equityUsd'] is num) _equityUsd = (p['equityUsd'] as num).toDouble();
          if (p['ctaUsd'] is num) _ctaUsd = (p['ctaUsd'] as num).toDouble();
          if (p['debtUsd'] is num) _debtUsd = (p['debtUsd'] as num).toDouble();
          if (p['depositUsd'] is num) _depositUsd = (p['depositUsd'] as num).toDouble();
        });
      }
    } catch (_) {}
    unawaited(_evaluateV5());
  }

  ({
    int yearsToRetire,
    double requiredCagrPct,
    double glidepathCagrPct,
    double thisYearNavTargetUsd,
  }) _computeAnnualGlidepath() {
    final yrs = math.max(1, _retireAge.round() - _age.round());
    final start = math.max(0.0, _currentWealthUsd);
    final dep = math.max(0.0, _annualSavingsUsd);
    final target = math.max(10_000.0, _capitalUsd);

    double fvAt(double r) {
      if (r <= 1e-6) return start + dep * yrs;
      final g = math.pow(1 + r, yrs).toDouble();
      return start * g + dep * ((g - 1) / r);
    }

    double reqR = 0.0;
    if (start >= target || fvAt(0) >= target) {
      reqR = 0.0;
    } else if (fvAt(0.25) <= target) {
      reqR = 0.25;
    } else {
      var lo = 0.0;
      var hi = 0.25;
      for (var i = 0; i < 32; i++) {
        final mid = (lo + hi) / 2;
        if (fvAt(mid) >= target) {
          hi = mid;
        } else {
          lo = mid;
        }
      }
      reqR = hi;
    }
    final glideR = start >= target ? 0.0 : reqR.clamp(0.05, 0.12);
    final thisYearTarget = start >= target
        ? target
        : (yrs <= 1
              ? target
              : math.min(target, (start * (1 + glideR) + dep).roundToDouble()));
    return (
      yearsToRetire: yrs,
      requiredCagrPct: reqR * 100.0,
      glidepathCagrPct: glideR * 100.0,
      thisYearNavTargetUsd: math.max(start + dep, thisYearTarget),
    );
  }

  Future<void> _syncPlanToWealthNow() async {
    final glide = _computeAnnualGlidepath();
    final planMap = <String, dynamic>{
      'age': _age.round(),
      'retireAge': math.max(_age.round() + 1, _retireAge.round()),
      'currentNavUsd': _currentWealthUsd,
      'annualDepositUsd': _annualSavingsUsd,
      'annualSpendUsd': _annualSpendUsd,
      'targetCapitalUsd': _capitalUsd,
      'thisYearNavTargetUsd': glide.thisYearNavTargetUsd,
      'requiredCagrPct': glide.requiredCagrPct,
      'glidepathCagrPct': glide.glidepathCagrPct,
    };
    fireTelemetryEvent('plan_sync_goal', tab: 'plan');
    if (widget.isAuthenticated) {
      setState(() => _syncingToWealth = true);
      try {
        await Future.wait([
          widget.api.putJson('/api/portfolio/goals', {
            'age': _age.round(),
            'targetRetireAge': math.max(_age.round() + 1, _retireAge.round()),
            'annualDepositTargetUsd': _annualSavingsUsd,
            'monthlyDepositPlanUsd': (_annualSavingsUsd / 12).round(),
            'annualExpenseUsd': _annualSpendUsd,
            'targetRetirementNavUsd': _capitalUsd,
            'annualNavTargetUsd': glide.thisYearNavTargetUsd,
          }),
          widget.api.putJson('/api/user/saved-fire-profile', {
            'capitalUsd': _capitalUsd,
            'annualSpendUsd': _annualSpendUsd,
            'taxMode': _taxMode,
            'guardrailsOn': _flexBearSpend,
            'age': _age,
            'retireAge': _retireAge,
            'currentWealthUsd': _currentWealthUsd,
            'equityUsd': _equityUsd,
            'ctaUsd': _ctaUsd,
            'debtUsd': _debtUsd,
            'annualSavingsUsd': _annualSavingsUsd,
            'depositUsd': _depositUsd,
          }),
        ]);
      } catch (_) {}
      if (mounted) setState(() => _syncingToWealth = false);
    }
    if (widget.onSyncPlanToWealth != null) {
      widget.onSyncPlanToWealth!(planMap);
    } else if (widget.onSyncGoalToWealth != null) {
      widget.onSyncGoalToWealth!(
        _capitalUsd,
        _annualSpendUsd,
        math.max(_age.round() + 1, _retireAge.round()),
      );
    }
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
      await Future.wait([
        widget.api.putJson('/api/user/saved-fire-profile', {
          'capitalUsd': _capitalUsd,
          'annualSpendUsd': _annualSpendUsd,
          'taxMode': _taxMode,
          'guardrailsOn': _flexBearSpend,
          'age': _age,
          'retireAge': _retireAge,
          'currentWealthUsd': _currentWealthUsd,
          'equityUsd': _equityUsd,
          'ctaUsd': _ctaUsd,
          'debtUsd': _debtUsd,
          'annualSavingsUsd': _annualSavingsUsd,
          'depositUsd': _depositUsd,
        }),
        widget.api.putJson('/api/portfolio/goals', {
          'age': _age.round(),
          'targetRetireAge': math.max(_age.round() + 1, _retireAge.round()),
          'annualDepositTargetUsd': _annualSavingsUsd,
          'monthlyDepositPlanUsd': (_annualSavingsUsd / 12).round(),
          'annualExpenseUsd': _annualSpendUsd,
          'targetRetirementNavUsd': _capitalUsd,
          'annualNavTargetUsd': _computeAnnualGlidepath().thisYearNavTargetUsd,
        }),
      ]);
      if (!mounted) return;
      setState(() {
        _savingCloud = false;
        _cloudNotice = context.tr('个人规划参数已保存至云端', 'Plan saved to cloud');
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _savingCloud = false;
        _cloudNotice = context.tr('保存失败，请重试', 'Could not save plan');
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

  double _interpolateSurvival(
    List<List<double>> matrix,
    List<double> colsUsd,
    List<double> rowsSpendUsd, {
    double? capitalOverride,
    double? spendOverride,
  }) {
    if (matrix.isEmpty || colsUsd.isEmpty || rowsSpendUsd.isEmpty) return 0;
    final cap = (capitalOverride ?? _capitalUsd).clamp(colsUsd.first, colsUsd.last);
    final spd = (spendOverride ?? _annualSpendUsd).clamp(rowsSpendUsd.first, rowsSpendUsd.last);

    var c0 = 0;
    for (var i = 0; i < colsUsd.length - 1; i++) {
      if (cap >= colsUsd[i]) c0 = i;
    }
    final c1 = math.min(colsUsd.length - 1, c0 + 1);
    final tx = colsUsd[c1] == colsUsd[c0]
        ? 0.0
        : (cap - colsUsd[c0]) / (colsUsd[c1] - colsUsd[c0]);

    var r0 = 0;
    for (var i = 0; i < rowsSpendUsd.length - 1; i++) {
      if (spd >= rowsSpendUsd[i]) r0 = i;
    }
    final r1 = math.min(rowsSpendUsd.length - 1, r0 + 1);
    final ty = rowsSpendUsd[r1] == rowsSpendUsd[r0]
        ? 0.0
        : (spd - rowsSpendUsd[r0]) / (rowsSpendUsd[r1] - rowsSpendUsd[r0]);

    final v00 = matrix[r0][c0];
    final v10 = matrix[r0][c1];
    final v01 = matrix[r1][c0];
    final v11 = matrix[r1][c1];
    final top = v00 + (v10 - v00) * tx;
    final bot = v01 + (v11 - v01) * tx;
    return (top + (bot - top) * ty).clamp(0.0, 100.0);
  }

  /// Finds the capital needed to hit `targetPct` survival at the user's current annual spend.
  double? _capitalForTargetSurvival(
    List<List<double>> matrix,
    List<double> colsUsd,
    List<double> rowsSpendUsd,
    double targetPct, {
    double bonusPct = 0,
  }) {
    if (matrix.isEmpty || colsUsd.length < 2 || rowsSpendUsd.isEmpty) return null;
    double evalAt(double cap) =>
        (_interpolateSurvival(matrix, colsUsd, rowsSpendUsd, capitalOverride: cap) + bonusPct)
            .clamp(0.0, 100.0);
    if (evalAt(colsUsd.first) >= targetPct) return colsUsd.first;
    if (evalAt(colsUsd.last) < targetPct) {
      // Rough linear extrapolation above top column when spend is very high
      final sHigh = evalAt(colsUsd.last);
      final sPrev = evalAt(colsUsd[colsUsd.length - 2]);
      final slope = (sHigh - sPrev) / math.max(1, colsUsd.last - colsUsd[colsUsd.length - 2]);
      if (slope <= 0.000001) return colsUsd.last * 1.25;
      return (colsUsd.last + (targetPct - sHigh) / slope).clamp(colsUsd.last, 6_000_000);
    }
    var lo = colsUsd.first;
    var hi = colsUsd.last;
    for (var i = 0; i < 24; i++) {
      final mid = (lo + hi) / 2;
      if (evalAt(mid) >= targetPct) {
        hi = mid;
      } else {
        lo = mid;
      }
    }
    return hi;
  }

  int _closestIndex(List<double> vals, double target) {
    if (vals.isEmpty) return 0;
    var best = 0;
    var bestDist = (vals[0] - target).abs();
    for (var i = 1; i < vals.length; i++) {
      final d = (vals[i] - target).abs();
      if (d < bestDist) {
        best = i;
        bestDist = d;
      }
    }
    return best;
  }

  @override
  Widget build(BuildContext context) {
    final currency = context.displayCurrency;
    final usdcny = context.fxUsdCny;
    final wide = MediaQuery.sizeOf(context).width >= 920;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Top Guided 2-Question Switcher (One clear task on screen at a time)
        CinemaGlassCard(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: Wrap(
            spacing: 10,
            runSpacing: 10,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              CinemaSegmentedTabs(
                selected: _mode,
                items: [
                  (
                    id: 'retire',
                    icon: Icons.shield_outlined,
                    label: wide
                        ? context.tr(
                            '退休测算 · 钱够花 45 年吗',
                            'Retirement Test · 45Y',
                          )
                        : context.tr('退休 45 年测算', '45Y Retire'),
                  ),
                  (
                    id: 'deposit',
                    icon: Icons.savings_outlined,
                    label: wide
                        ? context.tr(
                            '今日入金 · 这笔新钱怎么投',
                            'New Deposit Split',
                          )
                        : context.tr('今日入金分配', 'Deposit Split'),
                  ),
                ],
                onSelected: (next) {
                  setState(() => _mode = next);
                  fireTelemetryEvent('planner_mode_switch', tab: 'plan', detail: next);
                },
              ),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (_cloudNotice != null) ...[
                    Text(
                      _cloudNotice!,
                      style: const TextStyle(
                        color: CinemaColors.mintGlow,
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(width: 8),
                  ],
                  OutlinedButton.icon(
                    onPressed: _savingCloud ? null : _saveCloudProfile,
                    style: OutlinedButton.styleFrom(
                      side: const BorderSide(color: CinemaColors.borderBright),
                      foregroundColor: CinemaColors.text,
                      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
                    ),
                    icon: Icon(
                      widget.isAuthenticated
                          ? Icons.cloud_done_outlined
                          : Icons.bookmark_border_rounded,
                      size: 15,
                      color: CinemaColors.mintGlow,
                    ),
                    label: Text(
                      widget.isAuthenticated
                          ? context.tr('保存我的参数', 'Save My Plan')
                          : context.tr('登录记住参数', 'Sign In to Save'),
                      style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),

        if (_mode == 'retire')
          _buildRetirementPlanner(context, currency, usdcny, wide)
        else
          _buildPaydayDepositPlanner(context, currency, usdcny, wide),

        const SizedBox(height: 18),
        CinemaExecutionToolbox(
          isAuthenticated: widget.isAuthenticated,
          onOpenPortfolioOrLogin: widget.onRequestLogin,
        ),
      ],
    );
  }

  Future<void> _editNumericDialog({
    required String title,
    required double currentUsd,
    required double minUsd,
    required double maxUsd,
    required ValueChanged<double> onApplyUsd,
  }) async {
    final currency = context.displayCurrency;
    final usdcny = context.fxUsdCny;
    final mult = currency == AppCurrency.cny ? usdcny : 1.0;
    final unit = currency == AppCurrency.cny ? '¥' : '\$';
    final ctrl = TextEditingController(
      text: (currentUsd * mult).round().toString(),
    );
    await showDialog<void>(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        backgroundColor: CinemaColors.glassElevated,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: const BorderSide(color: CinemaColors.borderBright),
        ),
        title: Text(
          title,
          style: const TextStyle(
            color: CinemaColors.text,
            fontSize: 14.5,
            fontWeight: FontWeight.w800,
          ),
        ),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          style: const TextStyle(
            color: CinemaColors.text,
            fontSize: 15,
            fontWeight: FontWeight.w700,
            fontFeatures: [FontFeature.tabularFigures()],
          ),
          decoration: InputDecoration(
            prefixText: '$unit ',
            prefixStyle: const TextStyle(color: CinemaColors.mintGlow),
            filled: true,
            fillColor: CinemaColors.surface1,
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(10),
              borderSide: const BorderSide(color: CinemaColors.border),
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
            onPressed: () {
              final raw = double.tryParse(
                ctrl.text.replaceAll(RegExp(r'[^0-9.]'), ''),
              );
              Navigator.of(dialogCtx).pop();
              if (raw != null && raw.isFinite) {
                final usd = (raw / mult).clamp(minUsd, maxUsd);
                onApplyUsd(usd);
              }
            },
            child: Text(
              dialogCtx.tr('应用', 'Apply'),
              style: const TextStyle(fontWeight: FontWeight.w800),
            ),
          ),
        ],
      ),
    );
  }

  Widget _ageStepper(
    String label,
    int value,
    int minVal,
    int maxVal,
    ValueChanged<int> onChanged,
  ) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
      decoration: BoxDecoration(
        color: CinemaColors.surface1,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: CinemaColors.border),
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: CinemaColors.muted,
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          IconButton(
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(minWidth: 26, minHeight: 26),
            onPressed: value > minVal ? () => onChanged(value - 1) : null,
            icon: const Icon(Icons.remove_circle_outline_rounded, size: 17),
            color: CinemaColors.muted,
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6),
            child: Text(
              '$value${context.tr('岁', 'y')}',
              style: const TextStyle(
                color: CinemaColors.text,
                fontSize: 13.5,
                fontWeight: FontWeight.w800,
                fontFeatures: [FontFeature.tabularFigures()],
              ),
            ),
          ),
          IconButton(
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(minWidth: 26, minHeight: 26),
            onPressed: value < maxVal ? () => onChanged(value + 1) : null,
            icon: const Icon(Icons.add_circle_outline_rounded, size: 17),
            color: CinemaColors.mintGlow,
          ),
        ],
      ),
    );
  }

  // =========================================================================
  // MODE 1: RETIREMENT STRESS TEST ("钱够花 45 年吗？")
  // =========================================================================
  Widget _buildRetirementPlanner(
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
              context.tr('正在载入 50 年真实市场退休测算引擎…', 'Loading 50Y real-market retirement engine…'),
              style: const TextStyle(color: CinemaColors.muted, fontSize: 13),
            ),
          ),
        ),
      );
    }

    final hm = asMap(_fireData!['heatmap_5x4']);
    final colsUsd = _rawList(hm['nw_usd_m']).map((e) => number(e) * 1e6).toList();
    final rowsSpendUsd = _rawList(hm['spend_usd_k']).map((e) => number(e) * 1e3).toList();

    List<List<double>> parseMatrix(String key) => _rawList(hm[key])
        .map((row) => _rawList(row).map(number).toList())
        .toList();

    final shieldMatrix = _flexBearSpend ? parseMatrix('m4_cons') : parseMatrix('m3_cons');
    final schdMatrix = _taxMode == 'wht30' ? parseMatrix('schd_wht30_cons') : parseMatrix('schd_cons');
    final pureQqqMatrix = parseMatrix('m0_cons');

    final ucitsBonus = _taxMode == 'ucits' ? 0.8 : 0.0;
    final swrPct = (_annualSpendUsd / math.max(1, _capitalUsd)) * 100.0;
    final shieldSurv = (_interpolateSurvival(shieldMatrix, colsUsd, rowsSpendUsd) + ucitsBonus).clamp(0.0, 100.0);
    final schdSurv = _interpolateSurvival(schdMatrix, colsUsd, rowsSpendUsd);
    final qqqSurv = _interpolateSurvival(pureQqqMatrix, colsUsd, rowsSpendUsd);
    final edgeVsSchd = shieldSurv - schdSurv;
    final edgeVsQqq = shieldSurv - qqqSurv;

    final safeCapShield = _capitalForTargetSurvival(
      shieldMatrix,
      colsUsd,
      rowsSpendUsd,
      95.0,
      bonusPct: ucitsBonus,
    );
    final safeCapSchd = _capitalForTargetSurvival(schdMatrix, colsUsd, rowsSpendUsd, 95.0);
    final capitalSavedByShield = (safeCapShield != null && safeCapSchd != null)
        ? math.max(0.0, safeCapSchd - safeCapShield)
        : 0.0;

    // Human traffic-light verdict
    final Color verdictColor;
    final String verdictBadge;
    final String verdictSummary;
    final capStr = formatCinemaMoney(_capitalUsd, currency, usdcny: usdcny, compact: true);
    final spendStr = formatCinemaMoney(_annualSpendUsd, currency, usdcny: usdcny, compact: true);
    final monthlyStr = formatCinemaMoney(_annualSpendUsd / 12, currency, usdcny: usdcny, compact: true);

    if (shieldSurv >= 92.0) {
      verdictColor = CinemaColors.mintGlow;
      verdictBadge = context.tr('非常稳妥 · 可安心退休', 'Very Safe · Ready to Retire');
      verdictSummary = context.tr(
        '本金 $capStr、每年花 $spendStr（月均 $monthlyStr，初始提取率 ${swrPct.toStringAsFixed(1)}%）：用「成长 + 趋势对冲 + 抗通胀美债」稳健组合，45 年不花光概率高达 ${shieldSurv.toStringAsFixed(1)}%，比纯吃红利（${schdSurv.toStringAsFixed(1)}%）高出 ${edgeVsSchd >= 0 ? '+' : ''}${edgeVsSchd.toStringAsFixed(1)} 个百分点。',
        'With $capStr capital and $spendStr/yr spend ($monthlyStr/mo, ${swrPct.toStringAsFixed(1)}% SWR): the Balanced Growth+CTA+TIPS portfolio survives 45 years in ${shieldSurv.toStringAsFixed(1)}% of real-market scenarios — beating Dividend SCHD (${schdSurv.toStringAsFixed(1)}%) by ${edgeVsSchd >= 0 ? '+' : ''}${edgeVsSchd.toStringAsFixed(1)} pp.',
      );
    } else if (shieldSurv >= 80.0) {
      verdictColor = CinemaColors.amber;
      verdictBadge = context.tr('基本可行 · 建议留足缓冲或熊市省 20%', 'Viable · Keep Cushion or Flex Spend');
      final needMore = safeCapShield != null ? math.max(0.0, safeCapShield - _capitalUsd) : 0.0;
      verdictSummary = context.tr(
        '本金 $capStr、每年花 $spendStr（提取率 ${swrPct.toStringAsFixed(1)}%）：稳健组合 45 年存活率为 ${shieldSurv.toStringAsFixed(1)}%，但纯红利（${schdSurv.toStringAsFixed(1)}%）或纯纳指（${qqqSurv.toStringAsFixed(1)}%）风险明显偏高。${needMore > 20000 ? '若想稳过 95% 安全线，建议再多攒约 ${formatCinemaMoney(needMore, currency, usdcny: usdcny, compact: true)}。' : ''}',
        'With $capStr capital and $spendStr/yr spend (${swrPct.toStringAsFixed(1)}% SWR): Balanced Shield reaches ${shieldSurv.toStringAsFixed(1)}% 45Y survival while Dividend (${schdSurv.toStringAsFixed(1)}%) and 100% QQQ (${qqqSurv.toStringAsFixed(1)}%) carry much higher ruin risk.${needMore > 20000 ? ' Adding ${formatCinemaMoney(needMore, currency, usdcny: usdcny, compact: true)} reaches the 95% safety zone.' : ''}',
      );
    } else {
      verdictColor = CinemaColors.coral;
      verdictBadge = context.tr('本金偏紧 · 暂不建议立刻裸辞', 'Tight · Save Longer or Trim Spend');
      final targetStr = safeCapShield != null
          ? formatCinemaMoney(safeCapShield, currency, usdcny: usdcny, compact: true)
          : '';
      verdictSummary = context.tr(
        '按 $capStr 本金、每年花 $spendStr（初始提取率 ${swrPct.toStringAsFixed(1)}% 偏高）：即便采用稳健组合，45 年存活率也只有 ${shieldSurv.toStringAsFixed(1)}%，纯红利更是跌至 ${schdSurv.toStringAsFixed(1)}%。${targetStr.isNotEmpty ? '建议把目标退休本金提高至约 $targetStr，或适度降低前期年开销。' : ''}',
        'At $capStr capital and $spendStr/yr spend (${swrPct.toStringAsFixed(1)}% SWR is high): even Balanced Shield survives only ${shieldSurv.toStringAsFixed(1)}% of 45Y runs (Dividend drops to ${schdSurv.toStringAsFixed(1)}%).${targetStr.isNotEmpty ? ' Aim for $targetStr capital or trim annual spend.' : ''}',
      );
    }

    // Quick realistic presets adapting cleanly to USD or CNY
    final presets = currency == AppCurrency.cny
        ? <(String, double, double)>[
            ('¥500万 · 花¥25万/年', 5_000_000 / usdcny, 250_000 / usdcny),
            ('¥1,000万 · 花¥40万/年', 10_000_000 / usdcny, 400_000 / usdcny),
            ('¥1,500万 · 花¥60万/年', 15_000_000 / usdcny, 600_000 / usdcny),
            ('¥2,000万 · 花¥80万/年', 20_000_000 / usdcny, 800_000 / usdcny),
          ]
        : <(String, double, double)>[
            ('\$1.0M · \$45k/yr', 1_000_000, 45_000),
            ('\$1.5M · \$60k/yr', 1_500_000, 60_000),
            ('\$2.0M · \$80k/yr', 2_000_000, 80_000),
            ('\$3.0M · \$100k/yr', 3_000_000, 100_000),
          ];

    final nightmares = asMap(_fireData!['nightmares']);
    final crisis = asMap(nightmares[_selectedCrisis]);
    final crisisModes = asMap(crisis['modes']);
    final glide = _computeAnnualGlidepath();
    final thisYearTargetStr = formatCinemaMoney(
      glide.thisYearNavTargetUsd,
      currency,
      usdcny: usdcny,
      compact: true,
    );
    final annualDepStr = formatCinemaMoney(
      _annualSavingsUsd,
      currency,
      usdcny: usdcny,
      compact: true,
    );
    final curWealthStr = formatCinemaMoney(
      _currentWealthUsd,
      currency,
      usdcny: usdcny,
      compact: true,
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // 1. Unified Life-Stage Input Card (Age · Annual Deposit · Retire Age · Retire Spend -> Auto Annual NAV Line!)
        CinemaGlassCard(
          key: const ValueKey('fire-45y-module'),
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
                    context.tr(
                      '第一步 · 设定现在年龄、每年入金、退休年龄与退休开销',
                      'Step 1 · Set Age, Annual Deposit, Retire Age & Annual Spend',
                    ),
                    style: const TextStyle(
                      color: CinemaColors.text,
                      fontSize: 14.5,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: presets.map((pr) {
                      final active = (_capitalUsd - pr.$2).abs() < 60_000 &&
                          (_annualSpendUsd - pr.$3).abs() < 4_000;
                      return InkWell(
                        borderRadius: BorderRadius.circular(999),
                        onTap: () {
                          setState(() {
                            _capitalUsd = pr.$2.clamp(500_000, 4_000_000);
                            _annualSpendUsd = pr.$3.clamp(30_000, 150_000);
                          });
                          _syncPlanUrl();
                          fireTelemetryEvent('fire_preset', tab: 'fire', detail: pr.$1);
                        },
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                          decoration: BoxDecoration(
                            color: active
                                ? CinemaColors.sky.withValues(alpha: 0.22)
                                : Colors.white.withValues(alpha: 0.05),
                            borderRadius: BorderRadius.circular(999),
                            border: Border.all(
                              color: active
                                  ? CinemaColors.sky.withValues(alpha: 0.6)
                                  : CinemaColors.border,
                            ),
                          ),
                          child: Text(
                            pr.$1,
                            style: TextStyle(
                              color: active ? CinemaColors.sky : CinemaColors.muted,
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      );
                    }).toList(),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              // Row A: Current Age + Target Retire Age + Accumulation Horizon Pill
              LayoutBuilder(
                builder: (_, ac) {
                  final cols = ac.maxWidth >= 620 ? 3 : 1;
                  final cw = (ac.maxWidth - (cols - 1) * 10) / cols;
                  return Wrap(
                    spacing: 10,
                    runSpacing: 8,
                    children: [
                      SizedBox(
                        width: cw,
                        child: _ageStepper(
                          context.tr('现在年龄', 'Current Age'),
                          _age.round(),
                          20,
                          75,
                          (v) => setState(() {
                            _age = v.toDouble();
                            if (_retireAge <= _age) _retireAge = _age + 1;
                          }),
                        ),
                      ),
                      SizedBox(
                        width: cw,
                        child: _ageStepper(
                          context.tr('计划退休年龄', 'Target Retire Age'),
                          _retireAge.round(),
                          math.max(25, _age.round() + 1),
                          85,
                          (v) => setState(() => _retireAge = v.toDouble()),
                        ),
                      ),
                      SizedBox(
                        width: cw,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 11,
                            vertical: 10,
                          ),
                          decoration: BoxDecoration(
                            color: CinemaColors.mintGlow.withValues(alpha: 0.09),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(
                              color: CinemaColors.mintGlow.withValues(alpha: 0.35),
                            ),
                          ),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text(
                                context.tr('距退休积累期', 'Accumulation'),
                                style: const TextStyle(
                                  color: CinemaColors.muted,
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              Text(
                                context.tr(
                                  '${glide.yearsToRetire} 年',
                                  '${glide.yearsToRetire} yrs',
                                ),
                                style: const TextStyle(
                                  color: CinemaColors.mintGlow,
                                  fontSize: 14,
                                  fontWeight: FontWeight.w900,
                                  fontFeatures: [FontFeature.tabularFigures()],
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
              const SizedBox(height: 12),
              // Row B: Current Net Worth + Annual Deposit Plan
              if (wide)
                Row(
                  children: [
                    Expanded(
                      child: _currentWealthSlider(context, currency, usdcny),
                    ),
                    const SizedBox(width: 22),
                    Expanded(
                      child: _annualDepositSlider(context, currency, usdcny),
                    ),
                  ],
                )
              else ...[
                _currentWealthSlider(context, currency, usdcny),
                const SizedBox(height: 8),
                _annualDepositSlider(context, currency, usdcny),
              ],
              const SizedBox(height: 6),
              // Row C: Annual Retirement Spend + Target Retirement Capital
              if (wide)
                Row(
                  children: [
                    Expanded(child: _spendSlider(context, currency, usdcny)),
                    const SizedBox(width: 22),
                    Expanded(
                      child: _capitalSlider(
                        context,
                        currency,
                        usdcny,
                        autoSafeCapUsd: safeCapShield,
                      ),
                    ),
                  ],
                )
              else ...[
                _spendSlider(context, currency, usdcny),
                const SizedBox(height: 8),
                _capitalSlider(
                  context,
                  currency,
                  usdcny,
                  autoSafeCapUsd: safeCapShield,
                ),
              ],
              const SizedBox(height: 10),
              // Live Auto-Derived "This Year's NAV Target Line & Deposit Goal" Bridge Bar
              Container(
                key: const ValueKey('fire-annual-target-preview'),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: CinemaColors.surface1,
                  borderRadius: BorderRadius.circular(11),
                  border: Border.all(
                    color: CinemaColors.mintGlow.withValues(alpha: 0.42),
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Wrap(
                      spacing: 12,
                      runSpacing: 10,
                      alignment: WrapAlignment.spaceBetween,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Wrap(
                          spacing: 16,
                          runSpacing: 8,
                          children: [
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  context.tr('今年年底 NAV 达标线', 'This Year NAV Target'),
                                  style: const TextStyle(
                                    color: CinemaColors.muted,
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  thisYearTargetStr,
                                  style: const TextStyle(
                                    color: CinemaColors.amber,
                                    fontSize: 19,
                                    fontWeight: FontWeight.w900,
                                    fontFeatures: [FontFeature.tabularFigures()],
                                  ),
                                ),
                              ],
                            ),
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  context.tr('今年入金达标目标', 'Annual Deposit Goal'),
                                  style: const TextStyle(
                                    color: CinemaColors.muted,
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  '$annualDepStr/${context.tr('年', 'yr')}',
                                  style: const TextStyle(
                                    color: CinemaColors.sky,
                                    fontSize: 19,
                                    fontWeight: FontWeight.w900,
                                    fontFeatures: [FontFeature.tabularFigures()],
                                  ),
                                ),
                              ],
                            ),
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  context.tr('退休路径所需年化', 'Required CAGR'),
                                  style: const TextStyle(
                                    color: CinemaColors.muted,
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  '${glide.requiredCagrPct.toStringAsFixed(1)}%/${context.tr('年', 'yr')}',
                                  style: TextStyle(
                                    color: glide.requiredCagrPct <= 10.0
                                        ? CinemaColors.mintGlow
                                        : CinemaColors.coral,
                                    fontSize: 19,
                                    fontWeight: FontWeight.w900,
                                    fontFeatures: const [
                                      FontFeature.tabularFigures(),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                        if (widget.onSyncPlanToWealth != null ||
                            widget.onSyncGoalToWealth != null)
                          FilledButton.icon(
                            key: const ValueKey('fire-sync-plan-primary-btn'),
                            style: FilledButton.styleFrom(
                              backgroundColor: CinemaColors.mintGlow,
                              foregroundColor: const Color(0xFF04120D),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 13,
                                vertical: 10,
                              ),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(10),
                              ),
                            ),
                            onPressed: _syncingToWealth
                                ? null
                                : () => unawaited(_syncPlanToWealthNow()),
                            icon: _syncingToWealth
                                ? const SizedBox(
                                    width: 14,
                                    height: 14,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: Color(0xFF04120D),
                                    ),
                                  )
                                : const Icon(Icons.sync_alt_rounded, size: 16),
                            label: Text(
                              context.tr(
                                '同步至「我的财富」看达标进度 →',
                                'Sync to Wealth Home →',
                              ),
                              style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      context.tr(
                        '自动推算：从当前净值 $curWealthStr 出发，按年化 ${glide.glidepathCagrPct.toStringAsFixed(1)}% 复利 + 每年入金 $annualDepStr，今年年底需达 $thisYearTargetStr，${glide.yearsToRetire} 年后达标退休本金 $capStr（每年花 $spendStr）。',
                        'Auto glidepath: starting from $curWealthStr at ${glide.glidepathCagrPct.toStringAsFixed(1)}%/yr + $annualDepStr/yr savings -> $thisYearTargetStr by year-end and $capStr in ${glide.yearsToRetire} yrs.',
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
              const SizedBox(height: 10),
              const Divider(height: 1, color: CinemaColors.border),
              const SizedBox(height: 10),
              Wrap(
                spacing: 12,
                runSpacing: 10,
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 460),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        CinemaMiniSwitch(
                          value: _flexBearSpend,
                          onChanged: (v) {
                            setState(() => _flexBearSpend = v);
                            _syncPlanUrl();
                            fireTelemetryEvent('fire_simulate', tab: 'plan', detail: 'flex_$v');
                          },
                        ),
                        const SizedBox(width: 8),
                        Flexible(
                          child: Text(
                            context.tr(
                              '遇大熊市时愿意临时省 20% 旅游/非必需消费',
                              'Willing to trim 20% discretionary spend during bear markets',
                            ),
                            style: const TextStyle(
                              color: CinemaColors.text,
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(
                        context.tr('股息税：', 'Tax:'),
                        style: const TextStyle(color: CinemaColors.faint, fontSize: 11.5),
                      ),
                      _taxChip('wht10', context.tr('10% 协定税', '10% Treaty')),
                      _taxChip('wht30', context.tr('30% 预扣税', '30% US WHT')),
                      _taxChip('ucits', context.tr('爱尔兰免息税', 'Irish UCITS')),
                    ],
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),

        // 2. ACTION STRIP (Kept Outside RepaintBoundary so Exported PNG is 100% Pure Viral Card!)
        Builder(
          builder: (context) {
            final String gradeLetter;
            final Color gradeColor;
            if (shieldSurv >= 95.0) {
              gradeLetter = 'A+';
              gradeColor = CinemaColors.mintGlow;
            } else if (shieldSurv >= 90.0) {
              gradeLetter = 'A';
              gradeColor = CinemaColors.mintGlow;
            } else if (shieldSurv >= 84.0) {
              gradeLetter = 'B+';
              gradeColor = CinemaColors.sky;
            } else if (shieldSurv >= 76.0) {
              gradeLetter = 'B';
              gradeColor = CinemaColors.amber;
            } else {
              gradeLetter = 'C';
              gradeColor = CinemaColors.coral;
            }
            final shareUrl = _currentShareUrl();

            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      context.tr(
                        '第二步 · 你的 45 年退休体检报告（纯净无按钮可晒图）',
                        'Step 2 · Your 45-Year Retirement Grade Card',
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
                        if (widget.onSyncPlanToWealth != null ||
                            widget.onSyncGoalToWealth != null)
                          FilledButton.icon(
                            key: const ValueKey('plan-sync-to-wealth-btn'),
                            style: FilledButton.styleFrom(
                              backgroundColor: CinemaColors.mintGlow,
                              foregroundColor: const Color(0xFF04120D),
                              padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
                              minimumSize: const Size(0, 32),
                            ),
                            onPressed: _syncingToWealth
                                ? null
                                : () => unawaited(_syncPlanToWealthNow()),
                            icon: const Icon(Icons.sync_alt_rounded, size: 15),
                            label: Text(
                              context.tr('同步至我的财富 →', 'Sync to Wealth →'),
                              style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800),
                            ),
                          ),
                        FilledButton.tonalIcon(
                          key: const ValueKey('fire-copy-viral-share-btn'),
                          style: FilledButton.styleFrom(
                            backgroundColor: CinemaColors.amber.withValues(alpha: 0.16),
                            foregroundColor: CinemaColors.amber,
                            padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
                            minimumSize: const Size(0, 32),
                          ),
                          onPressed: () async {
                            _syncPlanUrl();
                            final postText = context.tr(
                              '刚在 ThesisForge 跑了一遍 50 年真实市场 45 年退休压测（评级 $gradeLetter）：\n本金 $capStr / 年花 $spendStr（提取率 ${swrPct.toStringAsFixed(1)}%）：\n· 稳健抗危机组合 (QQQ+CTA+TIPS)：45 年存活率 ${shieldSurv.toStringAsFixed(1)}%\n· 高息红利 SCHD：${schdSurv.toStringAsFixed(1)}%\n· 纯纳指硬扛：${qqqSurv.toStringAsFixed(1)}%\n直接打开我的参数复现或测测你自己的：$shareUrl',
                              'Just ran a 50-year real-index 45Y retirement stress test on ThesisForge (Grade $gradeLetter):\n$capStr nest egg / $spendStr/yr spend (${swrPct.toStringAsFixed(1)}% SWR):\n- Balanced Shield (QQQ+CTA+TIPS): ${shieldSurv.toStringAsFixed(1)}% survival\n- High-Dividend SCHD: ${schdSurv.toStringAsFixed(1)}%\n- 100% QQQ: ${qqqSurv.toStringAsFixed(1)}%\nReproduce or test your own numbers free: $shareUrl',
                            );
                            await Clipboard.setData(ClipboardData(text: postText));
                            fireTelemetryEvent('share_link_copied', tab: 'plan', detail: gradeLetter);
                            if (!context.mounted) return;
                            ScaffoldMessenger.maybeOf(context)?.showSnackBar(
                              SnackBar(
                                duration: const Duration(seconds: 2),
                                content: Text(
                                  context.tr(
                                    '已复制 $gradeLetter 级退休战绩文案与参数直达链接！',
                                    'Copied Grade $gradeLetter share post & direct URL!',
                                  ),
                                ),
                              ),
                            );
                          },
                          icon: const Icon(Icons.share_rounded, size: 14),
                          label: Text(
                            context.tr('复制战绩分享', 'Copy Share Post'),
                            style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800),
                          ),
                        ),
                        FilledButton.tonalIcon(
                          key: const ValueKey('fire-copy-claude-btn'),
                          style: FilledButton.styleFrom(
                            backgroundColor: CinemaColors.lilac.withValues(alpha: 0.16),
                            foregroundColor: CinemaColors.lilac,
                            padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
                            minimumSize: const Size(0, 32),
                          ),
                          onPressed: () async {
                            final prompt = context.tr(
                              '# 个人 45 年退休压测参数（ThesisForge 实盘引擎）\n- 初始本金：$capStr（\$${_capitalUsd.round()}）\n- 每年开销：$spendStr（提取率 ${swrPct.toStringAsFixed(2)}%）\n- 熊市省 20% 护栏：${_flexBearSpend ? "开启" : "关闭"} | 股息税模式：$_taxMode\n- 45 年存活率：稳健抗危机 ${shieldSurv.toStringAsFixed(1)}% vs 红利 SCHD ${schdSurv.toStringAsFixed(1)}% vs 纯纳指 ${qqqSurv.toStringAsFixed(1)}%\n- 在线复现链接：$shareUrl\n\n请以独立财富顾问视角，评估我这套退休计划最大的潜在死穴（通胀/汇率/税务/序列风险），并给出可执行的前 3 年过渡执行清单。',
                              '# Personal 45-Year FIRE Stress Test (ThesisForge)\n- Capital: $capStr (\$${_capitalUsd.round()}) | Spend: $spendStr/yr (${swrPct.toStringAsFixed(2)}% SWR)\n- Bear -20% Guardrails: $_flexBearSpend | Tax: $_taxMode\n- 45Y Survival: Balanced Shield ${shieldSurv.toStringAsFixed(1)}% vs SCHD ${schdSurv.toStringAsFixed(1)}% vs 100% QQQ ${qqqSurv.toStringAsFixed(1)}%\n- Interactive Link: $shareUrl\n\nStress-test the biggest hidden risks in this plan (sequence risk, inflation, tax drag) and give a concrete 3-year transition playbook.',
                            );
                            await Clipboard.setData(ClipboardData(text: prompt));
                            fireTelemetryEvent('copy_for_claude', tab: 'plan', detail: gradeLetter);
                            if (!context.mounted) return;
                            ScaffoldMessenger.maybeOf(context)?.showSnackBar(
                              SnackBar(
                                duration: const Duration(seconds: 2),
                                content: Text(
                                  context.tr('已复制退休方案与提示词，直接发给 Claude！', 'Copied FIRE plan & prompt for Claude!'),
                                ),
                              ),
                            );
                          },
                          icon: const Icon(Icons.auto_awesome_rounded, size: 14),
                          label: Text(
                            context.tr('喂给 Claude', 'Ask Claude'),
                            style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800),
                          ),
                        ),
                        FilledButton.tonalIcon(
                          key: const ValueKey('fire-export-share-card'),
                          style: FilledButton.styleFrom(
                            backgroundColor: CinemaColors.sky.withValues(alpha: 0.16),
                            foregroundColor: CinemaColors.sky,
                            padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
                            minimumSize: const Size(0, 32),
                          ),
                          onPressed: _exportingPng
                              ? null
                              : () async {
                                  setState(() => _exportingPng = true);
                                  final ok = await exportCinemaWidgetToPng(
                                    _shareCardKey,
                                    'thesisforge-retirement-grade-$gradeLetter.png',
                                  );
                                  fireTelemetryEvent('fire_grade_export', tab: 'plan', detail: gradeLetter);
                                  fireTelemetryEvent('share_card_export', tab: 'plan');
                                  if (!context.mounted) return;
                                  setState(() => _exportingPng = false);
                                  ScaffoldMessenger.maybeOf(context)?.showSnackBar(
                                    SnackBar(
                                      content: Text(
                                        ok
                                            ? context.tr('已导出 $gradeLetter 级退休体检卡 PNG（无按钮纯净版）', 'Exported clean Grade $gradeLetter PNG Card')
                                            : context.tr('当前环境不支持直接下载图片', 'PNG export requires browser'),
                                      ),
                                    ),
                                  );
                                },
                          icon: const Icon(Icons.download_rounded, size: 15),
                          label: Text(
                            context.tr('导出体检卡 PNG', 'Save Grade PNG'),
                            style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
                const SizedBox(height: 10),

                // PURE, BUTTON-FREE VIRAL CINEMA KV RETIREMENT GRADE CARD
                RepaintBoundary(
                  key: _shareCardKey,
                  child: CinemaGlassCard(
                    showViewfinderTicks: true,
                    accentBorder: verdictColor.withValues(alpha: 0.44),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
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
                                  CinemaStatusBeacon(label: verdictBadge, color: verdictColor),
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                                    decoration: BoxDecoration(
                                      color: Colors.white.withValues(alpha: 0.05),
                                      borderRadius: BorderRadius.circular(999),
                                      border: Border.all(color: CinemaColors.border),
                                    ),
                                    child: Text(
                                      context.tr(
                                        '本金 $capStr · 提取率 ${swrPct.toStringAsFixed(2)}% · 月花 $monthlyStr',
                                        '$capStr · SWR ${swrPct.toStringAsFixed(2)}% · $monthlyStr/mo',
                                      ),
                                      style: const TextStyle(
                                        color: CinemaColors.muted,
                                        fontSize: 11.5,
                                        fontWeight: FontWeight.w700,
                                        fontFeatures: [FontFeature.tabularFigures()],
                                      ),
                                    ),
                                  ),
                                  if (safeCapShield != null &&
                                      safeCapSchd != null &&
                                      capitalSavedByShield > 40_000)
                                    Container(
                                      key: const ValueKey('fire-viral-capital-saved-pill'),
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 9,
                                        vertical: 4,
                                      ),
                                      decoration: BoxDecoration(
                                        color: CinemaColors.amber.withValues(alpha: 0.14),
                                        borderRadius: BorderRadius.circular(999),
                                        border: Border.all(
                                          color: CinemaColors.amber.withValues(alpha: 0.55),
                                        ),
                                      ),
                                      child: Text(
                                        context.tr(
                                          '比纯吃红利少攒 ${formatCinemaMoney(capitalSavedByShield, currency, usdcny: usdcny, compact: true)}',
                                          'Saves ${formatCinemaMoney(capitalSavedByShield, currency, usdcny: usdcny, compact: true)} vs Dividend',
                                        ),
                                        style: const TextStyle(
                                          color: CinemaColors.amber,
                                          fontSize: 11.5,
                                          fontWeight: FontWeight.w800,
                                          fontFeatures: [FontFeature.tabularFigures()],
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 10),
                            Container(
                              key: const ValueKey('fire-viral-grade-seal'),
                              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                              decoration: BoxDecoration(
                                color: gradeColor.withValues(alpha: 0.14),
                                borderRadius: BorderRadius.circular(11),
                                border: Border.all(
                                  color: gradeColor.withValues(alpha: 0.65),
                                  width: 1.2,
                                ),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Column(
                                    crossAxisAlignment: CrossAxisAlignment.end,
                                    children: [
                                      Text(
                                        context.tr('45年体检评级', '45Y GRADE'),
                                        style: const TextStyle(
                                          color: CinemaColors.muted,
                                          fontSize: 9.5,
                                          fontWeight: FontWeight.w700,
                                          letterSpacing: 0.4,
                                        ),
                                      ),
                                      Text(
                                        '${shieldSurv.toStringAsFixed(1)}%',
                                        style: TextStyle(
                                          color: gradeColor,
                                          fontSize: 11,
                                          fontWeight: FontWeight.w800,
                                          fontFeatures: const [FontFeature.tabularFigures()],
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(width: 9),
                                  Text(
                                    gradeLetter,
                                    style: TextStyle(
                                      color: gradeColor,
                                      fontSize: 26,
                                      fontWeight: FontWeight.w900,
                                      height: 1.0,
                                      letterSpacing: -0.6,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        Text(
                          verdictSummary,
                          style: const TextStyle(
                            color: CinemaColors.text,
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                            height: 1.5,
                          ),
                        ),

                        // Concrete Capital Saved Insight Banner
                        if (safeCapShield != null && safeCapSchd != null && capitalSavedByShield > 40_000) ...[
                          const SizedBox(height: 12),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                            decoration: BoxDecoration(
                              color: CinemaColors.mint.withValues(alpha: 0.09),
                              borderRadius: BorderRadius.circular(11),
                              border: Border.all(color: CinemaColors.mint.withValues(alpha: 0.3)),
                            ),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Icon(Icons.lightbulb_outline_rounded, size: 18, color: CinemaColors.mintGlow),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    context.tr(
                                      '同样按每年花 $spendStr、达到 95% 稳妥线：靠高息红利吃息需要准备约 ${formatCinemaMoney(safeCapSchd, currency, usdcny: usdcny, compact: true)}；换成稳健抗危机组合只需约 ${formatCinemaMoney(safeCapShield, currency, usdcny: usdcny, compact: true)}——足足少攒 ${formatCinemaMoney(capitalSavedByShield, currency, usdcny: usdcny, compact: true)}！',
                                      'To hit 95% safety at $spendStr/yr spend: Dividend SCHD requires ${formatCinemaMoney(safeCapSchd, currency, usdcny: usdcny, compact: true)}, whereas Balanced Shield needs only ${formatCinemaMoney(safeCapShield, currency, usdcny: usdcny, compact: true)} — saving ${formatCinemaMoney(capitalSavedByShield, currency, usdcny: usdcny, compact: true)} of required nest egg.',
                                    ),
                                    style: const TextStyle(
                                      color: CinemaColors.mintGlow,
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w600,
                                      height: 1.45,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                        const SizedBox(height: 14),

                        // 3 Plain-Language Portfolio Strategy Comparison Cards
                        LayoutBuilder(
                          builder: (context, constraints) {
                            final cols = constraints.maxWidth >= 760 ? 3 : 1;
                            final tileW = (constraints.maxWidth - (cols - 1) * 10) / cols;
                            return Wrap(
                              spacing: 10,
                              runSpacing: 10,
                              children: [
                                SizedBox(
                                  width: tileW,
                                  child: _strategyCompareCard(
                                    context,
                                    title: context.tr('稳健抗危机组合（推荐）', 'Balanced Shield (Recommended)'),
                                    badge: context.tr('胜出 +${edgeVsSchd.toStringAsFixed(1)}%', '+${edgeVsSchd.toStringAsFixed(1)} pp'),
                                    composition: context.tr(
                                      '买什么：67.5% 纳指 QQQ + 20% 趋势对冲 CTA + 12.5% 抗通胀美债',
                                      'Holds: 67.5% QQQ + 20% Managed Futures CTA + 12.5% US TIPS',
                                    ),
                                    survivalPct: shieldSurv,
                                    note: context.tr(
                                      '大跌时靠 CTA 与美债续命不割肉，牛市靠成长股跑赢通胀',
                                      'CTA & TIPS pay bills during crashes so equities never sell at bottoms',
                                    ),
                                    accent: CinemaColors.mintGlow,
                                    recommended: true,
                                  ),
                                ),
                                SizedBox(
                                  width: tileW,
                                  child: _strategyCompareCard(
                                    context,
                                    title: context.tr('高息红利吃息方案', 'High-Dividend Income (SCHD)'),
                                    badge: _taxMode == 'wht30'
                                        ? context.tr('30% 股息税', '30% WHT')
                                        : context.tr('10% 股息税', '10% WHT'),
                                    composition: context.tr(
                                      '买什么：100% 高股息红利 ETF（按年扣税并提取生活费）',
                                      'Holds: 100% High-Dividend Equity ETF (after dividend tax)',
                                    ),
                                    survivalPct: schdSurv,
                                    note: context.tr(
                                      '看似波动小，但股息税损耗叠加长期滞胀会逐步吃穿本金',
                                      'Feels calm early on, but dividend tax drag & inflation erode principal',
                                    ),
                                    accent: schdSurv >= 85 ? CinemaColors.sky : CinemaColors.amber,
                                  ),
                                ),
                                SizedBox(
                                  width: tileW,
                                  child: _strategyCompareCard(
                                    context,
                                    title: context.tr('纯股票硬扛方案', 'All-Stock Growth (100% QQQ)'),
                                    badge: context.tr('差 ${edgeVsQqq >= 0 ? '-' : '+'}${edgeVsQqq.abs().toStringAsFixed(1)}%', '${edgeVsQqq >= 0 ? '-' : '+'}${edgeVsQqq.abs().toStringAsFixed(1)} pp'),
                                    composition: context.tr(
                                      '买什么：100% 纳斯达克 100（无对冲、无债券防线）',
                                      'Holds: 100% Nasdaq-100 (zero crash hedge, zero bond ballast)',
                                    ),
                                    survivalPct: qqqSurv,
                                    note: context.tr(
                                      '牛市涨得猛，但刚退休撞上股灾被迫低位卖股极易提前花光',
                                      'High upside in bulls, but forced selling in early crashes causes ruin',
                                    ),
                                    accent: CinemaColors.coral,
                                  ),
                                ),
                              ],
                            );
                          },
                        ),
                        const SizedBox(height: 12),
                        Container(
                          padding: const EdgeInsets.only(top: 9),
                          decoration: const BoxDecoration(
                            border: Border(top: BorderSide(color: CinemaColors.border)),
                          ),
                          child: Row(
                            children: [
                              const Icon(Icons.verified_outlined, size: 13, color: CinemaColors.mintGlow),
                              const SizedBox(width: 6),
                              Expanded(
                                child: Text(
                                  context.tr(
                                    'thesisforge.tech · 50 年真指数 (1976–2026) 1 万次蒙特卡洛退休压测 · 免费开放终端',
                                    'thesisforge.tech · 50Y Real-Index (1976–2026) 10,000-Path Stress Test · Free Open Terminal',
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    color: CinemaColors.faint,
                                    fontSize: 10.5,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                            ],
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
        const SizedBox(height: 14),

        // 3. HISTORICAL CRASH REPLAY (Normalized 100% Baseline + Log Scale + Real Scorecard!)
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
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        context.tr(
                          '历史大股灾实景考验：如果刚退休第二天就撞上暴跌…',
                          'Real Historical Crash Replay: What If You Retired the Day Before a Crash?',
                        ),
                        style: const TextStyle(
                          color: CinemaColors.text,
                          fontSize: 14.5,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        context.tr(
                          '纵轴以「退休首日本金 = 100%」为基准并采用对数刻度，清晰看清头 10 年最危险的生死低谷（已扣真实通胀）',
                          'Normalized to Starting Capital = 100% on a log scale so early-decade survival troughs stay crystal clear (inflation-adjusted)',
                        ),
                        style: const TextStyle(color: CinemaColors.faint, fontSize: 11.5),
                      ),
                    ],
                  ),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      for (final ep in const [
                        ('dotcom_2000', '2000 科网崩盘', '2000 Dot-Com'),
                        ('gfc_2007', '2007 金融危机', '2007 GFC'),
                        ('stag_1976', '1976 大滞胀', '1976 Stagflation'),
                        ('infl_2022', '2022 股债双杀', '2022 Dual-Kill'),
                      ])
                        InkWell(
                          borderRadius: BorderRadius.circular(8),
                          onTap: () => setState(() => _selectedCrisis = ep.$1),
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                            decoration: BoxDecoration(
                              color: _selectedCrisis == ep.$1
                                  ? CinemaColors.mint.withValues(alpha: 0.2)
                                  : Colors.white.withValues(alpha: 0.04),
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(
                                color: _selectedCrisis == ep.$1
                                    ? CinemaColors.mint.withValues(alpha: 0.55)
                                    : CinemaColors.border,
                              ),
                            ),
                            child: Text(
                              context.tr(ep.$2, ep.$3),
                              style: TextStyle(
                                color: _selectedCrisis == ep.$1
                                    ? CinemaColors.mintGlow
                                    : CinemaColors.muted,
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
              const SizedBox(height: 12),

              // Crisis Real-Time 4-Strategy Scorecard (Instant takeaway before even reading the curve!)
              LayoutBuilder(
                builder: (context, constraints) {
                  final cols = constraints.maxWidth >= 700 ? 4 : 2;
                  final tileW = (constraints.maxWidth - (cols - 1) * 8) / cols;
                  return Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      _crisisMiniCard(
                        context,
                        width: tileW,
                        title: context.tr('稳健组合 (推荐)', 'Balanced Shield'),
                        node: asMap(crisisModes['M4']),
                        accent: CinemaColors.mintGlow,
                      ),
                      _crisisMiniCard(
                        context,
                        width: tileW,
                        title: context.tr('高息红利 SCHD', 'Dividend SCHD'),
                        node: asMap(crisisModes['SCHD']),
                        accent: CinemaColors.sky,
                      ),
                      _crisisMiniCard(
                        context,
                        width: tileW,
                        title: context.tr('纯股票 QQQ', '100% QQQ'),
                        node: asMap(crisisModes['M0']),
                        accent: CinemaColors.lilac,
                      ),
                      _crisisMiniCard(
                        context,
                        width: tileW,
                        title: context.tr('纯现金存款', '100% Cash'),
                        node: asMap(crisisModes['CASH']),
                        accent: CinemaColors.coral,
                      ),
                    ],
                  );
                },
              ),
              const SizedBox(height: 12),

              // Crystal-Clear Log-Scale Normalized Trajectory Chart
              Container(
                padding: const EdgeInsets.fromLTRB(10, 12, 10, 8),
                decoration: BoxDecoration(
                  color: CinemaColors.glassSubtle,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: CinemaColors.border),
                ),
                child: SizedBox(
                  height: 225,
                  child: CustomPaint(
                    painter: _NormalizedCrisisLogPainter(
                      crisis: crisis,
                      isZh: context.language == AppLanguage.zh,
                    ),
                    size: const Size(double.infinity, 225),
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),

        // 4. Collapsible Clickable Full Reference Table (Collapsed by Default so UI stays clean!)
        CinemaGlassCard(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              InkWell(
                borderRadius: BorderRadius.circular(10),
                onTap: () => setState(() => _showFullGrid = !_showFullGrid),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Row(
                    children: [
                      const Icon(Icons.grid_on_rounded, size: 17, color: CinemaColors.sky),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          context.tr(
                            '展开完整「本金 × 年开销」45 年存活率速查表（点击任意格子直接代入）',
                            'Expand Full Capital x Spend 45Y Lookup Grid (Click any cell to apply)',
                          ),
                          style: const TextStyle(
                            color: CinemaColors.text,
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      Icon(
                        _showFullGrid
                            ? Icons.keyboard_arrow_up_rounded
                            : Icons.keyboard_arrow_down_rounded,
                        color: CinemaColors.muted,
                      ),
                    ],
                  ),
                ),
              ),
              if (_showFullGrid) ...[
                const SizedBox(height: 12),
                if (wide)
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: _buildClickableHeatmap(
                          context,
                          title: context.tr('稳健抗危机组合（推荐）', 'Balanced Shield (QQQ+CTA+TIPS)'),
                          matrix: shieldMatrix,
                          colsUsd: colsUsd,
                          rowsSpendUsd: rowsSpendUsd,
                          currency: currency,
                          usdcny: usdcny,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: _buildClickableHeatmap(
                          context,
                          title: context.tr('对照 · 高息红利 SCHD', 'Comparison · Dividend SCHD'),
                          matrix: schdMatrix,
                          colsUsd: colsUsd,
                          rowsSpendUsd: rowsSpendUsd,
                          currency: currency,
                          usdcny: usdcny,
                        ),
                      ),
                    ],
                  )
                else ...[
                  _buildClickableHeatmap(
                    context,
                    title: context.tr('稳健抗危机组合（推荐）', 'Balanced Shield (QQQ+CTA+TIPS)'),
                    matrix: shieldMatrix,
                    colsUsd: colsUsd,
                    rowsSpendUsd: rowsSpendUsd,
                    currency: currency,
                    usdcny: usdcny,
                  ),
                  const SizedBox(height: 12),
                  _buildClickableHeatmap(
                    context,
                    title: context.tr('对照 · 高息红利 SCHD', 'Comparison · Dividend SCHD'),
                    matrix: schdMatrix,
                    colsUsd: colsUsd,
                    rowsSpendUsd: rowsSpendUsd,
                    currency: currency,
                    usdcny: usdcny,
                  ),
                ],
              ],
            ],
          ),
        ),
      ],
    );
  }

  Widget _strategyCompareCard(
    BuildContext context, {
    required String title,
    required String badge,
    required String composition,
    required double survivalPct,
    required String note,
    required Color accent,
    bool recommended = false,
  }) {
    final frac = (survivalPct / 100).clamp(0.02, 1.0);
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: recommended ? accent.withValues(alpha: 0.08) : CinemaColors.glassSubtle,
        borderRadius: BorderRadius.circular(13),
        border: Border.all(
          color: recommended ? accent.withValues(alpha: 0.5) : CinemaColors.border,
          width: recommended ? 1.2 : 1,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: recommended ? accent : CinemaColors.text,
                    fontSize: 13.5,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              const SizedBox(width: 6),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                decoration: BoxDecoration(
                  color: accent.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  badge,
                  style: TextStyle(
                    color: accent,
                    fontSize: 10.5,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            composition,
            style: const TextStyle(color: CinemaColors.muted, fontSize: 11.5, height: 1.35),
          ),
          const SizedBox(height: 10),
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Text(
                '${survivalPct.toStringAsFixed(1)}%',
                style: TextStyle(
                  color: accent,
                  fontSize: 26,
                  fontWeight: FontWeight.w900,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
              const SizedBox(width: 6),
              Text(
                context.tr('45 年不花光概率', '45Y survival'),
                style: const TextStyle(color: CinemaColors.faint, fontSize: 11),
              ),
            ],
          ),
          const SizedBox(height: 6),
          ClipRRect(
            borderRadius: BorderRadius.circular(999),
            child: Container(
              height: 6,
              color: Colors.white.withValues(alpha: 0.08),
              alignment: Alignment.centerLeft,
              child: FractionallySizedBox(
                widthFactor: frac,
                child: Container(color: accent),
              ),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            note,
            style: const TextStyle(color: CinemaColors.faint, fontSize: 11, height: 1.35),
          ),
        ],
      ),
    );
  }

  Widget _crisisMiniCard(
    BuildContext context, {
    required double width,
    required String title,
    required Map<String, dynamic> node,
    required Color accent,
  }) {
    final survived = node['survived'] == true;
    final ruinYr = node['ruin_yr'];
    final minPct = number(node['min_real_pct_init']);
    final finalM = number(node['final_real_usd']) / 1e6;
    final initM = 1.49178;
    final mult = initM > 0 ? finalM / initM : 0.0;

    return SizedBox(
      width: width,
      child: Container(
        padding: const EdgeInsets.all(11),
        decoration: BoxDecoration(
          color: CinemaColors.glassSubtle,
          borderRadius: BorderRadius.circular(11),
          border: Border.all(
            color: survived ? CinemaColors.border : CinemaColors.coral.withValues(alpha: 0.55),
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 8,
                  height: 8,
                  decoration: BoxDecoration(color: accent, shape: BoxShape.circle),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: CinemaColors.text,
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              survived
                  ? context.tr('全程存活 · 期末 ${mult.toStringAsFixed(2)}×', 'Survived · ${mult.toStringAsFixed(2)}x end')
                  : context.tr(
                      '第 ${number(ruinYr).toStringAsFixed(1)} 年花光归零',
                      'Broke in Yr ${number(ruinYr).toStringAsFixed(1)}',
                    ),
              style: TextStyle(
                color: survived ? accent : CinemaColors.coral,
                fontSize: 13.5,
                fontWeight: FontWeight.w800,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
            const SizedBox(height: 3),
            Text(
              survived
                  ? context.tr('最惨低谷剩本金 ${minPct.toStringAsFixed(0)}%', 'Worst trough: ${minPct.toStringAsFixed(0)}% left')
                  : context.tr('退休中途现金流彻底断裂', 'Ran out of money mid-retirement'),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(color: CinemaColors.faint, fontSize: 10.5),
            ),
          ],
        ),
      ),
    );
  }

  // =========================================================================
  // MODE 2: PAYDAY / NEW DEPOSIT ALLOCATOR ("这笔新钱怎么投？")
  // =========================================================================
  Widget _buildPaydayDepositPlanner(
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

    final rawEqUsd = number(alloc['equityUsd']);
    final rawCtaUsd = number(alloc['ctaUsd']);
    final rawDebtUsd = number(alloc['repayDebtUsd']);
    final rawTipsUsd = number(alloc['tipsUsd']);

    final double eqUsd;
    final double ctaUsd;
    final double debtUsd;
    final double tipsUsd;
    if (_allocTemplate == 'balanced_80_20') {
      eqUsd = _depositUsd * 0.80;
      ctaUsd = 0;
      debtUsd = 0;
      tipsUsd = _depositUsd * 0.20;
    } else if (_allocTemplate == 'growth_cta') {
      eqUsd = _depositUsd * 0.675;
      ctaUsd = _depositUsd * 0.20;
      debtUsd = 0;
      tipsUsd = _depositUsd * 0.125;
    } else {
      eqUsd = rawEqUsd;
      ctaUsd = rawCtaUsd;
      debtUsd = rawDebtUsd;
      tipsUsd = rawTipsUsd;
    }
    final totalAlloc = math.max(1.0, eqUsd + ctaUsd + debtUsd + tipsUsd);

    final depositPresets = currency == AppCurrency.cny
        ? <(String, double)>[
            ('¥3万', 30_000 / usdcny),
            ('¥5万', 50_000 / usdcny),
            ('¥10万', 100_000 / usdcny),
            ('¥30万', 300_000 / usdcny),
          ]
        : <(String, double)>[
            ('\$5k', 5_000),
            ('\$10k', 10_000),
            ('\$25k', 25_000),
            ('\$50k', 50_000),
          ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // 1. Clean 3-Step Life-Stage Input Card
        CinemaGlassCard(
          key: const ValueKey('v5-lifecycle-module'),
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
                    context.tr(
                      '填一下当前家底与本次新入金，系统结合今日美股实时估值自动给出分配清单',
                      'Enter your current stage & new cash — get an instant allocation split calibrated to today\'s live market',
                    ),
                    style: const TextStyle(
                      color: CinemaColors.text,
                      fontSize: 13.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      _lifeStagePresetChip(
                        context.tr('30岁 · 攒钱初期', 'Age 30 · Early Saver'),
                        age: 30,
                        retire: 55,
                        eq: 80_000,
                        cta: 10_000,
                        debt: 0,
                        sav: 45_000,
                      ),
                      _lifeStagePresetChip(
                        context.tr('38岁 · 资产加速期', 'Age 38 · Mid Growth'),
                        age: 38,
                        retire: 52,
                        eq: 350_000,
                        cta: 50_000,
                        debt: 40_000,
                        sav: 70_000,
                      ),
                      _lifeStagePresetChip(
                        context.tr('50岁 · 准退休防线', 'Age 50 · Near Retire'),
                        age: 50,
                        retire: 55,
                        eq: 1_200_000,
                        cta: 180_000,
                        debt: 0,
                        sav: 35_000,
                      ),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 14),
              LayoutBuilder(
                builder: (context, constraints) {
                  final cols = constraints.maxWidth >= 700 ? 3 : 1;
                  final itemW = (constraints.maxWidth - (cols - 1) * 16) / cols;
                  return Wrap(
                    spacing: 16,
                    runSpacing: 8,
                    children: [
                      SizedBox(
                        width: itemW,
                        child: Row(
                          children: [
                            Expanded(
                              child: _ageStepper(
                                context.tr('当前', 'Age'),
                                _age.round(),
                                20,
                                68,
                                (v) {
                                  setState(() {
                                    _age = v.toDouble();
                                    if (_retireAge <= _age) _retireAge = _age + 3;
                                  });
                                  unawaited(_evaluateV5());
                                },
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: _ageStepper(
                                context.tr('退休', 'Retire'),
                                _retireAge.round(),
                                math.max(35, _age.round() + 1),
                                75,
                                (v) {
                                  setState(() => _retireAge = v.toDouble());
                                  unawaited(_evaluateV5());
                                },
                              ),
                            ),
                          ],
                        ),
                      ),
                      SizedBox(
                        width: itemW,
                        child: _v5Slider(
                          context.tr('已有股票 / 指数仓位', 'Existing Equity Holdings'),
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
                          context.tr('已有对冲 CTA 仓位', 'Existing CTA Hedge'),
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
                          context.tr('总负债（融资 + 场外贷）', 'Total Debt (Margin + Loans)'),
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
                          context.tr('每年还能新攒多少钱', 'Annual New Savings'),
                          formatCinemaMoney(_annualSavingsUsd, currency, usdcny: usdcny, compact: true),
                          _annualSavingsUsd,
                          5_000,
                          300_000,
                          (v) => setState(() => _annualSavingsUsd = v),
                        ),
                      ),
                      SizedBox(
                        width: itemW,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            _v5Slider(
                              context.tr('今天准备新投入多少钱', 'New Deposit Today'),
                              formatCinemaMoney(_depositUsd, currency, usdcny: usdcny, compact: true),
                              _depositUsd,
                              500,
                              100_000,
                              (v) => setState(() => _depositUsd = v),
                              highlightColor: CinemaColors.mintGlow,
                            ),
                            Wrap(
                              spacing: 5,
                              children: depositPresets.map((dp) {
                                return InkWell(
                                  borderRadius: BorderRadius.circular(6),
                                  onTap: () {
                                    setState(() => _depositUsd = dp.$2.clamp(500, 100_000));
                                    _evaluateV5();
                                  },
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                                    decoration: BoxDecoration(
                                      color: Colors.white.withValues(alpha: 0.06),
                                      borderRadius: BorderRadius.circular(6),
                                    ),
                                    child: Text(
                                      dp.$1,
                                      style: const TextStyle(
                                        color: CinemaColors.mintGlow,
                                        fontSize: 10.5,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ),
                                );
                              }).toList(),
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
        ),
        const SizedBox(height: 14),

        // 2. BIG HUMAN ACTION RECEIPT ("这笔钱今天建议这样分")
        if (_v5Result != null)
          CinemaGlassCard(
            showViewfinderTicks: true,
            accentBorder: CinemaColors.mint.withValues(alpha: 0.42),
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
                        '这笔 ${formatCinemaMoney(_depositUsd, currency, usdcny: usdcny)} 今天建议这样分配',
                        'Suggested Split for Today\'s ${formatCinemaMoney(_depositUsd, currency, usdcny: usdcny)}',
                      ),
                      style: const TextStyle(
                        color: CinemaColors.text,
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    CinemaStatusBeacon(
                      label: gates['phase2Active'] == true
                          ? context.tr('准退休稳健阶段 · 严控无杠杆', 'Near-Retire Stage · Zero Margin')
                          : context.tr('财富积累阶段 · 储蓄造血强劲', 'Accumulation Stage · Growth Focus'),
                      color: gates['phase2Active'] == true ? CinemaColors.amber : CinemaColors.mintGlow,
                      compact: true,
                    ),
                  ],
                ),
                const SizedBox(height: 12),

                // Proportional Visual Split Bar (Apple Storage / Stripe Breakdown style)
                ClipRRect(
                  borderRadius: BorderRadius.circular(10),
                  child: SizedBox(
                    height: 18,
                    child: Row(
                      children: [
                        if (eqUsd > 0)
                          Expanded(
                            flex: math.max(1, (eqUsd / totalAlloc * 1000).round()),
                            child: Container(color: CinemaColors.mintGlow),
                          ),
                        if (ctaUsd > 0)
                          Expanded(
                            flex: math.max(1, (ctaUsd / totalAlloc * 1000).round()),
                            child: Container(color: CinemaColors.sky),
                          ),
                        if (debtUsd > 0)
                          Expanded(
                            flex: math.max(1, (debtUsd / totalAlloc * 1000).round()),
                            child: Container(color: CinemaColors.amber),
                          ),
                        if (tipsUsd > 0)
                          Expanded(
                            flex: math.max(1, (tipsUsd / totalAlloc * 1000).round()),
                            child: Container(color: CinemaColors.lilac),
                          ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 12),

                const SizedBox(height: 10),
                CinemaSegmentedTabs(
                  selected: _allocTemplate,
                  items: [
                    (
                      id: 'v5',
                      icon: Icons.auto_awesome_outlined,
                      label: context.tr('高阶 V5 动态阀门 (推荐)', 'V5 Dynamic Valve'),
                    ),
                    (
                      id: 'growth_cta',
                      icon: Icons.shield_outlined,
                      label: context.tr('成长+CTA 防守 (67.5/20/12.5)', 'Growth+CTA Shield'),
                    ),
                    (
                      id: 'balanced_80_20',
                      icon: Icons.balance_outlined,
                      label: context.tr('宽基稳健 (80/20 股债)', 'Classic 80/20'),
                    ),
                  ],
                  onSelected: (tpl) => setState(() => _allocTemplate = tpl),
                ),
                const SizedBox(height: 12),

                // Active Buy-List Buckets (> $1 only) + 1-line collapsed summary for $0 buckets!
                Builder(
                  builder: (context) {
                    final allBuckets = <({
                      String title,
                      String subtitle,
                      double amountUsd,
                      Color accent,
                    })>[
                      (
                        title: context.tr('买核心股指', 'Buy Core Equities'),
                        subtitle: 'QQQ / XNAS.L',
                        amountUsd: eqUsd,
                        accent: CinemaColors.mintGlow,
                      ),
                      (
                        title: context.tr('买趋势对冲', 'Buy CTA Hedge'),
                        subtitle: 'DBMF / KMLM',
                        amountUsd: ctaUsd,
                        accent: CinemaColors.sky,
                      ),
                      (
                        title: context.tr('先还债降杠杆', 'Repay Debt First'),
                        subtitle: context.tr('削减融资利息', 'Cut margin drag'),
                        amountUsd: debtUsd,
                        accent: CinemaColors.amber,
                      ),
                      (
                        title: context.tr('买抗通胀美债', 'Buy 30Y US TIPS'),
                        subtitle: context.tr('锁定真实利率', 'Lock real yield'),
                        amountUsd: tipsUsd,
                        accent: CinemaColors.lilac,
                      ),
                    ];
                    final activeBuckets =
                        allBuckets.where((b) => b.amountUsd > 1).toList();
                    final skippedBuckets =
                        allBuckets.where((b) => b.amountUsd <= 1).toList();

                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        LayoutBuilder(
                          builder: (context, constraints) {
                            final cols = math.min(
                              math.max(1, activeBuckets.length),
                              constraints.maxWidth >= 680 ? 4 : 2,
                            );
                            final tileW =
                                (constraints.maxWidth - (cols - 1) * 8) / cols;
                            return Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              children: activeBuckets
                                  .map(
                                    (b) => _allocBucketCard(
                                      width: tileW,
                                      title: b.title,
                                      subtitle: b.subtitle,
                                      amountUsd: b.amountUsd,
                                      pct: b.amountUsd / totalAlloc * 100,
                                      accent: b.accent,
                                      currency: currency,
                                      usdcny: usdcny,
                                    ),
                                  )
                                  .toList(),
                            );
                          },
                        ),
                        if (skippedBuckets.isNotEmpty) ...[
                          const SizedBox(height: 8),
                          Text(
                            '${context.tr('本期无需配置 (\$0)：', 'No allocation needed today (\$0): ')}${skippedBuckets.map((b) => b.title).join(' · ')}',
                            style: const TextStyle(
                              color: CinemaColors.faint,
                              fontSize: 11,
                            ),
                          ),
                        ],
                      ],
                    );
                  },
                ),
                const SizedBox(height: 14),

                // Plain-Language Explanation Box
                Container(
                  padding: const EdgeInsets.all(13),
                  decoration: BoxDecoration(
                    color: CinemaColors.glassSubtle,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: CinemaColors.border),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        context.tr(text(plan['headlineZh']), text(plan['headlineEn'])),
                        style: const TextStyle(
                          color: CinemaColors.text,
                          fontSize: 13.5,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        context.tr(text(plan['reasonZh']), text(plan['reasonEn'])),
                        style: const TextStyle(
                          color: CinemaColors.muted,
                          fontSize: 12.5,
                          height: 1.5,
                        ),
                      ),
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 14,
                        runSpacing: 6,
                        children: [
                          _beforeAfterChip(
                            context.tr('总净资产', 'Net Worth'),
                            '${formatCinemaMoney(number(bs['navConsolidatedUsd']), currency, usdcny: usdcny, compact: true)} → ${formatCinemaMoney(number(post['navConsolidatedUsd']), currency, usdcny: usdcny, compact: true)}',
                          ),
                          _beforeAfterChip(
                            context.tr('合并杠杆', 'Total Leverage'),
                            '${number(bs['levTotal']).toStringAsFixed(2)}x → ${number(post['levTotal']).toStringAsFixed(2)}x',
                          ),
                          _beforeAfterChip(
                            context.tr('CTA 防守占比', 'CTA Weight'),
                            '${number(bs['ctaWeightPct']).toStringAsFixed(1)}% → ${number(post['ctaWeightPct']).toStringAsFixed(1)}%',
                          ),
                          _beforeAfterChip(
                            context.tr('年储蓄造血率', 'Savings / Wealth'),
                            '${number(bs['iwConsPct']).toStringAsFixed(1)}% / ${context.tr('年', 'yr')}',
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 10),

                // Collapsible Risk Checkpoints (Zero jargon clutter on top!)
                InkWell(
                  borderRadius: BorderRadius.circular(8),
                  onTap: () => setState(() => _showRiskChecks = !_showRiskChecks),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Row(
                      children: [
                        const Icon(Icons.verified_user_outlined, size: 15, color: CinemaColors.muted),
                        const SizedBox(width: 6),
                        Text(
                          context.tr('查看底层 4 项实时风控体检结果', 'Inspect 4 Live Risk-Gate Checks'),
                          style: const TextStyle(
                            color: CinemaColors.muted,
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const Spacer(),
                        Icon(
                          _showRiskChecks
                              ? Icons.keyboard_arrow_up_rounded
                              : Icons.keyboard_arrow_down_rounded,
                          size: 18,
                          color: CinemaColors.muted,
                        ),
                      ],
                    ),
                  ),
                ),
                if (_showRiskChecks) ...[
                  const SizedBox(height: 8),
                  _riskCheckLine(
                    ok: number(bs['levTotal']) <= number(gates['effectiveLevCap']),
                    textStr: context.tr(
                      '安全杠杆体检：当前合并杠杆 ${number(bs['levTotal']).toStringAsFixed(2)}x，安全上限 ${number(gates['effectiveLevCap']).toStringAsFixed(2)}x',
                      'Leverage check: current ${number(bs['levTotal']).toStringAsFixed(2)}x vs safe ceiling ${number(gates['effectiveLevCap']).toStringAsFixed(2)}x',
                    ),
                  ),
                  _riskCheckLine(
                    ok: gates['dualGateOk'] == true,
                    textStr: gates['dualGateOk'] == true
                        ? context.tr('估值与利率双门：当前具备温和加仓性价比', 'Valuation & rates gate: healthy risk premium')
                        : context.tr('估值与利率双门：当前美股现金溢价或实际利率偏紧，严禁新借融资', 'Valuation & rates gate: tight real yield/ERP — no new margin borrowing'),
                  ),
                  _riskCheckLine(
                    ok: gates['extremeValveActive'] != true,
                    textStr: gates['extremeValveActive'] == true
                        ? context.tr('高估值减仓阀门已触发：每月可调拨最多 3% 权益换入 CTA 锁定收益', 'High-valuation trim valve active: may rotate up to 3%/mo equity into CTA')
                        : context.tr('高估值减仓阀门待机：暂无需主动减持核心股票', 'High-valuation trim valve on standby: hold core equities'),
                  ),
                  _riskCheckLine(
                    ok: gates['tipsNegativeCarry'] != true,
                    textStr: gates['tipsNegativeCarry'] == true
                        ? context.tr('美债利差拦截：当前融资利率高于美债收益，禁止借钱买债', 'TIPS spread guard: margin APR exceeds bond yield — blocked')
                        : context.tr('抗通胀美债通道正常：未发现负利差套利风险', 'TIPS spread guard: no negative carry detected'),
                  ),
                ],
              ],
            ),
          )
        else if (_evaluatingV5)
          const Center(
            child: Padding(
              padding: EdgeInsets.all(20),
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
          ),
      ],
    );
  }

  Widget _lifeStagePresetChip(
    String label, {
    required double age,
    required double retire,
    required double eq,
    required double cta,
    required double debt,
    required double sav,
  }) {
    final active = (_age - age).abs() <= 1 && (_equityUsd - eq).abs() < 25_000;
    return InkWell(
      borderRadius: BorderRadius.circular(999),
      onTap: () {
        setState(() {
          _age = age;
          _retireAge = retire;
          _equityUsd = eq;
          _ctaUsd = cta;
          _debtUsd = debt;
          _annualSavingsUsd = sav;
        });
        _evaluateV5();
      },
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: active
              ? CinemaColors.sky.withValues(alpha: 0.2)
              : Colors.white.withValues(alpha: 0.05),
          borderRadius: BorderRadius.circular(999),
          border: Border.all(
            color: active ? CinemaColors.sky.withValues(alpha: 0.55) : CinemaColors.border,
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            color: active ? CinemaColors.sky : CinemaColors.muted,
            fontSize: 11,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
    );
  }

  Widget _allocBucketCard({
    required double width,
    required String title,
    required String subtitle,
    required double amountUsd,
    required double pct,
    required Color accent,
    required AppCurrency currency,
    required double usdcny,
  }) {
    final active = amountUsd > 1;
    return SizedBox(
      width: width,
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: active ? accent.withValues(alpha: 0.08) : CinemaColors.glassSubtle,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: active ? accent.withValues(alpha: 0.45) : CinemaColors.border,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 8,
                  height: 8,
                  decoration: BoxDecoration(
                    color: active ? accent : CinemaColors.faint,
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: CinemaColors.text,
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              formatCinemaMoney(amountUsd, currency, usdcny: usdcny),
              style: TextStyle(
                color: active ? accent : CinemaColors.faint,
                fontSize: 18,
                fontWeight: FontWeight.w900,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
            const SizedBox(height: 2),
            Text(
              active ? '${pct.toStringAsFixed(0)}% · $subtitle' : subtitle,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(color: CinemaColors.faint, fontSize: 10.5),
            ),
          ],
        ),
      ),
    );
  }

  Widget _beforeAfterChip(String label, String val) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text('$label: ', style: const TextStyle(color: CinemaColors.faint, fontSize: 11.5)),
        Text(
          val,
          style: const TextStyle(
            color: CinemaColors.text,
            fontSize: 11.5,
            fontWeight: FontWeight.w700,
            fontFeatures: [FontFeature.tabularFigures()],
          ),
        ),
      ],
    );
  }

  Widget _riskCheckLine({required bool ok, required String textStr}) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            ok ? Icons.check_circle_outline_rounded : Icons.info_outline_rounded,
            size: 15,
            color: ok ? CinemaColors.mintGlow : CinemaColors.amber,
          ),
          const SizedBox(width: 7),
          Expanded(
            child: Text(
              textStr,
              style: const TextStyle(color: CinemaColors.muted, fontSize: 12, height: 1.4),
            ),
          ),
        ],
      ),
    );
  }

  // =========================================================================
  // SHARED CONTROLS & CLICKABLE HEATMAP
  // =========================================================================
  Widget _currentWealthSlider(
    BuildContext context,
    AppCurrency currency,
    double usdcny,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              context.tr('当前已有净资产（连 IBKR 自动读）', 'Current Net Worth (Auto-reads IBKR)'),
              style: const TextStyle(
                color: CinemaColors.muted,
                fontSize: 12.2,
                fontWeight: FontWeight.w600,
              ),
            ),
            InkWell(
              borderRadius: BorderRadius.circular(7),
              onTap: () => unawaited(
                _editNumericDialog(
                  title: context.tr('输入当前净资产', 'Enter Current Net Worth'),
                  currentUsd: _currentWealthUsd,
                  minUsd: 10_000,
                  maxUsd: 20_000_000,
                  onApplyUsd: (v) => setState(() => _currentWealthUsd = v),
                ),
              ),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  color: CinemaColors.sky.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(7),
                  border: Border.all(
                    color: CinemaColors.sky.withValues(alpha: 0.35),
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      formatCinemaMoney(
                        _currentWealthUsd,
                        currency,
                        usdcny: usdcny,
                        compact: true,
                      ),
                      style: const TextStyle(
                        color: CinemaColors.sky,
                        fontSize: 15.5,
                        fontWeight: FontWeight.w900,
                        fontFeatures: [FontFeature.tabularFigures()],
                      ),
                    ),
                    const SizedBox(width: 4),
                    const Icon(Icons.edit_outlined, size: 12, color: CinemaColors.sky),
                  ],
                ),
              ),
            ),
          ],
        ),
        Slider(
          value: _currentWealthUsd.clamp(50_000, 3_000_000),
          min: 50_000,
          max: 3_000_000,
          divisions: 59,
          activeColor: CinemaColors.sky,
          onChanged: (v) => setState(() => _currentWealthUsd = v),
        ),
      ],
    );
  }

  Widget _annualDepositSlider(
    BuildContext context,
    AppCurrency currency,
    double usdcny,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              context.tr('今年 / 每年计划入金', 'Annual Deposit Plan'),
              style: const TextStyle(
                color: CinemaColors.muted,
                fontSize: 12.2,
                fontWeight: FontWeight.w600,
              ),
            ),
            InkWell(
              borderRadius: BorderRadius.circular(7),
              onTap: () => unawaited(
                _editNumericDialog(
                  title: context.tr('输入年度入金计划', 'Enter Annual Deposit Plan'),
                  currentUsd: _annualSavingsUsd,
                  minUsd: 0,
                  maxUsd: 1_000_000,
                  onApplyUsd: (v) => setState(() => _annualSavingsUsd = v),
                ),
              ),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  color: CinemaColors.mintGlow.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(7),
                  border: Border.all(
                    color: CinemaColors.mintGlow.withValues(alpha: 0.35),
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      '${formatCinemaMoney(_annualSavingsUsd, currency, usdcny: usdcny, compact: true)}/${context.tr('年', 'yr')}',
                      style: const TextStyle(
                        color: CinemaColors.mintGlow,
                        fontSize: 15.5,
                        fontWeight: FontWeight.w900,
                        fontFeatures: [FontFeature.tabularFigures()],
                      ),
                    ),
                    const SizedBox(width: 4),
                    const Icon(
                      Icons.edit_outlined,
                      size: 12,
                      color: CinemaColors.mintGlow,
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
        Slider(
          value: _annualSavingsUsd.clamp(0, 300_000),
          min: 0,
          max: 300_000,
          divisions: 60,
          activeColor: CinemaColors.mintGlow,
          onChanged: (v) => setState(() => _annualSavingsUsd = v),
        ),
      ],
    );
  }

  Widget _capitalSlider(
    BuildContext context,
    AppCurrency currency,
    double usdcny, {
    double? autoSafeCapUsd,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 6,
          runSpacing: 4,
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  context.tr('退休目标本金', 'Retirement Target'),
                  style: const TextStyle(color: CinemaColors.muted, fontSize: 12.2, fontWeight: FontWeight.w600),
                ),
                if (autoSafeCapUsd != null && autoSafeCapUsd > 0) ...[
                  const SizedBox(width: 6),
                  InkWell(
                    borderRadius: BorderRadius.circular(999),
                    onTap: () => setState(
                      () => _capitalUsd = autoSafeCapUsd.clamp(200_000, 6_000_000),
                    ),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                      decoration: BoxDecoration(
                        color: CinemaColors.mintGlow.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(
                          color: CinemaColors.mintGlow.withValues(alpha: 0.4),
                        ),
                      ),
                      child: Text(
                        context.tr('95%安全线', '95% Safe'),
                        style: const TextStyle(
                          color: CinemaColors.mintGlow,
                          fontSize: 9.8,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ),
                ],
              ],
            ),
            InkWell(
              borderRadius: BorderRadius.circular(7),
              onTap: () => unawaited(
                _editNumericDialog(
                  title: context.tr('输入退休本金', 'Enter Retirement Capital'),
                  currentUsd: _capitalUsd,
                  minUsd: 200_000,
                  maxUsd: 10_000_000,
                  onApplyUsd: (v) => setState(() => _capitalUsd = v),
                ),
              ),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  color: CinemaColors.mintGlow.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(7),
                  border: Border.all(
                    color: CinemaColors.mintGlow.withValues(alpha: 0.35),
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      formatCinemaMoney(_capitalUsd, currency, usdcny: usdcny, compact: true),
                      style: const TextStyle(
                        color: CinemaColors.mintGlow,
                        fontSize: 15.5,
                        fontWeight: FontWeight.w900,
                        fontFeatures: [FontFeature.tabularFigures()],
                      ),
                    ),
                    const SizedBox(width: 4),
                    const Icon(Icons.edit_outlined, size: 12, color: CinemaColors.mintGlow),
                  ],
                ),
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
              context.tr('每年生活总花销（随通胀涨）', 'Annual Living Spend (Real)'),
              style: const TextStyle(color: CinemaColors.muted, fontSize: 12.5, fontWeight: FontWeight.w600),
            ),
            InkWell(
              borderRadius: BorderRadius.circular(7),
              onTap: () => unawaited(
                _editNumericDialog(
                  title: context.tr('输入每年生活总花销', 'Enter Annual Living Spend'),
                  currentUsd: _annualSpendUsd,
                  minUsd: 15_000,
                  maxUsd: 500_000,
                  onApplyUsd: (v) => setState(() => _annualSpendUsd = v),
                ),
              ),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  color: CinemaColors.amber.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(7),
                  border: Border.all(
                    color: CinemaColors.amber.withValues(alpha: 0.35),
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      '${formatCinemaMoney(_annualSpendUsd, currency, usdcny: usdcny, compact: true)} / ${context.tr('年', 'yr')}',
                      style: const TextStyle(
                        color: CinemaColors.amber,
                        fontSize: 16,
                        fontWeight: FontWeight.w900,
                        fontFeatures: [FontFeature.tabularFigures()],
                      ),
                    ),
                    const SizedBox(width: 4),
                    const Icon(Icons.edit_outlined, size: 12, color: CinemaColors.amber),
                  ],
                ),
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

  Widget _v5Slider(
    String label,
    String valueText,
    double value,
    double min,
    double max,
    ValueChanged<double> onChanged, {
    Color highlightColor = CinemaColors.sky,
  }) {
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
              style: TextStyle(
                color: highlightColor == CinemaColors.mintGlow
                    ? CinemaColors.mintGlow
                    : CinemaColors.text,
                fontSize: 12.5,
                fontWeight: FontWeight.w800,
                fontFeatures: const [FontFeature.tabularFigures()],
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
            activeColor: highlightColor,
            onChanged: onChanged,
            onChangeEnd: (_) => _evaluateV5(),
          ),
        ),
      ],
    );
  }

  Widget _buildClickableHeatmap(
    BuildContext context, {
    required String title,
    required List<List<double>> matrix,
    required List<double> colsUsd,
    required List<double> rowsSpendUsd,
    required AppCurrency currency,
    required double usdcny,
  }) {
    final activeCol = _closestIndex(colsUsd, _capitalUsd);
    final activeRow = _closestIndex(rowsSpendUsd, _annualSpendUsd);

    Color cellColor(double pct) {
      if (pct >= 90) return const Color(0x405CE0B5);
      if (pct >= 80) return const Color(0x383BB89B);
      if (pct >= 65) return const Color(0x38F2BC60);
      return const Color(0x40EC7B8A);
    }

    Color cellText(double pct) {
      if (pct >= 90) return CinemaColors.mintGlow;
      if (pct >= 80) return const Color(0xFFA7F3D0);
      if (pct >= 65) return CinemaColors.amber;
      return CinemaColors.coral;
    }

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: CinemaColors.glassSubtle,
        borderRadius: BorderRadius.circular(12),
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
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minWidth: 380, maxWidth: 580),
              child: Column(
                children: [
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
                          for (var c = 0; c < matrix[r].length && c < colsUsd.length; c++)
                            Expanded(
                              child: InkWell(
                                borderRadius: BorderRadius.circular(7),
                                onTap: () {
                                  setState(() {
                                    _capitalUsd = colsUsd[c];
                                    _annualSpendUsd = rowsSpendUsd[r];
                                  });
                                },
                                child: Container(
                                  margin: const EdgeInsets.symmetric(horizontal: 2),
                                  padding: const EdgeInsets.symmetric(vertical: 8),
                                  decoration: BoxDecoration(
                                    color: cellColor(matrix[r][c]),
                                    borderRadius: BorderRadius.circular(7),
                                    border: (r == activeRow && c == activeCol)
                                        ? Border.all(color: Colors.white, width: 1.5)
                                        : null,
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
                            ),
                        ],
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
}

/// Crystal-Clear Log-Scale Normalized Crisis Trajectory Painter:
/// Starting Capital = 100% (horizontal reference line) so early-decade troughs & ruin events
/// are immediately visible instead of being crushed flat by late-decade compounding!
class _NormalizedCrisisLogPainter extends CustomPainter {
  _NormalizedCrisisLogPainter({required this.crisis, required this.isZh});
  final Map<String, dynamic> crisis;
  final bool isZh;

  @override
  void paint(Canvas canvas, Size size) {
    List<double> extractNormPct(dynamic modeNode) {
      final m = asMap(modeNode);
      final raw = m['real_traj_m'];
      if (raw is! List || raw.isEmpty) return const [];
      final nums = raw.map(number).toList();
      final base = nums.first > 0 ? nums.first : 1.49178;
      return nums.map((v) => math.max(0.0, v / base * 100.0)).toList();
    }

    final modes = asMap(crisis['modes']);
    final shield = extractNormPct(modes['M4']);
    final schd = extractNormPct(modes['SCHD']);
    final qqq = extractNormPct(modes['M0']);
    final cash = extractNormPct(modes['CASH']);
    if (shield.length < 2) return;

    const padL = 48.0;
    const padR = 14.0;
    const padT = 26.0;
    const padB = 24.0;
    final w = math.max(10.0, size.width - padL - padR);
    final h = math.max(10.0, size.height - padT - padB);

    final all = [...shield, ...schd, ...qqq, ...cash];
    final maxPct = math.max(180.0, all.reduce(math.max) * 1.15);

    // Smooth log1p mapping so 0% (ruin), 50% (halved), 100% (principal intact), 200%, 500%+ are all clear!
    double logMap(double pct) => math.log(1.0 + math.max(0.0, pct) / 25.0);
    final maxL = logMap(maxPct);
    double yOf(double pct) => padT + h - (logMap(pct) / math.max(0.1, maxL)) * h;
    double xOf(int i, int n) => padL + (i / math.max(1, n - 1)) * w;

    // Horizontal log-scale ticks
    final ticks = <double>[0, 50, 100, 200, 500, 1000]
        .where((t) => t <= maxPct * 1.05)
        .toList();
    final gridPaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.07)
      ..strokeWidth = 0.8;

    for (final t in ticks) {
      final y = yOf(t);
      if (t == 100) {
        // Highlighted 100% Starting Principal line
        paintCinemaGlowSeries(
          canvas,
          [Offset(padL, y), Offset(padL + w, y)],
          CinemaColors.amber.withValues(alpha: 0.85),
          strokeWidth: 1.1,
          dashed: true,
          terminalDot: false,
        );
        _paintText(canvas, '100%', Offset(4, y - 6), CinemaColors.amber, 9.5, bold: true);
        paintCinemaRefPill(
          canvas,
          isZh ? '初始本金保本线 (100%)' : 'Starting Principal (100%)',
          Offset(padL + 6, math.max(padT + 2, y - 18)),
          CinemaColors.amber,
        );
      } else if (t == 0) {
        canvas.drawLine(
          Offset(padL, y),
          Offset(padL + w, y),
          Paint()
            ..color = CinemaColors.coral.withValues(alpha: 0.45)
            ..strokeWidth = 1.0,
        );
        _paintText(canvas, '0%', Offset(10, y - 6), CinemaColors.coral, 9.5, bold: true);
      } else {
        canvas.drawLine(Offset(padL, y), Offset(padL + w, y), gridPaint);
        _paintText(canvas, '${t.toInt()}%', Offset(4, y - 6), CinemaColors.faint, 9.5);
      }
    }

    List<Offset> toPts(List<double> arr) => [
      for (var i = 0; i < arr.length; i++) Offset(xOf(i, arr.length), yOf(arr[i])),
    ];

    if (cash.length >= 2) {
      paintCinemaGlowSeries(
        canvas,
        toPts(cash),
        CinemaColors.coral.withValues(alpha: 0.85),
        strokeWidth: 1.4,
        dashed: true,
        terminalDot: false,
      );
    }
    if (qqq.length >= 2) {
      paintCinemaGlowSeries(
        canvas,
        toPts(qqq),
        CinemaColors.lilac,
        strokeWidth: 1.6,
        terminalDot: false,
      );
    }
    if (schd.length >= 2) {
      paintCinemaGlowSeries(
        canvas,
        toPts(schd),
        CinemaColors.sky,
        strokeWidth: 1.9,
      );
    }
    paintCinemaGlowSeries(
      canvas,
      toPts(shield),
      CinemaColors.mintGlow,
      strokeWidth: 2.5,
      fillBottomY: padT + h,
      fillTopAlpha: 0.13,
    );

    // Compact top legend
    _paintText(
      canvas,
      isZh ? '● 稳健组合' : '● Balanced Shield',
      const Offset(padL, 2),
      CinemaColors.mintGlow,
      10.5,
      bold: true,
    );
    _paintText(
      canvas,
      isZh ? '● 高息红利' : '● SCHD',
      Offset(padL + (isZh ? 76 : 114), 2),
      CinemaColors.sky,
      10.5,
      bold: true,
    );
    _paintText(
      canvas,
      isZh ? '● 纯 QQQ' : '● 100% QQQ',
      Offset(padL + (isZh ? 148 : 176), 2),
      CinemaColors.lilac,
      10.5,
      bold: true,
    );
    _paintText(
      canvas,
      isZh ? '┈ 纯现金' : '┈ Cash',
      Offset(padL + (isZh ? 214 : 254), 2),
      CinemaColors.coral,
      10.5,
      bold: true,
    );

    final rawDates = crisis['dates'];
    final dates = rawDates is List ? rawDates : const [];
    if (dates.length >= 2) {
      final mid = (dates.length / 2).floor();
      _paintText(canvas, text(dates.first), Offset(padL, padT + h + 6), CinemaColors.faint, 9.5);
      _paintText(canvas, text(dates[mid]), Offset(padL + w / 2 - 20, padT + h + 6), CinemaColors.faint, 9.5);
      _paintText(canvas, text(dates.last), Offset(padL + w - 46, padT + h + 6), CinemaColors.faint, 9.5);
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
  bool shouldRepaint(covariant _NormalizedCrisisLogPainter oldDelegate) => true;
}
