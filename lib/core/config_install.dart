/// Decides what happens to the user's `factors.yaml` when the app starts, so
/// that new default values reach people who never edited the file while an
/// edited file is never overwritten.
library;

/// Stable fingerprint of a config text (FNV-1a, 64 bit, as hex). Line endings
/// are ignored so an editor that rewrites them does not count as an edit.
String configFingerprint(String text) {
  const mask = 0xFFFFFFFFFFFFFFFF;
  var hash = 0xcbf29ce484222325;
  for (final unit in text.replaceAll('\r\n', '\n').codeUnits) {
    hash = ((hash ^ unit) * 0x100000001b3) & mask;
  }
  return hash.toRadixString(16);
}

class ConfigInstall {
  const ConfigInstall({
    required this.write,
    required this.base,
    required this.newDefaultsAvailable,
  });

  /// True when the bundled defaults must be written to the user's file.
  final bool write;

  /// Fingerprint of the defaults the user's file is based on, to remember
  /// for the next start. Null when that is unknown.
  final String? base;

  /// The user edited the file and the app has newer defaults than the ones
  /// the file is based on.
  final bool newDefaultsAvailable;
}

/// [current] is the user's file (null when missing), [bundled] the defaults of
/// this app version and [base] the fingerprint remembered from earlier starts.
ConfigInstall decideConfigInstall({
  required String? current,
  required String bundled,
  required String? base,
}) {
  final bundledPrint = configFingerprint(bundled);
  if (current == null) {
    return ConfigInstall(
      write: true,
      base: bundledPrint,
      newDefaultsAvailable: false,
    );
  }
  final currentPrint = configFingerprint(current);
  if (currentPrint == bundledPrint) {
    return ConfigInstall(
      write: false,
      base: bundledPrint,
      newDefaultsAvailable: false,
    );
  }
  if (currentPrint == base) {
    // Untouched copy of older defaults: replace it.
    return ConfigInstall(
      write: true,
      base: bundledPrint,
      newDefaultsAvailable: false,
    );
  }
  // Edited by the user (or from before fingerprints were remembered).
  return ConfigInstall(
    write: false,
    base: base,
    newDefaultsAvailable: base != bundledPrint,
  );
}
