import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:tokenfootprint/app/controller.dart';
import 'package:tokenfootprint/core/config_install.dart';
import 'package:tokenfootprint/core/format.dart';

void main() {
  late Directory tmp;
  late AppPaths paths;

  setUp(() {
    tmp = Directory.systemTemp.createTempSync('tokenfootprint_controller');
    paths = AppPaths(dataDir: '${tmp.path}/data', home: '${tmp.path}/home');
    Directory(paths.dataDir).createSync();
  });
  tearDown(() => tmp.deleteSync(recursive: true));

  /// A controller as after a restart: it only knows what is on disk.
  AppController restarted() => AppController(paths)..loadSettings();

  String config() => File(paths.configFile).readAsStringSync();

  group('default values after an update', () {
    test('a missing config is created', () {
      final c = restarted()..installConfig('v1');
      expect(config(), 'v1');
      expect(c.newDefaultsAvailable, isFalse);
    });

    test('an untouched config gets the new defaults', () {
      restarted().installConfig('v1');
      final c = restarted()..installConfig('v2');
      expect(config(), 'v2');
      expect(c.newDefaultsAvailable, isFalse);
      expect(File(paths.logFile).readAsStringSync(), contains('config:'));
    });

    test('an edited config is kept and the new defaults are offered', () {
      restarted().installConfig('v1');
      File(paths.configFile).writeAsStringSync('mine');
      expect(
        restarted()..installConfig('v1'),
        isA<AppController>().having(
          (c) => c.newDefaultsAvailable,
          'newDefaultsAvailable',
          isFalse,
        ),
      );

      final c = restarted()..installConfig('v2');
      expect(config(), 'mine');
      expect(c.newDefaultsAvailable, isTrue);
    });

    test('keeping the own config stops the offer', () {
      restarted().installConfig('v1');
      File(paths.configFile).writeAsStringSync('mine');
      (restarted()..installConfig('v2')).keepOwnConfig();

      final c = restarted()..installConfig('v2');
      expect(config(), 'mine');
      expect(c.newDefaultsAvailable, isFalse);
      // The next version offers again.
      expect((restarted()..installConfig('v3')).newDefaultsAvailable, isTrue);
    });

    test('switching to the new defaults keeps a backup', () {
      restarted().installConfig('v1');
      File(paths.configFile).writeAsStringSync('mine');
      final c = restarted()..installConfig('v2');
      c.useNewDefaults();
      expect(config(), 'v2');
      expect(File(paths.configBackupFile).readAsStringSync(), 'mine');
      expect(c.newDefaultsAvailable, isFalse);
      expect((restarted()..installConfig('v2')).newDefaultsAvailable, isFalse);
    });

    test('a config from before fingerprints existed is never overwritten', () {
      File(paths.configFile).writeAsStringSync('old or edited, unknown');
      final c = restarted()..installConfig('v2');
      expect(config(), 'old or edited, unknown');
      expect(c.newDefaultsAvailable, isTrue);
    });

    test('line endings do not count as an edit', () {
      expect(configFingerprint('a\r\nb\r\n'), configFingerprint('a\nb\n'));
      expect(configFingerprint('a'), isNot(configFingerprint('b')));
    });
  });

  test('a broken config keeps the last valid values', () {
    final good = File('assets/factors.yaml').readAsStringSync();
    File(paths.configFile).writeAsStringSync(good);
    final c = restarted()..reloadConfig();
    final factors = c.factors;
    expect(factors, isNotNull);
    expect(c.configError, isNull);

    File(paths.configFile)
      ..writeAsStringSync('models: nonsense')
      ..setLastModifiedSync(DateTime.now().add(const Duration(seconds: 5)));
    c.reloadConfig();
    expect(c.configError, contains('models'));
    expect(c.factors, same(factors));
  });

  test('the picked grid region is remembered and applied', () {
    final bundled = File('assets/factors.yaml').readAsStringSync();
    File(paths.configFile).writeAsStringSync(bundled);
    final c = restarted()..reloadConfig();
    expect(c.factors!.gridCo2GPerKwh.mid, 350);
    c.setGridRegion('eu');
    expect(c.factors!.gridCo2GPerKwh.low, 210);

    final again = restarted()..reloadConfig();
    expect(again.gridRegion, 'eu');
    expect(again.factors!.gridCo2GPerKwh.high, 210);
    again.setGridRegion(null);
    expect(again.factors!.gridCo2GPerKwh.mid, 350);
    expect(restarted().gridRegion, isNull);
  });

  test('the chosen metric is remembered', () {
    restarted().setMenuBarMetric(Metric.water);
    expect(restarted().menuBarMetric, Metric.water);
  });

  test('a source that cannot be read is logged once while it lasts', () async {
    final db = File('${paths.home}/.local/share/opencode/opencode.db')
      ..createSync(recursive: true)
      ..writeAsStringSync('this is not sqlite');
    final c = restarted();
    await c.refresh();
    await c.refresh();
    expect(c.failedSources, ['opencode']);
    final lines = File(paths.logFile).readAsLinesSync();
    expect(lines, hasLength(1));
    expect(lines.single, contains('opencode: '));

    db.deleteSync();
    await c.refresh();
    expect(c.failedSources, isEmpty);
  });

  test(
    'a data folder that cannot be written does not throw on refresh',
    () async {
      final blocked = File('${tmp.path}/blocked')..writeAsStringSync('');
      final c = AppController(
        AppPaths(dataDir: '${blocked.path}/data', home: '${tmp.path}/home'),
      );
      await c.refresh();
      expect(c.hasSynced, isTrue);
      expect(c.failedSources, isNotEmpty);
    },
  );
}
