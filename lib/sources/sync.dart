import '../core/models.dart';
import '../core/usage_db.dart';
import 'claude_code_source.dart';
import 'opencode_source.dart';
import 'usage_source.dart';

/// Everything a sync needs, as plain strings so it can cross an isolate.
class SyncPaths {
  const SyncPaths({
    required this.storePath,
    required this.claudeProjectsDir,
    required this.openCodeDbPath,
  });

  final String storePath;
  final String claudeProjectsDir;
  final String openCodeDbPath;
}

class SyncResult {
  const SyncResult(this.daily, this.errors);
  final List<DailyUsage> daily;

  /// What went wrong per source id that could not be read this time (their
  /// old data is kept).
  final Map<String, String> errors;

  List<String> get failedSources => errors.keys.toList();
}

/// Reads all sources into the store and returns the daily totals. Meant to be
/// called through `Isolate.run`.
SyncResult syncAll(SyncPaths paths) {
  final db = UsageDb.open(paths.storePath);
  try {
    final sources = <UsageSource>[
      ClaudeCodeSource(paths.claudeProjectsDir),
      OpenCodeSource(paths.openCodeDbPath),
    ];
    final failed = <String, String>{};
    for (final source in sources) {
      try {
        source.sync(db);
      } catch (e) {
        failed[source.id] = '$e';
      }
    }
    return SyncResult(db.daily(), failed);
  } finally {
    db.close();
  }
}
