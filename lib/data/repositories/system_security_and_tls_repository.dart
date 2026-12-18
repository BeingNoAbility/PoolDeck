import 'package:pooldeck/data/models/system_ops_dtos.dart';
import 'package:pooldeck/data/repositories/nas_operation.dart';
import 'package:pooldeck/data/services/transport/json_rpc_models.dart';
import 'package:pooldeck/data/services/transport/truenas_job_runner.dart';
import 'package:pooldeck/data/services/transport/truenas_rpc_client.dart';
import 'package:pooldeck/domain/models/execution_plan.dart';
import 'package:pooldeck/domain/models/localized_message.dart';
import 'package:pooldeck/domain/security/totp_verifier.dart';
import 'package:pooldeck/domain/security/x509_self_signed_generator.dart';

/// Repository for Account Security (2FA TOTP), General System Settings, NTP
/// Servers, API Keys, TLS Certificates, and ACME DNS Authenticators.
class SystemSecurityAndTlsRepository {
  SystemSecurityAndTlsRepository({required this.rpcClient});

  final TrueNasRpcClient rpcClient;

  TrueNasJobRunner get _jobRunner => TrueNasJobRunner(rpcClient);

  Future<T> runOperation<T>(NasOperation<T> operation) =>
      operation.execute(rpcClient, _jobRunner);

  /// Safe projection fields for `certificate.query` that explicitly exclude
  /// `privatekey` and `CSR` so private key material is never transmitted over WS.
  static const List<String> kSafeCertificateSelectFields = [
    'id',
    'name',
    'common',
    'SAN',
    'san',
    'from',
    'until',
    'issuer',
    'organization',
    'DN',
    'acme',
    'key_type',
    'key_length',
    'expired',
  ];

  /// Normalizes an `acme.dns.authenticator.*` payload to TrueNAS 25.10's strict
  /// Pydantic discriminated-union schema (`attributes['authenticator']`,
  /// exact-case `'OVH'`, no top-level `'authenticator'`).
  static Map<String, dynamic> normalizeAcmeAuthenticatorPayload(
    Map<String, dynamic> raw,
  ) {
    final out = Map<String, dynamic>.from(raw);
    final topAuth = out.remove('authenticator')?.toString().trim();
    final attrs = out['attributes'] is Map
        ? Map<String, dynamic>.from(out['attributes'] as Map)
        : <String, dynamic>{};
    var authVal = attrs['authenticator']?.toString().trim();
    if (authVal == null || authVal.isEmpty) {
      authVal = topAuth;
    }
    if (authVal != null && authVal.isNotEmpty) {
      attrs['authenticator'] =
          authVal.toLowerCase() == 'ovh' ? 'OVH' : authVal;
    }
    out['attributes'] = attrs;
    return out;
  }

  // ═══════════════════════════════════════════════════════════════════════════
  // 1. Two-Factor Authentication (`auth.twofactor.*`, `user.*_2fa_secret`)
  // ═══════════════════════════════════════════════════════════════════════════

  Future<TwoFactorConfigDto> fetchTwoFactorConfig() async {
    final raw = await rpcClient.call('auth.twofactor.config');
    return raw is Map
        ? TwoFactorConfigDto.fromJson(Map<String, dynamic>.from(raw))
        : const TwoFactorConfigDto();
  }

  SingleRpcCommand<TwoFactorSecretDto> renewUser2faSecretOp({
    required String username,
    String hostname = 'truenas',
  }) =>
      SingleRpcCommand<TwoFactorSecretDto>(
        titleMessage: LocalizedMessage(
          OpsPlanL10nKey.opsPlanGenerate2faTotpSecretFor,
          {'p0': username},
        ),
        summaryMessage: const LocalizedMessage(
          OpsPlanL10nKey.opsPlanGeneratesAFreshTotpSecret,
        ),
        stepTitleMessage: const LocalizedMessage(
          OpsPlanL10nKey.opsPlanGenerateUser2faTotpSecret,
        ),
        rpcMethod: 'user.renew_2fa_secret',
        rpcParams: [
          username,
          {'interval': 30, 'otp_digits': 6},
        ],
        parseResult: (raw) {
          if (raw is! Map) {
            throw const TrueNasConnectionException(
              'Unexpected response from user.renew_2fa_secret',
            );
          }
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
            return TwoFactorSecretDto(
              secret: TotpVerifier.extractSecretFromUri(dto.provisioningUri) ?? '',
              provisioningUri: dto.provisioningUri,
              intervalSeconds: dto.intervalSeconds,
              otpDigits: dto.otpDigits,
            );
          }
          return dto;
        },
      );

  SingleRpcCommand<void> unsetUser2faSecretOp({required String username}) =>
      SingleRpcCommand<void>(
        titleMessage: LocalizedMessage(
          OpsPlanL10nKey.opsPlanClear2faSecretFor,
          {'p0': username},
        ),
        summaryMessage: const LocalizedMessage(
          OpsPlanL10nKey.opsPlanRemovesTheTotpSecretAssociated,
        ),
        stepTitleMessage: const LocalizedMessage(
          OpsPlanL10nKey.opsPlanUnsetUser2faSecret,
        ),
        rpcMethod: 'user.unset_2fa_secret',
        rpcParams: [username],
        isDestructive: true,
        parseResult: (_) {},
      );

  SingleRpcCommand<void> updateGlobal2faOp({
    required bool enabled,
    required int window,
    required bool sshEnabled,
  }) =>
      SingleRpcCommand<void>(
        titleMessage: enabled
            ? const LocalizedMessage(OpsPlanL10nKey.opsPlanEnableGlobalTruenasTwoFactor)
            : const LocalizedMessage(OpsPlanL10nKey.opsPlanDisableGlobalTruenasTwoFactor),
        summaryMessage: enabled
            ? const LocalizedMessage(OpsPlanL10nKey.opsPlanPasswordLoginsWillRequireA)
            : const LocalizedMessage(OpsPlanL10nKey.opsPlanPasswordLoginsWillNoLonger),
        stepTitleMessage: const LocalizedMessage(OpsPlanL10nKey.opsPlanUpdateGlobal2faPolicy),
        rpcMethod: 'auth.twofactor.update',
        rpcParams: [
          {
            'enabled': enabled,
            'window': window,
            'services': {'ssh': sshEnabled},
          },
        ],
        isDestructive: !enabled,
        parseResult: (_) {},
      );

  // ═══════════════════════════════════════════════════════════════════════════
  // 2. General System, Timezone, NTP & API Keys
  // ═══════════════════════════════════════════════════════════════════════════

  Future<SystemGeneralConfigDto> fetchSystemGeneralConfig() async {
    final raw = await rpcClient.call('system.general.config');
    return raw is Map
        ? SystemGeneralConfigDto.fromJson(Map<String, dynamic>.from(raw))
        : const SystemGeneralConfigDto();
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

  SingleRpcCommand<void> updateSystemGeneralOp({
    required Map<String, dynamic> payload,
    bool portsChanged = false,
  }) =>
      SingleRpcCommand<void>(
        titleMessage: const LocalizedMessage(
          OpsPlanL10nKey.opsPlanSaveTruenasSystemGeneralSettings,
        ),
        summaryMessage: const LocalizedMessage(
          OpsPlanL10nKey.opsPlanUpdatesSystemTimezoneHttpsRedirect,
        ),
        warningMessages: [
          if (portsChanged)
            const LocalizedMessage(OpsPlanL10nKey.opsPlanYouModifiedWebuiPortsRestarting),
        ],
        stepTitleMessage: const LocalizedMessage(
          OpsPlanL10nKey.opsPlanUpdateSystemGeneralConfig,
        ),
        rpcMethod: 'system.general.update',
        rpcParams: [payload],
        isDestructive: portsChanged,
        parseResult: (_) {},
      );

  Future<void> restartWebUi() async {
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

  SingleRpcCommand<void> saveNtpServerOp({
    int? existingId,
    required Map<String, dynamic> payload,
  }) {
    final isCreate = existingId == null;
    final addr = payload['address']?.toString() ?? '';
    return SingleRpcCommand<void>(
      titleMessage: isCreate
          ? LocalizedMessage(OpsPlanL10nKey.opsPlanAddNtpServer, {'p0': addr})
          : LocalizedMessage(OpsPlanL10nKey.opsPlanUpdateNtpServer, {'p0': addr}),
      summaryMessage: const LocalizedMessage(
        OpsPlanL10nKey.opsPlanKeepsTruenasSystemClockAccurate,
      ),
      stepTitleMessage: isCreate
          ? const LocalizedMessage(OpsPlanL10nKey.opsPlanCreateNtpServer)
          : const LocalizedMessage(OpsPlanL10nKey.opsPlanUpdateNtpServerStep),
      rpcMethod:
          isCreate ? 'system.ntpserver.create' : 'system.ntpserver.update',
      rpcParams: isCreate ? [payload] : [existingId, payload],
      parseResult: (_) {},
    );
  }

  SingleRpcCommand<void> deleteNtpServerOp({required NtpServerDto server}) =>
      SingleRpcCommand<void>(
        titleMessage: LocalizedMessage(
          OpsPlanL10nKey.opsPlanDeleteNtpServer,
          {'p0': server.address},
        ),
        summaryMessage: const LocalizedMessage(
          OpsPlanL10nKey.opsPlanRemovesThisNtpServerFrom,
        ),
        stepTitleMessage: const LocalizedMessage(
          OpsPlanL10nKey.opsPlanDeleteNtpServerStep,
        ),
        rpcMethod: 'system.ntpserver.delete',
        rpcParams: [server.id],
        isDestructive: true,
        parseResult: (_) {},
      );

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

  SingleRpcCommand<CreatedApiKeyResult> createApiKeyOp({
    required String name,
    required String username,
  }) =>
      SingleRpcCommand<CreatedApiKeyResult>(
        titleMessage: LocalizedMessage(
          OpsPlanL10nKey.opsPlanCreateApiKey,
          {'p0': name.trim()},
        ),
        summaryMessage: LocalizedMessage(
          OpsPlanL10nKey.opsPlanIssuesANewTruenasApi,
          {'p0': username},
        ),
        stepTitleMessage: const LocalizedMessage(
          OpsPlanL10nKey.opsPlanIssueTruenasApiKey,
        ),
        rpcMethod: 'api_key.create',
        rpcParams: [
          {'name': name.trim(), 'username': username},
        ],
        parseResult: (raw) {
          if (raw is Map) {
            return CreatedApiKeyResult(
              id: (raw['id'] as num?)?.toInt() ?? 0,
              name: raw['name']?.toString() ?? name.trim(),
              keySecret: raw['key']?.toString() ?? '',
            );
          }
          throw const TrueNasConnectionException(
            'Unexpected response from api_key.create',
          );
        },
      );

  SingleRpcCommand<void> deleteApiKeyOp({required ApiKeyDto key}) =>
      SingleRpcCommand<void>(
        titleMessage: LocalizedMessage(
          OpsPlanL10nKey.opsPlanRevokeApiKey,
          {'p0': key.name},
        ),
        summaryMessage: const LocalizedMessage(
          OpsPlanL10nKey.opsPlanImmediatelyRevokesAccessForAny,
        ),
        stepTitleMessage: const LocalizedMessage(
          OpsPlanL10nKey.opsPlanRevokeDeleteApiKey,
        ),
        rpcMethod: 'api_key.delete',
        rpcParams: [key.id],
        isDestructive: true,
        parseResult: (_) {},
      );

  // ═══════════════════════════════════════════════════════════════════════════
  // 3. TLS Certificates & ACME DNS Authenticators
  // ═══════════════════════════════════════════════════════════════════════════

  Future<List<TlsCertificateDto>> fetchCertificates() async {
    final raw = await rpcClient.call('certificate.query', const [
      <dynamic>[],
      {'select': kSafeCertificateSelectFields},
    ]);
    if (raw is! List) return const [];
    return raw
        .whereType<Map>()
        .map((m) => TlsCertificateDto.fromJson(Map<String, dynamic>.from(m)))
        .toList(growable: false);
  }

  Future<Map<String, String>> fetchUiCertificateChoices() async {
    final raw = await rpcClient.call('system.general.ui_certificate_choices');
    return raw is Map
        ? raw.map((k, v) => MapEntry(k.toString(), v.toString()))
        : const {};
  }

  Future<Map<String, String>> fetchAcmeServerChoices() async {
    final raw = await rpcClient.call('certificate.acme_server_choices');
    return raw is Map
        ? raw.map((k, v) => MapEntry(k.toString(), v.toString()))
        : const {};
  }

  Future<List<AcmeDnsAuthenticatorDto>> fetchAcmeAuthenticators() async {
    final raw = await rpcClient.call('acme.dns.authenticator.query');
    if (raw is! List) return const [];
    return raw
        .whereType<Map>()
        .map((m) => AcmeDnsAuthenticatorDto.fromJson(Map<String, dynamic>.from(m)))
        .toList(growable: false);
  }

  OrchestratedOperation<void> createSelfSignedCertificateOp({
    required String name,
    required String commonName,
    required List<String> sanList,
    int lifetimeDays = 825,
    bool setAsActiveWebUiCert = false,
  }) {
    final previewPayload = <String, dynamic>{
      'name': name.trim(),
      'create_type': 'CERTIFICATE_CREATE_IMPORTED',
      'certificate':
          '<Locally generated ECDSA P-256 X.509 v3 PEM, CN=${commonName.trim()}, SAN=${sanList.join(",")}, ${lifetimeDays}d>',
      'privatekey': '••••••',
    };
    return OrchestratedOperation<void>(
      preFlightMethods: [
        'certificate.create',
        if (setAsActiveWebUiCert) 'system.general.update',
      ],
      plan: ExecutionPlan(
        titleMessage: LocalizedMessage(
          OpsPlanL10nKey.opsPlanGenerateImportSelfSignedTls,
          {'p0': name},
        ),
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
            plainTitleMessage: LocalizedMessage(
              OpsPlanL10nKey.opsPlanImportSelfSignedCert,
              {'p0': name},
            ),
            rpcMethod: 'certificate.create',
            rpcParamsPreview: [previewPayload],
          ),
          if (setAsActiveWebUiCert)
            const ExecutionStep(
              plainTitleMessage: LocalizedMessage(
                OpsPlanL10nKey.opsPlanActivateForTruenasWebui,
              ),
              rpcMethod: 'system.general.update',
              rpcParamsPreview: [
                {'ui_certificate': '<new_cert_id>'},
              ],
            ),
        ],
      ),
      run: (rpc, jobRunner) async {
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
        final created = await jobRunner.awaitShortJob(
          'certificate.create',
          [payload],
          const Duration(seconds: 90),
        );
        if (setAsActiveWebUiCert && created is Map && created['id'] is num) {
          await rpc.call('system.general.update', [
            {'ui_certificate': (created['id'] as num).toInt()},
          ]);
        }
      },
    );
  }

  SingleRpcCommand<void> switchWebUiCertificateOp({
    required TlsCertificateDto cert,
  }) =>
      SingleRpcCommand<void>(
        titleMessage: LocalizedMessage(
          OpsPlanL10nKey.opsPlanSwitchWebuiCertificateTo,
          {'p0': cert.name},
        ),
        summaryMessage: LocalizedMessage(
          OpsPlanL10nKey.opsPlanSetsAsTheActiveTruenas,
          {'p0': cert.name},
        ),
        stepTitleMessage: const LocalizedMessage(
          OpsPlanL10nKey.opsPlanUpdateActiveWebuiCertificate,
        ),
        rpcMethod: 'system.general.update',
        rpcParams: [
          {'ui_certificate': cert.id},
        ],
        parseResult: (_) {},
      );

  OrchestratedOperation<void> deleteCertificateOp({
    required TlsCertificateDto cert,
    int? activeUiCertificateId,
  }) =>
      OrchestratedOperation<void>(
        preFlightMethods: const ['certificate.delete'],
        plan: ExecutionPlan(
          titleMessage: LocalizedMessage(
            OpsPlanL10nKey.opsPlanDeleteUnusedTlsCertificate,
            {'p0': cert.name},
          ),
          summaryMessage: LocalizedMessage(
            OpsPlanL10nKey.opsPlanPermanentlyDeletesUnusedCertificate,
            {'p0': cert.name},
          ),
          steps: [
            ExecutionStep(
              plainTitleMessage: LocalizedMessage(
                OpsPlanL10nKey.opsPlanDeleteCertificate,
                {'p0': '${cert.id}'},
              ),
              rpcMethod: 'certificate.delete',
              rpcParamsPreview: [cert.id],
              isDestructive: true,
            ),
          ],
        ),
        run: (_, jobRunner) async {
          if (activeUiCertificateId != null && cert.id == activeUiCertificateId) {
            throw StateError(
              'Refusing to delete active WebUI TLS certificate #${cert.id}.',
            );
          }
          await jobRunner.awaitShortJob(
            'certificate.delete',
            [cert.id],
            const Duration(seconds: 90),
          );
        },
      );

  SingleRpcCommand<void> saveAcmeAuthenticatorOp({
    int? existingId,
    required Map<String, dynamic> payload,
  }) {
    final normalized = normalizeAcmeAuthenticatorPayload(payload);
    final isEdit = existingId != null;
    final name = normalized['name']?.toString() ?? 'ACME DNS';
    return SingleRpcCommand<void>(
      titleMessage: isEdit
          ? LocalizedMessage(OpsPlanL10nKey.opsPlanUpdateAcmeAuthenticator, {'p0': name})
          : LocalizedMessage(OpsPlanL10nKey.opsPlanAddAcmeAuthenticator, {'p0': name}),
      summaryMessage: const LocalizedMessage(
        OpsPlanL10nKey.opsPlanConfiguresDns01AuthenticatorFor,
      ),
      stepTitleMessage: isEdit
          ? LocalizedMessage(OpsPlanL10nKey.opsPlanUpdateAuthenticator, {'p0': '$existingId'})
          : LocalizedMessage(OpsPlanL10nKey.opsPlanCreateAuthenticator, {'p0': name}),
      rpcMethod: isEdit
          ? 'acme.dns.authenticator.update'
          : 'acme.dns.authenticator.create',
      rpcParams: isEdit ? [existingId, normalized] : [normalized],
      redactPreview: true,
      parseResult: (_) {},
    );
  }

  SingleRpcCommand<void> deleteAcmeAuthenticatorOp({
    required AcmeDnsAuthenticatorDto auth,
  }) =>
      SingleRpcCommand<void>(
        titleMessage: LocalizedMessage(
          OpsPlanL10nKey.opsPlanDeleteAcmeAuthenticator,
          {'p0': auth.name},
        ),
        summaryMessage: LocalizedMessage(
          OpsPlanL10nKey.opsPlanRemovesDns01Authenticator,
          {'p0': auth.name},
        ),
        stepTitleMessage: LocalizedMessage(
          OpsPlanL10nKey.opsPlanDeleteAuthenticator,
          {'p0': '${auth.id}'},
        ),
        rpcMethod: 'acme.dns.authenticator.delete',
        rpcParams: [auth.id],
        isDestructive: true,
        parseResult: (_) {},
      );
}
