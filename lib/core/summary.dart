import 'calculator.dart';
import 'factors.dart';
import 'format.dart';
import 'models.dart';

enum Period { today, week, month }

/// First day (inclusive) of [period] as a day key. Weeks start on Monday.
String periodStart(Period period, DateTime now) {
  final today = DateTime(now.year, now.month, now.day);
  return dayKey(switch (period) {
    Period.today => today,
    Period.week => DateTime(now.year, now.month, now.day - (now.weekday - 1)),
    Period.month => DateTime(now.year, now.month, 1),
  });
}

class Summary {
  const Summary({
    required this.impact,
    required this.tokens,
    required this.sourceShare,
  });

  final ImpactRange impact;

  /// All tokens in the period, over all sources and models.
  final TokenCounts tokens;

  /// Share of the mid-scenario value of one metric per source id, largest
  /// first. Sums to 1.
  final Map<String, double> sourceShare;

  bool get isEmpty => impact.high.energyWh == 0;
}

Summary summarize(
    Factors f, List<DailyUsage> daily, Period period, DateTime now,
    {Metric shareBy = Metric.co2}) {
  final start = periodStart(period, now);
  final end = dayKey(now);
  var total = ImpactRange.zero;
  var tokens = TokenCounts.zero;
  final bySource = <String, double>{};
  for (final u in daily) {
    if (u.day.compareTo(start) < 0 || u.day.compareTo(end) > 0) continue;
    final r = computeRange(f, u.model, u.tokens);
    total += r;
    tokens += u.tokens;
    bySource[u.source] = (bySource[u.source] ?? 0) + r.mid.of(shareBy);
  }
  final sum = bySource.values.fold(0.0, (a, b) => a + b);
  final entries = bySource.entries.toList()
    ..sort((a, b) => b.value.compareTo(a.value));
  return Summary(
    impact: total,
    tokens: tokens,
    sourceShare: {
      if (sum > 0)
        for (final e in entries) e.key: e.value / sum,
    },
  );
}

/// One model's part of a period.
class ModelUsage {
  const ModelUsage(this.model, this.tokens, this.impact, this.share);

  final String model;
  final TokenCounts tokens;
  final ImpactRange impact;

  /// Part of the period's mid-scenario total of the chosen metric, 0 to 1.
  final double share;
}

/// The models used in [period], over all sources, largest [metric] first.
List<ModelUsage> byModel(Factors f, List<DailyUsage> daily, Period period,
    DateTime now, Metric metric) {
  final start = periodStart(period, now);
  final end = dayKey(now);
  final tokens = <String, TokenCounts>{};
  final impact = <String, ImpactRange>{};
  for (final u in daily) {
    if (u.day.compareTo(start) < 0 || u.day.compareTo(end) > 0) continue;
    tokens[u.model] = (tokens[u.model] ?? TokenCounts.zero) + u.tokens;
    impact[u.model] = (impact[u.model] ?? ImpactRange.zero) +
        computeRange(f, u.model, u.tokens);
  }
  final total =
      impact.values.fold(0.0, (sum, r) => sum + r.mid.of(metric));
  return [
    for (final model in tokens.keys)
      ModelUsage(model, tokens[model]!, impact[model]!,
          total > 0 ? impact[model]!.mid.of(metric) / total : 0),
  ]..sort((a, b) {
      final byValue =
          b.impact.mid.of(metric).compareTo(a.impact.mid.of(metric));
      return byValue != 0 ? byValue : a.model.compareTo(b.model);
    });
}

/// Mid-scenario impact for each of the last [days] days, oldest first.
List<Impact> lastDays(Factors f, List<DailyUsage> daily, DateTime now,
    {int days = 7}) {
  final keys = [
    for (var i = days - 1; i >= 0; i--)
      dayKey(DateTime(now.year, now.month, now.day - i)),
  ];
  final byDay = {for (final k in keys) k: Impact.zero};
  for (final u in daily) {
    final current = byDay[u.day];
    if (current == null) continue;
    byDay[u.day] = current + computeImpact(f, Scenario.mid, u.model, u.tokens);
  }
  return [for (final k in keys) byDay[k]!];
}

/// Models that only the `default` entry of the config covers.
List<String> unknownModels(Factors f, List<DailyUsage> daily) {
  final result = <String>{
    for (final u in daily)
      if (f.isUnknown(u.model)) u.model,
  }.toList()
    ..sort();
  return result;
}
