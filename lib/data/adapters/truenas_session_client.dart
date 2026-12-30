import 'dart:io';

import 'package:pooldeck/data/adapters/server_capabilities.dart';
import 'package:pooldeck/data/adapters/truenas_api_dialect.dart';
import 'package:pooldeck/data/models/truenas_dtos.dart';
import 'package:pooldeck/data/services/transport/json_rpc_models.dart';
import 'package:pooldeck/data/services/transport/truenas_job_runner.dart';
import 'package:pooldeck/data/services/transport/truenas_rpc_client.dart';
import 'package:pooldeck/domain/models/domain_messages.dart';

/// Result returned after authenticating via admin username/password and
/// minting a dedicated device-scoped TrueNAS API key.
class ProvisionedApiKeyResult {
  const ProvisionedApiKeyResult({
    required this.apiKey,
    required this.user,
    this.apiKeyId,
  });

  final String apiKey;
  final AuthUserDto user;
  final int? apiKeyId;
}

/// Thin session-scoped TrueNAS JSON-RPC 2.0 client owning version negotiation,
/// dialect/capability resolution, job runner access, and authentication flows.
class TrueNasSessionClient {
  TrueNasSessionClient({
    required this.rpcClient,
    required this.version,
    TrueNasApiDialect? dialect,
    String? adapterName,
  })  : dialect = dialect ?? TrueNasApiDialectFactory.forVersion(version),
        jobRunner = TrueNasJobRunner(rpcClient) {
    final built = this.dialect.buildCapabilities(version);
    _capabilities = adapterName == null
        ? built
        : ServerCapabilities(
            version: built.version,
            adapterName: adapterName,
            dialectId: built.dialectId,
            supportsAuthLoginEx: built.supportsAuthLoginEx,
            supportsUserLinkedApiKeys: built.supportsUserLinkedApiKeys,
            supportsRaidzExpansion: built.supportsRaidzExpansion,
            supportsCustomComposeString: built.supportsCustomComposeString,
            supportsDiskTemperatures: built.supportsDiskTemperatures,
            supportsOfficialUpdateCheck: built.supportsOfficialUpdateCheck,
            supportsDatasetUserProperties: built.supportsDatasetUserProperties,
            supportsSmbMinimumProtocol: built.supportsSmbMinimumProtocol,
            supportsReplicationRunOptions: built.supportsReplicationRunOptions,
            supportsPrivilegeBecomeReadOnly:
                built.supportsPrivilegeBecomeReadOnly,
            supportsReconnectToken: built.supportsReconnectToken,
            supportsBulkAppUpgrade: built.supportsBulkAppUpgrade,
            supportsSmbStatus: built.supportsSmbStatus,
            supportsLxcContainers: built.supportsLxcContainers,
            supportsTrueSearch: built.supportsTrueSearch,
            supportsWebShare: built.supportsWebShare,
            supportsNativeS3: built.supportsNativeS3,
          );
  }

  /// Probes a connected [TrueNasRpcClient] via `system.version` and constructs
  /// the matching versioned [TrueNasSessionClient].
  static Future<TrueNasSessionClient> negotiate(
    TrueNasRpcClient rpcClient,
  ) async {
    final rawVersion = await rpcClient.call('system.version');
    return forVersionString(
      rpcClient: rpcClient,
      rawVersion: rawVersion?.toString() ?? '',
    );
  }

  /// Builds a [TrueNasSessionClient] directly from a raw `system.version` string.
  static TrueNasSessionClient forVersionString({
    required TrueNasRpcClient rpcClient,
    required String rawVersion,
  }) {
    final version = TrueNasVersion.parse(rawVersion);
    return TrueNasSessionClient(
      rpcClient: rpcClient,
      version: version,
      dialect: TrueNasApiDialectFactory.forVersion(version),
    );
  }

  final TrueNasRpcClient rpcClient;
  final TrueNasVersion version;
  final TrueNasApiDialect dialect;
  final TrueNasJobRunner jobRunner;

  late ServerCapabilities _capabilities;
  String? _lastReconnectToken;

  ServerCapabilities get capabilities => _capabilities;

  /// Volatile short-lived TrueNAS 27.0+ reconnect token issued by the latest
  /// `auth.login_ex` call, or `null` when unavailable.
  String? get lastReconnectToken => _lastReconnectToken;

  /// Refines version-derived [capabilities] with the live `core.get_methods` set.
  void refineCapabilitiesWithLiveMethods(
    Set<String> liveMethods, {
    bool callerIsFullAdmin = true,
  }) {
    _capabilities = dialect.buildCapabilities(
      version,
      liveMethodNames: liveMethods,
      callerIsFullAdmin: callerIsFullAdmin,
    );
  }

  Map<String, dynamic> _loginOptionsPayload({
    required bool requestReconnectToken,
  }) =>
      <String, dynamic>{
        'user_info': true,
        if (requestReconnectToken) 'reconnect_token': true,
      };

  void _captureReconnectToken(dynamic result) {
    if (result is Map) {
      final token = result['reconnect_token']?.toString().trim();
      if (token != null && token.isNotEmpty) {
        _lastReconnectToken = token;
      }
    }
  }

  /// Logs in with a previously issued or manually pasted API key.
  Future<AuthUserDto> authenticateWithApiKey(
    String apiKey, {
    String? username,
    bool requestReconnectToken = false,
  }) async {
    _lastReconnectToken = null;
    bool ok = false;
    if (username != null && username.isNotEmpty) {
      Future<dynamic> callEx({required bool withToken}) {
        return rpcClient.call('auth.login_ex', [
          {
            'mechanism': 'API_KEY_PLAIN',
            'username': username,
            'api_key': apiKey,
            if (withToken)
              'login_options':
                  _loginOptionsPayload(requestReconnectToken: true),
          },
        ]);
      }

      try {
        dynamic exResult;
        try {
          exResult = await callEx(withToken: requestReconnectToken);
        } on TrueNasRpcException {
          if (requestReconnectToken) {
            exResult = await callEx(withToken: false);
          } else {
            rethrow;
          }
        }
        ok = _isLoginExSuccess(exResult);
        if (ok) {
          _captureReconnectToken(exResult);
          return await _fetchCurrentUser();
        }
      } on TrueNasRpcException {
        // Fall back to user-agnostic API key login below.
      }
    }

    try {
      final result = await rpcClient.call('auth.login_with_api_key', [apiKey]);
      ok = result == true;
    } on TrueNasRpcException {
      ok = false;
    }

    if (!ok) {
      throw const TrueNasAuthException(
        'API key authentication rejected.',
        code: AuthFailureCode.apiKeyRejected,
      );
    }
    return _fetchCurrentUser();
  }

  /// Authenticates for the current WebSocket session ONLY (zero writes — does
  /// NOT call `api_key.create`), used for Read-Only Mode or session-only login.
  Future<AuthUserDto> authenticateWithPasswordSessionOnly({
    required String username,
    required String password,
    String? otpToken,
    bool requestReconnectToken = false,
  }) async {
    _lastReconnectToken = null;
    bool ok = false;
    Future<dynamic> callEx({required bool withToken}) {
      return rpcClient.call('auth.login_ex', [
        {
          'mechanism': 'PASSWORD_PLAIN',
          'username': username,
          'password': password,
          if (withToken)
            'login_options': _loginOptionsPayload(requestReconnectToken: true),
        },
      ]);
    }

    try {
      var tokenOptActive = requestReconnectToken;
      dynamic exResult;
      try {
        exResult = await callEx(withToken: tokenOptActive);
      } on TrueNasRpcException {
        if (tokenOptActive) {
          tokenOptActive = false;
          exResult = await callEx(withToken: false);
        } else {
          rethrow;
        }
      }
      if (_isOtpRequired(exResult)) {
        final code = otpToken?.trim() ?? '';
        if (code.isEmpty) {
          throw TwoFactorRequiredException(username: username);
        }
        // TrueNAS 25.10 & 27.0 `auth.login_ex_continue` schema declares
        // `additionalProperties: false` on `login_options` and permits ONLY
        // `user_info` (never `reconnect_token`).
        final contResult = await rpcClient.call('auth.login_ex_continue', [
          {
            'mechanism': 'OTP_TOKEN',
            'otp_token': code,
            'login_options':
                _loginOptionsPayload(requestReconnectToken: false),
          },
        ]);
        ok = _isLoginExSuccess(contResult);
        if (!ok) {
          throw const TrueNasAuthException(
            'Invalid two-factor authentication (2FA) code.',
          );
        }
        _captureReconnectToken(contResult);
      } else {
        ok = _isLoginExSuccess(exResult);
        if (ok) _captureReconnectToken(exResult);
      }
    } on TwoFactorRequiredException {
      rethrow;
    } on TrueNasAuthException {
      rethrow;
    }

    if (!ok) {
      throw const TrueNasAuthException('Invalid administrator credentials.');
    }

    return _fetchCurrentUser();
  }

  /// Builds a clean TrueNAS device API key name without duplicate
  /// `PoolDeck-PoolDeck-*` prefixes when [deviceLabel] is empty or defaults to
  /// `PoolDeck`.
  static String buildDeviceApiKeyName(String deviceLabel, {int? suffix}) {
    var safeLabel =
        deviceLabel.replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '').trim();
    if (safeLabel.toLowerCase().startsWith('pooldeck')) {
      safeLabel = safeLabel
          .substring('pooldeck'.length)
          .replaceFirst(RegExp(r'^[-_]+'), '');
    }
    final platformFallback = Platform.isAndroid
        ? 'Android'
        : Platform.isIOS
            ? 'iOS'
            : Platform.isMacOS
                ? 'macOS'
                : Platform.isWindows
                    ? 'Windows'
                    : Platform.isLinux
                        ? 'Linux'
                        : 'Desktop';
    final effectiveLabel = safeLabel.isEmpty ? platformFallback : safeLabel;
    final tag = suffix ?? (DateTime.now().millisecondsSinceEpoch % 100000);
    return 'PoolDeck-$effectiveLabel-$tag';
  }

  /// Authenticates with admin credentials (optionally completing 2FA), mints
  /// a dedicated device-scoped API key via `api_key.create`, and returns it.
  Future<ProvisionedApiKeyResult> authenticateWithPasswordAndIssueKey({
    required String username,
    required String password,
    required String deviceLabel,
    String? otpToken,
    bool requestReconnectToken = false,
  }) async {
    final user = await authenticateWithPasswordSessionOnly(
      username: username,
      password: password,
      otpToken: otpToken,
      requestReconnectToken: requestReconnectToken,
    );

    if (user.isServerReadOnly) {
      return ProvisionedApiKeyResult(
        apiKey: '',
        user: user,
        apiKeyId: null,
      );
    }

    final keyName = buildDeviceApiKeyName(deviceLabel);

    final created = await rpcClient.call('api_key.create', [
      {
        'name': keyName,
        'username': user.username,
      },
    ]);

    if (created is! Map || created['key'] == null) {
      throw const TrueNasAuthException(
        'Authenticated successfully, but TrueNAS did not return a new API key.',
      );
    }

    return ProvisionedApiKeyResult(
      apiKey: created['key'].toString(),
      user: user,
      apiKeyId: (created['id'] as num?)?.toInt(),
    );
  }

  /// Revokes a PoolDeck-provisioned API key on TrueNAS (`api_key.delete`).
  Future<void> revokeApiKey(int apiKeyId) async {
    await rpcClient.call('api_key.delete', [apiKeyId]);
  }

  /// Re-authenticates on a fresh WebSocket using a TrueNAS 27.0+ short-lived
  /// `TOKEN_PLAIN` reconnect token (rotating the token when renewed).
  Future<AuthUserDto> authenticateWithReconnectToken(String token) async {
    _lastReconnectToken = null;
    final clean = token.trim();
    if (clean.isEmpty) {
      throw const TrueNasAuthException('Reconnect token is empty.');
    }
    final exResult = await rpcClient.call('auth.login_ex', [
      {
        'mechanism': 'TOKEN_PLAIN',
        'token': clean,
        'login_options': _loginOptionsPayload(requestReconnectToken: true),
      },
    ]);
    if (!_isLoginExSuccess(exResult)) {
      throw const TrueNasAuthException(
        'TrueNAS reconnect token expired or rejected.',
      );
    }
    _captureReconnectToken(exResult);
    return _fetchCurrentUser();
  }

  /// TrueNAS 27.0+: Irreversibly downgrades the current WebSocket session to
  /// server-enforced `READONLY_ADMINS` via `privilege.become_readonly`.
  Future<void> becomeServerReadOnly() async {
    await rpcClient.call('privilege.become_readonly');
  }

  bool _isOtpRequired(dynamic result) {
    if (result is Map) {
      final responseType = result['response_type']?.toString().toUpperCase();
      final resField = result['result']?.toString().toUpperCase();
      if (responseType == 'OTP_REQUIRED' || resField == 'OTP_REQUIRED') {
        return true;
      }
    }
    return false;
  }

  bool _isLoginExSuccess(dynamic result) {
    if (result == true) return true;
    if (result is Map) {
      final responseType = result['response_type']?.toString().toUpperCase();
      if (responseType == 'SUCCESS') return true;
      if (result['successful_login'] == true) return true;
    }
    return false;
  }

  Future<AuthUserDto> _fetchCurrentUser() async {
    try {
      final raw = await rpcClient.call('auth.me');
      if (raw is Map<String, dynamic>) {
        return AuthUserDto.fromJson(raw);
      }
    } catch (_) {}
    // Fail-closed authorization: never assume FULL_ADMIN when `auth.me` fails.
    return const AuthUserDto(username: 'unknown', roles: ['READONLY_ADMIN']);
  }
}
