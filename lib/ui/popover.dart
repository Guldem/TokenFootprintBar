import 'dart:io' show Platform;
import 'dart:math' as math;

import 'package:cupertino_ui/cupertino_ui.dart' show CupertinoIcons;
import 'package:flutter/foundation.dart' show listEquals;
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
  Metric.tokens: Color(0xFFAF52DE),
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
  _Screen _screen = _Screen.overview;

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
          child: switch (_screen) {
            _Screen.overview => _overview(style),
            _Screen.details => _details(style),
            _Screen.assumptions => _assumptions(style),
          },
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
    final summary =
        summarize(f, c.daily, _period, now, shareBy: c.menuBarMetric);
    final impact = summary.impact;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _periodPicker(),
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
        // Room for one line; the assumptions screen has the rest.
        for (final text in [
          if (c.storageError != null) s.storageErrorHint,
          for (final id in c.failedSources)
            s.sourceFailed(sourceLabels[id] ?? id),
          if (c.newDefaultsAvailable) s.newDefaultsHint,
        ].take(1))
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(text,
                style: const TextStyle(fontSize: 11, color: Color(0xFFD9822B))),
          ),
        const Spacer(),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            widget.kit.button(context, s.details,
                () => setState(() => _screen = _Screen.details)),
            widget.kit.button(context, s.assumptions,
                () => setState(() => _screen = _Screen.assumptions)),
            widget.kit.button(context, s.quit, widget.onQuit),
          ],
        ),
      ],
    );
  }

  Widget _periodPicker() => Center(
        child: widget.kit.segmented(
          context,
          [for (final p in Period.values) widget.strings.period(p)],
          _period.index,
          (i) => setState(() => _period = Period.values[i]),
        ),
      );

  Widget _backHeader(String title) => Row(
        children: [
          widget.kit.button(context, '‹ ${widget.strings.back}',
              () => setState(() => _screen = _Screen.overview)),
          const SizedBox(width: 12),
          Text(title,
              style:
                  const TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
        ],
      );

  // ----------------------------------------------------------------- details

  /// The chosen period per model, largest share of the chosen metric first.
  Widget _details(_Style style) {
    final c = widget.controller;
    final s = widget.strings;
    final metric = c.menuBarMetric;
    final color = _metricColors[metric]!;
    final models = byModel(c.factors!, c.daily, _period, widget.now(), metric);
    final small = TextStyle(fontSize: 11, color: style.secondary);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _backHeader('${s.detailsTitle} · ${s.metric(metric)}'),
        const SizedBox(height: 10),
        _periodPicker(),
        const SizedBox(height: 12),
        Expanded(
          child: models.isEmpty
              ? Text(s.noUsage, style: TextStyle(color: style.secondary))
              : ListView(
                  padding: EdgeInsets.zero,
                  children: [
                    for (final m in models)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Row(
                              children: [
                                Expanded(
                                  child: Text(m.model,
                                      overflow: TextOverflow.ellipsis),
                                ),
                                const SizedBox(width: 8),
                                Text(
                                  formatMetric(metric,
                                      m.impact.mid.of(metric), s.locale),
                                  style: const TextStyle(
                                      fontWeight: FontWeight.w600),
                                ),
                              ],
                            ),
                            const SizedBox(height: 3),
                            _ShareBar(m.share, color, style.hairline),
                            const SizedBox(height: 3),
                            Text(
                                metric == Metric.tokens
                                    ? '${(m.share * 100).round()}%'
                                    : s.modelLine(
                                        formatCount(m.tokens.total, s.locale),
                                        (m.share * 100).round()),
                                style: small),
                          ],
                        ),
                      ),
                  ],
                ),
        ),
        const SizedBox(height: 6),
        Text(s.estimateNoteShort, style: small),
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

  /// Selectable like the metric rows below it.
  Widget _tokenRow(_Style style, TokenCounts t) {
    final s = widget.strings;
    final c = widget.controller;
    String n(int v) => formatCount(v, s.locale);
    final small = TextStyle(fontSize: 11, color: style.secondary);
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: _Selectable(
        selected: c.menuBarMetric == Metric.tokens,
        style: style,
        onTap: () => c.setMenuBarMetric(Metric.tokens),
        child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Icon(CupertinoIcons.number,
              size: 18, color: _metricColors[Metric.tokens]),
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
      child: _Selectable(
        selected: selected,
        style: style,
        onTap: () => c.setMenuBarMetric(metric),
        child: _metricRowContent(style, metric, icon, color, fmt, impact),
      ),
    );
  }

  Widget _metricRowContent(_Style style, Metric metric, IconData icon,
      Color color, String Function(Impact) fmt, ImpactRange impact) {
    final s = widget.strings;
    return Row(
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
        _backHeader(s.assumptionsTitle),
        const SizedBox(height: 10),
        Expanded(
          child: ListView(
            padding: EdgeInsets.zero,
            children: [
              if (c.configError != null) ...[
                _Notice(s.configError(c.configError!), style),
                const SizedBox(height: 8),
              ],
              if (c.storageError != null) ...[
                _Notice(s.storageError(c.storageError!), style),
                const SizedBox(height: 8),
              ],
              if (c.newDefaultsAvailable) ...[
                _Notice(s.newDefaults, style),
                const SizedBox(height: 6),
                Row(
                  children: [
                    widget.kit
                        .button(context, s.useNewDefaults, c.useNewDefaults),
                    const SizedBox(width: 8),
                    widget.kit
                        .button(context, s.keepOwnConfig, c.keepOwnConfig),
                  ],
                ),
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
              _settingRow(
                s.gridRegion,
                widget.kit.dropdown<String>(
                  context,
                  f.gridRegions.any((r) => r.id == c.gridRegion)
                      ? c.gridRegion!
                      : '',
                  {
                    '': s.gridFromConfig,
                    for (final r in f.gridRegions) r.id: r.label(s.locale),
                  },
                  (id) => c.setGridRegion(id.isEmpty ? null : id),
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
        Wrap(
          alignment: WrapAlignment.end,
          spacing: 8,
          runSpacing: 6,
          children: [
            if (c.failedSources.isNotEmpty || c.storageError != null)
              widget.kit.button(context, s.openLog, c.openLogFile),
            widget.kit.button(context, s.openConfig, c.openConfigFile),
          ],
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

/// A row that works as a button: click, Tab plus Enter or Space, and
/// announced as a (selected) button by screen readers.
class _Selectable extends StatefulWidget {
  const _Selectable({
    required this.selected,
    required this.style,
    required this.onTap,
    required this.child,
  });

  final bool selected;
  final _Style style;
  final VoidCallback onTap;
  final Widget child;

  @override
  State<_Selectable> createState() => _SelectableState();
}

class _SelectableState extends State<_Selectable> {
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final style = widget.style;
    return Semantics(
      container: true,
      button: true,
      selected: widget.selected,
      child: FocusableActionDetector(
        mouseCursor: SystemMouseCursors.click,
        onShowFocusHighlight: (v) => setState(() => _focused = v),
        actions: {
          ActivateIntent: CallbackAction<ActivateIntent>(onInvoke: (_) {
            widget.onTap();
            return null;
          }),
        },
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.onTap,
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              if (widget.selected || _focused)
                Positioned(
                  left: -8,
                  right: -8,
                  top: -4,
                  bottom: -4,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: widget.selected ? style.hairline : null,
                      border: _focused
                          ? Border.all(color: style.accent, width: 2)
                          : null,
                      borderRadius: BorderRadius.circular(8),
                    ),
                  ),
                ),
              widget.child,
            ],
          ),
        ),
      ),
    );
  }
}

enum _Screen { overview, details, assumptions }

/// A thin bar filled for [share] (0 to 1) of its width.
class _ShareBar extends StatelessWidget {
  const _ShareBar(this.share, this.color, this.track);
  final double share;
  final Color color;
  final Color track;

  @override
  Widget build(BuildContext context) => ClipRRect(
        borderRadius: BorderRadius.circular(2),
        child: SizedBox(
          height: 4,
          child: ColoredBox(
            color: track,
            child: FractionallySizedBox(
              alignment: Alignment.centerLeft,
              widthFactor: share.clamp(0, 1).toDouble(),
              child: ColoredBox(color: color),
            ),
          ),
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

/// The chosen metric per day. Hovering a bar highlights it and shows its day and value in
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
      !listEquals(old.values, values) ||
      old.color != color ||
      old.hovered != hovered;
}
