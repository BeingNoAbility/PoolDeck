/// A single transparent JSON-RPC step shown in PoolDeck's Dry-Run Preview.
class ExecutionStep {
  const ExecutionStep({
    required this.plainTitle,
    required this.rpcMethod,
    required this.rpcParamsPreview,
    this.isDestructive = false,
    this.isJob = false,
  });

  final String plainTitle;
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
    required this.steps,
    this.warnings = const [],
  });

  final String title;
  final String summary;
  final List<ExecutionStep> steps;
  final List<String> warnings;

  bool get hasDestructiveSteps => steps.any((s) => s.isDestructive);
}
