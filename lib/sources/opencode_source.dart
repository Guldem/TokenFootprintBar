import 'dart:io';

import 'package:sqlite3/sqlite3.dart';

import '../core/models.dart';
import '../core/usage_db.dart';
import 'usage_source.dart';

/// Reads OpenCode's SQLite database. OpenChamber runs an OpenCode server and
/// writes to the same database, so this covers both.
///
/// OpenCode has two message tables: `message` (older versions) and
/// `session_message` (current). Migrated messages are in both with the same
/// id, so the store's upsert counts them once.
class OpenCodeSource implements UsageSource {
  OpenCodeSource(this.dbPath);

  /// Normally `~/.local/share/opencode/opencode.db`.
  final String dbPath;

  static const _tables = [
    (
      name: 'message',
      model: r"json_extract(data, '$.modelID')",
      isAssistant: r"json_extract(data, '$.role') = 'assistant'",
    ),
    (
      name: 'session_message',
      model: r"json_extract(data, '$.model.id')",
      isAssistant: "type = 'assistant'",
    ),
  ];

  @override
  String get id => 'opencode';

  @override
  void sync(UsageDb db) {
    if (!File(dbPath).existsSync()) return;

    final source = sqlite3.open(dbPath, mode: OpenMode.readOnly);
    try {
      source.execute('PRAGMA busy_timeout = 2000; PRAGMA query_only = ON;');
      final existing = {
        for (final r in source
            .select("SELECT name FROM sqlite_master WHERE type = 'table'"))
          r['name'] as String,
      };
      for (final table in _tables) {
        if (!existing.contains(table.name)) continue;
        _syncTable(source, db, table.name, table.model, table.isAssistant);
      }
    } finally {
      source.close();
    }
  }

  void _syncTable(Database source, UsageDb db, String table, String modelExpr,
      String isAssistant) {
    final cursorKey = 'opencode_cursor_$table';
    final cursor = int.tryParse(db.getValue(cursorKey) ?? '') ?? 0;

    // `>=` re-reads the rows at the cursor; the upsert makes that harmless
    // and it cannot miss a message updated in the same millisecond.
    final rows = source.select('''
      SELECT id, time_updated,
             $modelExpr AS model,
             json_extract(data, '\$.time.created') AS created,
             json_extract(data, '\$.tokens.input') AS input,
             json_extract(data, '\$.tokens.output') AS output,
             json_extract(data, '\$.tokens.reasoning') AS reasoning,
             json_extract(data, '\$.tokens.cache.write') AS cache_write,
             json_extract(data, '\$.tokens.cache.read') AS cache_read
      FROM $table
      WHERE time_updated >= ? AND $isAssistant
    ''', [cursor]);

    var newCursor = cursor;
    final records = <UsageRecord>[];
    for (final r in rows) {
      final updated = (r['time_updated'] as num).toInt();
      if (updated > newCursor) newCursor = updated;
      final model = r['model'];
      if (model is! String) continue;
      int n(String key) => (r[key] as num?)?.toInt() ?? 0;
      final tokens = TokenCounts(
        input: n('input'),
        // Reasoning tokens are generated like any other output token.
        output: n('output') + n('reasoning'),
        cacheWrite: n('cache_write'),
        cacheRead: n('cache_read'),
      );
      if (tokens.total == 0) continue;
      records.add(UsageRecord(
        id: r['id'] as String,
        timestampMs: (r['created'] as num?)?.toInt() ?? updated,
        model: model,
        tokens: tokens,
      ));
    }
    if (records.isNotEmpty) db.upsert(id, records);
    if (newCursor != cursor) db.setValue(cursorKey, '$newCursor');
  }
}
