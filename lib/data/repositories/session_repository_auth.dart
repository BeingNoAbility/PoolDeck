part of 'session_repository.dart';

typedef _AuthBootstrapOutcome = ({
  AuthUserDto user,
  CredentialPersistenceMode effectiveCredentialMode,
  String? effectiveKey,
  String? passwordToPersist,
  int? provisionedApiKeyId,
  bool clearOldApiKey,
  bool clearOldPassword,
});

extension _SessionRepositoryAuth on SessionRepository {
  static _AuthBootstrapOutcome _authOutcome(
    AuthUserDto user,
    CredentialPersistenceMode mode, {
    String? key,
    String? password,
    int? apiKeyId,
    bool clearOldKey = false,
    bool clearOldPassword = false,
  }) =>
      (
        user: user,
        effectiveCredentialMode: mode,
        effectiveKey: key,
        passwordToPersist: password,
        provisionedApiKeyId: apiKeyId,
        clearOldApiKey: clearOldKey,
        clearOldPassword: clearOldPassword,
      );

  Future<_AuthBootstrapOutcome> _authenticateBootstrap(
    TrueNasSessionClient bootstrapClient,
    NasServerProfile profile, {
    required String? username,
    required String? password,
    required String? otpToken,
    required String? apiKey,
    required String? reconnectToken,
    required String deviceLabel,
    required bool readOnlyMode,
    required CredentialPersistenceMode? credentialMode,
    required bool requestReconnectToken,
  }) async {
    if (reconnectToken != null && reconnectToken.trim().isNotEmpty) {
      final user = await bootstrapClient.authenticateWithReconnectToken(
        reconnectToken.trim(),
      );
      return _authOutcome(user, profile.credentialMode);
    }
    if (apiKey != null && apiKey.trim().isNotEmpty) {
      final effectiveKey = apiKey.trim();
      final requestedMode =
          credentialMode ?? CredentialPersistenceMode.saveApiKeyInKeychain;
      final effectiveMode = requestedMode == CredentialPersistenceMode.sessionOnly
          ? CredentialPersistenceMode.sessionOnly
          : CredentialPersistenceMode.saveApiKeyInKeychain;
      final user = await bootstrapClient.authenticateWithApiKey(
        effectiveKey,
        username: username ?? profile.username,
        requestReconnectToken: requestReconnectToken,
      );
      return _authOutcome(
        user,
        effectiveMode,
        key: effectiveKey,
        clearOldKey:
            effectiveMode == CredentialPersistenceMode.sessionOnly &&
                credentialMode != null,
        clearOldPassword:
            effectiveMode != CredentialPersistenceMode.sessionOnly ||
                credentialMode != null,
      );
    }
    if (username != null &&
        username.isNotEmpty &&
        password != null &&
        password.isNotEmpty) {
      return _authenticateWithPassword(
        bootstrapClient,
        profile,
        username: username,
        password: password,
        otpToken: otpToken,
        deviceLabel: deviceLabel,
        readOnlyMode: readOnlyMode,
        credentialMode: credentialMode,
        requestReconnectToken: requestReconnectToken,
      );
    }
    return _authenticateWithSavedVaultCredential(
      bootstrapClient,
      profile,
      username: username,
      otpToken: otpToken,
      requestReconnectToken: requestReconnectToken,
    );
  }

  Future<_AuthBootstrapOutcome> _authenticateWithPassword(
    TrueNasSessionClient bootstrapClient,
    NasServerProfile profile, {
    required String username,
    required String password,
    required String? otpToken,
    required String deviceLabel,
    required bool readOnlyMode,
    required CredentialPersistenceMode? credentialMode,
    required bool requestReconnectToken,
  }) async {
    final requestedMode = credentialMode ??
        (readOnlyMode
            ? CredentialPersistenceMode.sessionOnly
            : CredentialPersistenceMode.issueDeviceApiKey);
    if (requestedMode == CredentialPersistenceMode.issueDeviceApiKey &&
        !readOnlyMode) {
      final provisioned =
          await bootstrapClient.authenticateWithPasswordAndIssueKey(
        username: username,
        password: password,
        deviceLabel: deviceLabel,
        otpToken: otpToken,
        requestReconnectToken: requestReconnectToken,
      );
      final effectiveKey =
          provisioned.apiKey.isNotEmpty ? provisioned.apiKey : null;
      if (!profile.isDemo && provisioned.apiKeyId != null) {
        await _revokePreviousProfileApiKey(
          bootstrapClient,
          profile,
          provisioned.apiKeyId!,
        );
      }
      return _authOutcome(
        provisioned.user,
        effectiveKey != null
            ? CredentialPersistenceMode.issueDeviceApiKey
            : CredentialPersistenceMode.sessionOnly,
        key: effectiveKey,
        apiKeyId: provisioned.apiKeyId,
        clearOldPassword: true,
      );
    }
    final user = await bootstrapClient.authenticateWithPasswordSessionOnly(
      username: username,
      password: password,
      otpToken: otpToken,
      requestReconnectToken: requestReconnectToken,
    );
    if (requestedMode == CredentialPersistenceMode.savePasswordInKeychain &&
        !vaultService.isUsingVolatileFallback) {
      return _authOutcome(
        user,
        CredentialPersistenceMode.savePasswordInKeychain,
        password: password,
        clearOldKey: true,
      );
    }
    final explicitSessionOnly =
        credentialMode == CredentialPersistenceMode.sessionOnly;
    return _authOutcome(
      user,
      CredentialPersistenceMode.sessionOnly,
      clearOldKey: explicitSessionOnly,
      clearOldPassword: explicitSessionOnly,
    );
  }

  Future<void> _revokePreviousProfileApiKey(
    TrueNasSessionClient bootstrapClient,
    NasServerProfile profile,
    int newKeyId,
  ) async {
    int? previousKeyId = profile.apiKeyId;
    if (previousKeyId == null) {
      for (final p in await vaultService.loadProfiles()) {
        if (p.id == profile.id && p.apiKeyId != null) {
          previousKeyId = p.apiKeyId;
          break;
        }
      }
    }
    if (previousKeyId != null && previousKeyId != newKeyId) {
      try {
        await bootstrapClient.revokeApiKey(previousKeyId);
      } catch (e) {
        _log('Best-effort revoke of previous API key #$previousKeyId failed.', e);
      }
    }
  }

  Future<_AuthBootstrapOutcome> _authenticateWithSavedVaultCredential(
    TrueNasSessionClient bootstrapClient,
    NasServerProfile profile, {
    required String? username,
    required String? otpToken,
    required bool requestReconnectToken,
  }) async {
    final savedKey = await vaultService.getApiKey(profile.id);
    if (savedKey != null && savedKey.isNotEmpty) {
      final user = await bootstrapClient.authenticateWithApiKey(
        savedKey,
        username: profile.username,
        requestReconnectToken: requestReconnectToken,
      );
      return _authOutcome(
        user,
        profile.credentialMode == CredentialPersistenceMode.issueDeviceApiKey
            ? CredentialPersistenceMode.issueDeviceApiKey
            : CredentialPersistenceMode.saveApiKeyInKeychain,
        key: savedKey,
      );
    }
    final savedPwd = await vaultService.getSavedPassword(profile.id);
    final savedUser =
        (username != null && username.isNotEmpty) ? username : profile.username;
    if (savedPwd != null &&
        savedPwd.isNotEmpty &&
        savedUser != null &&
        savedUser.isNotEmpty) {
      final user = await bootstrapClient.authenticateWithPasswordSessionOnly(
        username: savedUser,
        password: savedPwd,
        otpToken: otpToken,
        requestReconnectToken: requestReconnectToken,
      );
      return _authOutcome(user, CredentialPersistenceMode.savePasswordInKeychain);
    }
    throw const TrueNasAuthException(
      'No saved credential found for this NAS profile.',
    );
  }

  Future<void> _maybeMintV27ReconnectToken(
    TrueNasSessionClient bootstrapClient,
    TrueNasSessionClient negotiatedClient,
    NasServerProfile profile, {
    required String? effectiveKey,
    required String? username,
    required String? password,
    required String? otpToken,
    required bool readOnlyMode,
  }) async {
    if (readOnlyMode ||
        profile.isDemo ||
        !negotiatedClient.capabilities.version.isAtLeast(27, 0) ||
        bootstrapClient.lastReconnectToken != null) {
      return;
    }
    try {
      if (effectiveKey != null && effectiveKey.isNotEmpty) {
        await bootstrapClient.authenticateWithApiKey(
          effectiveKey,
          username: username ?? profile.username,
          requestReconnectToken: true,
        );
      } else if (username != null &&
          username.isNotEmpty &&
          password != null &&
          password.isNotEmpty &&
          (otpToken == null || otpToken.trim().isEmpty)) {
        await bootstrapClient.authenticateWithPasswordSessionOnly(
          username: username,
          password: password,
          requestReconnectToken: true,
        );
      }
    } on PoolDeckException catch (e) {
      _log('Optional reconnect_token exchange skipped after authentication.', e);
    }
  }

  Future<({SessionAccessMode mode, bool serverDowngradedReadOnly})>
      _applyPrivilegeMode(
    TrueNasSessionClient negotiatedClient,
    AuthUserDto user, {
    required bool readOnlyMode,
  }) async {
    final targetRpc = negotiatedClient.rpcClient;
    if (user.isServerReadOnly) {
      targetRpc.readOnlyEnforced = true;
      return (
        mode: SessionAccessMode.serverReadOnly,
        serverDowngradedReadOnly: false,
      );
    }
    if (!readOnlyMode) {
      targetRpc.readOnlyEnforced = false;
      return (
        mode: SessionAccessMode.fullAdmin,
        serverDowngradedReadOnly: false,
      );
    }
    targetRpc.readOnlyEnforced = true;
    var downgraded = false;
    if (negotiatedClient.capabilities.supportsPrivilegeBecomeReadOnly) {
      try {
        await negotiatedClient.becomeServerReadOnly();
        downgraded = true;
      } catch (e) {
        _log(
          'privilege.become_readonly failed during connect; retaining client-side read-only guard.',
          e,
        );
      }
    }
    return (
      mode: SessionAccessMode.clientReadOnly,
      serverDowngradedReadOnly: downgraded,
    );
  }

  Future<NasServerProfile> _persistProfileAndCredentials(
    TrueNasSessionClient bootstrapClient,
    NasServerProfile profile,
    TrueNasSessionClient negotiatedClient,
    _AuthBootstrapOutcome auth, {
    required bool readOnlyMode,
    required bool isTransparentReconnect,
    bool persistDefaultReadOnly = true,
    bool isStaging = false,
    required int epoch,
  }) async {
    var effectiveCredentialMode = auth.effectiveCredentialMode;
    if (!profile.isDemo && auth.passwordToPersist != null) {
      try {
        await vaultService.savePassword(profile.id, auth.passwordToPersist!);
      } catch (_) {
        effectiveCredentialMode = CredentialPersistenceMode.sessionOnly;
      }
    }
    NasServerProfile? persistedProfile;
    if (!profile.isDemo) {
      try {
        for (final p in await vaultService.loadProfiles()) {
          if (p.id == profile.id) {
            persistedProfile = p;
            break;
          }
        }
      } catch (e) {
        _log('Optional saved profile metadata lookup skipped after connection.', e);
      }
    }
    final incomingScrutiny = profile.scrutinyBaseUrl?.trim() ?? '';
    final incomingRemote = profile.remoteHost?.trim() ?? '';
    final persistedDefaultReadOnly =
        persistedProfile?.defaultReadOnly ?? profile.defaultReadOnly;
    final updatedProfile = profile.copyWith(
      username: auth.user.username,
      apiKeyId: auth.provisionedApiKeyId ?? profile.apiKeyId,
      defaultReadOnly: (!persistDefaultReadOnly || isTransparentReconnect)
          ? persistedDefaultReadOnly
          : readOnlyMode,
      credentialMode: effectiveCredentialMode,
      lastConnectedAt: DateTime.now(),
      lastKnownServerVersion: negotiatedClient.capabilities.version.raw,
      scrutinyBaseUrl: incomingScrutiny.isNotEmpty
          ? incomingScrutiny
          : persistedProfile?.scrutinyBaseUrl,
      remoteHost:
          incomingRemote.isNotEmpty ? incomingRemote : persistedProfile?.remoteHost,
      remotePort: incomingRemote.isNotEmpty
          ? profile.remotePort
          : (persistedProfile?.remotePort ?? profile.remotePort),
    );
    if (profile.isDemo) return updatedProfile;
    try {
      await vaultService.saveProfile(updatedProfile);
      if (auth.clearOldApiKey) await vaultService.deleteApiKey(updatedProfile.id);
      if (auth.clearOldPassword) {
        await vaultService.deletePassword(updatedProfile.id);
      }
      if (auth.effectiveKey != null &&
          auth.effectiveKey!.isNotEmpty &&
          effectiveCredentialMode != CredentialPersistenceMode.sessionOnly) {
        await vaultService.saveApiKey(updatedProfile.id, auth.effectiveKey!);
      }
    } on VaultUnavailableException catch (vaultErr) {
      if (effectiveCredentialMode == CredentialPersistenceMode.sessionOnly &&
          auth.provisionedApiKeyId == null) {
        _log(
          'OS Keychain unavailable during session-only connect; keeping session in RAM.',
          vaultErr,
        );
      } else {
        if (!isStaging) {
          await _abortConnectCleanup(
            bootstrapClient,
            auth.provisionedApiKeyId,
            'Keychain save error',
            epoch: epoch,
          );
        }
        rethrow;
      }
    } catch (_) {
      if (!isStaging) {
        await _abortConnectCleanup(
          bootstrapClient,
          auth.provisionedApiKeyId,
          'Keychain save error',
          epoch: epoch,
        );
      }
      rethrow;
    }
    return updatedProfile;
  }
}
