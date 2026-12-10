import 'package:pooldeck/data/adapters/truenas_adapter.dart';
import 'package:pooldeck/data/models/server_profile.dart';
import 'package:pooldeck/data/models/truenas_dtos.dart';

/// Immutable snapshot of an authenticated PoolDeck -> TrueNAS connection.
///
/// Bundling all session fields into a single replaceable value object prevents
/// partial / ghost state from lingering if switching from Server A to Server B
/// fails mid-handshake or mid-authentication.
class ActiveSession {
  const ActiveSession({
    required this.sessionId,
    required this.adapter,
    required this.profile,
    required this.endpoint,
    required this.currentUser,
    required this.accessMode,
    this.sessionApiKey,
  });

  final int sessionId;
  final TrueNasAdapter adapter;
  final NasServerProfile profile;
  final ResolvedEndpoint endpoint;
  final AuthUserDto currentUser;
  final SessionAccessMode accessMode;
  final String? sessionApiKey;

  ActiveSession copyWith({
    SessionAccessMode? accessMode,
    NasServerProfile? profile,
    String? sessionApiKey,
  }) {
    return ActiveSession(
      sessionId: sessionId,
      adapter: adapter,
      profile: profile ?? this.profile,
      endpoint: endpoint,
      currentUser: currentUser,
      accessMode: accessMode ?? this.accessMode,
      sessionApiKey: sessionApiKey ?? this.sessionApiKey,
    );
  }
}
