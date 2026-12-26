part of 'main.dart';

/// Canonical Dark-Obsidian Cinema KV (`v7.3`) design tokens shared across all 4
/// zero-login open-terminal tabs (Desktop & Mobile parity).
class CinemaColors {
  static const Color bgDeep = Color(0xFF06090E);
  static const Color canvas = bgDeep;
  static const Color bgMid = Color(0xFF0B121C);
  static const Color bgBottom = Color(0xFF04070C);
  static const Color glass = Color(0xF20D141E);
  static const Color surface1 = Color(0xFF0D141E);
  static const Color glassElevated = Color(0xF5131D2B);
  static const Color surface2 = Color(0xFF131D2B);
  static const Color glassSubtle = Color(0xCC090E16);
  static const Color border = Color(0x13FFFFFF);
  static const Color borderBright = Color(0x24FFFFFF);
  static const Color grid = Color(0x0782AFDC);
  static const Color text = Color(0xFFEDF2F7);
  static const Color muted = Color(0xFF9BA9B9);
  static const Color faint = Color(0xFF748599);
  static const Color mint = Color(0xFF80C6A8);
  static const Color mintGlow = Color(0xFF5CE0B5);
  static const Color sky = Color(0xFF7DB8F0);
  static const Color amber = Color(0xFFF2BC60);
  static const Color lilac = Color(0xFFB8A1EA);
  static const Color coral = Color(0xFFEC7B8A);
  static const Color coralAlert = Color(0xFFFF6B81);
}

/// Human-friendly Wilkinson / Heckbert 1-2-2.5-5 nice-ticks calculator.
class CinemaNiceScale {
  const CinemaNiceScale({
    required this.min,
    required this.max,
    required this.step,
    required this.ticks,
  });

  final double min;
  final double max;
  final double step;
  final List<double> ticks;
}

CinemaNiceScale computeCinemaNiceScale(
  double rawMin,
  double rawMax, {
  int targetTicks = 5,
}) {
  var lo = rawMin;
  var hi = rawMax;
  if (!lo.isFinite || !hi.isFinite) {
    return const CinemaNiceScale(min: 0, max: 100, step: 25, ticks: [0, 25, 50, 75, 100]);
  }
  if ((hi - lo).abs() < 1e-9) {
    final pad = lo == 0 ? 1.0 : lo.abs() * 0.15;
    lo -= pad;
    hi += pad;
  }
  final span = hi - lo;
  final roughStep = span / math.max(2, targetTicks - 1);
  final mag = math.pow(10, (math.log(roughStep) / math.ln10).floor()).toDouble();
  final residual = roughStep / mag;
  final double niceNorm = residual <= 1.2
      ? 1.0
      : residual <= 2.2
          ? 2.0
          : residual <= 3.0
              ? 2.5
              : residual <= 6.0
                  ? 5.0
                  : 10.0;
  final step = niceNorm * mag;
  final niceMin = (lo / step).floor() * step;
  final niceMax = (hi / step).ceil() * step;
  final ticks = <double>[];
  for (var v = niceMin; v <= niceMax + step * 0.01; v += step) {
    final rounded = (v.abs() < step * 1e-6) ? 0.0 : v;
    ticks.add(rounded);
    if (ticks.length > 10) break;
  }
  return CinemaNiceScale(min: niceMin, max: niceMax, step: step, ticks: ticks);
}

/// Format large market caps cleanly (`$3.75T`, `$342B`, `$850M`).
String formatCinemaMarketCap(double? billions) {
  if (billions == null || !billions.isFinite || billions <= 0) return '—';
  if (billions >= 1000) return '\$${(billions / 1000).toStringAsFixed(2)}T';
  if (billions >= 10) return '\$${_commaFormat(billions, decimals: 0)}B';
  if (billions >= 1) return '\$${billions.toStringAsFixed(1)}B';
  return '\$${(billions * 1000).toStringAsFixed(0)}M';
}

/// Format an integer with thousands commas (`5,969`).
String formatCinemaInt(num? value) {
  if (value == null || !value.isFinite) return '—';
  return _commaFormat(value.roundToDouble(), decimals: 0);
}

/// Format dollar amount in USD (`$12.4B`, `$840M`, `$42.5k`) for financial statements.
String formatCinemaStatementUsd(double? rawUsd, {bool signed = false}) {
  if (rawUsd == null || !rawUsd.isFinite) return '—';
  final sign = rawUsd < 0 ? '-' : (signed && rawUsd > 0 ? '+' : '');
  final abs = rawUsd.abs();
  if (abs >= 1e12) return '$sign\$${(abs / 1e12).toStringAsFixed(2)}T';
  if (abs >= 1e9) return '$sign\$${(abs / 1e9).toStringAsFixed(abs >= 100e9 ? 1 : 2)}B';
  if (abs >= 1e6) return '$sign\$${(abs / 1e6).toStringAsFixed(abs >= 100e6 ? 0 : 1)}M';
  if (abs >= 1e3) return '$sign\$${(abs / 1e3).toStringAsFixed(0)}k';
  return '$sign\$${abs.toStringAsFixed(0)}';
}

/// Draw an opaque pill callout anchored to a horizontal reference line so text NEVER collides with dashed lines.
void paintCinemaRefPill(
  Canvas canvas,
  String textStr,
  Offset anchorTopLeft,
  Color accent, {
  double fontSize = 9.5,
}) {
  final tp = TextPainter(
    text: TextSpan(
      text: textStr,
      style: TextStyle(
        color: accent,
        fontSize: fontSize,
        fontWeight: FontWeight.w700,
        fontFeatures: const [FontFeature.tabularFigures()],
      ),
    ),
    textDirection: TextDirection.ltr,
  )..layout();
  final rect = RRect.fromRectAndRadius(
    Rect.fromLTWH(anchorTopLeft.dx, anchorTopLeft.dy, tp.width + 10, tp.height + 4),
    const Radius.circular(5),
  );
  canvas.drawRRect(rect, Paint()..color = const Color(0xF50D141E));
  canvas.drawRRect(
    rect,
    Paint()
      ..color = accent.withValues(alpha: 0.45)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.85,
  );
  tp.paint(canvas, Offset(anchorTopLeft.dx + 5, anchorTopLeft.dy + 2));
}

/// Snowball-inspired sleek horizontal Pill Tag Bar (`Overview | Allocation | Holdings | Income`).
/// High-contrast crisp off-white active pill on dark obsidian canvas; zero clunky nested boxes.
class CinemaSegmentedTabs extends StatelessWidget {
  const CinemaSegmentedTabs({
    super.key,
    required this.selected,
    required this.items,
    required this.onSelected,
  });

  final String selected;
  final List<({String id, IconData icon, String label})> items;
  final ValueChanged<String> onSelected;

  @override
  Widget build(BuildContext context) {
    final compact = MediaQuery.sizeOf(context).width < 720;
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      physics: const BouncingScrollPhysics(),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (int i = 0; i < items.length; i++) ...[
            if (i > 0) const SizedBox(width: 8),
            Builder(
              builder: (_) {
                final item = items[i];
                final active = item.id == selected;
                return InkWell(
                  key: ValueKey('seg-tab-${item.id}'),
                  borderRadius: BorderRadius.circular(11),
                  onTap: () => onSelected(item.id),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 160),
                    curve: Curves.easeOutCubic,
                    height: compact ? 35 : 36,
                    padding: EdgeInsets.symmetric(
                      horizontal: compact ? 13 : 14,
                    ),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: active
                          ? const Color(0xFFEDF2F7)
                          : const Color(0xFF131B26),
                      borderRadius: BorderRadius.circular(11),
                      border: Border.all(
                        color: active
                            ? const Color(0xFFEDF2F7)
                            : Colors.white.withValues(alpha: 0.06),
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (!compact) ...[
                          Icon(
                            item.icon,
                            size: 14,
                            color: active
                                ? const Color(0xFF070C12)
                                : CinemaColors.muted,
                          ),
                          const SizedBox(width: 6),
                        ],
                        Text(
                          item.label,
                          maxLines: 1,
                          style: TextStyle(
                            color: active
                                ? const Color(0xFF070C12)
                                : CinemaColors.muted,
                            fontSize: compact ? 12.5 : 12.5,
                            fontWeight: active ? FontWeight.w800 : FontWeight.w600,
                            letterSpacing: -0.1,
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ],
        ],
      ),
    );
  }
}

/// Snowball-style clean flat hairline key-value row (zero nested card borders).
class CinemaFlatMetricRow extends StatelessWidget {
  const CinemaFlatMetricRow({
    super.key,
    required this.label,
    required this.value,
    this.valueColor = CinemaColors.text,
    this.badge,
    this.badgeColor,
    this.dotColor,
    this.showDivider = true,
    this.onTap,
  });

  final String label;
  final String value;
  final Color valueColor;
  final String? badge;
  final Color? badgeColor;
  final Color? dotColor;
  final bool showDivider;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final row = Container(
      padding: const EdgeInsets.symmetric(vertical: 10),
      decoration: showDivider
          ? BoxDecoration(
              border: Border(
                bottom: BorderSide(
                  color: Colors.white.withValues(alpha: 0.06),
                  width: 0.8,
                ),
              ),
            )
          : null,
      child: Row(
        children: [
          if (dotColor != null) ...[
            Container(
              width: 8,
              height: 8,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(color: dotColor!, width: 2),
              ),
            ),
            const SizedBox(width: 9),
          ],
          Expanded(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: CinemaColors.muted,
                fontSize: 13,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
          const SizedBox(width: 10),
          Flexible(
            flex: 0,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  value,
                  style: TextStyle(
                    color: valueColor,
                    fontSize: 13.5,
                    fontWeight: FontWeight.w800,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
                if (badge != null && badge!.isNotEmpty) ...[
                  const SizedBox(width: 6),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    decoration: BoxDecoration(
                      color: (badgeColor ?? valueColor).withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      badge!,
                      style: TextStyle(
                        color: badgeColor ?? valueColor,
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ),
                ],
                if (onTap != null) ...[
                  const SizedBox(width: 4),
                  const Icon(
                    Icons.chevron_right_rounded,
                    size: 16,
                    color: CinemaColors.faint,
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
    if (onTap == null) return row;
    return InkWell(
      borderRadius: BorderRadius.circular(8),
      onTap: onTap,
      child: row,
    );
  }
}

/// Snowball-style sleek full-width "Ask AI about your portfolio >" pill bar.
class CinemaAskAiBanner extends StatelessWidget {
  const CinemaAskAiBanner({
    super.key,
    required this.label,
    this.subtitle,
    required this.onTap,
  });

  final String label;
  final String? subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      key: const ValueKey('wealth-ask-ai-banner'),
      borderRadius: BorderRadius.circular(14),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 13),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: [
              CinemaColors.lilac.withValues(alpha: 0.09),
              CinemaColors.mintGlow.withValues(alpha: 0.06),
            ],
            begin: Alignment.centerLeft,
            end: Alignment.centerRight,
          ),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: CinemaColors.lilac.withValues(alpha: 0.42),
            width: 1,
          ),
        ),
        child: Row(
          children: [
            const Icon(
              Icons.auto_awesome_rounded,
              size: 18,
              color: CinemaColors.lilac,
            ),
            const SizedBox(width: 11),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    label,
                    style: const TextStyle(
                      color: CinemaColors.text,
                      fontSize: 13.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  if (subtitle != null && subtitle!.isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Text(
                      subtitle!,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: CinemaColors.muted,
                        fontSize: 11,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const Icon(
              Icons.chevron_right_rounded,
              size: 19,
              color: CinemaColors.lilac,
            ),
          ],
        ),
      ),
    );
  }
}

class CinemaDonutSlice {
  const CinemaDonutSlice({
    required this.id,
    required this.label,
    required this.subtitle,
    required this.valueUsd,
    required this.pct,
    required this.color,
  });

  final String id;
  final String label;
  final String subtitle;
  final double valueUsd;
  final double pct;
  final Color color;
}

/// Snowball-style clean Diversification Donut Ring + thin colored fill progress rows
/// with full interactive slice & row hover inspection.
class CinemaDonutAllocationView extends StatefulWidget {
  const CinemaDonutAllocationView({
    super.key,
    required this.slices,
    required this.centerTitle,
    required this.centerValue,
    required this.formatMoney,
    this.onSliceTap,
    this.initialVisibleRows = 12,
  });

  final List<CinemaDonutSlice> slices;
  final String centerTitle;
  final String centerValue;
  final String Function(double usd) formatMoney;
  final ValueChanged<CinemaDonutSlice>? onSliceTap;
  final int initialVisibleRows;

  @override
  State<CinemaDonutAllocationView> createState() =>
      _CinemaDonutAllocationViewState();
}

class _CinemaDonutAllocationViewState extends State<CinemaDonutAllocationView> {
  int? _hoveredIndex;
  bool _expanded = false;

  int? _hitTestSlice(Offset localPos, double boxSize) {
    final center = Offset(boxSize / 2, boxSize / 2);
    final dx = localPos.dx - center.dx;
    final dy = localPos.dy - center.dy;
    final dist = math.sqrt(dx * dx + dy * dy);
    final ringRadius = boxSize * 0.34;
    if (dist < ringRadius - 24 || dist > ringRadius + 28) return null;

    final total = widget.slices.fold<double>(
      0,
      (s, e) => s + math.max(0, e.pct),
    );
    if (total <= 0) return null;

    var angle = math.atan2(dy, dx) + math.pi / 2;
    if (angle < 0) angle += math.pi * 2;
    var cursor = 0.0;
    for (var i = 0; i < widget.slices.length; i++) {
      final frac = (math.max(0, widget.slices[i].pct) / total).clamp(0.0, 1.0);
      final sweep = frac * math.pi * 2;
      if (angle >= cursor && angle <= cursor + sweep) {
        return i;
      }
      cursor += sweep;
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final compact = MediaQuery.sizeOf(context).width < 760;
    final boxSize = compact ? 236.0 : 264.0;
    final activeIdx =
        _hoveredIndex != null &&
            _hoveredIndex! >= 0 &&
            _hoveredIndex! < widget.slices.length
        ? _hoveredIndex
        : null;
    final activeSlice = activeIdx != null ? widget.slices[activeIdx] : null;

    final donut = SizedBox(
      width: boxSize,
      height: boxSize,
      child: MouseRegion(
        cursor: activeSlice != null
            ? SystemMouseCursors.click
            : SystemMouseCursors.basic,
        onHover: (e) {
          final hit = _hitTestSlice(e.localPosition, boxSize);
          if (hit != _hoveredIndex) setState(() => _hoveredIndex = hit);
        },
        onExit: (_) {
          if (_hoveredIndex != null) setState(() => _hoveredIndex = null);
        },
        child: GestureDetector(
          onTapDown: (e) {
            final hit = _hitTestSlice(e.localPosition, boxSize);
            setState(() => _hoveredIndex = hit);
            if (hit != null && widget.onSliceTap != null) {
              widget.onSliceTap!(widget.slices[hit]);
            }
          },
          child: Stack(
            alignment: Alignment.center,
            children: [
              CustomPaint(
                size: Size(boxSize, boxSize),
                painter: _CinemaDonutRingPainter(
                  slices: widget.slices,
                  hoveredIndex: activeIdx,
                ),
              ),
              SizedBox(
                width: boxSize * 0.48,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      activeSlice != null
                          ? activeSlice.label
                          : widget.centerTitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: activeSlice != null
                            ? activeSlice.color
                            : CinemaColors.faint,
                        fontSize: activeSlice != null ? 12.5 : 11,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      activeSlice != null
                          ? widget.formatMoney(activeSlice.valueUsd)
                          : widget.centerValue,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: CinemaColors.text,
                        fontSize: 17.5,
                        fontWeight: FontWeight.w900,
                        fontFeatures: [FontFeature.tabularFigures()],
                      ),
                    ),
                    if (activeSlice != null) ...[
                      const SizedBox(height: 2),
                      Text(
                        '${activeSlice.pct.toStringAsFixed(1)}%',
                        style: const TextStyle(
                          color: CinemaColors.muted,
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                          fontFeatures: [FontFeature.tabularFigures()],
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );

    final totalCount = widget.slices.length;
    final canCollapse = totalCount > widget.initialVisibleRows;
    final visibleCount = (!canCollapse || _expanded)
        ? totalCount
        : widget.initialVisibleRows;
    final hiddenCount = math.max(0, totalCount - visibleCount);
    final isZh = context.language == AppLanguage.zh;

    final listRows = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var i = 0; i < visibleCount; i++)
          Builder(
            builder: (_) {
              final s = widget.slices[i];
              final isHovered = activeIdx == i;
              return MouseRegion(
                onEnter: (_) => setState(() => _hoveredIndex = i),
                onExit: (_) {
                  if (_hoveredIndex == i) setState(() => _hoveredIndex = null);
                },
                child: InkWell(
                  borderRadius: BorderRadius.circular(10),
                  onTap: widget.onSliceTap == null
                      ? null
                      : () => widget.onSliceTap!(s),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 120),
                    padding: const EdgeInsets.symmetric(
                      vertical: 9,
                      horizontal: 8,
                    ),
                    decoration: BoxDecoration(
                      color: isHovered
                          ? s.color.withValues(alpha: 0.10)
                          : Colors.transparent,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: isHovered
                            ? s.color.withValues(alpha: 0.36)
                            : Colors.transparent,
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            Container(
                              width: isHovered ? 9 : 7,
                              height: isHovered ? 9 : 7,
                              decoration: BoxDecoration(
                                color: s.color,
                                shape: BoxShape.circle,
                              ),
                            ),
                            const SizedBox(width: 8),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 6,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: isHovered
                                    ? s.color.withValues(alpha: 0.18)
                                    : const Color(0xFF161E2B),
                                borderRadius: BorderRadius.circular(5),
                              ),
                              child: Text(
                                s.label,
                                style: const TextStyle(
                                  color: CinemaColors.text,
                                  fontSize: 11,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                s.subtitle,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: isHovered
                                      ? CinemaColors.text
                                      : CinemaColors.muted,
                                  fontSize: 12.5,
                                  fontWeight: isHovered
                                      ? FontWeight.w600
                                      : FontWeight.w500,
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Text(
                              widget.formatMoney(s.valueUsd),
                              style: const TextStyle(
                                color: CinemaColors.text,
                                fontSize: 13,
                                fontWeight: FontWeight.w700,
                                fontFeatures: [FontFeature.tabularFigures()],
                              ),
                            ),
                            const SizedBox(width: 8),
                            SizedBox(
                              width: 52,
                              child: Text(
                                '${s.pct.toStringAsFixed(1)}%',
                                textAlign: TextAlign.right,
                                style: TextStyle(
                                  color: isHovered
                                      ? s.color
                                      : CinemaColors.text,
                                  fontSize: 13,
                                  fontWeight: FontWeight.w800,
                                  fontFeatures: const [
                                    FontFeature.tabularFigures(),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 7),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(999),
                          child: SizedBox(
                            height: isHovered ? 5.5 : 4.5,
                            child: Stack(
                              children: [
                                Container(
                                  color: Colors.white.withValues(alpha: 0.06),
                                ),
                                FractionallySizedBox(
                                  widthFactor: (s.pct / 100.0).clamp(0.01, 1.0),
                                  child: Container(
                                    decoration: BoxDecoration(
                                      color: s.color,
                                      borderRadius: BorderRadius.circular(999),
                                    ),
                                  ),
                                ),
                              ],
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
        if (canCollapse) ...[
          const SizedBox(height: 8),
          InkWell(
            borderRadius: BorderRadius.circular(10),
            onTap: () => setState(() => _expanded = !_expanded),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.04),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: CinemaColors.border),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    _expanded
                        ? (isZh
                            ? '收起至前 ${widget.initialVisibleRows} 项（共 $totalCount 项）'
                            : 'Show top ${widget.initialVisibleRows} of $totalCount')
                        : (isZh
                            ? '展开其余 $hiddenCount 项持仓（共 $totalCount 项）'
                            : 'Show $hiddenCount more positions ($totalCount total)'),
                    style: const TextStyle(
                      color: CinemaColors.sky,
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(width: 4),
                  Icon(
                    _expanded
                        ? Icons.keyboard_arrow_up_rounded
                        : Icons.keyboard_arrow_down_rounded,
                    size: 16,
                    color: CinemaColors.sky,
                  ),
                ],
              ),
            ),
          ),
        ],
      ],
    );

    if (compact) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Center(child: donut),
          const SizedBox(height: 16),
          listRows,
        ],
      );
    }
    return Row(
      crossAxisAlignment: visibleCount > 7
          ? CrossAxisAlignment.start
          : CrossAxisAlignment.center,
      children: [
        donut,
        const SizedBox(width: 28),
        Expanded(child: listRows),
      ],
    );
  }
}

class _CinemaDonutRingPainter extends CustomPainter {
  _CinemaDonutRingPainter({
    required this.slices,
    this.hoveredIndex,
  });
  final List<CinemaDonutSlice> slices;
  final int? hoveredIndex;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final ringRadius = math.min(size.width, size.height) * 0.34;
    const baseStrokeW = 24.0;
    final total = slices.fold<double>(0, (s, e) => s + math.max(0, e.pct));
    if (total <= 0) {
      canvas.drawCircle(
        center,
        ringRadius,
        Paint()
          ..color = Colors.white.withValues(alpha: 0.08)
          ..style = PaintingStyle.stroke
          ..strokeWidth = baseStrokeW,
      );
      return;
    }

    var startAngle = -math.pi / 2;
    const gap = 0.025;
    for (var i = 0; i < slices.length; i++) {
      final slice = slices[i];
      final frac = (math.max(0, slice.pct) / total).clamp(0.0, 1.0);
      if (frac <= 0.002) continue;
      final sweep = math.max(
        0.01,
        frac * math.pi * 2 - (slices.length > 1 ? gap : 0),
      );
      final isHovered = hoveredIndex == i;
      final dimmed = hoveredIndex != null && !isHovered;
      final strokeW = isHovered ? 30.0 : baseStrokeW;
      if (isHovered) {
        canvas.drawArc(
          Rect.fromCircle(center: center, radius: ringRadius),
          startAngle,
          sweep,
          false,
          Paint()
            ..color = slice.color.withValues(alpha: 0.25)
            ..style = PaintingStyle.stroke
            ..strokeWidth = strokeW + 8
            ..strokeCap = StrokeCap.butt,
        );
      }
      final paint = Paint()
        ..color = dimmed ? slice.color.withValues(alpha: 0.34) : slice.color
        ..style = PaintingStyle.stroke
        ..strokeWidth = strokeW
        ..strokeCap = StrokeCap.butt;
      canvas.drawArc(
        Rect.fromCircle(center: center, radius: ringRadius),
        startAngle,
        sweep,
        false,
        paint,
      );

      // Clean outer percentage label for prominent slices (>= 8%) or hovered slice
      if (slice.pct >= 8.0 || isHovered) {
        final mid = startAngle + sweep / 2;
        final labelR = ringRadius + strokeW * 0.5 + 18;
        final pos = Offset(
          center.dx + math.cos(mid) * labelR,
          center.dy + math.sin(mid) * labelR,
        );
        final tp = TextPainter(
          text: TextSpan(
            text: isHovered
                ? '${slice.pct.toStringAsFixed(1)}%'
                : '${slice.pct.round()}%',
            style: TextStyle(
              color: isHovered ? CinemaColors.text : CinemaColors.muted,
              fontSize: isHovered ? 11.5 : 11,
              fontWeight: isHovered ? FontWeight.w800 : FontWeight.w700,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
          textDirection: TextDirection.ltr,
        )..layout();
        tp.paint(canvas, Offset(pos.dx - tp.width / 2, pos.dy - tp.height / 2));
      }
      startAngle += frac * math.pi * 2;
    }
  }

  @override
  bool shouldRepaint(covariant _CinemaDonutRingPainter oldDelegate) =>
      oldDelegate.slices != slices || oldDelegate.hoveredIndex != hoveredIndex;
}

/// Sleek 38x22 Obsidian Toggle Switch replacing clunky Material 3 giant switch.
class CinemaMiniSwitch extends StatelessWidget {
  const CinemaMiniSwitch({
    super.key,
    required this.value,
    required this.onChanged,
  });

  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: () => onChanged(!value),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        width: 38,
        height: 22,
        padding: const EdgeInsets.all(2.5),
        decoration: BoxDecoration(
          color: value
              ? CinemaColors.mintGlow.withValues(alpha: 0.28)
              : const Color(0xFF1A2433),
          borderRadius: BorderRadius.circular(999),
          border: Border.all(
            color: value
                ? CinemaColors.mintGlow.withValues(alpha: 0.7)
                : CinemaColors.borderBright,
          ),
        ),
        child: AnimatedAlign(
          duration: const Duration(milliseconds: 160),
          alignment: value ? Alignment.centerRight : Alignment.centerLeft,
          child: Container(
            width: 15,
            height: 15,
            decoration: BoxDecoration(
              color: value ? CinemaColors.mintGlow : CinemaColors.muted,
              shape: BoxShape.circle,
            ),
          ),
        ),
      ),
    );
  }
}

enum AppCurrency { usd, cny }

AppCurrency parseAppCurrency(String? raw) {
  final clean = (raw ?? '').trim().toUpperCase();
  if (clean == 'CNY' || clean == 'RMB' || clean == '¥') return AppCurrency.cny;
  return AppCurrency.usd;
}

String appCurrencyCode(AppCurrency c) => c == AppCurrency.cny ? 'CNY' : 'USD';

class CurrencyScope extends InheritedWidget {
  const CurrencyScope({
    super.key,
    required this.currency,
    this.usdcny = 7.12,
    required super.child,
  });

  final AppCurrency currency;
  final double usdcny;

  static CurrencyScope? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<CurrencyScope>();

  static AppCurrency of(BuildContext context) =>
      maybeOf(context)?.currency ?? AppCurrency.usd;

  static double fxRateOf(BuildContext context) =>
      maybeOf(context)?.usdcny ?? 7.12;

  @override
  bool updateShouldNotify(CurrencyScope oldWidget) =>
      currency != oldWidget.currency || usdcny != oldWidget.usdcny;
}

extension CinemaCurrencyContext on BuildContext {
  AppCurrency get displayCurrency => CurrencyScope.of(this);
  double get fxUsdCny => CurrencyScope.fxRateOf(this);
}

/// Format a USD value in the user's selected currency (USD or ¥ CNY).
String formatCinemaMoney(
  double usdAmount,
  AppCurrency currency, {
  double usdcny = 7.12,
  bool compact = false,
  bool signed = false,
  int decimals = 0,
}) {
  final sign = usdAmount < 0 ? '-' : (signed && usdAmount > 0 ? '+' : '');
  final absUsd = usdAmount.abs();
  if (currency == AppCurrency.cny) {
    final rmb = absUsd * usdcny;
    if (compact) {
      if (rmb >= 1e8) {
        return '$sign¥${(rmb / 1e8).toStringAsFixed(2)}亿';
      }
      if (rmb >= 1e4) {
        return '$sign¥${(rmb / 1e4).toStringAsFixed(rmb >= 1e6 ? 0 : 1)}万';
      }
    }
    return '$sign¥${_commaFormat(rmb, decimals: decimals)}';
  }
  if (compact) {
    if (absUsd >= 1e6) {
      return '$sign\$${(absUsd / 1e6).toStringAsFixed(2)}M';
    }
    if (absUsd >= 1e3) {
      return '$sign\$${(absUsd / 1e3).toStringAsFixed(absUsd >= 1e5 ? 0 : 1)}k';
    }
  }
  return '$sign\$${_commaFormat(absUsd, decimals: decimals)}';
}

String _commaFormat(double v, {int decimals = 0}) {
  final fixed = v.toStringAsFixed(decimals);
  final parts = fixed.split('.');
  final whole = parts[0];
  final buf = StringBuffer();
  for (var i = 0; i < whole.length; i++) {
    if (i > 0 && (whole.length - i) % 3 == 0) buf.write(',');
    buf.write(whole[i]);
  }
  if (parts.length > 1) {
    buf.write('.');
    buf.write(parts[1]);
  }
  return buf.toString();
}

/// Top-bar compact USD / ¥ segmented currency switcher.
class CurrencySegment extends StatelessWidget {
  const CurrencySegment({
    super.key,
    required this.currency,
    required this.onCurrency,
  });

  final AppCurrency currency;
  final ValueChanged<AppCurrency> onCurrency;

  @override
  Widget build(BuildContext context) {
    Widget chip(AppCurrency value, String label) {
      final active = currency == value;
      return InkWell(
        key: ValueKey('currency-toggle-${appCurrencyCode(value).toLowerCase()}'),
        borderRadius: BorderRadius.circular(7),
        onTap: () => onCurrency(value),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          decoration: BoxDecoration(
            color: active
                ? CinemaColors.mint.withValues(alpha: 0.18)
                : Colors.transparent,
            borderRadius: BorderRadius.circular(7),
            border: active
                ? Border.all(color: CinemaColors.mint.withValues(alpha: 0.45))
                : null,
          ),
          child: Text(
            label,
            style: TextStyle(
              color: active ? CinemaColors.mintGlow : CinemaColors.muted,
              fontSize: 11.5,
              fontWeight: active ? FontWeight.w700 : FontWeight.w500,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ),
      );
    }

    return Container(
      height: 32,
      padding: const EdgeInsets.all(2),
      decoration: BoxDecoration(
        color: CinemaColors.glassSubtle,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: CinemaColors.border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          chip(AppCurrency.usd, 'USD'),
          const SizedBox(width: 2),
          chip(AppCurrency.cny, '¥'),
        ],
      ),
    );
  }
}

/// Volumetric dark-obsidian stage with subtle precision grid atmosphere.
class CinemaStageBackground extends StatelessWidget {
  const CinemaStageBackground({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        Positioned.fill(
          child: DecoratedBox(
            decoration: const BoxDecoration(
              gradient: RadialGradient(
                center: Alignment(-0.25, -0.75),
                radius: 1.45,
                colors: [
                  CinemaColors.bgMid,
                  CinemaColors.bgDeep,
                  CinemaColors.bgBottom,
                ],
                stops: [0.0, 0.55, 1.0],
              ),
            ),
            child: CustomPaint(painter: _CinemaMicroGridPainter()),
          ),
        ),
        child,
      ],
    );
  }
}

class _CinemaMicroGridPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = CinemaColors.grid
      ..strokeWidth = 0.6;
    const step = 44.0;
    for (double x = 0; x < size.width; x += step) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), paint);
    }
    for (double y = 0; y < size.height; y += step) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), paint);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// Glassmorphic Cinema KV container with 1px specular sheen & optional corner viewfinder ticks.
class CinemaGlassCard extends StatelessWidget {
  const CinemaGlassCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.radius = 16,
    this.accentBorder,
    this.showViewfinderTicks = false,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final double radius;
  final Color? accentBorder;
  final bool showViewfinderTicks;

  @override
  Widget build(BuildContext context) {
    final borderColor = accentBorder ?? CinemaColors.border;
    return ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: Container(
        decoration: BoxDecoration(
          color: CinemaColors.glass,
          borderRadius: BorderRadius.circular(radius),
          border: Border.all(color: borderColor, width: 1),
          gradient: const LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0xF0111A27), Color(0xEB0B111A)],
          ),
        ),
        child: Stack(
          children: [
            Positioned(
              top: 0,
              left: 16,
              right: 16,
              child: Container(
                height: 1,
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [
                      Colors.transparent,
                      Colors.white.withValues(alpha: 0.11),
                      Colors.transparent,
                    ],
                  ),
                ),
              ),
            ),
            Padding(padding: padding, child: child),
          ],
        ),
      ),
    );
  }
}

// ignore: unused_element
class _ViewfinderTicksPainter extends CustomPainter {
  _ViewfinderTicksPainter({required this.color});
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..color = color
      ..strokeWidth = 1.4
      ..style = PaintingStyle.stroke;
    const m = 6.0;
    const len = 10.0;
    // Top-left
    canvas.drawLine(const Offset(m, m), const Offset(m + len, m), p);
    canvas.drawLine(const Offset(m, m), const Offset(m, m + len), p);
    // Top-right
    canvas.drawLine(Offset(size.width - m, m), Offset(size.width - m - len, m), p);
    canvas.drawLine(Offset(size.width - m, m), Offset(size.width - m, m + len), p);
    // Bottom-left
    canvas.drawLine(Offset(m, size.height - m), Offset(m + len, size.height - m), p);
    canvas.drawLine(Offset(m, size.height - m), Offset(m, size.height - m - len), p);
    // Bottom-right
    canvas.drawLine(
      Offset(size.width - m, size.height - m),
      Offset(size.width - m - len, size.height - m),
      p,
    );
    canvas.drawLine(
      Offset(size.width - m, size.height - m),
      Offset(size.width - m, size.height - m - len),
      p,
    );
  }

  @override
  bool shouldRepaint(covariant _ViewfinderTicksPainter oldDelegate) =>
      oldDelegate.color != color;
}

/// Glowing dot + single-line Cinema pill badge.
class CinemaStatusBeacon extends StatelessWidget {
  const CinemaStatusBeacon({
    super.key,
    required this.label,
    required this.color,
    this.compact = false,
  });

  final String label;
  final Color color;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: compact ? 8 : 10,
        vertical: compact ? 4 : 5,
      ),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: color.withValues(alpha: 0.42)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 7,
            height: 7,
            decoration: BoxDecoration(
              color: color,
              shape: BoxShape.circle,
              boxShadow: [
                BoxShadow(
                  color: color.withValues(alpha: 0.7),
                  blurRadius: 6,
                  spreadRadius: 1,
                ),
              ],
            ),
          ),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: color,
                fontSize: compact ? 11 : 12,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Lightweight `?` single-sentence plain-language tooltip for quant terms.
class CinemaGlossaryTip extends StatelessWidget {
  const CinemaGlossaryTip({
    super.key,
    required this.term,
    required this.explanationZh,
    required this.explanationEn,
  });

  final String term;
  final String explanationZh;
  final String explanationEn;

  @override
  Widget build(BuildContext context) {
    final msg = context.tr(explanationZh, explanationEn);
    return Tooltip(
      message: '$term: $msg',
      waitDuration: const Duration(milliseconds: 120),
      preferBelow: false,
      child: InkWell(
        borderRadius: BorderRadius.circular(999),
        onTap: () {
          ScaffoldMessenger.maybeOf(context)?.hideCurrentSnackBar();
          ScaffoldMessenger.maybeOf(context)?.showSnackBar(
            SnackBar(
              backgroundColor: CinemaColors.glassElevated,
              duration: const Duration(seconds: 4),
              content: Text(
                '$term · $msg',
                style: const TextStyle(color: CinemaColors.text, fontSize: 12.5),
              ),
            ),
          );
        },
        child: Container(
          width: 16,
          height: 16,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: Colors.white.withValues(alpha: 0.07),
            border: Border.all(color: Colors.white.withValues(alpha: 0.18)),
          ),
          child: const Text(
            '?',
            style: TextStyle(
              color: CinemaColors.muted,
              fontSize: 10,
              fontWeight: FontWeight.w800,
              height: 1,
            ),
          ),
        ),
      ),
    );
  }
}

/// Equal-width Cinema KV KPI pill with tabular figures & optional warning tone.
class CinemaKpiPill extends StatelessWidget {
  const CinemaKpiPill({
    super.key,
    required this.label,
    required this.value,
    this.subtext,
    this.accent = CinemaColors.text,
    this.glossaryTerm,
    this.glossaryZh,
    this.glossaryEn,
    this.warningBorder = false,
  });

  final String label;
  final String value;
  final String? subtext;
  final Color accent;
  final String? glossaryTerm;
  final String? glossaryZh;
  final String? glossaryEn;
  final bool warningBorder;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
      decoration: BoxDecoration(
        color: CinemaColors.glassSubtle,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: warningBorder
              ? accent.withValues(alpha: 0.52)
              : CinemaColors.border,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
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
              if (glossaryTerm != null &&
                  glossaryZh != null &&
                  glossaryEn != null) ...[
                const SizedBox(width: 4),
                CinemaGlossaryTip(
                  term: glossaryTerm!,
                  explanationZh: glossaryZh!,
                  explanationEn: glossaryEn!,
                ),
              ],
            ],
          ),
          const SizedBox(height: 6),
          Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: accent,
              fontSize: 20,
              fontWeight: FontWeight.w800,
              letterSpacing: -0.4,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
          if (subtext != null && subtext!.isNotEmpty) ...[
            const SizedBox(height: 3),
            Text(
              subtext!,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: CinemaColors.faint,
                fontSize: 11,
                fontFeatures: [FontFeature.tabularFigures()],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Capture any `RepaintBoundary` widget as a high-DPI PNG and trigger web download.
Future<bool> exportCinemaWidgetToPng(
  GlobalKey boundaryKey,
  String filename, {
  double pixelRatio = 2.4,
}) async {
  try {
    final renderObj = boundaryKey.currentContext?.findRenderObject();
    if (renderObj is! RenderRepaintBoundary) return false;
    final image = await renderObj.toImage(pixelRatio: pixelRatio);
    final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
    if (byteData == null) return false;
    await downloadAiInsightsBytes(
      byteData.buffer.asUint8List(),
      filename,
      'image/png',
    );
    return true;
  } catch (_) {
    return false;
  }
}

String? _activeTelemetryUserHash;

void setTelemetryUserIdentity(String? rawUserId) {
  final clean = (rawUserId ?? '').trim();
  _activeTelemetryUserHash = clean.isEmpty ? null : clean;
}

/// Fire-and-forget zero-PII retention telemetry event emitter.
void fireTelemetryEvent(
  String event, {
  String tab = 'unknown',
  String detail = '',
  AppLanguage? language,
  AppCurrency? currency,
}) {
  unawaited(() async {
    try {
      await http
          .post(
            apiUri('/api/public/telemetry/event'),
            headers: const {'content-type': 'application/json'},
            body: jsonEncode({
              'visitorId': readOrCreateVisitorId(),
              if (_activeTelemetryUserHash != null)
                'userHash': _activeTelemetryUserHash,
              'event': event,
              'tab': tab,
              'detail': detail,
              'source': readTrafficSource(),
              'campaign': readTrafficCampaign(),
              'device': readDeviceFormFactor(),
              if (language != null) 'locale': appLanguageCode(language),
              if (currency != null) 'currency': appCurrencyCode(currency),
            }),
          )
          .timeout(const Duration(seconds: 4));
    } catch (_) {
      // Telemetry is strictly best-effort and never interrupts UX.
    }
  }());
}

/// Draw a dual-layer luminous glow curve + optional vertical gradient fill.
void paintCinemaGlowSeries(
  Canvas canvas,
  List<Offset> points,
  Color color, {
  double strokeWidth = 2.2,
  double? fillBottomY,
  double fillTopAlpha = 0.18,
  bool dashed = false,
  bool terminalDot = true,
}) {
  if (points.length < 2) return;
  final path = Path()..moveTo(points.first.dx, points.first.dy);
  for (var i = 1; i < points.length; i++) {
    path.lineTo(points[i].dx, points[i].dy);
  }

  if (fillBottomY != null && !dashed) {
    final fillPath = Path.from(path)
      ..lineTo(points.last.dx, fillBottomY)
      ..lineTo(points.first.dx, fillBottomY)
      ..close();
    final minY = points.map((p) => p.dy).reduce(math.min);
    final fillPaint = Paint()
      ..shader = ui.Gradient.linear(
        Offset(0, minY),
        Offset(0, fillBottomY),
        [color.withValues(alpha: fillTopAlpha), color.withValues(alpha: 0.0)],
      );
    canvas.drawPath(fillPath, fillPaint);
  }

  if (dashed) {
    final dashPaint = Paint()
      ..color = color.withValues(alpha: 0.9)
      ..strokeWidth = strokeWidth
      ..style = PaintingStyle.stroke;
    const dashLen = 6.0;
    const gapLen = 4.0;
    for (var i = 0; i < points.length - 1; i++) {
      final a = points[i];
      final b = points[i + 1];
      final dx = b.dx - a.dx;
      final dy = b.dy - a.dy;
      final dist = math.sqrt(dx * dx + dy * dy);
      if (dist <= 0.1) continue;
      final ux = dx / dist;
      final uy = dy / dist;
      double t = 0;
      while (t < dist) {
        final end = math.min(t + dashLen, dist);
        canvas.drawLine(
          Offset(a.dx + ux * t, a.dy + uy * t),
          Offset(a.dx + ux * end, a.dy + uy * end),
          dashPaint,
        );
        t += dashLen + gapLen;
      }
    }
  } else {
    final glowPaint = Paint()
      ..color = color.withValues(alpha: 0.28)
      ..strokeWidth = strokeWidth * 3.1
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4.5);
    canvas.drawPath(path, glowPaint);

    final corePaint = Paint()
      ..color = color
      ..strokeWidth = strokeWidth
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    canvas.drawPath(path, corePaint);
  }

  if (terminalDot) {
    final last = points.last;
    canvas.drawCircle(
      last,
      5.5,
      Paint()..color = color.withValues(alpha: 0.25),
    );
    canvas.drawCircle(last, 3.0, Paint()..color = color);
    canvas.drawCircle(last, 1.3, Paint()..color = Colors.white);
  }
}

/// Collapsed-by-default Multi-Channel Compliant Execution Toolbox + NFA Footer.
class CinemaExecutionToolbox extends StatefulWidget {
  const CinemaExecutionToolbox({
    super.key,
    this.isAuthenticated = false,
    this.foundingSeatsRemaining,
    this.onOpenPortfolioOrLogin,
  });

  final bool isAuthenticated;
  final int? foundingSeatsRemaining;
  final VoidCallback? onOpenPortfolioOrLogin;

  @override
  State<CinemaExecutionToolbox> createState() => _CinemaExecutionToolboxState();
}

class _CinemaExecutionToolboxState extends State<CinemaExecutionToolbox> {
  bool _open = false;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (!widget.isAuthenticated && widget.onOpenPortfolioOrLogin != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: CinemaGlassCard(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              accentBorder: CinemaColors.mint.withValues(alpha: 0.32),
              child: Row(
                children: [
                  const Icon(
                    Icons.auto_graph_rounded,
                    size: 18,
                    color: CinemaColors.mintGlow,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      context.tr(
                        '想同步自己的真实净值、持仓 13F 预警与年度目标？15 秒免费登录开启「我的财富」',
                        'Track your real NAV, 13F portfolio alerts & annual goals — sign in free in 15s',
                      ),
                      style: const TextStyle(
                        color: CinemaColors.text,
                        fontSize: 12.5,
                        height: 1.4,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  FilledButton.tonal(
                    style: FilledButton.styleFrom(
                      backgroundColor: CinemaColors.mintGlow.withValues(alpha: 0.16),
                      foregroundColor: CinemaColors.mintGlow,
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    ),
                    onPressed: widget.onOpenPortfolioOrLogin,
                    child: Text(
                      context.tr('开启我的财富', 'Open Wealth'),
                      style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                    ),
                  ),
                ],
              ),
            ),
          ),
        CinemaGlassCard(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              InkWell(
                onTap: () => setState(() => _open = !_open),
                borderRadius: BorderRadius.circular(10),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.build_circle_outlined,
                        size: 17,
                        color: CinemaColors.sky,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          context.tr(
                            '合规实盘执行工具箱（UCITS XNAS.L / DBMF.PA / 美债 TIPS / 跨境换汇）',
                            'Compliant Execution Toolbox (UCITS XNAS.L / DBMF.PA / US TIPS / Cross-Border FX)',
                          ),
                          style: const TextStyle(
                            color: CinemaColors.text,
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      Icon(
                        _open
                            ? Icons.keyboard_arrow_up_rounded
                            : Icons.keyboard_arrow_down_rounded,
                        color: CinemaColors.muted,
                        size: 20,
                      ),
                    ],
                  ),
                ),
              ),
              if (_open) ...[
                const SizedBox(height: 10),
                Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  children: [
                    _toolTile(
                      context,
                      icon: Icons.account_balance_rounded,
                      accent: CinemaColors.mint,
                      title: context.tr('IBKR 盈透证券（全球主通道）', 'Interactive Brokers (Global Core)'),
                      subtitle: context.tr(
                        '支持 LSE 爱尔兰 UCITS (XNAS.L / DBMF.PA)、直买美国财政部 TIPS 与最低融资利差，支持只读 Flex 自动同步。',
                        'Direct access to Irish UCITS (XNAS.L / DBMF.PA), US Treasury TIPS, lowest margin spread, and read-only Flex sync.',
                      ),
                      url: 'https://www.thesisforge.tech/api/public/out/ibkr',
                    ),
                    _toolTile(
                      context,
                      icon: Icons.public_rounded,
                      accent: CinemaColors.sky,
                      title: context.tr('港/新/美合规持牌备选券商', 'Licensed HK / SG / US Alternatives'),
                      subtitle: context.tr(
                        '适合已开立港美股/新加坡本地账户的投资者配置 QQQ / DBMF / KMLM / 短期国债 ETF 与期权风控。',
                        'For investors with local HK/SG/US accounts executing QQQ / DBMF / KMLM / T-Bills and protective puts.',
                      ),
                      url: 'https://www.thesisforge.tech/api/public/out/schwab',
                    ),
                    _toolTile(
                      context,
                      icon: Icons.currency_exchange_rounded,
                      accent: CinemaColors.amber,
                      title: context.tr('Wise 多币种跨境换汇', 'Wise Cross-Border FX'),
                      subtitle: context.tr(
                        '透明实时中间价换汇（USD / SGD / HKD / EUR / GBP），低磨损将薪资结余划转至海外合规券商。',
                        'Mid-market FX transfers (USD / SGD / HKD / EUR / GBP) to minimize friction when funding global brokers.',
                      ),
                      url: 'https://www.thesisforge.tech/api/public/out/wise',
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 10),
        Text(
          context.tr(
            '研究与教育声明（NFA）：本站展示的历史实盘数据、量化回测与风控模型仅供独立研究与教育参考，不构成任何证券买卖建议或持牌投顾服务。',
            'Research & Education Disclosure (NFA): All historical data, backtests, and risk models on ThesisForge are strictly for research and education and do not constitute investment advice.',
          ),
          textAlign: TextAlign.center,
          style: const TextStyle(
            color: CinemaColors.faint,
            fontSize: 11,
            height: 1.45,
          ),
        ),
      ],
    );
  }

  Widget _toolTile(
    BuildContext context, {
    required IconData icon,
    required Color accent,
    required String title,
    required String subtitle,
    required String url,
  }) {
    return ConstrainedBox(
      constraints: const BoxConstraints(minWidth: 230, maxWidth: 340),
      child: InkWell(
        onTap: () => openExternalUrl(url),
        borderRadius: BorderRadius.circular(12),
        child: Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: CinemaColors.glassSubtle,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: CinemaColors.border),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(icon, size: 16, color: accent),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: CinemaColors.text,
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  const Icon(
                    Icons.open_in_new_rounded,
                    size: 13,
                    color: CinemaColors.muted,
                  ),
                ],
              ),
              const SizedBox(height: 5),
              Text(
                subtitle,
                style: const TextStyle(
                  color: CinemaColors.muted,
                  fontSize: 11.5,
                  height: 1.4,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
