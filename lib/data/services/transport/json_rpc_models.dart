import 'package:pooldeck/domain/models/domain_messages.dart';
import 'package:pooldeck/domain/models/transport_models.dart';

export 'package:pooldeck/domain/models/transport_models.dart'
    show
        KeychainPinLookupUnavailableException,
        PoolDeckException,
        TrueNasJobFailedException,
        TrueNasJobProgress,
        unwrapPoolDeckErrorMessage;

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

class TrueNasConnectionException extends PoolDeckException {
  const TrueNasConnectionException(super.message, {this.cause});
  final Object? cause;

  @override
  String get errorTypeName => 'TrueNasConnectionException';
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

  @override
  String get errorTypeName => 'TrueNasRpcException';
}

class TrueNasAuthException extends PoolDeckException {
  const TrueNasAuthException(
    super.message, {
    this.code = AuthFailureCode.invalidCredentials,
  });

  final AuthFailureCode code;

  @override
  String get errorTypeName => 'TrueNasAuthException';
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

  @override
  String get errorTypeName => 'TwoFactorRequiredException';
}

class TrueNasUnsupportedVersionException extends PoolDeckException {
  const TrueNasUnsupportedVersionException(this.detectedVersion)
      : super(
          'TrueNAS version $detectedVersion does not expose a compatible 25.10+ JSON-RPC interface',
        );

  final String detectedVersion;

  @override
  String get errorTypeName => 'TrueNasUnsupportedVersionException';
}

/// Thrown by [TrueNasRpcClient] when a mutating RPC is attempted during a
/// Read-Only Inspection session (either client-enforced or server RBAC).
class ReadOnlySessionException extends PoolDeckException {
  const ReadOnlySessionException(this.blockedMethod)
      : super(
          'Blocked write RPC "$blockedMethod" while in Read-Only Inspection Mode.',
        );

  final String blockedMethod;

  @override
  String get errorTypeName => 'ReadOnlySessionException';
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

  @override
  String get errorTypeName => 'ApiSchemaIncompatibleException';
}
