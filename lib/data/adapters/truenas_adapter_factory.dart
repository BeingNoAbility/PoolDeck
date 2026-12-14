import 'package:pooldeck/data/adapters/server_capabilities.dart';
import 'package:pooldeck/data/adapters/truenas_adapter.dart';
import 'package:pooldeck/data/adapters/truenas_adapter_v25.dart';
import 'package:pooldeck/data/adapters/truenas_api_dialect.dart';
import 'package:pooldeck/data/services/transport/json_rpc_models.dart';
import 'package:pooldeck/data/services/transport/truenas_rpc_client.dart';

/// Probes a connected [TrueNasRpcClient] via `system.version` and selects the
/// matching versioned [TrueNasApiDialect] + [TrueNasAdapter] (25.04+ required).
class TrueNasAdapterFactory {
  const TrueNasAdapterFactory();

  Future<TrueNasAdapter> negotiate(TrueNasRpcClient rpcClient) async {
    final rawVersion = await rpcClient.call('system.version');
    final versionStr = rawVersion?.toString() ?? '';
    return forVersionString(rpcClient: rpcClient, rawVersion: versionStr);
  }

  TrueNasAdapter forVersionString({
    required TrueNasRpcClient rpcClient,
    required String rawVersion,
  }) {
    final version = TrueNasVersion.parse(rawVersion);
    if (!version.isSupported) {
      throw TrueNasUnsupportedVersionException(rawVersion);
    }
    final dialect = TrueNasApiDialectFactory.forVersion(version);
    return TrueNasAdapterV25(
      rpcClient: rpcClient,
      version: version,
      dialect: dialect,
    );
  }
}
