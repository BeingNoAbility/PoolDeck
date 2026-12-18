import 'package:pooldeck/data/adapters/truenas_session_client.dart';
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
    required this.client,
    required this.profile,
    required this.endpoint,
    required this.currentUser,
    required this.accessMode,
    this.sessionApiKey,
    this.serverDowngradedReadOnly = false,
    this.reconnectToken,
  });

  final int sessionId;
  final TrueNasSessionClient client;
  final NasServerProfile profile;
  final ResolvedEndpoint endpoint;
  final AuthUserDto currentUser;
  final SessionAccessMode accessMode;
  final String? sessionApiKey;

  /// True when TrueNAS 27.0+ `privilege.become_readonly` was executed for this
  /// WebSocket session, irreversibly downgrading server-side privileges to
  /// `READONLY_ADMINS` until re-authentication.
  final bool serverDowngradedReadOnly;

  /// Short-lived TrueNAS 27.0+ `auth.login_ex` reconnect token kept strictly
  /// in volatile process RAM (never persisted to disk) for passwordless
  /// background-resume session recovery.
  final String? reconnectToken;

  ActiveSession copyWith({
    TrueNasSessionClient? client,
    SessionAccessMode? accessMode,
    NasServerProfile? profile,
    String? sessionApiKey,
    bool? serverDowngradedReadOnly,
    String? reconnectToken,
    bool clearReconnectToken = false,
  }) {
    return ActiveSession(
      sessionId: sessionId,
      client: client ?? this.client,
      profile: profile ?? this.profile,
      endpoint: endpoint,
      currentUser: currentUser,
      accessMode: accessMode ?? this.accessMode,
      sessionApiKey: sessionApiKey ?? this.sessionApiKey,
      serverDowngradedReadOnly:
          serverDowngradedReadOnly ?? this.serverDowngradedReadOnly,
      reconnectToken: clearReconnectToken
          ? null
          : (reconnectToken ?? this.reconnectToken),
    );
  }
}
