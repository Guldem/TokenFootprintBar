import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:nativeapi/nativeapi.dart' show LaunchAtLogin;
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../core/config_install.dart';
import '../core/factors.dart';
import '../core/format.dart';
import '../core/models.dart';
import '../sources/sync.dart';

/// Where the app keeps its own files and where it looks for the tools' logs.
class AppPaths {
  AppPaths({required this.dataDir, required this.home, this.xdgDataHome});

  final String dataDir;
  final String home;
  final String? xdgDataHome;

  String get configFile => p.join(dataDir, 'factors.yaml');
  String get settingsFile => p.join(dataDir, 'settings.json');
  String get storeFile => p.join(dataDir, 'usage.sqlite');
  String get logFile => p.join(dataDir, 'tokenfootprint.log');
  String get configBackupFile => p.join(dataDir, 'factors.backup.yaml');

  SyncPaths get sync => SyncPaths(
        storePath: storeFile,
        claudeProjectsDir: p.join(home, '.claude', 'projects'),
        openCodeDbPath: p.join(xdgDataHome ?? p.join(home, '.local', 'share'),
            'opencode', 'opencode.db'),
      );

  static Future<AppPaths> resolve() async {
    final env = Platform.environment;
    final home = env['HOME'] ?? env['USERPROFILE'] ?? '';
    final dataDir = Platform.isMacOS
        ? p.join(home, 'Library', 'Application Support', 'TokenFootprint')
        : (await getApplicationSupportDirectory()).path;
    return AppPaths(
        dataDir: dataDir, home: home, xdgDataHome: env['XDG_DATA_HOME']);
  }
}

class AppController extends ChangeNotifier {
  AppController(this.paths);

  final AppPaths paths;

  /// The assumptions to calculate with: the config file, with the grid of
  /// [gridRegion] when one is picked.
  Factors? get factors => _factors;
  set factors(Factors? value) {
    _fileFactors = value;
    _factors = value?.withGridRegion(gridRegion);
  }

  Factors? _fileFactors;
  Factors? _factors;

  /// Id of the picked grid region; null follows the config file.
  String? gridRegion;

  /// Problem in the user's config file; the previous [factors] stay active.
  String? configError;

  /// The data folder cannot be written; usage is not stored or updated.
  String? storageError;

  /// The user edited the config file and this app version has newer defaults.
  bool newDefaultsAvailable = false;

  List<DailyUsage> daily = const [];
  List<String> failedSources = const [];
  bool hasSynced = false;

  Metric menuBarMetric = Metric.co2;
  bool launchAtLogin = false;

  LaunchAtLogin? _loginItem;
  String _bundled = '';
  String? _configBase;
  final _loggedErrors = <String, String>{};
  DateTime? _configModified;
  bool _syncing = false;
  Timer? _timer;
  Timer? _debounce;
  StreamSubscription<FileSystemEvent>? _watch;

  Future<void> init() async {
    final bundled =
        _bundled = await rootBundle.loadString('assets/factors.yaml');
    // A broken or missing file still needs something to calculate with.
    factors = Factors.parse(bundled);
    loadSettings();
    try {
      Directory(paths.dataDir).createSync(recursive: true);
      installConfig(bundled);
    } on FileSystemException catch (e) {
      // Keep running on the built-in values rather than not starting at all.
      storageError = '${e.message}: ${e.path ?? paths.dataDir}';
    }
    reloadConfig();

    if (LaunchAtLogin.isSupported()) {
      _loginItem = LaunchAtLogin.create();
      launchAtLogin = _loginItem?.isEnabled ?? false;
    }

    try {
      _watch = Directory(paths.dataDir).watch().listen((event) {
        if (p.basename(event.path) != 'factors.yaml') return;
        _debounce?.cancel();
        _debounce = Timer(const Duration(milliseconds: 300), reloadConfig);
      });
    } on FileSystemException {
      // No file watching here; the config is still checked on every refresh.
    }

    _timer = Timer.periodic(const Duration(seconds: 60), (_) => refresh());
    unawaited(refresh());
  }

  bool get canLaunchAtLogin => _loginItem != null;

  /// Puts this version's defaults in place when the user's file is missing or
  /// an untouched copy of older defaults; an edited file is left alone.
  @visibleForTesting
  void installConfig(String bundled) {
    _bundled = bundled;
    final file = File(paths.configFile);
    final current = file.existsSync() ? file.readAsStringSync() : null;
    final decision = decideConfigInstall(
        current: current, bundled: bundled, base: _configBase);
    if (decision.write) {
      file.writeAsStringSync(bundled);
      if (current != null) _log('config: replaced by new default values');
    }
    newDefaultsAvailable = decision.newDefaultsAvailable;
    if (decision.base != _configBase) {
      _configBase = decision.base;
      _saveSettings();
    }
  }

  /// Replaces the user's edited config by this version's defaults; the old
  /// file is kept as `factors.backup.yaml`.
  void useNewDefaults() {
    try {
      File(paths.configFile).copySync(paths.configBackupFile);
      File(paths.configFile).writeAsStringSync(_bundled);
    } on FileSystemException catch (e) {
      _log('config: could not replace: ${e.message}');
      return;
    }
    _keepBase();
    reloadConfig();
  }

  /// Keeps the user's edited config and stops offering the new defaults.
  void keepOwnConfig() => _keepBase();

  void _keepBase() {
    _configBase = configFingerprint(_bundled);
    newDefaultsAvailable = false;
    _saveSettings();
    notifyListeners();
  }

  /// Reads new usage from all sources. Cheap when nothing changed.
  Future<void> refresh() async {
    reloadConfig();
    if (_syncing) return;
    _syncing = true;
    try {
      final syncPaths = paths.sync;
      final result = await Isolate.run(() => syncAll(syncPaths));
      daily = result.daily;
      failedSources = result.failedSources;
      _logSyncErrors(result.errors);
    } catch (e) {
      failedSources = const ['claude_code', 'opencode'];
      _logSyncErrors({'sync': '$e'});
    } finally {
      _syncing = false;
      hasSynced = true;
      notifyListeners();
    }
  }

  /// Re-reads the config file when it changed on disk.
  void reloadConfig() {
    final file = File(paths.configFile);
    final DateTime modified;
    final String text;
    try {
      modified = file.lastModifiedSync();
      if (modified == _configModified) return;
      text = file.readAsStringSync();
    } on FileSystemException {
      return;
    }
    _configModified = modified;
    try {
      factors = Factors.parse(text);
      configError = null;
    } on FactorsException catch (e) {
      configError = e.message;
    }
    notifyListeners();
  }

  /// Logs each source's error once, not on every refresh while it lasts.
  void _logSyncErrors(Map<String, String> errors) {
    _loggedErrors.removeWhere((source, _) => !errors.containsKey(source));
    errors.forEach((source, message) {
      if (_loggedErrors[source] == message) return;
      _loggedErrors[source] = message;
      _log('$source: $message');
    });
  }

  /// Appends a line to the log file in the data folder. Never throws.
  void _log(String message) {
    try {
      final file = File(paths.logFile);
      if (file.existsSync() && file.lengthSync() > 256 * 1024) {
        file.deleteSync();
      }
      final line = message.replaceAll('\n', ' ');
      file.writeAsStringSync('${DateTime.now().toIso8601String()} $line\n',
          mode: FileMode.append);
    } on FileSystemException {
      // Nowhere to log to.
    }
  }

  Future<void> openLogFile() => _open(paths.logFile);

  Future<void> openConfigFile() => _open(paths.configFile);

  Future<void> _open(String path) async {
    if (Platform.isMacOS) {
      await Process.run('open', ['-t', path]);
    } else if (Platform.isWindows) {
      await Process.run('notepad', [path]);
    } else {
      await Process.run('xdg-open', [path]);
    }
  }

  void setMenuBarMetric(Metric metric) {
    menuBarMetric = metric;
    _saveSettings();
    notifyListeners();
  }

  void setGridRegion(String? id) {
    gridRegion = id;
    factors = _fileFactors;
    _saveSettings();
    notifyListeners();
  }

  void setLaunchAtLogin(bool enabled) {
    final item = _loginItem;
    if (item == null) return;
    if (enabled) {
      item.enable();
    } else {
      item.disable();
    }
    launchAtLogin = item.isEnabled;
    notifyListeners();
  }

  @visibleForTesting
  void loadSettings() {
    try {
      final json = jsonDecode(File(paths.settingsFile).readAsStringSync());
      menuBarMetric = Metric.values.asNameMap()[json['menuBarMetric']] ??
          Metric.co2;
      final base = json['configBase'];
      if (base is String) _configBase = base;
      final region = json['gridRegion'];
      if (region is String) gridRegion = region;
      factors = _fileFactors;
    } catch (_) {
      // Missing or unreadable settings: keep the defaults.
    }
  }

  void _saveSettings() {
    try {
      File(paths.settingsFile)
          .writeAsStringSync(jsonEncode({
        'menuBarMetric': menuBarMetric.name,
        'configBase': ?_configBase,
        'gridRegion': ?gridRegion,
      }));
    } on FileSystemException {
      // The choice still applies for this run; it is just not remembered.
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    _debounce?.cancel();
    _watch?.cancel();
    super.dispose();
  }
}
