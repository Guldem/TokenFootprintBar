import 'factors.dart';
import 'models.dart';

/// Estimated footprint. Energy is total facility energy (IT energy × PUE).
class Impact {
  const Impact(
      {this.tokens = 0, this.energyWh = 0, this.co2G = 0, this.waterL = 0});

  /// The tokens the estimate is based on: counted, so equal in every
  /// scenario.
  final double tokens;
  final double energyWh;
  final double co2G;
  final double waterL;

  static const zero = Impact();

  Impact operator +(Impact o) => Impact(
        tokens: tokens + o.tokens,
        energyWh: energyWh + o.energyWh,
        co2G: co2G + o.co2G,
        waterL: waterL + o.waterL,
      );
}

class ImpactRange {
  const ImpactRange(this.low, this.mid, this.high);
  final Impact low;
  final Impact mid;
  final Impact high;

  static const zero = ImpactRange(Impact.zero, Impact.zero, Impact.zero);

  ImpactRange operator +(ImpactRange o) =>
      ImpactRange(low + o.low, mid + o.mid, high + o.high);
}

Impact computeImpact(
    Factors f, Scenario s, String model, TokenCounts tokens) {
  final outputWh = f.forModel(model).outputWhPer1k.of(s);
  final weightedTokens = tokens.output +
      tokens.input * f.inputWeight.of(s) +
      tokens.cacheWrite * f.cacheWriteWeight.of(s) +
      tokens.cacheRead * f.cacheReadWeight.of(s);

  final itKwh = weightedTokens / 1000 * outputWh / 1000;
  final totalKwh = itKwh * f.pue.of(s);

  return Impact(
    tokens: tokens.total.toDouble(),
    energyWh: totalKwh * 1000,
    co2G: totalKwh * f.gridCo2GPerKwh.of(s),
    // On-site cooling water scales with IT energy (that is how WUE is
    // defined); water used to generate electricity scales with total energy.
    waterL: itKwh * f.waterCoolingLPerKwh.of(s) +
        totalKwh * f.gridWaterLPerKwh.of(s),
  );
}

ImpactRange computeRange(Factors f, String model, TokenCounts tokens) =>
    ImpactRange(
      computeImpact(f, Scenario.low, model, tokens),
      computeImpact(f, Scenario.mid, model, tokens),
      computeImpact(f, Scenario.high, model, tokens),
    );

ImpactRange sumRange(Factors f, Iterable<DailyUsage> usage) {
  var total = ImpactRange.zero;
  for (final u in usage) {
    total += computeRange(f, u.model, u.tokens);
  }
  return total;
}
