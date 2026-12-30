part of 'connection_view_model.dart';

extension _ConnectionViewModelReconnect on ConnectionViewModel {
  void _handleAppPaused() => repository.rpcClient.setAppBackgrounded(true);

  Future<void> _handleAppResumed() async {
    repository.rpcClient.setAppBackgrounded(false);
    if (!_hasEstablishedSession ||
        _lastAutoReconnectProfile == null ||
        _lastAutoReconnectProfile!.isDemo ||
        _isConnecting ||
        _pendingCertChallenge != null ||
        _authFailedProfileId != null) {
      return;
    }
    final epoch = _reconnectEpoch;
    if (repository.isConnected) {
      final alive = await repository.rpcClient.probeConnectionHealth();
      if (_isStaleReconnectEpoch(epoch)) return;
      if (!alive &&
          _hasEstablishedSession &&
          _lastAutoReconnectProfile != null) {
        await triggerReconnectNow();
      }
    } else {
      await triggerReconnectNow();
    }
  }

  Future<void> _handleTriggerReconnectNow() async {
    if (!_hasEstablishedSession || _lastAutoReconnectProfile == null) return;
    _reconnectTimer?.cancel();
    _reconnectTimer = null;
    _reconnectAttempt = 0;
    _authFailedProfileId = null;
    _errorMessage = null;
    _isReconnecting = true;
    notifyListeners();
    await _attemptAutoReconnectOnce();
  }

  void _onRpcStateChanged(RpcConnectionState state) {
    if (_isConnecting || _reconnectInFlight) return;
    if (state == RpcConnectionState.reconnecting) {
      _scheduleAutoReconnect();
    } else if (state == RpcConnectionState.disconnected &&
        _hasEstablishedSession) {
      if (_lastAutoReconnectProfile != null) {
        _scheduleAutoReconnect();
      } else {
        notifyListeners();
      }
    } else if (state == RpcConnectionState.connected) {
      _cancelAutoReconnect();
      notifyListeners();
    }
  }

  void _cancelAutoReconnect() {
    _reconnectTimer?.cancel();
    _reconnectTimer = null;
    if (_isReconnecting || _reconnectAttempt > 0) {
      _isReconnecting = false;
      _reconnectAttempt = 0;
    }
  }

  void _scheduleAutoReconnect() {
    final profile = _lastAutoReconnectProfile;
    if (profile == null ||
        profile.isDemo ||
        _isConnecting ||
        _reconnectInFlight) {
      if (!_isConnecting && !_reconnectInFlight) notifyListeners();
      return;
    }
    if (_pendingCertChallenge != null ||
        _authFailedProfileId != null ||
        _reconnectAttempt >= 5) {
      _isReconnecting = false;
      notifyListeners();
      return;
    }
    _reconnectTimer?.cancel();
    _isReconnecting = true;
    _reconnectAttempt++;
    final delaySeconds = (1 << _reconnectAttempt).clamp(2, 30);
    notifyListeners();
    _reconnectTimer = Timer(
      Duration(seconds: delaySeconds),
      () async => _attemptAutoReconnectOnce(),
    );
  }

  Future<bool> _handleSwitchToSavedProfile(NasServerProfile profile) async {
    if (!hasStoredCredential(profile.id)) return false;
    final effectiveReadOnly = profile.defaultReadOnly ||
        _sessionLockedReadOnlyProfileIds.contains(profile.id);
    return connectServer(
      profile: profile,
      readOnlyMode: effectiveReadOnly,
      persistDefaultReadOnly: false,
      challengeOrigin: ChallengeOrigin.serverSwitch,
    );
  }

  Future<void> _attemptAutoReconnectOnce() async {
    final profile = _lastAutoReconnectProfile;
    if (profile == null ||
        profile.isDemo ||
        _isConnecting ||
        _reconnectInFlight) {
      return;
    }
    final epoch = _reconnectEpoch;
    _reconnectInFlight = true;
    try {
      final result = await ConnectionProfileHelper.reconnectWithBestCredential(
        repository: repository,
        vaultService: vaultService,
        profile: profile,
        readOnlyMode: _lastAutoReconnectReadOnly,
        volatileReconnectToken: _volatileReconnectToken,
        volatileSessionApiKey: _volatileSessionApiKey,
        volatileSessionUsername: _volatileSessionUsername,
        volatileSessionPassword: _volatileSessionPassword,
        isCancelled: () => _isStaleReconnectEpoch(epoch),
      );
      if (_isStaleReconnectEpoch(epoch)) return;
      _volatileReconnectToken = result.nextReconnectToken;
      if (!result.connected || !repository.isConnected) {
        _isReconnecting = false;
        notifyListeners();
        return;
      }
      _cancelAutoReconnect();
      _errorMessage = null;
      _authFailedProfileId = null;
      _pendingCertChallenge = null;
      notifyListeners();
    } on TwoFactorRequiredException catch (e) {
      if (_isStaleReconnectEpoch(epoch)) return;
      _isReconnecting = false;
      _volatileSessionPassword = null;
      _pendingTwoFactorUsername = e.username;
      notifyListeners();
    } on TrueNasAuthException catch (e) {
      if (_isStaleReconnectEpoch(epoch)) return;
      _cancelAutoReconnect();
      _errorMessage = unwrapPoolDeckErrorMessage(e);
      _authFailedProfileId = profile.id;
      _volatileReconnectToken = null;
      _volatileSessionPassword = null;
      _volatileSessionApiKey = null;
      notifyListeners();
      return;
    } catch (e) {
      if (_isStaleReconnectEpoch(epoch)) return;
      final challenge = ConnectionProfileHelper.buildCertChallenge(
        e,
        profile,
        origin: ChallengeOrigin.autoReconnect,
      );
      if (challenge != null) {
        _isReconnecting = false;
        await _retainReconnectCredentials(profile);
        if (_isStaleReconnectEpoch(epoch)) return;
        _pendingCertChallenge = challenge;
        notifyListeners();
      } else {
        _reconnectInFlight = false;
        if (!_isStaleReconnectEpoch(epoch) &&
            _lastAutoReconnectProfile != null &&
            _hasEstablishedSession) {
          _scheduleAutoReconnect();
        }
        return;
      }
    } finally {
      _reconnectInFlight = false;
    }
  }

  Future<void> _retainReconnectCredentials(NasServerProfile profile) async {
    final retry =
        await ConnectionProfileHelper.resolveRetryCredentialsForReconnect(
      vaultService: vaultService,
      profile: profile,
      volatileSessionUsername: _volatileSessionUsername,
      volatileSessionPassword: _volatileSessionPassword,
      volatileSessionApiKey: _volatileSessionApiKey,
    );
    _retainRetryCredentials(
      profile,
      retry.username,
      retry.password,
      retry.apiKey,
      _lastAutoReconnectReadOnly,
      profile.credentialMode,
      persistDefaultReadOnly: false,
      challengeOrigin: ChallengeOrigin.autoReconnect,
    );
  }
}
