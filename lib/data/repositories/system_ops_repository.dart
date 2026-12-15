import 'package:pooldeck/data/models/system_ops_dtos.dart';
import 'package:pooldeck/domain/models/localized_message.dart';
import 'package:pooldeck/data/models/truenas_dtos.dart';
import 'package:pooldeck/data/repositories/nas_repository.dart';
import 'package:pooldeck/data/services/transport/json_rpc_models.dart';
import 'package:pooldeck/data/services/transport/truenas_job_runner.dart';
import 'package:pooldeck/data/services/transport/truenas_rpc_client.dart';
import 'package:pooldeck/domain/models/execution_plan.dart';
import 'package:pooldeck/domain/security/totp_verifier.dart';
import 'package:pooldeck/domain/security/x509_self_signed_generator.dart';

part 'system_ops_repository_storage_and_services.dart';
part 'system_ops_repository_security_and_tls.dart';

/// Modular repository for Daily Operations:
/// - Notifications (Mail SMTP + Alert Services + Alert Classes)
/// - Storage Maintenance (Scrub CRUD + Pool Auto-TRIM + Disk Power + Dataset Edit & Unlock)
/// - System Services (Start/Stop/Restart/Autostart + UPS/SSH/SMB/NFS/FTP configs)
/// - Account Security & General System (2FA TOTP + General/HTTPS/Timezone + NTP + API Keys)
///
/// Shares the active [TrueNasRpcClient] & Read-Only session guard owned by
/// [NasRepository], while keeping Dashboard startup overhead at zero.
abstract class _SystemOpsRepositoryBase {
  _SystemOpsRepositoryBase({
    required this.rpcClient,
    required this.nasRepository,
  });

  final TrueNasRpcClient rpcClient;
  final NasRepository nasRepository;

  bool get isReadOnlySession => nasRepository.isReadOnlySession;
  bool get isConnected => nasRepository.isConnected;
  String? get currentUsername => nasRepository.currentUser?.username;
  String? get activeSessionApiKey => nasRepository.activeSessionApiKey;

  void _requireWritable(String action) {
    if (isReadOnlySession) {
      throw ReadOnlySessionException(action);
    }
  }





  TrueNasJobRunner get _jobRunner => TrueNasJobRunner(rpcClient);

  Future<dynamic> _callPossiblyAsyncJob(
    String method,
    List<dynamic> params, {
    Duration timeout = const Duration(seconds: 90),
  }) =>
      _jobRunner.awaitShortJob(method, params, timeout);

  // ═══════════════════════════════════════════════════════════════════════════
  // 1. Notifications & Alerts (mail.*, alertservice.*, alertclasses.*)
  // ═══════════════════════════════════════════════════════════════════════════

  Future<MailConfigDto> fetchMailConfig() async {
    final raw = await rpcClient.call('mail.config');
    if (raw is Map) {
      return MailConfigDto.fromJson(Map<String, dynamic>.from(raw));
    }
    return const MailConfigDto();
  }

  ExecutionPlan planUpdateMailConfig({
    required Map<String, dynamic> mailPayload,
    int? adminUserId,
    String? adminUsername,
    String? adminEmail,
    bool createDefaultEmailAlertService = false,
    required bool isZh,
  }) {
    final steps = <ExecutionStep>[
      ExecutionStep(
        plainTitle: 'Save system outbound email (SMTP) settings',
          plainTitleMessage: const LocalizedMessage(OpsPlanL10nKey.opsPlanSaveSystemOutboundEmailSmtp),
        rpcMethod: 'mail.update',
        rpcParamsPreview: [SystemOpsRepository.redactSensitivePreview(mailPayload)],
      ),
      if (adminUserId != null &&
          adminEmail != null &&
          adminEmail.trim().isNotEmpty)
        ExecutionStep(
          plainTitle: 'Bind alert recipient email for admin "${adminUsername ?? '#$adminUserId'}"',
          plainTitleMessage: LocalizedMessage(OpsPlanL10nKey.opsPlanBindAlertRecipientEmailFor, {'p0': (adminUsername ?? '#$adminUserId').toString()}),
          rpcMethod: 'user.update',
          rpcParamsPreview: [
            adminUserId,
            {'email': adminEmail.trim()},
          ],
        ),
      if (createDefaultEmailAlertService)
        ExecutionStep(
          plainTitle: 'Create & enable Email alert notification service',
          plainTitleMessage: const LocalizedMessage(OpsPlanL10nKey.opsPlanCreateEnableEmailAlertNotification),
          rpcMethod: 'alertservice.create',
          rpcParamsPreview: [
            {
              'name': 'PoolDeck Email Alerts',
              'level': 'WARNING',
              'enabled': true,
              'attributes': {
                'type': 'Mail',
                if (adminEmail != null && adminEmail.trim().isNotEmpty)
                  'email': adminEmail.trim(),
              },
            },
          ],
        ),
    ];

    return ExecutionPlan(
      title: 'Save Email & Alert Notification Setup',
          titleMessage: const LocalizedMessage(OpsPlanL10nKey.opsPlanSaveEmailAlertNotificationSetup),
      summary: 'Updates TrueNAS outbound SMTP settings so disk and pool alerts reach your inbox.',
          summaryMessage: const LocalizedMessage(OpsPlanL10nKey.opsPlanUpdatesTruenasOutboundSmtpSettings),
      steps: steps,
    );
  }

  Future<void> executeUpdateMailConfig({
    required Map<String, dynamic> mailPayload,
    int? adminUserId,
    String? adminEmail,
    bool createDefaultEmailAlertService = false,
  }) async {
    _requireWritable('mail.update');
    await rpcClient.call('mail.update', [mailPayload]);
    if (adminUserId != null &&
        adminEmail != null &&
        adminEmail.trim().isNotEmpty) {
      await rpcClient.call('user.update', [
        adminUserId,
        {'email': adminEmail.trim()},
      ]);
    }
    if (createDefaultEmailAlertService) {
      await rpcClient.call('alertservice.create', [
        {
          'name': 'PoolDeck Email Alerts',
          'level': 'WARNING',
          'enabled': true,
          'attributes': <String, dynamic>{
            'type': 'Mail',
            if (adminEmail != null && adminEmail.trim().isNotEmpty)
              'email': adminEmail.trim(),
          },
        },
      ]);
    }
  }

  ExecutionPlan planSendTestMail({
    required String toEmail,
    bool isZh = false,
    String? subject,
    String? bodyText,
  }) {
    final msg = <String, dynamic>{
      'subject': subject ?? 'PoolDeck TrueNAS Test Email',
      'text': bodyText ??
          'This is a test email from TrueNAS confirming your outbound mail setup works.',
      if (toEmail.trim().isNotEmpty) 'to': [toEmail.trim()],
    };
    return ExecutionPlan(
      title: 'Send Test Email',
          titleMessage: const LocalizedMessage(OpsPlanL10nKey.opsPlanSendTestEmail),
      summary: 'Sends a test email using the saved TrueNAS SMTP configuration.',
          summaryMessage: const LocalizedMessage(OpsPlanL10nKey.opsPlanSendsATestEmailUsing),
      steps: [
        ExecutionStep(
          plainTitle: 'Send test message via mail.send',
          plainTitleMessage: const LocalizedMessage(OpsPlanL10nKey.opsPlanSendTestMessageViaMail),
          rpcMethod: 'mail.send',
          rpcParamsPreview: [msg],
        ),
      ],
    );
  }

  Future<void> executeSendTestMail({
    required String toEmail,
    bool isZh = false,
    String? subject,
    String? bodyText,
  }) async {
    _requireWritable('mail.send');
    final msg = <String, dynamic>{
      'subject': subject ?? 'PoolDeck TrueNAS Test Email',
      'text': bodyText ??
          'This is a test email from TrueNAS confirming your outbound mail setup works.',
      if (toEmail.trim().isNotEmpty) 'to': [toEmail.trim()],
    };
    await _callPossiblyAsyncJob('mail.send', [msg]);
  }

  Future<List<AlertServiceDto>> fetchAlertServices() async {
    final raw = await rpcClient.call('alertservice.query');
    if (raw is! List) return const [];
    return raw
        .whereType<Map>()
        .map((m) => AlertServiceDto.fromJson(Map<String, dynamic>.from(m)))
        .toList(growable: false);
  }

  ExecutionPlan planSaveAlertService({
    int? existingId,
    required Map<String, dynamic> payload,
    required bool isZh,
  }) {
    final normalized = SystemOpsRepository.normalizeAlertServicePayload(payload);
    final isCreate = existingId == null;
    final name = normalized['name']?.toString() ?? 'Alert Service';
    final channelType =
        (normalized['attributes'] as Map?)?['type']?.toString() ?? 'Mail';
    return ExecutionPlan(
      title: (isCreate ? 'Create Alert Service "$name"' : 'Update Alert Service "$name"'),
          titleMessage: (isCreate ? LocalizedMessage(OpsPlanL10nKey.opsPlanCreateAlertService, {'p0': (name).toString()}) : LocalizedMessage(OpsPlanL10nKey.opsPlanUpdateAlertService, {'p0': (name).toString()})),
      summary: 'Configures external TrueNAS alert channel ($channelType, min level ${normalized['level']}).',
          summaryMessage: LocalizedMessage(OpsPlanL10nKey.opsPlanConfiguresExternalTruenasAlertChannel, {'p0': (channelType).toString(), 'p1': (normalized['level']).toString()}),
      steps: [
        ExecutionStep(
          plainTitle: (isCreate ? 'Create alert service' : 'Update alert service'),
          plainTitleMessage: (isCreate ? const LocalizedMessage(OpsPlanL10nKey.opsPlanCreateAlertService4a2f) : const LocalizedMessage(OpsPlanL10nKey.opsPlanUpdateAlertServicef5a7)),
          rpcMethod: isCreate ? 'alertservice.create' : 'alertservice.update',
          rpcParamsPreview: isCreate
              ? [SystemOpsRepository.redactSensitivePreview(normalized)]
              : [existingId, SystemOpsRepository.redactSensitivePreview(normalized)],
        ),
      ],
    );
  }

  Future<void> executeSaveAlertService({
    int? existingId,
    required Map<String, dynamic> payload,
  }) async {
    final normalized = SystemOpsRepository.normalizeAlertServicePayload(payload);
    if (existingId == null) {
      _requireWritable('alertservice.create');
      await rpcClient.call('alertservice.create', [normalized]);
    } else {
      _requireWritable('alertservice.update');
      await rpcClient.call('alertservice.update', [existingId, normalized]);
    }
  }

  ExecutionPlan planDeleteAlertService({
    required AlertServiceDto service,
    required bool isZh,
  }) {
    return ExecutionPlan(
      title: 'Delete Alert Service "${service.name}"',
          titleMessage: LocalizedMessage(OpsPlanL10nKey.opsPlanDeleteAlertService, {'p0': (service.name).toString()}),
      summary: 'TrueNAS will stop sending alert notifications to this channel.',
          summaryMessage: const LocalizedMessage(OpsPlanL10nKey.opsPlanTruenasWillStopSendingAlert),
      steps: [
        ExecutionStep(
          plainTitle: 'Delete alert service',
          plainTitleMessage: const LocalizedMessage(OpsPlanL10nKey.opsPlanDeleteAlertService1d61),
          rpcMethod: 'alertservice.delete',
          rpcParamsPreview: [service.id],
          isDestructive: true,
        ),
      ],
    );
  }

  Future<void> executeDeleteAlertService(int id) async {
    _requireWritable('alertservice.delete');
    await rpcClient.call('alertservice.delete', [id]);
  }

  ExecutionPlan planTestAlertService({
    required Map<String, dynamic> payload,
    required bool isZh,
  }) {
    final normalized = SystemOpsRepository.normalizeAlertServicePayload(payload);
    final channelType =
        (normalized['attributes'] as Map?)?['type']?.toString() ?? 'Mail';
    return ExecutionPlan(
      title: 'Test Alert Service "${normalized['name'] ?? channelType}"',
          titleMessage: LocalizedMessage(OpsPlanL10nKey.opsPlanTestAlertService, {'p0': (normalized['name'] ?? channelType).toString()}),
      summary: 'Sends a test alert to verify delivery through this channel.',
          summaryMessage: const LocalizedMessage(OpsPlanL10nKey.opsPlanSendsATestAlertTo),
      steps: [
        ExecutionStep(
          plainTitle: 'Trigger alertservice.test',
          plainTitleMessage: const LocalizedMessage(OpsPlanL10nKey.opsPlanTriggerAlertserviceTest),
          rpcMethod: 'alertservice.test',
          rpcParamsPreview: [SystemOpsRepository.redactSensitivePreview(normalized)],
        ),
      ],
    );
  }

  Future<bool> executeTestAlertService(Map<String, dynamic> payload) async {
    _requireWritable('alertservice.test');
    final normalized = SystemOpsRepository.normalizeAlertServicePayload(payload);
    final res = await rpcClient.call('alertservice.test', [normalized]);
    return res != false;
  }

  Future<AlertClassConfigDto> fetchAlertClasses() async {
    final raw = await rpcClient.call('alertclasses.config');
    if (raw is Map) {
      return AlertClassConfigDto.fromJson(Map<String, dynamic>.from(raw));
    }
    return const AlertClassConfigDto();
  }

  ExecutionPlan planUpdateAlertClasses({
    required Map<String, Map<String, dynamic>> classesPayload,
    required bool isZh,
  }) {
    return ExecutionPlan(
      title: 'Update Alert Class Policies',
          titleMessage: const LocalizedMessage(OpsPlanL10nKey.opsPlanUpdateAlertClassPolicies),
      summary: 'Saves custom alert level & frequency rules (${classesPayload.length} rule(s)).',
          summaryMessage: LocalizedMessage(OpsPlanL10nKey.opsPlanSavesCustomAlertLevelFrequency, {'p0': (classesPayload.length).toString()}),
      steps: [
        ExecutionStep(
          plainTitle: 'Save alertclasses.update',
          plainTitleMessage: const LocalizedMessage(OpsPlanL10nKey.opsPlanSaveAlertclassesUpdate),
          rpcMethod: 'alertclasses.update',
          rpcParamsPreview: [
            {'classes': classesPayload},
          ],
        ),
      ],
    );
  }

  Future<void> executeUpdateAlertClasses(
    Map<String, Map<String, dynamic>> classesPayload,
  ) async {
    _requireWritable('alertclasses.update');
    await rpcClient.call('alertclasses.update', [
      {'classes': classesPayload},
    ]);
  }


}

class SystemOpsRepository extends _SystemOpsRepositoryBase
    with
        _SystemOpsRepositoryStorageAndServices,
        _SystemOpsRepositorySecurityAndTls {
  SystemOpsRepository({
    required super.rpcClient,
    required super.nasRepository,
  });

  /// Recursively redacts secret keys in Dry-Run preview payloads so passwords,
  /// bot tokens, passphrases, and hex keys never leak in preview dialogs or logs.
  static dynamic redactSensitivePreview(dynamic value) {
    if (value is Map) {
      final out = <String, dynamic>{};
      for (final entry in value.entries) {
        final k = entry.key.toString();
        final lower = k.toLowerCase();
        final isSensitive = lower == 'pass' ||
            lower == 'password' ||
            lower == 'passphrase' ||
            lower == 'pass_phrase' ||
            lower == 'monpwd' ||
            lower == 'bot_token' ||
            lower == 'api_key' ||
            lower == 'api_token' ||
            lower == 'cloudflare_api_token' ||
            lower == 'secret' ||
            lower == 'secret_key' ||
            lower == 'secret_access_key' ||
            lower == 'aws_secret_access_key' ||
            lower == 'application_key' ||
            lower == 'application_secret' ||
            lower == 'consumer_key' ||
            lower == 'encryption_password' ||
            lower == 'encryption_salt' ||
            lower == 'private_key' ||
            lower == 'privatekey' ||
            lower == 'service_account_credentials' ||
            lower == 'digitalocean_token' ||
            lower == 'key' ||
            lower == 'token' ||
            lower == 'routing_key' ||
            lower == 'service_key';
        if (isSensitive && entry.value != null && entry.value.toString().isNotEmpty) {
          out[k] = '••••••';
        } else {
          out[k] = redactSensitivePreview(entry.value);
        }
      }
      return out;
    }
    if (value is List) {
      return value.map(redactSensitivePreview).toList(growable: false);
    }
    return value;
  }

  /// Normalizes an `alertservice.*` payload to TrueNAS 25.10's strict Pydantic
  /// discriminated-union schema (`attributes['type']`, no top-level `'type'`).
  static Map<String, dynamic> normalizeAlertServicePayload(
    Map<String, dynamic> raw,
  ) {
    final out = Map<String, dynamic>.from(raw);
    final topType = out.remove('type')?.toString().trim();
    final attrs = out['attributes'] is Map
        ? Map<String, dynamic>.from(out['attributes'] as Map)
        : <String, dynamic>{};
    if ((attrs['type']?.toString().trim().isEmpty ?? true) &&
        topType != null &&
        topType.isNotEmpty) {
      attrs['type'] = topType;
    }
    attrs.putIfAbsent('type', () => 'Mail');
    out['attributes'] = attrs;
    return out;
  }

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

  /// Normalizes an `ssh.update` payload to TrueNAS 25.10's strict schema by
  /// stripping the removed `rootlogin` field (`additionalProperties: false`).
  static Map<String, dynamic> normalizeSshUpdatePayload(
    Map<String, dynamic> raw,
  ) {
    final out = Map<String, dynamic>.from(raw);
    out.remove('rootlogin');
    return out;
  }

  // ═══════════════════════════════════════════════════════════════════════════
  // 5. TLS Certificates & ACME DNS Authenticators (`certificate.*`, `acme.*`)
  // ═══════════════════════════════════════════════════════════════════════════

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
}
