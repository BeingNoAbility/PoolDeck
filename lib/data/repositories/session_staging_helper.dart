import 'package:pooldeck/data/adapters/truenas_session_client.dart';
import 'package:pooldeck/data/services/transport/truenas_rpc_client.dart';

/// Builds an isolated temporary [TrueNasRpcClient] for staging server-switch
/// and same-server privilege-elevation handshakes without touching the primary
/// client's socket, `readOnlyEnforced`, or `incompatibleLockedMethods`.
TrueNasRpcClient createStagingRpcClient({
  required TrueNasRpcClient primary,
  required bool readOnlyEnforced,
}) {
  return TrueNasRpcClient(
    certVerifier: primary.certVerifier,
    defaultTimeout: primary.defaultTimeout,
    pingInterval: primary.pingInterval,
    maxInFlight: primary.maxInFlight,
    enableIsolateDecode: primary.enableIsolateDecode,
  )..readOnlyEnforced = readOnlyEnforced;
}

/// Enforces `STAG-01` & `STAG-02`: before disposing [stagingRpc] on any error,
/// 2FA pause, or stale connect epoch, best-effort revokes any newly minted API
/// key (`api_key.delete`) on [stagingRpc] and closes [stagingRpc] cleanly
/// without ever touching the primary [TrueNasRpcClient] or existing session.
Future<void> revokeAndDisposeStagingRpc({
  required TrueNasRpcClient stagingRpc,
  required TrueNasSessionClient? bootstrapClient,
  required int? provisionedApiKeyId,
  required String stage,
  required void Function(String message, Object error) onLog,
}) async {
  if (provisionedApiKeyId != null &&
      bootstrapClient != null &&
      stagingRpc.isConnected) {
    stagingRpc.readOnlyEnforced = false;
    try {
      await bootstrapClient.revokeApiKey(provisionedApiKeyId);
    } catch (e) {
      onLog(
        'Best-effort revoke of staged API key #$provisionedApiKeyId failed during $stage.',
        e,
      );
    }
  }
  await stagingRpc.dispose();
}
