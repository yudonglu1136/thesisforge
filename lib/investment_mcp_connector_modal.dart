part of 'main.dart';

/// Native Dark-Obsidian Cinema KV AI / MCP & OpenAPI Connector Modal.
/// Lets investors plug ThesisForge's live proprietary database directly into
/// Claude, ChatGPT Custom GPTs, or Cursor IDE — plus test all 8 MCP tools live!
Future<void> showCinemaMcpConnectorModal(
  BuildContext context, {
  required ApiClient api,
  String initialTab = 'claude',
  bool isAuthenticated = false,
  VoidCallback? onRequestLogin,
}) async {
  fireTelemetryEvent('mcp_modal_open', tab: 'mcp', detail: initialTab);
  await showDialog<void>(
    context: context,
    barrierColor: Colors.black.withValues(alpha: 0.76),
    builder: (dialogCtx) => _CinemaMcpConnectorDialog(
      api: api,
      initialTab: initialTab,
      isAuthenticated: isAuthenticated,
      onRequestLogin: onRequestLogin,
    ),
  );
}

class _CinemaMcpConnectorDialog extends StatefulWidget {
  const _CinemaMcpConnectorDialog({
    required this.api,
    this.initialTab = 'claude',
    this.isAuthenticated = false,
    this.onRequestLogin,
  });

  final ApiClient api;
  final String initialTab;
  final bool isAuthenticated;
  final VoidCallback? onRequestLogin;

  @override
  State<_CinemaMcpConnectorDialog> createState() =>
      _CinemaMcpConnectorDialogState();
}

class _CinemaMcpConnectorDialogState extends State<_CinemaMcpConnectorDialog> {
  static const String _mcpEndpoint = 'https://www.thesisforge.tech/mcp';
  static const String _openApiUrl = 'https://www.thesisforge.tech/openapi.json';
  static const String _llmsTxtUrl = 'https://www.thesisforge.tech/llms.txt';

  late String _tab = widget.initialTab;
  String? _copiedKey;
  Timer? _copiedResetTimer;

  // Personal Private Wealth MCP Key state
  bool _loadingKeyStatus = false;
  bool _mutatingKey = false;
  bool _hasPersonalKey = false;
  String? _keyPreview;
  String? _newlyGeneratedKey;
  String? _keyLastUsedAt;
  int _keyCallCount = 0;
  String? _keyError;

  // Live Playground state
  String _selectedTool = 'get_us_market_pulse';
  final TextEditingController _symbolCtrl = TextEditingController(text: 'NVDA');
  final TextEditingController _guruCtrl = TextEditingController(
    text: 'warren-buffett',
  );
  String _pulseScope = 'nasdaq100';
  bool _runningTool = false;
  bool _playgroundAutoRan = false;
  int? _lastLatencyMs;
  String? _toolResponseJson;
  String? _toolError;

  @override
  void initState() {
    super.initState();
    if (_tab == 'playground') {
      _playgroundAutoRan = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) unawaited(_runLiveTool());
      });
    } else if (_tab == 'private_key' && widget.isAuthenticated) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) unawaited(_loadPersonalKeyStatus());
      });
    }
  }

  Future<void> _loadPersonalKeyStatus() async {
    if (!widget.isAuthenticated) return;
    setState(() {
      _loadingKeyStatus = true;
      _keyError = null;
    });
    try {
      final res = await widget.api.getJson('/api/user/mcp-key');
      if (!mounted) return;
      setState(() {
        _loadingKeyStatus = false;
        _hasPersonalKey = res['hasKey'] == true;
        _keyPreview = res['keyPreview']?.toString();
        _keyLastUsedAt = res['lastUsedAt']?.toString();
        _keyCallCount = nullableNumber(res['callCount'])?.round() ?? 0;
      });
    } catch (err) {
      if (!mounted) return;
      setState(() {
        _loadingKeyStatus = false;
        _keyError = err.toString();
      });
    }
  }

  Future<void> _rotatePersonalKey() async {
    if (!widget.isAuthenticated || _mutatingKey) return;
    setState(() {
      _mutatingKey = true;
      _keyError = null;
    });
    try {
      final res = await widget.api.postJson('/api/user/mcp-key', const {});
      if (!mounted) return;
      setState(() {
        _mutatingKey = false;
        _hasPersonalKey = true;
        _newlyGeneratedKey = res['apiKey']?.toString();
        _keyPreview = res['keyPreview']?.toString();
        _keyLastUsedAt = null;
        _keyCallCount = 0;
      });
    } catch (err) {
      if (!mounted) return;
      setState(() {
        _mutatingKey = false;
        _keyError = err.toString();
      });
    }
  }

  Future<void> _revokePersonalKey() async {
    if (!widget.isAuthenticated || _mutatingKey) return;
    setState(() {
      _mutatingKey = true;
      _keyError = null;
    });
    try {
      await widget.api.deleteJson('/api/user/mcp-key');
      if (!mounted) return;
      setState(() {
        _mutatingKey = false;
        _hasPersonalKey = false;
        _newlyGeneratedKey = null;
        _keyPreview = null;
        _keyLastUsedAt = null;
        _keyCallCount = 0;
      });
    } catch (err) {
      if (!mounted) return;
      setState(() {
        _mutatingKey = false;
        _keyError = err.toString();
      });
    }
  }

  static const _toolDefs = <({String id, String zh, String en, String descZh, String descEn})>[
    (
      id: 'get_us_market_pulse',
      zh: '美股宏观脉搏',
      en: 'US Market Pulse',
      descZh: '实时 VIX、10Y TIPS、纳指/标普 ROIC、扣 SBC 净回购与四因子涨幅归因',
      descEn: 'Live VIX, 10Y TIPS, ROIC, ex-SBC Net Buyback & 4-factor attribution',
    ),
    (
      id: 'get_cta_futures_positioning',
      zh: 'DBMF×KMLM 持仓',
      en: 'CTA Positioning',
      descZh: '每日 DBMF 10 合约与 KMLM 22 合约多空权重、近期翻多/翻空信号',
      descEn: 'Daily DBMF 10 + KMLM 22 futures weights & recent direction flips',
    ),
    (
      id: 'get_stock_financials',
      zh: '美股 10 年财报',
      en: '10Y Financials',
      descZh: '8,185 家美股时点三表（营收/毛利/营业利润/FCF/SBC/现金负债）',
      descEn: 'PIT 3-statement annual & quarterly financials across 8,185 US stocks',
    ),
    (
      id: 'get_stock_dividends',
      zh: '股息率通道',
      en: 'Dividends',
      descZh: '历史股息率分位、3/5/10 年复合增速、连续派息年限与派息率',
      descEn: 'Yield channel percentile, 3/5/10Y dividend CAGR & payout safety',
    ),
    (
      id: 'get_stock_13f_and_gurus',
      zh: '13F 机构与大师',
      en: '13F & Gurus',
      descZh: '8,810 全市场 vs 2,223 主动机构持股比例变化 + 30 位大师持仓明细',
      descEn: '8,810 all vs 2,223 active 13F ownership + 30 superinvestor holders',
    ),
    (
      id: 'get_guru_portfolio',
      zh: '大师季报档案',
      en: 'Guru Dossier',
      descZh: '巴菲特、阿克曼、李录等 30 位传奇投资人最新 13F 前 15 重仓与增减仓',
      descEn: 'Latest 13F holdings, top buys/sells & turnover for 30 superinvestors',
    ),
    (
      id: 'simulate_fire_retirement',
      zh: '45 年退休压测',
      en: '45Y FIRE Engine',
      descZh: '50 年真指数 1 万次压测：稳健抗危机组合 vs 红利 SCHD vs 纯纳指存活率',
      descEn: '50Y real-index 10,000-path 45Y survival: Balanced Shield vs SCHD vs QQQ',
    ),
    (
      id: 'evaluate_deposit_plan',
      zh: '今日入金分流',
      en: 'Deposit Split',
      descZh: 'V5 生命周期风险转移 × 估值阀门算法，输出今日新增现金精确买入拆分',
      descEn: 'V5 Lifecycle Risk-Transfer x CTA Valve exact dollar deposit split',
    ),
    (
      id: 'get_my_wealth_cockpit',
      zh: '我的财富驾驶舱',
      en: 'My Wealth Cockpit',
      descZh: '【私有 Key】读取你的今年 NAV 达标线、入金完成度、I/W、加减杠杆与上盾指令（零券商凭证外泄）',
      descEn: '[Personal Key] Live annual NAV line, deposit pace, I/W, leverage & shield signals',
    ),
    (
      id: 'audit_my_holdings_13f',
      zh: '私人持仓 13F 体检',
      en: 'My Holdings 13F Audit',
      descZh: '【私有 Key】把你的真实股票持仓与 8,810 家 13F 主动机构与 30 位大师实时交叉体检',
      descEn: '[Personal Key] Cross-check your real holdings against active 13F managers & 30 gurus',
    ),
  ];

  @override
  void dispose() {
    _copiedResetTimer?.cancel();
    _symbolCtrl.dispose();
    _guruCtrl.dispose();
    super.dispose();
  }

  Future<void> _copyText(String key, String value, String toast) async {
    await Clipboard.setData(ClipboardData(text: value));
    if (!mounted) return;
    setState(() => _copiedKey = key);
    _copiedResetTimer?.cancel();
    _copiedResetTimer = Timer(const Duration(seconds: 2), () {
      if (mounted) setState(() => _copiedKey = null);
    });
    ScaffoldMessenger.maybeOf(context)?.showSnackBar(
      SnackBar(
        duration: const Duration(seconds: 2),
        content: Text(toast),
      ),
    );
  }

  Future<void> _runLiveTool() async {
    setState(() {
      _runningTool = true;
      _toolError = null;
    });
    final sw = Stopwatch()..start();
    try {
      final args = <String, dynamic>{};
      final sym = _symbolCtrl.text.trim().toUpperCase().replaceAll(
        RegExp(r'[^A-Z0-9.-]'),
        '',
      );
      if (_selectedTool == 'get_us_market_pulse') {
        args['scope'] = _pulseScope;
      } else if (_selectedTool == 'get_stock_financials') {
        args['symbol'] = sym.isNotEmpty ? sym : 'NVDA';
        args['frequency'] = 'annual';
        args['periods'] = 5;
      } else if (_selectedTool == 'get_stock_dividends' ||
          _selectedTool == 'get_stock_13f_and_gurus') {
        args['symbol'] = sym.isNotEmpty ? sym : 'NVDA';
      } else if (_selectedTool == 'get_guru_portfolio') {
        final gid = _guruCtrl.text.trim();
        if (gid.isNotEmpty) args['guruId'] = gid;
        args['topN'] = 10;
      } else if (_selectedTool == 'simulate_fire_retirement') {
        args['capitalUsd'] = 1500000;
        args['annualSpendUsd'] = 60000;
        args['taxMode'] = 'wht10';
        args['flexBearSpend'] = true;
      } else if (_selectedTool == 'evaluate_deposit_plan') {
        args['age'] = 37;
        args['targetRetireAge'] = 52;
        args['equityUsd'] = 300000;
        args['ctaUsd'] = 40000;
        args['depositAmountUsd'] = 10000;
      }

      final res = await widget.api.postJson('/api/public/mcp', {
        'jsonrpc': '2.0',
        'id': DateTime.now().millisecondsSinceEpoch,
        'method': 'tools/call',
        'params': {'name': _selectedTool, 'arguments': args},
      });
      sw.stop();
      final result = asMap(res['result']);
      final isErr = result['isError'] == true;
      final structured = result['structuredContent'];
      final formatted = structured != null
          ? const JsonEncoder.withIndent('  ').convert(structured)
          : const JsonEncoder.withIndent('  ').convert(res);
      if (!mounted) return;
      setState(() {
        _runningTool = false;
        _lastLatencyMs = sw.elapsedMilliseconds;
        _toolError = isErr ? formatted : null;
        _toolResponseJson = formatted;
      });
    } catch (err) {
      sw.stop();
      if (!mounted) return;
      setState(() {
        _runningTool = false;
        _lastLatencyMs = sw.elapsedMilliseconds;
        _toolError = err.toString();
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final screen = MediaQuery.sizeOf(context);
    final compact = screen.width < 680;

    return Dialog(
      key: const ValueKey('mcp-connector-modal'),
      backgroundColor: CinemaColors.bgDeep,
      insetPadding: EdgeInsets.symmetric(
        horizontal: compact ? 8 : 24,
        vertical: compact ? 10 : 18,
      ),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: const BorderSide(color: CinemaColors.borderBright, width: 1),
      ),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: 880,
          maxHeight: math.min(screen.height - 24, 790),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _buildHeader(compact),
            _buildEndpointStrip(compact),
            Padding(
              padding: EdgeInsets.fromLTRB(
                compact ? 12 : 20,
                12,
                compact ? 12 : 20,
                0,
              ),
              child: CinemaSegmentedTabs(
                selected: _tab,
                items: [
                  (
                    id: 'claude',
                    icon: Icons.auto_awesome_rounded,
                    label: compact
                        ? context.tr('Claude', 'Claude')
                        : context.tr('Claude 接入', 'Claude'),
                  ),
                  (
                    id: 'cursor',
                    icon: Icons.terminal_rounded,
                    label: compact
                        ? context.tr('Cursor', 'Cursor')
                        : context.tr('Cursor / IDE', 'Cursor / CLI'),
                  ),
                  (
                    id: 'chatgpt',
                    icon: Icons.api_rounded,
                    label: compact
                        ? context.tr('GPT', 'GPT')
                        : context.tr('ChatGPT GPT', 'ChatGPT API'),
                  ),
                  (
                    id: 'private_key',
                    icon: Icons.vpn_key_rounded,
                    label: compact
                        ? context.tr('私有Key', 'My Key')
                        : context.tr('私有财富 Key', 'Private Key'),
                  ),
                  (
                    id: 'playground',
                    icon: Icons.play_circle_outline_rounded,
                    label: compact
                        ? context.tr('在线实测', 'Live Test')
                        : context.tr('实测 10 工具', 'Live Playground'),
                  ),
                ],
                onSelected: (next) {
                  setState(() => _tab = next);
                  if (next == 'playground' && !_playgroundAutoRan && !_runningTool) {
                    _playgroundAutoRan = true;
                    unawaited(_runLiveTool());
                  } else if (next == 'private_key' && widget.isAuthenticated && !_loadingKeyStatus) {
                    unawaited(_loadPersonalKeyStatus());
                  }
                },
              ),
            ),
            Expanded(
              child: SingleChildScrollView(
                padding: EdgeInsets.fromLTRB(
                  compact ? 12 : 20,
                  14,
                  compact ? 12 : 20,
                  20,
                ),
                child: switch (_tab) {
                  'cursor' => _buildCursorTab(compact),
                  'chatgpt' => _buildChatGptTab(compact),
                  'private_key' => _buildPrivateKeyTab(compact),
                  'playground' => _buildPlaygroundTab(compact),
                  _ => _buildClaudeTab(compact),
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildHeader(bool compact) {
    return Container(
      padding: EdgeInsets.fromLTRB(
        compact ? 12 : 20,
        14,
        compact ? 8 : 14,
        12,
      ),
      decoration: const BoxDecoration(
        color: CinemaColors.surface1,
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
        border: Border(bottom: BorderSide(color: CinemaColors.border)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 34,
            height: 34,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: CinemaColors.mintGlow.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                color: CinemaColors.mintGlow.withValues(alpha: 0.45),
              ),
            ),
            child: const Icon(
              Icons.hub_outlined,
              size: 18,
              color: CinemaColors.mintGlow,
            ),
          ),
          const SizedBox(width: 11),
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
                      context.tr(
                        '将 ThesisForge 实时数据库接入你的 AI',
                        'Plug ThesisForge Live Data Into Your AI',
                      ),
                      style: TextStyle(
                        color: CinemaColors.text,
                        fontSize: compact ? 14.5 : 16.5,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -0.2,
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: CinemaColors.mintGlow.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(
                          color: CinemaColors.mintGlow.withValues(alpha: 0.45),
                        ),
                      ),
                      child: Text(
                        context.tr('免费 8 工具 + 私有财富 Key', '8 Free Tools + Private Key'),
                        style: const TextStyle(
                          color: CinemaColors.mintGlow,
                          fontSize: 10.5,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 3),
                Text(
                  context.tr(
                    '通过标准 Remote MCP 与 OpenAPI 3.1，让 Claude / ChatGPT / Cursor 直接查询 8,185 家美股财报、8,810 家 13F、30 位大师与 DBMF×KMLM 实时持仓。',
                    'Standard Remote MCP + OpenAPI 3.1 connecting Claude, ChatGPT & Cursor directly to 8,185 US stocks PIT financials, 8,810 13F filers, 30 gurus & daily DBMF x KMLM futures.',
                  ),
                  style: const TextStyle(
                    color: CinemaColors.muted,
                    fontSize: 12,
                    height: 1.4,
                  ),
                ),
              ],
            ),
          ),
          IconButton(
            key: const ValueKey('mcp-modal-close-btn'),
            onPressed: () => Navigator.of(context).pop(),
            icon: const Icon(
              Icons.close_rounded,
              color: CinemaColors.muted,
              size: 20,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildEndpointStrip(bool compact) {
    final copiedMcp = _copiedKey == 'mcp_url';
    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: compact ? 12 : 20,
        vertical: 10,
      ),
      decoration: const BoxDecoration(
        color: Color(0xFF0A1018),
        border: Border(bottom: BorderSide(color: CinemaColors.border)),
      ),
      child: Wrap(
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
              Text(
                context.tr('MCP 端点', 'MCP URL'),
                style: const TextStyle(
                  color: CinemaColors.faint,
                  fontSize: 11,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 0.4,
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                decoration: BoxDecoration(
                  color: CinemaColors.surface1,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(
                    color: CinemaColors.mintGlow.withValues(alpha: 0.35),
                  ),
                ),
                child: const SelectableText(
                  _mcpEndpoint,
                  style: TextStyle(
                    color: CinemaColors.mintGlow,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    fontFamily: 'monospace',
                  ),
                ),
              ),
              FilledButton.icon(
                key: const ValueKey('mcp-copy-endpoint-btn'),
                style: FilledButton.styleFrom(
                  backgroundColor: copiedMcp
                      ? CinemaColors.mint
                      : CinemaColors.mintGlow,
                  foregroundColor: const Color(0xFF04120D),
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  minimumSize: const Size(0, 30),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8),
                  ),
                ),
                onPressed: () => _copyText(
                  'mcp_url',
                  _mcpEndpoint,
                  context.tr('已复制 Remote MCP 端点地址', 'Copied Remote MCP URL'),
                ),
                icon: Icon(
                  copiedMcp ? Icons.check_rounded : Icons.copy_rounded,
                  size: 14,
                ),
                label: Text(
                  copiedMcp
                      ? context.tr('已复制', 'Copied')
                      : context.tr('复制 MCP 地址', 'Copy URL'),
                  style: const TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ],
          ),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              _miniCopyChip(
                keyId: 'llms_txt',
                label: '/llms.txt',
                value: _llmsTxtUrl,
                toast: context.tr('已复制 llms.txt 索引地址', 'Copied llms.txt URL'),
              ),
              _miniCopyChip(
                keyId: 'openapi_url',
                label: '/openapi.json',
                value: _openApiUrl,
                toast: context.tr(
                  '已复制 OpenAPI 3.1 规范地址',
                  'Copied OpenAPI 3.1 URL',
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _miniCopyChip({
    required String keyId,
    required String label,
    required String value,
    required String toast,
  }) {
    final copied = _copiedKey == keyId;
    return InkWell(
      borderRadius: BorderRadius.circular(7),
      onTap: () => _copyText(keyId, value, toast),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        decoration: BoxDecoration(
          color: CinemaColors.surface1,
          borderRadius: BorderRadius.circular(7),
          border: Border.all(
            color: copied ? CinemaColors.mintGlow : CinemaColors.border,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              copied ? Icons.check_rounded : Icons.link_rounded,
              size: 12,
              color: copied ? CinemaColors.mintGlow : CinemaColors.muted,
            ),
            const SizedBox(width: 4),
            Text(
              label,
              style: TextStyle(
                color: copied ? CinemaColors.mintGlow : CinemaColors.muted,
                fontSize: 11,
                fontWeight: FontWeight.w700,
                fontFamily: 'monospace',
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildClaudeTab(bool compact) {
    const claudeDesktopJson = '''{
  "mcpServers": {
    "thesisforge": {
      "command": "npx",
      "args": ["-y", "mcp-remote", "https://www.thesisforge.tech/mcp"]
    }
  }
}''';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        CinemaGlassCard(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                context.tr(
                  '方式 1 · Claude.ai 网页版 / App 一键直连（推荐）',
                  'Option 1 · Claude.ai Web & Mobile Remote Connector (Recommended)',
                ),
                style: const TextStyle(
                  color: CinemaColors.mintGlow,
                  fontSize: 13.5,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                context.tr(
                  '打开 Claude -> Settings -> Connectors -> Add custom connector -> 名称填 ThesisForge -> URL 粘贴 https://www.thesisforge.tech/mcp -> 保存即可直接对话调用 8 大美股实时量化工具。',
                  'In Claude, open Settings -> Connectors -> Add custom connector -> Name: ThesisForge -> Paste https://www.thesisforge.tech/mcp -> Save. All 8 live equity & 13F tools appear immediately.',
                ),
                style: const TextStyle(
                  color: CinemaColors.text,
                  fontSize: 12.5,
                  height: 1.5,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        _codeBlockCard(
          title: context.tr(
            '方式 2 · Claude Desktop 本地配置文件 (claude_desktop_config.json)',
            'Option 2 · Claude Desktop Config (claude_desktop_config.json)',
          ),
          code: claudeDesktopJson,
          copyKey: 'claude_desktop_json',
        ),
        const SizedBox(height: 14),
        _buildPowerPromptsSection(),
      ],
    );
  }

  Widget _buildCursorTab(bool compact) {
    const cliCmd =
        'claude mcp add --transport http thesisforge https://www.thesisforge.tech/mcp';
    const cursorJson = '''{
  "mcpServers": {
    "thesisforge": {
      "url": "https://www.thesisforge.tech/mcp"
    }
  }
}''';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _codeBlockCard(
          title: context.tr(
            'Claude Code 终端一行命令接入',
            'Claude Code One-Line CLI Setup',
          ),
          code: cliCmd,
          copyKey: 'claude_code_cli',
        ),
        const SizedBox(height: 12),
        _codeBlockCard(
          title: context.tr(
            'Cursor / Windsurf (.cursor/mcp.json)',
            'Cursor / Windsurf (.cursor/mcp.json)',
          ),
          code: cursorJson,
          copyKey: 'cursor_json',
        ),
        const SizedBox(height: 14),
        _buildToolsCatalogGrid(compact),
      ],
    );
  }

  Widget _buildChatGptTab(bool compact) {
    const gptPrompt =
        'Import OpenAPI 3.1 schema URL:\nhttps://www.thesisforge.tech/openapi.json\n\nAuthentication: None (public read-only endpoints, 100% free).';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        CinemaGlassCard(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                context.tr(
                  'ChatGPT Custom GPT / Actions 直接导入 OpenAPI 3.1',
                  'ChatGPT Custom GPT Actions via OpenAPI 3.1',
                ),
                style: const TextStyle(
                  color: CinemaColors.sky,
                  fontSize: 13.5,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                context.tr(
                  '在 ChatGPT 创建 GPT -> Configure -> Actions -> Create new action -> Import from URL -> 粘贴 https://www.thesisforge.tech/openapi.json，即可实时读取美股质量温度计、DBMF×KMLM 持仓、10 年财报、13F 机构流向与 FIRE 压测引擎。',
                  'In ChatGPT GPT Builder -> Configure -> Actions -> Import from URL -> paste https://www.thesisforge.tech/openapi.json. Your GPT gains direct read access to US macro quality, DBMF x KMLM futures, 10Y financials, 13F flows & FIRE engine.',
                ),
                style: const TextStyle(
                  color: CinemaColors.text,
                  fontSize: 12.5,
                  height: 1.5,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        _codeBlockCard(
          title: context.tr('OpenAPI 3.1 导入参数', 'OpenAPI 3.1 Import Config'),
          code: gptPrompt,
          copyKey: 'chatgpt_openapi',
        ),
        const SizedBox(height: 14),
        _buildPowerPromptsSection(),
      ],
    );
  }

  Widget _buildPrivateKeyTab(bool compact) {
    final activeKeyOrPlaceholder = _newlyGeneratedKey ?? '<YOUR_TF_LIVE_KEY>';
    final authClaudeDesktopJson = '''{
  "mcpServers": {
    "thesisforge": {
      "command": "npx",
      "args": [
        "-y",
        "mcp-remote",
        "https://www.thesisforge.tech/mcp",
        "--header",
        "Authorization:Bearer $activeKeyOrPlaceholder"
      ]
    }
  }
}''';
    final authCursorJson = '''{
  "mcpServers": {
    "thesisforge": {
      "url": "https://www.thesisforge.tech/mcp",
      "headers": {
        "Authorization": "Bearer $activeKeyOrPlaceholder"
      }
    }
  }
}''';
    final privatePrompt = context.tr(
      '调用 ThesisForge 的 get_my_wealth_cockpit 和 audit_my_holdings_13f：对照我今年 NAV 达标线和入金进度，结合 2,223 家主动基金与 30 位大师最新 13F 增减仓，指出我当前持仓最大的集中度风险，并告诉我本周该加仓、去杠杆还是补对冲。',
      'Call ThesisForge get_my_wealth_cockpit and audit_my_holdings_13f. Review my annual NAV target line & YTD deposit pace, cross-check my real holdings against 2,223 active 13F managers & 30 superinvestors, flag concentration risks, and summarize this week’s risk action.',
    );

    if (!widget.isAuthenticated) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          CinemaGlassCard(
            key: const ValueKey('mcp-private-key-guest-card'),
            accentBorder: CinemaColors.amber.withValues(alpha: 0.45),
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  context.tr(
                    '让 Claude 直接审计你的私人财富驾驶舱与真实持仓（零券商凭证外泄）',
                    'Let Claude Audit Your Live Wealth Cockpit & Holdings (Zero Broker Tokens Exposed)',
                  ),
                  style: const TextStyle(
                    color: CinemaColors.amber,
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  context.tr(
                    '免费登录后生成你专属的 Personal MCP API Key（tf_live_...），立刻解锁：① 限频提升至 240 次/分；② get_my_wealth_cockpit 实时查询今年 NAV 达标线与上盾信号；③ audit_my_holdings_13f 用 8,810 家机构与 30 位大师 13F 实时体检你的真实持仓。',
                    'Sign in free to mint a Personal MCP Key (tf_live_...) and unlock: (1) 240 req/min quota; (2) get_my_wealth_cockpit for live annual NAV line & shield signals; (3) audit_my_holdings_13f to cross-check your holdings against 8,810 13F filers & 30 gurus.',
                  ),
                  style: const TextStyle(
                    color: CinemaColors.text,
                    fontSize: 12.5,
                    height: 1.55,
                  ),
                ),
                const SizedBox(height: 14),
                FilledButton.icon(
                  key: const ValueKey('mcp-private-key-login-btn'),
                  style: FilledButton.styleFrom(
                    backgroundColor: CinemaColors.mintGlow,
                    foregroundColor: const Color(0xFF04120D),
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                  ),
                  onPressed: () {
                    Navigator.of(context).pop();
                    widget.onRequestLogin?.call();
                  },
                  icon: const Icon(Icons.login_rounded, size: 17),
                  label: Text(
                    context.tr('15 秒免费登录并生成专属 Key', 'Sign In Free to Generate Personal Key'),
                    style: const TextStyle(fontWeight: FontWeight.w800),
                  ),
                ),
              ],
            ),
          ),
        ],
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        CinemaGlassCard(
          key: const ValueKey('mcp-private-key-auth-card'),
          accentBorder: CinemaColors.mintGlow.withValues(alpha: 0.4),
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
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
                        context.tr('你的专属私有财富 MCP Key', 'Your Personal Wealth MCP API Key'),
                        style: const TextStyle(
                          color: CinemaColors.mintGlow,
                          fontSize: 13.5,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        _loadingKeyStatus
                            ? context.tr('正在读取密钥状态…', 'Loading key status...')
                            : _hasPersonalKey
                                ? context.tr(
                                    '当前有效：${_keyPreview ?? "tf_live_••••"} · 累计调用 $_keyCallCount 次 · 240 次/分${_keyLastUsedAt != null ? " · 最近调用 ${_keyLastUsedAt!.substring(0, 10)}" : ""}',
                                    'Active: ${_keyPreview ?? "tf_live_••••"} · $_keyCallCount calls · 240 req/min',
                                  )
                                : context.tr(
                                    '尚未生成密钥 · 点击右侧按钮立刻生成（仅展示一次，后端只存 SHA-256 哈希）',
                                    'No key yet · Click to generate (shown once; server stores SHA-256 hash only)',
                                  ),
                        style: const TextStyle(
                          color: CinemaColors.muted,
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: [
                      FilledButton.icon(
                        key: const ValueKey('mcp-generate-key-btn'),
                        style: FilledButton.styleFrom(
                          backgroundColor: CinemaColors.mintGlow,
                          foregroundColor: const Color(0xFF04120D),
                          padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 8),
                        ),
                        onPressed: _mutatingKey ? null : _rotatePersonalKey,
                        icon: const Icon(Icons.key_rounded, size: 15),
                        label: Text(
                          _hasPersonalKey
                              ? context.tr('重置生成新 Key', 'Rotate Key')
                              : context.tr('生成专属 Key', 'Generate Key'),
                          style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800),
                        ),
                      ),
                      if (_hasPersonalKey)
                        OutlinedButton(
                          key: const ValueKey('mcp-revoke-key-btn'),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: CinemaColors.coral,
                            side: BorderSide(color: CinemaColors.coral.withValues(alpha: 0.55)),
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                          ),
                          onPressed: _mutatingKey ? null : _revokePersonalKey,
                          child: Text(
                            context.tr('吊销', 'Revoke'),
                            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                          ),
                        ),
                    ],
                  ),
                ],
              ),
              if (_keyError != null) ...[
                const SizedBox(height: 8),
                Text(
                  _keyError!,
                  style: const TextStyle(color: CinemaColors.coral, fontSize: 11.5),
                ),
              ],
              if (_newlyGeneratedKey != null) ...[
                const SizedBox(height: 10),
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: CinemaColors.amber.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(9),
                    border: Border.all(color: CinemaColors.amber.withValues(alpha: 0.5)),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              context.tr(
                                '请立即复制保存（关闭窗口后不再明文显示）：',
                                'Copy now (shown only once for security):',
                              ),
                              style: const TextStyle(
                                color: CinemaColors.amber,
                                fontSize: 11,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            const SizedBox(height: 4),
                            SelectableText(
                              _newlyGeneratedKey!,
                              style: const TextStyle(
                                color: CinemaColors.text,
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                fontFamily: 'monospace',
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      FilledButton.tonal(
                        style: FilledButton.styleFrom(
                          backgroundColor: CinemaColors.amber.withValues(alpha: 0.2),
                          foregroundColor: CinemaColors.amber,
                        ),
                        onPressed: () => _copyText(
                          'new_personal_key',
                          _newlyGeneratedKey!,
                          context.tr('已复制专属 Personal MCP Key', 'Copied Personal MCP Key'),
                        ),
                        child: Text(
                          _copiedKey == 'new_personal_key'
                              ? context.tr('已复制', 'Copied')
                              : context.tr('复制 Key', 'Copy Key'),
                          style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 12),
        _codeBlockCard(
          title: context.tr(
            '带私有授权的 Claude Desktop 配置 (claude_desktop_config.json)',
            'Authenticated Claude Desktop Config (claude_desktop_config.json)',
          ),
          code: authClaudeDesktopJson,
          copyKey: 'auth_claude_json',
        ),
        const SizedBox(height: 10),
        _codeBlockCard(
          title: context.tr(
            '带私有授权的 Cursor / Windsurf 配置 (.cursor/mcp.json)',
            'Authenticated Cursor / Windsurf Config (.cursor/mcp.json)',
          ),
          code: authCursorJson,
          copyKey: 'auth_cursor_json',
        ),
        const SizedBox(height: 10),
        _codeBlockCard(
          title: context.tr(
            '一键复制发给 Claude：私人持仓 13F 体检与本周风控审计',
            'Paste into Claude: Personal Portfolio 13F & Weekly Risk Audit',
          ),
          code: privatePrompt,
          copyKey: 'auth_private_prompt',
        ),
      ],
    );
  }

  Widget _buildPlaygroundTab(bool compact) {
    final activeDef = _toolDefs.firstWhere(
      (t) => t.id == _selectedTool,
      orElse: () => _toolDefs.first,
    );
    final needsSymbol = _selectedTool == 'get_stock_financials' ||
        _selectedTool == 'get_stock_dividends' ||
        _selectedTool == 'get_stock_13f_and_gurus';
    final needsGuru = _selectedTool == 'get_guru_portfolio';
    final needsScope = _selectedTool == 'get_us_market_pulse';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: _toolDefs.map((t) {
            final active = t.id == _selectedTool;
            return InkWell(
              key: ValueKey('mcp-tool-chip-${t.id}'),
              borderRadius: BorderRadius.circular(8),
              onTap: () => setState(() => _selectedTool = t.id),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                decoration: BoxDecoration(
                  color: active
                      ? CinemaColors.mintGlow.withValues(alpha: 0.16)
                      : CinemaColors.surface1,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(
                    color: active ? CinemaColors.mintGlow : CinemaColors.border,
                  ),
                ),
                child: Text(
                  context.tr(t.zh, t.en),
                  style: TextStyle(
                    color: active ? CinemaColors.mintGlow : CinemaColors.muted,
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            );
          }).toList(),
        ),
        const SizedBox(height: 10),
        CinemaGlassCard(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          activeDef.id,
                          style: const TextStyle(
                            color: CinemaColors.mintGlow,
                            fontSize: 12.5,
                            fontWeight: FontWeight.w800,
                            fontFamily: 'monospace',
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          context.tr(activeDef.descZh, activeDef.descEn),
                          style: const TextStyle(
                            color: CinemaColors.muted,
                            fontSize: 11.5,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  FilledButton.icon(
                    key: const ValueKey('mcp-playground-run-btn'),
                    style: FilledButton.styleFrom(
                      backgroundColor: CinemaColors.mintGlow,
                      foregroundColor: const Color(0xFF04120D),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 9,
                      ),
                    ),
                    onPressed: _runningTool ? null : _runLiveTool,
                    icon: _runningTool
                        ? const SizedBox(
                            width: 13,
                            height: 13,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Color(0xFF04120D),
                            ),
                          )
                        : const Icon(Icons.play_arrow_rounded, size: 17),
                    label: Text(
                      context.tr('立即调用 /mcp', 'Run Live'),
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ],
              ),
              if (needsSymbol || needsGuru || needsScope) ...[
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    if (needsSymbol) ...[
                      SizedBox(
                        width: 110,
                        height: 32,
                        child: TextField(
                          controller: _symbolCtrl,
                          style: const TextStyle(
                            color: CinemaColors.text,
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                          ),
                          decoration: InputDecoration(
                            isDense: true,
                            filled: true,
                            fillColor: CinemaColors.surface2,
                            hintText: 'NVDA',
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 9,
                              vertical: 7,
                            ),
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(7),
                              borderSide: const BorderSide(
                                color: CinemaColors.border,
                              ),
                            ),
                          ),
                        ),
                      ),
                      for (final sym in const ['NVDA', 'AAPL', 'MSFT', 'COST'])
                        _quickParamChip(sym, () {
                          _symbolCtrl.text = sym;
                          unawaited(_runLiveTool());
                        }),
                    ],
                    if (needsGuru) ...[
                      SizedBox(
                        width: 160,
                        height: 32,
                        child: TextField(
                          controller: _guruCtrl,
                          style: const TextStyle(
                            color: CinemaColors.text,
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                          ),
                          decoration: InputDecoration(
                            isDense: true,
                            filled: true,
                            fillColor: CinemaColors.surface2,
                            hintText: context.tr('例如 warren-buffett', 'e.g. warren-buffett'),
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 9,
                              vertical: 7,
                            ),
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(7),
                              borderSide: const BorderSide(
                                color: CinemaColors.border,
                              ),
                            ),
                          ),
                        ),
                      ),
                      for (final g in const [
                        ('巴菲特', 'warren-buffett'),
                        ('阿克曼', 'bill-ackman'),
                        ('李录', 'li-lu'),
                      ])
                        _quickParamChip(g.$1, () {
                          _guruCtrl.text = g.$2;
                          unawaited(_runLiveTool());
                        }),
                    ],
                    if (needsScope)
                      for (final sc in const [
                        ('纳斯达克100', 'nasdaq100'),
                        ('标普500', 'sp500'),
                        ('全美股', 'all_us'),
                      ])
                        _quickParamChip(sc.$1, () {
                          setState(() => _pulseScope = sc.$2);
                          unawaited(_runLiveTool());
                        }, active: _pulseScope == sc.$2),
                  ],
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 10),
        if (_toolResponseJson != null || _toolError != null)
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: const Color(0xFF070B11),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                color: _toolError != null
                    ? CinemaColors.coral.withValues(alpha: 0.5)
                    : CinemaColors.mintGlow.withValues(alpha: 0.35),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Text(
                      _toolError != null
                          ? 'MCP Error'
                          : 'JSON-RPC 2.0 · 200 OK · ${_lastLatencyMs ?? 0} ms',
                      style: TextStyle(
                        color: _toolError != null
                            ? CinemaColors.coral
                            : CinemaColors.mintGlow,
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                        fontFamily: 'monospace',
                      ),
                    ),
                    const Spacer(),
                    if (_toolResponseJson != null)
                      TextButton.icon(
                        style: TextButton.styleFrom(
                          foregroundColor: CinemaColors.sky,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 2,
                          ),
                          minimumSize: Size.zero,
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        ),
                        onPressed: () => _copyText(
                          'playground_json',
                          _toolResponseJson!,
                          context.tr('已复制实盘 JSON 返回', 'Copied live JSON response'),
                        ),
                        icon: const Icon(Icons.copy_rounded, size: 13),
                        label: Text(
                          context.tr('复制 JSON', 'Copy JSON'),
                          style: const TextStyle(fontSize: 11),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 8),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxHeight: 280),
                  child: SingleChildScrollView(
                    child: SelectableText(
                      (_toolResponseJson ?? _toolError ?? '').length > 5000
                          ? '${(_toolResponseJson ?? _toolError ?? '').substring(0, 5000)}\n… (truncated for display)'
                          : (_toolResponseJson ?? _toolError ?? ''),
                      style: const TextStyle(
                        color: CinemaColors.text,
                        fontSize: 11.5,
                        height: 1.45,
                        fontFamily: 'monospace',
                      ),
                    ),
                  ),
                ),
              ],
            ),
          )
        else
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: CinemaColors.surface1,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: CinemaColors.border),
            ),
            child: Text(
              context.tr(
                '点击上方「立即调用 /mcp」，浏览器将直接向 POST /api/public/mcp 发送标准 JSON-RPC 2.0 请求，验证 Claude 与 Cursor 实际读到的实盘数据。',
                'Click "Run Live" above to send a real JSON-RPC 2.0 tools/call request to POST /api/public/mcp and inspect the exact structured payload Claude receives.',
              ),
              style: const TextStyle(
                color: CinemaColors.muted,
                fontSize: 12,
                height: 1.5,
              ),
            ),
          ),
      ],
    );
  }

  Widget _quickParamChip(
    String label,
    VoidCallback onTap, {
    bool active = false,
  }) {
    return InkWell(
      borderRadius: BorderRadius.circular(6),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        decoration: BoxDecoration(
          color: active
              ? CinemaColors.sky.withValues(alpha: 0.2)
              : CinemaColors.surface2,
          borderRadius: BorderRadius.circular(6),
          border: Border.all(
            color: active ? CinemaColors.sky : CinemaColors.border,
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

  Widget _codeBlockCard({
    required String title,
    required String code,
    required String copyKey,
  }) {
    final copied = _copiedKey == copyKey;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFF070B11),
        borderRadius: BorderRadius.circular(11),
        border: Border.all(color: CinemaColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  title,
                  style: const TextStyle(
                    color: CinemaColors.muted,
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              TextButton.icon(
                style: TextButton.styleFrom(
                  foregroundColor: copied
                      ? CinemaColors.mintGlow
                      : CinemaColors.sky,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3,
                  ),
                  minimumSize: Size.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                onPressed: () => _copyText(
                  copyKey,
                  code,
                  context.tr('已复制配置代码', 'Copied config snippet'),
                ),
                icon: Icon(
                  copied ? Icons.check_rounded : Icons.copy_rounded,
                  size: 13,
                ),
                label: Text(
                  copied
                      ? context.tr('已复制', 'Copied')
                      : context.tr('复制', 'Copy'),
                  style: const TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          SelectableText(
            code,
            style: const TextStyle(
              color: CinemaColors.mintGlow,
              fontSize: 12,
              height: 1.45,
              fontFamily: 'monospace',
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPowerPromptsSection() {
    final prompts = <({String id, String titleZh, String titleEn, String promptZh, String promptEn})>[
      (
        id: 'p_nvda',
        titleZh: '① 查个股硬基本面 + 13F 机构流向',
        titleEn: '1. Deep Stock Financials + 13F Flow',
        promptZh:
            '用 ThesisForge MCP 拉取 NVDA 近 5 年真实财报和最新 13F 机构/大师持仓，判断高估值下自由现金流利润率与主动基金是否在兑现筹码，并给出 3 个必须盯紧的季报指标。',
        promptEn:
            'Use ThesisForge MCP to fetch NVDA 5-year financials and latest 13F active institutional & guru ownership. Evaluate FCF margin sustainability and whether active managers are trimming.',
      ),
      (
        id: 'p_macro',
        titleZh: '② 每日宏观温度 + CTA 仓位联动',
        titleEn: '2. Daily Macro Quality + DBMF/KMLM CTA',
        promptZh:
            '调用 ThesisForge 的 get_us_market_pulse 和 get_cta_futures_positioning，对照当前纳指扣 SBC 净回购率、10 年 TIPS 实际利率和 DBMF/KMLM 股指多空仓位，判断今天适合加仓成长股还是补对冲。',
        promptEn:
            'Call ThesisForge get_us_market_pulse and get_cta_futures_positioning. Compare NDX ex-SBC net buyback yield, 10Y TIPS real yield, and DBMF/KMLM equity positioning to judge risk posture today.',
      ),
      (
        id: 'p_fire',
        titleZh: '③ 家庭 45 年退休压力测试',
        titleEn: '3. 45-Year Family FIRE Stress Test',
        promptZh:
            '调用 ThesisForge simulate_fire_retirement，帮我测算初始本金 150 万美元、每年花 6 万美元（10% 股息税）下，稳健抗危机组合 vs 高息红利 SCHD vs 纯纳指的 45 年存活率差异，并给出一份抗股灾配置清单。',
        promptEn:
            'Use ThesisForge simulate_fire_retirement for \$1.5M nest egg and \$60k/yr spend (10% WHT). Compare Balanced Shield vs SCHD vs 100% QQQ 45-year survival and outline a crash-proof withdrawal plan.',
      ),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          context.tr(
            '接入后直接问 Claude（点击一键复制高阶投研提示词）',
            'Ready-to-Use Investor Prompts (Click to Copy)',
          ),
          style: const TextStyle(
            color: CinemaColors.text,
            fontSize: 13,
            fontWeight: FontWeight.w800,
          ),
        ),
        const SizedBox(height: 8),
        for (final p in prompts) ...[
          InkWell(
            borderRadius: BorderRadius.circular(10),
            onTap: () => _copyText(
              p.id,
              context.tr(p.promptZh, p.promptEn),
              context.tr('已复制提示词，直接发给 Claude！', 'Prompt copied for Claude!'),
            ),
            child: Container(
              margin: const EdgeInsets.only(bottom: 8),
              padding: const EdgeInsets.all(11),
              decoration: BoxDecoration(
                color: CinemaColors.surface1,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: _copiedKey == p.id
                      ? CinemaColors.mintGlow
                      : CinemaColors.border,
                ),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          context.tr(p.titleZh, p.titleEn),
                          style: const TextStyle(
                            color: CinemaColors.sky,
                            fontSize: 12,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          context.tr(p.promptZh, p.promptEn),
                          style: const TextStyle(
                            color: CinemaColors.muted,
                            fontSize: 11.5,
                            height: 1.45,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Icon(
                    _copiedKey == p.id
                        ? Icons.check_circle_rounded
                        : Icons.copy_rounded,
                    size: 16,
                    color: _copiedKey == p.id
                        ? CinemaColors.mintGlow
                        : CinemaColors.faint,
                  ),
                ],
              ),
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildToolsCatalogGrid(bool compact) {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: _toolDefs.map((t) {
        return Container(
          width: compact ? double.infinity : 408,
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: CinemaColors.surface1,
            borderRadius: BorderRadius.circular(9),
            border: Border.all(color: CinemaColors.border),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                t.id,
                style: const TextStyle(
                  color: CinemaColors.mintGlow,
                  fontSize: 11.5,
                  fontWeight: FontWeight.w800,
                  fontFamily: 'monospace',
                ),
              ),
              const SizedBox(height: 3),
              Text(
                context.tr(t.descZh, t.descEn),
                style: const TextStyle(
                  color: CinemaColors.muted,
                  fontSize: 11.5,
                  height: 1.35,
                ),
              ),
            ],
          ),
        );
      }).toList(),
    );
  }
}
