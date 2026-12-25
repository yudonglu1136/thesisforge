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
    this.onPlanSaved,
    this.refreshRevision = 0,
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
  final ValueChanged<Map<String, dynamic>>? onPlanSaved;
  final int refreshRevision;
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
  double? _matrixAnchorCapUsd;
  double? _matrixAnchorSpendUsd;
  String _taxMode = 'wht10'; // 'wht10' | 'wht30' | 'ucits'
  bool _flexBearSpend = true;
  String _selectedCrisis = 'dotcom_2000';
  bool _exportingPng = false;

  // Mode 2: Payday / New Deposit Allocator & Unified Life-Stage parameters
  double _age = 37;
  double _retireAge = 52;
  double _expectedReturnPct = 10.0;
  double _currentWealthUsd = 450_000;
  double? _liveIbkrNavUsd;
  double? _ytdStartNavUsd;
  double _equityUsd = 300_000;
  double _ctaUsd = 40_000;
  double _tipsUsd = 0;
  double _cashUsd = 0;
  double _ibkrMarginUsd = 0;
  double _offBrokerDebtUsd = 30_000;
  double _annualSavingsUsd = 60_000;
  Map<int, double> _depositScheduleByYear = {};
  int? _depositStopYear;
  double _depositUsd = 10_000;
  bool _syncingToWealth = false;
  bool _loadingIbkr = false;
  bool _ibkrSynced = false;
  String? _ibkrNotice;
  Map<String, dynamic>? _v5Result;
  bool _evaluatingV5 = false;
  int _v5EvalSerial = 0;
  Timer? _v5EvalDebounce;
  Timer? _autoSaveDebounce;
  bool _hasUrlPreviewOverride = false;
  bool _savingCloud = false;
  String? _cloudNotice;
  String _allocTemplate = 'v5'; // 'balanced_80_20' | 'growth_cta' | 'v5'

  @override
  void initState() {
    super.initState();
    if (widget.initialCapitalUsd != null) {
      _capitalUsd = widget.initialCapitalUsd!.clamp(200_000, 20_000_000);
    }
    if (widget.initialSpendUsd != null) {
      _annualSpendUsd = widget.initialSpendUsd!.clamp(15_000, 500_000);
    }
    _matrixAnchorCapUsd = _capitalUsd;
    _matrixAnchorSpendUsd = _annualSpendUsd;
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
    _hasUrlPreviewOverride = hasUrlOverride;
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
    } else if (widget.isAuthenticated &&
        widget.refreshRevision != oldWidget.refreshRevision) {
      _loadSavedCloudProfile();
    }
  }

  @override
  void dispose() {
    _v5EvalDebounce?.cancel();
    _autoSaveDebounce?.cancel();
    super.dispose();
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
      final comp = asMap(ck['completion']);
      final hasIbkr = ck['hasIbkr'] == true;
      final liveNav = nullableNumber(sum['navConsolidatedUsd']);
      final ytdStart = nullableNumber(comp['ytdStartNavUsd']);
      if (mounted) {
        setState(() {
          if (liveNav != null && liveNav >= 5_000) {
            _currentWealthUsd = liveNav.clamp(10_000, 20_000_000);
            _liveIbkrNavUsd = _currentWealthUsd;
          } else if (p['currentWealthUsd'] is num) {
            _currentWealthUsd = (p['currentWealthUsd'] as num).toDouble();
          }
          if (ytdStart != null && ytdStart > 1000) {
            _ytdStartNavUsd = ytdStart;
          }
          if (goals['expectedAnnualReturnPct'] is num) {
            _expectedReturnPct = (goals['expectedAnnualReturnPct'] as num)
                .toDouble()
                .clamp(0.0, 50.0);
          } else if (p['expectedReturnPct'] is num) {
            _expectedReturnPct = (p['expectedReturnPct'] as num)
                .toDouble()
                .clamp(0.0, 50.0);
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
          final rawSched = asMap(
            goals['depositScheduleByYear'] ?? p['depositScheduleByYear'],
          );
          final parsedSched = <int, double>{};
          rawSched.forEach((k, v) {
            final yr = int.tryParse(k);
            final val = nullableNumber(v);
            if (yr != null && val != null && val >= 0) {
              parsedSched[yr] = val;
            }
          });
          _depositScheduleByYear = parsedSched;
          final rawStop = nullableNumber(
            goals['depositStopYear'] ?? p['depositStopYear'],
          );
          _depositStopYear = rawStop?.round();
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
                .clamp(200_000, 20_000_000);
          } else if (p['capitalUsd'] is num) {
            _capitalUsd = (p['capitalUsd'] as num).toDouble().clamp(200_000, 20_000_000);
          }
          _matrixAnchorCapUsd = _capitalUsd;
          _matrixAnchorSpendUsd = _annualSpendUsd;
          if (p['taxMode'] is String) _taxMode = p['taxMode'] as String;
          if (p['guardrailsOn'] is bool) _flexBearSpend = p['guardrailsOn'] as bool;
          if (hasIbkr) {
            final ibkrEq = nullableNumber(sum['equityUsd']) ?? 0;
            final ibkrOpt = math.max(0.0, nullableNumber(sum['optionsUsd']) ?? 0);
            _equityUsd = math.max(0.0, ibkrEq + ibkrOpt);
            _ctaUsd = math.max(0.0, nullableNumber(sum['ctaUsd']) ?? 0);
            _tipsUsd = math.max(0.0, nullableNumber(sum['tipsUsd']) ?? 0);
            _cashUsd = math.max(0.0, nullableNumber(sum['cashUsd']) ?? 0);
            _ibkrMarginUsd = math.max(0.0, nullableNumber(sum['ibkrMarginUsd']) ?? 0);
            _ibkrSynced = true;
            _ibkrNotice = context.tr(
              '已自动读取 IBKR 实盘仓位与融资',
              'Loaded live IBKR positions & margin',
            );
          } else {
            if (p['equityUsd'] is num) _equityUsd = (p['equityUsd'] as num).toDouble();
            if (p['ctaUsd'] is num) _ctaUsd = (p['ctaUsd'] as num).toDouble();
            if (p['tipsUsd'] is num) _tipsUsd = (p['tipsUsd'] as num).toDouble();
            if (p['cashUsd'] is num) _cashUsd = (p['cashUsd'] as num).toDouble();
            if (p['ibkrMarginUsd'] is num) {
              _ibkrMarginUsd = (p['ibkrMarginUsd'] as num).toDouble();
            }
          }
          if (goals['offBrokerDebtUsd'] is num &&
              (goals['offBrokerDebtUsd'] as num) >= 0) {
            _offBrokerDebtUsd = (goals['offBrokerDebtUsd'] as num).toDouble();
          } else if (p['offBrokerDebtUsd'] is num) {
            _offBrokerDebtUsd = (p['offBrokerDebtUsd'] as num).toDouble();
          } else if (p['debtUsd'] is num) {
            _offBrokerDebtUsd = (p['debtUsd'] as num).toDouble();
          }
          if (p['depositUsd'] is num) _depositUsd = (p['depositUsd'] as num).toDouble();
        });
      }
    } catch (_) {}
    unawaited(_evaluateV5());
  }

  Future<void> _importFromIbkr() async {
    if (!widget.isAuthenticated) {
      widget.onRequestLogin();
      return;
    }
    setState(() {
      _loadingIbkr = true;
      _ibkrNotice = null;
    });
    try {
      final ck = await widget.api.getJson('/api/portfolio/wealth-cockpit?refresh=1');
      if (!mounted) return;
      final sum = asMap(ck['summary']);
      final goals = asMap(ck['goals']);
      final hasIbkr = ck['hasIbkr'] == true;
      final ibkrEq = math.max(
        0.0,
        (nullableNumber(sum['equityUsd']) ?? 0) +
            math.max(0.0, nullableNumber(sum['optionsUsd']) ?? 0),
      );
      final ibkrCta = math.max(0.0, nullableNumber(sum['ctaUsd']) ?? 0);
      final ibkrTips = math.max(0.0, nullableNumber(sum['tipsUsd']) ?? 0);
      final ibkrCash = math.max(0.0, nullableNumber(sum['cashUsd']) ?? 0);
      final ibkrMargin = math.max(0.0, nullableNumber(sum['ibkrMarginUsd']) ?? 0);
      final navCons = nullableNumber(sum['navConsolidatedUsd']);

      if (!hasIbkr && (ibkrEq + ibkrCta + ibkrTips + ibkrCash) < 1) {
        setState(() {
          _loadingIbkr = false;
          _ibkrSynced = false;
          _ibkrNotice = context.tr(
            '未检测到已同步的 IBKR 实盘持仓，请先前往「我的财富」连接同步 IBKR，或先手动试算。',
            'No synced IBKR holdings found yet. Connect IBKR in Wealth tab first, or adjust sliders manually.',
          );
        });
        return;
      }

      setState(() {
        _equityUsd = ibkrEq;
        _ctaUsd = ibkrCta;
        _tipsUsd = ibkrTips;
        _cashUsd = ibkrCash;
        _ibkrMarginUsd = ibkrMargin;
        if (navCons != null && navCons >= 5_000) {
          _currentWealthUsd = navCons.clamp(10_000, 20_000_000);
        }
        if (goals['offBrokerDebtUsd'] is num) {
          _offBrokerDebtUsd = (goals['offBrokerDebtUsd'] as num).toDouble();
        }
        _loadingIbkr = false;
        _ibkrSynced = true;
        final asOfStr = text(ck['asOf']);
        _ibkrNotice = context.tr(
          '已一键读取 IBKR 实盘${asOfStr.isNotEmpty ? ' ($asOfStr)' : ''} · 仅保留年龄/年攒钱/场外债/本次入金手动调节',
          'Imported live IBKR book${asOfStr.isNotEmpty ? ' ($asOfStr)' : ''} · personal plan & off-broker debt stay editable',
        );
      });
      fireTelemetryEvent('v5_import_ibkr', tab: 'plan');
      unawaited(_evaluateV5());
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loadingIbkr = false;
        _ibkrNotice = context.tr(
          'IBKR 实盘读取失败，请稍后重试或在「我的财富」确认同步状态。',
          'Could not read IBKR positions right now. Check sync status in Wealth tab.',
        );
      });
    }
  }

  ({
    int currentYear,
    int totalYears,
    int activeDepositYears,
    bool hasCustomSchedule,
    int? firstStopYear,
    int firstPhase2Year,
    int phase2Age,
    int yearsUntilPhase2,
    int deleverageStartYear,
    int shieldBuildStartYear,
    double totalPlannedDepositsUsd,
    double futureDepositsTotalUsd,
    double rawThisYearNavTargetUsd,
    double thisYearNavTargetUsd,
    double nextYearNavTargetUsd,
    bool futureDepositsCoverTarget,
    double projectedRetireNavUsd,
    double requiredCagrPct,
    String urgency,
    String reason,
    List<({
      int year,
      int age,
      double depositUsd,
      double endNavUsd,
      double requiredEndNavUsd,
      double forwardIwPct,
      String phase,
    })> rows,
  }) _computeForwardDepositPlan({
    Map<int, double>? overrideSchedule,
    int? overrideStopYear,
    bool useOverrideStop = false,
  }) {
    final curYr = DateTime.now().year;
    final curAge = _age.round().clamp(18, 85);
    final yrs = math.max(1, math.min(50, _retireAge.round() - curAge));
    final curr = math.max(0.0, _currentWealthUsd);
    final thisYearDep = math.max(0.0, _annualSavingsUsd);
    final expR = _expectedReturnPct.clamp(0.0, 50.0) / 100.0;
    final twExp = math.sqrt(1.0 + expR);
    final target = math.max(10_000.0, _capitalUsd);
    final sched = overrideSchedule ?? _depositScheduleByYear;
    final stopYr = useOverrideStop ? overrideStopYear : _depositStopYear;

    final deposits = <double>[];
    var hasCustom = stopYr != null && stopYr < curYr + yrs;
    for (var y = 0; y < yrs; y++) {
      final calYr = curYr + y;
      double d;
      if (y == 0) {
        d = thisYearDep;
      } else if (sched.containsKey(calYr)) {
        d = math.max(0.0, sched[calYr]!);
      } else if (stopYr != null && calYr >= stopYr) {
        d = 0.0;
      } else {
        d = thisYearDep;
      }
      deposits.add(d);
      if (y > 0 && (d - thisYearDep).abs() > 1.0) hasCustom = true;
    }

    // Exact backward time-weighted present-value glidepath from Target Retirement NAV T:
    // W_{N-1}^* = T;  W_y^* = (W_{y+1}^* - D_{y+1} * sqrt(1 + r)) / (1 + r)
    final reqEndByRow = List<double>.filled(yrs, 0.0);
    reqEndByRow[yrs - 1] = target;
    for (var y = yrs - 2; y >= 0; y--) {
      reqEndByRow[y] = (reqEndByRow[y + 1] - deposits[y + 1] * twExp) / (1.0 + expR);
    }
    final rawThisYearTarget = reqEndByRow[0];
    final thisYearTarget = math.max(0.0, rawThisYearTarget.roundToDouble());
    final nextYearTarget = yrs >= 2
        ? math.max(0.0, reqEndByRow[1].roundToDouble())
        : target.roundToDouble();
    final futureDepCover = rawThisYearTarget <= 0;
    final futureDepTotal = deposits.length > 1
        ? deposits.sublist(1).fold<double>(0.0, (a, b) => a + b)
        : 0.0;

    // Exact dual required CAGR from TODAY's live NAV across remaining future time-weighted deposits:
    // Theorem: curr >= W_0^*(r_exp) <=> requiredCagr <= r_exp
    double fvAt(double r) {
      final twR = math.sqrt(1.0 + r);
      var w = curr;
      if (yrs <= 1) return w * (1.0 + r) + deposits[0] * twR;
      for (var y = 1; y < yrs; y++) {
        w = w * (1.0 + r) + deposits[y] * twR;
      }
      return w;
    }

    double reqR = 0.0;
    if (curr >= target || fvAt(0.0) >= target) {
      reqR = 0.0;
    } else if (fvAt(0.35) <= target) {
      reqR = 0.35;
    } else {
      var lo = 0.0;
      var hi = 0.35;
      for (var i = 0; i < 36; i++) {
        final mid = (lo + hi) / 2;
        if (fvAt(mid) >= target) {
          hi = mid;
        } else {
          lo = mid;
        }
      }
      reqR = hi;
    }

    final rows = <({
      int year,
      int age,
      double depositUsd,
      double endNavUsd,
      double requiredEndNavUsd,
      double forwardIwPct,
      String phase,
    })>[];
    var runningNav = curr;
    int? firstStopYr;
    int? firstP2Yr;
    var p2Reason = 'retire_window_8y';

    for (var y = 0; y < yrs; y++) {
      final calYr = curYr + y;
      final yrAge = curAge + y;
      final dep = deposits[y];
      final nextDep = (y + 1 < yrs) ? deposits[y + 1] : 0.0;
      final endNav = y == 0
          ? curr
          : math.max(0.0, runningNav * (1.0 + expR) + dep * twExp);
      final reqEndNav = math.max(0.0, reqEndByRow[y].roundToDouble());
      final iwThis = runningNav > 0 ? (dep / runningNav) * 100.0 : (dep > 0 ? 100.0 : 0.0);
      final fwdIw = endNav > 0 ? (nextDep / endNav) * 100.0 : 0.0;
      final yrsRemAfter = math.max(0, yrs - (y + 1));

      if (y > 0 && dep <= 0 && firstStopYr == null && thisYearDep > 0) {
        firstStopYr = calYr;
      }

      final isP2Next =
          (y + 1 < yrs && (nextDep <= 0 || fwdIw < 4.0 || yrsRemAfter <= 8)) ||
          (y == 0 && (iwThis < 4.0 || yrs <= 8));
      final isTransNext = !isP2Next && fwdIw < 8.0;

      if (isP2Next && firstP2Yr == null) {
        firstP2Yr = (y == 0 && (iwThis < 4.0 || yrs <= 8)) ? calYr : calYr + 1;
        if (nextDep <= 0 && y + 1 < yrs) {
          p2Reason = 'stop_deposit';
        } else if (fwdIw < 4.0 || (y == 0 && iwThis < 4.0)) {
          p2Reason = 'iw_below_4';
        } else {
          p2Reason = 'retire_window_8y';
        }
      }

      rows.add((
        year: calYr,
        age: yrAge,
        depositUsd: dep,
        endNavUsd: endNav,
        requiredEndNavUsd: reqEndNav,
        forwardIwPct: fwdIw,
        phase: isP2Next ? 'phase2' : (isTransNext ? 'transition' : 'phase1'),
      ));
      runningNav = endNav;
    }

    final effP2 = firstP2Yr ?? (curYr + yrs);
    final yrsToP2 = math.max(0, effP2 - curYr);
    final urgency = yrsToP2 <= 1
        ? 'urgent'
        : (yrsToP2 <= 3 ? 'prepare' : 'on_track');

    return (
      currentYear: curYr,
      totalYears: yrs,
      activeDepositYears: deposits.where((d) => d > 0).length,
      hasCustomSchedule: hasCustom,
      firstStopYear: stopYr ?? firstStopYr,
      firstPhase2Year: effP2,
      phase2Age: curAge + (effP2 - curYr),
      yearsUntilPhase2: yrsToP2,
      deleverageStartYear: math.max(curYr, effP2 - 2),
      shieldBuildStartYear: math.max(curYr, effP2 - 1),
      totalPlannedDepositsUsd: deposits.fold<double>(0.0, (a, b) => a + b),
      futureDepositsTotalUsd: futureDepTotal,
      rawThisYearNavTargetUsd: rawThisYearTarget,
      thisYearNavTargetUsd: thisYearTarget,
      nextYearNavTargetUsd: nextYearTarget,
      futureDepositsCoverTarget: futureDepCover,
      projectedRetireNavUsd: runningNav,
      requiredCagrPct: reqR * 100.0,
      urgency: urgency,
      reason: p2Reason,
      rows: rows,
    );
  }

  ({
    int yearsToRetire,
    double requiredCagrPct,
    double expectedReturnPct,
    double baseStartNavUsd,
    bool usingYtdStart,
    double rawThisYearNavTargetUsd,
    double thisYearNavTargetUsd,
    bool futureDepositsCoverTarget,
    double next12mNavTargetUsd,
    double futureDepositsTotalUsd,
  }) _computeAnnualGlidepath() {
    final fwd = _computeForwardDepositPlan();
    final curr = math.max(0.0, _currentWealthUsd);
    final expPct = _expectedReturnPct.clamp(0.0, 50.0);
    final useYtd = _ytdStartNavUsd != null &&
        _ytdStartNavUsd! > 1000 &&
        _liveIbkrNavUsd != null &&
        (curr - _liveIbkrNavUsd!).abs() < 2000;
    final baseStart = useYtd ? _ytdStartNavUsd! : curr;
    return (
      yearsToRetire: fwd.totalYears,
      requiredCagrPct: fwd.requiredCagrPct,
      expectedReturnPct: expPct,
      baseStartNavUsd: baseStart,
      usingYtdStart: useYtd,
      rawThisYearNavTargetUsd: fwd.rawThisYearNavTargetUsd,
      thisYearNavTargetUsd: fwd.thisYearNavTargetUsd,
      futureDepositsCoverTarget: fwd.futureDepositsCoverTarget,
      next12mNavTargetUsd: fwd.nextYearNavTargetUsd,
      futureDepositsTotalUsd: fwd.futureDepositsTotalUsd,
    );
  }

  Future<void> _editExpectedReturnDialog() async {
    final ctrl = TextEditingController(
      text: _expectedReturnPct.toStringAsFixed(
        _expectedReturnPct == _expectedReturnPct.roundToDouble() ? 0 : 1,
      ),
    );
    await showDialog<void>(
      context: context,
      builder: (dCtx) => AlertDialog(
        backgroundColor: CinemaColors.glassElevated,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: const BorderSide(color: CinemaColors.borderBright),
        ),
        title: Text(
          dCtx.tr('设定预期年化回报率（默认 10%）', 'Set Expected Annual Return (Default 10%)'),
          style: const TextStyle(
            color: CinemaColors.text,
            fontSize: 14.5,
            fontWeight: FontWeight.w800,
          ),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              dCtx.tr(
                '用于结合最终退休目标金额与未来分年时间加权入金，折现反推「今年年底必须达到的 NAV 达标线」。',
                'Discounts your retirement target & future time-weighted deposits back to today to compute your required year-end NAV line.',
              ),
              style: const TextStyle(color: CinemaColors.muted, fontSize: 11.5, height: 1.4),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: ctrl,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              autofocus: true,
              style: const TextStyle(
                color: CinemaColors.text,
                fontSize: 16,
                fontWeight: FontWeight.w800,
              ),
              decoration: InputDecoration(
                suffixText: '% / ${dCtx.tr('年', 'yr')}',
                suffixStyle: const TextStyle(color: CinemaColors.mintGlow, fontWeight: FontWeight.w700),
                filled: true,
                fillColor: CinemaColors.surface1,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(10),
                  borderSide: const BorderSide(color: CinemaColors.border),
                ),
              ),
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final preset in const [6.0, 8.0, 10.0, 12.0, 15.0])
                  InkWell(
                    borderRadius: BorderRadius.circular(8),
                    onTap: () => ctrl.text = preset.toStringAsFixed(0),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                      decoration: BoxDecoration(
                        color: preset == 10.0
                            ? CinemaColors.mintGlow.withValues(alpha: 0.16)
                            : Colors.white.withValues(alpha: 0.06),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(
                          color: preset == 10.0
                              ? CinemaColors.mintGlow.withValues(alpha: 0.45)
                              : CinemaColors.border,
                        ),
                      ),
                      child: Text(
                        preset == 10.0 ? '10% (${dCtx.tr('默认', 'Default')})' : '${preset.toStringAsFixed(0)}%',
                        style: TextStyle(
                          color: preset == 10.0 ? CinemaColors.mintGlow : CinemaColors.muted,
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
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dCtx).pop(),
            child: Text(dCtx.tr('取消', 'Cancel')),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: CinemaColors.mintGlow,
              foregroundColor: const Color(0xFF04120D),
            ),
            onPressed: () {
              final parsed = double.tryParse(ctrl.text.trim().replaceAll('%', ''));
              if (parsed != null && parsed.isFinite) {
                setState(() => _expectedReturnPct = parsed.clamp(0.0, 50.0));
                _scheduleAutoSyncCloudPlan(delayMs: 120);
              }
              Navigator.of(dCtx).pop();
            },
            child: Text(dCtx.tr('应用', 'Apply'), style: const TextStyle(fontWeight: FontWeight.w800)),
          ),
        ],
      ),
    );
  }

  Map<String, dynamic> _serializedDepositSchedule() => {
    for (final e in _depositScheduleByYear.entries)
      e.key.toString(): e.value.round(),
  };

  Map<String, dynamic> _buildPlanSyncMap() {
    final glide = _computeAnnualGlidepath();
    return <String, dynamic>{
      'age': _age.round(),
      'retireAge': math.max(_age.round() + 1, _retireAge.round()),
      'currentNavUsd': _currentWealthUsd,
      'annualDepositUsd': _annualSavingsUsd,
      'depositScheduleByYear': _serializedDepositSchedule(),
      'depositStopYear': _depositStopYear,
      'annualSpendUsd': _annualSpendUsd,
      'targetCapitalUsd': _capitalUsd,
      'expectedAnnualReturnPct': glide.expectedReturnPct,
      'rawThisYearNavTargetUsd': glide.rawThisYearNavTargetUsd,
      'thisYearNavTargetUsd': glide.thisYearNavTargetUsd,
      'futureDepositsCoverTarget': glide.futureDepositsCoverTarget,
      'requiredCagrPct': glide.requiredCagrPct,
      'glidepathCagrPct': glide.expectedReturnPct,
      'offBrokerDebtUsd': _offBrokerDebtUsd,
    };
  }

  Future<void> _persistPlanToCloud({bool notifyWealth = true}) async {
    if (!widget.isAuthenticated) return;
    final planMap = _buildPlanSyncMap();
    final schedJson = _serializedDepositSchedule();
    await Future.wait([
      widget.api.putJson('/api/portfolio/goals', {
        'age': _age.round(),
        'targetRetireAge': math.max(_age.round() + 1, _retireAge.round()),
        'annualDepositTargetUsd': _annualSavingsUsd,
        'monthlyDepositPlanUsd': (_annualSavingsUsd / 12).round(),
        'depositScheduleByYear': schedJson,
        'depositStopYear': _depositStopYear,
        'annualExpenseUsd': _annualSpendUsd,
        'targetRetirementNavUsd': _capitalUsd,
        'expectedAnnualReturnPct': _expectedReturnPct,
        'annualNavTargetUsd': null,
        'offBrokerDebtUsd': _offBrokerDebtUsd,
      }),
      widget.api.putJson('/api/user/saved-fire-profile', {
        'capitalUsd': _capitalUsd,
        'annualSpendUsd': _annualSpendUsd,
        'expectedReturnPct': _expectedReturnPct,
        'taxMode': _taxMode,
        'guardrailsOn': _flexBearSpend,
        'age': _age,
        'retireAge': _retireAge,
        'currentWealthUsd': _currentWealthUsd,
        'equityUsd': _equityUsd,
        'ctaUsd': _ctaUsd,
        'tipsUsd': _tipsUsd,
        'cashUsd': _cashUsd,
        'ibkrMarginUsd': _ibkrMarginUsd,
        'offBrokerDebtUsd': _offBrokerDebtUsd,
        'debtUsd': _offBrokerDebtUsd + _ibkrMarginUsd,
        'annualSavingsUsd': _annualSavingsUsd,
        'depositScheduleByYear': schedJson,
        'depositStopYear': _depositStopYear,
        'depositUsd': _depositUsd,
      }),
    ]);
    if (notifyWealth && mounted) {
      widget.onPlanSaved?.call(planMap);
    }
  }

  void _scheduleAutoSyncCloudPlan({int delayMs = 450}) {
    if (!widget.isAuthenticated || _hasUrlPreviewOverride) return;
    _autoSaveDebounce?.cancel();
    _autoSaveDebounce = Timer(Duration(milliseconds: delayMs), () {
      if (!mounted) return;
      unawaited(
        _persistPlanToCloud(notifyWealth: true).catchError((_) {}),
      );
    });
  }

  Future<void> _syncPlanToWealthNow() async {
    _autoSaveDebounce?.cancel();
    final planMap = _buildPlanSyncMap();
    fireTelemetryEvent('plan_sync_goal', tab: 'plan');
    if (widget.isAuthenticated) {
      setState(() => _syncingToWealth = true);
      try {
        await _persistPlanToCloud(notifyWealth: false);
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
    _autoSaveDebounce?.cancel();
    setState(() {
      _savingCloud = true;
      _cloudNotice = null;
    });
    try {
      await _persistPlanToCloud(notifyWealth: true);
      if (!mounted) return;
      setState(() {
        _savingCloud = false;
        _cloudNotice = context.tr(
          '参数已保存并同步至「我的财富」',
          'Plan saved & synced to Wealth Home',
        );
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _savingCloud = false;
        _cloudNotice = context.tr('保存失败，请重试', 'Could not save plan');
      });
    }
  }

  void _scheduleEvaluateV5() {
    _v5EvalDebounce?.cancel();
    _v5EvalDebounce = Timer(const Duration(milliseconds: 140), () {
      if (mounted) unawaited(_evaluateV5());
    });
  }

  Future<void> _evaluateV5() async {
    _v5EvalDebounce?.cancel();
    final serial = ++_v5EvalSerial;
    setState(() => _evaluatingV5 = true);
    try {
      final res = await widget.api.postJson('/api/public/lifecycle-evaluate', {
        'age': _age.round(),
        'targetRetireAge': math.max(_age.round() + 1, _retireAge.round()),
        'equityUsd': _equityUsd,
        'ctaUsd': _ctaUsd,
        'tipsUsd': _tipsUsd,
        'cashUsd': _cashUsd,
        'ibkrMarginUsd': _ibkrMarginUsd,
        'offBrokerDebtUsd': _offBrokerDebtUsd,
        'annualSavingsUsd': _annualSavingsUsd,
        'depositAmount': _depositUsd,
        'depositCurrency': 'USD',
      });
      if (!mounted || serial != _v5EvalSerial) return;
      setState(() {
        _v5Result = res;
        _evaluatingV5 = false;
      });
      fireTelemetryEvent('lifecycle_calc', tab: 'fire');
    } catch (_) {
      if (!mounted || serial != _v5EvalSerial) return;
      setState(() => _evaluatingV5 = false);
    }
  }

  List<double> _exactHeatmapColsUsd(Map<String, dynamic> hm) {
    final meta = asMap(_fireData?['meta']);
    final baseFx = number(meta['usdcny']);
    final rmbWan = _rawList(hm['nw_rmb_wan']).map(number).toList();
    if (rmbWan.isNotEmpty && baseFx > 0) {
      return rmbWan.map((w) => (w * 10_000.0) / baseFx).toList();
    }
    return _rawList(hm['nw_usd_m']).map((e) => number(e) * 1e6).toList();
  }

  /// Scale-invariant 1D SWR -> 45Y survival curve extracted from the 20 audited
  /// 10,000-path Monte Carlo matrix cells (exact to 0.00% across equal-SWR diagonals).
  List<(double, double)> _buildSwrKnots(
    List<List<double>> matrix,
    List<double> colsUsd,
    List<double> rowsSpendUsd,
  ) {
    final buckets = <int, List<double>>{};
    for (var r = 0; r < matrix.length && r < rowsSpendUsd.length; r++) {
      final spd = rowsSpendUsd[r];
      if (spd <= 0) continue;
      for (var c = 0; c < matrix[r].length && c < colsUsd.length; c++) {
        final cap = colsUsd[c];
        if (cap <= 0) continue;
        final swr = spd / cap;
        final key = (swr * 100000).round();
        buckets.putIfAbsent(key, () => <double>[]).add(matrix[r][c]);
      }
    }
    final knots = <(double, double)>[];
    final sortedKeys = buckets.keys.toList()..sort();
    for (final k in sortedKeys) {
      final vals = buckets[k]!;
      final avg = vals.reduce((a, b) => a + b) / vals.length;
      knots.add((k / 100000.0, avg));
    }
    return knots;
  }

  double _evalSurvivalFromKnots(
    List<(double, double)> knots,
    double capitalUsd,
    double spendUsd, {
    double bonusPct = 0.0,
  }) {
    if (knots.isEmpty) return 0.0;
    if (spendUsd <= 0) return 100.0;
    if (capitalUsd <= 0) return 0.0;
    final swr = spendUsd / capitalUsd;
    double raw;
    if (swr <= knots.first.$1) {
      final t = knots.first.$1 > 0 ? (swr / knots.first.$1) : 1.0;
      raw = 100.0 + (knots.first.$2 - 100.0) * t;
    } else if (swr >= knots.last.$1) {
      if (knots.length >= 2) {
        final p1 = knots[knots.length - 2];
        final p2 = knots.last;
        final slope = (p2.$2 - p1.$2) / math.max(1e-6, p2.$1 - p1.$1);
        raw = p2.$2 + slope * (swr - p2.$1);
      } else {
        raw = knots.last.$2;
      }
    } else {
      raw = knots.last.$2;
      for (var i = 0; i < knots.length - 1; i++) {
        final a = knots[i];
        final b = knots[i + 1];
        if (swr >= a.$1 && swr <= b.$1) {
          final span = b.$1 - a.$1;
          final t = span > 1e-9 ? (swr - a.$1) / span : 0.0;
          raw = a.$2 + (b.$2 - a.$2) * t;
          break;
        }
      }
    }
    return (raw + bonusPct).clamp(0.0, 100.0);
  }

  double _interpolateSurvival(
    List<List<double>> matrix,
    List<double> colsUsd,
    List<double> rowsSpendUsd, {
    double? capitalOverride,
    double? spendOverride,
    double bonusPct = 0.0,
  }) {
    final knots = _buildSwrKnots(matrix, colsUsd, rowsSpendUsd);
    return _evalSurvivalFromKnots(
      knots,
      capitalOverride ?? _capitalUsd,
      spendOverride ?? _annualSpendUsd,
      bonusPct: bonusPct,
    );
  }

  /// Rounds non-center sensitivity axis values cleanly without altering exact center target.
  double _roundNiceAxisUsd(double v, {required bool isSpend}) {
    if (isSpend) {
      if (v >= 200_000) return (v / 5_000).round() * 5_000.0;
      if (v >= 50_000) return (v / 1_000).round() * 1_000.0;
      return (v / 500).round() * 500.0;
    }
    if (v >= 5_000_000) return (v / 100_000).round() * 100_000.0;
    if (v >= 1_000_000) return (v / 50_000).round() * 50_000.0;
    return (v / 25_000).round() * 25_000.0;
  }

  List<double> _centeredAxisUsd(
    double centerUsd,
    List<double> mults, {
    required bool isSpend,
    required double minUsd,
  }) {
    final out = <double>[];
    for (var i = 0; i < mults.length; i++) {
      final m = mults[i];
      if ((m - 1.0).abs() < 1e-6) {
        out.add(centerUsd);
      } else {
        out.add(math.max(minUsd, _roundNiceAxisUsd(centerUsd * m, isSpend: isSpend)));
      }
    }
    return out;
  }

  /// Finds the capital needed to hit `targetPct` survival at the user's current annual spend.
  double? _capitalForTargetSurvival(
    List<List<double>> matrix,
    List<double> colsUsd,
    List<double> rowsSpendUsd,
    double targetPct, {
    double bonusPct = 0,
  }) {
    final knots = _buildSwrKnots(matrix, colsUsd, rowsSpendUsd);
    if (knots.isEmpty || _annualSpendUsd <= 0) return null;
    double evalAtCap(double cap) =>
        _evalSurvivalFromKnots(knots, cap, _annualSpendUsd, bonusPct: bonusPct);
    var lo = math.max(50_000.0, _annualSpendUsd / 0.15);
    var hi = math.max(lo * 2, _annualSpendUsd / 0.005);
    if (evalAtCap(lo) >= targetPct) return lo;
    if (evalAtCap(hi) < targetPct) return hi;
    for (var i = 0; i < 30; i++) {
      final mid = (lo + hi) / 2;
      if (evalAtCap(mid) >= targetPct) {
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
        // Snowball-style Top Horizontal Pill Tag Bar (Splits 4 Plan workflows cleanly — 1 screen = 1 focus!)
        Row(
          children: [
            Expanded(
              child: CinemaSegmentedTabs(
                selected: _mode,
                items: [
                  (
                    id: 'retire',
                    icon: Icons.shield_outlined,
                    label: context.tr('退休与评级', 'Plan & Grade'),
                  ),
                  (
                    id: 'crashes',
                    icon: Icons.trending_down_rounded,
                    label: context.tr('股灾回放', 'Crash Replay'),
                  ),
                  (
                    id: 'matrix',
                    icon: Icons.grid_on_rounded,
                    label: context.tr('安全矩阵', '45Y Matrix'),
                  ),
                  (
                    id: 'deposit',
                    icon: Icons.savings_outlined,
                    label: context.tr('今日入金分流', 'Deposit Split'),
                  ),
                ],
                onSelected: (next) {
                  setState(() => _mode = next);
                  fireTelemetryEvent('planner_mode_switch', tab: 'plan', detail: next);
                  if (next == 'crashes') {
                    fireTelemetryEvent('crash_replay_open', tab: 'plan');
                  } else if (next == 'matrix') {
                    fireTelemetryEvent('safety_matrix_open', tab: 'plan');
                  }
                },
              ),
            ),
            if (wide) ...[
              const SizedBox(width: 10),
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
          ],
        ),
        const SizedBox(height: 14),

        if (_mode == 'deposit')
          _buildPaydayDepositPlanner(context, currency, usdcny, wide)
        else
          _buildRetirementPlanner(context, currency, usdcny, wide),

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
    final colsUsd = _exactHeatmapColsUsd(hm);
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

    final showInputsAndGrade = _mode == 'retire';
    final showCrashReplay = _mode == 'crashes';
    final showMatrixTag = _mode == 'matrix';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (showInputsAndGrade) ...[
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
                            _capitalUsd = pr.$2.clamp(200_000, 20_000_000);
                            _annualSpendUsd = pr.$3.clamp(15_000, 500_000);
                            _matrixAnchorCapUsd = _capitalUsd;
                            _matrixAnchorSpendUsd = _annualSpendUsd;
                          });
                          _syncPlanUrl();
                          _scheduleAutoSyncCloudPlan(delayMs: 250);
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
                          (v) {
                            setState(() {
                              _age = v.toDouble();
                              if (_retireAge <= _age) _retireAge = _age + 1;
                            });
                            _scheduleAutoSyncCloudPlan(delayMs: 450);
                          },
                        ),
                      ),
                      SizedBox(
                        width: cw,
                        child: _ageStepper(
                          context.tr('计划退休年龄', 'Target Retire Age'),
                          _retireAge.round(),
                          math.max(25, _age.round() + 1),
                          85,
                          (v) {
                            setState(() => _retireAge = v.toDouble());
                            _scheduleAutoSyncCloudPlan(delayMs: 450);
                          },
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
                                  glide.futureDepositsCoverTarget
                                      ? context.tr('已提前达标 ✓', 'Ahead ✓')
                                      : thisYearTargetStr,
                                  style: TextStyle(
                                    color: glide.futureDepositsCoverTarget ||
                                            _currentWealthUsd >=
                                                glide.thisYearNavTargetUsd
                                        ? CinemaColors.mintGlow
                                        : CinemaColors.amber,
                                    fontSize: 19,
                                    fontWeight: FontWeight.w900,
                                    fontFeatures: const [FontFeature.tabularFigures()],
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
                                  context.tr('预期年化回报（推算达标线）', 'Expected Return (Target)'),
                                  style: const TextStyle(
                                    color: CinemaColors.muted,
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    InkWell(
                                      borderRadius: BorderRadius.circular(999),
                                      onTap: _expectedReturnPct > 0
                                          ? () {
                                              setState(
                                                () => _expectedReturnPct =
                                                    (_expectedReturnPct - 1.0)
                                                        .clamp(0.0, 50.0),
                                              );
                                              _scheduleAutoSyncCloudPlan(delayMs: 450);
                                            }
                                          : null,
                                      child: const Padding(
                                        padding: EdgeInsets.all(2),
                                        child: Icon(
                                          Icons.remove_circle_outline_rounded,
                                          size: 16,
                                          color: CinemaColors.muted,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 4),
                                    InkWell(
                                      borderRadius: BorderRadius.circular(7),
                                      onTap: () => unawaited(_editExpectedReturnDialog()),
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 8,
                                          vertical: 2,
                                        ),
                                        decoration: BoxDecoration(
                                          color: CinemaColors.mintGlow
                                              .withValues(alpha: 0.14),
                                          borderRadius: BorderRadius.circular(7),
                                          border: Border.all(
                                            color: CinemaColors.mintGlow
                                                .withValues(alpha: 0.42),
                                          ),
                                        ),
                                        child: Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            Text(
                                              '${glide.expectedReturnPct.toStringAsFixed(glide.expectedReturnPct == glide.expectedReturnPct.roundToDouble() ? 0 : 1)}%',
                                              style: const TextStyle(
                                                color: CinemaColors.mintGlow,
                                                fontSize: 17,
                                                fontWeight: FontWeight.w900,
                                                fontFeatures: [
                                                  FontFeature.tabularFigures(),
                                                ],
                                              ),
                                            ),
                                            const SizedBox(width: 3),
                                            const Icon(
                                              Icons.edit_outlined,
                                              size: 11,
                                              color: CinemaColors.mintGlow,
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 4),
                                    InkWell(
                                      borderRadius: BorderRadius.circular(999),
                                      onTap: _expectedReturnPct < 50
                                          ? () {
                                              setState(
                                                () => _expectedReturnPct =
                                                    (_expectedReturnPct + 1.0)
                                                        .clamp(0.0, 50.0),
                                              );
                                              _scheduleAutoSyncCloudPlan(delayMs: 450);
                                            }
                                          : null,
                                      child: const Padding(
                                        padding: EdgeInsets.all(2),
                                        child: Icon(
                                          Icons.add_circle_outline_rounded,
                                          size: 16,
                                          color: CinemaColors.mintGlow,
                                        ),
                                      ),
                                    ),
                                  ],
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
                                    color: glide.requiredCagrPct <= glide.expectedReturnPct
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
                      glide.futureDepositsCoverTarget
                          ? context.tr(
                              '按时退休反推：按最终目标 $capStr、预期年化 ${glide.expectedReturnPct.toStringAsFixed(1)}% 与未来余下 ${math.max(0, glide.yearsToRetire - 1)} 年时间加权入金（共 ${formatCinemaMoney(glide.futureDepositsTotalUsd, currency, usdcny: usdcny, compact: true)}）折现反推 → 未来入金本身已足够达标，今年底底线净值为 \$0（当前 $curWealthStr 已大幅超前进度；明年目标线 ${formatCinemaMoney(glide.next12mNavTargetUsd, currency, usdcny: usdcny, compact: true)}）。',
                              'Backward PV Glidepath: at ${glide.expectedReturnPct.toStringAsFixed(1)}%/yr, your remaining ${math.max(0, glide.yearsToRetire - 1)} yrs of time-weighted deposits (${formatCinemaMoney(glide.futureDepositsTotalUsd, currency, usdcny: usdcny, compact: true)}) alone cover $capStr — required year-end NAV is \$0 (current $curWealthStr is well ahead; next year line ${formatCinemaMoney(glide.next12mNavTargetUsd, currency, usdcny: usdcny, compact: true)}).',
                            )
                          : context.tr(
                              '按时退休反推：从最终退休目标 $capStr 出发，扣除未来 ${math.max(0, glide.yearsToRetire - 1)} 年时间加权入金（共 ${formatCinemaMoney(glide.futureDepositsTotalUsd, currency, usdcny: usdcny, compact: true)}），按目标预期年化 ${glide.expectedReturnPct.toStringAsFixed(1)}% 折现反推 → 今年底需达 $thisYearTargetStr（明年底 ${formatCinemaMoney(glide.next12mNavTargetUsd, currency, usdcny: usdcny, compact: true)}）方可按时退休；当前 $curWealthStr 对应所需年化 ${glide.requiredCagrPct.toStringAsFixed(1)}%/年。',
                              'Backward PV Glidepath: discounting $capStr less ${math.max(0, glide.yearsToRetire - 1)} yrs of future time-weighted deposits (${formatCinemaMoney(glide.futureDepositsTotalUsd, currency, usdcny: usdcny, compact: true)}) at ${glide.expectedReturnPct.toStringAsFixed(1)}%/yr -> you need $thisYearTargetStr by year-end (${formatCinemaMoney(glide.next12mNavTargetUsd, currency, usdcny: usdcny, compact: true)} next yr) to retire on time; current $curWealthStr needs ${glide.requiredCagrPct.toStringAsFixed(1)}%/yr.',
                            ),
                      style: const TextStyle(
                        color: CinemaColors.muted,
                        fontSize: 11.2,
                        height: 1.38,
                      ),
                    ),
                    const SizedBox(height: 8),
                    _buildForwardIwEarlyWarningStrip(context, currency, usdcny),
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
        ], // end showInputsAndGrade

        if (showCrashReplay) ...[
        // 3. LIVE USER-TARGET HISTORICAL CRASH REPLAY (Re-simulated month-by-month with REAL US CPI!)
        Builder(
          builder: (context) {
            final liveReplay = _simulateLiveCrisisReplay(
              episodeKey: _selectedCrisis,
              initCapitalUsd: _capitalUsd,
              annualSpendUsd: _annualSpendUsd,
              flexBearGuard: _flexBearSpend,
              taxMode: _taxMode,
            );
            final endCpiMult = liveReplay.cpiMult.isNotEmpty
                ? liveReplay.cpiMult.last
                : 1.0;
            final cumInflPct = (endCpiMult - 1.0) * 100.0;
            final startSpendStr = formatCinemaMoney(
              _annualSpendUsd,
              currency,
              usdcny: usdcny,
              compact: true,
            );
            final endNomSpendStr = formatCinemaMoney(
              _annualSpendUsd * endCpiMult,
              currency,
              usdcny: usdcny,
              compact: true,
            );
            final taxLabel = _taxMode == 'wht30'
                ? context.tr('红利 30% 预扣税', '30% Div WHT')
                : (_taxMode == 'ucits'
                    ? context.tr('爱尔兰免息税', '0% UCITS Tax')
                    : context.tr('红利 10% 协定税', '10% Treaty WHT'));

            return CinemaGlassCard(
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
                              '历史大股灾实景考验：按你的目标本金与真实通胀逐月回放',
                              'Real Historical Crash Replay: Simulated With Your Target NAV & Real US CPI',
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
                              '每年生活费随当年美国真实 CPI 逐月上涨，纵轴展示扣除通胀后的真实购买力（悬停任意月份查看当年通胀与名义花销）',
                              'Annual spending grows monthly with real historical US CPI; Y-axis shows inflation-adjusted purchasing power (hover any month for CPI & nominal spend)',
                            ),
                            style: const TextStyle(
                              color: CinemaColors.faint,
                              fontSize: 11.5,
                            ),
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
                              onTap: () =>
                                  setState(() => _selectedCrisis = ep.$1),
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 6,
                                ),
                                decoration: BoxDecoration(
                                  color: _selectedCrisis == ep.$1
                                      ? CinemaColors.mint.withValues(alpha: 0.2)
                                      : Colors.white.withValues(alpha: 0.04),
                                  borderRadius: BorderRadius.circular(8),
                                  border: Border.all(
                                    color: _selectedCrisis == ep.$1
                                        ? CinemaColors.mint
                                            .withValues(alpha: 0.55)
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
                  const SizedBox(height: 10),

                  // Inline Target & Real US CPI Inflation Context Strip
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      InkWell(
                        borderRadius: BorderRadius.circular(8),
                        onTap: () => unawaited(
                          _editNumericDialog(
                            title: context.tr(
                              '设定退休目标本金',
                              'Set Retirement Target NAV',
                            ),
                            currentUsd: _capitalUsd,
                            minUsd: 200_000,
                            maxUsd: 20_000_000,
                            onApplyUsd: (v) {
                              setState(() {
                                _capitalUsd = v;
                                _matrixAnchorCapUsd = v;
                              });
                              _syncPlanUrl();
                              _scheduleAutoSyncCloudPlan(delayMs: 120);
                            },
                          ),
                        ),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 9,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: CinemaColors.mintGlow.withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(
                              color: CinemaColors.mintGlow.withValues(alpha: 0.38),
                            ),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                '${context.tr('退休本金', 'Start NAV')} ${formatCinemaMoney(_capitalUsd, currency, usdcny: usdcny, compact: true)}',
                                style: const TextStyle(
                                  color: CinemaColors.mintGlow,
                                  fontSize: 11.2,
                                  fontWeight: FontWeight.w800,
                                  fontFeatures: [FontFeature.tabularFigures()],
                                ),
                              ),
                              const SizedBox(width: 4),
                              const Icon(
                                Icons.edit_outlined,
                                size: 11,
                                color: CinemaColors.mintGlow,
                              ),
                            ],
                          ),
                        ),
                      ),
                      InkWell(
                        borderRadius: BorderRadius.circular(8),
                        onTap: () => unawaited(
                          _editNumericDialog(
                            title: context.tr(
                              '设定首年生活花销（后续随真实通胀涨）',
                              'Set Year-1 Annual Spend (Grows with CPI)',
                            ),
                            currentUsd: _annualSpendUsd,
                            minUsd: 15_000,
                            maxUsd: 500_000,
                            onApplyUsd: (v) {
                              setState(() {
                                _annualSpendUsd = v;
                                _matrixAnchorSpendUsd = v;
                              });
                              _syncPlanUrl();
                              _scheduleAutoSyncCloudPlan(delayMs: 120);
                            },
                          ),
                        ),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 9,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: CinemaColors.amber.withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(
                              color: CinemaColors.amber.withValues(alpha: 0.38),
                            ),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                '${context.tr('首年花销', 'Yr-1 Spend')} $startSpendStr/yr (${swrPct.toStringAsFixed(2)}%)',
                                style: const TextStyle(
                                  color: CinemaColors.amber,
                                  fontSize: 11.2,
                                  fontWeight: FontWeight.w800,
                                  fontFeatures: [FontFeature.tabularFigures()],
                                ),
                              ),
                              const SizedBox(width: 4),
                              const Icon(
                                Icons.edit_outlined,
                                size: 11,
                                color: CinemaColors.amber,
                              ),
                            ],
                          ),
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 9,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: CinemaColors.coral.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(
                            color: CinemaColors.coral.withValues(alpha: 0.36),
                          ),
                        ),
                        child: Text(
                          context.tr(
                            '期间真实美国通胀 +${cumInflPct.toStringAsFixed(1)}% · 年开销 $startSpendStr → $endNomSpendStr/yr',
                            'Real US CPI +${cumInflPct.toStringAsFixed(1)}% · Spend $startSpendStr → $endNomSpendStr/yr',
                          ),
                          style: const TextStyle(
                            color: CinemaColors.coral,
                            fontSize: 11.0,
                            fontWeight: FontWeight.w800,
                            fontFeatures: [FontFeature.tabularFigures()],
                          ),
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.05),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: CinemaColors.border),
                        ),
                        child: Text(
                          '${_flexBearSpend ? context.tr('熊市护栏 -20% 开', 'Bear -20% ON') : context.tr('刚性通胀提取', 'Rigid CPI Spend')} · $taxLabel',
                          style: const TextStyle(
                            color: CinemaColors.muted,
                            fontSize: 10.6,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),

                  // Crisis Real-Time 5-Strategy Scorecard (User's Real Dollars + Multiple + Trough!)
                  LayoutBuilder(
                    builder: (context, constraints) {
                      final isWideFive = constraints.maxWidth >= 900;
                      final heroW = isWideFive
                          ? (constraints.maxWidth - 4 * 8) / 5
                          : constraints.maxWidth;
                      final benchW = isWideFive
                          ? heroW
                          : (constraints.maxWidth - 8) / 2;
                      return Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          _crisisMiniCard(
                            context,
                            width: heroW,
                            title: context.tr(
                              '稳健组合 (推荐)',
                              'Balanced Shield',
                            ),
                            track: liveReplay.shield,
                            initCapitalUsd: _capitalUsd,
                            currency: currency,
                            usdcny: usdcny,
                            accent: CinemaColors.mintGlow,
                          ),
                          _crisisMiniCard(
                            context,
                            width: benchW,
                            title: context.tr(
                              '经典 60/40',
                              'Classic 60/40',
                            ),
                            track: liveReplay.b6040,
                            initCapitalUsd: _capitalUsd,
                            currency: currency,
                            usdcny: usdcny,
                            accent: CinemaColors.amber,
                          ),
                          _crisisMiniCard(
                            context,
                            width: benchW,
                            title: context.tr('高息红利 SCHD', 'Dividend SCHD'),
                            track: liveReplay.schd,
                            initCapitalUsd: _capitalUsd,
                            currency: currency,
                            usdcny: usdcny,
                            accent: CinemaColors.sky,
                          ),
                          _crisisMiniCard(
                            context,
                            width: benchW,
                            title: context.tr('纯股票 QQQ', '100% QQQ'),
                            track: liveReplay.qqq,
                            initCapitalUsd: _capitalUsd,
                            currency: currency,
                            usdcny: usdcny,
                            accent: CinemaColors.lilac,
                          ),
                          _crisisMiniCard(
                            context,
                            width: benchW,
                            title: context.tr('纯现金存款', '100% Cash'),
                            track: liveReplay.cash,
                            initCapitalUsd: _capitalUsd,
                            currency: currency,
                            usdcny: usdcny,
                            accent: CinemaColors.coral,
                          ),
                        ],
                      );
                    },
                  ),
                  const SizedBox(height: 12),

                  // Interactive Log-Scale Real-Dollar Trajectory Chart with Hover CPI + Spend HUD
                  _InteractiveCrisisReplayChart(
                    replay: liveReplay,
                    currency: currency,
                    usdcny: usdcny,
                    isZh: context.language == AppLanguage.zh,
                    height: wide ? 275 : 235,
                  ),
                ],
              ),
            );
          },
        ),
        ], // end showCrashReplay

        if (showMatrixTag) ...[
        // 4. Target-Centered 5x5 Safety Matrix (Dynamically anchored around user's Retirement NAV & Annual Spend!)
        Builder(
          builder: (context) {
            final anchorCap = _matrixAnchorCapUsd ?? _capitalUsd;
            final anchorSpend = _matrixAnchorSpendUsd ?? _annualSpendUsd;
            const capMults = <double>[0.65, 0.80, 1.00, 1.25, 1.50];
            const spendMults = <double>[0.70, 0.85, 1.00, 1.20, 1.40];
            final capTags = <String>[
              '-35%',
              '-20%',
              context.tr('目标', 'Target'),
              '+25%',
              '+50%',
            ];
            final spendTags = <String>[
              '-30%',
              '-15%',
              context.tr('目标', 'Target'),
              '+20%',
              '+40%',
            ];
            final dynColsUsd = _centeredAxisUsd(
              anchorCap,
              capMults,
              isSpend: false,
              minUsd: 100_000,
            );
            final dynRowsSpendUsd = _centeredAxisUsd(
              anchorSpend,
              spendMults,
              isSpend: true,
              minUsd: 10_000,
            );
            final shieldKnots = _buildSwrKnots(shieldMatrix, colsUsd, rowsSpendUsd);
            final schdKnots = _buildSwrKnots(schdMatrix, colsUsd, rowsSpendUsd);
            final dynShieldMatrix = [
              for (final spd in dynRowsSpendUsd)
                [
                  for (final cap in dynColsUsd)
                    _evalSurvivalFromKnots(
                      shieldKnots,
                      cap,
                      spd,
                      bonusPct: ucitsBonus,
                    ),
                ],
            ];
            final dynSchdMatrix = [
              for (final spd in dynRowsSpendUsd)
                [
                  for (final cap in dynColsUsd)
                    _evalSurvivalFromKnots(schdKnots, cap, spd),
                ],
            ];
            final offCenter = (_capitalUsd - anchorCap).abs() > 1000 ||
                (_annualSpendUsd - anchorSpend).abs() > 200;

            return CinemaGlassCard(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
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
                          const Icon(
                            Icons.grid_on_rounded,
                            size: 17,
                            color: CinemaColors.sky,
                          ),
                          const SizedBox(width: 8),
                          Flexible(
                            child: Text(
                              context.tr(
                                '围绕你的退休目标展开 · 45 年存活率矩阵（点击格子模拟偏离情景）',
                                'Target-Centered 45-Year Survival Matrix (Tap any cell to stress-test)',
                              ),
                              style: const TextStyle(
                                color: CinemaColors.text,
                                fontSize: 13.5,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                        ],
                      ),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          InkWell(
                            borderRadius: BorderRadius.circular(8),
                            onTap: () => unawaited(
                              _editNumericDialog(
                                title: context.tr(
                                  '设定退休目标本金',
                                  'Set Retirement Target NAV',
                                ),
                                currentUsd: _capitalUsd,
                                minUsd: 200_000,
                                maxUsd: 20_000_000,
                                onApplyUsd: (v) {
                                  setState(() {
                                    _capitalUsd = v;
                                    _matrixAnchorCapUsd = v;
                                  });
                                  _syncPlanUrl();
                                },
                              ),
                            ),
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 9,
                                vertical: 4,
                              ),
                              decoration: BoxDecoration(
                                color: CinemaColors.mintGlow.withValues(alpha: 0.12),
                                borderRadius: BorderRadius.circular(8),
                                border: Border.all(
                                  color: CinemaColors.mintGlow.withValues(alpha: 0.38),
                                ),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    '${context.tr('退休本金', 'Target NAV')} ${formatCinemaMoney(_capitalUsd, currency, usdcny: usdcny, compact: true)}',
                                    style: const TextStyle(
                                      color: CinemaColors.mintGlow,
                                      fontSize: 11.2,
                                      fontWeight: FontWeight.w800,
                                      fontFeatures: [FontFeature.tabularFigures()],
                                    ),
                                  ),
                                  const SizedBox(width: 4),
                                  const Icon(
                                    Icons.edit_outlined,
                                    size: 11,
                                    color: CinemaColors.mintGlow,
                                  ),
                                ],
                              ),
                            ),
                          ),
                          InkWell(
                            borderRadius: BorderRadius.circular(8),
                            onTap: () => unawaited(
                              _editNumericDialog(
                                title: context.tr(
                                  '设定退休年花销目标',
                                  'Set Annual Living Spend Target',
                                ),
                                currentUsd: _annualSpendUsd,
                                minUsd: 15_000,
                                maxUsd: 500_000,
                                onApplyUsd: (v) {
                                  setState(() {
                                    _annualSpendUsd = v;
                                    _matrixAnchorSpendUsd = v;
                                  });
                                  _syncPlanUrl();
                                },
                              ),
                            ),
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 9,
                                vertical: 4,
                              ),
                              decoration: BoxDecoration(
                                color: CinemaColors.amber.withValues(alpha: 0.12),
                                borderRadius: BorderRadius.circular(8),
                                border: Border.all(
                                  color: CinemaColors.amber.withValues(alpha: 0.38),
                                ),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    '${context.tr('年花', 'Spend')} ${formatCinemaMoney(_annualSpendUsd, currency, usdcny: usdcny, compact: true)}/yr',
                                    style: const TextStyle(
                                      color: CinemaColors.amber,
                                      fontSize: 11.2,
                                      fontWeight: FontWeight.w800,
                                      fontFeatures: [FontFeature.tabularFigures()],
                                    ),
                                  ),
                                  const SizedBox(width: 4),
                                  const Icon(
                                    Icons.edit_outlined,
                                    size: 11,
                                    color: CinemaColors.amber,
                                  ),
                                ],
                              ),
                            ),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: 0.05),
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(color: CinemaColors.border),
                            ),
                            child: Text(
                              'SWR ${swrPct.toStringAsFixed(2)}% · ${context.tr('稳健', 'Shield')} ${shieldSurv.toStringAsFixed(1)}% vs SCHD ${schdSurv.toStringAsFixed(1)}%',
                              style: const TextStyle(
                                color: CinemaColors.muted,
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                fontFeatures: [FontFeature.tabularFigures()],
                              ),
                            ),
                          ),
                          if (offCenter)
                            InkWell(
                              borderRadius: BorderRadius.circular(8),
                              onTap: () => setState(() {
                                _matrixAnchorCapUsd = _capitalUsd;
                                _matrixAnchorSpendUsd = _annualSpendUsd;
                              }),
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 9,
                                  vertical: 4,
                                ),
                                decoration: BoxDecoration(
                                  color: CinemaColors.sky.withValues(alpha: 0.14),
                                  borderRadius: BorderRadius.circular(8),
                                  border: Border.all(
                                    color: CinemaColors.sky.withValues(alpha: 0.45),
                                  ),
                                ),
                                child: Text(
                                  context.tr('以选中项重新居中', 'Re-center here'),
                                  style: const TextStyle(
                                    color: CinemaColors.sky,
                                    fontSize: 11,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  if (wide)
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: _buildClickableHeatmap(
                            context,
                            title: context.tr(
                              '稳健抗危机组合（推荐）',
                              'Balanced Shield (QQQ+CTA+TIPS)',
                            ),
                            matrix: dynShieldMatrix,
                            colsUsd: dynColsUsd,
                            rowsSpendUsd: dynRowsSpendUsd,
                            colDeltaTags: capTags,
                            rowDeltaTags: spendTags,
                            centerCol: 2,
                            centerRow: 2,
                            currency: currency,
                            usdcny: usdcny,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: _buildClickableHeatmap(
                            context,
                            title: context.tr(
                              '对照 · 高息红利 SCHD',
                              'Comparison · Dividend SCHD',
                            ),
                            matrix: dynSchdMatrix,
                            colsUsd: dynColsUsd,
                            rowsSpendUsd: dynRowsSpendUsd,
                            colDeltaTags: capTags,
                            rowDeltaTags: spendTags,
                            centerCol: 2,
                            centerRow: 2,
                            currency: currency,
                            usdcny: usdcny,
                          ),
                        ),
                      ],
                    )
                  else ...[
                    _buildClickableHeatmap(
                      context,
                      title: context.tr(
                        '稳健抗危机组合（推荐）',
                        'Balanced Shield (QQQ+CTA+TIPS)',
                      ),
                      matrix: dynShieldMatrix,
                      colsUsd: dynColsUsd,
                      rowsSpendUsd: dynRowsSpendUsd,
                      colDeltaTags: capTags,
                      rowDeltaTags: spendTags,
                      centerCol: 2,
                      centerRow: 2,
                      currency: currency,
                      usdcny: usdcny,
                    ),
                    const SizedBox(height: 12),
                    _buildClickableHeatmap(
                      context,
                      title: context.tr(
                        '对照 · 高息红利 SCHD',
                        'Comparison · Dividend SCHD',
                      ),
                      matrix: dynSchdMatrix,
                      colsUsd: dynColsUsd,
                      rowsSpendUsd: dynRowsSpendUsd,
                      colDeltaTags: capTags,
                      rowDeltaTags: spendTags,
                      centerCol: 2,
                      centerRow: 2,
                      currency: currency,
                      usdcny: usdcny,
                    ),
                  ],
                ],
              ),
            );
          },
        ),
        ], // end showMatrixTag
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

  /// Exact 1:1 Dart port of the audited Python monthly crash replay engine
  /// (QQQ + CTA + TIPS + Put Alpha + Real Historical US CPI monthly inflation).
  _LiveCrisisReplayResult _simulateLiveCrisisReplay({
    required String episodeKey,
    required double initCapitalUsd,
    required double annualSpendUsd,
    required bool flexBearGuard,
    required String taxMode,
  }) {
    final panel = asMap(_fireData?['monthly_panel']);
    final pDates = _rawList(panel['dates']).map((e) => text(e)).toList();
    final pQqq = _rawList(panel['qqq']).map(number).toList();
    final pSpy = _rawList(panel['spy']).map(number).toList();
    final pBnd = _rawList(panel['bnd']).map(number).toList();
    final pCta = _rawList(panel['cta']).map(number).toList();
    final pTip = _rawList(panel['tip']).map(number).toList();
    final pPut = _rawList(panel['put']).map(number).toList();
    final pCpi = _rawList(panel['cpi']).map(number).toList();
    final schdKey = taxMode == 'wht30'
        ? 'schd_30'
        : (taxMode == 'ucits' ? 'schd_g' : 'schd_10');
    final pSchd = _rawList(panel[schdKey]).map(number).toList();

    final (startYm, endYm) = switch (episodeKey) {
      'gfc_2007' => ('2007-10', '2026-11'),
      'stag_1976' => ('1976-01', '2001-01'),
      'infl_2022' => ('2021-12', '2026-11'),
      _ => ('2000-03', '2026-11'),
    };

    final idxs = <int>[];
    for (var i = 0; i < pDates.length; i++) {
      final d = pDates[i];
      if (d.compareTo(startYm) >= 0 && d.compareTo(endYm) <= 0) {
        idxs.add(i);
      }
    }

    _CrisisTrackReplay fromFallbackNode(Map<String, dynamic> node) {
      final rawM = _rawList(node['real_traj_m']).map(number).toList();
      final base = rawM.isNotEmpty && rawM.first > 0 ? rawM.first : 1.49178;
      final scale = initCapitalUsd / (base * 1e6);
      final traj = rawM.map((m) => math.max(0.0, m * 1e6 * scale)).toList();
      return _CrisisTrackReplay(
        survived: node['survived'] == true,
        ruinYr: nullableNumber(node['ruin_yr']),
        finalRealUsd: number(node['final_real_usd']) * scale,
        minRealUsd: number(node['min_real_usd']) * scale,
        minRealPct: number(node['min_real_pct_init']),
        totalRealWithdrawnUsd: number(node['total_real_withdrawn_usd']) * scale,
        realTrajUsd: traj,
      );
    }

    // Graceful fallback if older backend JSON omits monthly_panel
    if (idxs.length < 2 || pCpi.length != pDates.length) {
      final nightmares = asMap(_fireData?['nightmares']);
      final crisis = asMap(nightmares[episodeKey]);
      final modes = asMap(crisis['modes']);
      final dates = _rawList(crisis['dates']).map((e) => text(e)).toList();
      final cpiM = _rawList(crisis['cpi_mult']).map(number).toList();

      return _LiveCrisisReplayResult(
        initCapitalUsd: initCapitalUsd,
        annualSpendUsd: annualSpendUsd,
        dates: dates,
        cpiMult: cpiM.length == dates.length
            ? cpiM
            : List<double>.filled(dates.length, 1.0),
        guardActive: List<bool>.filled(dates.length, false),
        shield: fromFallbackNode(asMap(modes[flexBearGuard ? 'M4' : 'M3'])),
        b6040: fromFallbackNode(asMap(modes['M1'])),
        schd: fromFallbackNode(asMap(modes[taxMode == 'wht30' ? 'SCHD_WHT30' : 'SCHD'])),
        qqq: fromFallbackNode(asMap(modes['M0'])),
        cash: fromFallbackNode(asMap(modes['CASH'])),
      );
    }

    final n = idxs.length;
    final dates = <String>[startYm, for (final idx in idxs) pDates[idx]];
    final cpiMult = <double>[1.0];
    var cAcc = 1.0;
    for (final idx in idxs) {
      cAcc *= 1.0 + pCpi[idx];
      cpiMult.add(cAcc);
    }

    const txFee = 0.0005;
    const denom = 1.0 - txFee;
    final mBase = annualSpendUsd / 12.0;

    // 1. Balanced Shield (M4 when flexBearGuard else M3: 67.5% QQQ+Put, 20% CTA, 12.5% TIPS)
    final guardActive = List<bool>.filled(n + 1, false);
    _CrisisTrackReplay simFire({required bool isQqqOnly, required bool useGuard}) {
      var wEq = isQqqOnly ? initCapitalUsd : initCapitalUsd * 0.675;
      var wCta = isQqqOnly ? 0.0 : initCapitalUsd * 0.20;
      var wTip = isQqqOnly ? 0.0 : initCapitalUsd * 0.125;
      var cpiCum = 1.0;
      var qqqIdx = 1.0;
      var qqqAth = 1.0;
      var realPeak = initCapitalUsd;
      var inGuard = false;
      var ruined = false;
      var ruinMonth = -1;
      var minReal = initCapitalUsd;
      var totalRealWd = 0.0;
      final traj = List<double>.filled(n + 1, 0.0);
      traj[0] = initCapitalUsd;

      for (var t = 0; t < n; t++) {
        if (ruined) {
          traj[t + 1] = 0.0;
          continue;
        }
        final idx = idxs[t];
        cpiCum *= 1.0 + pCpi[idx];
        qqqIdx *= 1.0 + pQqq[idx];
        if (qqqIdx > qqqAth) qqqAth = qqqIdx;
        final ddQ = qqqIdx / qqqAth - 1.0;

        if (isQqqOnly) {
          wEq *= math.max(0.0, 1.0 + pQqq[idx]);
        } else {
          wEq *= math.max(0.0, 1.0 + pQqq[idx] + pPut[idx]);
          wCta *= math.max(0.0, 1.0 + pCta[idx]);
          wTip *= math.max(0.0, 1.0 + pTip[idx]);
        }

        final navNom = wEq + wCta + wTip;
        final navReal = navNom / cpiCum;
        if (navReal > realPeak) realPeak = navReal;

        var spendMult = 1.0;
        if (useGuard) {
          final curSwr = annualSpendUsd / math.max(navReal, 1.0);
          final realDd = navReal / realPeak - 1.0;
          if (curSwr >= 0.048 ||
              (realDd <= -0.20 && navReal < initCapitalUsd * 1.25)) {
            inGuard = true;
          } else if (inGuard &&
              curSwr <= 0.042 &&
              (realDd >= -0.10 || navReal >= initCapitalUsd * 1.15)) {
            inGuard = false;
          }
          if (inGuard) {
            spendMult = 0.80;
            guardActive[t + 1] = true;
          }
        }

        final reqReal = mBase * spendMult;
        final grossNeed = (reqReal * cpiCum) / denom;
        if (navNom <= grossNeed) {
          wEq = wCta = wTip = 0.0;
          ruined = true;
          ruinMonth = t + 1;
          minReal = 0.0;
          traj[t + 1] = 0.0;
          continue;
        }
        totalRealWd += reqReal;

        if (isQqqOnly) {
          wEq -= grossNeed;
        } else {
          if (ddQ <= -0.10) {
            var rem = grossNeed;
            final tkTip = math.min(wTip, rem);
            wTip -= tkTip;
            rem -= tkTip;
            if (rem > 1e-6) {
              final tkCta = math.min(wCta, rem);
              wCta -= tkCta;
              rem -= tkCta;
            }
            if (rem > 1e-6) {
              wEq = math.max(0.0, wEq - rem);
            }
            final tot = wEq + wCta + wTip;
            if (tot > 0 && ddQ <= -0.25 && (wCta / tot) > 0.30) {
              final ex = math.max(0.0, wCta - tot * 0.25);
              wCta -= ex;
              wEq += ex * denom;
            }
          } else {
            final tot = wEq + wCta + wTip;
            if (tot > 0 && (wEq / tot) > 0.675) {
              final tk = math.min(wEq - tot * 0.675, grossNeed);
              wEq -= tk;
              final rem = grossNeed - tk;
              if (rem > 1e-6) {
                final tot2 = math.max(1e-6, wEq + wCta + wTip);
                wEq -= rem * (wEq / tot2);
                wCta -= rem * (wCta / tot2);
                wTip -= rem * (wTip / tot2);
              }
            } else if (tot > 0) {
              wEq -= grossNeed * (wEq / tot);
              wCta -= grossNeed * (wCta / tot);
              wTip -= grossNeed * (wTip / tot);
            }
            if ((t + 1) % 3 == 0 && ddQ > -0.05) {
              final totQ = wEq + wCta + wTip;
              if (totQ > 0 &&
                  ((wEq / totQ) > 0.705 ||
                      (wTip / totQ) < 0.125 * 0.70 ||
                      (wCta / totQ) < 0.20 * 0.75)) {
                final turn = 0.5 *
                    ((wEq - totQ * 0.675).abs() +
                        (wCta - totQ * 0.20).abs() +
                        (wTip - totQ * 0.125).abs());
                final totNet = math.max(0.0, totQ - turn * txFee);
                wEq = totNet * 0.675;
                wCta = totNet * 0.20;
                wTip = totNet * 0.125;
              }
            }
          }
        }
        final endReal = math.max(0.0, (wEq + wCta + wTip) / cpiCum);
        if (endReal < minReal) minReal = endReal;
        traj[t + 1] = endReal;
      }

      final finalReal = ruined ? 0.0 : math.max(0.0, (wEq + wCta + wTip) / cpiCum);
      return _CrisisTrackReplay(
        survived: !ruined,
        ruinYr: ruined ? ruinMonth / 12.0 : null,
        finalRealUsd: finalReal,
        minRealUsd: minReal,
        minRealPct: initCapitalUsd > 0 ? (minReal / initCapitalUsd * 100.0) : 0.0,
        totalRealWithdrawnUsd: totalRealWd,
        realTrajUsd: traj,
      );
    }

    // 2. Classic 60/40 Stock-Bond Benchmark (60% S&P 500 + 40% US Agg/Treasury, annual rebalance)
    _CrisisTrackReplay sim6040() {
      if (pSpy.length != pDates.length || pBnd.length != pDates.length) {
        final nightmares = asMap(_fireData?['nightmares']);
        final modes = asMap(asMap(nightmares[episodeKey])['modes']);
        return fromFallbackNode(asMap(modes['M1']));
      }
      var wEq = initCapitalUsd * 0.60;
      var wBnd = initCapitalUsd * 0.40;
      var cpiCum = 1.0;
      var ruined = false;
      var ruinMonth = -1;
      var minReal = initCapitalUsd;
      var totalRealWd = 0.0;
      final traj = List<double>.filled(n + 1, 0.0);
      traj[0] = initCapitalUsd;
      for (var t = 0; t < n; t++) {
        if (ruined) {
          traj[t + 1] = 0.0;
          continue;
        }
        final idx = idxs[t];
        cpiCum *= 1.0 + pCpi[idx];
        wEq *= math.max(0.0, 1.0 + pSpy[idx]);
        wBnd *= math.max(0.0, 1.0 + pBnd[idx]);
        final navNom = wEq + wBnd;
        final grossNeed = (mBase * cpiCum) / denom;
        if (navNom <= grossNeed) {
          wEq = wBnd = 0.0;
          ruined = true;
          ruinMonth = t + 1;
          minReal = 0.0;
          traj[t + 1] = 0.0;
          continue;
        }
        totalRealWd += mBase;
        final fEq = wEq / navNom;
        wEq -= grossNeed * fEq;
        wBnd -= grossNeed * (1.0 - fEq);
        if ((t + 1) % 12 == 0) {
          final tot = wEq + wBnd;
          final trade = (wEq - tot * 0.60).abs();
          final totNet = math.max(0.0, tot - trade * txFee);
          wEq = totNet * 0.60;
          wBnd = totNet * 0.40;
        }
        final endReal = math.max(0.0, (wEq + wBnd) / cpiCum);
        if (endReal < minReal) minReal = endReal;
        traj[t + 1] = endReal;
      }
      final finalReal = ruined ? 0.0 : math.max(0.0, (wEq + wBnd) / cpiCum);
      return _CrisisTrackReplay(
        survived: !ruined,
        ruinYr: ruined ? ruinMonth / 12.0 : null,
        finalRealUsd: finalReal,
        minRealUsd: minReal,
        minRealPct: initCapitalUsd > 0 ? (minReal / initCapitalUsd * 100.0) : 0.0,
        totalRealWithdrawnUsd: totalRealWd,
        realTrajUsd: traj,
      );
    }

    // 3. Single-Asset SCHD (Real VEIPX -> VYM -> SCHD splice with selected dividend tax)
    _CrisisTrackReplay simSchd() {
      var w = initCapitalUsd;
      var cpiCum = 1.0;
      var ruined = false;
      var ruinMonth = -1;
      var minReal = initCapitalUsd;
      var totalRealWd = 0.0;
      final traj = List<double>.filled(n + 1, 0.0);
      traj[0] = initCapitalUsd;
      for (var t = 0; t < n; t++) {
        if (ruined) {
          traj[t + 1] = 0.0;
          continue;
        }
        final idx = idxs[t];
        cpiCum *= 1.0 + pCpi[idx];
        w *= math.max(0.0, 1.0 + pSchd[idx]);
        final grossNeed = (mBase * cpiCum) / denom;
        if (w <= grossNeed) {
          w = 0.0;
          ruined = true;
          ruinMonth = t + 1;
          minReal = 0.0;
          traj[t + 1] = 0.0;
          continue;
        }
        totalRealWd += mBase;
        w -= grossNeed;
        final endReal = math.max(0.0, w / cpiCum);
        if (endReal < minReal) minReal = endReal;
        traj[t + 1] = endReal;
      }
      final finalReal = ruined ? 0.0 : math.max(0.0, w / cpiCum);
      return _CrisisTrackReplay(
        survived: !ruined,
        ruinYr: ruined ? ruinMonth / 12.0 : null,
        finalRealUsd: finalReal,
        minRealUsd: minReal,
        minRealPct: initCapitalUsd > 0 ? (minReal / initCapitalUsd * 100.0) : 0.0,
        totalRealWithdrawnUsd: totalRealWd,
        realTrajUsd: traj,
      );
    }

    // 3. Pure Cash Deposit (2.5% nominal bank deposit drained by real US CPI spending)
    _CrisisTrackReplay simCash() {
      final mRate = math.pow(1.025, 1.0 / 12.0).toDouble() - 1.0;
      var w = initCapitalUsd;
      var cpiCum = 1.0;
      var ruined = false;
      var ruinMonth = -1;
      var minReal = initCapitalUsd;
      var totalRealWd = 0.0;
      final traj = List<double>.filled(n + 1, 0.0);
      traj[0] = initCapitalUsd;
      for (var t = 0; t < n; t++) {
        if (ruined) {
          traj[t + 1] = 0.0;
          continue;
        }
        final idx = idxs[t];
        cpiCum *= 1.0 + pCpi[idx];
        w *= 1.0 + mRate;
        final reqNom = mBase * cpiCum;
        if (w <= reqNom) {
          w = 0.0;
          ruined = true;
          ruinMonth = t + 1;
          minReal = 0.0;
          traj[t + 1] = 0.0;
          continue;
        }
        totalRealWd += mBase;
        w -= reqNom;
        final endReal = math.max(0.0, w / cpiCum);
        if (endReal < minReal) minReal = endReal;
        traj[t + 1] = endReal;
      }
      final finalReal = ruined ? 0.0 : math.max(0.0, w / cpiCum);
      return _CrisisTrackReplay(
        survived: !ruined,
        ruinYr: ruined ? ruinMonth / 12.0 : null,
        finalRealUsd: finalReal,
        minRealUsd: minReal,
        minRealPct: initCapitalUsd > 0 ? (minReal / initCapitalUsd * 100.0) : 0.0,
        totalRealWithdrawnUsd: totalRealWd,
        realTrajUsd: traj,
      );
    }

    return _LiveCrisisReplayResult(
      initCapitalUsd: initCapitalUsd,
      annualSpendUsd: annualSpendUsd,
      dates: dates,
      cpiMult: cpiMult,
      guardActive: guardActive,
      shield: simFire(isQqqOnly: false, useGuard: flexBearGuard),
      b6040: sim6040(),
      schd: simSchd(),
      qqq: simFire(isQqqOnly: true, useGuard: false),
      cash: simCash(),
    );
  }

  Widget _crisisMiniCard(
    BuildContext context, {
    required double width,
    required String title,
    required _CrisisTrackReplay track,
    required double initCapitalUsd,
    required AppCurrency currency,
    required double usdcny,
    required Color accent,
  }) {
    final survived = track.survived;
    final mult =
        initCapitalUsd > 0 ? track.finalRealUsd / initCapitalUsd : 0.0;
    final endStr = formatCinemaMoney(
      track.finalRealUsd,
      currency,
      usdcny: usdcny,
      compact: true,
    );
    final troughStr = formatCinemaMoney(
      track.minRealUsd,
      currency,
      usdcny: usdcny,
      compact: true,
    );
    final wdStr = formatCinemaMoney(
      track.totalRealWithdrawnUsd,
      currency,
      usdcny: usdcny,
      compact: true,
    );

    return SizedBox(
      width: width,
      child: Container(
        padding: const EdgeInsets.all(11),
        decoration: BoxDecoration(
          color: CinemaColors.glassSubtle,
          borderRadius: BorderRadius.circular(11),
          border: Border.all(
            color: survived
                ? CinemaColors.border
                : CinemaColors.coral.withValues(alpha: 0.55),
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
                  ? context.tr(
                      '期末 $endStr (${mult.toStringAsFixed(2)}×)',
                      '$endStr (${mult.toStringAsFixed(2)}x)',
                    )
                  : context.tr(
                      '第 ${(track.ruinYr ?? 0).toStringAsFixed(1)} 年花光归零',
                      'Broke in Yr ${(track.ruinYr ?? 0).toStringAsFixed(1)}',
                    ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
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
                  ? context.tr(
                      '低谷 $troughStr (${track.minRealPct.toStringAsFixed(0)}%) · 实提 $wdStr',
                      'Trough $troughStr (${track.minRealPct.toStringAsFixed(0)}%) · Out $wdStr',
                    )
                  : context.tr(
                      '累计实提 $wdStr 后现金流断裂',
                      'Depleted after $wdStr withdrawn',
                    ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: CinemaColors.faint,
                fontSize: 10.3,
                fontFeatures: [FontFeature.tabularFigures()],
              ),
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
    final market = asMap(_v5Result?['market']);
    final plan = asMap(_v5Result?['plan']);
    final alloc = asMap(plan['allocations']);
    final bs = asMap(_v5Result?['balanceSheet']);
    final post = asMap(plan['postDeposit']);

    // Instant client-side exact balance sheet math so I/W & W update with 0ms lag while dragging
    final yearsToRetire = math.max(1, _retireAge.round() - _age.round());
    final grossSecLocal = _equityUsd + _ctaUsd + _tipsUsd;
    final totalDebtLocal = _ibkrMarginUsd + _offBrokerDebtUsd;
    final navIbkrLocal = math.max(1.0, grossSecLocal + _cashUsd - _ibkrMarginUsd);
    final navConsLocal = math.max(1.0, navIbkrLocal - _offBrokerDebtUsd);
    final levTotalLocal = grossSecLocal / navConsLocal;
    final levIbkrLocal = grossSecLocal / navIbkrLocal;
    final iwPctLocal = (_annualSavingsUsd / navConsLocal) * 100.0;
    final ctaPctLocal = (_ctaUsd / navConsLocal) * 100.0;
    final tipsPctLocal = (_tipsUsd / navConsLocal) * 100.0;

    final phase2Active = gates.isNotEmpty
        ? gates['phase2Active'] == true
        : (iwPctLocal < 4.0 || yearsToRetire <= 8);
    final effectiveLevCap = gates.isNotEmpty
        ? number(gates['effectiveLevCap'])
        : (phase2Active ? 1.0 : 1.50);
    final v5TheoLev = gates.isNotEmpty
        ? number(gates['v5TheoreticalLev'])
        : (phase2Active ? 1.0 : 1.50);
    final ctaCapPct = gates.isNotEmpty
        ? number(gates['ctaCapPct'])
        : (phase2Active ? 35.0 : 20.0);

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
        // 1. Clean 2-Group Input Card: Personal Planning (Manual) + Broker Book (1-Click IBKR Read)
        CinemaGlassCard(
          key: const ValueKey('v5-lifecycle-module'),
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
                          '个人规划参数 + IBKR 实盘底仓',
                          'Personal Plan + Live IBKR Book',
                        ),
                        style: const TextStyle(
                          color: CinemaColors.text,
                          fontSize: 14.5,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        context.tr(
                          '年龄、年攒钱、场外债务与今日入金手动填；股票 / CTA / TIPS / 券商融资支持一键读取 IBKR',
                          'Enter age, savings, off-broker debt & today\'s deposit manually — pull equity, CTA, TIPS & margin from IBKR in 1 click',
                        ),
                        style: const TextStyle(
                          color: CinemaColors.muted,
                          fontSize: 11.5,
                        ),
                      ),
                    ],
                  ),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      FilledButton.icon(
                        key: const ValueKey('v5-import-ibkr-btn'),
                        style: FilledButton.styleFrom(
                          backgroundColor: CinemaColors.mintGlow,
                          foregroundColor: const Color(0xFF04120D),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 8,
                          ),
                          minimumSize: const Size(0, 34),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(9),
                          ),
                        ),
                        onPressed: _loadingIbkr ? null : _importFromIbkr,
                        icon: _loadingIbkr
                            ? const SizedBox(
                                width: 13,
                                height: 13,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Color(0xFF04120D),
                                ),
                              )
                            : const Icon(Icons.cloud_download_outlined, size: 15),
                        label: Text(
                          widget.isAuthenticated
                              ? context.tr('一键读取 IBKR 实盘', 'Import IBKR Live')
                              : context.tr('登录读取 IBKR', 'Sign In to Read IBKR'),
                          style: const TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                      _lifeStagePresetChip(
                        context.tr('30岁·初期', 'Age 30'),
                        age: 30,
                        retire: 55,
                        eq: 80_000,
                        cta: 10_000,
                        debt: 0,
                        sav: 45_000,
                      ),
                      _lifeStagePresetChip(
                        context.tr('38岁·加速', 'Age 38'),
                        age: 38,
                        retire: 52,
                        eq: 350_000,
                        cta: 50_000,
                        debt: 40_000,
                        sav: 70_000,
                      ),
                      _lifeStagePresetChip(
                        context.tr('50岁·准退', 'Age 50'),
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
              if (_ibkrNotice != null) ...[
                const SizedBox(height: 8),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  decoration: BoxDecoration(
                    color: (_ibkrSynced ? CinemaColors.mintGlow : CinemaColors.amber)
                        .withValues(alpha: 0.10),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(
                      color: (_ibkrSynced ? CinemaColors.mintGlow : CinemaColors.amber)
                          .withValues(alpha: 0.35),
                    ),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        _ibkrSynced
                            ? Icons.check_circle_outline_rounded
                            : Icons.info_outline_rounded,
                        size: 14,
                        color: _ibkrSynced ? CinemaColors.mintGlow : CinemaColors.amber,
                      ),
                      const SizedBox(width: 7),
                      Expanded(
                        child: Text(
                          _ibkrNotice!,
                          style: TextStyle(
                            color: _ibkrSynced ? CinemaColors.mintGlow : CinemaColors.amber,
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 12),

              // GROUP A: Personal Planning (Manual: Age/Retire, Annual Savings I, Off-Broker Debt, Today's Deposit)
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: CinemaColors.glassSubtle,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: CinemaColors.border),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        const Icon(Icons.person_outline_rounded, size: 14, color: CinemaColors.mintGlow),
                        const SizedBox(width: 6),
                        Text(
                          context.tr(
                            '① 个人规划与场外参数（手动设置）',
                            '1. Personal Plan & Off-Broker Debt (Manual)',
                          ),
                          style: const TextStyle(
                            color: CinemaColors.text,
                            fontSize: 12,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const Spacer(),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                          decoration: BoxDecoration(
                            color: (yearsToRetire <= 8 ? CinemaColors.amber : CinemaColors.sky)
                                .withValues(alpha: 0.14),
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Text(
                            context.tr('距退休 T = $yearsToRetire 年', 'Horizon T = $yearsToRetire yrs'),
                            style: TextStyle(
                              color: yearsToRetire <= 8 ? CinemaColors.amber : CinemaColors.sky,
                              fontSize: 10.5,
                              fontWeight: FontWeight.w800,
                              fontFeatures: const [FontFeature.tabularFigures()],
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    LayoutBuilder(
                      builder: (context, constraints) {
                        final cols = constraints.maxWidth >= 560 ? 2 : 1;
                        final itemW = (constraints.maxWidth - (cols - 1) * 16) / cols;
                        return Wrap(
                          spacing: 16,
                          runSpacing: 10,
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
                                        _scheduleEvaluateV5();
                                        _scheduleAutoSyncCloudPlan(delayMs: 450);
                                      },
                                    ),
                                  ),
                                  const SizedBox(width: 6),
                                  Expanded(
                                    child: _ageStepper(
                                      context.tr('退休', 'Retire'),
                                      _retireAge.round(),
                                      math.max(30, _age.round() + 1),
                                      75,
                                      (v) {
                                        setState(() => _retireAge = v.toDouble());
                                        _scheduleEvaluateV5();
                                        _scheduleAutoSyncCloudPlan(delayMs: 450);
                                      },
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            SizedBox(
                              width: itemW,
                              child: _v5Slider(
                                context.tr('每年计划新攒 (I)', 'Annual Savings (I)'),
                                formatCinemaMoney(_annualSavingsUsd, currency, usdcny: usdcny, compact: true),
                                _annualSavingsUsd,
                                0,
                                350_000,
                                (v) {
                                  setState(() => _annualSavingsUsd = v);
                                  _scheduleAutoSyncCloudPlan(delayMs: 650);
                                },
                                onTapEdit: () => unawaited(
                                  _editNumericDialog(
                                    title: context.tr('输入每年计划新攒金额 (I)', 'Enter Annual New Savings (I)'),
                                    currentUsd: _annualSavingsUsd,
                                    minUsd: 0,
                                    maxUsd: 2_000_000,
                                    onApplyUsd: (v) {
                                      setState(() => _annualSavingsUsd = v);
                                      unawaited(_evaluateV5());
                                      _scheduleAutoSyncCloudPlan(delayMs: 120);
                                    },
                                  ),
                                ),
                              ),
                            ),
                            SizedBox(
                              width: itemW,
                              child: _v5Slider(
                                context.tr('场外债务（房贷/信用贷）', 'Off-Broker Debt'),
                                formatCinemaMoney(_offBrokerDebtUsd, currency, usdcny: usdcny, compact: true),
                                _offBrokerDebtUsd,
                                0,
                                600_000,
                                (v) => setState(() => _offBrokerDebtUsd = v),
                                highlightColor: CinemaColors.amber,
                                onTapEdit: () => unawaited(
                                  _editNumericDialog(
                                    title: context.tr('输入场外债务余额（不含 IBKR 融资）', 'Enter Off-Broker Debt (Ex-IBKR Margin)'),
                                    currentUsd: _offBrokerDebtUsd,
                                    minUsd: 0,
                                    maxUsd: 5_000_000,
                                    onApplyUsd: (v) {
                                      setState(() => _offBrokerDebtUsd = v);
                                      unawaited(_evaluateV5());
                                    },
                                  ),
                                ),
                              ),
                            ),
                            SizedBox(
                              width: itemW,
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  _v5Slider(
                                    context.tr('今天准备新投入', 'Deposit Today'),
                                    formatCinemaMoney(_depositUsd, currency, usdcny: usdcny, compact: true),
                                    _depositUsd,
                                    500,
                                    100_000,
                                    (v) => setState(() => _depositUsd = v),
                                    highlightColor: CinemaColors.mintGlow,
                                    onTapEdit: () => unawaited(
                                      _editNumericDialog(
                                        title: context.tr('输入今天准备新投入金额', 'Enter Today\'s Deposit'),
                                        currentUsd: _depositUsd,
                                        minUsd: 100,
                                        maxUsd: 1_000_000,
                                        onApplyUsd: (v) {
                                          setState(() => _depositUsd = v);
                                          unawaited(_evaluateV5());
                                        },
                                      ),
                                    ),
                                  ),
                                  Wrap(
                                    spacing: 5,
                                    children: depositPresets.map((dp) {
                                      return InkWell(
                                        borderRadius: BorderRadius.circular(6),
                                        onTap: () {
                                          setState(() => _depositUsd = dp.$2.clamp(500, 100_000));
                                          unawaited(_evaluateV5());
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
              const SizedBox(height: 10),

              // GROUP B: Broker Holdings & Margin (1-Click IBKR Readable + Manual Override)
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: CinemaColors.glassSubtle,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: _ibkrSynced
                        ? CinemaColors.mintGlow.withValues(alpha: 0.35)
                        : CinemaColors.border,
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        Icon(
                          Icons.account_balance_wallet_outlined,
                          size: 14,
                          color: _ibkrSynced ? CinemaColors.mintGlow : CinemaColors.sky,
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            context.tr(
                              '② 券商实盘仓位与融资（支持一键读 IBKR）',
                              '2. Broker Positions & Margin (IBKR 1-Click)',
                            ),
                            style: const TextStyle(
                              color: CinemaColors.text,
                              fontSize: 12,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        InkWell(
                          borderRadius: BorderRadius.circular(999),
                          onTap: () => unawaited(
                            _editNumericDialog(
                              title: context.tr('输入券商账户可用现金', 'Enter Broker Cash Balance'),
                              currentUsd: _cashUsd,
                              minUsd: 0,
                              maxUsd: 5_000_000,
                              onApplyUsd: (v) {
                                setState(() => _cashUsd = v);
                                unawaited(_evaluateV5());
                              },
                            ),
                          ),
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2.5),
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: 0.05),
                              borderRadius: BorderRadius.circular(999),
                              border: Border.all(color: CinemaColors.border),
                            ),
                            child: Text(
                              '${context.tr('现金', 'Cash')}: ${formatCinemaMoney(_cashUsd, currency, usdcny: usdcny, compact: true)} ✎',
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
                    const SizedBox(height: 10),
                    LayoutBuilder(
                      builder: (context, constraints) {
                        final cols = constraints.maxWidth >= 820
                            ? 4
                            : (constraints.maxWidth >= 520 ? 2 : 1);
                        final itemW = (constraints.maxWidth - (cols - 1) * 14) / cols;
                        return Wrap(
                          spacing: 14,
                          runSpacing: 8,
                          children: [
                            SizedBox(
                              width: itemW,
                              child: _v5Slider(
                                context.tr('股票 / 指数仓位', 'Equity Holdings'),
                                formatCinemaMoney(_equityUsd, currency, usdcny: usdcny, compact: true),
                                _equityUsd,
                                0,
                                2_500_000,
                                (v) => setState(() {
                                  _equityUsd = v;
                                  _ibkrSynced = false;
                                }),
                                onTapEdit: () => unawaited(
                                  _editNumericDialog(
                                    title: context.tr('输入已有股票 / 指数仓位', 'Enter Equity Holdings'),
                                    currentUsd: _equityUsd,
                                    minUsd: 0,
                                    maxUsd: 20_000_000,
                                    onApplyUsd: (v) {
                                      setState(() {
                                        _equityUsd = v;
                                        _ibkrSynced = false;
                                      });
                                      unawaited(_evaluateV5());
                                    },
                                  ),
                                ),
                              ),
                            ),
                            SizedBox(
                              width: itemW,
                              child: _v5Slider(
                                context.tr('对冲 CTA 仓位', 'CTA Hedge'),
                                formatCinemaMoney(_ctaUsd, currency, usdcny: usdcny, compact: true),
                                _ctaUsd,
                                0,
                                800_000,
                                (v) => setState(() {
                                  _ctaUsd = v;
                                  _ibkrSynced = false;
                                }),
                                onTapEdit: () => unawaited(
                                  _editNumericDialog(
                                    title: context.tr('输入对冲 CTA 仓位 (DBMF/KMLM)', 'Enter CTA Hedge Holdings'),
                                    currentUsd: _ctaUsd,
                                    minUsd: 0,
                                    maxUsd: 5_000_000,
                                    onApplyUsd: (v) {
                                      setState(() {
                                        _ctaUsd = v;
                                        _ibkrSynced = false;
                                      });
                                      unawaited(_evaluateV5());
                                    },
                                  ),
                                ),
                              ),
                            ),
                            SizedBox(
                              width: itemW,
                              child: _v5Slider(
                                context.tr('抗通胀 TIPS 美债', 'US TIPS Bonds'),
                                formatCinemaMoney(_tipsUsd, currency, usdcny: usdcny, compact: true),
                                _tipsUsd,
                                0,
                                800_000,
                                (v) => setState(() {
                                  _tipsUsd = v;
                                  _ibkrSynced = false;
                                }),
                                highlightColor: CinemaColors.lilac,
                                onTapEdit: () => unawaited(
                                  _editNumericDialog(
                                    title: context.tr('输入已有 TIPS 美债仓位', 'Enter US TIPS Bond Holdings'),
                                    currentUsd: _tipsUsd,
                                    minUsd: 0,
                                    maxUsd: 5_000_000,
                                    onApplyUsd: (v) {
                                      setState(() {
                                        _tipsUsd = v;
                                        _ibkrSynced = false;
                                      });
                                      unawaited(_evaluateV5());
                                    },
                                  ),
                                ),
                              ),
                            ),
                            SizedBox(
                              width: itemW,
                              child: _v5Slider(
                                context.tr('IBKR 券商融资负债', 'IBKR Margin Debt'),
                                formatCinemaMoney(_ibkrMarginUsd, currency, usdcny: usdcny, compact: true),
                                _ibkrMarginUsd,
                                0,
                                600_000,
                                (v) => setState(() {
                                  _ibkrMarginUsd = v;
                                  _ibkrSynced = false;
                                }),
                                highlightColor: CinemaColors.coral,
                                onTapEdit: () => unawaited(
                                  _editNumericDialog(
                                    title: context.tr('输入 IBKR 券商融资余额', 'Enter IBKR Margin Debt'),
                                    currentUsd: _ibkrMarginUsd,
                                    minUsd: 0,
                                    maxUsd: 5_000_000,
                                    onApplyUsd: (v) {
                                      setState(() {
                                        _ibkrMarginUsd = v;
                                        _ibkrSynced = false;
                                      });
                                      unawaited(_evaluateV5());
                                    },
                                  ),
                                ),
                              ),
                            ),
                          ],
                        );
                      },
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),

        // 2. ALWAYS-VISIBLE V5 METRICS BREAKDOWN (I/W · Horizon T · Net Worth W & Debt Split · Risk Gates)
        CinemaGlassCard(
          key: const ValueKey('v5-metrics-breakdown-card'),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  const Icon(Icons.analytics_outlined, size: 15, color: CinemaColors.mintGlow),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      context.tr(
                        'V5 核心指标拆解（I/W · 周期 · 负债）',
                        'V5 Breakdown (I/W · Horizon · Debt)',
                      ),
                      style: const TextStyle(
                        color: CinemaColors.text,
                        fontSize: 13,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  CinemaStatusBeacon(
                    label: gates.isNotEmpty
                        ? context.tr(text(gates['phaseLabelZh']), text(gates['phaseLabelEn']))
                        : (phase2Active
                            ? context.tr('Phase 2 · 成熟锁债期', 'Phase 2 · Maturity')
                            : context.tr('Phase 1 · 积累复利期', 'Phase 1 · Accumulation')),
                    color: phase2Active ? CinemaColors.amber : CinemaColors.mintGlow,
                    compact: true,
                  ),
                ],
              ),
              const SizedBox(height: 10),
              LayoutBuilder(
                builder: (context, constraints) {
                  final cols = constraints.maxWidth >= 820
                      ? 4
                      : (constraints.maxWidth >= 480 ? 2 : 1);
                  final tileW = (constraints.maxWidth - (cols - 1) * 10) / cols;
                  final iwAccent = iwPctLocal >= 15.0
                      ? CinemaColors.mintGlow
                      : (iwPctLocal >= 4.0 ? CinemaColors.sky : CinemaColors.amber);
                  final horizonAccent = yearsToRetire <= 8 ? CinemaColors.amber : CinemaColors.sky;
                  final levAccent = levTotalLocal > effectiveLevCap + 0.02
                      ? CinemaColors.coral
                      : (levTotalLocal > 1.05 ? CinemaColors.amber : CinemaColors.mintGlow);

                  return Wrap(
                    spacing: 10,
                    runSpacing: 10,
                    children: [
                      _v5BreakdownTile(
                        width: tileW,
                        eyebrow: context.tr('I / W 年储蓄造血率', 'I / W Savings Ratio'),
                        bigValue: '${iwPctLocal.toStringAsFixed(1)}% / ${context.tr('年', 'yr')}',
                        accent: iwAccent,
                        lines: [
                          'I (${formatCinemaMoney(_annualSavingsUsd, currency, usdcny: usdcny, compact: true)}) ÷ W (${formatCinemaMoney(navConsLocal, currency, usdcny: usdcny, compact: true)})',
                          iwPctLocal >= 15.0
                              ? context.tr('≥ 15% 强造血 · 回撤修复快', '≥ 15% strong cashflow buffer')
                              : iwPctLocal >= 4.0
                                  ? context.tr('4%–15% 稳健积累 · 渐进降杠杆', '4%–15% steady accumulation')
                                  : context.tr('< 4% 触发 Phase 2 锁无杠杆', '< 4% triggers Phase 2 lock'),
                        ],
                      ),
                      _v5BreakdownTile(
                        width: tileW,
                        eyebrow: context.tr('退休时间周期 (T)', 'Retirement Horizon (T)'),
                        bigValue: context.tr('$yearsToRetire 年', '$yearsToRetire yrs'),
                        accent: horizonAccent,
                        lines: [
                          '${_age.round()}${context.tr('岁', 'y')} → ${_retireAge.round()}${context.tr('岁', 'y')} · ${yearsToRetire <= 8 ? context.tr('≤ 8年准退休防线', '≤ 8y near-retire lock') : context.tr('> 8年复利周期', '> 8y growth runway')}',
                          context.tr(
                            'V5 理论杠杆 ${v5TheoLev.toStringAsFixed(2)}x · 有效上限 ${effectiveLevCap.toStringAsFixed(2)}x',
                            'V5 Model ${v5TheoLev.toStringAsFixed(2)}x · Safe Cap ${effectiveLevCap.toStringAsFixed(2)}x',
                          ),
                        ],
                      ),
                      _v5BreakdownTile(
                        width: tileW,
                        eyebrow: context.tr('合并净资产 (W) & 杠杆', 'Net Worth (W) & Leverage'),
                        bigValue:
                            '${formatCinemaMoney(navConsLocal, currency, usdcny: usdcny, compact: true)} · ${levTotalLocal.toStringAsFixed(2)}x',
                        accent: levAccent,
                        lines: [
                          context.tr(
                            '总资产 ${formatCinemaMoney(grossSecLocal + _cashUsd, currency, usdcny: usdcny, compact: true)} − 总债 ${formatCinemaMoney(totalDebtLocal, currency, usdcny: usdcny, compact: true)}',
                            'Assets ${formatCinemaMoney(grossSecLocal + _cashUsd, currency, usdcny: usdcny, compact: true)} − Debt ${formatCinemaMoney(totalDebtLocal, currency, usdcny: usdcny, compact: true)}',
                          ),
                          context.tr(
                            'IBKR 融资 ${formatCinemaMoney(_ibkrMarginUsd, currency, usdcny: usdcny, compact: true)} (${levIbkrLocal.toStringAsFixed(2)}x) · 场外债 ${formatCinemaMoney(_offBrokerDebtUsd, currency, usdcny: usdcny, compact: true)}',
                            'Margin ${formatCinemaMoney(_ibkrMarginUsd, currency, usdcny: usdcny, compact: true)} (${levIbkrLocal.toStringAsFixed(2)}x) · Off-broker ${formatCinemaMoney(_offBrokerDebtUsd, currency, usdcny: usdcny, compact: true)}',
                          ),
                        ],
                      ),
                      _v5BreakdownTile(
                        width: tileW,
                        eyebrow: context.tr('防线占比 (CTA / TIPS)', 'Shield Weights (CTA / TIPS)'),
                        bigValue: 'CTA ${ctaPctLocal.toStringAsFixed(1)}%',
                        accent: CinemaColors.lilac,
                        lines: [
                          context.tr(
                            'CTA 上限 ${ctaCapPct.toStringAsFixed(0)}% · TIPS 占比 ${tipsPctLocal.toStringAsFixed(1)}%',
                            'CTA cap ${ctaCapPct.toStringAsFixed(0)}% · TIPS ${tipsPctLocal.toStringAsFixed(1)}%',
                          ),
                          gates['extremeValveActive'] == true
                              ? context.tr('极端估值 3%/月 CTA 阀门：已激活', '3%/mo Extreme-Val CTA Valve: ON')
                              : context.tr('极端估值 3%/月阀门：待机', '3%/mo Extreme-Val Valve: Standby'),
                        ],
                      ),
                    ],
                  );
                },
              ),
              if (market.isNotEmpty) ...[
                const SizedBox(height: 10),
                Wrap(
                  spacing: 7,
                  runSpacing: 6,
                  children: [
                    _v5GatePill(
                      ok: gates['dfii10Ok'] == true,
                      label: gates['dfii10Ok'] == true
                          ? context.tr(
                              '10Y TIPS ${number(market['dfii10Pct']).toStringAsFixed(2)}% (<2.5% 绿灯)',
                              '10Y TIPS ${number(market['dfii10Pct']).toStringAsFixed(2)}% (<2.5% OK)',
                            )
                          : context.tr(
                              '10Y TIPS ${number(market['dfii10Pct']).toStringAsFixed(2)}% (≥2.5% 禁加杠杆)',
                              '10Y TIPS ${number(market['dfii10Pct']).toStringAsFixed(2)}% (≥2.5% No Borrow)',
                            ),
                    ),
                    _v5GatePill(
                      ok: gates['cashErpOk'] == true,
                      label: gates['cashErpOk'] == true
                          ? context.tr(
                              'Cash ERP ${number(market['qqqCashErpPct']) >= 0 ? '+' : ''}${number(market['qqqCashErpPct']).toStringAsFixed(2)}% (≥1.0% 绿灯)',
                              'Cash ERP ${number(market['qqqCashErpPct']) >= 0 ? '+' : ''}${number(market['qqqCashErpPct']).toStringAsFixed(2)}% (≥1.0% OK)',
                            )
                          : context.tr(
                              'Cash ERP ${number(market['qqqCashErpPct']) >= 0 ? '+' : ''}${number(market['qqqCashErpPct']).toStringAsFixed(2)}% (<1.0% 偏贵)',
                              'Cash ERP ${number(market['qqqCashErpPct']) >= 0 ? '+' : ''}${number(market['qqqCashErpPct']).toStringAsFixed(2)}% (<1.0% Rich)',
                            ),
                    ),
                    _v5GatePill(
                      ok: gates['inCrash'] != true,
                      label: gates['inCrash'] == true
                          ? context.tr(
                              'QQQ 回调区 (${number(market['dd3yPct']).toStringAsFixed(1)}%) · 逢低买权益',
                              'QQQ Pullback (${number(market['dd3yPct']).toStringAsFixed(1)}%) · Dip Buy',
                            )
                          : context.tr(
                              'QQQ 200日线偏离 ${number(market['bias200Pct']) >= 0 ? '+' : ''}${number(market['bias200Pct']).toStringAsFixed(1)}%',
                              'QQQ vs SMA200 ${number(market['bias200Pct']) >= 0 ? '+' : ''}${number(market['bias200Pct']).toStringAsFixed(1)}%',
                            ),
                    ),
                    _v5GatePill(
                      ok: gates['tipsNegativeCarry'] != true,
                      label: gates['tipsNegativeCarry'] == true
                          ? context.tr('30Y TIPS 负利差拦截', '30Y TIPS Neg-Carry Guard')
                          : 'CAPE ${number(market['capeLive']).toStringAsFixed(1)} · 30Y TIPS ${number(market['dfii30Pct']).toStringAsFixed(2)}%',
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 12),

        // 3. BIG HUMAN ACTION RECEIPT ("这笔钱今天建议这样分")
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
                    Row(
                      mainAxisSize: MainAxisSize.min,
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
                        if (_evaluatingV5) ...[
                          const SizedBox(width: 8),
                          const SizedBox(
                            width: 13,
                            height: 13,
                            child: CircularProgressIndicator(
                              strokeWidth: 1.8,
                              color: CinemaColors.mintGlow,
                            ),
                          ),
                        ],
                      ],
                    ),
                    CinemaStatusBeacon(
                      label: phase2Active
                          ? context.tr('准退休稳健阶段 · 严控无杠杆', 'Near-Retire Stage · Zero Margin')
                          : context.tr('财富积累阶段 · 储蓄造血强劲', 'Accumulation Stage · Growth Focus'),
                      color: phase2Active ? CinemaColors.amber : CinemaColors.mintGlow,
                      compact: true,
                    ),
                  ],
                ),
                const SizedBox(height: 12),

                // Proportional Visual Split Bar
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

                // Active Buy-List Buckets (> $1 only) + 1-line summary for $0 buckets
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

                // Plain-Language Explanation Box + Post-Deposit Diff Strip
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
                            context.tr('合并净资产 W', 'Net Worth W'),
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
                            context.tr('I / W 造血率', 'I / W Ratio'),
                            '${number(bs['iwConsPct']).toStringAsFixed(1)}% / ${context.tr('年', 'yr')}',
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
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

  Widget _v5BreakdownTile({
    required double width,
    required String eyebrow,
    required String bigValue,
    required Color accent,
    required List<String> lines,
  }) {
    return SizedBox(
      width: width,
      child: Container(
        padding: const EdgeInsets.all(11),
        decoration: BoxDecoration(
          color: CinemaColors.glassSubtle,
          borderRadius: BorderRadius.circular(11),
          border: Border.all(color: accent.withValues(alpha: 0.30)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              eyebrow,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: CinemaColors.muted,
                fontSize: 11,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 5),
            Text(
              bigValue,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: accent,
                fontSize: 16.5,
                fontWeight: FontWeight.w900,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
            const SizedBox(height: 5),
            for (final line in lines)
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Text(
                  line,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: CinemaColors.faint,
                    fontSize: 10.5,
                    fontFeatures: [FontFeature.tabularFigures()],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _v5GatePill({required bool ok, required String label}) {
    final c = ok ? CinemaColors.mintGlow : CinemaColors.amber;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4.5),
      decoration: BoxDecoration(
        color: c.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: c.withValues(alpha: 0.34)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            ok ? Icons.check_circle_outline_rounded : Icons.warning_amber_rounded,
            size: 12.5,
            color: c,
          ),
          const SizedBox(width: 5),
          Text(
            label,
            style: TextStyle(
              color: c,
              fontSize: 10.8,
              fontWeight: FontWeight.w700,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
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
          _tipsUsd = 0;
          _cashUsd = 0;
          _ibkrMarginUsd = 0;
          _offBrokerDebtUsd = debt;
          _annualSavingsUsd = sav;
          _ibkrSynced = false;
          _ibkrNotice = null;
        });
        unawaited(_evaluateV5());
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

  Widget _buildForwardIwEarlyWarningStrip(
    BuildContext context,
    AppCurrency currency,
    double usdcny,
  ) {
    final fwd = _computeForwardDepositPlan();
    final col = switch (fwd.urgency) {
      'urgent' => CinemaColors.coral,
      'prepare' => CinemaColors.amber,
      _ => CinemaColors.sky,
    };
    final triggerZh = switch (fwd.reason) {
      'stop_deposit' => '${fwd.firstPhase2Year} 年起计划停投（I/W 归零）',
      'iw_below_4' => '${fwd.firstPhase2Year} 年预期 I/W 降至 4% 以下',
      _ => '${fwd.firstPhase2Year} 年（${fwd.phase2Age} 岁）进入距退休 ≤ 8 年保护期',
    };
    final triggerEn = switch (fwd.reason) {
      'stop_deposit' => 'deposits stop in ${fwd.firstPhase2Year} (I/W -> 0%)',
      'iw_below_4' => 'projected I/W < 4% in ${fwd.firstPhase2Year}',
      _ => 'within 8 yrs of retirement in ${fwd.firstPhase2Year}',
    };
    final msg = switch (fwd.urgency) {
      'urgent' => context.tr(
        '提前降杠杆与上盾预警：$triggerZh → 建议今年起停借并压回 1.00x，同步把 CTA（15%–20%）与 TIPS（10%–12.5%）护盾建齐。',
        'Early Deleverage & Shield Alert ($triggerEn): deleverage to 1.00x now and ramp 15%–20% CTA + 10%–12.5% TIPS.',
      ),
      'prepare' => context.tr(
        '未来 ${fwd.yearsUntilPhase2} 年 I/W 切换窗口：$triggerZh → 建议 ${fwd.deleverageStartYear} 年开始逐步降杠杆，${fwd.shieldBuildStartYear} 年前用剩余入金建齐 CTA/TIPS 护盾。',
        '${fwd.yearsUntilPhase2}-yr I/W transition ($triggerEn): taper leverage in ${fwd.deleverageStartYear}, build CTA/TIPS by ${fwd.shieldBuildStartYear}.',
      ),
      _ => context.tr(
        '未来 I/W 路径推演：预计 ${fwd.firstPhase2Year} 年（${fwd.phase2Age} 岁）切入 Phase 2，建议 ${fwd.deleverageStartYear} 年起降杠杆、${fwd.shieldBuildStartYear} 年补齐护盾（共投 ${fwd.activeDepositYears}/${fwd.totalYears} 年，累计入金 ${formatCinemaMoney(fwd.totalPlannedDepositsUsd, currency, usdcny: usdcny, compact: true)}）。',
        'Forward I/W Roadmap: Phase 2 in ${fwd.firstPhase2Year} (Age ${fwd.phase2Age}); taper leverage ${fwd.deleverageStartYear}, build shield ${fwd.shieldBuildStartYear} (${fwd.activeDepositYears}/${fwd.totalYears} active deposit yrs).',
      ),
    };

    return InkWell(
      borderRadius: BorderRadius.circular(9),
      onTap: () => unawaited(_showDepositScheduleDialog(context, currency, usdcny)),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
        decoration: BoxDecoration(
          color: col.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(9),
          border: Border.all(color: col.withValues(alpha: 0.34)),
        ),
        child: Row(
          children: [
            Icon(
              fwd.urgency == 'urgent'
                  ? Icons.warning_amber_rounded
                  : Icons.shield_outlined,
              size: 15,
              color: col,
            ),
            const SizedBox(width: 7),
            Expanded(
              child: Text(
                msg,
                style: TextStyle(
                  color: col,
                  fontSize: 11.0,
                  fontWeight: FontWeight.w700,
                  height: 1.35,
                ),
              ),
            ),
            const SizedBox(width: 8),
            Text(
              context.tr('分年规划 →', 'Schedule →'),
              style: TextStyle(
                color: col,
                fontSize: 11.0,
                fontWeight: FontWeight.w800,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _showDepositScheduleDialog(
    BuildContext context,
    AppCurrency currency,
    double usdcny,
  ) async {
    final curYr = DateTime.now().year;
    final yrs = math.max(1, math.min(40, _retireAge.round() - _age.round()));
    var draftSched = Map<int, double>.from(_depositScheduleByYear);
    int? draftStopYr = _depositStopYear;

    await showDialog<void>(
      context: context,
      builder: (dCtx) => StatefulBuilder(
        builder: (ctx, setModalState) {
          final sim = _computeForwardDepositPlan(
            overrideSchedule: draftSched,
            overrideStopYear: draftStopYr,
            useOverrideStop: true,
          );
          final urgColor = switch (sim.urgency) {
            'urgent' => CinemaColors.coral,
            'prepare' => CinemaColors.amber,
            _ => CinemaColors.mintGlow,
          };

          void applyPreset(String preset) {
            setModalState(() {
              draftSched = {};
              draftStopYr = null;
              if (preset == 'stop3') {
                draftStopYr = curYr + 3;
                for (var y = 3; y < yrs; y++) {
                  draftSched[curYr + y] = 0.0;
                }
              } else if (preset == 'stop5') {
                draftStopYr = curYr + 5;
                for (var y = 5; y < yrs; y++) {
                  draftSched[curYr + y] = 0.0;
                }
              } else if (preset == 'half3') {
                for (var y = 3; y < yrs; y++) {
                  draftSched[curYr + y] = (_annualSavingsUsd * 0.5).roundToDouble();
                }
              } else if (preset == 'grow5') {
                for (var y = 1; y < yrs; y++) {
                  draftSched[curYr + y] =
                      (_annualSavingsUsd * math.pow(1.05, y)).roundToDouble();
                }
              }
            });
          }

          return AlertDialog(
            backgroundColor: CinemaColors.glassElevated,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
              side: const BorderSide(color: CinemaColors.borderBright),
            ),
            titlePadding: const EdgeInsets.fromLTRB(18, 16, 18, 8),
            contentPadding: const EdgeInsets.fromLTRB(18, 4, 18, 12),
            title: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  ctx.tr(
                    '分年入金计划 · 未来 I/W 演进与提前降杠杆/上盾',
                    'Yearly Deposit Schedule · Forward I/W & Risk-Transfer Roadmap',
                  ),
                  style: const TextStyle(
                    color: CinemaColors.text,
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  ctx.tr(
                    '外面滑块只控制今年（$curYr 年）；在这里可按年自定义金额，或设置几年后停投锁仓（Coast FIRE）。',
                    'The main slider sets this year ($curYr) only. Customize future years or set a Coast-FIRE stop year below.',
                  ),
                  style: const TextStyle(
                    color: CinemaColors.muted,
                    fontSize: 11.2,
                  ),
                ),
              ],
            ),
            content: SizedBox(
              width: 650,
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  maxHeight: MediaQuery.sizeOf(ctx).height * 0.68,
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // 1-Click Presets
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        for (final p in [
                          ('flat', ctx.tr('每年同额（默认）', 'Equal Every Year')),
                          ('stop3', ctx.tr('只投 3 年后停投', 'Invest 3Y -> Stop')),
                          ('stop5', ctx.tr('只投 5 年后停投', 'Invest 5Y -> Stop')),
                          ('half3', ctx.tr('3 年后减半', 'Halve After 3Y')),
                          ('grow5', ctx.tr('逐年递增 +5%', 'Grow +5%/yr')),
                        ])
                          InkWell(
                            borderRadius: BorderRadius.circular(999),
                            onTap: () => applyPreset(p.$1),
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 5,
                              ),
                              decoration: BoxDecoration(
                                color: Colors.white.withValues(alpha: 0.06),
                                borderRadius: BorderRadius.circular(999),
                                border: Border.all(color: CinemaColors.border),
                              ),
                              child: Text(
                                p.$2,
                                style: const TextStyle(
                                  color: CinemaColors.text,
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 10),

                    // Live Early-Warning Summary Card
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: urgColor.withValues(alpha: 0.09),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: urgColor.withValues(alpha: 0.42),
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Wrap(
                            spacing: 12,
                            runSpacing: 4,
                            children: [
                              Text(
                                '${ctx.tr('今年底需达标', 'Year-End Req')}: ${sim.futureDepositsCoverTarget ? ctx.tr('已超前(\$0)', 'Ahead(\$0)') : formatCinemaMoney(sim.thisYearNavTargetUsd, currency, usdcny: usdcny, compact: true)}',
                                style: TextStyle(
                                  color: sim.futureDepositsCoverTarget ||
                                          _currentWealthUsd >=
                                              sim.thisYearNavTargetUsd
                                      ? CinemaColors.mintGlow
                                      : CinemaColors.amber,
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w800,
                                  fontFeatures: const [FontFeature.tabularFigures()],
                                ),
                              ),
                              Text(
                                '${ctx.tr('活跃入金', 'Active')}: ${sim.activeDepositYears}/${sim.totalYears}${ctx.tr('年', 'y')} (${formatCinemaMoney(sim.totalPlannedDepositsUsd, currency, usdcny: usdcny, compact: true)})',
                                style: const TextStyle(
                                  color: CinemaColors.text,
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w800,
                                  fontFeatures: [FontFeature.tabularFigures()],
                                ),
                              ),
                              Text(
                                '${ctx.tr('路径所需年化', 'Req CAGR')}: ${sim.requiredCagrPct.toStringAsFixed(1)}%/${ctx.tr('年', 'yr')}',
                                style: TextStyle(
                                  color: sim.requiredCagrPct <= _expectedReturnPct
                                      ? CinemaColors.mintGlow
                                      : CinemaColors.coral,
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w800,
                                  fontFeatures: const [FontFeature.tabularFigures()],
                                ),
                              ),
                              Text(
                                '${ctx.tr('预计 Phase 2', 'Phase 2')}: ${sim.firstPhase2Year}${ctx.tr('年', '')} (${sim.phase2Age}${ctx.tr('岁', 'y')})',
                                style: TextStyle(
                                  color: urgColor,
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w800,
                                  fontFeatures: const [FontFeature.tabularFigures()],
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 5),
                          Text(
                            ctx.tr(
                              '提前风控建议：${sim.deleverageStartYear} 年起逐步去杠杆至 1.00x；${sim.shieldBuildStartYear} 年前用高现金流窗口补齐 15%–20% CTA + 10%–12.5% TIPS 护盾（按预期 ${_expectedReturnPct.toStringAsFixed(0)}% 退休预计达 ${formatCinemaMoney(sim.projectedRetireNavUsd, currency, usdcny: usdcny, compact: true)}）。',
                              'Proactive Risk Advice: begin deleveraging to 1.00x in ${sim.deleverageStartYear}; build 15%–20% CTA + 10%–12.5% TIPS by ${sim.shieldBuildStartYear} (projected retire NAV ${formatCinemaMoney(sim.projectedRetireNavUsd, currency, usdcny: usdcny, compact: true)} at ${_expectedReturnPct.toStringAsFixed(0)}%).',
                            ),
                            style: const TextStyle(
                              color: CinemaColors.muted,
                              fontSize: 11,
                              height: 1.38,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 10),

                    // Scrollable Year-by-Year Schedule Table
                    Flexible(
                      child: SingleChildScrollView(
                        child: Column(
                          children: [
                            for (var i = 0; i < sim.rows.length; i++)
                              Builder(
                                builder: (_) {
                                  final r = sim.rows[i];
                                  final isThisYr = i == 0;
                                  final phCol = switch (r.phase) {
                                    'phase2' => CinemaColors.coral,
                                    'transition' => CinemaColors.amber,
                                    _ => CinemaColors.mintGlow,
                                  };
                                  final phTxt = switch (r.phase) {
                                    'phase2' => ctx.tr('锁 1.0x + 上盾', '1.0x + Shield'),
                                    'transition' => ctx.tr('降杠杆过渡', 'Taper Lev'),
                                    _ => ctx.tr('Phase 1 积累', 'Phase 1'),
                                  };
                                  return LayoutBuilder(
                                    builder: (_, rc) {
                                      final isNarrow = rc.maxWidth < 490;
                                      final yearWidget = Text(
                                        '${r.year} (${r.age}${ctx.tr('岁', 'y')})${isThisYr ? ' ★' : ''}',
                                        style: TextStyle(
                                          color: isThisYr
                                              ? CinemaColors.mintGlow
                                              : CinemaColors.text,
                                          fontSize: 11.8,
                                          fontWeight: FontWeight.w700,
                                          fontFeatures: const [
                                            FontFeature.tabularFigures(),
                                          ],
                                        ),
                                      );
                                      final depPill = InkWell(
                                        borderRadius: BorderRadius.circular(7),
                                        onTap: isThisYr
                                            ? null
                                            : () => unawaited(
                                                _editNumericDialog(
                                                  title: ctx.tr(
                                                    '设置 ${r.year} 年计划入金',
                                                    'Set ${r.year} Planned Deposit',
                                                  ),
                                                  currentUsd: r.depositUsd,
                                                  minUsd: 0,
                                                  maxUsd: 2_000_000,
                                                  onApplyUsd: (v) {
                                                    setModalState(() {
                                                      draftSched[r.year] = v;
                                                    });
                                                  },
                                                ),
                                              ),
                                        child: Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 8,
                                            vertical: 3,
                                          ),
                                          decoration: BoxDecoration(
                                            color: r.depositUsd <= 0
                                                ? Colors.white.withValues(alpha: 0.04)
                                                : CinemaColors.mintGlow.withValues(
                                                    alpha: isThisYr ? 0.16 : 0.10,
                                                  ),
                                            borderRadius: BorderRadius.circular(7),
                                            border: Border.all(
                                              color: r.depositUsd <= 0
                                                  ? CinemaColors.border
                                                  : CinemaColors.mintGlow.withValues(
                                                      alpha: 0.35,
                                                    ),
                                            ),
                                          ),
                                          child: Row(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              Text(
                                                r.depositUsd <= 0
                                                    ? ctx.tr('停投 \$0', 'Stop \$0')
                                                    : formatCinemaMoney(
                                                        r.depositUsd,
                                                        currency,
                                                        usdcny: usdcny,
                                                        compact: true,
                                                      ),
                                                style: TextStyle(
                                                  color: r.depositUsd <= 0
                                                      ? CinemaColors.faint
                                                      : CinemaColors.mintGlow,
                                                  fontSize: 11.8,
                                                  fontWeight: FontWeight.w800,
                                                  fontFeatures: const [
                                                    FontFeature.tabularFigures(),
                                                  ],
                                                ),
                                              ),
                                              if (!isThisYr) ...[
                                                const SizedBox(width: 3),
                                                const Icon(
                                                  Icons.edit_outlined,
                                                  size: 10.5,
                                                  color: CinemaColors.muted,
                                                ),
                                              ],
                                            ],
                                          ),
                                        ),
                                      );
                                      final stopBtn = isThisYr
                                          ? const SizedBox.shrink()
                                          : InkWell(
                                              borderRadius: BorderRadius.circular(6),
                                              onTap: () {
                                                setModalState(() {
                                                  draftStopYr = r.year;
                                                  for (var y = i; y < yrs; y++) {
                                                    draftSched[curYr + y] = 0.0;
                                                  }
                                                });
                                              },
                                              child: Padding(
                                                padding: const EdgeInsets.symmetric(
                                                  horizontal: 4,
                                                  vertical: 2,
                                                ),
                                                child: Text(
                                                  ctx.tr('此年起停投', 'Stop here'),
                                                  style: const TextStyle(
                                                    color: CinemaColors.faint,
                                                    fontSize: 10,
                                                    fontWeight: FontWeight.w600,
                                                  ),
                                                ),
                                              ),
                                            );
                                      final navText = Text(
                                        '${ctx.tr('达标线', 'Req')} ${formatCinemaMoney(r.requiredEndNavUsd, currency, usdcny: usdcny, compact: true)}',
                                        style: TextStyle(
                                          color: r.endNavUsd >= r.requiredEndNavUsd
                                              ? CinemaColors.mintGlow
                                              : CinemaColors.amber,
                                          fontSize: 11,
                                          fontWeight: FontWeight.w700,
                                          fontFeatures: const [
                                            FontFeature.tabularFigures(),
                                          ],
                                        ),
                                      );
                                      final iwText = Text(
                                        'I/W ${r.forwardIwPct.toStringAsFixed(1)}%',
                                        textAlign: TextAlign.right,
                                        style: TextStyle(
                                          color: phCol,
                                          fontSize: 11,
                                          fontWeight: FontWeight.w800,
                                          fontFeatures: const [
                                            FontFeature.tabularFigures(),
                                          ],
                                        ),
                                      );
                                      final phBadge = Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 6,
                                          vertical: 2,
                                        ),
                                        decoration: BoxDecoration(
                                          color: phCol.withValues(alpha: 0.14),
                                          borderRadius: BorderRadius.circular(999),
                                        ),
                                        child: Text(
                                          phTxt,
                                          style: TextStyle(
                                            color: phCol,
                                            fontSize: 9.8,
                                            fontWeight: FontWeight.w800,
                                          ),
                                        ),
                                      );

                                      return Container(
                                        padding: const EdgeInsets.symmetric(
                                          vertical: 7,
                                          horizontal: 8,
                                        ),
                                        decoration: BoxDecoration(
                                          border: Border(
                                            bottom: BorderSide(
                                              color: Colors.white.withValues(alpha: 0.06),
                                            ),
                                          ),
                                        ),
                                        child: isNarrow
                                            ? Column(
                                                crossAxisAlignment:
                                                    CrossAxisAlignment.start,
                                                children: [
                                                  Row(
                                                    children: [
                                                      yearWidget,
                                                      const Spacer(),
                                                      depPill,
                                                      if (!isThisYr) ...[
                                                        const SizedBox(width: 4),
                                                        stopBtn,
                                                      ],
                                                    ],
                                                  ),
                                                  const SizedBox(height: 5),
                                                  Row(
                                                    children: [
                                                      navText,
                                                      const SizedBox(width: 10),
                                                      iwText,
                                                      const Spacer(),
                                                      phBadge,
                                                    ],
                                                  ),
                                                ],
                                              )
                                            : Row(
                                                children: [
                                                  SizedBox(
                                                    width: 96,
                                                    child: yearWidget,
                                                  ),
                                                  depPill,
                                                  if (!isThisYr) ...[
                                                    const SizedBox(width: 5),
                                                    stopBtn,
                                                  ],
                                                  const Spacer(),
                                                  navText,
                                                  const SizedBox(width: 10),
                                                  SizedBox(
                                                    width: 68,
                                                    child: iwText,
                                                  ),
                                                  const SizedBox(width: 8),
                                                  phBadge,
                                                ],
                                              ),
                                      );
                                    },
                                  );
                                },
                              ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(dCtx).pop(),
                child: Text(ctx.tr('取消', 'Cancel')),
              ),
              FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: CinemaColors.mintGlow,
                  foregroundColor: const Color(0xFF04120D),
                ),
                onPressed: () {
                  setState(() {
                    _depositScheduleByYear = draftSched;
                    _depositStopYear = draftStopYr;
                  });
                  _scheduleAutoSyncCloudPlan(delayMs: 120);
                  Navigator.of(dCtx).pop();
                },
                child: Text(
                  ctx.tr('应用分年计划并同步', 'Apply & Sync Schedule'),
                  style: const TextStyle(fontWeight: FontWeight.w800),
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _annualDepositSlider(
    BuildContext context,
    AppCurrency currency,
    double usdcny,
  ) {
    final fwd = _computeForwardDepositPlan();
    final schedLabel = fwd.hasCustomSchedule
        ? (fwd.firstStopYear != null
              ? context.tr(
                  '分年规划 · ${fwd.firstStopYear}停投',
                  'Schedule · Stop ${fwd.firstStopYear}',
                )
              : context.tr(
                  '分年规划 · ${fwd.activeDepositYears}年明细',
                  'Schedule · ${fwd.activeDepositYears}y Custom',
                ))
        : context.tr('分年规划', 'Multi-Year');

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
                  context.tr('今年计划入金', 'This Year Deposit'),
                  style: const TextStyle(
                    color: CinemaColors.muted,
                    fontSize: 12.2,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(width: 6),
                InkWell(
                  key: const ValueKey('fire-deposit-schedule-btn'),
                  borderRadius: BorderRadius.circular(999),
                  onTap: () {
                    fireTelemetryEvent('multiyear_schedule_open', tab: 'plan');
                    unawaited(
                      _showDepositScheduleDialog(context, currency, usdcny),
                    );
                  },
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                    decoration: BoxDecoration(
                      color: (fwd.hasCustomSchedule
                              ? CinemaColors.amber
                              : CinemaColors.sky)
                          .withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(
                        color: (fwd.hasCustomSchedule
                                ? CinemaColors.amber
                                : CinemaColors.sky)
                            .withValues(alpha: 0.45),
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.calendar_month_rounded,
                          size: 10.5,
                          color: fwd.hasCustomSchedule
                              ? CinemaColors.amber
                              : CinemaColors.sky,
                        ),
                        const SizedBox(width: 3),
                        Text(
                          schedLabel,
                          style: TextStyle(
                            color: fwd.hasCustomSchedule
                                ? CinemaColors.amber
                                : CinemaColors.sky,
                            fontSize: 9.8,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
            InkWell(
              borderRadius: BorderRadius.circular(7),
              onTap: () => unawaited(
                _editNumericDialog(
                  title: context.tr('输入今年计划入金', 'Enter This Year Deposit Plan'),
                  currentUsd: _annualSavingsUsd,
                  minUsd: 0,
                  maxUsd: 1_000_000,
                  onApplyUsd: (v) {
                    setState(() => _annualSavingsUsd = v);
                    _scheduleAutoSyncCloudPlan(delayMs: 120);
                  },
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
          onChangeEnd: (_) => _scheduleAutoSyncCloudPlan(delayMs: 180),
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
                    onTap: () {
                      setState(() {
                        _capitalUsd = autoSafeCapUsd.clamp(200_000, 20_000_000);
                        _matrixAnchorCapUsd = _capitalUsd;
                      });
                      _scheduleAutoSyncCloudPlan(delayMs: 180);
                    },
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
                  maxUsd: 20_000_000,
                  onApplyUsd: (v) {
                    setState(() {
                      _capitalUsd = v;
                      _matrixAnchorCapUsd = v;
                    });
                    _scheduleAutoSyncCloudPlan(delayMs: 120);
                  },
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
        Builder(
          builder: (_) {
            final sliderMax = math.max(
              4_000_000.0,
              ((_capitalUsd * 1.35) / 100_000).ceil() * 100_000.0,
            );
            return Slider(
              value: _capitalUsd.clamp(500_000, sliderMax),
              min: 500_000,
              max: sliderMax,
              divisions: 70,
              activeColor: CinemaColors.mintGlow,
              onChanged: (v) => setState(() {
                _capitalUsd = v;
                _matrixAnchorCapUsd = v;
              }),
              onChangeEnd: (_) {
                _scheduleAutoSyncCloudPlan(delayMs: 180);
                fireTelemetryEvent(
                  'fire_simulate',
                  tab: 'fire',
                  detail: 'capital',
                );
              },
            );
          },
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
                  onApplyUsd: (v) {
                    setState(() {
                      _annualSpendUsd = v;
                      _matrixAnchorSpendUsd = v;
                    });
                    _scheduleAutoSyncCloudPlan(delayMs: 120);
                  },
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
        Builder(
          builder: (_) {
            final spendMax = math.max(
              180_000.0,
              ((_annualSpendUsd * 1.35) / 10_000).ceil() * 10_000.0,
            );
            return Slider(
              value: _annualSpendUsd.clamp(30_000, spendMax),
              min: 30_000,
              max: spendMax,
              divisions: 60,
              activeColor: CinemaColors.amber,
              onChanged: (v) => setState(() {
                _annualSpendUsd = v;
                _matrixAnchorSpendUsd = v;
              }),
              onChangeEnd: (_) {
                _scheduleAutoSyncCloudPlan(delayMs: 180);
                fireTelemetryEvent(
                  'fire_simulate',
                  tab: 'fire',
                  detail: 'spend',
                );
              },
            );
          },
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
    VoidCallback? onTapEdit,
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
            InkWell(
              borderRadius: BorderRadius.circular(6),
              onTap: onTapEdit,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 1),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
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
                    if (onTapEdit != null) ...[
                      const SizedBox(width: 3),
                      const Icon(
                        Icons.edit_outlined,
                        size: 11,
                        color: CinemaColors.faint,
                      ),
                    ],
                  ],
                ),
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
            onChanged: (v) {
              onChanged(v);
              _scheduleEvaluateV5();
            },
            onChangeEnd: (_) => unawaited(_evaluateV5()),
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
    List<String>? colDeltaTags,
    List<String>? rowDeltaTags,
    int? centerCol,
    int? centerRow,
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
          LayoutBuilder(
            builder: (context, constraints) {
              final availW = constraints.maxWidth.isFinite
                  ? constraints.maxWidth
                  : 480.0;
              final compact = availW < 420;
              final labelW = compact ? 52.0 : 66.0;
              final cellMargin = compact ? 1.5 : 2.0;
              final headerFont = compact ? 9.4 : 10.5;
              final deltaFont = compact ? 8.2 : 9.2;
              final valFont = compact ? 10.8 : 11.5;
              final swrFont = compact ? 7.8 : 8.8;
              return Column(
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      SizedBox(
                        width: labelW,
                        child: Text(
                          context.tr('年花\\本金', 'Spend\\Cap'),
                          style: TextStyle(
                            color: CinemaColors.faint,
                            fontSize: compact ? 8.8 : 9.8,
                          ),
                        ),
                      ),
                      for (var c = 0; c < colsUsd.length; c++)
                        Expanded(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              if (colDeltaTags != null && c < colDeltaTags.length)
                                Text(
                                  colDeltaTags[c],
                                  textAlign: TextAlign.center,
                                  maxLines: 1,
                                  style: TextStyle(
                                    color: c == centerCol
                                        ? CinemaColors.mintGlow
                                        : CinemaColors.faint,
                                    fontSize: deltaFont,
                                    fontWeight: c == centerCol
                                        ? FontWeight.w800
                                        : FontWeight.w600,
                                  ),
                                ),
                              Text(
                                formatCinemaMoney(
                                  colsUsd[c],
                                  currency,
                                  usdcny: usdcny,
                                  compact: true,
                                ),
                                textAlign: TextAlign.center,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: c == centerCol
                                      ? CinemaColors.text
                                      : CinemaColors.muted,
                                  fontSize: headerFont,
                                  fontWeight: c == centerCol
                                      ? FontWeight.w900
                                      : FontWeight.w700,
                                  fontFeatures: const [
                                    FontFeature.tabularFigures(),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 7),
                  for (var r = 0; r < matrix.length && r < rowsSpendUsd.length; r++)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 5),
                      child: Row(
                        children: [
                          SizedBox(
                            width: labelW,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  formatCinemaMoney(
                                    rowsSpendUsd[r],
                                    currency,
                                    usdcny: usdcny,
                                    compact: true,
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    color: r == centerRow
                                        ? CinemaColors.text
                                        : CinemaColors.muted,
                                    fontSize: headerFont,
                                    fontWeight: r == centerRow
                                        ? FontWeight.w900
                                        : FontWeight.w700,
                                    fontFeatures: const [
                                      FontFeature.tabularFigures(),
                                    ],
                                  ),
                                ),
                                if (rowDeltaTags != null && r < rowDeltaTags.length)
                                  Text(
                                    rowDeltaTags[r],
                                    maxLines: 1,
                                    style: TextStyle(
                                      color: r == centerRow
                                          ? CinemaColors.amber
                                          : CinemaColors.faint,
                                      fontSize: deltaFont,
                                      fontWeight: r == centerRow
                                          ? FontWeight.w800
                                          : FontWeight.w600,
                                    ),
                                  ),
                              ],
                            ),
                          ),
                          for (var c = 0; c < matrix[r].length && c < colsUsd.length; c++)
                            Expanded(
                              child: Builder(
                                builder: (_) {
                                  final pct = matrix[r][c];
                                  final cellSwr = (rowsSpendUsd[r] /
                                          math.max(1.0, colsUsd[c])) *
                                      100.0;
                                  final isSelected =
                                      r == activeRow && c == activeCol;
                                  final isTargetCenter =
                                      r == centerRow && c == centerCol;
                                  final capLabel = formatCinemaMoney(
                                    colsUsd[c],
                                    currency,
                                    usdcny: usdcny,
                                    compact: true,
                                  );
                                  final spendLabel = formatCinemaMoney(
                                    rowsSpendUsd[r],
                                    currency,
                                    usdcny: usdcny,
                                    compact: true,
                                  );
                                  return Tooltip(
                                    message: context.tr(
                                      '本金 $capLabel · 年花 $spendLabel · 提取率 ${cellSwr.toStringAsFixed(2)}% · 45年存活率 ${pct.toStringAsFixed(1)}%',
                                      'Cap $capLabel · Spend $spendLabel · SWR ${cellSwr.toStringAsFixed(2)}% · 45Y Survival ${pct.toStringAsFixed(1)}%',
                                    ),
                                    child: InkWell(
                                      borderRadius: BorderRadius.circular(7),
                                      onTap: () {
                                        setState(() {
                                          _capitalUsd = colsUsd[c];
                                          _annualSpendUsd = rowsSpendUsd[r];
                                        });
                                        _syncPlanUrl();
                                        _scheduleAutoSyncCloudPlan(delayMs: 250);
                                      },
                                      child: Container(
                                        margin: EdgeInsets.symmetric(
                                          horizontal: cellMargin,
                                        ),
                                        padding: EdgeInsets.symmetric(
                                          vertical: compact ? 5.5 : 6.5,
                                        ),
                                        decoration: BoxDecoration(
                                          color: cellColor(pct),
                                          borderRadius: BorderRadius.circular(7),
                                          border: isSelected
                                              ? Border.all(
                                                  color: Colors.white,
                                                  width: 1.6,
                                                )
                                              : isTargetCenter
                                                  ? Border.all(
                                                      color: CinemaColors.mintGlow
                                                          .withValues(alpha: 0.7),
                                                      width: 1.1,
                                                    )
                                                  : null,
                                        ),
                                        child: Column(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            Text(
                                              pct >= 99.5
                                                  ? '100%'
                                                  : '${pct.toStringAsFixed(0)}%',
                                              textAlign: TextAlign.center,
                                              maxLines: 1,
                                              style: TextStyle(
                                                color: cellText(pct),
                                                fontSize: valFont,
                                                fontWeight: FontWeight.w800,
                                                fontFeatures: const [
                                                  FontFeature.tabularFigures(),
                                                ],
                                              ),
                                            ),
                                            Text(
                                              isTargetCenter
                                                  ? '★${cellSwr.toStringAsFixed(1)}%'
                                                  : '${cellSwr.toStringAsFixed(1)}%',
                                              textAlign: TextAlign.center,
                                              maxLines: 1,
                                              style: TextStyle(
                                                color: isTargetCenter
                                                    ? Colors.white.withValues(
                                                        alpha: 0.9,
                                                      )
                                                    : Colors.white.withValues(
                                                        alpha: 0.55,
                                                      ),
                                                fontSize: swrFont,
                                                fontWeight: isTargetCenter
                                                    ? FontWeight.w800
                                                    : FontWeight.w600,
                                                fontFeatures: const [
                                                  FontFeature.tabularFigures(),
                                                ],
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  );
                                },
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
}

class _CrisisTrackReplay {
  const _CrisisTrackReplay({
    required this.survived,
    required this.ruinYr,
    required this.finalRealUsd,
    required this.minRealUsd,
    required this.minRealPct,
    required this.totalRealWithdrawnUsd,
    required this.realTrajUsd,
  });

  final bool survived;
  final double? ruinYr;
  final double finalRealUsd;
  final double minRealUsd;
  final double minRealPct;
  final double totalRealWithdrawnUsd;
  final List<double> realTrajUsd;
}

class _LiveCrisisReplayResult {
  const _LiveCrisisReplayResult({
    required this.initCapitalUsd,
    required this.annualSpendUsd,
    required this.dates,
    required this.cpiMult,
    required this.guardActive,
    required this.shield,
    required this.b6040,
    required this.schd,
    required this.qqq,
    required this.cash,
  });

  final double initCapitalUsd;
  final double annualSpendUsd;
  final List<String> dates;
  final List<double> cpiMult;
  final List<bool> guardActive;
  final _CrisisTrackReplay shield;
  final _CrisisTrackReplay b6040;
  final _CrisisTrackReplay schd;
  final _CrisisTrackReplay qqq;
  final _CrisisTrackReplay cash;
}

/// Interactive Log-Scale Real-Dollar Historical Crash Replay Chart:
/// Re-simulated live around the user's exact Retirement NAV & Year-1 Spend growing with real US CPI.
/// Supports full desktop mouse hover + mobile drag scrubbing with a floating inflation + portfolio HUD.
class _InteractiveCrisisReplayChart extends StatefulWidget {
  const _InteractiveCrisisReplayChart({
    required this.replay,
    required this.currency,
    required this.usdcny,
    required this.isZh,
    required this.height,
  });

  final _LiveCrisisReplayResult replay;
  final AppCurrency currency;
  final double usdcny;
  final bool isZh;
  final double height;

  @override
  State<_InteractiveCrisisReplayChart> createState() =>
      _InteractiveCrisisReplayChartState();
}

class _InteractiveCrisisReplayChartState
    extends State<_InteractiveCrisisReplayChart> {
  int? _hoverIdx;

  static const double _padL = 58.0;
  static const double _padR = 14.0;
  static const double _padT = 14.0;
  static const double _padB = 24.0;

  void _updateHover(double localX, double width) {
    final n = widget.replay.dates.length;
    if (n < 2) return;
    final chartW = math.max(10.0, width - _padL - _padR);
    final frac = ((localX - _padL) / chartW).clamp(0.0, 1.0);
    final idx = (frac * (n - 1)).round().clamp(0, n - 1);
    if (idx != _hoverIdx) setState(() => _hoverIdx = idx);
  }

  @override
  Widget build(BuildContext context) {
    final r = widget.replay;
    final n = r.dates.length;
    if (n < 2) return const SizedBox.shrink();
    final idx = (_hoverIdx ?? (n - 1)).clamp(0, n - 1);
    final isHovering = _hoverIdx != null;
    final cpiM = idx < r.cpiMult.length ? r.cpiMult[idx] : 1.0;
    final inflPct = (cpiM - 1.0) * 100.0;
    final nomAnnualSpend = r.annualSpendUsd * cpiM;
    final guardOn = idx < r.guardActive.length && r.guardActive[idx];
    final effNomSpend = guardOn ? nomAnnualSpend * 0.80 : nomAnnualSpend;
    final yrElapsed = idx / 12.0;

    String fmtM(double v) => formatCinemaMoney(
      v,
      widget.currency,
      usdcny: widget.usdcny,
      compact: true,
    );

    double atIdx(_CrisisTrackReplay tr) =>
        idx < tr.realTrajUsd.length ? tr.realTrajUsd[idx] : 0.0;

    final sVal = atIdx(r.shield);
    final bVal = atIdx(r.b6040);
    final dVal = atIdx(r.schd);
    final qVal = atIdx(r.qqq);
    final cVal = atIdx(r.cash);

    Widget legendDot(String label, Color color, {bool dashed = false}) => Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (dashed)
          Text(
            '┈',
            style: TextStyle(
              color: color,
              fontSize: 11.5,
              fontWeight: FontWeight.w900,
              height: 1.0,
            ),
          )
        else
          Container(
            width: 7.5,
            height: 7.5,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          ),
        const SizedBox(width: 4.5),
        Text(
          label,
          style: TextStyle(
            color: color,
            fontSize: 10.6,
            fontWeight: FontWeight.w700,
          ),
        ),
      ],
    );

    return Container(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      decoration: BoxDecoration(
        color: CinemaColors.glassSubtle,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: CinemaColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Live Readout Strip (Date · Real Cumulative CPI · Nominal Living Spend Required)
          Wrap(
            spacing: 10,
            runSpacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                widget.isZh
                    ? '${r.dates[idx]}（第 ${yrElapsed.toStringAsFixed(1)} 年）'
                    : '${r.dates[idx]} (Yr ${yrElapsed.toStringAsFixed(1)})',
                style: const TextStyle(
                  color: CinemaColors.text,
                  fontSize: 11.5,
                  fontWeight: FontWeight.w800,
                  fontFeatures: [FontFeature.tabularFigures()],
                ),
              ),
              Text(
                widget.isZh
                    ? '真实通胀 +${inflPct.toStringAsFixed(1)}% · 当年名义开销 ${fmtM(nomAnnualSpend)}/yr（月花 ${fmtM(nomAnnualSpend / 12)}）'
                    : 'Real CPI +${inflPct.toStringAsFixed(1)}% · Nominal Spend ${fmtM(nomAnnualSpend)}/yr (${fmtM(nomAnnualSpend / 12)}/mo)',
                style: const TextStyle(
                  color: CinemaColors.amber,
                  fontSize: 11.2,
                  fontWeight: FontWeight.w700,
                  fontFeatures: [FontFeature.tabularFigures()],
                ),
              ),
              if (guardOn)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  decoration: BoxDecoration(
                    color: CinemaColors.amber.withValues(alpha: 0.18),
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(
                      color: CinemaColors.amber.withValues(alpha: 0.5),
                    ),
                  ),
                  child: Text(
                    widget.isZh
                        ? '熊市护栏 -20% → 实花 ${fmtM(effNomSpend)}/yr'
                        : 'Guardrail -20% → ${fmtM(effNomSpend)}/yr',
                    style: const TextStyle(
                      color: CinemaColors.amber,
                      fontSize: 10,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 6),
          // Responsive 5-Series Legend (zero clipping on desktop & 390px mobile)
          Wrap(
            spacing: 12,
            runSpacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              legendDot(
                widget.isZh ? '稳健组合' : 'Balanced Shield',
                CinemaColors.mintGlow,
              ),
              legendDot(
                widget.isZh ? '经典 60/40 (SPY/BND)' : 'Classic 60/40',
                CinemaColors.amber,
              ),
              legendDot(
                widget.isZh ? '高息红利' : 'SCHD',
                CinemaColors.sky,
              ),
              legendDot(
                widget.isZh ? '纯 QQQ' : '100% QQQ',
                CinemaColors.lilac,
              ),
              legendDot(
                widget.isZh ? '纯现金' : 'Cash',
                CinemaColors.coral,
                dashed: true,
              ),
            ],
          ),
          const SizedBox(height: 4),
          LayoutBuilder(
            builder: (context, constraints) {
              final w = constraints.maxWidth;
              final chartW = math.max(10.0, w - _padL - _padR);
              final cursorX = _padL + (idx / math.max(1, n - 1)) * chartW;
              final cardW = math.min(232.0, math.max(180.0, w * 0.44));
              final showLeft = cursorX > (w * 0.54);
              final hudLeft = (showLeft ? cursorX - cardW - 12 : cursorX + 12)
                  .clamp(6.0, math.max(6.0, w - cardW - 6.0))
                  .toDouble();

              Widget hudRow(String label, double val, Color color) {
                final pct = r.initCapitalUsd > 0
                    ? (val / r.initCapitalUsd * 100.0)
                    : 0.0;
                return Padding(
                  padding: const EdgeInsets.only(top: 3),
                  child: Row(
                    children: [
                      Container(
                        width: 7,
                        height: 7,
                        decoration: BoxDecoration(
                          color: color,
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: CinemaColors.muted,
                            fontSize: 10.5,
                          ),
                        ),
                      ),
                      Text(
                        val <= 1
                            ? (widget.isZh ? '已归零' : 'Depleted')
                            : '${fmtM(val)} (${pct.toStringAsFixed(0)}%)',
                        style: TextStyle(
                          color: val <= 1 ? CinemaColors.coral : color,
                          fontSize: 10.8,
                          fontWeight: FontWeight.w800,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ],
                  ),
                );
              }

              return MouseRegion(
                cursor: SystemMouseCursors.precise,
                onHover: (e) => _updateHover(e.localPosition.dx, w),
                onExit: (_) => setState(() => _hoverIdx = null),
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTapDown: (d) => _updateHover(d.localPosition.dx, w),
                  onHorizontalDragUpdate: (d) =>
                      _updateHover(d.localPosition.dx, w),
                  onHorizontalDragEnd: (_) => setState(() => _hoverIdx = null),
                  child: SizedBox(
                    height: widget.height,
                    width: w,
                    child: Stack(
                      clipBehavior: Clip.none,
                      children: [
                        CustomPaint(
                          painter: _NormalizedCrisisLogPainter(
                            replay: r,
                            currency: widget.currency,
                            usdcny: widget.usdcny,
                            isZh: widget.isZh,
                            hoverIdx: _hoverIdx,
                            padL: _padL,
                            padR: _padR,
                            padT: _padT,
                            padB: _padB,
                          ),
                          size: Size(w, widget.height),
                        ),
                        if (isHovering)
                          Positioned(
                            left: hudLeft,
                            top: 24,
                            width: cardW,
                            child: IgnorePointer(
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 8,
                                ),
                                decoration: BoxDecoration(
                                  color: const Color(0xF00A1018),
                                  borderRadius: BorderRadius.circular(10),
                                  border: Border.all(
                                    color: Colors.white.withValues(alpha: 0.16),
                                  ),
                                  boxShadow: [
                                    BoxShadow(
                                      color: Colors.black.withValues(alpha: 0.55),
                                      blurRadius: 14,
                                      offset: const Offset(0, 6),
                                    ),
                                  ],
                                ),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Row(
                                      mainAxisAlignment:
                                          MainAxisAlignment.spaceBetween,
                                      children: [
                                        Text(
                                          '${r.dates[idx]} · ${widget.isZh ? '第${yrElapsed.toStringAsFixed(1)}年' : 'Yr ${yrElapsed.toStringAsFixed(1)}'}',
                                          style: const TextStyle(
                                            color: CinemaColors.text,
                                            fontSize: 11,
                                            fontWeight: FontWeight.w800,
                                            fontFeatures: [
                                              FontFeature.tabularFigures(),
                                            ],
                                          ),
                                        ),
                                        Text(
                                          'CPI +${inflPct.toStringAsFixed(0)}%',
                                          style: const TextStyle(
                                            color: CinemaColors.amber,
                                            fontSize: 10.2,
                                            fontWeight: FontWeight.w800,
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      widget.isZh
                                          ? '名义年开销 ${fmtM(nomAnnualSpend)}（月 ${fmtM(nomAnnualSpend / 12)}）'
                                          : 'Nom. Spend ${fmtM(nomAnnualSpend)}/yr (${fmtM(nomAnnualSpend / 12)}/mo)',
                                      style: const TextStyle(
                                        color: CinemaColors.faint,
                                        fontSize: 10,
                                        fontFeatures: [
                                          FontFeature.tabularFigures(),
                                        ],
                                      ),
                                    ),
                                    const Divider(
                                      height: 10,
                                      color: Color(0x22FFFFFF),
                                    ),
                                    hudRow(
                                      widget.isZh ? '稳健组合' : 'Shield',
                                      sVal,
                                      CinemaColors.mintGlow,
                                    ),
                                    hudRow(
                                      widget.isZh ? '经典 60/40' : '60/40',
                                      bVal,
                                      CinemaColors.amber,
                                    ),
                                    hudRow(
                                      widget.isZh ? '高息红利' : 'SCHD',
                                      dVal,
                                      CinemaColors.sky,
                                    ),
                                    hudRow(
                                      widget.isZh ? '纯 QQQ' : 'QQQ',
                                      qVal,
                                      CinemaColors.lilac,
                                    ),
                                    hudRow(
                                      widget.isZh ? '纯现金' : 'Cash',
                                      cVal,
                                      CinemaColors.coral,
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
        ],
      ),
    );
  }
}

/// Crystal-Clear Log-Scale Real-Dollar Crisis Trajectory Painter:
/// Anchored to the user's actual Retirement Target NAV (gold 100% principal line) on a log1p scale
/// so early-decade survival troughs & ruin events stay crisp alongside late-decade compounding.
class _NormalizedCrisisLogPainter extends CustomPainter {
  _NormalizedCrisisLogPainter({
    required this.replay,
    required this.currency,
    required this.usdcny,
    required this.isZh,
    required this.hoverIdx,
    required this.padL,
    required this.padR,
    required this.padT,
    required this.padB,
  });

  final _LiveCrisisReplayResult replay;
  final AppCurrency currency;
  final double usdcny;
  final bool isZh;
  final int? hoverIdx;
  final double padL;
  final double padR;
  final double padT;
  final double padB;

  @override
  void paint(Canvas canvas, Size size) {
    final base = math.max(1.0, replay.initCapitalUsd);
    List<double> toPct(List<double> vals) =>
        vals.map((v) => math.max(0.0, v / base * 100.0)).toList();

    final shield = toPct(replay.shield.realTrajUsd);
    final b6040 = toPct(replay.b6040.realTrajUsd);
    final schd = toPct(replay.schd.realTrajUsd);
    final qqq = toPct(replay.qqq.realTrajUsd);
    final cash = toPct(replay.cash.realTrajUsd);
    if (shield.length < 2) return;

    final w = math.max(10.0, size.width - padL - padR);
    final h = math.max(10.0, size.height - padT - padB);

    final all = [...shield, ...b6040, ...schd, ...qqq, ...cash];
    final maxPct = math.max(180.0, all.reduce(math.max) * 1.15);

    double logMap(double pct) => math.log(1.0 + math.max(0.0, pct) / 25.0);
    final maxL = logMap(maxPct);
    double yOf(double pct) =>
        padT + h - (logMap(pct) / math.max(0.1, maxL)) * h;
    double xOf(int i, int n) => padL + (i / math.max(1, n - 1)) * w;

    String fmtReal(double pct) => formatCinemaMoney(
      base * (pct / 100.0),
      currency,
      usdcny: usdcny,
      compact: true,
    );

    final ticks = <double>[0, 50, 100, 200, 500, 1000]
        .where((t) => t <= maxPct * 1.05)
        .toList();
    final gridPaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.07)
      ..strokeWidth = 0.8;

    for (final t in ticks) {
      final y = yOf(t);
      if (t == 100) {
        final refCol = Colors.white.withValues(alpha: 0.55);
        paintCinemaGlowSeries(
          canvas,
          [Offset(padL, y), Offset(padL + w, y)],
          refCol,
          strokeWidth: 1.05,
          dashed: true,
          terminalDot: false,
        );
        _paintText(
          canvas,
          fmtReal(100),
          Offset(4, y - 6),
          Colors.white.withValues(alpha: 0.86),
          9.5,
          bold: true,
        );
        paintCinemaRefPill(
          canvas,
          isZh
              ? '目标本金保本线 ${fmtReal(100)} (100%)'
              : 'Target Principal ${fmtReal(100)} (100%)',
          Offset(padL + 6, math.max(padT + 2, y - 18)),
          Colors.white.withValues(alpha: 0.78),
        );
      } else if (t == 0) {
        canvas.drawLine(
          Offset(padL, y),
          Offset(padL + w, y),
          Paint()
            ..color = CinemaColors.coral.withValues(alpha: 0.45)
            ..strokeWidth = 1.0,
        );
        _paintText(
          canvas,
          isZh ? '归零' : '\$0',
          Offset(10, y - 6),
          CinemaColors.coral,
          9.5,
          bold: true,
        );
      } else {
        canvas.drawLine(Offset(padL, y), Offset(padL + w, y), gridPaint);
        _paintText(
          canvas,
          fmtReal(t),
          Offset(4, y - 6),
          CinemaColors.faint,
          9.2,
        );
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
        strokeWidth: 1.85,
      );
    }
    if (b6040.length >= 2) {
      paintCinemaGlowSeries(
        canvas,
        toPts(b6040),
        CinemaColors.amber,
        strokeWidth: 2.0,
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

    // Interactive hover vertical crosshair + 5 glowing dots
    if (hoverIdx != null && hoverIdx! >= 0 && hoverIdx! < shield.length) {
      final hi = hoverIdx!;
      final hx = xOf(hi, shield.length);
      canvas.drawLine(
        Offset(hx, padT),
        Offset(hx, padT + h),
        Paint()
          ..color = Colors.white.withValues(alpha: 0.35)
          ..strokeWidth = 1.1,
      );
      void drawDot(List<double> arr, Color c) {
        if (hi >= arr.length) return;
        final pt = Offset(hx, yOf(arr[hi]));
        canvas.drawCircle(pt, 6.0, Paint()..color = c.withValues(alpha: 0.28));
        canvas.drawCircle(pt, 3.2, Paint()..color = c);
        canvas.drawCircle(
          pt,
          3.2,
          Paint()
            ..color = Colors.white
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.0,
        );
      }

      drawDot(cash, CinemaColors.coral);
      drawDot(qqq, CinemaColors.lilac);
      drawDot(schd, CinemaColors.sky);
      drawDot(b6040, CinemaColors.amber);
      drawDot(shield, CinemaColors.mintGlow);
    }

    final dates = replay.dates;
    if (dates.length >= 2) {
      final mid = (dates.length / 2).floor();
      _paintText(
        canvas,
        dates.first,
        Offset(padL, padT + h + 6),
        CinemaColors.faint,
        9.5,
      );
      _paintText(
        canvas,
        dates[mid],
        Offset(padL + w / 2 - 20, padT + h + 6),
        CinemaColors.faint,
        9.5,
      );
      _paintText(
        canvas,
        dates.last,
        Offset(padL + w - 46, padT + h + 6),
        CinemaColors.faint,
        9.5,
      );
    }
  }

  void _paintText(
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
  bool shouldRepaint(covariant _NormalizedCrisisLogPainter oldDelegate) => true;
}
