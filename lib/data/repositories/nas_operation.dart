import 'package:pooldeck/data/services/transport/truenas_job_runner.dart';
import 'package:pooldeck/data/services/transport/truenas_rpc_client.dart';
import 'package:pooldeck/domain/models/execution_plan.dart';
import 'package:pooldeck/domain/models/localized_message.dart';

const Set<String> _nonSecretPreviewKeyAllowlist = {
  'public_key',
  'publickey',
  'sshpubkey',
  'ssh_public_key',
  'access_key_id',
  'aws_access_key_id',
  'key_format',
  'key_type',
  'key_length',
  'key_bits',
  'key_algorithm',
  'key_name',
  'key_id',
  'token_type',
  'password_disabled',
  'pass_enabled',
  'has_password',
  'webhook_enabled',
};

/// Recursively redacts secret keys in Dry-Run preview payloads so passwords,
/// OAuth/Azure/Pushover/bot tokens, webhook URLs, passphrases, and hex keys
/// never leak in preview dialogs or logs.
dynamic redactSensitiveRpcPreview(dynamic value) {
  if (value is Map) {
    final out = <String, dynamic>{};
    for (final entry in value.entries) {
      final k = entry.key.toString();
      final lower = k.toLowerCase();
      final valStr = entry.value?.toString() ?? '';
      final lowerVal = valStr.toLowerCase();
      final isWebhookUrl = (lower == 'url' || lower == 'webhook_url') &&
          (lowerVal.contains('webhook') ||
              lowerVal.contains('hooks.slack.com') ||
              lowerVal.contains('discord.com/api/webhooks') ||
              lowerVal.contains('access_token=') ||
              lowerVal.contains('token='));
      final isSensitive = !_nonSecretPreviewKeyAllowlist.contains(lower) &&
          (isWebhookUrl ||
              lower == 'key' ||
              lower == 'token' ||
              lower == 'pass' ||
              lower == 'pwd' ||
              lower.contains('secret') ||
              lower.contains('token') ||
              lower.contains('password') ||
              lower.contains('passphrase') ||
              lower.contains('pass_phrase') ||
              lower.contains('pwd') ||
              lower.contains('webhook') ||
              lower.contains('private_key') ||
              lower.contains('privatekey') ||
              lower.contains('credentials') ||
              lower.contains('encryption_salt') ||
              lower.endsWith('_key') ||
              lower.endsWith('_pass'));
      if (isSensitive && entry.value != null && valStr.isNotEmpty) {
        out[k] = '••••••';
      } else {
        out[k] = redactSensitiveRpcPreview(entry.value);
      }
    }
    return out;
  }
  if (value is List) {
    return value.map(redactSensitiveRpcPreview).toList(growable: false);
  }
  return value;
}

/// Sealed single-source-of-truth command model pairing every TrueNAS write's
/// Dry-Run preview [ExecutionPlan] with its exact transport execution.
///
/// Transport-layer [TrueNasRpcClient.assertMethodAllowed] enforces both
/// Read-Only Inspection Mode and runtime API-schema incompatibility locks
/// centrally, eliminating redundant repository-level `_requireWritable()`
/// boilerplate while keeping multi-step pre-flight fencing explicit.
sealed class NasOperation<T> {
  const NasOperation();

  /// Builds the immutable Dry-Run preview plan shown to the user before
  /// confirmation (redacting sensitive fields automatically when configured).
  ExecutionPlan toExecutionPlan();

  /// Dispatches the real TrueNAS RPC(s) through [rpcClient] / [jobRunner].
  Future<T> execute(TrueNasRpcClient rpcClient, TrueNasJobRunner jobRunner);
}

/// Single-step JSON-RPC 2.0 write command whose `(rpcMethod, rpcParams)` is
/// the sole source of truth for both Dry-Run preview and wire dispatch.
final class SingleRpcCommand<T> extends NasOperation<T> {
  const SingleRpcCommand({
    required this.titleMessage,
    required this.summaryMessage,
    required this.stepTitleMessage,
    required this.rpcMethod,
    required this.rpcParams,
    this.warningMessages = const [],
    this.isDestructive = false,
    this.isJob = false,
    this.isBackgroundJob = false,
    this.jobTimeout = const Duration(seconds: 90),
    this.callTimeout,
    this.redactPreview = false,
    this.previewParamsOverride,
    this.parseResult,
  });

  final LocalizedMessage titleMessage;
  final LocalizedMessage summaryMessage;
  final LocalizedMessage stepTitleMessage;
  final String rpcMethod;
  final List<dynamic> rpcParams;
  final List<LocalizedMessage> warningMessages;
  final bool isDestructive;
  final bool isJob;
  final bool isBackgroundJob;
  final Duration jobTimeout;
  final Duration? callTimeout;
  final bool redactPreview;
  final List<dynamic>? previewParamsOverride;
  final T Function(dynamic raw)? parseResult;

  @override
  ExecutionPlan toExecutionPlan() {
    final rawPreview = previewParamsOverride ?? rpcParams;
    final preview = redactPreview
        ? (redactSensitiveRpcPreview(rawPreview) as List<dynamic>)
        : rawPreview;
    return ExecutionPlan(
      titleMessage: titleMessage,
      summaryMessage: summaryMessage,
      warningMessages: warningMessages,
      steps: [
        ExecutionStep(
          plainTitleMessage: stepTitleMessage,
          rpcMethod: rpcMethod,
          rpcParamsPreview: preview,
          isDestructive: isDestructive,
          isJob: isJob,
        ),
      ],
    );
  }

  @override
  Future<T> execute(
    TrueNasRpcClient rpcClient,
    TrueNasJobRunner jobRunner,
  ) async {
    final dynamic raw;
    if (isBackgroundJob) {
      await jobRunner.dispatchBackgroundJob(rpcMethod, rpcParams);
      raw = null;
    } else if (isJob) {
      raw = await jobRunner.awaitShortJob(rpcMethod, rpcParams, jobTimeout);
    } else if (callTimeout != null) {
      raw = await rpcClient.call(rpcMethod, rpcParams, callTimeout!);
    } else {
      raw = await rpcClient.call(rpcMethod, rpcParams);
    }
    if (parseResult != null) return parseResult!(raw);
    return raw as T;
  }
}

/// Multi-step Saga, delayed-key-generation, or compensating operation with
/// mandatory pre-flight read-only & API-lock verification via
/// [TrueNasRpcClient.assertMethodAllowed] before step 1 runs.
final class OrchestratedOperation<T> extends NasOperation<T> {
  const OrchestratedOperation({
    required this.plan,
    required this.run,
    this.preFlightMethods = const [],
  });

  final ExecutionPlan plan;
  final Future<T> Function(
    TrueNasRpcClient rpcClient,
    TrueNasJobRunner jobRunner,
  ) run;
  final List<String> preFlightMethods;

  @override
  ExecutionPlan toExecutionPlan() => plan;

  @override
  Future<T> execute(
    TrueNasRpcClient rpcClient,
    TrueNasJobRunner jobRunner,
  ) async {
    for (final method in preFlightMethods) {
      rpcClient.assertMethodAllowed(method);
    }
    return run(rpcClient, jobRunner);
  }
}
