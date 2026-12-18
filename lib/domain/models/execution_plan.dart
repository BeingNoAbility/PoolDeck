import 'package:pooldeck/domain/models/localized_message.dart';

/// A single transparent JSON-RPC step shown in PoolDeck's Dry-Run Preview.
class ExecutionStep {
  const ExecutionStep({
    required this.plainTitleMessage,
    required this.rpcMethod,
    required this.rpcParamsPreview,
    this.isDestructive = false,
    this.isJob = false,
  });

  final LocalizedMessage plainTitleMessage;
  final String rpcMethod;
  final List<dynamic> rpcParamsPreview;
  final bool isDestructive;

  /// Indicates whether [rpcMethod] is an asynchronous TrueNAS job method
  /// tracked via `TrueNasJobRunner`.
  final bool isJob;

  /// Resolved literal label (populated after `AppLocalizations.resolvePlan`
  /// or when built with [LocalizedMessage.literal]).
  String get plainTitle => plainTitleMessage.literalText ?? '';
}

/// Complete inspectable plan produced before any mutating action runs against
/// TrueNAS, giving power users full visibility while keeping beginners calm.
class ExecutionPlan {
  const ExecutionPlan({
    required this.titleMessage,
    required this.summaryMessage,
    required this.steps,
    this.warningMessages = const [],
  });

  final LocalizedMessage titleMessage;
  final LocalizedMessage summaryMessage;
  final List<ExecutionStep> steps;
  final List<LocalizedMessage> warningMessages;

  bool get hasDestructiveSteps => steps.any((s) => s.isDestructive);

  /// Resolved literal title (populated after `AppLocalizations.resolvePlan`
  /// or when built with [LocalizedMessage.literal]).
  String get title => titleMessage.literalText ?? '';

  /// Resolved literal summary (populated after `AppLocalizations.resolvePlan`
  /// or when built with [LocalizedMessage.literal]).
  String get summary => summaryMessage.literalText ?? '';

  /// Resolved warning strings (or key identifiers when unresolved).
  List<String> get warnings => warningMessages
      .map((m) => m.literalText ?? m.key?.toString() ?? '')
      .toList(growable: false);
}
