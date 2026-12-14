/// Test-mode strict DTO parsing guard.
///
/// In production releases (`enabled == false`), unknown TrueNAS enum values
/// fall back gracefully so a future TrueNAS minor update never crashes the UI.
/// In automated test suites (`enabled = true`), unknown enum values throw a
/// [FormatException] immediately so schema drift is never silently swallowed.
class PoolDeckStrictParsing {
  PoolDeckStrictParsing._();

  static bool enabled = false;

  static String expectKnownEnum({
    required String dto,
    required String field,
    required String value,
    required Set<String> allowed,
    required String fallback,
  }) {
    if (allowed.contains(value)) return value;
    if (enabled) {
      throw FormatException(
        'StrictParsing violation on $dto.$field: unexpected enum "$value" '
        '(allowed: ${allowed.join(", ")}).',
      );
    }
    return fallback;
  }
}
