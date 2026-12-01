import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:nativeapi/nativeapi.dart' show LaunchAtLogin;
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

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

  Factors? factors;

  /// Problem in the user's config file; the previous [factors] stay active.
  String? configError;

  List<DailyUsage> daily = const [];
  List<String> failedSources = const [];
  bool hasSynced = false;

  Metric menuBarMetric = Metric.co2;
  bool launchAtLogin = false;

  LaunchAtLogin? _loginItem;
  DateTime? _configModified;
  bool _syncing = false;
  Timer? _timer;
  Timer? _debounce;
  StreamSubscription<FileSystemEvent>? _watch;

  Future<void> init() async {
    Directory(paths.dataDir).createSync(recursive: true);
    final bundled = await rootBundle.loadString('assets/factors.yaml');
    if (!File(paths.configFile).existsSync()) {
      File(paths.configFile).writeAsStringSync(bundled);
    }
    // A broken file at startup still needs something to calculate with.
    factors = Factors.parse(bundled);
    reloadConfig();
    _loadSettings();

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
    } catch (_) {
      failedSources = const ['claude_code', 'opencode'];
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

  Future<void> openConfigFile() async {
    final path = paths.configFile;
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

  void _loadSettings() {
    try {
      final json = jsonDecode(File(paths.settingsFile).readAsStringSync());
      menuBarMetric = Metric.values.asNameMap()[json['menuBarMetric']] ??
          Metric.co2;
    } catch (_) {
      // Missing or unreadable settings: keep the defaults.
    }
  }

  void _saveSettings() {
    try {
      File(paths.settingsFile)
          .writeAsStringSync(jsonEncode({'menuBarMetric': menuBarMetric.name}));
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
