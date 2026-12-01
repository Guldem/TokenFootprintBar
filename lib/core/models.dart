/// Plain data types shared by the sources, the store and the calculator.
/// No Flutter imports here: this layer must stay usable from a plain isolate.
library;

enum Scenario { low, mid, high }

class TokenCounts {
  const TokenCounts({
    this.input = 0,
    this.output = 0,
    this.cacheWrite = 0,
    this.cacheRead = 0,
  });

  final int input;
  final int output;
  final int cacheWrite;
  final int cacheRead;

  static const zero = TokenCounts();

  int get total => input + output + cacheWrite + cacheRead;

  TokenCounts operator +(TokenCounts o) => TokenCounts(
        input: input + o.input,
        output: output + o.output,
        cacheWrite: cacheWrite + o.cacheWrite,
        cacheRead: cacheRead + o.cacheRead,
      );
}

/// One assistant message as reported by a tool's local log.
class UsageRecord {
  const UsageRecord({
    required this.id,
    required this.timestampMs,
    required this.model,
    required this.tokens,
  });

  /// Stable id of the message inside its source; used to deduplicate.
  final String id;
  final int timestampMs;
  final String model;
  final TokenCounts tokens;
}

/// Tokens for one local calendar day, one source and one model.
class DailyUsage {
  const DailyUsage({
    required this.day,
    required this.source,
    required this.model,
    required this.tokens,
  });

  /// Local date as `yyyy-MM-dd`.
  final String day;
  final String source;
  final String model;
  final TokenCounts tokens;
}

String dayKey(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
