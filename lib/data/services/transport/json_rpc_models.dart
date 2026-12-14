import 'package:pooldeck/domain/models/domain_messages.dart';

/// Lifecycle state of the WebSocket JSON-RPC 2.0 connection.
enum RpcConnectionState {
  disconnected,
  connecting,
  connected,
  reconnecting,
}

class JsonRpcRequest {
  const JsonRpcRequest({
    required this.id,
    required this.method,
    this.params = const [],
  });

  final int id;
  final String method;
  final List<dynamic> params;

  Map<String, dynamic> toJson() => {
        'jsonrpc': '2.0',
        'id': id,
        'method': method,
        'params': params,
      };
}

class JsonRpcError {
  const JsonRpcError({
    required this.code,
    required this.message,
    this.data,
  });

  final int code;
  final String message;
  final dynamic data;

  /// Extracts TrueNAS middlewared's human-readable `data.reason` when present
  /// (often far more specific than the generic JSON-RPC `message`).
  String? get detailReason {
    if (data is Map) {
      final map = data as Map;
      final reason = map['reason']?.toString().trim();
      if (reason != null && reason.isNotEmpty) return reason;
      final errName = map['errname']?.toString().trim();
      if (errName != null && errName.isNotEmpty) return errName;
    }
    return null;
  }

  factory JsonRpcError.fromJson(Map<String, dynamic> json) {
    return JsonRpcError(
      code: (json['code'] as num?)?.toInt() ?? -1,
      message: json['message'] as String? ?? 'Unknown JSON-RPC error',
      data: json['data'],
    );
  }

  @override
  String toString() => 'JsonRpcError(code: $code, message: $message)';
}

class JsonRpcNotification {
  const JsonRpcNotification({
    required this.method,
    required this.params,
  });

  final String method;
  final dynamic params;
}

/// Normalized TrueNAS middleware async job progress snapshot.
class TrueNasJobProgress {
  const TrueNasJobProgress({
    required this.jobId,
    required this.method,
    required this.state,
    required this.percent,
    this.description,
    this.result,
    this.error,
  });

  final int jobId;
  final String method;
  final String state; // WAITING, RUNNING, SUCCESS, FAILED, ABORTED
  final double percent;
  final String? description;
  final dynamic result;
  final String? error;

  bool get isTerminal =>
      state == 'SUCCESS' || state == 'FAILED' || state == 'ABORTED';
  bool get isSuccess => state == 'SUCCESS';
  bool get isFailed => state == 'FAILED' || state == 'ABORTED';

  factory TrueNasJobProgress.fromJson(Map<String, dynamic> json) {
    final progress = json['progress'];
    double pct = 0;
    String? desc;
    if (progress is Map<String, dynamic>) {
      pct = (progress['percent'] as num?)?.toDouble() ?? 0;
      desc = progress['description'] as String?;
    }
    return TrueNasJobProgress(
      jobId: (json['id'] as num?)?.toInt() ?? 0,
      method: json['method'] as String? ?? '',
      state: (json['state'] as String? ?? 'RUNNING').toUpperCase(),
      percent: pct.clamp(0, 100),
      description: desc,
      result: json['result'],
      error: json['error'] as String?,
    );
  }
}

/// Base exception hierarchy for PoolDeck TrueNAS communication.
abstract class PoolDeckException implements Exception {
  const PoolDeckException(this.message);
  final String message;

  @override
  String toString() => '$runtimeType: $message';
}

class TrueNasConnectionException extends PoolDeckException {
  const TrueNasConnectionException(super.message, {this.cause});
  final Object? cause;
}

class TrueNasRpcException extends PoolDeckException {
  TrueNasRpcException({
    required this.method,
    required this.error,
  }) : super(
          error.detailReason != null && error.detailReason != error.message
              ? 'RPC $method failed (${error.code}): ${error.detailReason}'
              : 'RPC $method failed (${error.code}): ${error.message}',
        );

  final String method;
  final JsonRpcError error;
}

class TrueNasAuthException extends PoolDeckException {
  const TrueNasAuthException(
    super.message, {
    this.code = AuthFailureCode.invalidCredentials,
  });

  final AuthFailureCode code;
}

/// Thrown when TrueNAS `auth.login_ex` replies with `OTP_REQUIRED` for an
/// account protected by 2FA (TOTP) and no OTP code has been supplied yet.
class TwoFactorRequiredException extends PoolDeckException {
  const TwoFactorRequiredException({
    required this.username,
    String? message,
  }) : super(
          message ??
              'Two-factor authentication (2FA) code required for "$username".',
        );

  final String username;
}

class TrueNasUnsupportedVersionException extends PoolDeckException {
  const TrueNasUnsupportedVersionException(this.detectedVersion)
      : super(
          'TrueNAS version $detectedVersion does not expose a compatible 25.10+ JSON-RPC interface',
        );

  final String detectedVersion;
}

/// Thrown by [TrueNasRpcClient] when a mutating RPC is attempted during a
/// Read-Only Inspection session (either client-enforced or server RBAC).
class ReadOnlySessionException extends PoolDeckException {
  const ReadOnlySessionException(this.blockedMethod)
      : super(
          'Blocked write RPC "$blockedMethod" while in Read-Only Inspection Mode.',
        );

  final String blockedMethod;
}

/// Thrown by [TrueNasRpcClient] when runtime schema introspection
/// (`core.get_methods`) detected a breaking incompatibility (removed method,
/// newly added required parameter, or incompatible parameter type/enum) on the
/// connected TrueNAS version and automatically locked the write RPC.
class ApiSchemaIncompatibleException extends PoolDeckException {
  ApiSchemaIncompatibleException({
    required this.method,
    required this.reasons,
  }) : super(
          'Locked incompatible RPC "$method" on connected TrueNAS version: '
          '${reasons.join('; ')}',
        );

  final String method;
  final List<String> reasons;
}
