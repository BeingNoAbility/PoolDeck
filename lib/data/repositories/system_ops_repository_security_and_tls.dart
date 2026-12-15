part of 'system_ops_repository.dart';

mixin _SystemOpsRepositorySecurityAndTls on _SystemOpsRepositoryBase {
  // ═══════════════════════════════════════════════════════════════════════════
  // 4. Security (2FA TOTP), General System, NTP Servers & API Keys
  // ═══════════════════════════════════════════════════════════════════════════

  Future<TwoFactorConfigDto> fetchTwoFactorConfig() async {
    final raw = await rpcClient.call('auth.twofactor.config');
    if (raw is Map) {
      return TwoFactorConfigDto.fromJson(Map<String, dynamic>.from(raw));
    }
    return const TwoFactorConfigDto();
  }

  ExecutionPlan planRenewUser2faSecret({
    required String username,
    required bool isZh,
  }) {
    return ExecutionPlan(
      title: 'Generate 2FA TOTP Secret for "$username"',
          titleMessage: LocalizedMessage(OpsPlanL10nKey.opsPlanGenerate2faTotpSecretFor, {'p0': (username).toString()}),
      summary: 'Generates a fresh TOTP secret in TrueNAS and displays an offline QR code for your authenticator app.',
          summaryMessage: const LocalizedMessage(OpsPlanL10nKey.opsPlanGeneratesAFreshTotpSecret),
      steps: [
        ExecutionStep(
          plainTitle: 'Generate user 2FA TOTP secret',
          plainTitleMessage: const LocalizedMessage(OpsPlanL10nKey.opsPlanGenerateUser2faTotpSecret),
          rpcMethod: 'user.renew_2fa_secret',
          rpcParamsPreview: [
            username,
            {'interval': 30, 'otp_digits': 6},
          ],
        ),
      ],
    );
  }

  Future<TwoFactorSecretDto> executeRenewUser2faSecret({
    required String username,
    required String hostname,
  }) async {
    _requireWritable('user.renew_2fa_secret');
    final raw = await rpcClient.call('user.renew_2fa_secret', [
      username,
      {'interval': 30, 'otp_digits': 6},
    ]);
    if (raw is Map) {
      final dto = TwoFactorSecretDto.fromJson(
        Map<String, dynamic>.from(raw),
        username: username,
        hostname: hostname,
      );
      if (dto.provisioningUri.isEmpty && dto.secret.isNotEmpty) {
        return TwoFactorSecretDto(
          secret: dto.secret,
          provisioningUri: TotpVerifier.buildProvisioningUri(
            secret: dto.secret,
            accountName: username,
            issuer: 'TrueNAS ($hostname)',
            intervalSeconds: dto.intervalSeconds,
            digits: dto.otpDigits,
          ),
          intervalSeconds: dto.intervalSeconds,
          otpDigits: dto.otpDigits,
        );
      }
      if (dto.secret.isEmpty && dto.provisioningUri.isNotEmpty) {
        final extracted = TotpVerifier.extractSecretFromUri(dto.provisioningUri) ?? '';
        return TwoFactorSecretDto(
          secret: extracted,
          provisioningUri: dto.provisioningUri,
          intervalSeconds: dto.intervalSeconds,
          otpDigits: dto.otpDigits,
        );
      }
      return dto;
    }
    throw const TrueNasConnectionException('Unexpected response from user.renew_2fa_secret');
  }

  ExecutionPlan planUnsetUser2faSecret({
    required String username,
    required bool isZh,
  }) {
    return ExecutionPlan(
      title: 'Clear 2FA Secret for "$username"',
          titleMessage: LocalizedMessage(OpsPlanL10nKey.opsPlanClear2faSecretFor, {'p0': (username).toString()}),
      summary: 'Removes the TOTP secret associated with this user account.',
          summaryMessage: const LocalizedMessage(OpsPlanL10nKey.opsPlanRemovesTheTotpSecretAssociated),
      steps: [
        ExecutionStep(
          plainTitle: 'Unset user 2FA secret',
          plainTitleMessage: const LocalizedMessage(OpsPlanL10nKey.opsPlanUnsetUser2faSecret),
          rpcMethod: 'user.unset_2fa_secret',
          rpcParamsPreview: [username],
          isDestructive: true,
        ),
      ],
    );
  }

  Future<void> executeUnsetUser2faSecret(String username) async {
    _requireWritable('user.unset_2fa_secret');
    await rpcClient.call('user.unset_2fa_secret', [username]);
  }

  ExecutionPlan planUpdateGlobal2fa({
    required bool enabled,
    required int window,
    required bool sshEnabled,
    required bool isZh,
  }) {
    final payload = <String, dynamic>{
      'enabled': enabled,
      'window': window,
      'services': {'ssh': sshEnabled},
    };
    return ExecutionPlan(
      title: (enabled ? 'Enable Global TrueNAS Two-Factor Auth (2FA)' : 'Disable Global TrueNAS Two-Factor Auth (2FA)'),
          titleMessage: (enabled ? const LocalizedMessage(OpsPlanL10nKey.opsPlanEnableGlobalTruenasTwoFactor) : const LocalizedMessage(OpsPlanL10nKey.opsPlanDisableGlobalTruenasTwoFactor)),
      summary: (enabled ? 'Password logins will require a 6-digit TOTP code (API keys continue working).' : 'Password logins will no longer require a 2FA code.'),
          summaryMessage: (enabled ? const LocalizedMessage(OpsPlanL10nKey.opsPlanPasswordLoginsWillRequireA) : const LocalizedMessage(OpsPlanL10nKey.opsPlanPasswordLoginsWillNoLonger)),
      steps: [
        ExecutionStep(
          plainTitle: 'Update global 2FA policy',
          plainTitleMessage: const LocalizedMessage(OpsPlanL10nKey.opsPlanUpdateGlobal2faPolicy),
          rpcMethod: 'auth.twofactor.update',
          rpcParamsPreview: [payload],
          isDestructive: !enabled,
        ),
      ],
    );
  }

  Future<void> executeUpdateGlobal2fa({
    required bool enabled,
    required int window,
    required bool sshEnabled,
  }) async {
    _requireWritable('auth.twofactor.update');
    await rpcClient.call('auth.twofactor.update', [
      {
        'enabled': enabled,
        'window': window,
        'services': {'ssh': sshEnabled},
      },
    ]);
  }

  Future<SystemGeneralConfigDto> fetchSystemGeneralConfig() async {
    final raw = await rpcClient.call('system.general.config');
    if (raw is Map) {
      return SystemGeneralConfigDto.fromJson(Map<String, dynamic>.from(raw));
    }
    return const SystemGeneralConfigDto();
  }

  Future<Map<String, String>> fetchTimezoneChoices() async {
    final raw = await rpcClient.call('system.general.timezone_choices');
    if (raw is Map) {
      return raw.map((k, v) => MapEntry(k.toString(), v.toString()));
    }
    return const {
      'Asia/Shanghai': 'Asia/Shanghai',
      'UTC': 'UTC',
      'America/New_York': 'America/New_York',
      'Europe/London': 'Europe/London',
    };
  }

  ExecutionPlan planUpdateSystemGeneral({
    required Map<String, dynamic> payload,
    required bool portsChanged,
    required bool isZh,
  }) {
    return ExecutionPlan(
      title: 'Save TrueNAS System General Settings',
          titleMessage: const LocalizedMessage(OpsPlanL10nKey.opsPlanSaveTruenasSystemGeneralSettings),
      summary: 'Updates system timezone, HTTPS redirect, or WebUI ports.',
          summaryMessage: const LocalizedMessage(OpsPlanL10nKey.opsPlanUpdatesSystemTimezoneHttpsRedirect),
      warnings: [
        if (portsChanged)
          'You modified WebUI ports. Restarting the WebUI will require reconnecting on the new port.',
      ],
          warningMessages: [
        if (portsChanged)
          const LocalizedMessage(OpsPlanL10nKey.opsPlanYouModifiedWebuiPortsRestarting),
      ],
      steps: [
        ExecutionStep(
          plainTitle: 'Update system general config',
          plainTitleMessage: const LocalizedMessage(OpsPlanL10nKey.opsPlanUpdateSystemGeneralConfig),
          rpcMethod: 'system.general.update',
          rpcParamsPreview: [payload],
          isDestructive: portsChanged,
        ),
      ],
    );
  }

  Future<void> executeUpdateSystemGeneral(Map<String, dynamic> payload) async {
    _requireWritable('system.general.update');
    await rpcClient.call('system.general.update', [payload]);
  }

  Future<void> executeRestartWebUi() async {
    _requireWritable('system.general.ui_restart');
    await rpcClient.call('system.general.ui_restart');
  }

  Future<List<NtpServerDto>> fetchNtpServers() async {
    final raw = await rpcClient.call('system.ntpserver.query');
    if (raw is! List) return const [];
    return raw
        .whereType<Map>()
        .map((m) => NtpServerDto.fromJson(Map<String, dynamic>.from(m)))
        .toList(growable: false);
  }

  ExecutionPlan planSaveNtpServer({
    int? existingId,
    required Map<String, dynamic> payload,
    required bool isZh,
  }) {
    final isCreate = existingId == null;
    final addr = payload['address']?.toString() ?? '';
    return ExecutionPlan(
      title: (isCreate ? 'Add NTP Server "$addr"' : 'Update NTP Server "$addr"'),
          titleMessage: (isCreate ? LocalizedMessage(OpsPlanL10nKey.opsPlanAddNtpServer, {'p0': (addr).toString()}) : LocalizedMessage(OpsPlanL10nKey.opsPlanUpdateNtpServer, {'p0': (addr).toString()})),
      summary: 'Keeps TrueNAS system clock accurate for 2FA TOTP & TLS certificate validation.',
          summaryMessage: const LocalizedMessage(OpsPlanL10nKey.opsPlanKeepsTruenasSystemClockAccurate),
      steps: [
        ExecutionStep(
          plainTitle: (isCreate ? 'Create NTP server' : 'Update NTP server'),
          plainTitleMessage: (isCreate ? const LocalizedMessage(OpsPlanL10nKey.opsPlanCreateNtpServer) : const LocalizedMessage(OpsPlanL10nKey.opsPlanUpdateNtpServer5437)),
          rpcMethod: isCreate
              ? 'system.ntpserver.create'
              : 'system.ntpserver.update',
          rpcParamsPreview: isCreate ? [payload] : [existingId, payload],
        ),
      ],
    );
  }

  Future<void> executeSaveNtpServer({
    int? existingId,
    required Map<String, dynamic> payload,
  }) async {
    if (existingId == null) {
      _requireWritable('system.ntpserver.create');
      await rpcClient.call('system.ntpserver.create', [payload]);
    } else {
      _requireWritable('system.ntpserver.update');
      await rpcClient.call('system.ntpserver.update', [existingId, payload]);
    }
  }

  ExecutionPlan planDeleteNtpServer({
    required NtpServerDto server,
    required bool isZh,
  }) {
    return ExecutionPlan(
      title: 'Delete NTP Server "${server.address}"',
          titleMessage: LocalizedMessage(OpsPlanL10nKey.opsPlanDeleteNtpServer, {'p0': (server.address).toString()}),
      summary: 'Removes this NTP server from TrueNAS time synchronization.',
          summaryMessage: const LocalizedMessage(OpsPlanL10nKey.opsPlanRemovesThisNtpServerFrom),
      steps: [
        ExecutionStep(
          plainTitle: 'Delete NTP server',
          plainTitleMessage: const LocalizedMessage(OpsPlanL10nKey.opsPlanDeleteNtpServer6b65),
          rpcMethod: 'system.ntpserver.delete',
          rpcParamsPreview: [server.id],
          isDestructive: true,
        ),
      ],
    );
  }

  Future<void> executeDeleteNtpServer(int id) async {
    _requireWritable('system.ntpserver.delete');
    await rpcClient.call('system.ntpserver.delete', [id]);
  }

  Future<List<ApiKeyDto>> fetchApiKeys() async {
    dynamic raw;
    try {
      raw = await rpcClient.call('api_key.query');
    } catch (_) {
      raw = await rpcClient.call('api_key.my_keys');
    }
    if (raw is! List) return const [];
    return raw
        .whereType<Map>()
        .map((m) => ApiKeyDto.fromJson(Map<String, dynamic>.from(m)))
        .toList(growable: false);
  }

  ExecutionPlan planCreateApiKey({
    required String name,
    required String username,
    required bool isZh,
  }) {
    final payload = <String, dynamic>{
      'name': name.trim(),
      'username': username,
    };
    return ExecutionPlan(
      title: 'Create API Key "${name.trim()}"',
          titleMessage: LocalizedMessage(OpsPlanL10nKey.opsPlanCreateApiKey, {'p0': (name.trim()).toString()}),
      summary: 'Issues a new TrueNAS API Key for "$username". The raw secret is shown only once.',
          summaryMessage: LocalizedMessage(OpsPlanL10nKey.opsPlanIssuesANewTruenasApi, {'p0': (username).toString()}),
      steps: [
        ExecutionStep(
          plainTitle: 'Issue TrueNAS API Key',
          plainTitleMessage: const LocalizedMessage(OpsPlanL10nKey.opsPlanIssueTruenasApiKey),
          rpcMethod: 'api_key.create',
          rpcParamsPreview: [payload],
        ),
      ],
    );
  }

  Future<CreatedApiKeyResult> executeCreateApiKey({
    required String name,
    required String username,
  }) async {
    _requireWritable('api_key.create');
    final raw = await rpcClient.call('api_key.create', [
      {
        'name': name.trim(),
        'username': username,
      },
    ]);
    if (raw is Map) {
      return CreatedApiKeyResult(
        id: (raw['id'] as num?)?.toInt() ?? 0,
        name: raw['name']?.toString() ?? name.trim(),
        keySecret: raw['key']?.toString() ?? '',
      );
    }
    throw const TrueNasConnectionException('Unexpected response from api_key.create');
  }

  ExecutionPlan planDeleteApiKey({
    required ApiKeyDto key,
    required bool isZh,
  }) {
    return ExecutionPlan(
      title: 'Revoke API Key "${key.name}"',
          titleMessage: LocalizedMessage(OpsPlanL10nKey.opsPlanRevokeApiKey, {'p0': (key.name).toString()}),
      summary: 'Immediately revokes access for any client or integration using this API key.',
          summaryMessage: const LocalizedMessage(OpsPlanL10nKey.opsPlanImmediatelyRevokesAccessForAny),
      steps: [
        ExecutionStep(
          plainTitle: 'Revoke & delete API Key',
          plainTitleMessage: const LocalizedMessage(OpsPlanL10nKey.opsPlanRevokeDeleteApiKey),
          rpcMethod: 'api_key.delete',
          rpcParamsPreview: [key.id],
          isDestructive: true,
        ),
      ],
    );
  }

  Future<void> executeDeleteApiKey(int keyId) async {
    _requireWritable('api_key.delete');
    await rpcClient.call('api_key.delete', [keyId]);
  }


  Future<List<TlsCertificateDto>> fetchCertificates() async {
    final raw = await rpcClient.call('certificate.query', const [
      <dynamic>[],
      {'select': SystemOpsRepository.kSafeCertificateSelectFields},
    ]);
    if (raw is! List) return const [];
    return raw
        .whereType<Map>()
        .map((m) => TlsCertificateDto.fromJson(Map<String, dynamic>.from(m)))
        .toList(growable: false);
  }

  Future<Map<String, String>> fetchUiCertificateChoices() async {
    final raw = await rpcClient.call('system.general.ui_certificate_choices');
    if (raw is! Map) return const {};
    return raw.map((k, v) => MapEntry(k.toString(), v.toString()));
  }

  Future<Map<String, String>> fetchAcmeServerChoices() async {
    final raw = await rpcClient.call('certificate.acme_server_choices');
    if (raw is! Map) return const {};
    return raw.map((k, v) => MapEntry(k.toString(), v.toString()));
  }

  Future<List<AcmeDnsAuthenticatorDto>> fetchAcmeAuthenticators() async {
    final raw = await rpcClient.call('acme.dns.authenticator.query');
    if (raw is! List) return const [];
    return raw
        .whereType<Map>()
        .map(
          (m) => AcmeDnsAuthenticatorDto.fromJson(Map<String, dynamic>.from(m)),
        )
        .toList(growable: false);
  }

  ExecutionPlan planCreateSelfSignedCertificate({
    required String name,
    required String commonName,
    required List<String> sanList,
    int lifetimeDays = 825,
    bool setAsActiveWebUiCert = false,
    required bool isZh,
  }) {
    final previewPayload = <String, dynamic>{
      'name': name.trim(),
      'create_type': 'CERTIFICATE_CREATE_IMPORTED',
      'certificate':
          '<Locally generated ECDSA P-256 X.509 v3 PEM, CN=${commonName.trim()}, SAN=${sanList.join(",")}, ${lifetimeDays}d>',
      'privatekey': '••••••',
    };
    return ExecutionPlan(
      title: 'Generate & Import Self-Signed TLS Cert "$name"',
          titleMessage: LocalizedMessage(OpsPlanL10nKey.opsPlanGenerateImportSelfSignedTls, {'p0': (name).toString()}),
      summary:
          'Locally generates a $lifetimeDays-day ECDSA P-256 self-signed X.509 v3 certificate and imports it via CERTIFICATE_CREATE_IMPORTED${setAsActiveWebUiCert ? ", activating it for TrueNAS WebUI" : ""}.',
      summaryMessage: setAsActiveWebUiCert
          ? LocalizedMessage(
              OpsPlanL10nKey.opsPlanSelfSignedCertSummaryActivate,
              {'p0': '$lifetimeDays'},
            )
          : LocalizedMessage(
              OpsPlanL10nKey.opsPlanSelfSignedCertSummaryImportOnly,
              {'p0': '$lifetimeDays'},
            ),
      steps: [
        ExecutionStep(
          plainTitle: 'Import self-signed cert "$name"',
          plainTitleMessage: LocalizedMessage(OpsPlanL10nKey.opsPlanImportSelfSignedCert, {'p0': (name).toString()}),
          rpcMethod: 'certificate.create',
          rpcParamsPreview: [previewPayload],
        ),
        if (setAsActiveWebUiCert)
          ExecutionStep(
            plainTitle: 'Activate for TrueNAS WebUI',
          plainTitleMessage: const LocalizedMessage(OpsPlanL10nKey.opsPlanActivateForTruenasWebui),
            rpcMethod: 'system.general.update',
            rpcParamsPreview: [
              {'ui_certificate': '<new_cert_id>'},
            ],
          ),
      ],
    );
  }

  Future<void> executeCreateSelfSignedCertificate({
    required String name,
    required String commonName,
    required List<String> sanList,
    int lifetimeDays = 825,
    bool setAsActiveWebUiCert = false,
  }) async {
    _requireWritable('certificate.create');
    final generated = await const X509SelfSignedGenerator().generate(
      commonName: commonName.trim(),
      sanList: sanList,
      lifetimeDays: lifetimeDays,
    );
    final payload = <String, dynamic>{
      'name': name.trim(),
      'create_type': 'CERTIFICATE_CREATE_IMPORTED',
      'certificate': generated.certificatePem,
      'privatekey': generated.privateKeyPem,
    };
    final created = await _callPossiblyAsyncJob('certificate.create', [payload]);
    if (setAsActiveWebUiCert && created is Map && created['id'] is num) {
      _requireWritable('system.general.update');
      await rpcClient.call('system.general.update', [
        {'ui_certificate': (created['id'] as num).toInt()},
      ]);
    }
  }

  ExecutionPlan planSwitchWebUiCertificate({
    required TlsCertificateDto cert,
    required bool isZh,
  }) {
    return ExecutionPlan(
      title: 'Switch WebUI Certificate to "${cert.name}"',
          titleMessage: LocalizedMessage(OpsPlanL10nKey.opsPlanSwitchWebuiCertificateTo, {'p0': (cert.name).toString()}),
      summary: 'Sets "${cert.name}" as the active TrueNAS WebUI HTTPS certificate.',
          summaryMessage: LocalizedMessage(OpsPlanL10nKey.opsPlanSetsAsTheActiveTruenas, {'p0': (cert.name).toString()}),
      steps: [
        ExecutionStep(
          plainTitle: 'Update active WebUI certificate',
          plainTitleMessage: const LocalizedMessage(OpsPlanL10nKey.opsPlanUpdateActiveWebuiCertificate),
          rpcMethod: 'system.general.update',
          rpcParamsPreview: [
            {'ui_certificate': cert.id},
          ],
        ),
      ],
    );
  }

  Future<void> executeSwitchWebUiCertificate(int certId) async {
    _requireWritable('system.general.update');
    await rpcClient.call('system.general.update', [
      {'ui_certificate': certId},
    ]);
  }

  ExecutionPlan planDeleteCertificate({
    required TlsCertificateDto cert,
    required bool isZh,
  }) {
    return ExecutionPlan(
      title: 'Delete Unused TLS Certificate "${cert.name}"',
          titleMessage: LocalizedMessage(OpsPlanL10nKey.opsPlanDeleteUnusedTlsCertificate, {'p0': (cert.name).toString()}),
      summary: 'Permanently deletes unused certificate "${cert.name}".',
          summaryMessage: LocalizedMessage(OpsPlanL10nKey.opsPlanPermanentlyDeletesUnusedCertificate, {'p0': (cert.name).toString()}),
      steps: [
        ExecutionStep(
          plainTitle: 'Delete certificate #${cert.id}',
          plainTitleMessage: LocalizedMessage(OpsPlanL10nKey.opsPlanDeleteCertificate, {'p0': (cert.id).toString()}),
          rpcMethod: 'certificate.delete',
          rpcParamsPreview: [cert.id],
          isDestructive: true,
        ),
      ],
    );
  }

  Future<void> executeDeleteCertificate({
    required int certId,
    int? activeUiCertificateId,
  }) async {
    if (activeUiCertificateId != null && certId == activeUiCertificateId) {
      throw StateError(
        'Refusing to delete active WebUI TLS certificate #$certId.',
      );
    }
    _requireWritable('certificate.delete');
    await _callPossiblyAsyncJob('certificate.delete', [certId]);
  }

  ExecutionPlan planSaveAcmeAuthenticator({
    int? existingId,
    required Map<String, dynamic> payload,
    required bool isZh,
  }) {
    final normalized = SystemOpsRepository.normalizeAcmeAuthenticatorPayload(payload);
    final isEdit = existingId != null;
    final name = normalized['name']?.toString() ?? 'ACME DNS';
    final redacted = SystemOpsRepository.redactSensitivePreview(normalized);
    return ExecutionPlan(
      title: (isEdit ? 'Update ACME Authenticator "$name"' : 'Add ACME Authenticator "$name"'),
          titleMessage: (isEdit ? LocalizedMessage(OpsPlanL10nKey.opsPlanUpdateAcmeAuthenticator, {'p0': (name).toString()}) : LocalizedMessage(OpsPlanL10nKey.opsPlanAddAcmeAuthenticator, {'p0': (name).toString()})),
      summary: 'Configures DNS-01 authenticator for automated Let\'s Encrypt renewals (tokens redacted).',
          summaryMessage: const LocalizedMessage(OpsPlanL10nKey.opsPlanConfiguresDns01AuthenticatorFor),
      steps: [
        ExecutionStep(
          plainTitle: (isEdit ? 'Update authenticator #$existingId' : 'Create authenticator "$name"'),
          plainTitleMessage: (isEdit ? LocalizedMessage(OpsPlanL10nKey.opsPlanUpdateAuthenticator, {'p0': (existingId).toString()}) : LocalizedMessage(OpsPlanL10nKey.opsPlanCreateAuthenticator, {'p0': (name).toString()})),
          rpcMethod: isEdit
              ? 'acme.dns.authenticator.update'
              : 'acme.dns.authenticator.create',
          rpcParamsPreview: isEdit ? [existingId, redacted] : [redacted],
        ),
      ],
    );
  }

  Future<void> executeSaveAcmeAuthenticator({
    int? existingId,
    required Map<String, dynamic> payload,
  }) async {
    final normalized = SystemOpsRepository.normalizeAcmeAuthenticatorPayload(payload);
    if (existingId != null) {
      _requireWritable('acme.dns.authenticator.update');
      await rpcClient.call('acme.dns.authenticator.update', [existingId, normalized]);
    } else {
      _requireWritable('acme.dns.authenticator.create');
      await rpcClient.call('acme.dns.authenticator.create', [normalized]);
    }
  }

  ExecutionPlan planDeleteAcmeAuthenticator({
    required AcmeDnsAuthenticatorDto auth,
    required bool isZh,
  }) {
    return ExecutionPlan(
      title: 'Delete ACME Authenticator "${auth.name}"',
          titleMessage: LocalizedMessage(OpsPlanL10nKey.opsPlanDeleteAcmeAuthenticator, {'p0': (auth.name).toString()}),
      summary: 'Removes DNS-01 authenticator "${auth.name}".',
          summaryMessage: LocalizedMessage(OpsPlanL10nKey.opsPlanRemovesDns01Authenticator, {'p0': (auth.name).toString()}),
      steps: [
        ExecutionStep(
          plainTitle: 'Delete authenticator #${auth.id}',
          plainTitleMessage: LocalizedMessage(OpsPlanL10nKey.opsPlanDeleteAuthenticator, {'p0': (auth.id).toString()}),
          rpcMethod: 'acme.dns.authenticator.delete',
          rpcParamsPreview: [auth.id],
          isDestructive: true,
        ),
      ],
    );
  }

  Future<void> executeDeleteAcmeAuthenticator(int id) async {
    _requireWritable('acme.dns.authenticator.delete');
    await rpcClient.call('acme.dns.authenticator.delete', [id]);
  }
}
