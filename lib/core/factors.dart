import 'package:yaml/yaml.dart';

import 'models.dart';

/// A value in the three scenarios.
class Range3 {
  const Range3(this.low, this.mid, this.high);
  const Range3.all(double v) : this(v, v, v);

  final double low;
  final double mid;
  final double high;

  double of(Scenario s) => switch (s) {
        Scenario.low => low,
        Scenario.mid => mid,
        Scenario.high => high,
      };
}

class ModelFactors {
  ModelFactors({required this.match, required this.outputWhPer1k})
      : _pattern = _globToRegExp(match);

  /// Glob pattern (`*` wildcard, case-insensitive) or the literal `default`.
  final String match;

  /// Wh of IT energy per 1,000 output tokens.
  final Range3 outputWhPer1k;

  final RegExp _pattern;

  bool get isDefault => match == 'default';

  bool matches(String model) => _pattern.hasMatch(model);

  static RegExp _globToRegExp(String glob) {
    final escaped = glob.split('*').map(RegExp.escape).join('.*');
    return RegExp('^$escaped\$', caseSensitive: false);
  }
}

/// One step of a comparison ladder, e.g. "buckets of water" of 10 L each.
class Equivalent {
  const Equivalent(this.emoji, this.size, this.nl, this.en);

  final String emoji;

  /// Size of one unit in the metric's base unit: Wh, g or L.
  final double size;
  final String nl;
  final String en;

  String label(String locale) => locale == 'nl' ? nl : en;
}

/// The largest step that fits at least once in [value]; the smallest step
/// when none does. [ladder] is sorted by size.
Equivalent pickEquivalent(List<Equivalent> ladder, double value) {
  var best = ladder.first;
  for (final e in ladder) {
    if (value >= e.size) best = e;
  }
  return best;
}

/// Used when the config file has no ladder (files from before ladders
/// existed). Keep in sync with `assets/factors.yaml`; a test checks this.
const defaultEnergyEquivalents = [
  Equivalent('💡', 0.13, 'minuten een ledlamp aan', 'minutes of an LED bulb'),
  Equivalent('📱', 20, 'keer je telefoon opladen', 'phone charges'),
  Equivalent('🫖', 110, 'liter water koken', 'litres of water boiled'),
  Equivalent('🧺', 700, 'wasbeurten', 'laundry loads'),
  Equivalent('🏠', 6700, 'dagen stroom voor een huishouden',
      'days of electricity for a household'),
  Equivalent('🏘️', 2430000, 'jaar stroom voor een huishouden',
      'years of electricity for a household'),
];
const defaultCo2Equivalents = [
  Equivalent('🚶', 0.19, 'meter autorijden', 'metres by car'),
  Equivalent('🚗', 190, 'km autorijden', 'km by car'),
  Equivalent('🛣️', 95000, 'autoritten Amsterdam–Parijs',
      'car trips Amsterdam–Paris'),
  Equivalent('✈️', 920000, 'vluchten Amsterdam–New York',
      'flights Amsterdam–New York'),
];
const defaultWaterEquivalents = [
  Equivalent('🥄', 0.005, 'theelepels water', 'teaspoons of water'),
  Equivalent('🥛', 0.2, 'glazen water', 'glasses of water'),
  Equivalent('🪣', 10, 'emmers water', 'buckets of water'),
  Equivalent('🛁', 140, 'badkuipen', 'bathtubs'),
  Equivalent('🚛', 30000, 'tankwagens', 'tank trucks'),
  Equivalent('🏊', 2500000, 'olympische zwembaden', 'Olympic swimming pools'),
];

/// A grid the user can pick instead of `grid.co2_g_per_kwh`.
class GridRegion {
  const GridRegion(this.id, this.nl, this.en, this.co2GPerKwh);

  /// Stable key, stored in the settings.
  final String id;
  final String nl;
  final String en;
  final double co2GPerKwh;

  String label(String locale) => locale == 'nl' ? nl : en;
}

/// Used when the config file has no `grid.regions`. Keep in sync with
/// `assets/factors.yaml`; a test checks this.
const defaultGridRegions = [
  GridRegion('us', 'Verenigde Staten', 'United States', 350),
  GridRegion('eu', 'Europese Unie', 'European Union', 210),
  GridRegion('nl', 'Nederland', 'Netherlands', 262),
  GridRegion('world', 'Wereld', 'World', 458),
];

class FactorsException implements Exception {
  FactorsException(this.message);
  final String message;
  @override
  String toString() => message;
}

/// All assumptions the estimate rests on, loaded from `factors.yaml`.
class Factors {
  Factors({
    required this.models,
    required this.defaultModel,
    required this.inputWeight,
    required this.cacheWriteWeight,
    required this.cacheReadWeight,
    required this.pue,
    required this.waterCoolingLPerKwh,
    required this.gridCo2GPerKwh,
    required this.gridWaterLPerKwh,
    this.energyEquivalents = defaultEnergyEquivalents,
    this.co2Equivalents = defaultCo2Equivalents,
    this.waterEquivalents = defaultWaterEquivalents,
    this.gridRegions = defaultGridRegions,
  });

  /// Specific patterns in file order; the first match wins.
  final List<ModelFactors> models;
  final ModelFactors defaultModel;

  /// Energy of one token of this kind relative to one output token.
  final Range3 inputWeight;
  final Range3 cacheWriteWeight;
  final Range3 cacheReadWeight;

  final Range3 pue;
  final Range3 waterCoolingLPerKwh;
  final Range3 gridCo2GPerKwh;
  final Range3 gridWaterLPerKwh;

  /// Comparison ladders, each sorted from small to large.
  final List<Equivalent> energyEquivalents;
  final List<Equivalent> co2Equivalents;
  final List<Equivalent> waterEquivalents;

  /// Grids the user can pick in the app, in file order.
  final List<GridRegion> gridRegions;

  /// The same assumptions with the grid's CO2 intensity of region [id] in
  /// all three scenarios; unchanged when [id] is null or unknown.
  Factors withGridRegion(String? id) {
    final region = gridRegions.where((r) => r.id == id).firstOrNull;
    if (region == null) return this;
    return Factors(
      models: models,
      defaultModel: defaultModel,
      inputWeight: inputWeight,
      cacheWriteWeight: cacheWriteWeight,
      cacheReadWeight: cacheReadWeight,
      pue: pue,
      waterCoolingLPerKwh: waterCoolingLPerKwh,
      gridCo2GPerKwh: Range3.all(region.co2GPerKwh),
      gridWaterLPerKwh: gridWaterLPerKwh,
      energyEquivalents: energyEquivalents,
      co2Equivalents: co2Equivalents,
      waterEquivalents: waterEquivalents,
      gridRegions: gridRegions,
    );
  }

  ModelFactors forModel(String model) {
    for (final m in models) {
      if (m.matches(model)) return m;
    }
    return defaultModel;
  }

  /// True when only the `default` entry applies to [model].
  bool isUnknown(String model) => forModel(model).isDefault;

  static Factors parse(String source) {
    final Object? doc;
    try {
      doc = loadYaml(source);
    } on YamlException catch (e) {
      final line = e.span?.start.line;
      throw FactorsException(
          line == null ? e.message : 'line ${line + 1}: ${e.message}');
    }
    if (doc is! YamlMap) {
      throw FactorsException('the file must contain a YAML mapping');
    }

    final version = doc['version'];
    if (version != null && version != 1) {
      throw FactorsException('version: this app only reads version 1');
    }

    final modelNodes = doc['models'];
    if (modelNodes is! YamlList || modelNodes.isEmpty) {
      throw FactorsException('models: expected a non-empty list');
    }
    final models = <ModelFactors>[];
    ModelFactors? fallback;
    for (var i = 0; i < modelNodes.length; i++) {
      final node = modelNodes[i];
      final where = 'models[$i]';
      if (node is! YamlMap) throw FactorsException('$where: expected a mapping');
      final match = node['match'];
      if (match is! String || match.isEmpty) {
        throw FactorsException('$where.match: expected a pattern');
      }
      final entry = ModelFactors(
        match: match,
        outputWhPer1k: _range(node, 'output_wh_per_1k_tokens', where),
      );
      if (entry.isDefault) {
        fallback = entry;
      } else {
        models.add(entry);
      }
    }
    if (fallback == null) {
      throw FactorsException('models: an entry with match: default is required');
    }

    final weights = _map(doc, 'token_weights');
    final datacenter = _map(doc, 'datacenter');
    final grid = _map(doc, 'grid');
    final eq = doc['equivalents'];
    if (eq != null && eq is! YamlMap) {
      throw FactorsException('equivalents: expected a mapping');
    }
    if (eq is YamlMap) {
      // A mistyped ladder name would otherwise silently fall back to the
      // built-in ladder.
      for (final key in eq.keys) {
        if (!_equivalentKeys.contains(key)) {
          throw FactorsException(
              'equivalents.$key: unknown, expected energy, co2 or water');
        }
      }
    }

    return Factors(
      models: models,
      defaultModel: fallback,
      inputWeight: _range(weights, 'input', 'token_weights'),
      cacheWriteWeight: _range(weights, 'cache_write', 'token_weights'),
      cacheReadWeight: _range(weights, 'cache_read', 'token_weights'),
      pue: _range(datacenter, 'pue', 'datacenter', min: 1),
      waterCoolingLPerKwh:
          _range(datacenter, 'water_cooling_l_per_kwh', 'datacenter'),
      gridCo2GPerKwh: _range(grid, 'co2_g_per_kwh', 'grid'),
      gridWaterLPerKwh: _range(grid, 'water_l_per_kwh', 'grid'),
      energyEquivalents:
          _ladder(eq, 'energy', 'wh') ?? defaultEnergyEquivalents,
      co2Equivalents: _ladder(eq, 'co2', 'g') ?? defaultCo2Equivalents,
      waterEquivalents: _ladder(eq, 'water', 'l') ?? defaultWaterEquivalents,
      gridRegions: _regions(grid) ?? defaultGridRegions,
    );
  }

  /// Reads `grid.regions`: a list of `{id, nl, en, co2_g_per_kwh}`. Returns
  /// null when the list is absent.
  static List<GridRegion>? _regions(YamlMap grid) {
    final list = grid['regions'];
    if (list == null) return null;
    if (list is! YamlList) {
      throw FactorsException('grid.regions: expected a list');
    }
    final result = <GridRegion>[];
    for (var i = 0; i < list.length; i++) {
      final node = list[i];
      final where = 'grid.regions[$i]';
      if (node is! YamlMap) throw FactorsException('$where: expected a mapping');
      final id = node['id'];
      final nl = node['nl'];
      final en = node['en'];
      final co2 = node['co2_g_per_kwh'];
      if (id is! String || id.isEmpty || result.any((r) => r.id == id)) {
        throw FactorsException('$where.id: expected a unique name');
      }
      if (nl is! String || en is! String) {
        throw FactorsException('$where: expected texts for nl and en');
      }
      if (co2 is! num || co2 < 0) {
        throw FactorsException(
            '$where.co2_g_per_kwh: expected a number of 0 or more');
      }
      result.add(GridRegion(id, nl, en, co2.toDouble()));
    }
    return result;
  }

  /// The ladders, plus the single values of files from before ladders
  /// existed (those are ignored).
  static const _equivalentKeys = {
    'energy',
    'co2',
    'water',
    'car_co2_g_per_km',
    'glass_of_water_l',
    'kettle_boil_wh',
  };

  static YamlMap _map(YamlMap parent, String key) {
    final v = parent[key];
    if (v is! YamlMap) throw FactorsException('$key: expected a mapping');
    return v;
  }

  /// Reads `equivalents.<key>`: a list of `{emoji, <unit>, nl, en}`.
  /// Returns null when the list is absent.
  static List<Equivalent>? _ladder(YamlMap? parent, String key, String unit) {
    final list = parent?[key];
    if (list == null) return null;
    final path = 'equivalents.$key';
    if (list is! YamlList || list.isEmpty) {
      throw FactorsException('$path: expected a non-empty list');
    }
    final result = <Equivalent>[];
    for (var i = 0; i < list.length; i++) {
      final node = list[i];
      final where = '$path[$i]';
      if (node is! YamlMap) throw FactorsException('$where: expected a mapping');
      final size = node[unit];
      if (size is! num || size <= 0) {
        throw FactorsException('$where.$unit: expected a number above 0');
      }
      final nl = node['nl'];
      final en = node['en'];
      if (nl is! String || en is! String) {
        throw FactorsException('$where: expected texts for nl and en');
      }
      result.add(
          Equivalent('${node['emoji'] ?? ''}', size.toDouble(), nl, en));
    }
    return result..sort((a, b) => a.size.compareTo(b.size));
  }

  /// Accepts `{low: .., mid: .., high: ..}` or a single number for all three.
  static Range3 _range(YamlMap parent, String key, String where,
      {double min = 0}) {
    final path = '$where.$key';
    final v = parent[key];
    if (v is num) {
      if (v < min) throw FactorsException('$path: must be at least $min');
      return Range3.all(v.toDouble());
    }
    if (v is! YamlMap) {
      throw FactorsException(
          '$path: expected a number or {low: .., mid: .., high: ..}');
    }
    double read(String k) {
      final n = v[k];
      if (n is! num) throw FactorsException('$path.$k: expected a number');
      if (n < min) throw FactorsException('$path.$k: must be at least $min');
      return n.toDouble();
    }

    final r = Range3(read('low'), read('mid'), read('high'));
    if (r.low > r.mid || r.mid > r.high) {
      throw FactorsException('$path: expected low <= mid <= high');
    }
    return r;
  }
}
