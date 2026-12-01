import 'calculator.dart';
import 'factors.dart';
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

  /// Share of the mid-scenario CO2 per source id, largest first. Sums to 1.
  final Map<String, double> sourceShare;

  bool get isEmpty => impact.high.energyWh == 0;
}

Summary summarize(
    Factors f, List<DailyUsage> daily, Period period, DateTime now) {
  final start = periodStart(period, now);
  final end = dayKey(now);
  var total = ImpactRange.zero;
  var tokens = TokenCounts.zero;
  final co2BySource = <String, double>{};
  for (final u in daily) {
    if (u.day.compareTo(start) < 0 || u.day.compareTo(end) > 0) continue;
    final r = computeRange(f, u.model, u.tokens);
    total += r;
    tokens += u.tokens;
    co2BySource[u.source] = (co2BySource[u.source] ?? 0) + r.mid.co2G;
  }
  final sum = co2BySource.values.fold(0.0, (a, b) => a + b);
  final entries = co2BySource.entries.toList()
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
