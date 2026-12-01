import 'package:sqlite3/sqlite3.dart';

import 'models.dart';

/// The app's own store: one row per message, so that a changed config can
/// recompute all history and repeated log lines never count twice.
class UsageDb {
  UsageDb._(this._db);

  final Database _db;

  static UsageDb open(String path) => UsageDb._(sqlite3.open(path)).._init();
  static UsageDb inMemory() => UsageDb._(sqlite3.openInMemory()).._init();

  void _init() {
    _db.execute('''
      PRAGMA journal_mode = WAL;
      CREATE TABLE IF NOT EXISTS usage (
        source TEXT NOT NULL,
        id TEXT NOT NULL,
        ts INTEGER NOT NULL,
        model TEXT NOT NULL,
        input INTEGER NOT NULL,
        output INTEGER NOT NULL,
        cache_write INTEGER NOT NULL,
        cache_read INTEGER NOT NULL,
        PRIMARY KEY (source, id)
      ) WITHOUT ROWID;
      CREATE TABLE IF NOT EXISTS kv (
        key TEXT PRIMARY KEY,
        value TEXT NOT NULL
      ) WITHOUT ROWID;
    ''');
  }

  /// Inserts records; a message seen before keeps the highest count per kind
  /// (logs repeat a message while it is still being generated).
  void upsert(String source, Iterable<UsageRecord> records) {
    final stmt = _db.prepare('''
      INSERT INTO usage (source, id, ts, model, input, output, cache_write, cache_read)
      VALUES (?, ?, ?, ?, ?, ?, ?, ?)
      ON CONFLICT (source, id) DO UPDATE SET
        input = max(input, excluded.input),
        output = max(output, excluded.output),
        cache_write = max(cache_write, excluded.cache_write),
        cache_read = max(cache_read, excluded.cache_read)
    ''');
    _db.execute('BEGIN');
    try {
      for (final r in records) {
        stmt.execute([
          source,
          r.id,
          r.timestampMs,
          r.model,
          r.tokens.input,
          r.tokens.output,
          r.tokens.cacheWrite,
          r.tokens.cacheRead,
        ]);
      }
      _db.execute('COMMIT');
    } catch (_) {
      _db.execute('ROLLBACK');
      rethrow;
    } finally {
      stmt.close();
    }
  }

  String? getValue(String key) {
    final rows = _db.select('SELECT value FROM kv WHERE key = ?', [key]);
    return rows.isEmpty ? null : rows.first['value'] as String;
  }

  void setValue(String key, String value) {
    _db.execute(
        'INSERT INTO kv (key, value) VALUES (?, ?) '
        'ON CONFLICT (key) DO UPDATE SET value = excluded.value',
        [key, value]);
  }

  /// Totals per local day, source and model, from [sinceDay] on.
  List<DailyUsage> daily({String? sinceDay}) {
    final rows = _db.select('''
      SELECT date(ts / 1000, 'unixepoch', 'localtime') AS day, source, model,
             sum(input) AS input, sum(output) AS output,
             sum(cache_write) AS cache_write, sum(cache_read) AS cache_read
      FROM usage
      GROUP BY day, source, model
      HAVING day >= ?
      ORDER BY day
    ''', [sinceDay ?? '']);
    return [
      for (final r in rows)
        DailyUsage(
          day: r['day'] as String,
          source: r['source'] as String,
          model: r['model'] as String,
          tokens: TokenCounts(
            input: r['input'] as int,
            output: r['output'] as int,
            cacheWrite: r['cache_write'] as int,
            cacheRead: r['cache_read'] as int,
          ),
        ),
    ];
  }

  void close() => _db.close();
}
