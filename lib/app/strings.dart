import '../core/format.dart';
import '../core/summary.dart';

/// UI texts in Dutch and English; the system language picks one.
class Strings {
  const Strings(this.locale);

  factory Strings.forLanguage(String languageCode) =>
      Strings(languageCode == 'nl' ? 'nl' : 'en');

  final String locale;
  bool get _nl => locale == 'nl';

  String period(Period p) => switch (p) {
        Period.today => _nl ? 'Vandaag' : 'Today',
        Period.week => 'Week',
        Period.month => _nl ? 'Maand' : 'Month',
      };

  String metric(Metric m) => switch (m) {
        Metric.tokens => tokens,
        Metric.energy => _nl ? 'Energie' : 'Energy',
        Metric.co2 => 'CO₂',
        Metric.water => 'Water',
      };

  String get estimateNote => _nl
      ? 'Schatting. Tussen haakjes: laag – hoog scenario.'
      : 'Estimate. In brackets: low – high scenario.';
  String get estimateNoteShort => _nl
      ? 'Schatting, midden-scenario.'
      : 'Estimate, mid scenario.';
  String equivalent(String emoji, String n, String label) =>
      '$emoji ≈ $n $label'.trimLeft();
  String get tokens => 'Tokens';
  String tokenBreakdown(String input, String output) =>
      'input $input · output $output';
  String tokenCache(String n) => 'cache $n';
  String last7Days(Metric m) => _nl
      ? '${metric(m)} per dag, afgelopen 7 dagen'
      : '${metric(m)} per day, last 7 days';
  /// E.g. "wo 25 nov · 12,3 g".
  String dayValue(DateTime day, String value) {
    final weekdays = _nl
        ? const ['ma', 'di', 'wo', 'do', 'vr', 'za', 'zo']
        : const ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
    final months = _nl
        ? const ['jan', 'feb', 'mrt', 'apr', 'mei', 'jun', 'jul', 'aug', 'sep', 'okt', 'nov', 'dec']
        : const ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
    return '${weekdays[day.weekday - 1]} ${day.day} ${months[day.month - 1]} · $value';
  }

  String get noUsage => _nl
      ? 'Geen gebruik gevonden in deze periode.'
      : 'No usage found in this period.';
  String get loading => _nl ? 'Logs worden gelezen…' : 'Reading logs…';
  String get assumptions => _nl ? 'Aannames…' : 'Assumptions…';
  String get assumptionsTitle => _nl ? 'Aannames' : 'Assumptions';
  String get quit => _nl ? 'Stop' : 'Quit';
  String get open => 'Open';
  String get back => _nl ? 'Terug' : 'Back';
  String get openConfig => _nl ? 'Open config-bestand' : 'Open config file';
  String configError(String message) => _nl
      ? 'Fout in het config-bestand ($message). De laatste geldige waardes blijven actief.'
      : 'Error in the config file ($message). The last valid values stay active.';
  String sourceFailed(String source) => _nl
      ? '$source kon niet worden gelezen.'
      : '$source could not be read.';
  String get openLog => _nl ? 'Open logbestand' : 'Open log file';
  String storageError(String detail) => _nl
      ? 'De gegevensmap is niet beschrijfbaar ($detail). Gebruik wordt niet bijgewerkt.'
      : 'The data folder cannot be written ($detail). Usage is not updated.';
  String get storageErrorHint => _nl
      ? 'Gegevensmap niet beschrijfbaar, zie Aannames.'
      : 'Data folder cannot be written, see Assumptions.';
  String get newDefaultsHint => _nl
      ? 'Nieuwe standaardwaarden beschikbaar, zie Aannames.'
      : 'New default values available, see Assumptions.';
  String get newDefaults => _nl
      ? 'Deze versie heeft nieuwe standaardwaarden. Je aangepaste bestand is behouden. Bij overnemen wordt het bewaard als factors.backup.yaml.'
      : 'This version has new default values. Your edited file was kept. If you switch, it is saved as factors.backup.yaml.';
  String get useNewDefaults => _nl ? 'Neem over' : 'Use new values';
  String get keepOwnConfig => _nl ? 'Behoud mijne' : 'Keep mine';
  String get gridRegion => _nl ? 'Stroomnet voor CO₂' : 'Grid for CO₂';
  String get gridFromConfig => _nl ? 'Volgens config' : 'From config';
  String get details => 'Details…';
  String get detailsTitle => _nl ? 'Per model' : 'By model';
  String modelLine(String tokens, int percent) => '$tokens tokens · $percent%';
  String get menuBarShows => _nl ? 'Toon in menubalk' : 'Show in menu bar';
  String get launchAtLogin => _nl ? 'Start bij inloggen' : 'Launch at login';
  String get modelsSection => _nl
      ? 'Wh per 1.000 output-tokens'
      : 'Wh per 1,000 output tokens';
  String get weightsSection => _nl
      ? 'Gewicht t.o.v. output'
      : 'Weight relative to output';
  String get otherSection =>
      _nl ? 'Datacenter en stroomnet' : 'Data centre and grid';
  String get coolingWater =>
      _nl ? 'Koelwater (L/kWh)' : 'Cooling water (L/kWh)';
  String get gridCo2 => _nl ? 'CO₂ stroomnet (g/kWh)' : 'Grid CO₂ (g/kWh)';
  String get gridWater => _nl
      ? 'Water stroomopwekking (L/kWh)'
      : 'Water for electricity (L/kWh)';
  String get lowMidHigh => _nl ? 'laag · midden · hoog' : 'low · mid · high';
  String unknownModels(String models) => _nl
      ? 'Zonder eigen waarde, vallen onder ‘default’: $models'
      : 'No value of their own, covered by ‘default’: $models';
  String get notIncluded => _nl
      ? 'Niet meegerekend: training van modellen en productie van hardware.'
      : 'Not included: model training and hardware manufacturing.';
  String get tooltip => _nl
      ? 'TokenFootprint — geschatte impact van vandaag'
      : 'TokenFootprint — today’s estimated impact';
}
