/// Pure-Dart, Flutter-free localizable message tokens produced by domain
/// models, use cases, guardrails, and repositories.
///
/// The UI layer resolves every [LocalizedMessage] through an exhaustive Dart 3
/// `switch` over [L10nKey] against generated [AppLocalizations] (backed 100% by
/// `lib/l10n/app_en.arb` and `lib/l10n/app_zh.arb`), guaranteeing compile-time
/// completeness and zero raw CJK / `isZh ?` branching in business logic.
library;

part 'l10n_keys/domain_model_l10n_key.dart';
part 'l10n_keys/config_audit_l10n_key.dart';
part 'l10n_keys/use_case_plan_l10n_key.dart';
part 'l10n_keys/ops_plan_l10n_key.dart';
part 'l10n_keys/storage_plan_l10n_key.dart';

/// Root sealed hierarchy of strongly-typed localization keys emitted by pure
/// Dart domain/data modules. Every subtype is an `enum` so adding a key without
/// an ARB entry and resolver branch fails compilation immediately.
sealed class L10nKey {
  const L10nKey();
}

/// Immutable pure-Dart value object representing either a typed [L10nKey] with
/// named string arguments or a dynamic server-supplied [literalText].
class LocalizedMessage {
  const LocalizedMessage(
    L10nKey this.key, [
    this.args = const <String, String>{},
  ]) : literalText = null;

  const LocalizedMessage.literal(String this.literalText)
      : key = null,
        args = const <String, String>{};

  static const empty = LocalizedMessage.literal('');

  final L10nKey? key;
  final Map<String, String> args;
  final String? literalText;

  bool get isEmpty =>
      key == null && (literalText == null || literalText!.isEmpty);

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    if (other is! LocalizedMessage) return false;
    if (key != other.key || literalText != other.literalText) return false;
    if (args.length != other.args.length) return false;
    for (final entry in args.entries) {
      if (other.args[entry.key] != entry.value) return false;
    }
    return true;
  }

  @override
  int get hashCode => Object.hash(
        key,
        literalText,
        Object.hashAll(args.entries.map((e) => Object.hash(e.key, e.value))),
      );

  @override
  String toString() {
    if (literalText != null) return literalText!;
    if (args.isEmpty) return 'LocalizedMessage($key)';
    return 'LocalizedMessage($key, $args)';
  }
}
