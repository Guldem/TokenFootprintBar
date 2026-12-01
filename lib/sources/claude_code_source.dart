import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import '../core/models.dart';
import '../core/usage_db.dart';
import 'usage_source.dart';

/// Reads Claude Code's session logs: `<root>/**/*.jsonl`.
class ClaudeCodeSource implements UsageSource {
  ClaudeCodeSource(this.rootDir);

  /// Normally `~/.claude/projects`.
  final String rootDir;

  static const _offsetsKey = 'claude_code_offsets';
  static const _chunkSize = 4 * 1024 * 1024;

  @override
  String get id => 'claude_code';

  @override
  void sync(UsageDb db) {
    final root = Directory(rootDir);
    if (!root.existsSync()) return;

    final offsets = Map<String, int>.from(
        jsonDecode(db.getValue(_offsetsKey) ?? '{}') as Map);
    var changed = false;

    for (final entity in root.listSync(recursive: true, followLinks: false)) {
      if (entity is! File || !entity.path.endsWith('.jsonl')) continue;
      final int size;
      try {
        size = entity.lengthSync();
      } on FileSystemException {
        continue;
      }
      var offset = offsets[entity.path] ?? 0;
      if (size < offset) offset = 0; // file was rewritten
      if (size == offset) continue;

      final records = <UsageRecord>[];
      final int consumed;
      try {
        consumed = _readFrom(entity, offset, records);
      } on FileSystemException {
        continue;
      }
      if (records.isNotEmpty) db.upsert(id, records);
      offsets[entity.path] = offset + consumed;
      changed = true;
    }

    if (changed) db.setValue(_offsetsKey, jsonEncode(offsets));
  }

  /// Parses complete lines after [offset]; returns the bytes consumed. A
  /// trailing line without newline is left for the next run.
  int _readFrom(File file, int offset, List<UsageRecord> out) {
    final raf = file.openSync();
    try {
      raf.setPositionSync(offset);
      var consumed = 0;
      var carry = Uint8List(0);
      while (true) {
        final chunk = raf.readSync(_chunkSize);
        if (chunk.isEmpty) break;
        final data = carry.isEmpty
            ? chunk
            : (BytesBuilder(copy: false)
                  ..add(carry)
                  ..add(chunk))
                .takeBytes();
        final lastNewline = data.lastIndexOf(0x0A);
        if (lastNewline < 0) {
          carry = data;
          continue;
        }
        final text = utf8.decode(Uint8List.sublistView(data, 0, lastNewline),
            allowMalformed: true);
        for (final line in const LineSplitter().convert(text)) {
          final record = parseLine(line);
          if (record != null) out.add(record);
        }
        consumed += lastNewline + 1;
        carry = Uint8List.sublistView(data, lastNewline + 1);
      }
      return consumed;
    } finally {
      raf.closeSync();
    }
  }

  /// Returns the usage of one log line, or null when the line carries none.
  static UsageRecord? parseLine(String line) {
    // Cheap filter: most lines are user messages and tool results.
    if (!line.contains('"usage"')) return null;
    final Object? decoded;
    try {
      decoded = jsonDecode(line);
    } on FormatException {
      return null;
    }
    if (decoded is! Map || decoded['type'] != 'assistant') return null;
    final message = decoded['message'];
    if (message is! Map) return null;
    final usage = message['usage'];
    final model = message['model'];
    if (usage is! Map || model is! String || model.startsWith('<')) return null;
    final timestamp = DateTime.tryParse('${decoded['timestamp']}');
    final id = message['id'] ?? decoded['uuid'];
    if (timestamp == null || id is! String) return null;

    int n(String key) => (usage[key] as num?)?.toInt() ?? 0;
    final tokens = TokenCounts(
      input: n('input_tokens'),
      output: n('output_tokens'),
      cacheWrite: n('cache_creation_input_tokens'),
      cacheRead: n('cache_read_input_tokens'),
    );
    if (tokens.total == 0) return null;

    return UsageRecord(
      id: id,
      timestampMs: timestamp.millisecondsSinceEpoch,
      model: model,
      tokens: tokens,
    );
  }
}
