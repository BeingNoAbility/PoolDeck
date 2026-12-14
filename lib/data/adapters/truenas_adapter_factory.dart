import 'package:pooldeck/data/adapters/server_capabilities.dart';
import 'package:pooldeck/data/adapters/truenas_adapter.dart';
import 'package:pooldeck/data/adapters/truenas_adapter_v25.dart';
import 'package:pooldeck/data/adapters/truenas_api_dialect.dart';
import 'package:pooldeck/data/services/transport/truenas_rpc_client.dart';

/// Probes a connected [TrueNasRpcClient] via `system.version` and selects the
/// matching versioned [TrueNasApiDialect] + [TrueNasAdapter].
///
/// Servers older than TrueNAS 25.10 that still expose `/api/current` connect
/// cleanly on the base dialect with [ServerCapabilities.isBelowRecommendedVersion]
/// set so the UI displays a gentle upgrade notice while live `core.get_methods`
/// introspection hides unavailable modules and locks incompatible write RPCs.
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
    final dialect = TrueNasApiDialectFactory.forVersion(version);
    return TrueNasAdapterV25(
      rpcClient: rpcClient,
      version: version,
      dialect: dialect,
    );
  }
}
