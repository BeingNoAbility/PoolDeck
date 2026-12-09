import 'package:pooldeck/data/adapters/truenas_adapter_v25.dart';

/// Adapter specialization for TrueNAS 26.x+.
///
/// Authentication (`auth.login_ex(API_KEY_PLAIN)` + `auth.login_with_api_key`
/// fallback and fail-closed `auth.me`) is unified in [TrueNasAdapterV25] so
/// bootstrap logins before version negotiation work identically across 25.x & 26.x.
class TrueNasAdapterV26 extends TrueNasAdapterV25 {
  TrueNasAdapterV26({
    required super.rpcClient,
    required super.version,
  }) : super(adapterName: 'TrueNAS 26.x JSON-RPC Adapter');
}
