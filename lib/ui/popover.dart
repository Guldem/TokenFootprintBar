import 'dart:io' show Platform;
import 'dart:math' as math;

import 'package:cupertino_ui/cupertino_ui.dart' show CupertinoIcons;
import 'package:flutter/widgets.dart';

import '../app/controller.dart';
import '../app/strings.dart';
import '../core/calculator.dart';
import '../core/factors.dart';
import '../core/format.dart';
import '../core/models.dart';
import '../core/summary.dart';
import '../sources/usage_source.dart';
import 'kit.dart';

const popoverSize = Size(340, 560);

const _metricColors = {
  Metric.energy: Color(0xFFE8A013),
  Metric.co2: Color(0xFF8E8E93),
  Metric.water: Color(0xFF2F8FE8),
};

/// The whole window content. Platform looks come from [kit].
class Popover extends StatefulWidget {
  const Popover({
    super.key,
    required this.controller,
    required this.kit,
    required this.strings,
    required this.onQuit,
    this.now = DateTime.now,
  });

  final AppController controller;
  final Kit kit;
  final Strings strings;
  final VoidCallback onQuit;
  final DateTime Function() now;

  @override
  State<Popover> createState() => _PopoverState();
}

class _PopoverState extends State<Popover> {
  Period _period = Period.today;
  bool _showAssumptions = false;

  @override
  Widget build(BuildContext context) {
    final kit = widget.kit;
    final dark = kit.brightness(context) == Brightness.dark;
    final ink = dark ? const Color(0xFFFFFFFF) : const Color(0xFF000000);
    final style = _Style(
      body: kit.baseText(context).copyWith(
          fontSize: 13,
          color: ink.withValues(alpha: 0.85),
          height: 1.3,
          fontFamilyFallback: const ['Apple Color Emoji', 'Segoe UI Emoji',
              'Noto Color Emoji']),
      secondary: ink.withValues(alpha: 0.55),
      hairline: ink.withValues(alpha: 0.12),
      accent: kit.accent(context),
    );

    return DefaultTextStyle(
      style: style.body,
      child: ListenableBuilder(
        listenable: widget.controller,
        builder: (context, _) => Padding(
          padding: const EdgeInsets.all(16),
          child: _showAssumptions ? _assumptions(style) : _overview(style),
        ),
      ),
    );
  }

  // ---------------------------------------------------------------- overview

  Widget _overview(_Style style) {
    final c = widget.controller;
    final s = widget.strings;
    final f = c.factors!;
    final now = widget.now();
    final summary = summarize(f, c.daily, _period, now);
    final impact = summary.impact;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Center(
          child: widget.kit.segmented(
            context,
            [for (final p in Period.values) s.period(p)],
            _period.index,
            (i) => setState(() => _period = Period.values[i]),
          ),
        ),
        const SizedBox(height: 14),
        if (c.configError != null) ...[
          _Notice(s.configError(c.configError!), style),
          const SizedBox(height: 10),
        ],
        _tokenRow(style, summary.tokens),
        _metricRow(style, Metric.energy, CupertinoIcons.bolt_fill, impact),
        _metricRow(style, Metric.co2, CupertinoIcons.cloud_fill, impact),
        _metricRow(style, Metric.water, CupertinoIcons.drop_fill, impact),
        const SizedBox(height: 2),
        Text(s.estimateNote,
            style: TextStyle(fontSize: 11, color: style.secondary)),
        _Divider(style),
        if (!c.hasSynced)
          Text(s.loading, style: TextStyle(color: style.secondary))
        else if (summary.isEmpty)
          Text(s.noUsage, style: TextStyle(color: style.secondary))
        else ...[
          _equivalent(f.energyEquivalents, impact.mid.energyWh),
          _equivalent(f.co2Equivalents, impact.mid.co2G),
          _equivalent(f.waterEquivalents, impact.mid.waterL),
        ],
        _Divider(style),
        _Bars(
          metric: c.menuBarMetric,
          color: _metricColors[c.menuBarMetric]!,
          values: [
            for (final d in lastDays(f, c.daily, now)) d.of(c.menuBarMetric),
          ],
          today: now,
          strings: s,
          style: style,
        ),
        if (summary.sourceShare.isNotEmpty) ...[
          const SizedBox(height: 10),
          Text(
            [
              for (final e in summary.sourceShare.entries)
                '${sourceLabels[e.key] ?? e.key} ${(e.value * 100).round()}%',
            ].join(' · '),
            style: TextStyle(fontSize: 12, color: style.secondary),
          ),
        ],
        for (final id in c.failedSources)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(s.sourceFailed(sourceLabels[id] ?? id),
                style: const TextStyle(fontSize: 11, color: Color(0xFFD9822B))),
          ),
        const Spacer(),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            widget.kit.button(context, s.assumptions,
                () => setState(() => _showAssumptions = true)),
            widget.kit.button(context, s.quit, widget.onQuit),
          ],
        ),
      ],
    );
  }

  /// The comparison grows with the value: glasses, buckets, bathtubs, ...
  Widget _equivalent(List<Equivalent> ladder, double value) {
    final s = widget.strings;
    final e = pickEquivalent(ladder, value);
    return Text(s.equivalent(
        e.emoji, formatNumber(value / e.size, s.locale), e.label(s.locale)));
  }

  Widget _tokenRow(_Style style, TokenCounts t) {
    final s = widget.strings;
    String n(int v) => formatCount(v, s.locale);
    final small = TextStyle(fontSize: 11, color: style.secondary);
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Icon(CupertinoIcons.number, size: 18, color: style.accent),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(s.tokens, style: small),
                Text(n(t.total),
                    maxLines: 1,
                    softWrap: false,
                    style: const TextStyle(
                        fontSize: 22, fontWeight: FontWeight.w600, height: 1.15)),
              ],
            ),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(s.tokenBreakdown(n(t.input), n(t.output)), style: small),
              Text(s.tokenCache(n(t.cacheRead + t.cacheWrite)), style: small),
            ],
          ),
        ],
      ),
    );
  }

  /// Clicking a row makes it the metric shown in the chart and the menu bar.
  Widget _metricRow(
      _Style style, Metric metric, IconData icon, ImpactRange impact) {
    final s = widget.strings;
    final c = widget.controller;
    final color = _metricColors[metric]!;
    final selected = c.menuBarMetric == metric;
    String fmt(Impact i) => formatMetric(metric, i.of(metric), s.locale);
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => c.setMenuBarMetric(metric),
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              if (selected)
                Positioned(
                  left: -8,
                  right: -8,
                  top: -4,
                  bottom: -4,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: style.hairline,
                      borderRadius: BorderRadius.circular(8),
                    ),
                  ),
                ),
              _metricRowContent(style, metric, icon, color, fmt, impact),
            ],
          ),
        ),
      ),
    );
  }

  Widget _metricRowContent(_Style style, Metric metric, IconData icon,
      Color color, String Function(Impact) fmt, ImpactRange impact) {
    final s = widget.strings;
    return Padding(
      padding: EdgeInsets.zero,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Icon(icon, size: 18, color: color),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(s.metric(metric),
                    style: TextStyle(fontSize: 11, color: style.secondary)),
                Text(fmt(impact.mid),
                    style: const TextStyle(
                        fontSize: 22, fontWeight: FontWeight.w600, height: 1.15)),
              ],
            ),
          ),
          Text('(${fmt(impact.low)} – ${fmt(impact.high)})',
              style: TextStyle(fontSize: 12, color: style.secondary)),
        ],
      ),
    );
  }

  // ------------------------------------------------------------- assumptions

  Widget _assumptions(_Style style) {
    final c = widget.controller;
    final s = widget.strings;
    final f = c.factors!;
    final unknown = unknownModels(f, c.daily);

    String range(Range3 r) => [r.low, r.mid, r.high]
        .map((v) => formatNumber(v, s.locale))
        .join(' · ');
    Widget row(String label, String value) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 2),
          child: Row(
            children: [
              Expanded(child: Text(label, overflow: TextOverflow.ellipsis)),
              Text(value, style: TextStyle(color: style.secondary)),
            ],
          ),
        );
    Widget heading(String text) => Padding(
          padding: const EdgeInsets.only(top: 12, bottom: 4),
          child: Row(
            children: [
              Expanded(
                child: Text(text,
                    style: const TextStyle(fontWeight: FontWeight.w600)),
              ),
              Text(s.lowMidHigh,
                  style: TextStyle(fontSize: 11, color: style.secondary)),
            ],
          ),
        );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            widget.kit.button(context, '‹ ${s.back}',
                () => setState(() => _showAssumptions = false)),
            const SizedBox(width: 12),
            Text(s.assumptionsTitle,
                style:
                    const TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
          ],
        ),
        const SizedBox(height: 10),
        Expanded(
          child: ListView(
            padding: EdgeInsets.zero,
            children: [
              if (c.configError != null) ...[
                _Notice(s.configError(c.configError!), style),
                const SizedBox(height: 8),
              ],
              if (Platform.isMacOS)
                _settingRow(
                  s.menuBarShows,
                  widget.kit.dropdown<Metric>(
                    context,
                    c.menuBarMetric,
                    {for (final m in Metric.values) m: s.metric(m)},
                    c.setMenuBarMetric,
                  ),
                ),
              if (c.canLaunchAtLogin)
                _settingRow(
                  s.launchAtLogin,
                  widget.kit
                      .toggle(context, c.launchAtLogin, c.setLaunchAtLogin),
                ),
              heading(s.modelsSection),
              for (final m in [...f.models, f.defaultModel])
                row(m.match, range(m.outputWhPer1k)),
              if (unknown.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text(s.unknownModels(unknown.join(', ')),
                      style: TextStyle(fontSize: 11, color: style.secondary)),
                ),
              heading(s.weightsSection),
              row('input', range(f.inputWeight)),
              row('cache write', range(f.cacheWriteWeight)),
              row('cache read', range(f.cacheReadWeight)),
              heading(s.otherSection),
              row('PUE', range(f.pue)),
              row(s.coolingWater, range(f.waterCoolingLPerKwh)),
              row(s.gridCo2, range(f.gridCo2GPerKwh)),
              row(s.gridWater, range(f.gridWaterLPerKwh)),
              const SizedBox(height: 12),
              Text(s.notIncluded,
                  style: TextStyle(fontSize: 11, color: style.secondary)),
            ],
          ),
        ),
        const SizedBox(height: 10),
        Align(
          alignment: Alignment.centerRight,
          child: widget.kit.button(context, s.openConfig, c.openConfigFile),
        ),
      ],
    );
  }

  Widget _settingRow(String label, Widget control) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(
          children: [Expanded(child: Text(label)), control],
        ),
      );
}

class _Style {
  const _Style({
    required this.body,
    required this.secondary,
    required this.hairline,
    required this.accent,
  });
  final TextStyle body;
  final Color secondary;
  final Color hairline;
  final Color accent;
}

class _Divider extends StatelessWidget {
  const _Divider(this.style);
  final _Style style;
  @override
  Widget build(BuildContext context) => Container(
        height: 1,
        margin: const EdgeInsets.symmetric(vertical: 12),
        color: style.hairline,
      );
}

class _Notice extends StatelessWidget {
  const _Notice(this.text, this.style);
  final String text;
  final _Style style;
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(
          color: const Color(0x33E8A013),
          borderRadius: BorderRadius.circular(6),
        ),
        child: Text(text, style: const TextStyle(fontSize: 11)),
      );
}

/// CO2 per day. Hovering a bar highlights it and shows its day and value in
/// the heading.
class _Bars extends StatefulWidget {
  const _Bars({
    required this.metric,
    required this.color,
    required this.values,
    required this.today,
    required this.strings,
    required this.style,
  });

  final Metric metric;
  final Color color;

  /// Oldest first; the last value is [today].
  final List<double> values;
  final DateTime today;
  final Strings strings;
  final _Style style;

  @override
  State<_Bars> createState() => _BarsState();
}

class _BarsState extends State<_Bars> {
  int? _hovered;

  void _onHover(double x, double width) {
    final n = widget.values.length;
    if (n == 0 || width <= 0) return;
    final i = (x / width * n).floor().clamp(0, n - 1);
    if (i != _hovered) setState(() => _hovered = i);
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.strings;
    final style = widget.style;
    final values = widget.values;
    final i = _hovered != null && _hovered! < values.length ? _hovered : null;
    final t = widget.today;
    final heading = i == null
        ? s.last7Days(widget.metric)
        : s.dayValue(DateTime(t.year, t.month, t.day - (values.length - 1 - i)),
            formatMetric(widget.metric, values[i], s.locale));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(heading,
            style: TextStyle(
                fontSize: 11,
                color: i == null ? style.secondary : style.body.color)),
        const SizedBox(height: 6),
        LayoutBuilder(
          builder: (context, box) => MouseRegion(
            onHover: (e) => _onHover(e.localPosition.dx, box.maxWidth),
            onExit: (_) => setState(() => _hovered = null),
            child: SizedBox(
              height: 40,
              child: CustomPaint(
                painter:
                    _BarsPainter(values, widget.color, style.hairline, i),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _BarsPainter extends CustomPainter {
  _BarsPainter(this.values, this.color, this.track, this.hovered);
  final List<double> values;
  final int? hovered;
  final Color color;
  final Color track;

  @override
  void paint(Canvas canvas, Size size) {
    if (values.isEmpty) return;
    const gap = 6.0;
    final width = (size.width - gap * (values.length - 1)) / values.length;
    final max = values.reduce(math.max);
    for (var i = 0; i < values.length; i++) {
      final x = i * (width + gap);
      final h = max == 0 ? 0.0 : values[i] / max * size.height;
      final isToday = i == values.length - 1;
      canvas.drawRRect(
        RRect.fromRectAndRadius(
            Rect.fromLTWH(x, size.height - 2, width, 2),
            const Radius.circular(1)),
        Paint()..color = track,
      );
      if (h > 0) {
        canvas.drawRRect(
          RRect.fromRectAndRadius(
              Rect.fromLTWH(x, size.height - math.max(h, 2), width,
                  math.max(h, 2)),
              const Radius.circular(2)),
          Paint()
            ..color = color.withValues(
                alpha: hovered == null
                    ? (isToday ? 1 : 0.55)
                    : (i == hovered ? 1 : 0.35)),
        );
      }
    }
  }

  @override
  bool shouldRepaint(_BarsPainter old) =>
      old.values != values || old.color != color || old.hovered != hovered;
}
