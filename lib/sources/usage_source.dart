import '../core/usage_db.dart';

/// A tool whose local logs report token usage. Add a new tool by implementing
/// this and registering it in `sync.dart`.
abstract interface class UsageSource {
  /// Stable key stored with every record.
  String get id;

  /// Copies usage that is new since the previous call into [db]. Runs on a
  /// background isolate; must never modify the tool's own files.
  void sync(UsageDb db);
}

const sourceLabels = {
  'claude_code': 'Claude Code',
  'opencode': 'OpenCode',
};
