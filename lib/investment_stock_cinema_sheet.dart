part of 'main.dart';

/// Native Dark-Obsidian Cinema KV v2.0 Stock Research Sheet:
/// Dynamic 3-Statement Financials (Annual & Quarterly) + Dividend Yield Channel +
/// Guru Portraits & Cleaned 13F Institutional Breakdown (All vs Active).
Future<void> showCinemaStockResearchSheet(
  BuildContext context, {
  required ApiClient api,
  String initialSymbol = '',
  ValueChanged<String>? onOpenGuru,
}) async {
  final clean = initialSymbol.trim().toUpperCase().replaceAll(
    RegExp(r'[^A-Z0-9.-]'),
    '',
  );
  fireTelemetryEvent('ticker_lookup', tab: 'smart_money', detail: clean);
  await showDialog<void>(
    context: context,
    barrierColor: Colors.black.withValues(alpha: 0.72),
    builder: (dialogCtx) => _CinemaStockResearchDialog(
      api: api,
      initialSymbol: clean,
      onOpenGuru: (guruId) {
        Navigator.of(dialogCtx).pop();
        onOpenGuru?.call(guruId);
      },
    ),
  );
}

class _CinemaStockResearchDialog extends StatefulWidget {
  const _CinemaStockResearchDialog({
    required this.api,
    required this.initialSymbol,
    this.onOpenGuru,
  });

  final ApiClient api;
  final String initialSymbol;
  final ValueChanged<String>? onOpenGuru;

  @override
  State<_CinemaStockResearchDialog> createState() =>
      _CinemaStockResearchDialogState();
}

class _CinemaStockResearchDialogState
    extends State<_CinemaStockResearchDialog> {
  static const _quickTickers = <String>[
    'NVDA',
    'AAPL',
    'MSFT',
    'GOOGL',
    'META',
    'AMZN',
    'AVGO',
    'COST',
    'JPM',
    'SCHD',
  ];

  late final TextEditingController _searchCtrl = TextEditingController(
    text: widget.initialSymbol,
  );
  final TextEditingController _alertEmailCtrl = TextEditingController();
  Timer? _suggestDebounce;

  String _symbol = '';
  String _activeTab = 'financials'; // financials | dividends | institutions
  String _statement = 'income'; // income | cashflow | balance
  String _freq = 'annual'; // annual | quarterly
  String _instScope = 'all'; // all | active
  String _instAction = 'increased'; // increased | new | reduced | exited

  List<Map<String, dynamic>> _suggestions = const [];
  Map<String, dynamic>? _snapshot;
  Map<String, dynamic>? _fundamentals;
  Map<String, dynamic>? _dividends;
  Map<String, dynamic>? _instDetailAll;
  Map<String, dynamic>? _instDetailActive;

  bool _loadingCore = false;
  bool _loadingDiv = false;
  bool _loadingInst = false;
  String? _error;

  bool _alertBoxOpen = false;
  bool _alertSending = false;
  String? _alertMsg;

  int? _hoveredFinIdx;
  int _lookupSerial = 0;

  @override
  void initState() {
    super.initState();
    final initial = widget.initialSymbol.isNotEmpty
        ? widget.initialSymbol
        : 'NVDA';
    _searchCtrl.text = initial;
    unawaited(_loadTicker(initial));
  }

  @override
  void dispose() {
    _suggestDebounce?.cancel();
    _searchCtrl.dispose();
    _alertEmailCtrl.dispose();
    super.dispose();
  }

  void _onSearchChanged(String raw) {
    _suggestDebounce?.cancel();
    final q = raw.trim();
    if (q.isEmpty) {
      if (_suggestions.isNotEmpty) setState(() => _suggestions = const []);
      return;
    }
    _suggestDebounce = Timer(const Duration(milliseconds: 200), () async {
      try {
        final res = await widget.api.getJson(
          Uri(
            path: '/api/public/companies',
            queryParameters: {'q': q, 'limit': '6'},
          ).toString(),
        );
        if (!mounted) return;
        setState(() => _suggestions = asList(res['rows']));
      } catch (_) {}
    });
  }

  Future<void> _loadTicker(String raw) async {
    final sym = raw.trim().toUpperCase().replaceAll(RegExp(r'[^A-Z0-9.-]'), '');
    if (sym.isEmpty) return;
    final serial = ++_lookupSerial;
    _searchCtrl.text = sym;
    setState(() {
      _symbol = sym;
      _suggestions = const [];
      _loadingCore = true;
      _loadingDiv = true;
      _loadingInst = true;
      _error = null;
      _snapshot = null;
      _fundamentals = null;
      _dividends = null;
      _instDetailAll = null;
      _instDetailActive = null;
      _hoveredFinIdx = null;
      _alertMsg = null;
    });
    fireTelemetryEvent('stock_financials_open', tab: 'smart_money', detail: sym);

    // Fetch snapshot + dynamic fundamentals in parallel first for instant render
    final snapFuture = widget.api
        .getJson('/api/public/ticker-snapshot/$sym')
        .catchError((_) => <String, dynamic>{});
    final fundFuture = widget.api
        .getJson('/api/public/research/$sym/fundamentals')
        .catchError((_) => <String, dynamic>{});
    final divFuture = widget.api
        .getJson('/api/public/research/$sym/dividends')
        .catchError((_) => <String, dynamic>{});
    final instAllFuture = widget.api
        .getJson('/api/public/13f-insights/$sym?scope=all')
        .catchError((_) => <String, dynamic>{});

    final core = await Future.wait([snapFuture, fundFuture]);
    if (!mounted || serial != _lookupSerial) return;
    final snap = core[0];
    final fund = core[1];
    setState(() {
      _snapshot = snap.isNotEmpty ? snap : null;
      _fundamentals = fund.isNotEmpty && fund['ok'] != false ? fund : null;
      _loadingCore = false;
      if (_snapshot == null && _fundamentals == null) {
        _error = context.tr(
          '暂未收录 $sym 的美股财务数据，请尝试输入 NVDA / AAPL / MSFT 等美股代码。',
          'No US equity facts found for $sym. Try NVDA, AAPL, MSFT, or COST.',
        );
      }
    });

    final secondary = await Future.wait([divFuture, instAllFuture]);
    if (!mounted || serial != _lookupSerial) return;
    setState(() {
      _dividends = secondary[0].isNotEmpty && secondary[0]['ok'] != false
          ? secondary[0]
          : null;
      _instDetailAll = secondary[1].isNotEmpty && secondary[1]['ok'] != false
          ? secondary[1]
          : null;
      _loadingDiv = false;
      _loadingInst = false;
    });
  }

  Future<void> _ensureActiveInstLoaded() async {
    if (_instDetailActive != null || _symbol.isEmpty) return;
    setState(() => _loadingInst = true);
    try {
      final res = await widget.api.getJson(
        '/api/public/13f-insights/$_symbol?scope=active',
      );
      if (!mounted) return;
      setState(() {
        _instDetailActive = res.isNotEmpty && res['ok'] != false ? res : null;
        _loadingInst = false;
      });
    } catch (_) {
      if (mounted) setState(() => _loadingInst = false);
    }
  }

  Future<void> _subscribeTickerAlert() async {
    final email = _alertEmailCtrl.text.trim();
    if (!email.contains('@') || !email.contains('.')) {
      setState(() {
        _alertMsg = context.tr('请输入有效邮箱地址', 'Please enter a valid email');
      });
      return;
    }
    setState(() {
      _alertSending = true;
      _alertMsg = null;
    });
    try {
      final res = await http
          .post(
            apiUri('/api/public/digest-subscribe'),
            headers: const {'content-type': 'application/json'},
            body: jsonEncode({
              'email': email,
              'locale': appLanguageCode(context.language),
              'source': 'stock_sheet_13f_alert',
              'watchedTickers': [_symbol],
            }),
          )
          .timeout(const Duration(seconds: 6));
      if (!mounted) return;
      if (res.statusCode >= 200 && res.statusCode < 300) {
        fireTelemetryEvent('digest_subscribed', tab: 'smart_money', detail: _symbol);
        setState(() {
          _alertSending = false;
          _alertMsg = context.tr(
            '已订阅 $_symbol 季度 13F 机构变动与周五简报！',
            'Subscribed to $_symbol 13F alerts & Friday Digest.',
          );
        });
      } else {
        setState(() {
          _alertSending = false;
          _alertMsg = context.tr('订阅请求失败，请稍后重试', 'Subscription failed, try again');
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _alertSending = false;
          _alertMsg = context.tr('网络波动，请稍后重试', 'Network error, please retry');
        });
      }
    }
  }

  String _cleanInstNameLocal(String raw) {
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
    return s.length > 42 ? '${s.substring(0, 40)}…' : s;
  }

  @override
  Widget build(BuildContext context) {
    final screen = MediaQuery.sizeOf(context);
    final compact = screen.width < 680;
    final palette = Palette(false);

    return Dialog(
      backgroundColor: CinemaColors.bgDeep,
      insetPadding: EdgeInsets.symmetric(
        horizontal: compact ? 8 : 28,
        vertical: compact ? 10 : 20,
      ),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: const BorderSide(color: CinemaColors.borderBright, width: 1),
      ),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: 1020,
          maxHeight: math.min(screen.height - 24, 840),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _buildTopSearchHeader(compact),
            if (_suggestions.isNotEmpty) _buildSuggestionsBar(),
            Expanded(
              child: _loadingCore
                  ? Center(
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
                              '正在加载 $_symbol 动态财报、股息与 13F 机构持仓…',
                              'Loading $_symbol dynamic financials, dividends & 13F filings…',
                            ),
                            style: const TextStyle(
                              color: CinemaColors.muted,
                              fontSize: 12.5,
                            ),
                          ),
                        ],
                      ),
                    )
                  : _error != null
                  ? Center(
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Text(
                          _error!,
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            color: CinemaColors.coral,
                            fontSize: 13.5,
                          ),
                        ),
                      ),
                    )
                  : SingleChildScrollView(
                      padding: EdgeInsets.fromLTRB(
                        compact ? 12 : 20,
                        12,
                        compact ? 12 : 20,
                        20,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          _buildCompanyHero(compact, palette),
                          if (_alertBoxOpen) ...[
                            const SizedBox(height: 10),
                            _buildInlineAlertSubscribeBox(compact),
                          ],
                          const SizedBox(height: 14),
                          _buildKpiStrip(compact),
                          const SizedBox(height: 16),
                          CinemaSegmentedTabs(
                            selected: _activeTab,
                            items: [
                              (
                                id: 'financials',
                                icon: Icons.bar_chart_rounded,
                                label: context.tr('动态财报', 'Dynamic Financials'),
                              ),
                              (
                                id: 'dividends',
                                icon: Icons.payments_outlined,
                                label: context.tr('股息与回购', 'Dividends & Yield'),
                              ),
                              (
                                id: 'institutions',
                                icon: Icons.groups_outlined,
                                label: context.tr('13F 机构与大师', '13F & Gurus'),
                              ),
                            ],
                            onSelected: (tab) {
                              setState(() => _activeTab = tab);
                              if (tab == 'institutions' && _instScope == 'active') {
                                unawaited(_ensureActiveInstLoaded());
                              }
                            },
                          ),
                          const SizedBox(height: 14),
                          if (_activeTab == 'financials')
                            _buildDynamicFinancialsSection(compact)
                          else if (_activeTab == 'dividends')
                            _buildDividendsSection(compact)
                          else
                            _buildInstitutionsSection(compact, palette),
                        ],
                      ),
                    ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildTopSearchHeader(bool compact) {
    return Container(
      padding: EdgeInsets.fromLTRB(
        compact ? 12 : 20,
        12,
        compact ? 8 : 14,
        10,
      ),
      decoration: const BoxDecoration(
        color: CinemaColors.surface1,
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
        border: Border(bottom: BorderSide(color: CinemaColors.border)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: SizedBox(
                  height: 38,
                  child: TextField(
                    key: const ValueKey('ticker-snapshot-input'),
                    controller: _searchCtrl,
                    onChanged: _onSearchChanged,
                    onSubmitted: _loadTicker,
                    style: const TextStyle(
                      color: CinemaColors.text,
                      fontSize: 13.5,
                      fontWeight: FontWeight.w700,
                    ),
                    decoration: InputDecoration(
                      isDense: true,
                      filled: true,
                      fillColor: CinemaColors.surface2,
                      prefixIcon: const Icon(
                        Icons.search_rounded,
                        size: 17,
                        color: CinemaColors.mintGlow,
                      ),
                      hintText: context.tr(
                        '搜索任意美股代码或公司名（如 NVDA / AAPL / COST）',
                        'Search any US ticker or company (NVDA / AAPL / COST)',
                      ),
                      hintStyle: const TextStyle(
                        color: CinemaColors.faint,
                        fontSize: 12.5,
                      ),
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 9,
                      ),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(10),
                        borderSide: const BorderSide(color: CinemaColors.border),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(10),
                        borderSide: const BorderSide(color: CinemaColors.border),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(10),
                        borderSide: const BorderSide(
                          color: CinemaColors.mintGlow,
                          width: 1.2,
                        ),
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
                  minimumSize: const Size(56, 38),
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(9),
                  ),
                ),
                onPressed: () => unawaited(_loadTicker(_searchCtrl.text)),
                child: Text(
                  context.tr('查询', 'Go'),
                  style: const TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 12.5,
                  ),
                ),
              ),
              const SizedBox(width: 4),
              IconButton(
                onPressed: () => Navigator.of(context).pop(),
                icon: const Icon(
                  Icons.close_rounded,
                  color: CinemaColors.muted,
                  size: 20,
                ),
                tooltip: context.tr('关闭', 'Close'),
              ),
            ],
          ),
          const SizedBox(height: 8),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: _quickTickers.map((sym) {
                final active = sym == _symbol;
                return Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(7),
                    onTap: () => unawaited(_loadTicker(sym)),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 9,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: active
                            ? CinemaColors.mintGlow.withValues(alpha: 0.16)
                            : CinemaColors.glassSubtle,
                        borderRadius: BorderRadius.circular(7),
                        border: Border.all(
                          color: active
                              ? CinemaColors.mintGlow.withValues(alpha: 0.5)
                              : CinemaColors.border,
                        ),
                      ),
                      child: Text(
                        sym,
                        style: TextStyle(
                          color: active
                              ? CinemaColors.mintGlow
                              : CinemaColors.muted,
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ),
                  ),
                );
              }).toList(),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSuggestionsBar() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      decoration: const BoxDecoration(
        color: CinemaColors.surface2,
        border: Border(bottom: BorderSide(color: CinemaColors.border)),
      ),
      child: Wrap(
        spacing: 8,
        runSpacing: 6,
        children: _suggestions.take(6).map((item) {
          final sym = text(item['ticker']);
          final name = text(item['name']);
          return InkWell(
            borderRadius: BorderRadius.circular(7),
            onTap: () => unawaited(_loadTicker(sym)),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              decoration: BoxDecoration(
                color: CinemaColors.surface1,
                borderRadius: BorderRadius.circular(7),
                border: Border.all(color: CinemaColors.border),
              ),
              child: Text(
                '$sym · ${name.length > 22 ? '${name.substring(0, 20)}…' : name}',
                style: const TextStyle(
                  color: CinemaColors.text,
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          );
        }).toList(),
      ),
    );
  }

  Future<void> _copyStockForClaude() async {
    final comp = asMap(_fundamentals?['company']);
    final snap = _snapshot ?? const <String, dynamic>{};
    final metrics = asMap(comp['metrics']);
    final name = text(comp['name'], text(snap['name'], _symbol));
    final sector = text(comp['sector'], text(snap['sector']));
    final price =
        nullableNumber(asMap(_fundamentals?['price'])['value']) ??
        nullableNumber(snap['price']);
    final annual = asList(_fundamentals?['annual']);
    final divSum = asMap(_dividends?['summary']);
    final instRow = asMap(_instDetailAll?['row']);

    String fmtB(dynamic v) {
      final n = nullableNumber(v);
      if (n == null) return 'N/A';
      if (n.abs() >= 1e9) return '\$${(n / 1e9).toStringAsFixed(2)}B';
      if (n.abs() >= 1e6) return '\$${(n / 1e6).toStringAsFixed(1)}M';
      return '\$${n.toStringAsFixed(0)}';
    }

    String fmtPct(dynamic v) {
      final n = nullableNumber(v);
      return n == null ? 'N/A' : '${(n * 100).toStringAsFixed(1)}%';
    }

    final buf = StringBuffer()
      ..writeln('# $_symbol ($name) — ThesisForge Live PIT Financial Snapshot')
      ..writeln('- Source: https://www.thesisforge.tech/?symbol=$_symbol')
      ..writeln('- Remote MCP Server: https://www.thesisforge.tech/mcp')
      ..writeln(
        '- Sector: ${sector.isEmpty ? "US Equity" : sector} | Price: ${price != null ? "\$${price.toStringAsFixed(2)}" : "N/A"}',
      )
      ..writeln(
        '- TTM Revenue: ${fmtB(metrics['ttmRevenue'])} (YoY ${fmtPct(metrics['revenueGrowth'])}) | Gross Margin: ${fmtPct(metrics['grossMargin'])} | Operating Margin: ${fmtPct(metrics['operatingMargin'])} | FCF Margin: ${fmtPct(metrics['fcfMargin'])} | Pre-Tax ROIC: ${fmtPct(metrics['preTaxCapitalReturn'])}',
      );
    if (divSum.isNotEmpty && divSum['currentYieldPct'] != null) {
      buf.writeln(
        '- Dividend Yield: ${number(divSum['currentYieldPct']).toStringAsFixed(2)}% | 5Y Avg: ${divSum['fiveYearAvgYieldPct'] != null ? "${number(divSum['fiveYearAvgYieldPct']).toStringAsFixed(2)}%" : "N/A"} | 5Y CAGR: ${divSum['cagr5yPct'] != null ? "${number(divSum['cagr5yPct']).toStringAsFixed(1)}%" : "N/A"}',
      );
    }
    if (instRow.isNotEmpty) {
      buf.writeln(
        '- SEC 13F Institutional Ownership: ${instRow['institutionalOwnershipPct'] ?? "N/A"}% across ${instRow['holders'] ?? "N/A"} filers (+${instRow['newPositions'] ?? 0} new / +${instRow['increases'] ?? 0} added / -${instRow['reductions'] ?? 0} trimmed)',
      );
    }
    if (annual.isNotEmpty) {
      buf.writeln('\n## Recent Annual Statements (USD)');
      for (final row in annual.take(6)) {
        final r = asMap(row);
        buf.writeln(
          '- ${text(r['reportperiod'])}: Rev ${fmtB(r['revenue'])}, GP ${fmtB(r['gp'])}, OpInc ${fmtB(r['opinc'])}, NetInc ${fmtB(r['netinccmn'])}, FCF ${fmtB(r['fcf'])}',
        );
      }
    }
    buf.writeln(
      context.tr(
        '\n请基于以上真实财报与 13F 数据做买方视角硬核拆解：1) 自由现金流质量与 SBC 稀释风险；2) 护城河与利润率拐点；3) 列出 3 个未来两个季度最关键的证伪监控指标。',
        '\nPlease provide a crisp buy-side institutional teardown using these live PIT financials and 13F flows: 1) FCF conversion & SBC dilution risk, 2) margin durability, and 3) top 3 falsifiable KPIs to monitor over the next 2 quarters.',
      ),
    );

    await Clipboard.setData(ClipboardData(text: buf.toString()));
    fireTelemetryEvent('copy_for_claude', tab: 'smart_money', detail: _symbol);
    if (!mounted) return;
    ScaffoldMessenger.maybeOf(context)?.showSnackBar(
      SnackBar(
        duration: const Duration(seconds: 2),
        content: Text(
          context.tr(
            '已复制 $_symbol 实盘财报与提示词，直接粘贴给 Claude / ChatGPT！',
            'Copied $_symbol live financials & prompt for Claude / ChatGPT!',
          ),
        ),
      ),
    );
  }

  Future<void> _copyStockShareLink() async {
    final url = 'https://www.thesisforge.tech/?symbol=$_symbol';
    await Clipboard.setData(ClipboardData(text: url));
    fireTelemetryEvent('share_link_copied', tab: 'smart_money', detail: _symbol);
    if (!mounted) return;
    ScaffoldMessenger.maybeOf(context)?.showSnackBar(
      SnackBar(
        duration: const Duration(seconds: 2),
        content: Text(
          context.tr('已复制 $_symbol 深度研究直达链接', 'Copied $_symbol direct link'),
        ),
      ),
    );
  }

  Widget _buildCompanyHero(bool compact, Palette palette) {
    final comp = asMap(_fundamentals?['company']);
    final snap = _snapshot ?? const <String, dynamic>{};
    final name = text(comp['name'], text(snap['name'], _symbol));
    final sector = text(comp['sector'], text(snap['sector']));
    final price =
        nullableNumber(asMap(_fundamentals?['price'])['value']) ??
        nullableNumber(snap['price']);
    final mcapB = nullableNumber(asMap(snap['fundamentals'])['marketCapB']);

    final identityRow = Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        StockLogo(ticker: _symbol, palette: palette, size: compact ? 38 : 44),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                spacing: 8,
                runSpacing: 4,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(
                    _symbol,
                    style: TextStyle(
                      color: CinemaColors.text,
                      fontSize: compact ? 20 : 23,
                      fontWeight: FontWeight.w900,
                      letterSpacing: -0.4,
                    ),
                  ),
                  if (price != null)
                    Text(
                      '\$${price.toStringAsFixed(2)}',
                      style: const TextStyle(
                        color: CinemaColors.mintGlow,
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                        fontFeatures: [FontFeature.tabularFigures()],
                      ),
                    ),
                  if (mcapB != null)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: CinemaColors.surface2,
                        borderRadius: BorderRadius.circular(6),
                        border: Border.all(color: CinemaColors.border),
                      ),
                      child: Text(
                        formatCinemaMarketCap(mcapB),
                        style: const TextStyle(
                          color: CinemaColors.muted,
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          fontFeatures: [FontFeature.tabularFigures()],
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 2),
              Text(
                sector.isNotEmpty ? '$name · $sector' : name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: CinemaColors.muted,
                  fontSize: 12.5,
                ),
              ),
            ],
          ),
        ),
      ],
    );

    final actionButtons = Wrap(
      spacing: 6,
      runSpacing: 6,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        FilledButton.tonalIcon(
          key: const ValueKey('stock-sheet-copy-claude-btn'),
          style: FilledButton.styleFrom(
            backgroundColor: CinemaColors.lilac.withValues(alpha: 0.16),
            foregroundColor: CinemaColors.lilac,
            padding: EdgeInsets.symmetric(
              horizontal: compact ? 10 : 11,
              vertical: 8,
            ),
            minimumSize: const Size(0, 34),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(9),
            ),
          ),
          onPressed: _copyStockForClaude,
          icon: const Icon(Icons.auto_awesome_rounded, size: 14),
          label: Text(
            compact
                ? context.tr('喂给 Claude', 'Copy for Claude')
                : context.tr('喂给 Claude', 'Copy for Claude'),
            style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800),
          ),
        ),
        Tooltip(
          message: context.tr('复制个股直达链接', 'Copy stock link'),
          child: InkWell(
            key: const ValueKey('stock-sheet-share-btn'),
            borderRadius: BorderRadius.circular(9),
            onTap: _copyStockShareLink,
            child: Container(
              width: 34,
              height: 34,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: CinemaColors.surface2,
                borderRadius: BorderRadius.circular(9),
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
          key: const ValueKey('stock-sheet-alert-btn'),
          style: OutlinedButton.styleFrom(
            foregroundColor: CinemaColors.mintGlow,
            side: BorderSide(
              color: CinemaColors.mintGlow.withValues(alpha: 0.45),
            ),
            padding: EdgeInsets.symmetric(
              horizontal: compact ? 10 : 11,
              vertical: 8,
            ),
            minimumSize: const Size(0, 34),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(9),
            ),
          ),
          onPressed: () => setState(() => _alertBoxOpen = !_alertBoxOpen),
          icon: const Icon(Icons.notifications_active_outlined, size: 15),
          label: Text(
            context.tr('13F 提醒', '13F Alert'),
            style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700),
          ),
        ),
      ],
    );

    if (compact) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          identityRow,
          const SizedBox(height: 10),
          actionButtons,
        ],
      );
    }
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Expanded(child: identityRow),
        const SizedBox(width: 10),
        actionButtons,
      ],
    );
  }

  Widget _buildInlineAlertSubscribeBox(bool compact) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: CinemaColors.surface1,
        borderRadius: BorderRadius.circular(11),
        border: Border.all(color: CinemaColors.mintGlow.withValues(alpha: 0.35)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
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
                      hintText: context.tr(
                        '输入邮箱，季末大师/机构买卖 $_symbol 自动提醒',
                        'Email for quarterly Guru & 13F moves on $_symbol',
                      ),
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
                  minimumSize: const Size(68, 34),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8),
                  ),
                ),
                onPressed: _alertSending ? null : _subscribeTickerAlert,
                child: Text(
                  _alertSending
                      ? context.tr('提交中', 'Saving')
                      : context.tr('订阅', 'Notify'),
                  style: const TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 12,
                  ),
                ),
              ),
            ],
          ),
          if (_alertMsg != null) ...[
            const SizedBox(height: 6),
            Text(
              _alertMsg!,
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

  Widget _buildKpiStrip(bool compact) {
    final fundSnap = asMap(_snapshot?['fundamentals']);
    final instSnap = asMap(_snapshot?['institutional13f']);
    final fMetrics = asMap(asMap(_fundamentals?['company'])['metrics']);

    final ttmRev = nullableNumber(fMetrics['ttmRevenue']);
    final revGrowth =
        nullableNumber(fundSnap['revenueGrowthPct']) ??
        (nullableNumber(fMetrics['revenueGrowth']) != null
            ? nullableNumber(fMetrics['revenueGrowth'])! * 100
            : null);
    final grossM =
        nullableNumber(fundSnap['grossMarginPct']) ??
        (nullableNumber(fMetrics['grossMargin']) != null
            ? nullableNumber(fMetrics['grossMargin'])! * 100
            : null);
    final opM =
        nullableNumber(fundSnap['operatingMarginPct']) ??
        (nullableNumber(fMetrics['operatingMargin']) != null
            ? nullableNumber(fMetrics['operatingMargin'])! * 100
            : null);
    final fcfM =
        nullableNumber(fundSnap['fcfMarginPct']) ??
        (nullableNumber(fMetrics['fcfMargin']) != null
            ? nullableNumber(fMetrics['fcfMargin'])! * 100
            : null);
    final roic =
        nullableNumber(fundSnap['roicPct']) ??
        (nullableNumber(fMetrics['preTaxCapitalReturn']) != null
            ? nullableNumber(fMetrics['preTaxCapitalReturn'])! * 100
            : null);
    final holderCount = nullableNumber(instSnap['holderCount']);
    final instOwnPct = nullableNumber(fundSnap['institutionalOwnershipPct']);

    String fmtP(double? v, {bool signed = false}) => v == null
        ? '—'
        : '${signed && v > 0 ? '+' : ''}${v.toStringAsFixed(1)}%';

    final pills = <Widget>[
      CinemaKpiPill(
        label: context.tr('TTM 营收', 'TTM Revenue'),
        value: formatCinemaStatementUsd(ttmRev),
        subtext: revGrowth != null
            ? '${context.tr('同比', 'YoY')} ${fmtP(revGrowth, signed: true)}'
            : null,
        accent: CinemaColors.text,
      ),
      CinemaKpiPill(
        label: context.tr('毛利率', 'Gross Margin'),
        value: fmtP(grossM),
        subtext: context.tr('TTM 口径', 'TTM basis'),
        accent: CinemaColors.mintGlow,
      ),
      CinemaKpiPill(
        label: context.tr('营业 / FCF 利润率', 'Op / FCF Margin'),
        value: opM != null ? fmtP(opM) : fmtP(fcfM),
        subtext: fcfM != null
            ? 'FCF ${fmtP(fcfM)}'
            : context.tr('现金转化质量', 'Cash conversion'),
        accent: CinemaColors.sky,
      ),
      CinemaKpiPill(
        label: context.tr('税前资本回报 ROIC', 'Pre-Tax ROIC'),
        value: fmtP(roic),
        subtext: nullableNumber(fundSnap['fcfYieldPct']) != null
            ? 'FCF Yield ${fmtP(nullableNumber(fundSnap['fcfYieldPct']))}'
            : null,
        accent: CinemaColors.amber,
      ),
      CinemaKpiPill(
        label: context.tr('13F 持有机构', '13F Filers'),
        value: holderCount != null ? formatCinemaInt(holderCount) : '—',
        subtext: instOwnPct != null
            ? '${context.tr('机构持股', 'Held')} ${instOwnPct.toStringAsFixed(1)}%'
            : null,
        accent: CinemaColors.lilac,
      ),
    ];

    return LayoutBuilder(
      builder: (_, c) {
        final cols = c.maxWidth < 520 ? 2 : (c.maxWidth < 820 ? 3 : 5);
        final w = (c.maxWidth - (cols - 1) * 8) / cols;
        if (cols == 2 && pills.length == 5) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: pills
                    .take(4)
                    .map((p) => SizedBox(width: w, child: p))
                    .toList(),
              ),
              const SizedBox(height: 8),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 9,
                ),
                decoration: BoxDecoration(
                  color: CinemaColors.surface1,
                  borderRadius: BorderRadius.circular(11),
                  border: Border.all(
                    color: CinemaColors.lilac.withValues(alpha: 0.35),
                  ),
                ),
                child: Row(
                  children: [
                    Text(
                      context.tr('13F 持有机构', '13F Filers'),
                      style: const TextStyle(
                        color: CinemaColors.muted,
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const Spacer(),
                    Text(
                      holderCount != null ? formatCinemaInt(holderCount) : '—',
                      style: const TextStyle(
                        color: CinemaColors.lilac,
                        fontSize: 15,
                        fontWeight: FontWeight.w900,
                        fontFeatures: [FontFeature.tabularFigures()],
                      ),
                    ),
                    if (instOwnPct != null) ...[
                      const SizedBox(width: 8),
                      Text(
                        '· ${context.tr('机构持股', 'Held')} ${instOwnPct.toStringAsFixed(1)}%',
                        style: const TextStyle(
                          color: CinemaColors.muted,
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                          fontFeatures: [FontFeature.tabularFigures()],
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          );
        }
        return Wrap(
          spacing: 8,
          runSpacing: 8,
          children: pills.map((p) => SizedBox(width: w, child: p)).toList(),
        );
      },
    );
  }

  // ── TAB 1: DYNAMIC 3-STATEMENT FINANCIALS ────────────────────────────────────

  List<Map<String, dynamic>> _financialRowsChrono() {
    final fund = asMap(_fundamentals);
    final raw = asList(
      _freq == 'quarterly' ? fund['quarterly'] : fund['annual'],
    );
    // API returns newest-first; take up to 10 annual or 12 quarterly, then reverse oldest -> newest
    final maxCount = _freq == 'quarterly' ? 12 : 10;
    return raw.take(maxCount).toList().reversed.toList();
  }

  List<({String key, String zh, String en, Color color})> _statementSeriesDefs() {
    return switch (_statement) {
      'cashflow' => const [
        (key: 'ncfo', zh: '经营现金流', en: 'Operating CF', color: CinemaColors.sky),
        (key: 'fcf', zh: '自由现金流', en: 'Free Cash Flow', color: CinemaColors.mintGlow),
        (key: 'capex', zh: '资本开支', en: 'CapEx', color: CinemaColors.amber),
        (key: 'sbcomp', zh: '股权激励 SBC', en: 'SBC', color: CinemaColors.lilac),
      ],
      'balance' => const [
        (key: 'cashneq', zh: '现金与等价物', en: 'Cash & Equiv', color: CinemaColors.mintGlow),
        (key: 'debt', zh: '总有息负债', en: 'Total Debt', color: CinemaColors.coral),
        (key: 'equity', zh: '股东权益', en: 'Equity', color: CinemaColors.sky),
      ],
      _ => const [
        (key: 'revenue', zh: '营业收入', en: 'Revenue', color: CinemaColors.sky),
        (key: 'gp', zh: '毛利润', en: 'Gross Profit', color: CinemaColors.amber),
        (key: 'opinc', zh: '营业利润', en: 'Op Income', color: CinemaColors.lilac),
        (key: 'netinccmn', zh: '归母净利润', en: 'Net Income', color: CinemaColors.mintGlow),
      ],
    };
  }

  String _periodLabel(Map<String, dynamic> row) {
    final fp = text(row['fiscalperiod']);
    final rp = text(row['reportperiod'], text(row['date']));
    if (_freq == 'quarterly') {
      if (fp.length >= 6 && fp.contains('Q')) return fp;
      if (rp.length >= 7) return reportQuarterLabel(rp);
    } else {
      if (rp.length >= 4) return 'FY${rp.substring(2, 4)}';
    }
    return rp.isNotEmpty ? rp.substring(0, math.min(7, rp.length)) : '—';
  }

  Widget _buildDynamicFinancialsSection(bool compact) {
    final rows = _financialRowsChrono();
    final defs = _statementSeriesDefs();

    if (rows.isEmpty) {
      return CinemaGlassCard(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 24),
          child: Center(
            child: Text(
              context.tr('暂无可展示的历年财报序列。', 'No historical statement rows available.'),
              style: const TextStyle(color: CinemaColors.muted, fontSize: 13),
            ),
          ),
        ),
      );
    }

    final activeIdx = (_hoveredFinIdx != null && _hoveredFinIdx! < rows.length)
        ? _hoveredFinIdx!
        : rows.length - 1;
    final activeRow = rows[activeIdx];
    final prevRow = activeIdx > 0 ? rows[activeIdx - 1] : null;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: 10,
          runSpacing: 8,
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            CinemaSegmentedTabs(
              selected: _statement,
              items: [
                (
                  id: 'income',
                  icon: Icons.trending_up_rounded,
                  label: context.tr('利润表', 'Income'),
                ),
                (
                  id: 'cashflow',
                  icon: Icons.water_drop_outlined,
                  label: context.tr('现金流', 'Cash Flow'),
                ),
                (
                  id: 'balance',
                  icon: Icons.account_balance_outlined,
                  label: context.tr('资产负债表', 'Balance Sheet'),
                ),
              ],
              onSelected: (v) => setState(() {
                _statement = v;
                _hoveredFinIdx = null;
              }),
            ),
            CinemaSegmentedTabs(
              selected: _freq,
              items: [
                (
                  id: 'annual',
                  icon: Icons.calendar_today_outlined,
                  label: context.tr('年报 (10Y)', 'Annual'),
                ),
                (
                  id: 'quarterly',
                  icon: Icons.grid_view_rounded,
                  label: context.tr('季报 (12Q)', 'Quarterly'),
                ),
              ],
              onSelected: (v) => setState(() {
                _freq = v;
                _hoveredFinIdx = null;
              }),
            ),
          ],
        ),
        const SizedBox(height: 12),
        CinemaGlassCard(
          padding: EdgeInsets.all(compact ? 12 : 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Wrap(
                spacing: 12,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: CinemaColors.mintGlow.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      '${_periodLabel(activeRow)} (${text(activeRow['reportperiod'])})',
                      style: const TextStyle(
                        color: CinemaColors.mintGlow,
                        fontSize: 11.5,
                        fontWeight: FontWeight.w800,
                        fontFeatures: [FontFeature.tabularFigures()],
                      ),
                    ),
                  ),
                  for (final def in defs)
                    Builder(
                      builder: (_) {
                        final rawVal = nullableNumber(activeRow[def.key]);
                        final val = def.key == 'capex' && rawVal != null
                            ? rawVal.abs()
                            : rawVal;
                        final prevRaw = prevRow == null
                            ? null
                            : nullableNumber(prevRow[def.key]);
                        final prevVal = def.key == 'capex' && prevRaw != null
                            ? prevRaw.abs()
                            : prevRaw;
                        final yoy = (val != null &&
                                prevVal != null &&
                                prevVal.abs() > 1e-6 &&
                                _freq == 'annual')
                            ? (val - prevVal) / prevVal.abs() * 100
                            : null;
                        return Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Container(
                              width: 8,
                              height: 8,
                              decoration: BoxDecoration(
                                color: def.color,
                                borderRadius: BorderRadius.circular(2),
                              ),
                            ),
                            const SizedBox(width: 5),
                            Text(
                              '${context.tr(def.zh, def.en)}: ${formatCinemaStatementUsd(val)}${yoy != null ? ' (${yoy >= 0 ? '+' : ''}${yoy.toStringAsFixed(0)}%)' : ''}',
                              style: const TextStyle(
                                color: CinemaColors.text,
                                fontSize: 11.5,
                                fontWeight: FontWeight.w600,
                                fontFeatures: [FontFeature.tabularFigures()],
                              ),
                            ),
                          ],
                        );
                      },
                    ),
                ],
              ),
              const SizedBox(height: 12),
              SizedBox(
                height: compact ? 200 : 230,
                child: LayoutBuilder(
                  builder: (_, cc) {
                    void handleX(double dx) {
                      const leftPad = 56.0;
                      final plotW = math.max(1.0, cc.maxWidth - leftPad - 12);
                      final frac = ((dx - leftPad) / plotW).clamp(0.0, 0.9999);
                      final idx = (frac * rows.length).floor().clamp(
                        0,
                        rows.length - 1,
                      );
                      if (_hoveredFinIdx != idx) {
                        setState(() => _hoveredFinIdx = idx);
                      }
                    }

                    return MouseRegion(
                      onHover: (e) => handleX(e.localPosition.dx),
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTapDown: (d) => handleX(d.localPosition.dx),
                        onHorizontalDragUpdate: (d) =>
                            handleX(d.localPosition.dx),
                        child: CustomPaint(
                          painter: _CinemaGroupedStatementPainter(
                            rows: rows,
                            defs: defs,
                            periodLabel: _periodLabel,
                            activeIdx: activeIdx,
                          ),
                          size: Size.infinite,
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
        // Statement Summary Table (newest first for reading)
        CinemaGlassCard(
          padding: const EdgeInsets.all(12),
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Builder(
              builder: (_) {
                final tableRows = rows.reversed.take(8).toList();
                return DataTable(
                  headingRowHeight: 34,
                  dataRowMinHeight: 34,
                  dataRowMaxHeight: 38,
                  columnSpacing: 20,
                  horizontalMargin: 8,
                  columns: [
                    DataColumn(
                      label: Text(
                        context.tr('财务科目', 'Line Item'),
                        style: const TextStyle(
                          color: CinemaColors.muted,
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    for (final r in tableRows)
                      DataColumn(
                        numeric: true,
                        label: Text(
                          _periodLabel(r),
                          style: const TextStyle(
                            color: CinemaColors.mintGlow,
                            fontSize: 11.5,
                            fontWeight: FontWeight.w800,
                            fontFeatures: [FontFeature.tabularFigures()],
                          ),
                        ),
                      ),
                  ],
                  rows: defs.map((def) {
                    return DataRow(
                      cells: [
                        DataCell(
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Container(
                                width: 6,
                                height: 6,
                                decoration: BoxDecoration(
                                  color: def.color,
                                  shape: BoxShape.circle,
                                ),
                              ),
                              const SizedBox(width: 6),
                              Text(
                                context.tr(def.zh, def.en),
                                style: const TextStyle(
                                  color: CinemaColors.text,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                          ),
                        ),
                        for (final r in tableRows)
                          DataCell(
                            Text(
                              formatCinemaStatementUsd(
                                def.key == 'capex' &&
                                        nullableNumber(r[def.key]) != null
                                    ? nullableNumber(r[def.key])!.abs()
                                    : nullableNumber(r[def.key]),
                              ),
                              style: const TextStyle(
                                color: CinemaColors.text,
                                fontSize: 12,
                                fontFeatures: [FontFeature.tabularFigures()],
                              ),
                            ),
                          ),
                      ],
                    );
                  }).toList(),
                );
              },
            ),
          ),
        ),
      ],
    );
  }

  // ── TAB 2: DIVIDENDS & YIELD CHANNEL ─────────────────────────────────────────

  Widget _buildDividendsSection(bool compact) {
    if (_loadingDiv) {
      return const Padding(
        padding: EdgeInsets.all(28),
        child: Center(
          child: CircularProgressIndicator(
            strokeWidth: 2,
            color: CinemaColors.mintGlow,
          ),
        ),
      );
    }
    final summary = asMap(_dividends?['summary']);
    final status = text(_dividends?['status']);
    final yieldPts = asList(_dividends?['yieldHistory']);
    final annualPayouts = asList(_dividends?['annualPayouts']);
    final events = asList(_dividends?['events']);

    final curYield = nullableNumber(summary['currentYield']);
    final avg5y = nullableNumber(summary['avgYield5y']);
    final cagr5y = nullableNumber(summary['cagr5y']);
    final streakPaid = nullableNumber(summary['consecutiveYearsPaid'])?.round();
    final streakGrown =
        nullableNumber(summary['consecutiveYearsGrown'])?.round();
    final fcfPayout = nullableNumber(summary['fcfPayoutRatio']);
    final shareDelta = nullableNumber(summary['dilutedSharesGrowth']);

    if (_dividends == null || status == 'no_dividends') {
      return CinemaGlassCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              context.tr(
                '$_symbol 当前不派发现金股息（成长复投 / 股票回购主导）',
                '$_symbol does not currently pay a cash dividend (reinvestment / buyback profile)',
              ),
              style: const TextStyle(
                color: CinemaColors.text,
                fontSize: 14,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              shareDelta != null
                  ? context.tr(
                      '过去一年稀释股本变化：${shareDelta >= 0 ? '+' : ''}${(shareDelta * 100).toStringAsFixed(2)}%（负值代表净回购收缩股本，增厚每股内含价值）。',
                      'YoY diluted share change: ${shareDelta >= 0 ? '+' : ''}${(shareDelta * 100).toStringAsFixed(2)}% (negative means net share reduction via buybacks).',
                    )
                  : context.tr(
                      '可切换回「动态财报 · 现金流」查看自由现金流与 SBC 比例。',
                      'Switch to Dynamic Financials -> Cash Flow to inspect FCF and SBC.',
                    ),
              style: const TextStyle(color: CinemaColors.muted, fontSize: 12.5),
            ),
          ],
        ),
      );
    }

    String fmtP(double? v, {int d = 2}) =>
        v == null ? '—' : '${(v * 100).toStringAsFixed(d)}%';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        LayoutBuilder(
          builder: (_, c) {
            final cols = c.maxWidth < 540 ? 2 : 4;
            final w = (c.maxWidth - (cols - 1) * 8) / cols;
            final cards = [
              CinemaKpiPill(
                label: context.tr('当前股息率', 'Current Yield'),
                value: fmtP(curYield),
                subtext: avg5y != null
                    ? '${context.tr('5Y 均值', '5Y Avg')} ${fmtP(avg5y)}'
                    : null,
                accent: CinemaColors.mintGlow,
              ),
              CinemaKpiPill(
                label: context.tr('5 年股息 CAGR', '5Y Div CAGR'),
                value: fmtP(cagr5y, d: 1),
                subtext: nullableNumber(summary['ttmDps']) != null
                    ? 'TTM \$${nullableNumber(summary['ttmDps'])!.toStringAsFixed(2)}/sh'
                    : null,
                accent: CinemaColors.sky,
              ),
              CinemaKpiPill(
                label: context.tr('连续派息 / 增长', 'Paid / Grown Streak'),
                value: '${streakPaid ?? 0}Y / ${streakGrown ?? 0}Y',
                subtext: text(summary['latestExDate']).isNotEmpty
                    ? '${context.tr('上次除息', 'Last Ex')} ${text(summary['latestExDate'])}'
                    : null,
                accent: CinemaColors.amber,
              ),
              CinemaKpiPill(
                label: context.tr('FCF 派息率 / 股本Δ', 'FCF Payout / Shares Δ'),
                value: fmtP(fcfPayout, d: 0),
                subtext: shareDelta != null
                    ? '${context.tr('股本同比', 'Shares YoY')} ${shareDelta >= 0 ? '+' : ''}${(shareDelta * 100).toStringAsFixed(1)}%'
                    : null,
                accent: CinemaColors.lilac,
              ),
            ];
            return Wrap(
              spacing: 8,
              runSpacing: 8,
              children: cards.map((k) => SizedBox(width: w, child: k)).toList(),
            );
          },
        ),
        if (yieldPts.length >= 2) ...[
          const SizedBox(height: 12),
          CinemaGlassCard(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  context.tr(
                    '历史股息率通道与 5 年均值中枢',
                    'Historical Dividend Yield Channel & 5Y Average',
                  ),
                  style: const TextStyle(
                    color: CinemaColors.text,
                    fontSize: 13.5,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 10),
                SizedBox(
                  height: 190,
                  child: CustomPaint(
                    painter: _CinemaYieldHistoryPainter(
                      points: yieldPts,
                      avg5y: avg5y,
                    ),
                    size: Size.infinite,
                  ),
                ),
              ],
            ),
          ),
        ],
        if (annualPayouts.isNotEmpty) ...[
          const SizedBox(height: 12),
          CinemaGlassCard(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  context.tr('历年每股派息 (USD/股)', 'Annual Dividend Per Share (USD)'),
                  style: const TextStyle(
                    color: CinemaColors.text,
                    fontSize: 13.5,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 10),
                SizedBox(
                  height: 150,
                  child: CustomPaint(
                    painter: _CinemaAnnualDpsBarPainter(
                      payouts: annualPayouts.length > 10
                          ? annualPayouts.sublist(annualPayouts.length - 10)
                          : annualPayouts,
                    ),
                    size: Size.infinite,
                  ),
                ),
              ],
            ),
          ),
        ],
        if (events.isNotEmpty) ...[
          const SizedBox(height: 12),
          CinemaGlassCard(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  context.tr('近期除息记录', 'Recent Ex-Dividend Events'),
                  style: const TextStyle(
                    color: CinemaColors.text,
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 8),
                for (final ev in events.take(6))
                  Container(
                    padding: const EdgeInsets.symmetric(vertical: 7),
                    decoration: const BoxDecoration(
                      border: Border(
                        bottom: BorderSide(color: CinemaColors.border),
                      ),
                    ),
                    child: Row(
                      children: [
                        Text(
                          text(ev['exDate']),
                          style: const TextStyle(
                            color: CinemaColors.muted,
                            fontSize: 12,
                            fontFeatures: [FontFeature.tabularFigures()],
                          ),
                        ),
                        const Spacer(),
                        Text(
                          '\$${(nullableNumber(ev['amount']) ?? 0).toStringAsFixed(4)}',
                          style: const TextStyle(
                            color: CinemaColors.mintGlow,
                            fontSize: 12.5,
                            fontWeight: FontWeight.w800,
                            fontFeatures: [FontFeature.tabularFigures()],
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ],
      ],
    );
  }

  // ── TAB 3: 13F INSTITUTIONS & GURU PORTRAITS ─────────────────────────────────

  Widget _buildInstitutionsSection(bool compact, Palette palette) {
    final gurus = asList(_snapshot?['guruHolders']);
    final activeData = _instScope == 'active'
        ? _instDetailActive
        : _instDetailAll;
    final detail = asMap(activeData?['details']);
    final row = asMap(activeData?['row']);
    final history = asList(detail['history']);
    final actionHolders = asList(detail[_instAction]);
    final fallbackHolders = asList(
      asMap(_snapshot?['institutional13f'])['topHolders'],
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (gurus.isNotEmpty) ...[
          CinemaGlassCard(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  context.tr(
                    '顶级投资大师持仓背书（点击头像查看完整大师档案）',
                    'Tracked Master Investors Holding $_symbol (Click Portrait for Dossier)',
                  ),
                  style: const TextStyle(
                    color: CinemaColors.text,
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: gurus.map((g) {
                    final gid = text(g['id']);
                    final wPct = nullableNumber(g['weightPct']);
                    final act = text(g['action']);
                    return InkWell(
                      borderRadius: BorderRadius.circular(10),
                      onTap: gid.isEmpty
                          ? null
                          : () => widget.onOpenGuru?.call(gid),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 7,
                        ),
                        decoration: BoxDecoration(
                          color: CinemaColors.surface2,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: CinemaColors.border),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            GuruAvatar(guru: g, palette: palette, size: 30),
                            const SizedBox(width: 8),
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  guruDisplayName(g, context.language),
                                  style: const TextStyle(
                                    color: CinemaColors.text,
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                Text(
                                  '${wPct != null ? '${wPct.toStringAsFixed(1)}%' : '—'}${act.isNotEmpty ? ' · ${_actionLabel(act)}' : ''}',
                                  style: TextStyle(
                                    color: act == 'new' || act == 'increased'
                                        ? CinemaColors.mintGlow
                                        : act == 'reduced'
                                        ? CinemaColors.amber
                                        : CinemaColors.muted,
                                    fontSize: 10.5,
                                    fontWeight: FontWeight.w600,
                                    fontFeatures: const [
                                      FontFeature.tabularFigures(),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    );
                  }).toList(),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
        ],
        Wrap(
          spacing: 10,
          runSpacing: 8,
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            CinemaSegmentedTabs(
              selected: _instScope,
              items: [
                (
                  id: 'all',
                  icon: Icons.account_balance_outlined,
                  label: context.tr('全量 13F 机构', 'All 13F Filers'),
                ),
                (
                  id: 'active',
                  icon: Icons.bolt_outlined,
                  label: context.tr('主动基金口径', 'Active Managers'),
                ),
              ],
              onSelected: (v) {
                setState(() => _instScope = v);
                if (v == 'active') unawaited(_ensureActiveInstLoaded());
              },
            ),
            if (row.isNotEmpty)
              Wrap(
                spacing: 8,
                children: [
                  _miniStatChip(
                    context.tr('新建', 'New'),
                    formatCinemaInt(nullableNumber(row['newPositions'])),
                    CinemaColors.mintGlow,
                  ),
                  _miniStatChip(
                    context.tr('加仓', 'Add'),
                    formatCinemaInt(nullableNumber(row['increases'])),
                    CinemaColors.sky,
                  ),
                  _miniStatChip(
                    context.tr('减仓', 'Trim'),
                    formatCinemaInt(nullableNumber(row['reductions'])),
                    CinemaColors.amber,
                  ),
                  _miniStatChip(
                    context.tr('清仓', 'Exit'),
                    formatCinemaInt(nullableNumber(row['exits'])),
                    CinemaColors.coral,
                  ),
                ],
              ),
          ],
        ),
        const SizedBox(height: 12),
        if (_loadingInst)
          const Padding(
            padding: EdgeInsets.all(24),
            child: Center(
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: CinemaColors.mintGlow,
              ),
            ),
          )
        else ...[
          if (history.length >= 2) ...[
            CinemaGlassCard(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    context.tr(
                      '历季机构持股比例趋势 (%)',
                      'Quarterly Institutional Ownership Trend (%)',
                    ),
                    style: const TextStyle(
                      color: CinemaColors.text,
                      fontSize: 13,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 10),
                  SizedBox(
                    height: 155,
                    child: CustomPaint(
                      painter: _CinemaOwnershipTrendPainter(history: history),
                      size: Size.infinite,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
          ],
          CinemaGlassCard(
            padding: const EdgeInsets.all(14),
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
                      context.tr('核心机构持仓与调仓明细', 'Top Reporting Institutions'),
                      style: const TextStyle(
                        color: CinemaColors.text,
                        fontSize: 13,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    CinemaSegmentedTabs(
                      selected: _instAction,
                      items: [
                        (id: 'increased', icon: Icons.trending_up, label: context.tr('加仓', 'Adds')),
                        (id: 'new', icon: Icons.add_circle_outline, label: context.tr('新建', 'New')),
                        (id: 'reduced', icon: Icons.trending_down, label: context.tr('减仓', 'Trims')),
                        (id: 'exited', icon: Icons.logout_rounded, label: context.tr('清仓', 'Exits')),
                      ],
                      onSelected: (v) => setState(() => _instAction = v),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                if (actionHolders.isNotEmpty)
                  for (final h in actionHolders.take(12))
                    _buildInstHolderRow(
                      name: _cleanInstNameLocal(text(h['name'])),
                      valueM: nullableNumber(
                        _instAction == 'exited'
                            ? h['previousValueM']
                            : (h['currentValueM'] ?? h['activityValueM']),
                      ),
                      weightPct: nullableNumber(h['currentWeight']) != null
                          ? nullableNumber(h['currentWeight'])! * 100
                          : null,
                      action: _instAction,
                    )
                else if (fallbackHolders.isNotEmpty)
                  for (final h in fallbackHolders.take(12))
                    _buildInstHolderRow(
                      name: text(h['name']),
                      valueM: nullableNumber(h['valueM']),
                      weightPct: nullableNumber(h['weightPct']),
                      action: text(h['action']),
                    )
                else
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    child: Text(
                      context.tr('当前口径暂无该类变动明细。', 'No bounded holder rows in this filter.'),
                      style: const TextStyle(
                        color: CinemaColors.muted,
                        fontSize: 12,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ],
    );
  }

  Widget _miniStatChip(String label, String val, Color tint) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
    decoration: BoxDecoration(
      color: tint.withValues(alpha: 0.12),
      borderRadius: BorderRadius.circular(7),
      border: Border.all(color: tint.withValues(alpha: 0.32)),
    ),
    child: Text(
      '$label $val',
      style: TextStyle(
        color: tint,
        fontSize: 11,
        fontWeight: FontWeight.w700,
        fontFeatures: const [FontFeature.tabularFigures()],
      ),
    ),
  );

  Widget _buildInstHolderRow({
    required String name,
    required double? valueM,
    required double? weightPct,
    required String action,
  }) {
    final tone = (action == 'new' || action == 'increased')
        ? CinemaColors.mintGlow
        : (action == 'reduced' || action == 'exited')
        ? CinemaColors.amber
        : CinemaColors.muted;
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 8),
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: CinemaColors.border)),
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(
              name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: CinemaColors.text,
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          if (weightPct != null) ...[
            Text(
              '${weightPct.toStringAsFixed(2)}%',
              style: const TextStyle(
                color: CinemaColors.muted,
                fontSize: 11.5,
                fontFeatures: [FontFeature.tabularFigures()],
              ),
            ),
            const SizedBox(width: 12),
          ],
          if (valueM != null)
            SizedBox(
              width: 72,
              child: Text(
                formatCinemaStatementUsd(valueM * 1e6),
                textAlign: TextAlign.right,
                style: TextStyle(
                  color: tone,
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ),
        ],
      ),
    );
  }

  String _actionLabel(String action) => switch (action) {
    'new' => context.tr('新建', 'New'),
    'increased' => context.tr('加仓', 'Added'),
    'reduced' => context.tr('减仓', 'Trimmed'),
    'sold_out' || 'exited' => context.tr('清仓', 'Exited'),
    _ => context.tr('持有', 'Held'),
  };
}

// ── CUSTOM PAINTERS FOR STOCK SHEET ────────────────────────────────────────────

class _CinemaGroupedStatementPainter extends CustomPainter {
  _CinemaGroupedStatementPainter({
    required this.rows,
    required this.defs,
    required this.periodLabel,
    required this.activeIdx,
  });

  final List<Map<String, dynamic>> rows;
  final List<({String key, String zh, String en, Color color})> defs;
  final String Function(Map<String, dynamic>) periodLabel;
  final int activeIdx;

  @override
  void paint(Canvas canvas, Size size) {
    if (rows.isEmpty || defs.isEmpty) return;
    const leftPad = 56.0;
    const rightPad = 12.0;
    const topPad = 10.0;
    const bottomPad = 26.0;
    final plotW = math.max(1.0, size.width - leftPad - rightPad);
    final plotH = math.max(1.0, size.height - topPad - bottomPad);

    var rawMin = 0.0;
    var rawMax = 0.0;
    for (final r in rows) {
      for (final d in defs) {
        final rawV = nullableNumber(r[d.key]);
        if (rawV == null) continue;
        final v = d.key == 'capex' ? rawV.abs() : rawV;
        if (v < rawMin) rawMin = v;
        if (v > rawMax) rawMax = v;
      }
    }
    if (rawMax == 0 && rawMin == 0) rawMax = 1e9;
    final scale = computeCinemaNiceScale(rawMin, rawMax, targetTicks: 5);
    final span = math.max(1e-9, scale.max - scale.min);
    double yFor(double v) => topPad + plotH * (1 - (v - scale.min) / span);
    final zeroY = yFor(0).clamp(topPad, topPad + plotH);

    final gridPaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.06)
      ..strokeWidth = 0.8;

    for (final tick in scale.ticks) {
      final y = yFor(tick);
      if (y < topPad - 2 || y > topPad + plotH + 2) continue;
      canvas.drawLine(Offset(leftPad, y), Offset(leftPad + plotW, y), gridPaint);
      final tp = TextPainter(
        text: TextSpan(
          text: formatCinemaStatementUsd(tick),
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

    // Zero baseline
    canvas.drawLine(
      Offset(leftPad, zeroY),
      Offset(leftPad + plotW, zeroY),
      Paint()
        ..color = Colors.white.withValues(alpha: 0.16)
        ..strokeWidth = 1,
    );

    final groupW = plotW / rows.length;
    final innerPad = math.max(3.0, groupW * 0.14);
    final barsRegionW = math.max(4.0, groupW - innerPad * 2);
    final singleBarW = math.max(2.5, (barsRegionW - (defs.length - 1) * 2) / defs.length);

    final labelStep = rows.length <= 6 ? 1 : (rows.length / 5).ceil();

    for (var i = 0; i < rows.length; i++) {
      final gx = leftPad + i * groupW;
      if (i == activeIdx) {
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(gx + 1, topPad, groupW - 2, plotH),
            const Radius.circular(6),
          ),
          Paint()..color = Colors.white.withValues(alpha: 0.04),
        );
      }

      for (var s = 0; s < defs.length; s++) {
        final d = defs[s];
        final rawV = nullableNumber(rows[i][d.key]);
        if (rawV == null) continue;
        final v = d.key == 'capex' ? rawV.abs() : rawV;
        final y = yFor(v);
        final top = math.min(zeroY, y);
        final h = math.max(1.5, (zeroY - y).abs());
        final bx = gx + innerPad + s * (singleBarW + 2);
        final rect = RRect.fromRectAndCorners(
          Rect.fromLTWH(bx, top, singleBarW, h),
          topLeft: v >= 0 ? const Radius.circular(3) : Radius.zero,
          topRight: v >= 0 ? const Radius.circular(3) : Radius.zero,
          bottomLeft: v < 0 ? const Radius.circular(3) : Radius.zero,
          bottomRight: v < 0 ? const Radius.circular(3) : Radius.zero,
        );
        final alpha = i == activeIdx ? 0.96 : 0.72;
        canvas.drawRRect(
          rect,
          Paint()
            ..shader = ui.Gradient.linear(
              Offset(0, top),
              Offset(0, top + h),
              [d.color.withValues(alpha: alpha), d.color.withValues(alpha: alpha * 0.45)],
            ),
        );
      }

      if (i % labelStep == 0 || i == rows.length - 1) {
        final lbl = TextPainter(
          text: TextSpan(
            text: periodLabel(rows[i]),
            style: TextStyle(
              color: i == activeIdx ? CinemaColors.mintGlow : CinemaColors.faint,
              fontSize: 10,
              fontWeight: i == activeIdx ? FontWeight.w700 : FontWeight.w500,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
          textDirection: TextDirection.ltr,
        )..layout();
        final lx = (gx + groupW / 2 - lbl.width / 2).clamp(
          leftPad,
          size.width - lbl.width - 2,
        );
        lbl.paint(canvas, Offset(lx, topPad + plotH + 7));
      }
    }
  }

  @override
  bool shouldRepaint(covariant _CinemaGroupedStatementPainter old) =>
      old.rows != rows || old.defs != defs || old.activeIdx != activeIdx;
}

class _CinemaYieldHistoryPainter extends CustomPainter {
  _CinemaYieldHistoryPainter({required this.points, required this.avg5y});

  final List<Map<String, dynamic>> points;
  final double? avg5y;

  @override
  void paint(Canvas canvas, Size size) {
    if (points.length < 2) return;
    const leftPad = 46.0;
    const rightPad = 12.0;
    const topPad = 12.0;
    const bottomPad = 24.0;
    final plotW = math.max(1.0, size.width - leftPad - rightPad);
    final plotH = math.max(1.0, size.height - topPad - bottomPad);

    final vals = points
        .map((p) => (nullableNumber(p['yield']) ?? 0) * 100)
        .toList();
    final minV = vals.reduce(math.min);
    final maxV = vals.reduce(math.max);
    final scale = computeCinemaNiceScale(
      math.max(0.0, minV * 0.9),
      maxV * 1.08,
      targetTicks: 4,
    );
    final span = math.max(1e-6, scale.max - scale.min);
    double yFor(double v) => topPad + plotH * (1 - (v - scale.min) / span);

    final gridPaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.06)
      ..strokeWidth = 0.8;
    for (final tick in scale.ticks) {
      final y = yFor(tick);
      canvas.drawLine(Offset(leftPad, y), Offset(leftPad + plotW, y), gridPaint);
      final tp = TextPainter(
        text: TextSpan(
          text: '${tick.toStringAsFixed(1)}%',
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

    if (avg5y != null) {
      final ay = yFor(avg5y! * 100).clamp(topPad, topPad + plotH);
      paintCinemaGlowSeries(
        canvas,
        [Offset(leftPad, ay), Offset(leftPad + plotW, ay)],
        CinemaColors.amber,
        strokeWidth: 1.2,
        dashed: true,
        terminalDot: false,
      );
      paintCinemaRefPill(
        canvas,
        '5Y Avg ${(avg5y! * 100).toStringAsFixed(2)}%',
        Offset(leftPad + 6, math.max(topPad, ay - 18)),
        CinemaColors.amber,
      );
    }

    final offsets = <Offset>[];
    for (var i = 0; i < vals.length; i++) {
      final x = leftPad + (i / (vals.length - 1)) * plotW;
      offsets.add(Offset(x, yFor(vals[i])));
    }
    paintCinemaGlowSeries(
      canvas,
      offsets,
      CinemaColors.mintGlow,
      strokeWidth: 2.0,
      fillBottomY: topPad + plotH,
      fillTopAlpha: 0.16,
      terminalDot: true,
    );

    final firstDate = text(points.first['date']);
    final lastDate = text(points.last['date']);
    for (final pair in [
      (firstDate.length >= 7 ? firstDate.substring(0, 7) : firstDate, leftPad),
      (
        lastDate.length >= 7 ? lastDate.substring(0, 7) : lastDate,
        leftPad + plotW - 44,
      ),
    ]) {
      final tp = TextPainter(
        text: TextSpan(
          text: pair.$1,
          style: const TextStyle(
            color: CinemaColors.faint,
            fontSize: 10,
            fontFeatures: [FontFeature.tabularFigures()],
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, Offset(pair.$2, topPad + plotH + 6));
    }
  }

  @override
  bool shouldRepaint(covariant _CinemaYieldHistoryPainter old) =>
      old.points != points || old.avg5y != avg5y;
}

class _CinemaAnnualDpsBarPainter extends CustomPainter {
  _CinemaAnnualDpsBarPainter({required this.payouts});

  final List<Map<String, dynamic>> payouts;

  @override
  void paint(Canvas canvas, Size size) {
    if (payouts.isEmpty) return;
    const leftPad = 46.0;
    const rightPad = 10.0;
    const topPad = 10.0;
    const bottomPad = 24.0;
    final plotW = math.max(1.0, size.width - leftPad - rightPad);
    final plotH = math.max(1.0, size.height - topPad - bottomPad);

    final maxDps = payouts
        .map((p) => nullableNumber(p['dps']) ?? 0.0)
        .fold<double>(0.01, math.max);
    final scale = computeCinemaNiceScale(0, maxDps * 1.12, targetTicks: 4);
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
          text: '\$${tick.toStringAsFixed(2)}',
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

    final slotW = plotW / payouts.length;
    final barW = math.min(28.0, math.max(6.0, slotW * 0.56));
    for (var i = 0; i < payouts.length; i++) {
      final dps = nullableNumber(payouts[i]['dps']) ?? 0.0;
      final y = yFor(dps);
      final bx = leftPad + i * slotW + (slotW - barW) / 2;
      final h = math.max(1.5, topPad + plotH - y);
      canvas.drawRRect(
        RRect.fromRectAndCorners(
          Rect.fromLTWH(bx, y, barW, h),
          topLeft: const Radius.circular(4),
          topRight: const Radius.circular(4),
        ),
        Paint()
          ..shader = ui.Gradient.linear(
            Offset(0, y),
            Offset(0, y + h),
            [
              CinemaColors.mintGlow.withValues(alpha: 0.92),
              CinemaColors.mint.withValues(alpha: 0.35),
            ],
          ),
      );
      final lbl = TextPainter(
        text: TextSpan(
          text: text(payouts[i]['year']),
          style: const TextStyle(
            color: CinemaColors.faint,
            fontSize: 10,
            fontFeatures: [FontFeature.tabularFigures()],
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      lbl.paint(
        canvas,
        Offset(leftPad + i * slotW + (slotW - lbl.width) / 2, topPad + plotH + 6),
      );
    }
  }

  @override
  bool shouldRepaint(covariant _CinemaAnnualDpsBarPainter old) =>
      old.payouts != payouts;
}

class _CinemaOwnershipTrendPainter extends CustomPainter {
  _CinemaOwnershipTrendPainter({required this.history});

  final List<Map<String, dynamic>> history;

  @override
  void paint(Canvas canvas, Size size) {
    final pts = history
        .where((h) => nullableNumber(h['institutionalOwnershipPct']) != null)
        .toList();
    if (pts.length < 2) return;
    const leftPad = 46.0;
    const rightPad = 14.0;
    const topPad = 10.0;
    const bottomPad = 24.0;
    final plotW = math.max(1.0, size.width - leftPad - rightPad);
    final plotH = math.max(1.0, size.height - topPad - bottomPad);

    final vals = pts
        .map((p) => nullableNumber(p['institutionalOwnershipPct'])!)
        .toList();
    final minV = vals.reduce(math.min);
    final maxV = vals.reduce(math.max);
    final scale = computeCinemaNiceScale(
      math.max(0.0, minV - 3),
      math.min(100.0, maxV + 3),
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
    for (var i = 0; i < vals.length; i++) {
      offsets.add(
        Offset(leftPad + (i / (vals.length - 1)) * plotW, yFor(vals[i])),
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

    final firstQ = reportQuarterLabel(text(pts.first['reportDate']));
    final lastQ = reportQuarterLabel(text(pts.last['reportDate']));
    for (final pair in [(firstQ, leftPad), (lastQ, leftPad + plotW - 48)]) {
      final tp = TextPainter(
        text: TextSpan(
          text: pair.$1,
          style: const TextStyle(
            color: CinemaColors.faint,
            fontSize: 10,
            fontFeatures: [FontFeature.tabularFigures()],
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, Offset(pair.$2, topPad + plotH + 6));
    }
  }

  @override
  bool shouldRepaint(covariant _CinemaOwnershipTrendPainter old) =>
      old.history != history;
}
