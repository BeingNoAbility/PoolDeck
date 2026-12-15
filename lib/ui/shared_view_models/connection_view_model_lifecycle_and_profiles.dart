part of 'connection_view_model.dart';

mixin _ConnectionViewModelLifecycleAndProfiles on _ConnectionViewModelBase {
  /// Called when Android/iOS moves the app to background: pauses periodic
  /// keepalive pings so OS process suspension never triggers false drops.
  void onAppPaused() {
    repository.rpcClient.setAppBackgrounded(true);
  }

  /// Called when Android/iOS resumes to foreground: probes the live socket
  /// immediately and silently recovers if the OS severed it while backgrounded.
  Future<void> onAppResumed() async {
    repository.rpcClient.setAppBackgrounded(false);
    if (!_hasEstablishedSession ||
        _lastAutoReconnectProfile == null ||
        _lastAutoReconnectProfile!.isDemo ||
        _isConnecting ||
        _pendingCertChallenge != null) {
      return;
    }
    if (repository.isConnected) {
      final alive = await repository.rpcClient.probeConnectionHealth();
      if (!alive && _hasEstablishedSession && _lastAutoReconnectProfile != null) {
        await triggerReconnectNow();
      }
    } else {
      await triggerReconnectNow();
    }
  }

  /// Immediately retries reconnecting an interrupted session (e.g. when the
  /// user taps "Retry Now" in the shell reconnect banner).
  Future<void> triggerReconnectNow() async {
    if (!_hasEstablishedSession || _lastAutoReconnectProfile == null) return;
    _reconnectTimer?.cancel();
    _reconnectTimer = null;
    _reconnectAttempt = 0;
    _isReconnecting = true;
    notifyListeners();
    await _attemptAutoReconnectOnce();
  }

  @override
  void _onRpcStateChanged(RpcConnectionState state) {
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

  @override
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
    if (profile == null || profile.isDemo || _isConnecting) {
      notifyListeners();
      return;
    }
    if (_pendingCertChallenge != null) {
      // Wait for user TOFU approval instead of blindly burning retries!
      _isReconnecting = false;
      notifyListeners();
      return;
    }
    if (_reconnectAttempt >= 5) {
      _isReconnecting = false;
      notifyListeners();
      return;
    }
    _reconnectTimer?.cancel();
    _isReconnecting = true;
    _reconnectAttempt++;
    final delaySeconds = (1 << _reconnectAttempt).clamp(2, 30);
    notifyListeners();

    _reconnectTimer = Timer(Duration(seconds: delaySeconds), () async {
      await _attemptAutoReconnectOnce();
    });
  }

  /// Seamlessly switches the active session to another saved server profile
  /// that already has a stored credential (API key or keychain password).
  /// Returns `false` immediately without disconnecting if [profile] has no
  /// stored credential so the UI can open a quick password prompt in place.
  Future<bool> switchToSavedProfile(NasServerProfile profile) async {
    if (!hasStoredCredential(profile.id)) return false;
    if (_demoServer != null) {
      await _demoServer!.stop();
      _demoServer = null;
    }
    return connectServer(
      profile: profile,
      readOnlyMode: profile.defaultReadOnly,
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
    _reconnectInFlight = true;
    try {
      final savedKey = await vaultService.getApiKey(profile.id);
      final hasKey = savedKey != null && savedKey.isNotEmpty;
      final savedPwd = await vaultService.getSavedPassword(profile.id);
      final hasSavedPwd = savedPwd != null &&
          savedPwd.isNotEmpty &&
          (profile.username?.isNotEmpty ?? false);
      final hasVolatileKey = hasVolatileApiKeySession;
      final hasVolatilePass = hasVolatilePasswordSession;
      final hasReconnectTok = hasVolatileReconnectToken;
      if (!hasReconnectTok &&
          !hasKey &&
          !hasSavedPwd &&
          !hasVolatileKey &&
          !hasVolatilePass) {
        _isReconnecting = false;
        notifyListeners();
        return;
      }

      var reconnectedByToken = false;
      if (hasReconnectTok) {
        try {
          await repository.connect(
            profile: profile,
            reconnectToken: _volatileReconnectToken,
            readOnlyMode: _lastAutoReconnectReadOnly,
          );
          _volatileReconnectToken = repository.activeSession?.reconnectToken;
          reconnectedByToken = true;
        } on TrueNasAuthException {
          // Short-lived reconnect_token expired (>600s TTL): wipe and fall back
          // transparently to persisted or volatile credentials below.
          _volatileReconnectToken = null;
        }
      }

      if (!reconnectedByToken) {
        if (!hasKey && !hasSavedPwd && !hasVolatileKey && !hasVolatilePass) {
          _isReconnecting = false;
          notifyListeners();
          return;
        }
        if (hasKey) {
          await repository.connect(
            profile: profile,
            apiKey: savedKey,
            readOnlyMode: _lastAutoReconnectReadOnly,
          );
        } else if (hasSavedPwd) {
          await repository.connect(
            profile: profile,
            username: profile.username,
            password: savedPwd,
            readOnlyMode: _lastAutoReconnectReadOnly,
            credentialMode: CredentialPersistenceMode.savePasswordInKeychain,
          );
        } else if (hasVolatileKey) {
          await repository.connect(
            profile: profile,
            apiKey: _volatileSessionApiKey,
            readOnlyMode: _lastAutoReconnectReadOnly,
            credentialMode: CredentialPersistenceMode.sessionOnly,
          );
        } else {
          await repository.connect(
            profile: profile,
            username: _volatileSessionUsername,
            password: _volatileSessionPassword,
            readOnlyMode: _lastAutoReconnectReadOnly,
            credentialMode: CredentialPersistenceMode.sessionOnly,
          );
        }
        _volatileReconnectToken = repository.activeSession?.reconnectToken;
      }
      _cancelAutoReconnect();
      _pendingCertChallenge = null;
      notifyListeners();
    } on TwoFactorRequiredException catch (e) {
      // 2FA password session cannot auto-reconnect silently without fresh OTP.
      _isReconnecting = false;
      _volatileSessionPassword = null;
      _pendingTwoFactorUsername = e.username;
      notifyListeners();
    } on UntrustedCertificateException catch (e) {
      // Surface remote failover TOFU challenge instead of swallowing it!
      _isReconnecting = false;
      final savedKey = await vaultService.getApiKey(profile.id);
      final hasKey = savedKey != null && savedKey.isNotEmpty;
      final savedPwd = await vaultService.getSavedPassword(profile.id);
      final hasSavedPwd = savedPwd != null && savedPwd.isNotEmpty;
      _retainRetryCredentials(
        profile,
        hasKey
            ? null
            : (hasSavedPwd ? profile.username : _volatileSessionUsername),
        hasKey ? null : (hasSavedPwd ? savedPwd : _volatileSessionPassword),
        hasKey ? savedKey : _volatileSessionApiKey,
        _lastAutoReconnectReadOnly,
        profile.credentialMode,
      );
      final actualWsUri = e.wsUri ??
          Uri(
            scheme: profile.useTls ? 'wss' : 'ws',
            host: e.certificate.host,
            port: e.certificate.port,
            path: '/api/current',
          );
      _pendingCertChallenge = PendingCertificateChallenge(
        certificate: e.certificate,
        wsUri: actualWsUri,
      );
      notifyListeners();
    } on CertificateMismatchException catch (e) {
      _isReconnecting = false;
      final savedKey = await vaultService.getApiKey(profile.id);
      final hasKey = savedKey != null && savedKey.isNotEmpty;
      final savedPwd = await vaultService.getSavedPassword(profile.id);
      final hasSavedPwd = savedPwd != null && savedPwd.isNotEmpty;
      _retainRetryCredentials(
        profile,
        hasKey
            ? null
            : (hasSavedPwd ? profile.username : _volatileSessionUsername),
        hasKey ? null : (hasSavedPwd ? savedPwd : _volatileSessionPassword),
        hasKey ? savedKey : _volatileSessionApiKey,
        _lastAutoReconnectReadOnly,
        profile.credentialMode,
      );
      final actualWsUri = e.wsUri ??
          Uri(
            scheme: profile.useTls ? 'wss' : 'ws',
            host: e.certificate.host,
            port: e.certificate.port,
            path: '/api/current',
          );
      _pendingCertChallenge = PendingCertificateChallenge(
        certificate: e.certificate,
        wsUri: actualWsUri,
        expectedFingerprint: e.expectedFingerprint,
      );
      notifyListeners();
    } catch (_) {
      if (_lastAutoReconnectProfile != null && _hasEstablishedSession) {
        _scheduleAutoReconnect();
      }
    } finally {
      _reconnectInFlight = false;
    }
  }

  /// Updates an existing saved TrueNAS server profile (name, LAN/remote host &
  /// port, TLS, default access mode, username, and optional stored credentials)
  /// while preserving its `id` and synchronizing the active session if connected.
  Future<NasServerProfile> updateSavedProfile({
    required NasServerProfile original,
    required String name,
    required String lanHost,
    required int lanPort,
    String? remoteHost,
    int? remotePort,
    required bool useTls,
    required bool defaultReadOnly,
    String? username,
    ProfileCredentialEditAction credentialAction =
        ProfileCredentialEditAction.keep,
    String? newPassword,
    String? newApiKey,
  }) async {
    final cleanName = name.trim().isNotEmpty ? name.trim() : lanHost.trim();
    final cleanLanHost = lanHost.trim();
    final cleanRemoteHost = remoteHost?.trim();
    final hasRemote = cleanRemoteHost != null && cleanRemoteHost.isNotEmpty;
    final defaultPort = useTls ? 443 : 80;
    final cleanUser = username?.trim();

    CredentialPersistenceMode nextCredMode = original.credentialMode;
    var clearApiKeyId = false;

    switch (credentialAction) {
      case ProfileCredentialEditAction.keep:
        break;
      case ProfileCredentialEditAction.updatePassword:
        final pwd = newPassword ?? '';
        if (pwd.isEmpty) {
          throw ArgumentError(
            'Password cannot be empty when updating saved password.',
          );
        }
        if (vaultService.isUsingVolatileFallback) {
          throw StateError(
            'OS Keychain is unavailable; cannot persist password.',
          );
        }
        await vaultService.savePassword(original.id, pwd);
        await vaultService.deleteApiKey(original.id);
        nextCredMode = CredentialPersistenceMode.savePasswordInKeychain;
        clearApiKeyId = true;
      case ProfileCredentialEditAction.updateApiKey:
        final key = newApiKey?.trim() ?? '';
        if (key.isEmpty) {
          throw ArgumentError(
            'API key cannot be empty when updating saved API key.',
          );
        }
        if (vaultService.isUsingVolatileFallback) {
          throw StateError(
            'OS Keychain is unavailable; cannot persist API key.',
          );
        }
        await vaultService.saveApiKey(original.id, key);
        await vaultService.deletePassword(original.id);
        nextCredMode = CredentialPersistenceMode.saveApiKeyInKeychain;
        clearApiKeyId = true;
      case ProfileCredentialEditAction.clearCredentials:
        await vaultService.deleteApiKey(original.id);
        await vaultService.deletePassword(original.id);
        nextCredMode = CredentialPersistenceMode.sessionOnly;
        clearApiKeyId = true;
    }

    final updated = original.copyWith(
      name: cleanName,
      lanHost: cleanLanHost,
      lanPort: lanPort,
      remoteHost: hasRemote ? cleanRemoteHost : null,
      clearRemoteHost: !hasRemote,
      remotePort: hasRemote ? (remotePort ?? defaultPort) : defaultPort,
      useTls: useTls,
      defaultReadOnly: defaultReadOnly,
      username: cleanUser ?? original.username,
      clearApiKeyId: clearApiKeyId,
      credentialMode: nextCredMode,
    );

    await vaultService.saveProfile(updated);
    repository.syncActiveProfile(updated);
    if (_lastAutoReconnectProfile?.id == updated.id) {
      _lastAutoReconnectProfile = updated;
      _lastAutoReconnectReadOnly = updated.defaultReadOnly;
    }
    await _reloadSavedProfiles();
    notifyListeners();
    return updated;
  }

  /// Synchronizes client-side profile metadata updates (such as custom
  /// Scrutiny URL or bound remote failover address) into both the active
  /// auto-reconnect snapshot and cached saved profiles list so subsequent
  /// background resumes or server switches never overwrite them with stale data.
  Future<void> syncPersistedProfileMeta(NasServerProfile updated) async {
    repository.syncActiveProfile(updated);
    if (_lastAutoReconnectProfile?.id == updated.id) {
      _lastAutoReconnectProfile = updated;
    }
    if (_retryProfile?.id == updated.id) {
      _retryProfile = updated;
    }
    await _reloadSavedProfiles();
    notifyListeners();
  }

  Future<void> deleteSavedProfile(String profileId) async {
    if (repository.activeProfile?.id == profileId && repository.isConnected) {
      await repository.revokeActiveDeviceApiKey();
    }
    await vaultService.deleteProfile(profileId);
    if (onProfileDeleted != null) {
      await onProfileDeleted!(profileId);
    }
    await _reloadSavedProfiles();
    notifyListeners();
  }

  Future<void> refreshSavedProfiles() async {
    await _reloadSavedProfiles();
    notifyListeners();
  }

}
