import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart';
import 'package:tokenfootprint/core/usage_db.dart';
import 'package:tokenfootprint/sources/claude_code_source.dart';
import 'package:tokenfootprint/sources/opencode_source.dart';
import 'package:tokenfootprint/sources/sync.dart';

String claudeLine(String id,
        {int output = 10, String model = 'claude-opus-4-6', String type = 'assistant'}) =>
    jsonEncode({
      'type': type,
      'timestamp': '2026-12-01T10:00:00.000Z',
      'uuid': 'u-$id',
      'message': {
        'id': id,
        'model': model,
        'usage': {
          'input_tokens': 2,
          'output_tokens': output,
          'cache_creation_input_tokens': 300,
          'cache_read_input_tokens': 4000,
        },
      },
    });

void main() {
  late Directory tmp;
  late UsageDb db;

  setUp(() {
    tmp = Directory.systemTemp.createTempSync('tokenfootprint_test');
    db = UsageDb.inMemory();
  });
  tearDown(() {
    db.close();
    tmp.deleteSync(recursive: true);
  });

  int totalOutput() => db.daily().fold(0, (a, d) => a + d.tokens.output);

  group('Claude Code', () {
    late File log;
    late ClaudeCodeSource source;
    setUp(() {
      final dir = Directory('${tmp.path}/projects/p1/sub')..createSync(recursive: true);
      log = File('${dir.path}/session.jsonl');
      source = ClaudeCodeSource('${tmp.path}/projects');
    });

    test('reads usage, skips other lines and broken JSON', () {
      log.writeAsStringSync([
        '{"type":"user","message":{"content":"mentions \\"usage\\""}}',
        'not json "usage"',
        claudeLine('m1'),
        claudeLine('m2', model: '<synthetic>'),
        claudeLine('m3', type: 'system'),
        '',
      ].join('\n'));
      source.sync(db);
      final d = db.daily().single;
      expect(d.source, 'claude_code');
      expect(d.model, 'claude-opus-4-6');
      expect(d.tokens.input, 2);
      expect(d.tokens.output, 10);
      expect(d.tokens.cacheWrite, 300);
      expect(d.tokens.cacheRead, 4000);
    });

    test('a repeated message counts once and keeps the highest count', () {
      log.writeAsStringSync('${claudeLine('m1', output: 3)}\n${claudeLine('m1', output: 10)}\n');
      // The same message copied into a resumed session file.
      File('${tmp.path}/projects/p1/other.jsonl')
          .writeAsStringSync('${claudeLine('m1', output: 10)}\n');
      source.sync(db);
      expect(totalOutput(), 10);
    });

    test('incremental: only new lines, and a half-written line waits', () {
      log.writeAsStringSync('${claudeLine('m1')}\n');
      source.sync(db);
      final half = claudeLine('m2');
      log.writeAsStringSync(half.substring(0, 40), mode: FileMode.append);
      source.sync(db);
      expect(totalOutput(), 10);
      log.writeAsStringSync('${half.substring(40)}\n', mode: FileMode.append);
      source.sync(db);
      expect(totalOutput(), 20);
      source.sync(db);
      expect(totalOutput(), 20);
    });

    test('a missing folder is simply empty', () {
      ClaudeCodeSource('${tmp.path}/nope').sync(db);
      expect(db.daily(), isEmpty);
    });
  });

  group('OpenCode', () {
    late String path;
    void put(String id, int updated, Map<String, Object?> data) {
      final o = sqlite3.open(path);
      o.execute(
          'CREATE TABLE IF NOT EXISTS message (id TEXT PRIMARY KEY, session_id TEXT, '
          'time_created INTEGER, time_updated INTEGER, data TEXT)');
      o.execute('INSERT OR REPLACE INTO message VALUES (?, ?, ?, ?, ?)',
          [id, 's', updated, updated, jsonEncode(data)]);
      o.close();
    }

    Map<String, Object?> assistant({int output = 100, int reasoning = 0}) => {
          'role': 'assistant',
          'modelID': 'gemini-3.8-flash',
          'providerID': 'github-copilot',
          'time': {'created': 1790234339460},
          'tokens': {
            'input': 5,
            'output': output,
            'reasoning': reasoning,
            'cache': {'read': 1000, 'write': 7},
          },
        };

    setUp(() => path = '${tmp.path}/opencode.db');

    test('reads assistant messages; reasoning counts as output', () {
      put('a', 10, assistant(output: 100, reasoning: 20));
      put('u', 11, {'role': 'user', 'time': {'created': 1790234339460}});
      OpenCodeSource(path).sync(db);
      final d = db.daily().single;
      expect(d.source, 'opencode');
      expect(d.model, 'gemini-3.8-flash');
      expect(d.tokens.output, 120);
      expect(d.tokens.input, 5);
      expect(d.tokens.cacheRead, 1000);
      expect(d.tokens.cacheWrite, 7);
    });

    test('a message that grows is updated, not added again', () {
      put('a', 10, assistant(output: 100));
      OpenCodeSource(path).sync(db);
      put('a', 20, assistant(output: 250));
      put('b', 21, assistant(output: 1));
      OpenCodeSource(path).sync(db);
      OpenCodeSource(path).sync(db);
      expect(totalOutput(), 251);
    });

    test('current versions: session_message table, model under model.id', () {
      put('old', 10, assistant(output: 100));
      final o = sqlite3.open(path);
      o.execute('CREATE TABLE session_message (id TEXT PRIMARY KEY, session_id TEXT, '
          'type TEXT, seq INTEGER, time_created INTEGER, time_updated INTEGER, data TEXT)');
      Map<String, Object?> v2(int output) => {
            'model': {'id': 'claude-opus-5-5', 'providerID': 'anthropic'},
            'time': {'created': 1796122569037},
            'tokens': {
              'input': 2,
              'output': output,
              'reasoning': 32,
              'cache': {'read': 0, 'write': 36919},
            },
          };
      void add(String id, String type, Object? data) => o.execute(
          'INSERT INTO session_message VALUES (?, ?, ?, 0, 5, 5, ?)',
          [id, 's', type, jsonEncode(data)]);
      add('new', 'assistant', v2(91));
      add('old', 'assistant', assistant(output: 100)); // migrated copy
      add('usr', 'user', {'time': {'created': 1}});
      add('streaming', 'assistant', {'model': {'id': 'claude-opus-5-5'}});
      o.close();

      OpenCodeSource(path).sync(db);
      expect(totalOutput(), 100 + 91 + 32);
      expect(db.daily().map((d) => d.model).toSet(),
          {'gemini-3.8-flash', 'claude-opus-5-5'});
    });

    test('never writes to the OpenCode database', () {
      put('a', 10, assistant());
      final before = File(path).readAsBytesSync();
      OpenCodeSource(path).sync(db);
      expect(File(path).readAsBytesSync(), before);
    });

    test('a missing database is simply empty', () {
      OpenCodeSource('${tmp.path}/none.db').sync(db);
      expect(db.daily(), isEmpty);
    });
  });

  test('syncAll keeps going when one source is unreadable', () {
    File('${tmp.path}/opencode.db').writeAsStringSync('this is not sqlite');
    final dir = Directory('${tmp.path}/projects')..createSync();
    File('${dir.path}/s.jsonl').writeAsStringSync('${claudeLine('m1')}\n');
    final result = syncAll(SyncPaths(
      storePath: '${tmp.path}/store.sqlite',
      claudeProjectsDir: dir.path,
      openCodeDbPath: '${tmp.path}/opencode.db',
    ));
    expect(result.failedSources, ['opencode']);
    expect(result.daily.single.source, 'claude_code');
  });
}
