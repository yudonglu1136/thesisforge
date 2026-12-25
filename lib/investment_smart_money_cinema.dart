part of 'main.dart';

/// 100% Native Dark-Obsidian Cinema KV v2.0 Tab 2: Smart Money (`聪明钱`).
/// Zero legacy wrapper ("零套壳"): unifies 30 real-portrait Gurus + Quarterly
/// Holdings Dossiers + Full 13F (8,810 filers) & Active Managers (2,223 filers)
/// directly on the Obsidian Terminal visual system.
class InvestmentSmartMoneyCinemaPage extends StatefulWidget {
  const InvestmentSmartMoneyCinemaPage({
    super.key,
    required this.api,
    required this.asOf,
    required this.isAuthenticated,
    required this.onOpenStockResearch,
    required this.onOpenPortfolioOrLogin,
    this.initialSubTab = 'gurus',
    this.initialGuruId = '',
  });

  final ApiClient api;
  final String asOf;
  final bool isAuthenticated;
  final void Function(String symbol, {ValueChanged<String>? onOpenGuru})
  onOpenStockResearch;
  final VoidCallback onOpenPortfolioOrLogin;
  final String initialSubTab;
  final String initialGuruId;

  @override
  State<InvestmentSmartMoneyCinemaPage> createState() =>
      _InvestmentSmartMoneyCinemaPageState();
}

class _InvestmentSmartMoneyCinemaPageState
    extends State<InvestmentSmartMoneyCinemaPage> {
  // Primary mode: gurus | inst_all | inst_active
  late String _mode = _normalizeSubTab(widget.initialSubTab);

  // ── Gurus State ───────────────────────────────────────────────────────────
  Map<String, dynamic>? _guruMatrix;
  bool _guruLoading = true;
  String? _guruError;
  String _guruQuarter = '';
  String _guruBoard = 'conviction'; // conviction | net_adds | net_trims
  bool _multiHolderOnly = false;
  final TextEditingController _guruSearchCtrl = TextEditingController();
  String _guruQuery = '';

  // Selected Guru Dossier (in-place smooth view inside gurus tab)
  String _selectedGuruId = '';
  Map<String, dynamic>? _guruDossier;
  bool _dossierLoading = false;
  String _dossierQuarterAcc = '';
  bool _dossierShowAllHoldings = false;
  String _dossierBtWindow = '10Y';
  int? _dossierBtHoverIndex;
  String _dossierBtRightTab = 'contributors'; // contributors | quarters

  // ── 13F Insights State ────────────────────────────────────────────────────
  Map<String, dynamic>? _instData;
  bool _instLoading = false;
  String? _instError;
  String _instQuarter = '';
  String _instSegment = 'all'; // all | sp500 | nasdaq100Proxy | smallCap
  String _instAction = 'increased'; // increased | new | reduced | exited
  String _instRank = 'amount'; // amount | shareChange | institutions | sharesHeldPct
  String _instSelectedTicker = '';
  final TextEditingController _instSearchCtrl = TextEditingController();
  String _instSearch = '';
  Timer? _instSearchDebounce;
  final Map<String, Map<String, dynamic>> _instDetailCache = {};
  bool _instDetailLoading = false;
  int _instSerial = 0;

  // ── Quick 13F Alert Inline State ──────────────────────────────────────────
  String? _alertTargetLabel;
  String? _alertTargetTicker;
  String? _alertTargetGuru;
  final TextEditingController _alertEmailCtrl = TextEditingController();
  bool _alertSubmitting = false;
  String? _alertFeedback;

  static String _normalizeSubTab(String raw) {
    final clean = raw.trim().toLowerCase();
    if (clean == '13f' || clean == 'inst_all' || clean == 'insights') {
      return 'inst_all';
    }
    if (clean == 'active' || clean == 'inst_active') return 'inst_active';
    return 'gurus';
  }

  @override
  void initState() {
    super.initState();
    unawaited(_loadGuruMatrix());
    if (_mode != 'gurus') {
      unawaited(_load13fData());
    }
    if (widget.initialGuruId.trim().isNotEmpty) {
      unawaited(_openGuruDossier(widget.initialGuruId.trim()));
    }
  }

  @override
  void didUpdateWidget(covariant InvestmentSmartMoneyCinemaPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.initialGuruId.isNotEmpty &&
        widget.initialGuruId != oldWidget.initialGuruId) {
      unawaited(_openGuruDossier(widget.initialGuruId));
    }
  }

  @override
  void dispose() {
    _instSearchDebounce?.cancel();
    _guruSearchCtrl.dispose();
    _instSearchCtrl.dispose();
    _alertEmailCtrl.dispose();
    super.dispose();
  }

  String _instScopeForMode() => _mode == 'inst_active' ? 'active' : 'all';

  Future<void> _loadGuruMatrix({String? quarter}) async {
    setState(() {
      _guruLoading = true;
      _guruError = null;
    });
    try {
      final qParam = (quarter ?? _guruQuarter).trim();
      final res = await widget.api.getJson(
        '/api/public/guru-holdings?asOf=${widget.asOf}${qParam.isEmpty ? '' : '&quarter=$qParam'}&bootstrap=guru-directory-v1',
      );
      if (!mounted) return;
      setState(() {
        _guruMatrix = res;
        _guruQuarter = text(res['reportDate'], qParam);
        _guruLoading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _guruLoading = false;
        _guruError = context.tr(
          '大师季度持仓暂时不可用，请点击重试。',
          'Guru quarterly holdings temporarily unavailable. Retry.',
        );
      });
    }
  }

  Future<void> _openGuruDossier(String guruId) async {
    if (guruId.isEmpty) return;
    setState(() {
      _mode = 'gurus';
      _selectedGuruId = guruId;
      _dossierLoading = true;
      _dossierShowAllHoldings = false;
      _dossierBtHoverIndex = null;
      _dossierBtRightTab = 'contributors';
      _guruDossier = null;
    });
    fireTelemetryEvent('guru_dossier_open', tab: 'smart_money', detail: guruId);
    try {
      final res = await widget.api.getJson(
        '/api/public/gurus/${Uri.encodeComponent(guruId)}?asOf=${widget.asOf}',
      );
      if (!mounted || _selectedGuruId != guruId) return;
      final btWindows = asMap(asMap(res['backtest'])['windows']);
      final preferredWin = btWindows.containsKey('10Y')
          ? '10Y'
          : (btWindows.containsKey('5Y')
                ? '5Y'
                : text(asMap(res['backtest'])['defaultWindow'], '5Y'));
      setState(() {
        _guruDossier = res;
        _dossierQuarterAcc = text(asMap(res['latest'])['accessionNumber']);
        _dossierBtWindow = preferredWin;
        _dossierBtHoverIndex = null;
        _dossierLoading = false;
      });
    } catch (_) {
      if (mounted && _selectedGuruId == guruId) {
        setState(() => _dossierLoading = false);
      }
    }
  }

  Future<void> _load13fData({String? quarter}) async {
    final serial = ++_instSerial;
    final scope = _instScopeForMode();
    setState(() {
      _instLoading = true;
      _instError = null;
    });
    try {
      final q = (quarter ?? _instQuarter).trim();
      final query = <String, String>{
        'asOf': widget.asOf,
        if (q.isNotEmpty) 'quarter': q,
        'action': _instAction,
        'rank': _instRank,
        'segment': _instSegment,
        'scope': scope,
        'limit': '80',
        if (_instSearch.trim().isNotEmpty) 'search': _instSearch.trim(),
      };
      final res = await widget.api.getJson(
        Uri(path: '/api/public/13f-insights', queryParameters: query).toString(),
      );
      if (!mounted || serial != _instSerial) return;
      final rows = asList(res['rows']);
      final nextQ = text(res['reportDate'], q);
      final nextTicker = rows.any((r) => r['ticker'] == _instSelectedTicker)
          ? _instSelectedTicker
          : text(res['selectedTicker'], text(rows.firstOrNull?['ticker']));
      setState(() {
        _instData = res;
        _instQuarter = nextQ;
        _instSelectedTicker = nextTicker;
        _instLoading = false;
      });
      if (nextTicker.isNotEmpty) {
        unawaited(_load13fTickerDetail(nextTicker, scope, nextQ));
      }
    } catch (_) {
      if (!mounted || serial != _instSerial) return;
      setState(() {
        _instLoading = false;
        _instError = context.tr(
          '13F 机构流向数据加载失败，请点击重试。',
          'Could not load 13F institutional data. Please retry.',
        );
      });
    }
  }

  Future<void> _load13fTickerDetail(
    String ticker,
    String scope,
    String quarter,
  ) async {
    if (ticker.isEmpty || quarter.isEmpty) return;
    final key = '$scope|$quarter|$ticker';
    if (_instDetailCache.containsKey(key)) {
      if (mounted) setState(() => _instDetailLoading = false);
      return;
    }
    setState(() => _instDetailLoading = true);
    try {
      final res = await widget.api.getJson(
        Uri(
          path: '/api/public/13f-insights/${Uri.encodeComponent(ticker)}',
          queryParameters: {
            'asOf': widget.asOf,
            'quarter': quarter,
            'scope': scope,
          },
        ).toString(),
      );
      if (!mounted) return;
      setState(() {
        _instDetailCache[key] = asMap(res['details']);
        _instDetailLoading = false;
      });
    } catch (_) {
      if (mounted) setState(() => _instDetailLoading = false);
    }
  }

  void _openInlineAlert({
    required String label,
    String? ticker,
    String? guruId,
  }) {
    setState(() {
      _alertTargetLabel = label;
      _alertTargetTicker = ticker;
      _alertTargetGuru = guruId;
      _alertFeedback = null;
    });
  }

  Future<void> _submitInlineAlert() async {
    final email = _alertEmailCtrl.text.trim();
    if (!email.contains('@') || !email.contains('.')) {
      setState(() {
        _alertFeedback = context.tr('请输入有效邮箱地址', 'Enter a valid email address');
      });
      return;
    }
    setState(() {
      _alertSubmitting = true;
      _alertFeedback = null;
    });
    try {
      final res = await http
          .post(
            apiUri('/api/public/digest-subscribe'),
            headers: const {'content-type': 'application/json'},
            body: jsonEncode({
              'email': email,
              'locale': appLanguageCode(context.language),
              'source': 'smart_money_alert',
              if (_alertTargetTicker != null)
                'watchedTickers': [_alertTargetTicker],
              if (_alertTargetGuru != null)
                'followedGurus': [_alertTargetGuru],
            }),
          )
          .timeout(const Duration(seconds: 6));
      if (!mounted) return;
      if (res.statusCode >= 200 && res.statusCode < 300) {
        fireTelemetryEvent(
          'digest_subscribed',
          tab: 'smart_money',
          detail: _alertTargetTicker ?? _alertTargetGuru ?? '',
        );
        setState(() {
          _alertSubmitting = false;
          _alertFeedback = context.tr(
            '订阅成功！下次 13F 季报披露 ${_alertTargetLabel ?? ''} 变动将自动邮件提醒。',
            'Subscribed! Next 13F moves for ${_alertTargetLabel ?? ''} will hit your inbox.',
          );
        });
      } else {
        setState(() {
          _alertSubmitting = false;
          _alertFeedback = context.tr('提交失败，请稍后重试', 'Failed to subscribe, retry');
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _alertSubmitting = false;
          _alertFeedback = context.tr('网络波动，请重试', 'Network error, retry');
        });
      }
    }
  }

  String _cleanInstName(String raw) {
    var s = raw.trim();
    if (s.isEmpty) return '—';
    s = s.replaceAll(RegExp(r'\s*/[A-Z0-9]{1,5}\s*$', caseSensitive: false), '');
    s = s.replaceAll(
      RegExp(
        r',?\s*\b(L\.?L\.?C\.?|L\.?P\.?|INC\.?|CORP\.?|CORPORATION|LTD\.?|LIMITED|PLC|N\.?A\.?)\b\.?',
        caseSensitive: false,
      ),
      ' ',
    );
    s = s.replaceAll(RegExp(r'\s{2,}'), ' ').trim();
    return s.length > 38 ? '${s.substring(0, 36)}…' : s;
  }

  String _usdM(dynamic v) {
    final n = nullableNumber(v);
    if (n == null) return '—';
    return formatCinemaStatementUsd(n * 1e6);
  }

  void _openStock(String sym) {
    if (sym.trim().isEmpty) return;
    widget.onOpenStockResearch(
      sym.trim().toUpperCase(),
      onOpenGuru: (gid) => unawaited(_openGuruDossier(gid)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final compact = MediaQuery.sizeOf(context).width < 760;
    final palette = Palette(false);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _buildSlimHeaderBar(compact),
        if (_alertTargetLabel != null) ...[
          const SizedBox(height: 10),
          _buildAlertCaptureBanner(compact),
        ],
        const SizedBox(height: 12),
        if (_mode == 'gurus')
          (_selectedGuruId.isNotEmpty
              ? _buildGuruDossierView(compact, palette)
              : _buildGurusWorkspace(compact, palette))
        else
          _build13fWorkspace(compact, palette),
      ],
    );
  }

  Widget _buildSlimHeaderBar(bool compact) {
    final gurusCount = asList(_guruMatrix?['gurus']).length;
    final activeQuarters = _mode == 'gurus'
        ? (_guruMatrix?['quarters'] as List? ?? const [])
            .map((e) => text(e))
            .where((e) => e.isNotEmpty)
            .toList()
        : (_instData?['quarters'] as List? ?? const [])
            .map((e) => text(e))
            .where((e) => e.isNotEmpty)
            .toList();
    final selectedQ = _mode == 'gurus' ? _guruQuarter : _instQuarter;

    return Wrap(
      spacing: 10,
      runSpacing: 8,
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        CinemaSegmentedTabs(
          selected: _mode,
          items: [
            (
              id: 'gurus',
              icon: Icons.groups_outlined,
              label: context.tr(
                gurusCount > 0 ? '投资大师 ($gurusCount)' : '投资大师 (30)',
                gurusCount > 0 ? 'Gurus ($gurusCount)' : 'Gurus (30)',
              ),
            ),
            (
              id: 'inst_all',
              icon: Icons.account_balance_outlined,
              label: context.tr('全机构 13F', 'All 13F'),
            ),
            (
              id: 'inst_active',
              icon: Icons.bolt_outlined,
              label: context.tr('主动基金', 'Active Funds'),
            ),
          ],
          onSelected: (next) {
            if (next == _mode && _selectedGuruId.isEmpty) return;
            setState(() {
              _mode = next;
              if (next != 'gurus') _selectedGuruId = '';
            });
            fireTelemetryEvent('smart_money_tab', tab: 'smart_money', detail: next);
            if (next == 'gurus') {
              if (_guruMatrix == null) unawaited(_loadGuruMatrix());
            } else {
              unawaited(_load13fData());
            }
          },
        ),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            if (activeQuarters.isNotEmpty &&
                activeQuarters.contains(selectedQ))
              Container(
                height: 36,
                padding: const EdgeInsets.symmetric(horizontal: 10),
                decoration: BoxDecoration(
                  color: CinemaColors.surface1,
                  borderRadius: BorderRadius.circular(9),
                  border: Border.all(color: CinemaColors.border),
                ),
                child: DropdownButtonHideUnderline(
                  child: DropdownButton<String>(
                    value: selectedQ,
                    isDense: true,
                    dropdownColor: CinemaColors.surface2,
                    icon: const Icon(
                      Icons.keyboard_arrow_down_rounded,
                      size: 16,
                      color: CinemaColors.muted,
                    ),
                    items: activeQuarters.take(12).map((q) {
                      return DropdownMenuItem(
                        value: q,
                        child: Text(
                          reportQuarterLabel(q),
                          style: const TextStyle(
                            color: CinemaColors.text,
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            fontFeatures: [FontFeature.tabularFigures()],
                          ),
                        ),
                      );
                    }).toList(),
                    onChanged: (q) {
                      if (q == null) return;
                      if (_mode == 'gurus') {
                        setState(() => _guruQuarter = q);
                        unawaited(_loadGuruMatrix(quarter: q));
                      } else {
                        setState(() => _instQuarter = q);
                        unawaited(_load13fData(quarter: q));
                      }
                    },
                  ),
                ),
              ),
            SizedBox(
              width: compact ? 180 : 210,
              height: 36,
              child: TextField(
                controller:
                    _mode == 'gurus' ? _guruSearchCtrl : _instSearchCtrl,
                style: const TextStyle(
                  color: CinemaColors.text,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
                decoration: InputDecoration(
                  isDense: true,
                  filled: true,
                  fillColor: CinemaColors.surface1,
                  prefixIcon: const Icon(
                    Icons.search_rounded,
                    size: 15,
                    color: CinemaColors.muted,
                  ),
                  prefixIconConstraints: const BoxConstraints(
                    minWidth: 32,
                    minHeight: 32,
                  ),
                  hintText: context.tr('筛选代码或公司…', 'Filter ticker…'),
                  hintStyle: const TextStyle(
                    color: CinemaColors.faint,
                    fontSize: 11.5,
                  ),
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 8,
                  ),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(9),
                    borderSide: const BorderSide(color: CinemaColors.border),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(9),
                    borderSide: const BorderSide(color: CinemaColors.border),
                  ),
                ),
                onChanged: (val) {
                  if (_mode == 'gurus') {
                    setState(() => _guruQuery = val);
                  } else {
                    setState(() => _instSearch = val);
                    _instSearchDebounce?.cancel();
                    _instSearchDebounce = Timer(
                      const Duration(milliseconds: 280),
                      () => unawaited(_load13fData()),
                    );
                  }
                },
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildAlertCaptureBanner(bool compact) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: CinemaColors.surface1,
        borderRadius: BorderRadius.circular(11),
        border: Border.all(color: CinemaColors.mintGlow.withValues(alpha: 0.42)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Icon(
                Icons.notifications_active_outlined,
                color: CinemaColors.mintGlow,
                size: 16,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  context.tr(
                    '订阅「$_alertTargetLabel」季度 13F 调仓变动提醒（零登录免费）',
                    'Subscribe to quarterly 13F moves for $_alertTargetLabel (Free)',
                  ),
                  style: const TextStyle(
                    color: CinemaColors.text,
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              IconButton(
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
                onPressed: () => setState(() => _alertTargetLabel = null),
                icon: const Icon(
                  Icons.close_rounded,
                  size: 16,
                  color: CinemaColors.muted,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: SizedBox(
                  height: 34,
                  child: TextField(
                    controller: _alertEmailCtrl,
                    keyboardType: TextInputType.emailAddress,
                    style: const TextStyle(
                      color: CinemaColors.text,
                      fontSize: 12.5,
                    ),
                    decoration: InputDecoration(
                      isDense: true,
                      filled: true,
                      fillColor: CinemaColors.surface2,
                      hintText: context.tr('输入接收邮箱…', 'Enter your email…'),
                      hintStyle: const TextStyle(
                        color: CinemaColors.faint,
                        fontSize: 12,
                      ),
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 8,
                      ),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(8),
                        borderSide: const BorderSide(color: CinemaColors.border),
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: CinemaColors.mintGlow,
                  foregroundColor: const Color(0xFF04120D),
                  minimumSize: const Size(74, 34),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8),
                  ),
                ),
                onPressed: _alertSubmitting ? null : _submitInlineAlert,
                child: Text(
                  _alertSubmitting
                      ? context.tr('提交中', 'Saving')
                      : context.tr('订阅提醒', 'Subscribe'),
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ],
          ),
          if (_alertFeedback != null) ...[
            const SizedBox(height: 6),
            Text(
              _alertFeedback!,
              style: const TextStyle(
                color: CinemaColors.mintGlow,
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ],
      ),
    );
  }

  // ═══════════════════════════════════════════════════════════════════════════
  // VIEW 1 · GURUS (30 REAL PORTRAITS + CONSENSUS TABLE + NATIVE DOSSIER)
  // ═══════════════════════════════════════════════════════════════════════════

  Widget _buildGurusWorkspace(bool compact, Palette palette) {
    if (_guruLoading) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 48),
        child: Center(
          child: CircularProgressIndicator(
            strokeWidth: 2.2,
            color: CinemaColors.mintGlow,
          ),
        ),
      );
    }
    if (_guruError != null || _guruMatrix == null) {
      return CinemaGlassCard(
        child: Row(
          children: [
            Expanded(
              child: Text(
                _guruError ?? context.tr('暂无大师数据', 'No Guru data'),
                style: const TextStyle(color: CinemaColors.coral, fontSize: 13),
              ),
            ),
            TextButton(
              onPressed: () => unawaited(_loadGuruMatrix()),
              child: Text(context.tr('重试', 'Retry')),
            ),
          ],
        ),
      );
    }

    final gurusList = asList(_guruMatrix?['gurus']);
    final guruById = <String, Map<String, dynamic>>{
      for (final g in gurusList) text(g['id']): g,
    };
    final allIds = guruById.keys.where((k) => k.isNotEmpty).toSet();
    final rows = asList(_guruMatrix?['rows']);
    final filtered = filterGuruMatrix(
      rows,
      allIds,
      query: _guruQuery,
      board: _guruBoard,
      sort: _guruBoard == 'conviction' ? 'conviction' : _guruBoard,
      multiHolderOnly: _guruBoard == 'conviction' && _multiHolderOnly,
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // 1. Horizontal 30-Guru Real Portrait Strip (Compact & High Recognition)
        CinemaGlassCard(
          padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      compact
                          ? context.tr(
                              '顶级大师 13F 头像墙 · 点击看持仓',
                              'Superinvestors · Tap for Holdings',
                            )
                          : context.tr(
                              '顶级大师 13F 实时头像墙 · 点击任意头像看完整持仓与调仓',
                              'Tracked Superinvestors · Click Any Portrait for Full Quarterly Holdings',
                            ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: CinemaColors.muted,
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  if (_guruQuarter.isNotEmpty) ...[
                    const SizedBox(width: 8),
                    Text(
                      'SEC 13F · ${reportQuarterLabel(_guruQuarter)}',
                      style: const TextStyle(
                        color: CinemaColors.mintGlow,
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        fontFeatures: [FontFeature.tabularFigures()],
                      ),
                    ),
                  ],
                ],
              ),
              const SizedBox(height: 10),
              SizedBox(
                height: 70,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  itemCount: gurusList.length,
                  separatorBuilder: (_, _) => const SizedBox(width: 8),
                  itemBuilder: (_, idx) {
                    final g = gurusList[idx];
                    final gid = text(g['id']);
                    final name = guruDisplayName(g, context.language);
                    return InkWell(
                      key: ValueKey('smart-guru-avatar-$gid'),
                      borderRadius: BorderRadius.circular(10),
                      onTap: () => unawaited(_openGuruDossier(gid)),
                      child: Container(
                        width: 78,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 4,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: CinemaColors.surface2.withValues(alpha: 0.65),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: CinemaColors.border),
                        ),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            GuruAvatar(guru: g, palette: palette, size: 36),
                            const SizedBox(height: 4),
                            Text(
                              name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              textAlign: TextAlign.center,
                              style: const TextStyle(
                                color: CinemaColors.text,
                                fontSize: 10.5,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),

        // 2. Consensus Ranking Filter Row
        Wrap(
          spacing: 8,
          runSpacing: 8,
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            CinemaSegmentedTabs(
              selected: _guruBoard,
              items: [
                (
                  id: 'conviction',
                  icon: Icons.star_outline_rounded,
                  label: context.tr('核心重仓共识', 'Top Conviction'),
                ),
                (
                  id: 'net_adds',
                  icon: Icons.trending_up_rounded,
                  label: context.tr('本季净加仓', 'Net Buys'),
                ),
                (
                  id: 'net_trims',
                  icon: Icons.trending_down_rounded,
                  label: context.tr('本季净减仓', 'Net Trims'),
                ),
              ],
              onSelected: (v) => setState(() => _guruBoard = v),
            ),
            if (_guruBoard == 'conviction')
              InkWell(
                borderRadius: BorderRadius.circular(8),
                onTap: () =>
                    setState(() => _multiHolderOnly = !_multiHolderOnly),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: _multiHolderOnly
                        ? CinemaColors.mintGlow.withValues(alpha: 0.14)
                        : CinemaColors.surface1,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(
                      color: _multiHolderOnly
                          ? CinemaColors.mintGlow.withValues(alpha: 0.5)
                          : CinemaColors.border,
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        _multiHolderOnly
                            ? Icons.check_box_rounded
                            : Icons.check_box_outline_blank_rounded,
                        size: 15,
                        color: _multiHolderOnly
                            ? CinemaColors.mintGlow
                            : CinemaColors.muted,
                      ),
                      const SizedBox(width: 5),
                      Text(
                        context.tr('仅看 2+ 位大师共持', '2+ Gurus Only'),
                        style: TextStyle(
                          color: _multiHolderOnly
                              ? CinemaColors.text
                              : CinemaColors.muted,
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 10),

        // 3. Clean High-Density Obsidian Stock Consensus Table (8+ rows above the fold!)
        CinemaGlassCard(
          padding: EdgeInsets.zero,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 9,
                ),
                decoration: const BoxDecoration(
                  color: CinemaColors.surface2,
                  border: Border(
                    bottom: BorderSide(color: CinemaColors.border),
                  ),
                ),
                child: Row(
                  children: [
                    Expanded(
                      flex: 3,
                      child: Text(
                        context.tr('美股标的（点击看动态财报）', 'Security (Click for Financials)'),
                        style: const TextStyle(
                          color: CinemaColors.muted,
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    if (!compact)
                      Expanded(
                        flex: 5,
                        child: Text(
                          context.tr('重仓大师与仓位占比', 'Holding Gurus & Portfolio Weight'),
                          style: const TextStyle(
                            color: CinemaColors.muted,
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    SizedBox(
                      width: compact ? 86 : 112,
                      child: Text(
                        context.tr('本季动向', 'QoQ Signal'),
                        textAlign: TextAlign.right,
                        style: const TextStyle(
                          color: CinemaColors.muted,
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    const SizedBox(width: 34),
                  ],
                ),
              ),
              if (filtered.isEmpty)
                Padding(
                  padding: const EdgeInsets.all(24),
                  child: Center(
                    child: Text(
                      context.tr('当前筛选下暂无匹配标的。', 'No matching stocks for current filter.'),
                      style: const TextStyle(
                        color: CinemaColors.muted,
                        fontSize: 12.5,
                      ),
                    ),
                  ),
                )
              else
                for (final row in filtered.take(35))
                  _buildGuruConsensusRow(row, guruById, allIds, compact, palette),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildGuruConsensusRow(
    Map<String, dynamic> row,
    Map<String, Map<String, dynamic>> guruById,
    Set<String> allIds,
    bool compact,
    Palette palette,
  ) {
    final sym = text(row['ticker']);
    final name = text(row['name'], sym);
    final stats = _computeGuruRowStats(row, allIds);
    final displayHolders = stats.held.take(compact ? 3 : 5).toList();

    return InkWell(
      key: ValueKey('smart-guru-stock-$sym'),
      onTap: () => _openStock(sym),
      child: Container(
        padding: EdgeInsets.symmetric(
          horizontal: compact ? 10 : 14,
          vertical: 10,
        ),
        decoration: const BoxDecoration(
          border: Border(bottom: BorderSide(color: CinemaColors.border)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  flex: 3,
                  child: Row(
                    children: [
                      StockLogo(ticker: sym, palette: palette, size: 30),
                      const SizedBox(width: 9),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Text(
                                  sym,
                                  style: const TextStyle(
                                    color: CinemaColors.text,
                                    fontSize: 13.5,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                                const SizedBox(width: 6),
                                Text(
                                  '${stats.holdersCount}${context.tr('位', 'G')}',
                                  style: const TextStyle(
                                    color: CinemaColors.mintGlow,
                                    fontSize: 10.5,
                                    fontWeight: FontWeight.w700,
                                    fontFeatures: [FontFeature.tabularFigures()],
                                  ),
                                ),
                              ],
                            ),
                            Text(
                              name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: CinemaColors.muted,
                                fontSize: 11,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                if (!compact)
                  Expanded(
                    flex: 5,
                    child: Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      children: displayHolders.map((m) {
                        final gid = text(m['guruId']);
                        final meta = guruById[gid] ?? {'id': gid, 'name': gid};
                        final wPct = (nullableNumber(m['weight']) ?? 0) * 100;
                        final act = text(m['action']);
                        return InkWell(
                          borderRadius: BorderRadius.circular(999),
                          onTap: () => unawaited(_openGuruDossier(gid)),
                          child: Container(
                            padding: const EdgeInsets.fromLTRB(3, 2, 8, 2),
                            decoration: BoxDecoration(
                              color: CinemaColors.surface2,
                              borderRadius: BorderRadius.circular(999),
                              border: Border.all(
                                color: (act == 'new' || act == 'increased')
                                    ? CinemaColors.mintGlow.withValues(
                                        alpha: 0.4,
                                      )
                                    : CinemaColors.border,
                              ),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                GuruAvatar(
                                  guru: meta,
                                  palette: palette,
                                  size: 20,
                                ),
                                const SizedBox(width: 5),
                                Text(
                                  '${guruDisplayName(meta, context.language).split(' ').first} ${wPct.toStringAsFixed(1)}%',
                                  style: const TextStyle(
                                    color: CinemaColors.text,
                                    fontSize: 10.5,
                                    fontWeight: FontWeight.w600,
                                    fontFeatures: [FontFeature.tabularFigures()],
                                  ),
                                ),
                              ],
                            ),
                          ),
                        );
                      }).toList(),
                    ),
                  ),
                SizedBox(
                  width: compact ? 86 : 112,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(
                        '${context.tr('合计', 'Sum')} ${(stats.sumWeight * 100).toStringAsFixed(1)}%',
                        style: const TextStyle(
                          color: CinemaColors.text,
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          fontFeatures: [FontFeature.tabularFigures()],
                        ),
                      ),
                      const SizedBox(height: 2),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.end,
                        children: [
                          if (stats.adds > 0)
                            Text(
                              '+${stats.adds}${context.tr('买', 'B')}',
                              style: const TextStyle(
                                color: CinemaColors.mintGlow,
                                fontSize: 10.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          if (stats.adds > 0 && stats.trims > 0)
                            const Text(
                              ' / ',
                              style: TextStyle(
                                color: CinemaColors.faint,
                                fontSize: 10.5,
                              ),
                            ),
                          if (stats.trims > 0)
                            Text(
                              '-${stats.trims}${context.tr('减', 'S')}',
                              style: const TextStyle(
                                color: CinemaColors.amber,
                                fontSize: 10.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          if (stats.adds == 0 && stats.trims == 0)
                            Text(
                              context.tr('稳持', 'Hold'),
                              style: const TextStyle(
                                color: CinemaColors.faint,
                                fontSize: 10.5,
                              ),
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 4),
                IconButton(
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(
                    minWidth: 30,
                    minHeight: 30,
                  ),
                  tooltip: context.tr('订阅 $sym 13F 提醒', 'Watch $sym 13F alerts'),
                  onPressed: () => _openInlineAlert(label: sym, ticker: sym),
                  icon: const Icon(
                    Icons.notifications_none_rounded,
                    size: 16,
                    color: CinemaColors.muted,
                  ),
                ),
              ],
            ),
            if (compact && displayHolders.isNotEmpty) ...[
              const SizedBox(height: 6),
              Wrap(
                spacing: 6,
                runSpacing: 4,
                children: displayHolders.map((m) {
                  final gid = text(m['guruId']);
                  final meta = guruById[gid] ?? {'id': gid, 'name': gid};
                  final wPct = (nullableNumber(m['weight']) ?? 0) * 100;
                  return InkWell(
                    borderRadius: BorderRadius.circular(999),
                    onTap: () => unawaited(_openGuruDossier(gid)),
                    child: Container(
                      padding: const EdgeInsets.fromLTRB(3, 2, 7, 2),
                      decoration: BoxDecoration(
                        color: CinemaColors.surface2,
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(color: CinemaColors.border),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          GuruAvatar(guru: meta, palette: palette, size: 18),
                          const SizedBox(width: 4),
                          Text(
                            '${guruDisplayName(meta, context.language).split(' ').first} ${wPct.toStringAsFixed(1)}%',
                            style: const TextStyle(
                              color: CinemaColors.muted,
                              fontSize: 10,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                }).toList(),
              ),
            ],
          ],
        ),
      ),
    );
  }

  // ── NATIVE CINEMA KV GURU RESEARCH DOSSIER ───────────────────────────────────

  Widget _buildGuruDossierView(bool compact, Palette palette) {
    if (_dossierLoading || _guruDossier == null) {
      return CinemaGlassCard(
        child: Column(
          children: [
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: () => setState(() => _selectedGuruId = ''),
                icon: const Icon(Icons.arrow_back_rounded, size: 16),
                label: Text(context.tr('返回全部大师', 'All Gurus')),
              ),
            ),
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 42),
              child: CircularProgressIndicator(
                strokeWidth: 2.2,
                color: CinemaColors.mintGlow,
              ),
            ),
          ],
        ),
      );
    }

    final guru = asMap(_guruDossier?['guru']);
    final style = asMap(_guruDossier?['styleProfile']);
    final history = asList(_guruDossier?['history']);
    final filing =
        history
            .where((h) => h['accessionNumber'] == _dossierQuarterAcc)
            .firstOrNull ??
        asMap(_guruDossier?['latest']);
    final holdings = asList(filing['topHoldings']);
    final buys = asList(filing['keyBuys']);
    final sells = asList(filing['keySells']);
    final gName = guruDisplayName(guru, context.language);
    final concTier = text(style['concentrationTier']);
    final turnTier = text(style['turnoverTier']);
    final avgTurn = nullableNumber(style['avgQuarterlyTurnover']);
    final top5 = nullableNumber(filing['top5Weight']);
    final totalVal = nullableNumber(
      filing['reported13fValue'] ??
          filing['totalValue'] ??
          filing['totalValueUsd'],
    );
    final posCount = nullableNumber(
      filing['positionCount'] ?? filing['holdingsCount'],
    );
    final validHistory = history.reversed
        .where((h) => text(h['accessionNumber']).isNotEmpty)
        .take(16)
        .toList();
    final activeAcc = text(filing['accessionNumber']);
    final selectedAcc = validHistory.any(
      (h) => text(h['accessionNumber']) == activeAcc,
    )
        ? activeAcc
        : (validHistory.isNotEmpty
              ? text(validHistory.first['accessionNumber'])
              : '');

    String concLabel(String t) => switch (t) {
      'ultra_concentrated' => context.tr('极致集中型', 'Ultra-Concentrated'),
      'concentrated' => context.tr('核心集中型', 'High-Conviction'),
      'diversified_systematic' => context.tr('广泛分散型', 'Diversified'),
      _ => context.tr('均衡配置型', 'Balanced'),
    };
    String turnLabel(String t) => switch (t) {
      'low_turnover' => context.tr('低换手长线复利', 'Low-Turnover Compounder'),
      'moderate_turnover' => context.tr('中频均衡调仓', 'Moderate Rebalancing'),
      'active_rotation' => context.tr('高频主动轮动', 'Active Rotation'),
      _ => context.tr('13F 申报机构', '13F Filer'),
    };

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Top Nav + Quarter Switcher
        Wrap(
          spacing: 10,
          runSpacing: 8,
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            TextButton.icon(
              key: const ValueKey('dossier-back-btn'),
              style: TextButton.styleFrom(
                foregroundColor: CinemaColors.mintGlow,
              ),
              onPressed: () => setState(() => _selectedGuruId = ''),
              icon: const Icon(Icons.arrow_back_rounded, size: 17),
              label: Text(
                context.tr('返回 30 位投资大师', 'Back to All Gurus'),
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
            ),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                if (validHistory.isNotEmpty && selectedAcc.isNotEmpty)
                  Container(
                    height: 34,
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    decoration: BoxDecoration(
                      color: CinemaColors.surface1,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: CinemaColors.border),
                    ),
                    child: DropdownButtonHideUnderline(
                      child: DropdownButton<String>(
                        value: selectedAcc,
                        isDense: true,
                        dropdownColor: CinemaColors.surface2,
                        items: validHistory.map((h) {
                          final acc = text(h['accessionNumber']);
                          final lbl = text(
                            h['quarterLabel'],
                            reportQuarterLabel(text(h['reportDate'])),
                          );
                          return DropdownMenuItem(
                            value: acc,
                            child: Text(
                              lbl,
                              style: const TextStyle(
                                color: CinemaColors.text,
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          );
                        }).toList(),
                        onChanged: (acc) {
                          if (acc != null) {
                            setState(() => _dossierQuarterAcc = acc);
                          }
                        },
                      ),
                    ),
                  ),
                FilledButton.tonalIcon(
                  key: const ValueKey('dossier-copy-claude-btn'),
                  style: FilledButton.styleFrom(
                    backgroundColor: CinemaColors.lilac.withValues(alpha: 0.16),
                    foregroundColor: CinemaColors.lilac,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 7,
                    ),
                    minimumSize: const Size(0, 34),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(8),
                    ),
                  ),
                  onPressed: () async {
                    final qLabel = text(
                      filing['quarterLabel'],
                      reportQuarterLabel(text(filing['reportDate'])),
                    );
                    final buf = StringBuffer()
                      ..writeln(
                        '# $gName — SEC 13F Portfolio ($qLabel)',
                      )
                      ..writeln(
                        '- Source: https://www.thesisforge.tech/?view=smart-money&guru=$_selectedGuruId',
                      )
                      ..writeln(
                        '- Reported 13F Value: ${totalVal != null ? "\$${(totalVal / 1e9).toStringAsFixed(2)}B" : "N/A"} | Positions: ${posCount?.round() ?? holdings.length} | Top-5 Concentration: ${top5 != null ? "${(top5 * 100).toStringAsFixed(1)}%" : "N/A"}',
                      )
                      ..writeln('\n## Top Holdings');
                    for (final item in holdings.take(12)) {
                      final h = asMap(item);
                      final w = nullableNumber(h['pctPortfolio'] ?? h['weight']);
                      buf.writeln(
                        '- ${text(h['ticker'])} (${text(h['issuer'], text(h['name']))}): ${w != null ? "${(w * 100).toStringAsFixed(2)}%" : "N/A"} [${text(h['action'], 'held')}]',
                      );
                    }
                    if (buys.isNotEmpty) {
                      buf.writeln(
                        '\nKey Buys: ${buys.take(6).map((b) => text(asMap(b)['ticker'])).where((s) => s.isNotEmpty).join(", ")}',
                      );
                    }
                    if (sells.isNotEmpty) {
                      buf.writeln(
                        'Key Sells: ${sells.take(6).map((s) => text(asMap(s)['ticker'])).where((s) => s.isNotEmpty).join(", ")}',
                      );
                    }
                    buf.writeln(
                      context.tr(
                        '\n请从机构买方角度分析这位大师本季度的核心仓位意图、隐含宏观押注，以及普通个人投资者最值得借鉴和最不能盲抄的风险点。',
                        '\nAnalyze this superinvestor’s latest 13F positioning, implied macro bet, and what retail investors should learn vs avoid blindly copying.',
                      ),
                    );
                    final copiedToast = context.tr(
                      '已复制 $gName 季报持仓与提示词，直接发给 Claude！',
                      'Copied $gName 13F dossier & prompt for Claude!',
                    );
                    await Clipboard.setData(ClipboardData(text: buf.toString()));
                    fireTelemetryEvent(
                      'copy_for_claude',
                      tab: 'smart_money',
                      detail: _selectedGuruId,
                    );
                    if (!mounted) return;
                    ScaffoldMessenger.maybeOf(context)?.showSnackBar(
                      SnackBar(
                        duration: const Duration(seconds: 2),
                        content: Text(copiedToast),
                      ),
                    );
                  },
                  icon: const Icon(Icons.auto_awesome_rounded, size: 14),
                  label: Text(
                    context.tr('喂给 Claude', 'Copy for Claude'),
                    style: const TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                Tooltip(
                  message: context.tr('复制大师档案直达链接', 'Copy guru dossier link'),
                  child: InkWell(
                    key: const ValueKey('dossier-share-link-btn'),
                    borderRadius: BorderRadius.circular(8),
                    onTap: () async {
                      final url =
                          'https://www.thesisforge.tech/?view=smart-money&guru=$_selectedGuruId';
                      final toast = context.tr(
                        '已复制 $gName 季报直达链接',
                        'Copied $gName 13F dossier link',
                      );
                      await Clipboard.setData(ClipboardData(text: url));
                      fireTelemetryEvent(
                        'share_link_copied',
                        tab: 'smart_money',
                        detail: _selectedGuruId,
                      );
                      if (!mounted) return;
                      ScaffoldMessenger.maybeOf(context)?.showSnackBar(
                        SnackBar(
                          duration: const Duration(seconds: 2),
                          content: Text(toast),
                        ),
                      );
                    },
                    child: Container(
                      width: 34,
                      height: 34,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: CinemaColors.surface1,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: CinemaColors.border),
                      ),
                      child: const Icon(
                        Icons.link_rounded,
                        size: 16,
                        color: CinemaColors.muted,
                      ),
                    ),
                  ),
                ),
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: CinemaColors.mintGlow,
                    side: BorderSide(
                      color: CinemaColors.mintGlow.withValues(alpha: 0.45),
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(8),
                    ),
                  ),
                  onPressed: () => _openInlineAlert(
                    label: gName,
                    guruId: _selectedGuruId,
                  ),
                  icon: const Icon(Icons.notifications_active_outlined, size: 15),
                  label: Text(
                    context.tr('订阅大师季报提醒', 'Watch Guru Alerts'),
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
        const SizedBox(height: 10),

        // Guru Identity Card
        CinemaGlassCard(
          padding: EdgeInsets.all(compact ? 14 : 18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  GuruAvatar(
                    guru: {...guru, 'avatarUrl': guru['avatar']},
                    palette: palette,
                    size: compact ? 52 : 62,
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          gName,
                          style: TextStyle(
                            color: CinemaColors.text,
                            fontSize: compact ? 20 : 24,
                            fontWeight: FontWeight.w900,
                            letterSpacing: -0.4,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          text(guru['entityName'], text(guru['name'])),
                          style: const TextStyle(
                            color: CinemaColors.muted,
                            fontSize: 12.5,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: [
                            if (concTier.isNotEmpty)
                              _pillTag(
                                concLabel(concTier),
                                CinemaColors.mintGlow,
                              ),
                            if (turnTier.isNotEmpty &&
                                turnTier != 'unclassified')
                              _pillTag(
                                avgTurn != null
                                    ? '${turnLabel(turnTier)} · ${(avgTurn * 100).toStringAsFixed(1)}%'
                                    : turnLabel(turnTier),
                                CinemaColors.sky,
                              ),
                            _pillTag(
                              '${history.length} ${context.tr('季实盘记录', 'Quarters')}',
                              CinemaColors.muted,
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              LayoutBuilder(
                builder: (_, c) {
                  final cols = c.maxWidth < 540 ? 2 : 4;
                  final w = (c.maxWidth - (cols - 1) * 8) / cols;
                  final cards = [
                    CinemaKpiPill(
                      label: context.tr('美股 13F 申报市值', 'Reported 13F Book'),
                      value: formatCinemaStatementUsd(totalVal),
                      subtext: text(filing['reportDate']),
                      accent: CinemaColors.mintGlow,
                    ),
                    CinemaKpiPill(
                      label: context.tr('持股数量', 'Positions'),
                      value: formatCinemaInt(posCount ?? holdings.length),
                      subtext: context.tr('普通股持仓', 'Long equity'),
                      accent: CinemaColors.text,
                    ),
                    CinemaKpiPill(
                      label: context.tr('前五大重仓集中度', 'Top-5 Concentration'),
                      value: top5 != null
                          ? '${(top5 * 100).toStringAsFixed(1)}%'
                          : '—',
                      subtext: context.tr('核心仓位占比', 'Core weight'),
                      accent: CinemaColors.sky,
                    ),
                    CinemaKpiPill(
                      label: context.tr('季度换手中位数', 'Median Qtr Turnover'),
                      value: avgTurn != null
                          ? '${(avgTurn * 100).toStringAsFixed(1)}%'
                          : '—',
                      subtext: turnLabel(turnTier),
                      accent: CinemaColors.amber,
                    ),
                  ];
                  return Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: cards
                        .map((k) => SizedBox(width: w, child: k))
                        .toList(),
                  );
                },
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),

        // Simulated 13F NAV Curve, Sharpe, Max Drawdown, Turnover & Transparent Methodology
        _buildDossierBacktestCard(compact, palette, guru, style),

        // Key Quarterly Moves (Buys vs Sells)
        if (buys.isNotEmpty || sells.isNotEmpty) ...[
          CinemaGlassCard(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  context.tr(
                    '当季关键加减仓操作 (${text(filing['quarterLabel'], text(filing['reportDate']))})',
                    'Key Quarterly Moves (${text(filing['quarterLabel'], text(filing['reportDate']))})',
                  ),
                  style: const TextStyle(
                    color: CinemaColors.text,
                    fontSize: 13.5,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 10),
                LayoutBuilder(
                  builder: (_, c) {
                    final buyList = _dossierMovesCol(
                      context.tr('新建与加仓 (${buys.length})', 'New & Added (${buys.length})'),
                      buys,
                      CinemaColors.mintGlow,
                      palette,
                    );
                    final sellList = _dossierMovesCol(
                      context.tr('减仓与清仓 (${sells.length})', 'Trimmed & Exited (${sells.length})'),
                      sells,
                      CinemaColors.amber,
                      palette,
                    );
                    if (c.maxWidth >= 680) {
                      return Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(child: buyList),
                          const SizedBox(width: 14),
                          Expanded(child: sellList),
                        ],
                      );
                    }
                    return Column(
                      children: [buyList, const SizedBox(height: 12), sellList],
                    );
                  },
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
        ],

        // Full Quarterly Holdings Table (every row clicks straight into Dynamic Financials!)
        CinemaGlassCard(
          padding: EdgeInsets.zero,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 10,
                ),
                decoration: const BoxDecoration(
                  color: CinemaColors.surface2,
                  border: Border(
                    bottom: BorderSide(color: CinemaColors.border),
                  ),
                ),
                child: Row(
                  children: [
                    Text(
                      context.tr(
                        '季度完整持仓明细 (${holdings.length} 只 · 点击任意标的看动态财报)',
                        'Quarterly Portfolio Holdings (${holdings.length} · Click Any Row for Financials)',
                      ),
                      style: const TextStyle(
                        color: CinemaColors.text,
                        fontSize: 12.5,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ],
                ),
              ),
              for (final h
                  in (_dossierShowAllHoldings ? holdings : holdings.take(15)))
                _buildDossierHoldingRow(h, palette),
              if (holdings.length > 15)
                Padding(
                  padding: const EdgeInsets.all(10),
                  child: Center(
                    child: TextButton(
                      onPressed: () => setState(
                        () => _dossierShowAllHoldings = !_dossierShowAllHoldings,
                      ),
                      child: Text(
                        _dossierShowAllHoldings
                            ? context.tr('收起至前 15 大重仓', 'Show Top 15')
                            : context.tr(
                                '展开全部 ${holdings.length} 只持仓',
                                'Show All ${holdings.length} Holdings',
                              ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildDossierBacktestCard(
    bool compact,
    Palette palette,
    Map<String, dynamic> guru,
    Map<String, dynamic> style,
  ) {
    final backtest = asMap(_guruDossier?['backtest']);
    final btStatus = text(backtest['status']);
    final simNote = text(backtest['simulationNote']);
    final windows = asMap(backtest['windows']);
    final availableKeys = [
      for (final k in const ['1Y', '3Y', '5Y', '10Y'])
        if (asMap(windows[k]).isNotEmpty &&
            asList(asMap(windows[k])['curve']).length >= 2)
          k,
    ];

    if (btStatus != 'ready' || availableKeys.isEmpty) {
      if (simNote.isEmpty) return const SizedBox.shrink();
      return Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: CinemaGlassCard(
          padding: const EdgeInsets.all(14),
          accentBorder: CinemaColors.amber.withValues(alpha: 0.32),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Icon(
                Icons.info_outline_rounded,
                size: 17,
                color: CinemaColors.amber,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      context.tr('13F 模拟净值曲线暂不可用', '13F Simulated NAV Unavailable'),
                      style: const TextStyle(
                        color: CinemaColors.text,
                        fontSize: 13,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      simNote,
                      style: const TextStyle(
                        color: CinemaColors.muted,
                        fontSize: 12,
                        height: 1.45,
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

    final activeKey = availableKeys.contains(_dossierBtWindow)
        ? _dossierBtWindow
        : (availableKeys.contains('10Y')
              ? '10Y'
              : (availableKeys.contains('5Y') ? '5Y' : availableKeys.last));
    final win = asMap(windows[activeKey]);
    final curve = asList(win['curve']);
    final attr = asMap(win['attribution']);
    final isProxy = win['kind'] == 'proxy' || win['status'] == 'proxy_ready';

    final totalRet = nullableNumber(win['totalReturn']);
    final benchRet = nullableNumber(win['benchmarkTotalReturn']);
    final exTotal = nullableNumber(win['excessTotalReturn']);
    final cagr = nullableNumber(win['cagr']);
    final benchCagr = nullableNumber(win['benchmarkCagr']);
    final exCagr = nullableNumber(win['excessCagr']);
    final vol = nullableNumber(win['volatility']);
    final sharpe = nullableNumber(win['sharpe']);
    final benchSharpe = nullableNumber(win['benchmarkSharpe']);
    final mdd = nullableNumber(win['maxDrawdown']);
    final benchMdd = nullableNumber(win['benchmarkMaxDrawdown']);
    final winQ = nullableNumber(attr['winQuarters'])?.round();
    final totalQ = nullableNumber(attr['totalQuarters'])?.round();
    final winRate = nullableNumber(attr['quarterlyWinRate']);

    final qtrTurn = nullableNumber(style['avgQuarterlyTurnover']);
    final annualTurnEst = qtrTurn != null ? qtrTurn * 4.0 : null;
    final startDate = text(win['startDate']);
    final endDate = text(win['endDate']);
    final gShort = guruDisplayName(guru, context.language);

    String pctText(double? v, {bool signed = false, int digits = 1}) {
      if (v == null || !v.isFinite) return '—';
      final p = v * 100;
      final sign = signed && p > 0 ? '+' : '';
      return '$sign${p.toStringAsFixed(digits)}%';
    }

    final activeIdx = (_dossierBtHoverIndex ?? (curve.length - 1))
        .clamp(0, curve.length - 1);
    final activePt = curve[activeIdx];
    final activeV = nullableNumber(activePt['v']) ?? 1.0;
    final activeB = nullableNumber(activePt['b']) ?? 1.0;
    final activeSpread = activeV - activeB;

    final chartWidget = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Live scrub / terminal readout pill strip
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
          decoration: BoxDecoration(
            color: CinemaColors.surface2,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: CinemaColors.border),
          ),
          child: Wrap(
            spacing: 12,
            runSpacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                text(activePt['d']),
                style: const TextStyle(
                  color: CinemaColors.muted,
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                  fontFeatures: [FontFeature.tabularFigures()],
                ),
              ),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 8,
                    height: 8,
                    decoration: const BoxDecoration(
                      color: CinemaColors.mintGlow,
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 5),
                  Text(
                    '$gShort ${activeV.toStringAsFixed(2)}x (${pctText(activeV - 1, signed: true)})',
                    style: const TextStyle(
                      color: CinemaColors.mintGlow,
                      fontSize: 11.5,
                      fontWeight: FontWeight.w800,
                      fontFeatures: [FontFeature.tabularFigures()],
                    ),
                  ),
                ],
              ),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 8,
                    height: 2,
                    color: CinemaColors.sky.withValues(alpha: 0.85),
                  ),
                  const SizedBox(width: 5),
                  Text(
                    'SPY ${activeB.toStringAsFixed(2)}x (${pctText(activeB - 1, signed: true)})',
                    style: const TextStyle(
                      color: CinemaColors.sky,
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                      fontFeatures: [FontFeature.tabularFigures()],
                    ),
                  ),
                ],
              ),
              Text(
                '${context.tr('超额', 'Spread')} ${pctText(activeSpread, signed: true)}',
                style: TextStyle(
                  color: activeSpread >= 0
                      ? CinemaColors.mintGlow
                      : CinemaColors.coral,
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        SizedBox(
          height: compact ? 205 : 235,
          child: LayoutBuilder(
            builder: (_, cc) {
              void scrub(double dx) {
                const leftPad = 50.0;
                const rightPad = 14.0;
                final plotW = math.max(1.0, cc.maxWidth - leftPad - rightPad);
                final frac = ((dx - leftPad) / plotW).clamp(0.0, 1.0);
                final idx = (frac * (curve.length - 1)).round().clamp(
                  0,
                  curve.length - 1,
                );
                if (_dossierBtHoverIndex != idx) {
                  setState(() => _dossierBtHoverIndex = idx);
                }
              }

              return MouseRegion(
                onHover: (e) => scrub(e.localPosition.dx),
                onExit: (_) => setState(() => _dossierBtHoverIndex = null),
                child: GestureDetector(
                  onTapDown: (e) => scrub(e.localPosition.dx),
                  onHorizontalDragUpdate: (e) => scrub(e.localPosition.dx),
                  child: CustomPaint(
                    key: const ValueKey('dossier-nav-curve-canvas'),
                    painter: _CinemaGuruNavCurvePainter(
                      curve: curve,
                      activeIndex: activeIdx,
                    ),
                    size: Size.infinite,
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );

    final attributionWidget = _buildDossierAttributionPanel(attr, palette);

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: CinemaGlassCard(
        key: const ValueKey('dossier-backtest-card'),
        padding: EdgeInsets.all(compact ? 14 : 18),
        accentBorder: CinemaColors.mintGlow.withValues(alpha: 0.24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Header + Window Selector (1Y / 3Y / 5Y / 10Y)
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Container(
                      width: 8,
                      height: 8,
                      decoration: BoxDecoration(
                        color: CinemaColors.mintGlow,
                        shape: BoxShape.circle,
                        boxShadow: [
                          BoxShadow(
                            color: CinemaColors.mintGlow.withValues(
                              alpha: 0.65,
                            ),
                            blurRadius: 8,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        context.tr(
                          '13F 披露模拟净值曲线与风控指标（vs SPY）',
                          '13F Simulated NAV Curve & Risk Metrics (vs SPY)',
                        ),
                        style: TextStyle(
                          color: CinemaColors.text,
                          fontSize: compact ? 14 : 15.5,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                    ),
                    if (!compact) ...[
                      const SizedBox(width: 10),
                      _pillTag(
                        isProxy
                            ? context.tr(
                                'Top-60 公开多头代理口径',
                                'Top-60 Public-Sleeve Proxy',
                              )
                            : context.tr(
                                '严格全持仓复权口径',
                                'Strict Full-Book Total Return',
                              ),
                        isProxy ? CinemaColors.sky : CinemaColors.mintGlow,
                      ),
                      const SizedBox(width: 10),
                      Container(
                        padding: const EdgeInsets.all(3),
                        decoration: BoxDecoration(
                          color: CinemaColors.surface2,
                          borderRadius: BorderRadius.circular(9),
                          border: Border.all(color: CinemaColors.border),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            for (final k in availableKeys)
                              InkWell(
                                key: ValueKey('dossier-bt-win-$k'),
                                borderRadius: BorderRadius.circular(6),
                                onTap: () => setState(() {
                                  _dossierBtWindow = k;
                                  _dossierBtHoverIndex = null;
                                }),
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                    vertical: 5,
                                  ),
                                  decoration: BoxDecoration(
                                    color: activeKey == k
                                        ? CinemaColors.mintGlow.withValues(
                                            alpha: 0.18,
                                          )
                                        : Colors.transparent,
                                    borderRadius: BorderRadius.circular(6),
                                    border: Border.all(
                                      color: activeKey == k
                                          ? CinemaColors.mintGlow.withValues(
                                              alpha: 0.55,
                                            )
                                          : Colors.transparent,
                                    ),
                                  ),
                                  child: Text(
                                    k,
                                    style: TextStyle(
                                      color: activeKey == k
                                          ? CinemaColors.mintGlow
                                          : CinemaColors.muted,
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w800,
                                      fontFeatures: const [
                                        FontFeature.tabularFigures(),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 5),
                Text(
                  context.tr(
                    '区间 $startDate 至 $endDate · 按 SEC 13F 公开披露后首个交易日收盘价调仓（零前视）',
                    'Window $startDate to $endDate · Rebalanced at first US close after SEC 13F acceptance (zero look-ahead)',
                  ),
                  style: const TextStyle(
                    color: CinemaColors.muted,
                    fontSize: 11.5,
                  ),
                ),
                if (compact) ...[
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      _pillTag(
                        isProxy
                            ? context.tr(
                                'Top-60 公开多头代理口径',
                                'Top-60 Public-Sleeve Proxy',
                              )
                            : context.tr(
                                '严格全持仓复权口径',
                                'Strict Full-Book Total Return',
                              ),
                        isProxy ? CinemaColors.sky : CinemaColors.mintGlow,
                      ),
                      Container(
                        padding: const EdgeInsets.all(3),
                        decoration: BoxDecoration(
                          color: CinemaColors.surface2,
                          borderRadius: BorderRadius.circular(9),
                          border: Border.all(color: CinemaColors.border),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            for (final k in availableKeys)
                              InkWell(
                                key: ValueKey('dossier-bt-win-$k'),
                                borderRadius: BorderRadius.circular(6),
                                onTap: () => setState(() {
                                  _dossierBtWindow = k;
                                  _dossierBtHoverIndex = null;
                                }),
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                    vertical: 5,
                                  ),
                                  decoration: BoxDecoration(
                                    color: activeKey == k
                                        ? CinemaColors.mintGlow.withValues(
                                            alpha: 0.18,
                                          )
                                        : Colors.transparent,
                                    borderRadius: BorderRadius.circular(6),
                                    border: Border.all(
                                      color: activeKey == k
                                          ? CinemaColors.mintGlow.withValues(
                                              alpha: 0.55,
                                            )
                                          : Colors.transparent,
                                    ),
                                  ),
                                  child: Text(
                                    k,
                                    style: TextStyle(
                                      color: activeKey == k
                                          ? CinemaColors.mintGlow
                                          : CinemaColors.muted,
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w800,
                                      fontFeatures: const [
                                        FontFeature.tabularFigures(),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ],
              ],
            ),
            const SizedBox(height: 14),

            // 6 Core Risk/Return KPI Cards (Cumulative, CAGR, Sharpe, Max DD, Turnover, Win Rate)
            LayoutBuilder(
              builder: (_, c) {
                final cols = c.maxWidth >= 900
                    ? 6
                    : (c.maxWidth >= 560 ? 3 : 2);
                final w = (c.maxWidth - (cols - 1) * 8) / cols;
                final tiles = [
                  CinemaKpiPill(
                    label: context.tr('区间累计收益', 'Total Return'),
                    value: pctText(totalRet, signed: true),
                    subtext:
                        'SPY ${pctText(benchRet, signed: true)} · ${pctText(exTotal, signed: true)}',
                    accent: (totalRet ?? 0) >= 0
                        ? CinemaColors.mintGlow
                        : CinemaColors.coral,
                  ),
                  CinemaKpiPill(
                    label: context.tr('模拟年化 (CAGR)', 'Simulated CAGR'),
                    value: pctText(cagr, signed: true),
                    subtext:
                        'SPY ${pctText(benchCagr, signed: true)} · ${pctText(exCagr, signed: true)}',
                    accent: (exCagr ?? 0) >= 0
                        ? CinemaColors.mintGlow
                        : CinemaColors.sky,
                  ),
                  CinemaKpiPill(
                    label: context.tr('模拟夏普 (Sharpe)', 'Simulated Sharpe'),
                    value: sharpe != null ? sharpe.toStringAsFixed(2) : '—',
                    subtext:
                        'SPY ${benchSharpe?.toStringAsFixed(2) ?? '—'} · ${context.tr('波动', 'Vol')} ${pctText(vol)}',
                    accent: (sharpe ?? 0) >= (benchSharpe ?? 0)
                        ? CinemaColors.mintGlow
                        : CinemaColors.text,
                  ),
                  CinemaKpiPill(
                    label: context.tr('最大回撤 (Max DD)', 'Max Drawdown'),
                    value: pctText(mdd),
                    subtext: 'SPY ${pctText(benchMdd)}',
                    accent: CinemaColors.coral,
                  ),
                  CinemaKpiPill(
                    label: context.tr('估算年化换手', 'Est. Annual Turnover'),
                    value: annualTurnEst != null
                        ? '${(annualTurnEst * 100).toStringAsFixed(0)}%'
                        : '—',
                    subtext: qtrTurn != null
                        ? context.tr(
                            '单季中位数 ${(qtrTurn * 100).toStringAsFixed(1)}%',
                            'Qtr median ${(qtrTurn * 100).toStringAsFixed(1)}%',
                          )
                        : context.tr('13F 单边换手', '13F one-way'),
                    accent: CinemaColors.amber,
                  ),
                  CinemaKpiPill(
                    label: context.tr('季度跑赢 SPY 胜率', 'Quarterly Win Rate'),
                    value: winRate != null
                        ? '${(winRate * 100).toStringAsFixed(0)}%'
                        : '—',
                    subtext: (winQ != null && totalQ != null)
                        ? context.tr(
                            '跑赢 $winQ / $totalQ 个季度',
                            'Beat SPY $winQ / $totalQ qtrs',
                          )
                        : 'vs SPY',
                    accent: (winRate ?? 0) >= 0.5
                        ? CinemaColors.mintGlow
                        : CinemaColors.muted,
                  ),
                ];
                return Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: tiles
                      .map((t) => SizedBox(width: w, child: t))
                      .toList(),
                );
              },
            ),
            const SizedBox(height: 14),

            // Chart + Attribution (side-by-side on wide desktop, stacked on mobile)
            LayoutBuilder(
              builder: (_, c) {
                if (c.maxWidth >= 900) {
                  return Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(flex: 7, child: chartWidget),
                      const SizedBox(width: 16),
                      Container(
                        width: 1,
                        height: 270,
                        color: CinemaColors.border,
                      ),
                      const SizedBox(width: 16),
                      Expanded(flex: 4, child: attributionWidget),
                    ],
                  );
                }
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    chartWidget,
                    const SizedBox(height: 14),
                    const Divider(height: 1, color: CinemaColors.border),
                    const SizedBox(height: 12),
                    attributionWidget,
                  ],
                );
              },
            ),
            const SizedBox(height: 14),

            // Crystal-Clear Methodology Box ("写清楚是怎么做的曲线")
            _buildDossierMethodologyBox(
              isProxy: isProxy,
              startDate: startDate,
              endDate: endDate,
              simNote: simNote,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildDossierAttributionPanel(
    Map<String, dynamic> attr,
    Palette palette,
  ) {
    final winners = asList(attr['topContributors']);
    final losers = asList(attr['bottomContributors']);
    final quarters = asList(attr['quarters']);

    String signedPct(dynamic v) {
      final n = nullableNumber(v);
      if (n == null) return '—';
      final p = n * 100;
      return '${p > 0 ? '+' : ''}${p.toStringAsFixed(1)}%';
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 6,
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(
              context.tr('超额收益归因', 'Return Attribution'),
              style: const TextStyle(
                color: CinemaColors.text,
                fontSize: 13,
                fontWeight: FontWeight.w800,
              ),
            ),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (final tab in [
                  ('contributors', context.tr('核心贡献股', 'Drivers')),
                  ('quarters', context.tr('历季胜负', 'Quarters')),
                ])
                  Padding(
                    padding: const EdgeInsets.only(left: 4),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(6),
                      onTap: () =>
                          setState(() => _dossierBtRightTab = tab.$1),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: _dossierBtRightTab == tab.$1
                              ? CinemaColors.mintGlow.withValues(alpha: 0.16)
                              : CinemaColors.surface2,
                          borderRadius: BorderRadius.circular(6),
                          border: Border.all(
                            color: _dossierBtRightTab == tab.$1
                                ? CinemaColors.mintGlow.withValues(alpha: 0.45)
                                : CinemaColors.border,
                          ),
                        ),
                        child: Text(
                          tab.$2,
                          style: TextStyle(
                            color: _dossierBtRightTab == tab.$1
                                ? CinemaColors.mintGlow
                                : CinemaColors.muted,
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ],
        ),
        const SizedBox(height: 10),
        if (_dossierBtRightTab == 'contributors')
          ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 235),
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (winners.isNotEmpty) ...[
                    Text(
                      context.tr('主要盈利贡献（点击看财报）', 'Top Wealth Creators'),
                      style: const TextStyle(
                        color: CinemaColors.mintGlow,
                        fontSize: 10.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 5),
                    for (final c in winners.take(4))
                      _buildDossierContributorRow(c, true, palette),
                  ],
                  if (losers.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    Text(
                      context.tr('主要回撤拖累', 'Main Detractors'),
                      style: const TextStyle(
                        color: CinemaColors.coral,
                        fontSize: 10.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 5),
                    for (final c in losers.take(3))
                      _buildDossierContributorRow(c, false, palette),
                  ],
                ],
              ),
            ),
          )
        else
          ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 235),
            child: ListView.separated(
              shrinkWrap: true,
              itemCount: math.min(quarters.length, 12),
              separatorBuilder: (_, _) =>
                  const Divider(height: 1, color: CinemaColors.border),
              itemBuilder: (_, i) {
                final q = quarters[i];
                final ex = nullableNumber(q['excessReturn']) ?? 0;
                final lead = asList(q['topWinners']).firstOrNull;
                return Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Row(
                    children: [
                      SizedBox(
                        width: 60,
                        child: Text(
                          text(q['label']),
                          style: const TextStyle(
                            color: CinemaColors.text,
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            fontFeatures: [FontFeature.tabularFigures()],
                          ),
                        ),
                      ),
                      Expanded(
                        child: Text(
                          '${signedPct(q['portfolioReturn'])} vs SPY ${signedPct(q['benchmarkReturn'])}${lead != null ? ' · #1 ${text(lead['ticker'])}' : ''}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: CinemaColors.muted,
                            fontSize: 11,
                            fontFeatures: [FontFeature.tabularFigures()],
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Text(
                        signedPct(ex),
                        style: TextStyle(
                          color: ex >= 0
                              ? CinemaColors.mintGlow
                              : CinemaColors.coral,
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
      ],
    );
  }

  Widget _buildDossierContributorRow(
    Map<String, dynamic> c,
    bool positive,
    Palette palette,
  ) {
    final sym = text(c['ticker']);
    final contrib = nullableNumber(c['totalContributionPct']);
    final qHeld = nullableNumber(c['quartersHeld'])?.round();
    final tint = positive ? CinemaColors.mintGlow : CinemaColors.coral;
    return InkWell(
      borderRadius: BorderRadius.circular(7),
      onTap: () => _openStock(sym),
      child: Container(
        margin: const EdgeInsets.only(bottom: 5),
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
        decoration: BoxDecoration(
          color: CinemaColors.surface2,
          borderRadius: BorderRadius.circular(7),
          border: Border.all(color: CinemaColors.border),
        ),
        child: Row(
          children: [
            StockLogo(ticker: sym, palette: palette, size: 20),
            const SizedBox(width: 7),
            Expanded(
              child: Text(
                '$sym${qHeld != null ? ' · ${context.tr('持 $qHeld 季', '${qHeld}Q')}' : ''}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: CinemaColors.text,
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            Text(
              contrib != null
                  ? '${contrib > 0 ? '+' : ''}${(contrib * 100).toStringAsFixed(1)}%'
                  : '—',
              style: TextStyle(
                color: tint,
                fontSize: 11.5,
                fontWeight: FontWeight.w800,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildDossierMethodologyBox({
    required bool isProxy,
    required String startDate,
    required String endDate,
    required String simNote,
  }) {
    final items = [
      (
        context.tr('1. 零前视调仓日', '1. Zero Look-Ahead Execution'),
        context.tr(
          '严格依据每份 SEC 13F 原始申报公开披露时间戳（acceptanceDateTime）后的首个美股交易日收盘价完成调仓，绝不提前使用季末日价格。',
          'Rebalanced strictly at the first US market close after each SEC 13F filing acceptance timestamp—never using quarter-end hindsight prices.',
        ),
      ),
      (
        context.tr('2. 全收益复权 + 权重自然漂移', '2. Drifted Total Return'),
        context.tr(
          '两季之间按拆股与股息再投资复权价每日真实漂移，并计入已审计现金并购与换股公司行动；基准同步采用 SPY 全收益复权曲线（起点 $startDate 归一化为 1.00，截至 $endDate）。',
          'Between filings, weights drift daily using split- and dividend-adjusted total return prices plus audited cash/stock corporate actions, benchmarked to SPY total return rebased to 1.00 on $startDate through $endDate.',
        ),
      ),
      (
        context.tr('3. 风险指标与换手口径', '3. Sharpe, Drawdown & Turnover Math'),
        context.tr(
          '夏普比率 = 区间日频模拟收益年化均值 ÷ 年化波动率（无风险利率按 0% 与同区间 SPY 同口径对比）；最大回撤取日频净值历史最高点至随后谷值；估算年化换手 = 近 8 份有效 13F 季报单边换手中位数 × 4。',
          'Sharpe = annualized mean daily simulated return divided by annualized daily volatility (Rf = 0%, matching benchmark SPY); Max Drawdown = daily peak-to-trough decline; Est. Annual Turnover = median single-quarter 13F one-way turnover over the last 8 valid filings × 4.',
        ),
      ),
      (
        context.tr('4. 边界声明与局限', '4. Scope & Limitations'),
        isProxy
            ? context.tr(
                '当前窗口采用 Top-60 公开美股多头代理口径（按 13F 普通股多头重算权重），仅反映 SEC 披露的美股多头组合，不含空头、期权、非美股、未披露现金/杠杆，且未扣除交易佣金、冲击成本与税费，不代表基金实际业绩。',
                'This window uses the Top-60 US public long-equity sleeve proxy (reweighted across disclosed 13F common stock longs). Excludes shorts, options, non-US equities, cash, leverage, commissions, slippage, and taxes—not actual net fund performance.',
              )
            : context.tr(
                '当前窗口采用严格全持仓复权口径，但仍仅覆盖 SEC 13F 披露的美股公开多头，不含空头、期权、非美股、未披露现金/杠杆，且未扣除交易佣金、冲击成本与税费，不代表基金实际业绩。',
                'This window uses the strict full-book US 13F long-equity model, which covers disclosed US common longs only and excludes shorts, options, non-US equities, cash, leverage, commissions, slippage, and taxes—not actual net fund performance.',
              ),
      ),
    ];

    return Container(
      key: const ValueKey('dossier-methodology-box'),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: CinemaColors.canvas.withValues(alpha: 0.72),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: CinemaColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(
                Icons.architecture_rounded,
                size: 15,
                color: CinemaColors.sky,
              ),
              const SizedBox(width: 6),
              Text(
                context.tr(
                  '模拟净值曲线构建口径（如何算出这条曲线）',
                  'Simulation Methodology (How This Curve Is Built)',
                ),
                style: const TextStyle(
                  color: CinemaColors.text,
                  fontSize: 12,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          for (var i = 0; i < items.length; i++) ...[
            if (i > 0) const SizedBox(height: 5),
            RichText(
              text: TextSpan(
                style: const TextStyle(
                  color: CinemaColors.muted,
                  fontSize: 11.2,
                  height: 1.45,
                ),
                children: [
                  TextSpan(
                    text: '${items[i].$1}：',
                    style: const TextStyle(
                      color: CinemaColors.text,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  TextSpan(text: items[i].$2),
                ],
              ),
            ),
          ],
          if (simNote.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(
              simNote,
              style: const TextStyle(
                color: CinemaColors.amber,
                fontSize: 11,
                height: 1.4,
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _dossierMovesCol(
    String title,
    List<Map<String, dynamic>> items,
    Color tint,
    Palette palette,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          title,
          style: TextStyle(
            color: tint,
            fontSize: 12,
            fontWeight: FontWeight.w800,
          ),
        ),
        const SizedBox(height: 6),
        if (items.isEmpty)
          Text(
            context.tr('本季无此类变动', 'None this quarter'),
            style: const TextStyle(color: CinemaColors.faint, fontSize: 11.5),
          )
        else
          for (final m in items.take(6))
            InkWell(
              borderRadius: BorderRadius.circular(8),
              onTap: () => _openStock(text(m['ticker'])),
              child: Container(
                margin: const EdgeInsets.only(bottom: 6),
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                decoration: BoxDecoration(
                  color: CinemaColors.surface2,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: CinemaColors.border),
                ),
                child: Row(
                  children: [
                    StockLogo(
                      ticker: text(m['ticker']),
                      palette: palette,
                      size: 22,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        text(m['ticker']),
                        style: const TextStyle(
                          color: CinemaColors.text,
                          fontSize: 12.5,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                    Text(
                      nullableNumber(m['weight']) != null
                          ? '${(nullableNumber(m['weight'])! * 100).toStringAsFixed(1)}%'
                          : text(m['action']),
                      style: TextStyle(
                        color: tint,
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ],
                ),
              ),
            ),
      ],
    );
  }

  Widget _buildDossierHoldingRow(Map<String, dynamic> h, Palette palette) {
    final sym = text(h['ticker']);
    final name = text(h['issuer'], text(h['name'], sym));
    final wFrac =
        (nullableNumber(
                  h['pctPortfolio'] ?? h['pctCommonLong'] ?? h['weight'],
                ) ??
                0.0)
            .clamp(0.0, 1.0);
    final val = nullableNumber(h['value'] ?? h['reportedValue']);
    final act = text(h['action']);
    final actColor = (act == 'new' || act == 'increased')
        ? CinemaColors.mintGlow
        : (act == 'reduced' || act == 'sold_out')
        ? CinemaColors.amber
        : CinemaColors.muted;
    final actLbl = switch (act) {
      'new' => context.tr('新建', 'New'),
      'increased' => context.tr('加仓', 'Added'),
      'reduced' => context.tr('减仓', 'Trimmed'),
      'sold_out' => context.tr('清仓', 'Exited'),
      _ => context.tr('持有', 'Held'),
    };

    return InkWell(
      onTap: () => _openStock(sym),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
        decoration: const BoxDecoration(
          border: Border(bottom: BorderSide(color: CinemaColors.border)),
        ),
        child: Row(
          children: [
            StockLogo(ticker: sym, palette: palette, size: 28),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    sym,
                    style: const TextStyle(
                      color: CinemaColors.text,
                      fontSize: 13,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  Text(
                    name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: CinemaColors.muted,
                      fontSize: 10.5,
                    ),
                  ),
                ],
              ),
            ),
            SizedBox(
              width: 108,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    '${(wFrac * 100).toStringAsFixed(2)}%',
                    style: const TextStyle(
                      color: CinemaColors.mintGlow,
                      fontSize: 12.5,
                      fontWeight: FontWeight.w800,
                      fontFeatures: [FontFeature.tabularFigures()],
                    ),
                  ),
                  const SizedBox(height: 4),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(3),
                    child: LinearProgressIndicator(
                      value: (wFrac * 3.0).clamp(0.04, 1.0),
                      minHeight: 4,
                      backgroundColor: Colors.white.withValues(alpha: 0.06),
                      valueColor: const AlwaysStoppedAnimation(
                        CinemaColors.mintGlow,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 14),
            SizedBox(
              width: 78,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    formatCinemaStatementUsd(val),
                    style: const TextStyle(
                      color: CinemaColors.text,
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      fontFeatures: [FontFeature.tabularFigures()],
                    ),
                  ),
                  Text(
                    actLbl,
                    style: TextStyle(
                      color: actColor,
                      fontSize: 10.5,
                      fontWeight: FontWeight.w700,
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

  // ═══════════════════════════════════════════════════════════════════════════
  // VIEW 2 & 3 · ALL 13F INSTITUTIONS (8,810) & ACTIVE MANAGERS (2,223)
  // ═══════════════════════════════════════════════════════════════════════════

  Widget _build13fWorkspace(bool compact, Palette palette) {
    if (_instLoading && _instData == null) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 48),
        child: Center(
          child: CircularProgressIndicator(
            strokeWidth: 2.2,
            color: CinemaColors.mintGlow,
          ),
        ),
      );
    }
    if (_instError != null && _instData == null) {
      return CinemaGlassCard(
        child: Row(
          children: [
            Expanded(
              child: Text(
                _instError!,
                style: const TextStyle(color: CinemaColors.coral, fontSize: 13),
              ),
            ),
            TextButton(
              onPressed: () => unawaited(_load13fData()),
              child: Text(context.tr('重试', 'Retry')),
            ),
          ],
        ),
      );
    }

    final isActive = _mode == 'inst_active';
    final data = _instData ?? const <String, dynamic>{};
    final rows = asList(data['rows']);
    final activity = asMap(data['activity']);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_instLoading)
          const Padding(
            padding: EdgeInsets.only(bottom: 8),
            child: LinearProgressIndicator(
              minHeight: 2,
              color: CinemaColors.mintGlow,
              backgroundColor: Colors.transparent,
            ),
          ),
        if (isActive)
          _buildActiveManagerPulse(data, compact)
        else
          _buildAll13fMarketPulse(data, compact),
        const SizedBox(height: 12),

        // Compact 1-Row Action + Ranking Filter Bar (Zero bloated 4x152px bricks!)
        CinemaGlassCard(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          child: Wrap(
            spacing: 10,
            runSpacing: 8,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              CinemaSegmentedTabs(
                selected: _instAction,
                items: [
                  (
                    id: 'increased',
                    icon: Icons.trending_up_rounded,
                    label:
                        '${context.tr('加仓', 'Adds')} ${formatCinemaInt(nullableNumber(activity['increases']))}',
                  ),
                  (
                    id: 'new',
                    icon: Icons.add_circle_outline_rounded,
                    label:
                        '${context.tr('新建', 'New')} ${formatCinemaInt(nullableNumber(activity['newPositions']))}',
                  ),
                  (
                    id: 'reduced',
                    icon: Icons.trending_down_rounded,
                    label:
                        '${context.tr('减仓', 'Trims')} ${formatCinemaInt(nullableNumber(activity['reductions']))}',
                  ),
                  (
                    id: 'exited',
                    icon: Icons.logout_rounded,
                    label:
                        '${context.tr('清仓', 'Exits')} ${formatCinemaInt(nullableNumber(activity['exits']))}',
                  ),
                ],
                onSelected: (act) {
                  setState(() => _instAction = act);
                  unawaited(_load13fData());
                },
              ),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final r in const [
                    ('amount', '按变动金额', 'By Amount'),
                    ('shareChange', '按市值占比Δ', 'By Share Δ'),
                    ('institutions', '按机构数', 'By Filers'),
                    ('sharesHeldPct', '按持股占比', 'By Held %'),
                  ])
                    InkWell(
                      borderRadius: BorderRadius.circular(7),
                      onTap: () {
                        setState(() => _instRank = r.$1);
                        unawaited(_load13fData());
                      },
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 9,
                          vertical: 5,
                        ),
                        decoration: BoxDecoration(
                          color: _instRank == r.$1
                              ? CinemaColors.mintGlow.withValues(alpha: 0.16)
                              : CinemaColors.surface2,
                          borderRadius: BorderRadius.circular(7),
                          border: Border.all(
                            color: _instRank == r.$1
                                ? CinemaColors.mintGlow.withValues(alpha: 0.5)
                                : CinemaColors.border,
                          ),
                        ),
                        child: Text(
                          context.tr(r.$2, r.$3),
                          style: TextStyle(
                            color: _instRank == r.$1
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
        ),
        const SizedBox(height: 12),

        // Desktop 56% / 44% Split; Mobile Stacked
        LayoutBuilder(
          builder: (_, c) {
            final wide = c.maxWidth >= 980;
            final listWidget = _build13fRankedList(rows, compact, palette, wide);
            final detailWidget = _build13fDetailPanel(rows, palette);
            if (!wide) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  listWidget,
                  const SizedBox(height: 12),
                  detailWidget,
                ],
              );
            }
            return Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(flex: 56, child: listWidget),
                const SizedBox(width: 14),
                Expanded(flex: 44, child: detailWidget),
              ],
            );
          },
        ),
      ],
    );
  }

  Widget _buildAll13fMarketPulse(Map<String, dynamic> data, bool compact) {
    final overview = asMap(asMap(data['marketOverview'])[_instSegment]);
    final rawHist = asList(data['marketHistory']);
    final histPts = <({String date, double pct})>[];
    for (final item in rawHist) {
      final seg = asMap(asMap(item['segments'])[_instSegment]);
      final val = nullableNumber(seg['institutionalOwnershipPct']);
      if (val != null) {
        histPts.add((date: text(item['reportDate']), pct: val));
      }
    }
    final latest = nullableNumber(overview['institutionalOwnershipPct']);
    final prior = histPts.length >= 2 ? histPts[histPts.length - 2].pct : null;
    final deltaPp = (latest != null && prior != null) ? latest - prior : null;
    final netChgM = nullableNumber(overview['netChangeValueM']) ?? 0;

    return CinemaGlassCard(
      padding: EdgeInsets.all(compact ? 12 : 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: 10,
            runSpacing: 8,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    context.tr('机构持股宏观脉搏', 'Institutional Ownership Pulse'),
                    style: const TextStyle(
                      color: CinemaColors.text,
                      fontSize: 14.5,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(width: 10),
                  if (latest != null)
                    Text(
                      '${latest.toStringAsFixed(1)}%',
                      style: const TextStyle(
                        color: CinemaColors.mintGlow,
                        fontSize: 18,
                        fontWeight: FontWeight.w900,
                        fontFeatures: [FontFeature.tabularFigures()],
                      ),
                    ),
                  if (deltaPp != null) ...[
                    const SizedBox(width: 6),
                    _pillTag(
                      '${deltaPp >= 0 ? '+' : ''}${deltaPp.toStringAsFixed(2)} pp',
                      deltaPp >= 0 ? CinemaColors.mintGlow : CinemaColors.amber,
                    ),
                  ],
                ],
              ),
              CinemaSegmentedTabs(
                selected: _instSegment,
                items: [
                  (id: 'all', icon: Icons.public_rounded, label: context.tr('全市场', 'All US')),
                  (id: 'sp500', icon: Icons.show_chart_rounded, label: context.tr('标普 500', 'S&P 500')),
                  (id: 'nasdaq100Proxy', icon: Icons.memory_rounded, label: context.tr('纳指 100', 'NDX 100')),
                  (id: 'smallCap', icon: Icons.grain_rounded, label: context.tr('小盘股', 'Small Cap')),
                ],
                onSelected: (seg) {
                  setState(() => _instSegment = seg);
                  unawaited(_load13fData());
                },
              ),
            ],
          ),
          const SizedBox(height: 12),
          LayoutBuilder(
            builder: (_, c) {
              final chart = SizedBox(
                height: 148,
                child: histPts.length >= 2
                    ? CustomPaint(
                        painter: _CinemaMarketPulsePainter(points: histPts),
                        size: Size.infinite,
                      )
                    : Center(
                        child: Text(
                          context.tr('正在生成市场曲线…', 'Building market curve…'),
                          style: const TextStyle(
                            color: CinemaColors.muted,
                            fontSize: 12,
                          ),
                        ),
                      ),
              );
              final statsGrid = Column(
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: CinemaKpiPill(
                          label: context.tr('机构持股市值', 'Inst. Equity Book'),
                          value: _usdM(overview['institutionalValueM']),
                          accent: CinemaColors.text,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: CinemaKpiPill(
                          label: context.tr('本季净增减', 'QoQ Net Change'),
                          value: _usdM(overview['netChangeValueM']),
                          accent: netChgM >= 0
                              ? CinemaColors.mintGlow
                              : CinemaColors.amber,
                        ),
                      ),
                    ],
                  ),
                ],
              );
              if (c.maxWidth >= 820) {
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Expanded(flex: 60, child: chart),
                    const SizedBox(width: 14),
                    Expanded(flex: 40, child: statsGrid),
                  ],
                );
              }
              return Column(
                children: [chart, const SizedBox(height: 10), statsGrid],
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _buildActiveManagerPulse(Map<String, dynamic> data, bool compact) {
    final analysis = asMap(data['activeAnalysis']);
    final summary = asMap(analysis['summary']);
    final sectors = asList(analysis['sectorRotation']);

    return CinemaGlassCard(
      padding: EdgeInsets.all(compact ? 12 : 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Icon(
                Icons.bolt_rounded,
                color: CinemaColors.mintGlow,
                size: 18,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  context.tr(
                    '主动管理基金透视（已剔除指数/银行/托管机构）',
                    'Active Managers Only (Excludes Index, Banks & Custodians)',
                  ),
                  style: const TextStyle(
                    color: CinemaColors.text,
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          LayoutBuilder(
            builder: (_, c) {
              final cols = c.maxWidth < 540 ? 2 : 4;
              final w = (c.maxWidth - (cols - 1) * 8) / cols;
              final cards = [
                CinemaKpiPill(
                  label: context.tr('纳入主动基金', 'Active Managers'),
                  value: formatCinemaInt(
                    nullableNumber(summary['activeManagers']),
                  ),
                  accent: CinemaColors.mintGlow,
                ),
                CinemaKpiPill(
                  label: context.tr('主动组合总市值', 'Active Equity Book'),
                  value: _usdM(summary['activeBookValueM']),
                  accent: CinemaColors.text,
                ),
                CinemaKpiPill(
                  label: context.tr('换手率中位数', 'Median Turnover'),
                  value: nullableNumber(summary['medianTurnoverProxy']) != null
                      ? '${(nullableNumber(summary['medianTurnoverProxy'])! * 100).toStringAsFixed(1)}%'
                      : '—',
                  accent: CinemaColors.sky,
                ),
                CinemaKpiPill(
                  label: context.tr('前十大集中度', 'Median Top-10'),
                  value: nullableNumber(summary['medianTop10Weight']) != null
                      ? '${(nullableNumber(summary['medianTop10Weight'])! * 100).toStringAsFixed(1)}%'
                      : '—',
                  accent: CinemaColors.amber,
                ),
              ];
              return Wrap(
                spacing: 8,
                runSpacing: 8,
                children: cards
                    .map((k) => SizedBox(width: w, child: k))
                    .toList(),
              );
            },
          ),
          if (sectors.isNotEmpty) ...[
            const SizedBox(height: 12),
            Text(
              context.tr('主动基金行业权重与本季轮动', 'Active Sector Weights & QoQ Rotation'),
              style: const TextStyle(
                color: CinemaColors.muted,
                fontSize: 11.5,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: sectors.take(8).map((sec) {
                final name = text(sec['sector'], text(sec['name']));
                final wPct = (nullableNumber(sec['currentWeight']) ?? 0) * 100;
                final deltaPp =
                    (nullableNumber(sec['weightChangePp']) ??
                        ((nullableNumber(sec['weightChange']) ?? 0) * 100));
                final pos = deltaPp >= 0;
                return Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: CinemaColors.surface2,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: CinemaColors.border),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        name,
                        style: const TextStyle(
                          color: CinemaColors.text,
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(width: 6),
                      Text(
                        '${wPct.toStringAsFixed(1)}%',
                        style: const TextStyle(
                          color: CinemaColors.muted,
                          fontSize: 11,
                          fontFeatures: [FontFeature.tabularFigures()],
                        ),
                      ),
                      const SizedBox(width: 5),
                      Text(
                        '${pos ? '+' : ''}${deltaPp.toStringAsFixed(2)}pp',
                        style: TextStyle(
                          color: pos ? CinemaColors.mintGlow : CinemaColors.amber,
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ],
                  ),
                );
              }).toList(),
            ),
          ],
        ],
      ),
    );
  }

  Widget _build13fRankedList(
    List<Map<String, dynamic>> rows,
    bool compact,
    Palette palette,
    bool scrollable,
  ) {
    final visible = rows.take(45).toList();
    Widget rowTile(Map<String, dynamic> row) {
      final sym = text(row['ticker']);
      final selected = sym == _instSelectedTicker;
      final netVal = nullableNumber(row['netChangeValueM']) ?? 0;
      final ownPct = nullableNumber(row['institutionalOwnershipPct']);
      final holders = nullableNumber(row['holders']);
      final deltaColor = (_instAction == 'reduced' || _instAction == 'exited')
          ? CinemaColors.amber
          : (netVal >= 0 ? CinemaColors.mintGlow : CinemaColors.amber);

      return InkWell(
        key: ValueKey('smart-13f-stock-$sym'),
        onTap: () {
          setState(() => _instSelectedTicker = sym);
          unawaited(
            _load13fTickerDetail(sym, _instScopeForMode(), _instQuarter),
          );
        },
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
          decoration: BoxDecoration(
            color: selected
                ? CinemaColors.mintGlow.withValues(alpha: 0.08)
                : Colors.transparent,
            border: const Border(
              bottom: BorderSide(color: CinemaColors.border),
            ),
          ),
          child: Row(
            children: [
              StockLogo(ticker: sym, palette: palette, size: 28),
              const SizedBox(width: 9),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      sym,
                      style: const TextStyle(
                        color: CinemaColors.text,
                        fontSize: 13,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    Text(
                      text(row['name'], sym),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: CinemaColors.muted,
                        fontSize: 10.5,
                      ),
                    ),
                  ],
                ),
              ),
              SizedBox(
                width: 78,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      _usdM(row['netChangeValueM']),
                      textAlign: TextAlign.right,
                      style: TextStyle(
                        color: deltaColor,
                        fontSize: 12,
                        fontWeight: FontWeight.w800,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                    if (compact && ownPct != null)
                      Text(
                        '${_mode == 'inst_active' ? context.tr('主动', 'Act') : context.tr('机构', 'All')} ${ownPct.toStringAsFixed(1)}%',
                        textAlign: TextAlign.right,
                        style: const TextStyle(
                          color: CinemaColors.faint,
                          fontSize: 10,
                          fontFeatures: [FontFeature.tabularFigures()],
                        ),
                      ),
                  ],
                ),
              ),
              if (!compact) ...[
                SizedBox(
                  width: 62,
                  child: Text(
                    formatCinemaInt(holders),
                    textAlign: TextAlign.right,
                    style: const TextStyle(
                      color: CinemaColors.text,
                      fontSize: 11.5,
                      fontFeatures: [FontFeature.tabularFigures()],
                    ),
                  ),
                ),
                SizedBox(
                  width: 62,
                  child: Text(
                    ownPct != null ? '${ownPct.toStringAsFixed(1)}%' : '—',
                    textAlign: TextAlign.right,
                    style: const TextStyle(
                      color: CinemaColors.muted,
                      fontSize: 11.5,
                      fontFeatures: [FontFeature.tabularFigures()],
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      );
    }

    return CinemaGlassCard(
      padding: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
            decoration: const BoxDecoration(
              color: CinemaColors.surface2,
              border: Border(bottom: BorderSide(color: CinemaColors.border)),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    context.tr('标的公司', 'Company'),
                    style: const TextStyle(
                      color: CinemaColors.muted,
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                SizedBox(
                  width: 78,
                  child: Text(
                    context.tr('净变动额', 'Net Δ'),
                    textAlign: TextAlign.right,
                    style: const TextStyle(
                      color: CinemaColors.muted,
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                if (!compact) ...[
                  SizedBox(
                    width: 62,
                    child: Text(
                      context.tr('机构数', 'Filers'),
                      textAlign: TextAlign.right,
                      style: const TextStyle(
                        color: CinemaColors.muted,
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  SizedBox(
                    width: 62,
                    child: Text(
                      _mode == 'inst_active'
                          ? context.tr('主动占比', 'Active %')
                          : context.tr('全量持股', 'All Held %'),
                      textAlign: TextAlign.right,
                      style: const TextStyle(
                        color: CinemaColors.muted,
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
          if (visible.isEmpty)
            Padding(
              padding: const EdgeInsets.all(24),
              child: Text(
                context.tr('暂无匹配股票。', 'No matching stocks.'),
                style: const TextStyle(color: CinemaColors.muted, fontSize: 12),
              ),
            )
          else if (scrollable)
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 560),
              child: ListView.builder(
                shrinkWrap: true,
                itemCount: visible.length,
                itemBuilder: (_, idx) => rowTile(visible[idx]),
              ),
            )
          else
            for (final r in visible.take(15)) rowTile(r),
        ],
      ),
    );
  }

  Widget _build13fDetailPanel(List<Map<String, dynamic>> rows, Palette palette) {
    final row = rows
        .where((r) => r['ticker'] == _instSelectedTicker)
        .firstOrNull;
    if (row == null) {
      return CinemaGlassCard(
        child: Text(
          context.tr('点击左侧任意股票，查看机构持股趋势与动态财报。', 'Select any stock on the left to inspect 13F holders & financials.'),
          style: const TextStyle(color: CinemaColors.muted, fontSize: 12.5),
        ),
      );
    }
    final sym = text(row['ticker']);
    final cacheKey = '${_instScopeForMode()}|$_instQuarter|$sym';
    final detail = _instDetailCache[cacheKey] ?? const <String, dynamic>{};
    final history = asList(detail['history']);
    final holders = asList(detail[_instAction]);

    return CinemaGlassCard(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              StockLogo(ticker: sym, palette: palette, size: 36),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      sym,
                      style: const TextStyle(
                        color: CinemaColors.text,
                        fontSize: 18,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                    Text(
                      text(row['name'], sym),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: CinemaColors.muted,
                        fontSize: 11.5,
                      ),
                    ),
                  ],
                ),
              ),
              FilledButton.icon(
                key: ValueKey('smart-13f-open-fin-$sym'),
                style: FilledButton.styleFrom(
                  backgroundColor: CinemaColors.mintGlow,
                  foregroundColor: const Color(0xFF04120D),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 11,
                    vertical: 8,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8),
                  ),
                ),
                onPressed: () => _openStock(sym),
                icon: const Icon(Icons.bar_chart_rounded, size: 15),
                label: Text(
                  context.tr('动态财报', 'Financials'),
                  style: const TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              _pillTag(
                '${context.tr('新建', 'New')} ${formatCinemaInt(nullableNumber(row['newPositions']))}',
                CinemaColors.mintGlow,
              ),
              _pillTag(
                '${context.tr('加仓', 'Add')} ${formatCinemaInt(nullableNumber(row['increases']))}',
                CinemaColors.sky,
              ),
              _pillTag(
                '${context.tr('减仓', 'Trim')} ${formatCinemaInt(nullableNumber(row['reductions']))}',
                CinemaColors.amber,
              ),
              _pillTag(
                '${context.tr('清仓', 'Exit')} ${formatCinemaInt(nullableNumber(row['exits']))}',
                CinemaColors.coral,
              ),
            ],
          ),
          const SizedBox(height: 12),
          if (_instDetailLoading && detail.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 28),
              child: Center(
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: CinemaColors.mintGlow,
                ),
              ),
            )
          else ...[
            if (history.length >= 2) ...[
              Builder(
                builder: (_) {
                  final isActiveScope = _mode == 'inst_active';
                  final latestOwn =
                      nullableNumber(row['institutionalOwnershipPct']) ??
                      nullableNumber(history.last['institutionalOwnershipPct']);
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Wrap(
                        spacing: 8,
                        runSpacing: 6,
                        alignment: WrapAlignment.spaceBetween,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                isActiveScope
                                    ? context.tr(
                                        '主动机构持股占比 (%)',
                                        'Active Managers Ownership (%)',
                                      )
                                    : context.tr(
                                        '全市场 13F 持股占比 (%)',
                                        'All 13F Institutional Ownership (%)',
                                      ),
                                style: const TextStyle(
                                  color: CinemaColors.text,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                              if (latestOwn != null) ...[
                                const SizedBox(width: 7),
                                _pillTag(
                                  '${latestOwn.toStringAsFixed(1)}%',
                                  isActiveScope
                                      ? CinemaColors.sky
                                      : CinemaColors.mintGlow,
                                ),
                              ],
                            ],
                          ),
                          InkWell(
                            key: ValueKey('smart-13f-scope-switch-$sym'),
                            borderRadius: BorderRadius.circular(999),
                            onTap: () {
                              setState(() {
                                _mode = isActiveScope
                                    ? 'inst_all'
                                    : 'inst_active';
                              });
                              unawaited(_load13fData());
                            },
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 9,
                                vertical: 3.5,
                              ),
                              decoration: BoxDecoration(
                                color: Colors.white.withValues(alpha: 0.06),
                                borderRadius: BorderRadius.circular(999),
                                border: Border.all(
                                  color: Colors.white.withValues(alpha: 0.14),
                                ),
                              ),
                              child: Text(
                                isActiveScope
                                    ? context.tr(
                                        '看全市场 13F (含被动) →',
                                        'Switch to All 13F →',
                                      )
                                    : context.tr(
                                        '看纯主动基金口径 →',
                                        'Switch to Active Only →',
                                      ),
                                style: const TextStyle(
                                  color: CinemaColors.sky,
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(
                        isActiveScope
                            ? context.tr(
                                '仅统计纯主动管理基金占总股本比例（已剔除 Vanguard / BlackRock / State Street 等被动指数巨头）。',
                                'Tracks active-only funds as % of total shares (excludes passive giants like Vanguard, BlackRock & State Street).',
                              )
                            : context.tr(
                                '覆盖全美 SEC 13F 机构（含被动 ETF 与主动基金）合计占总股本比例。',
                                'Covers all SEC 13F filers (passive indexers + active funds) as % of total shares.',
                              ),
                        style: const TextStyle(
                          color: CinemaColors.faint,
                          fontSize: 10.5,
                          height: 1.35,
                        ),
                      ),
                    ],
                  );
                },
              ),
              const SizedBox(height: 8),
              SizedBox(
                height: 132,
                child: CustomPaint(
                  painter: _CinemaOwnershipTrendPainter(history: history),
                  size: Size.infinite,
                ),
              ),
              const SizedBox(height: 12),
            ],
            Row(
              children: [
                Text(
                  context.tr('代表机构变动明细', 'Top Reporting Institutions'),
                  style: const TextStyle(
                    color: CinemaColors.text,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const Spacer(),
                TextButton(
                  style: TextButton.styleFrom(
                    foregroundColor: CinemaColors.mintGlow,
                    padding: EdgeInsets.zero,
                    minimumSize: const Size(0, 24),
                  ),
                  onPressed: () => _openInlineAlert(label: sym, ticker: sym),
                  child: Text(
                    context.tr('+ 13F 提醒', '+ Watch Alert'),
                    style: const TextStyle(fontSize: 11.5),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            if (holders.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 10),
                child: Text(
                  context.tr('该动作分类下暂无明细机构行。', 'No bounded holder rows in this filter.'),
                  style: const TextStyle(
                    color: CinemaColors.muted,
                    fontSize: 11.5,
                  ),
                ),
              )
            else
              for (final h in holders.take(8))
                Container(
                  padding: const EdgeInsets.symmetric(vertical: 7),
                  decoration: const BoxDecoration(
                    border: Border(
                      bottom: BorderSide(color: CinemaColors.border),
                    ),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          _cleanInstName(text(h['name'])),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: CinemaColors.text,
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        _usdM(
                          _instAction == 'exited'
                              ? h['previousValueM']
                              : (h['currentValueM'] ?? h['activityValueM']),
                        ),
                        style: TextStyle(
                          color:
                              (_instAction == 'reduced' ||
                                  _instAction == 'exited')
                              ? CinemaColors.amber
                              : CinemaColors.mintGlow,
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          fontFeatures: const [FontFeature.tabularFigures()],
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

  Widget _pillTag(String textStr, Color tint) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3.5),
    decoration: BoxDecoration(
      color: tint.withValues(alpha: 0.12),
      borderRadius: BorderRadius.circular(6),
      border: Border.all(color: tint.withValues(alpha: 0.32)),
    ),
    child: Text(
      textStr,
      style: TextStyle(
        color: tint,
        fontSize: 11,
        fontWeight: FontWeight.w700,
        fontFeatures: const [FontFeature.tabularFigures()],
      ),
    ),
  );
}

class _CinemaGuruNavCurvePainter extends CustomPainter {
  _CinemaGuruNavCurvePainter({
    required this.curve,
    required this.activeIndex,
  });

  final List<Map<String, dynamic>> curve;
  final int activeIndex;

  @override
  void paint(Canvas canvas, Size size) {
    if (curve.length < 2) return;
    const leftPad = 50.0;
    const rightPad = 14.0;
    const topPad = 10.0;
    const bottomPad = 24.0;
    final plotW = math.max(1.0, size.width - leftPad - rightPad);
    final plotH = math.max(1.0, size.height - topPad - bottomPad);

    var minPct = double.infinity;
    var maxPct = -double.infinity;
    for (final pt in curve) {
      final vp = ((nullableNumber(pt['v']) ?? 1.0) - 1.0) * 100.0;
      final bp = ((nullableNumber(pt['b']) ?? 1.0) - 1.0) * 100.0;
      minPct = math.min(minPct, math.min(vp, bp));
      maxPct = math.max(maxPct, math.max(vp, bp));
    }
    if (!minPct.isFinite || !maxPct.isFinite) return;
    final padSpan = math.max(6.0, (maxPct - minPct) * 0.08);
    final scale = computeCinemaNiceScale(
      minPct - padSpan,
      maxPct + padSpan,
      targetTicks: 4,
    );
    final span = math.max(1e-6, scale.max - scale.min);
    double xAt(int i) => leftPad + (i / (curve.length - 1)) * plotW;
    double yAtPct(double pct) =>
        topPad + plotH * (1.0 - (pct - scale.min) / span);

    // Subtle horizontal grid + Y-axis labels
    for (final tick in scale.ticks) {
      final y = yAtPct(tick);
      final isZero = tick.abs() < 1e-6;
      canvas.drawLine(
        Offset(leftPad, y),
        Offset(leftPad + plotW, y),
        Paint()
          ..color = isZero
              ? Colors.white.withValues(alpha: 0.16)
              : Colors.white.withValues(alpha: 0.06)
          ..strokeWidth = isZero ? 1.0 : 0.8,
      );
      final lbl = '${tick > 0 ? '+' : ''}${tick.toStringAsFixed(0)}%';
      final tp = TextPainter(
        text: TextSpan(
          text: lbl,
          style: TextStyle(
            color: isZero ? CinemaColors.muted : CinemaColors.faint,
            fontSize: 10,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout(maxWidth: leftPad - 6);
      tp.paint(canvas, Offset(leftPad - tp.width - 6, y - tp.height / 2));
    }

    final guruOffsets = <Offset>[];
    final benchOffsets = <Offset>[];
    for (var i = 0; i < curve.length; i++) {
      final x = xAt(i);
      final vp = ((nullableNumber(curve[i]['v']) ?? 1.0) - 1.0) * 100.0;
      final bp = ((nullableNumber(curve[i]['b']) ?? 1.0) - 1.0) * 100.0;
      guruOffsets.add(Offset(x, yAtPct(vp)));
      benchOffsets.add(Offset(x, yAtPct(bp)));
    }

    // Benchmark SPY clean dashed-feel sky reference curve
    final benchPath = Path()..moveTo(benchOffsets.first.dx, benchOffsets.first.dy);
    for (var i = 1; i < benchOffsets.length; i++) {
      benchPath.lineTo(benchOffsets[i].dx, benchOffsets[i].dy);
    }
    canvas.drawPath(
      benchPath,
      Paint()
        ..color = CinemaColors.sky.withValues(alpha: 0.72)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );

    // Guru simulated NAV luminous mint glow curve + vertical gradient fill
    paintCinemaGlowSeries(
      canvas,
      guruOffsets,
      CinemaColors.mintGlow,
      strokeWidth: 2.4,
      fillBottomY: topPad + plotH,
      fillTopAlpha: 0.20,
      terminalDot: activeIndex == curve.length - 1,
    );

    // Interactive crosshair + active dots
    final idx = activeIndex.clamp(0, curve.length - 1);
    final ax = xAt(idx);
    final ayG = guruOffsets[idx].dy;
    final ayB = benchOffsets[idx].dy;
    canvas.drawLine(
      Offset(ax, topPad),
      Offset(ax, topPad + plotH),
      Paint()
        ..color = Colors.white.withValues(alpha: 0.18)
        ..strokeWidth = 1.0,
    );
    canvas.drawCircle(
      Offset(ax, ayB),
      3.5,
      Paint()..color = CinemaColors.sky,
    );
    canvas.drawCircle(
      Offset(ax, ayG),
      8.0,
      Paint()..color = CinemaColors.mintGlow.withValues(alpha: 0.22),
    );
    canvas.drawCircle(
      Offset(ax, ayG),
      4.2,
      Paint()..color = CinemaColors.mintGlow,
    );

    // X-axis date ticks (start, 1/3, 2/3, end)
    final ticks = <int>{
      0,
      curve.length ~/ 3,
      (curve.length * 2) ~/ 3,
      curve.length - 1,
    }.toList()
      ..sort();
    for (final tIdx in ticks) {
      final raw = text(curve[tIdx]['d']);
      final shortD = raw.length >= 7 ? raw.substring(0, 7) : raw;
      final tp = TextPainter(
        text: TextSpan(
          text: shortD,
          style: const TextStyle(
            color: CinemaColors.faint,
            fontSize: 10,
            fontFeatures: [FontFeature.tabularFigures()],
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      final x = (xAt(tIdx) - tp.width / 2)
          .clamp(leftPad, size.width - tp.width - 4);
      tp.paint(canvas, Offset(x, topPad + plotH + 6));
    }
  }

  @override
  bool shouldRepaint(covariant _CinemaGuruNavCurvePainter old) =>
      old.curve != curve || old.activeIndex != activeIndex;
}

class _CinemaMarketPulsePainter extends CustomPainter {
  _CinemaMarketPulsePainter({required this.points});

  final List<({String date, double pct})> points;

  @override
  void paint(Canvas canvas, Size size) {
    if (points.length < 2) return;
    const leftPad = 44.0;
    const rightPad = 14.0;
    const topPad = 10.0;
    const bottomPad = 24.0;
    final plotW = math.max(1.0, size.width - leftPad - rightPad);
    final plotH = math.max(1.0, size.height - topPad - bottomPad);

    final vals = points.map((p) => p.pct).toList();
    final minV = vals.reduce(math.min);
    final maxV = vals.reduce(math.max);
    final scale = computeCinemaNiceScale(
      math.max(0.0, minV - 2.0),
      math.min(100.0, maxV + 2.0),
      targetTicks: 4,
    );
    final span = math.max(1e-6, scale.max - scale.min);
    double yFor(double v) => topPad + plotH * (1 - (v - scale.min) / span);

    for (final tick in scale.ticks) {
      final y = yFor(tick);
      canvas.drawLine(
        Offset(leftPad, y),
        Offset(leftPad + plotW, y),
        Paint()
          ..color = Colors.white.withValues(alpha: 0.06)
          ..strokeWidth = 0.8,
      );
      final tp = TextPainter(
        text: TextSpan(
          text: '${tick.toStringAsFixed(0)}%',
          style: const TextStyle(
            color: CinemaColors.faint,
            fontSize: 10,
            fontFeatures: [FontFeature.tabularFigures()],
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, Offset(leftPad - tp.width - 6, y - tp.height / 2));
    }

    final offsets = <Offset>[];
    for (var i = 0; i < points.length; i++) {
      offsets.add(
        Offset(leftPad + (i / (points.length - 1)) * plotW, yFor(points[i].pct)),
      );
    }
    paintCinemaGlowSeries(
      canvas,
      offsets,
      CinemaColors.mintGlow,
      strokeWidth: 2.2,
      fillBottomY: topPad + plotH,
      fillTopAlpha: 0.18,
      terminalDot: true,
    );

    final labelIndices = <int>{
      0,
      points.length ~/ 3,
      (points.length * 2) ~/ 3,
      points.length - 1,
    }.toList()
      ..sort();
    for (final idx in labelIndices) {
      final q = reportQuarterLabel(points[idx].date);
      final tp = TextPainter(
        text: TextSpan(
          text: q,
          style: const TextStyle(
            color: CinemaColors.faint,
            fontSize: 10,
            fontFeatures: [FontFeature.tabularFigures()],
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      final x = (leftPad + (idx / (points.length - 1)) * plotW - tp.width / 2)
          .clamp(leftPad, size.width - tp.width - 4);
      tp.paint(canvas, Offset(x, topPad + plotH + 6));
    }
  }

  @override
  bool shouldRepaint(covariant _CinemaMarketPulsePainter old) =>
      old.points != points;
}
