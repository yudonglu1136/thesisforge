part of 'main.dart';

/// Lightweight `Cmd+K` Fact OS Ticker Financial Snapshot + 13F Institutional Backing Drawer.
/// Replaces the retired heavy manual single-stock Research tab.
Future<void> showCinemaTickerSnapshotDrawer(
  BuildContext context, {
  required ApiClient api,
  String initialSymbol = '',
}) async {
  fireTelemetryEvent('ticker_lookup', tab: 'copycat', detail: initialSymbol);
  await showDialog<void>(
    context: context,
    builder: (dialogCtx) => _CinemaTickerSnapshotDialog(
      api: api,
      initialSymbol: initialSymbol,
    ),
  );
}

class _CinemaTickerSnapshotDialog extends StatefulWidget {
  const _CinemaTickerSnapshotDialog({
    required this.api,
    required this.initialSymbol,
  });

  final ApiClient api;
  final String initialSymbol;

  @override
  State<_CinemaTickerSnapshotDialog> createState() =>
      _CinemaTickerSnapshotDialogState();
}

class _CinemaTickerSnapshotDialogState
    extends State<_CinemaTickerSnapshotDialog> {
  late final TextEditingController _ctrl = TextEditingController(
    text: widget.initialSymbol.toUpperCase(),
  );
  Map<String, dynamic>? _snapshot;
  bool _loading = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    if (widget.initialSymbol.trim().isNotEmpty) {
      _lookup(widget.initialSymbol);
    }
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  Future<void> _lookup(String raw) async {
    final sym = raw.trim().toUpperCase().replaceAll(RegExp(r'[^A-Z0-9.-]'), '');
    if (sym.isEmpty) return;
    _ctrl.text = sym;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final res = await widget.api.getJson('/api/public/ticker-snapshot/$sym');
      if (!mounted) return;
      setState(() {
        _snapshot = res;
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _error = context.tr('未找到该标的快照，请确认美股代码（如 NVDA / AAPL / MSFT）', 'Ticker snapshot not found (try NVDA / AAPL / MSFT)');
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final compact = MediaQuery.sizeOf(context).width < 600;
    final snap = _snapshot;
    final fund = asMap(snap?['fundamentals']);
    final mega = asMap(snap?['megaCapBuyback']);
    final inst = asMap(snap?['institutional13f']);
    final holders = asList(inst['topHolders']).map(asMap).toList();

    return Dialog(
      backgroundColor: CinemaColors.glassElevated,
      insetPadding: EdgeInsets.symmetric(horizontal: compact ? 12 : 36, vertical: 24),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: const BorderSide(color: CinemaColors.borderBright),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 620, maxHeight: 680),
        child: Padding(
          padding: const EdgeInsets.all(18),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  const Icon(Icons.search_rounded, color: CinemaColors.mintGlow, size: 20),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      context.tr('轻量个股财务快照 + 13F 机构背书', 'Quick Ticker Snapshot + 13F Institutional Backing'),
                      style: const TextStyle(
                        color: CinemaColors.text,
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close_rounded, color: CinemaColors.muted),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      key: const ValueKey('ticker-snapshot-input'),
                      controller: _ctrl,
                      textCapitalization: TextCapitalization.characters,
                      onSubmitted: _lookup,
                      style: const TextStyle(color: CinemaColors.text, fontSize: 14),
                      decoration: InputDecoration(
                        isDense: true,
                        filled: true,
                        fillColor: CinemaColors.bgDeep,
                        hintText: context.tr('输入美股代码（如 NVDA、AAPL、META、MSFT）', 'Enter US ticker (e.g. NVDA, AAPL, META)'),
                        hintStyle: const TextStyle(color: CinemaColors.faint, fontSize: 12.5),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(10),
                          borderSide: const BorderSide(color: CinemaColors.border),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  FilledButton(
                    style: FilledButton.styleFrom(
                      backgroundColor: CinemaColors.mintGlow,
                      foregroundColor: CinemaColors.bgDeep,
                      minimumSize: const Size(74, 44),
                    ),
                    onPressed: _loading ? null : () => _lookup(_ctrl.text),
                    child: Text(
                      context.tr('查询', 'Go'),
                      style: const TextStyle(fontWeight: FontWeight.w800),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final tk in const ['NVDA', 'AAPL', 'MSFT', 'GOOGL', 'META', 'AMZN', 'AVGO', 'BRK.B'])
                    InkWell(
                      borderRadius: BorderRadius.circular(999),
                      onTap: () => _lookup(tk),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.05),
                          borderRadius: BorderRadius.circular(999),
                          border: Border.all(color: CinemaColors.border),
                        ),
                        child: Text(
                          tk,
                          style: const TextStyle(
                            color: CinemaColors.sky,
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 14),
              if (_loading)
                const Padding(
                  padding: EdgeInsets.all(24),
                  child: Center(
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: CinemaColors.mintGlow,
                    ),
                  ),
                )
              else if (_error != null)
                Text(_error!, style: const TextStyle(color: CinemaColors.coral, fontSize: 12.5))
              else if (snap != null && snap['ok'] == true)
                Flexible(
                  child: SingleChildScrollView(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            Text(
                              text(snap['symbol']),
                              style: const TextStyle(
                                color: CinemaColors.text,
                                fontSize: 20,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                text(snap['name']),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(color: CinemaColors.muted, fontSize: 13),
                              ),
                            ),
                            if (snap['inCopycatPlaybook'] == true)
                              CinemaStatusBeacon(
                                label: context.tr('在大师作业池', 'In Copycat Pool'),
                                color: CinemaColors.mintGlow,
                                compact: true,
                              ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            if (fund['marketCapB'] != null)
                              SizedBox(
                                width: 132,
                                child: CinemaKpiPill(
                                  label: context.tr('市值', 'Market Cap'),
                                  value: '\$${number(fund['marketCapB']).toStringAsFixed(0)}B',
                                  accent: CinemaColors.sky,
                                ),
                              ),
                            if (mega.isNotEmpty) ...[
                              SizedBox(
                                width: 132,
                                child: CinemaKpiPill(
                                  label: context.tr('扣 SBC 净回购', 'Net Buyback'),
                                  value: '${number(mega['netBuybackB']) >= 0 ? '+' : ''}\$${number(mega['netBuybackB']).toStringAsFixed(1)}B',
                                  subtext: '${number(mega['netBuybackYieldPct']).toStringAsFixed(2)}%',
                                  accent: number(mega['netBuybackB']) >= 0
                                      ? CinemaColors.mintGlow
                                      : CinemaColors.coral,
                                ),
                              ),
                              SizedBox(
                                width: 132,
                                child: CinemaKpiPill(
                                  label: 'CapEx / OCF',
                                  value: '${number(mega['capexToOcfPct']).toStringAsFixed(1)}%',
                                  subtext: 'SBC \$${number(mega['sbcB']).toStringAsFixed(1)}B',
                                  accent: CinemaColors.amber,
                                ),
                              ),
                            ],
                            SizedBox(
                              width: 132,
                              child: CinemaKpiPill(
                                label: context.tr('13F 机构持仓数', '13F Holders'),
                                value: '${inst['holderCount'] ?? holders.length}',
                                accent: CinemaColors.lilac,
                              ),
                            ),
                          ],
                        ),
                        if (holders.isNotEmpty) ...[
                          const SizedBox(height: 14),
                          Text(
                            context.tr('主要 13F 机构/投资大师持仓背书', 'Top 13F Institutional & Guru Holders'),
                            style: const TextStyle(
                              color: CinemaColors.text,
                              fontSize: 12.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 8),
                          ...holders.take(8).map((h) => Container(
                                margin: const EdgeInsets.only(bottom: 6),
                                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                                decoration: BoxDecoration(
                                  color: CinemaColors.glassSubtle,
                                  borderRadius: BorderRadius.circular(10),
                                  border: Border.all(color: CinemaColors.border),
                                ),
                                child: Row(
                                  children: [
                                    Expanded(
                                      child: Text(
                                        text(h['name'], text(h['firm'])),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                          color: CinemaColors.text,
                                          fontSize: 12,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                    ),
                                    if (h['weightPct'] != null)
                                      Text(
                                        '${number(h['weightPct']).toStringAsFixed(2)}%',
                                        style: const TextStyle(
                                          color: CinemaColors.mintGlow,
                                          fontSize: 12,
                                          fontWeight: FontWeight.w700,
                                          fontFeatures: [FontFeature.tabularFigures()],
                                        ),
                                      ),
                                  ],
                                ),
                              )),
                        ],
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Tab 3 · Copycat Playbook & 13F Institutional Flows Hub (100% Free, Zero-Login).
class InvestmentCopycatHubPage extends StatefulWidget {
  const InvestmentCopycatHubPage({
    super.key,
    required this.api,
    required this.palette,
    required this.asOf,
    required this.isAuthenticated,
    required this.onOpenTickerSnapshot,
    required this.onExploreGuru,
    required this.onOpenPortfolioOrLogin,
    required this.insightsBuilder,
    this.initialSubTab = 'copycat',
    this.copycatSelection = const {},
    this.onCopycatSelection,
  });

  final ApiClient api;
  final Palette palette;
  final String asOf;
  final bool isAuthenticated;
  final ValueChanged<String> onOpenTickerSnapshot;
  final ValueChanged<String> onExploreGuru;
  final VoidCallback onOpenPortfolioOrLogin;
  final Widget Function(BuildContext context) insightsBuilder;
  final String initialSubTab; // 'copycat' | '13f'
  final Map<String, dynamic> copycatSelection;
  final ValueChanged<Map<String, dynamic>>? onCopycatSelection;

  @override
  State<InvestmentCopycatHubPage> createState() =>
      _InvestmentCopycatHubPageState();
}

class _InvestmentCopycatHubPageState extends State<InvestmentCopycatHubPage> {
  late String _subTab = widget.initialSubTab == '13f' ? '13f' : 'copycat';

  @override
  void initState() {
    super.initState();
    fireTelemetryEvent('copycat_view', tab: 'copycat', detail: _subTab);
  }

  @override
  void didUpdateWidget(covariant InvestmentCopycatHubPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.initialSubTab != widget.initialSubTab) {
      _subTab = widget.initialSubTab == '13f' ? '13f' : 'copycat';
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        CinemaGlassCard(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: Wrap(
            spacing: 10,
            runSpacing: 10,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  _subTabBtn(
                    'copycat',
                    Icons.auto_awesome_rounded,
                    context.tr('大师作业 · 80% QQQ + 20% Ex-QQQ', 'Copycat Playbook · 80/20'),
                  ),
                  _subTabBtn(
                    '13f',
                    Icons.account_balance_outlined,
                    context.tr('8,288 家 13F 机构共识', '8,288 13F Consensus'),
                  ),
                ],
              ),
              OutlinedButton.icon(
                key: const ValueKey('copycat-open-ticker-drawer'),
                style: OutlinedButton.styleFrom(
                  side: const BorderSide(color: CinemaColors.borderBright),
                  foregroundColor: CinemaColors.text,
                ),
                onPressed: () => showCinemaTickerSnapshotDrawer(
                  context,
                  api: widget.api,
                ),
                icon: const Icon(Icons.search_rounded, size: 16, color: CinemaColors.mintGlow),
                label: Text(
                  context.tr('搜个股快照 / 13F 背书 (⌘K)', 'Ticker Snapshot / 13F (⌘K)'),
                  style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        if (_subTab == 'copycat')
          GuruCopycatPlaybookPanel(
            api: widget.api,
            palette: widget.palette,
            asOf: widget.asOf,
            onCompany: widget.onOpenTickerSnapshot,
            onExploreGuru: widget.onExploreGuru,
            initialSelection: widget.copycatSelection,
            onSelection: widget.onCopycatSelection,
          )
        else
          widget.insightsBuilder(context),
        const SizedBox(height: 18),
        CinemaExecutionToolbox(
          isAuthenticated: widget.isAuthenticated,
          onOpenPortfolioOrLogin: widget.onOpenPortfolioOrLogin,
        ),
      ],
    );
  }

  Widget _subTabBtn(String key, IconData icon, String label) {
    final active = _subTab == key;
    return InkWell(
      key: ValueKey('copycat-subtab-$key'),
      borderRadius: BorderRadius.circular(10),
      onTap: () {
        setState(() => _subTab = key);
        fireTelemetryEvent('copycat_view', tab: 'copycat', detail: key);
      },
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: active
              ? CinemaColors.mint.withValues(alpha: 0.16)
              : CinemaColors.glassSubtle,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: active
                ? CinemaColors.mint.withValues(alpha: 0.55)
                : CinemaColors.border,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 15, color: active ? CinemaColors.mintGlow : CinemaColors.muted),
            const SizedBox(width: 6),
            Text(
              label,
              style: TextStyle(
                color: active ? CinemaColors.text : CinemaColors.muted,
                fontSize: 12,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
