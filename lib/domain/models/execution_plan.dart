import 'package:pooldeck/domain/models/localized_message.dart';

/// A single transparent JSON-RPC step shown in PoolDeck's Dry-Run Preview.
class ExecutionStep {
  const ExecutionStep({
    required this.plainTitle,
    this.plainTitleMessage,
    required this.rpcMethod,
    required this.rpcParamsPreview,
    this.isDestructive = false,
    this.isJob = false,
  });

  final String plainTitle;
  final LocalizedMessage? plainTitleMessage;
  final String rpcMethod;
  final List<dynamic> rpcParamsPreview;
  final bool isDestructive;

  /// Indicates whether [rpcMethod] is an asynchronous TrueNAS job method
  /// tracked via `TrueNasJobRunner`.
  final bool isJob;
}

/// Complete inspectable plan produced before any mutating action runs against
/// TrueNAS, giving power users full visibility while keeping beginners calm.
class ExecutionPlan {
  const ExecutionPlan({
    required this.title,
    required this.summary,
    this.titleMessage,
    this.summaryMessage,
    required this.steps,
    this.warnings = const [],
    this.warningMessages = const [],
  });

  final String title;
  final String summary;
  final LocalizedMessage? titleMessage;
  final LocalizedMessage? summaryMessage;
  final List<ExecutionStep> steps;
  final List<String> warnings;
  final List<LocalizedMessage> warningMessages;

  bool get hasDestructiveSteps => steps.any((s) => s.isDestructive);
}
