import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:tokenfootprint/core/calculator.dart';
import 'package:tokenfootprint/core/factors.dart';
import 'package:tokenfootprint/core/format.dart';
import 'package:tokenfootprint/core/models.dart';
import 'package:tokenfootprint/core/summary.dart';

const yaml = '''
models:
  - match: "*opus*"
    output_wh_per_1k_tokens: { low: 1, mid: 2, high: 4 }
  - match: "default"
    output_wh_per_1k_tokens: 1
token_weights:
  input: 0.1
  cache_write: 0.1
  cache_read: { low: 0, mid: 0.01, high: 0.02 }
datacenter:
  pue: { low: 1, mid: 1.5, high: 2 }
  water_cooling_l_per_kwh: 1
grid:
  co2_g_per_kwh: { low: 100, mid: 400, high: 800 }
  water_l_per_kwh: 2
equivalents:
  car_co2_g_per_km: 160
  glass_of_water_l: 0.2
  kettle_boil_wh: 110
''';

void main() {
  final f = Factors.parse(yaml);

  group('Factors', () {
    test('the bundled defaults parse', () {
      final bundled = Factors.parse(File('assets/factors.yaml').readAsStringSync());
      expect(bundled.forModel('claude-opus-4-6').match, '*opus*');
      expect(bundled.forModel('claude-opus-4.6').match, '*opus*');
      expect(bundled.forModel('claude-fable-5-2').match, '*fable*');
      expect(bundled.forModel('gemini-3.8-flash').match, 'gemini*flash*');
      expect(bundled.forModel('gpt-5.3-codex').match, 'gpt-*');
      expect(bundled.isUnknown('some-new-model'), isTrue);
    });

    test('first matching pattern wins, case-insensitive, else default', () {
      expect(f.forModel('Claude-OPUS-5').outputWhPer1k.mid, 2);
      expect(f.forModel('gemini-flash').isDefault, isTrue);
    });

    test('a single number applies to all scenarios', () {
      expect(f.inputWeight.low, 0.1);
      expect(f.inputWeight.high, 0.1);
    });

    test('rejects low > mid, missing default and broken YAML with a reason', () {
      expect(
          () => Factors.parse(yaml.replaceFirst('low: 1, mid: 2', 'low: 3, mid: 2')),
          throwsA(isA<FactorsException>().having(
              (e) => e.message, 'message', contains('low <= mid <= high'))));
      expect(() => Factors.parse(yaml.replaceFirst('"default"', '"x"')),
          throwsA(isA<FactorsException>()));
      expect(
          () => Factors.parse('models: [\n  oops'),
          throwsA(isA<FactorsException>()
              .having((e) => e.message, 'message', contains('line'))));
      expect(() => Factors.parse(yaml.replaceFirst('pue: { low: 1', 'pue: { low: 0.5')),
          throwsA(isA<FactorsException>()));
    });
  });

  group('calculator', () {
    test('mid scenario by hand', () {
      // 1000 output + 10_000 input*0.1 + 100_000 cache_read*0.01 = 3000
      // weighted tokens -> 3 * 2 Wh = 6 Wh IT -> x1.5 PUE = 9 Wh.
      final i = computeImpact(
          f,
          Scenario.mid,
          'claude-opus-5',
          const TokenCounts(output: 1000, input: 10000, cacheRead: 100000));
      expect(i.energyWh, closeTo(9, 1e-9));
      expect(i.co2G, closeTo(0.009 * 400, 1e-9));
      // cooling on IT energy (0.006 kWh x 1) + generation on total (0.009 x 2)
      expect(i.waterL, closeTo(0.006 + 0.018, 1e-9));
    });

    test('low <= mid <= high', () {
      final r = computeRange(f, 'claude-opus-5',
          const TokenCounts(output: 500, cacheRead: 90000, cacheWrite: 2000));
      expect(r.low.co2G, lessThan(r.mid.co2G));
      expect(r.mid.co2G, lessThan(r.high.co2G));
    });
  });

  group('summary', () {
    const t = TokenCounts(output: 1000);
    // Wednesday 2026-12-02.
    final now = DateTime(2026, 12, 2, 15);
    final daily = [
      const DailyUsage(day: '2026-11-29', source: 'a', model: 'm', tokens: t),
      const DailyUsage(day: '2026-11-30', source: 'a', model: 'm', tokens: t),
      const DailyUsage(day: '2026-12-01', source: 'b', model: 'm', tokens: t),
      const DailyUsage(day: '2026-12-02', source: 'a', model: 'm', tokens: t),
      const DailyUsage(day: '2026-12-02', source: 'b', model: 'm', tokens: t),
      const DailyUsage(day: '2026-12-02', source: 'b', model: 'm', tokens: t),
    ];

    test('periods: today, week from Monday, calendar month', () {
      expect(periodStart(Period.week, now), '2026-11-30');
      expect(periodStart(Period.month, now), '2026-12-01');
      double wh(Period p) => summarize(f, daily, p, now).impact.mid.energyWh;
      expect(wh(Period.today), closeTo(3 * 1.5, 1e-9));
      expect(wh(Period.week), closeTo(5 * 1.5, 1e-9));
      expect(wh(Period.month), closeTo(4 * 1.5, 1e-9));
    });

    test('source share sums to 1, largest first', () {
      final share = summarize(f, daily, Period.today, now).sourceShare;
      expect(share.keys.toList(), ['b', 'a']);
      expect(share['b'], closeTo(2 / 3, 1e-9));
    });

    test('by model: largest first, shares sum to 1', () {
      const big = TokenCounts(output: 3000);
      final models = byModel(
          f,
          [
            ...daily,
            const DailyUsage(
                day: '2026-12-02', source: 'a', model: 'other', tokens: big),
            const DailyUsage(
                day: '2026-11-01', source: 'a', model: 'old', tokens: big),
          ],
          Period.today,
          now,
          Metric.energy);
      expect([for (final m in models) m.model], ['other', 'm']);
      expect(models.first.tokens.output, 3000);
      expect(models.fold(0.0, (sum, m) => sum + m.share), closeTo(1, 1e-9));
      expect(byModel(f, daily, Period.today, DateTime(2030), Metric.co2),
          isEmpty);
      // Tokens are counted, so the same in every scenario.
      final r = models.first.impact;
      expect(r.mid.of(Metric.tokens), models.first.tokens.total);
      expect(r.low.tokens, r.high.tokens);
    });

    test('last 7 days, oldest first, gaps are zero', () {
      final days = lastDays(f, daily, now);
      expect(days.length, 7);
      expect(days.first.energyWh, 0);
      expect(days.last.energyWh, closeTo(4.5, 1e-9));
    });

    test('empty period', () {
      expect(summarize(f, const [], Period.today, now).isEmpty, isTrue);
    });
  });

  group('format', () {
    test('scales units', () {
      expect(formatMetric(Metric.energy, 420, 'en'), '420 Wh');
      expect(formatMetric(Metric.energy, 1234, 'en'), '1.23 kWh');
      expect(formatMetric(Metric.co2, 118.4, 'nl'), '118 g');
      expect(formatMetric(Metric.co2, 2500, 'nl'), '2,5 kg');
      expect(formatMetric(Metric.water, 0.26, 'en'), '260 mL');
      expect(formatMetric(Metric.water, 0, 'en'), '0 L');
      expect(formatMetric(Metric.tokens, 12345678, 'en'), '12.3M');
      expect(formatMetric(Metric.tokens, 0, 'nl'), '0');
      expect(formatNumber(0.0005, 'nl'), '0,0005');
      expect(formatNumber(0.003, 'en'), '0.003');
      expect(formatNumber(0.25, 'en'), '0.25');
      expect(formatNumber(1.15, 'en'), '1.15');
    });
  });

  group('grid regions', () {
    final bundled = File('assets/factors.yaml').readAsStringSync();

    test('bundled config matches the built-in regions', () {
      expect([
        for (final r in Factors.parse(bundled).gridRegions)
          (r.id, r.nl, r.en, r.co2GPerKwh)
      ], [
        for (final r in defaultGridRegions) (r.id, r.nl, r.en, r.co2GPerKwh)
      ]);
    });

    test('a picked region replaces the grid CO2 in all scenarios', () {
      final f = Factors.parse(bundled);
      const tokens = TokenCounts(output: 1000000);
      final file = computeRange(f, 'claude-sonnet-5', tokens);
      final eu = computeRange(f.withGridRegion('eu'), 'claude-sonnet-5', tokens);
      expect(eu.mid.co2G, closeTo(file.mid.co2G * 210 / 350, 1e-9));
      expect(eu.high.co2G, closeTo(file.high.co2G * 210 / 570, 1e-9));
      // Energy and water do not depend on the region.
      expect(eu.mid.energyWh, file.mid.energyWh);
      expect(eu.mid.waterL, file.mid.waterL);
      expect(f.withGridRegion(null), same(f));
      expect(f.withGridRegion('atlantis'), same(f));
    });

    test('a broken region is reported with its place', () {
      expect(
        () => Factors.parse(bundled.replaceFirst(
            'en: European Union, co2_g_per_kwh: 210',
            'en: European Union, co2_g_per_kwh: lots')),
        throwsA(isA<FactorsException>().having((e) => e.message, 'message',
            contains('grid.regions[1].co2_g_per_kwh'))),
      );
    });
  });

  group('equivalents', () {
    test('bundled config matches the built-in ladders', () {
      final f = Factors.parse(File('assets/factors.yaml').readAsStringSync());
      for (final (parsed, builtIn) in [
        (f.energyEquivalents, defaultEnergyEquivalents),
        (f.co2Equivalents, defaultCo2Equivalents),
        (f.waterEquivalents, defaultWaterEquivalents),
      ]) {
        expect([for (final e in parsed) (e.emoji, e.size, e.nl, e.en)],
            [for (final e in builtIn) (e.emoji, e.size, e.nl, e.en)]);
      }
    });

    test('the comparison grows with the value', () {
      String pick(double l) =>
          pickEquivalent(defaultWaterEquivalents, l).en;
      expect(pick(0.0001), 'teaspoons of water');
      expect(pick(0.05), 'teaspoons of water');
      expect(pick(3), 'glasses of water');
      expect(pick(10), 'buckets of water');
      expect(pick(400), 'bathtubs');
      expect(pick(5e6), 'Olympic swimming pools');
    });

    test('a broken ladder is reported with its place', () {
      expect(
        () => Factors.parse(File('assets/factors.yaml')
            .readAsStringSync()
            .replaceFirst('l: 10,', 'l: 0,')),
        throwsA(isA<FactorsException>().having((e) => e.message, 'message',
            contains('equivalents.water[2].l'))),
      );
    });

    test('a mistyped ladder name is reported', () {
      final yaml = File('assets/factors.yaml').readAsStringSync();
      expect(
        () => Factors.parse(yaml.replaceFirst('  water:  #', '  watr:  #')),
        throwsA(isA<FactorsException>()
            .having((e) => e.message, 'message', contains('equivalents.watr'))),
      );
      // Single values from before ladders existed are still accepted.
      Factors.parse('$yaml\n  car_co2_g_per_km: 163\n');
    });

    test('a value just under a unit limit moves to the next unit', () {
      expect(formatMetric(Metric.co2, 999.6, 'nl'), '1 kg');
      expect(formatMetric(Metric.co2, 999.4, 'nl'), '999 g');
      expect(formatMetric(Metric.water, 0.9996, 'en'), '1 L');
      expect(formatMetric(Metric.energy, 0, 'en'), '0 Wh');
      expect(formatCount(999900, 'en'), '1M');
      expect(formatCount(999400, 'en'), '999k');
    });

    test('token counts are compact', () {
      expect(formatCount(950, 'nl'), '950');
      expect(formatCount(45600, 'nl'), '45,6k');
      expect(formatCount(12345678, 'nl'), '12,3 mln');
      expect(formatCount(12345678, 'en'), '12.3M');
      expect(formatCount(2500000000, 'en'), '2.5B');
    });
  });
}
