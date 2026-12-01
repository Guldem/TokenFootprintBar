import 'dart:math' as math;

import 'package:intl/intl.dart';

import 'calculator.dart';

enum Metric { energy, co2, water }

extension MetricValue on Impact {
  /// Value in the metric's base unit: Wh, g or L.
  double of(Metric m) => switch (m) {
        Metric.energy => energyWh,
        Metric.co2 => co2G,
        Metric.water => waterL,
      };
}

/// About three significant digits, no trailing zeros. Values below 1 keep
/// two significant digits so small factors such as 0.0005 stay visible.
String formatNumber(double v, String locale) {
  final a = v.abs();
  var digits = a >= 100 ? 0 : (a >= 10 ? 1 : 2);
  if (a > 0 && a < 0.1) {
    digits = math.min(8, 1 - (math.log(a) / math.ln10).floor());
  }
  final f = NumberFormat.decimalPattern(locale)
    ..minimumFractionDigits = 0
    ..maximumFractionDigits = digits;
  return f.format(v);
}

/// Picks a readable unit, e.g. 1234 g -> "1.23 kg".
String formatMetric(Metric m, double base, String locale) {
  final steps = switch (m) {
    Metric.energy => const [(1e6, 'MWh'), (1e3, 'kWh'), (1.0, 'Wh'), (1e-3, 'mWh')],
    Metric.co2 => const [(1e6, 't'), (1e3, 'kg'), (1.0, 'g'), (1e-3, 'mg')],
    Metric.water => const [(1e3, 'm³'), (1.0, 'L'), (1e-3, 'mL')],
  };
  var (factor, unit) = steps.last;
  for (final (f, u) in steps) {
    if (base.abs() >= f) {
      (factor, unit) = (f, u);
      break;
    }
  }
  if (base == 0) (factor, unit) = steps[steps.length - 2];
  return '${formatNumber(base / factor, locale)} $unit';
}

/// Compact token count, e.g. 12345678 -> "12.3M" (nl: "12,3 mln").
String formatCount(int n, String locale) {
  final nl = locale == 'nl';
  if (n < 1000) return '$n';
  if (n < 1e6) return '${formatNumber(n / 1e3, locale)}k';
  if (n < 1e9) return '${formatNumber(n / 1e6, locale)}${nl ? ' mln' : 'M'}';
  return '${formatNumber(n / 1e9, locale)}${nl ? ' mld' : 'B'}';
}
