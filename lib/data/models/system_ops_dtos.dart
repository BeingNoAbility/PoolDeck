/// Strongly-typed DTOs & update specifications for Daily
/// Maintenance, Notifications, Services, Storage Tuning, 2FA & General System Ops.
library;

import 'package:pooldeck/domain/models/localized_message.dart';

part 'system_ops_dtos_system_and_tls.dart';

/// Common SMTP presets for plain-language email setup.
class MailProviderPreset {
  const MailProviderPreset({
    required this.id,
    required this.labelEn,
    required this.labelMessage,
    required this.server,
    required this.port,
    required this.security,
    required this.hintEn,
    required this.hintMessage,
  });

  final String id;
  final String labelEn;
  final LocalizedMessage labelMessage;
  final String server;
  final int port;
  final String security; // PLAIN, SSL, TLS
  final String hintEn;
  final LocalizedMessage hintMessage;

  static const List<MailProviderPreset> presets = [
    MailProviderPreset(
      id: 'qq',
      labelEn: 'QQ Mail',
      labelMessage: LocalizedMessage(DomainModelL10nKey.mailPresetQqLabel),
      server: 'smtp.qq.com',
      port: 465,
      security: 'SSL',
      hintEn: 'Use your QQ Mail SMTP authorization code (not your QQ password).',
      hintMessage: LocalizedMessage(DomainModelL10nKey.mailPresetQqHint),
    ),
    MailProviderPreset(
      id: '163',
      labelEn: 'NetEase 163 Mail',
      labelMessage: LocalizedMessage(DomainModelL10nKey.mailPreset163Label),
      server: 'smtp.163.com',
      port: 465,
      security: 'SSL',
      hintEn: 'Use your 163 Mail client authorization code.',
      hintMessage: LocalizedMessage(DomainModelL10nKey.mailPreset163Hint),
    ),
    MailProviderPreset(
      id: 'gmail',
      labelEn: 'Gmail (App Password)',
      labelMessage: LocalizedMessage(DomainModelL10nKey.mailPresetGmailLabel),
      server: 'smtp.gmail.com',
      port: 587,
      security: 'TLS',
      hintEn: 'Requires a Google 2FA App Password (16 characters).',
      hintMessage: LocalizedMessage(DomainModelL10nKey.mailPresetGmailHint),
    ),
    MailProviderPreset(
      id: 'outlook',
      labelEn: 'Outlook / Microsoft 365',
      labelMessage: LocalizedMessage(DomainModelL10nKey.mailPresetOutlookLabel),
      server: 'smtp.office365.com',
      port: 587,
      security: 'TLS',
      hintEn: 'STARTTLS on port 587 with SMTP AUTH enabled.',
      hintMessage: LocalizedMessage(DomainModelL10nKey.mailPresetOutlookHint),
    ),
    MailProviderPreset(
      id: 'custom',
      labelEn: 'Custom SMTP',
      labelMessage: LocalizedMessage(DomainModelL10nKey.mailPresetCustomLabel),
      server: '',
      port: 587,
      security: 'TLS',
      hintEn: 'Enter your mail server hostname, port, and security mode.',
      hintMessage: LocalizedMessage(DomainModelL10nKey.mailPresetCustomHint),
    ),
  ];
}

/// TrueNAS system email configuration (`mail.config`).
class MailConfigDto {
  const MailConfigDto({
    this.fromEmail = '',
    this.fromName = 'TrueNAS',
    this.outgoingServer = '',
    this.port = 587,
    this.security = 'TLS',
    this.smtp = true,
    this.user = '',
    this.hasPassword = false,
    this.oauthConfigured = false,
  });

  final String fromEmail;
  final String fromName;
  final String outgoingServer;
  final int port;
  final String security; // PLAIN, SSL, TLS
  final bool smtp;
  final String user;
  final bool hasPassword;
  final bool oauthConfigured;

  bool get isConfigured =>
      (outgoingServer.trim().isNotEmpty && fromEmail.trim().isNotEmpty) ||
      oauthConfigured;

  factory MailConfigDto.fromJson(Map<String, dynamic> json) {
    final pass = json['pass']?.toString() ?? '';
    final oauth = json['oauth'];
    final hasOauth = (oauth is Map && oauth.isNotEmpty) ||
        (oauth is String && oauth.trim().isNotEmpty && oauth != '********');
    return MailConfigDto(
      fromEmail: json['fromemail']?.toString() ?? '',
      fromName: json['fromname']?.toString() ?? 'TrueNAS',
      outgoingServer: json['outgoingserver']?.toString() ?? '',
      port: (json['port'] is num) ? (json['port'] as num).toInt() : 587,
      security: (json['security']?.toString() ?? 'TLS').toUpperCase(),
      smtp: json['smtp'] is bool ? json['smtp'] as bool : true,
      user: json['user']?.toString() ?? '',
      hasPassword: pass.isNotEmpty,
      oauthConfigured: hasOauth,
    );
  }
}

/// TrueNAS alert notification service (`alertservice.query`).
class AlertServiceDto {
  const AlertServiceDto({
    required this.id,
    required this.name,
    required this.type,
    required this.level,
    required this.enabled,
    this.attributes = const {},
  });

  final int id;
  final String name;
  final String type; // Mail, Telegram, Slack, Mattermost, OpsGenie, PagerDuty, ...
  final String level; // INFO, NOTICE, WARNING, ERROR, CRITICAL, ALERT, EMERGENCY
  final bool enabled;
  final Map<String, dynamic> attributes;

  factory AlertServiceDto.fromJson(Map<String, dynamic> json) {
    final attrsMap = json['attributes'] is Map
        ? Map<String, dynamic>.from(json['attributes'] as Map)
        : const <String, dynamic>{};
    // TrueNAS 25.10 places the discriminated-union channel type inside
    // `attributes['type']`; also supports top-level `type` when present.
    final resolvedType = attrsMap['type']?.toString().trim().isNotEmpty == true
        ? attrsMap['type'].toString().trim()
        : (json['type']?.toString().trim().isNotEmpty == true
            ? json['type'].toString().trim()
            : 'Mail');
    return AlertServiceDto(
      id: (json['id'] is num) ? (json['id'] as num).toInt() : 0,
      name: json['name']?.toString() ?? '',
      type: resolvedType,
      level: (json['level']?.toString() ?? 'WARNING').toUpperCase(),
      enabled: json['enabled'] is bool ? json['enabled'] as bool : true,
      attributes: attrsMap,
    );
  }
}

/// Custom alert class level / frequency override (`alertclasses.config`).
class AlertClassRuleDto {
  const AlertClassRuleDto({
    required this.className,
    this.level,
    this.policy,
  });

  final String className;
  final String? level; // INFO, NOTICE, WARNING, ERROR, CRITICAL, ...
  final String? policy; // IMMEDIATELY, HOURLY, DAILY, NEVER

  Map<String, dynamic> toJson() => <String, dynamic>{
        if (level != null && level!.isNotEmpty) 'level': level,
        if (policy != null && policy!.isNotEmpty) 'policy': policy,
      };
}

class AlertClassConfigDto {
  const AlertClassConfigDto({
    this.rules = const {},
  });

  final Map<String, AlertClassRuleDto> rules;

  factory AlertClassConfigDto.fromJson(Map<String, dynamic> json) {
    final raw = json['classes'];
    final map = <String, AlertClassRuleDto>{};
    if (raw is Map) {
      for (final entry in raw.entries) {
        final key = entry.key.toString();
        if (entry.value is Map) {
          final v = entry.value as Map;
          map[key] = AlertClassRuleDto(
            className: key,
            level: v['level']?.toString().toUpperCase(),
            policy: v['policy']?.toString().toUpperCase(),
          );
        }
      }
    }
    return AlertClassConfigDto(rules: map);
  }
}

/// Detailed SSH daemon configuration (`ssh.config`).
class SshConfigDto {
  const SshConfigDto({
    this.tcpPort = 22,
    this.passwordAuth = false,
    this.rootLogin = false,
    this.allowTcpForwarding = false,
    this.sftpLogLevel = 'ERROR',
    this.bindIface = const [],
  });

  final int tcpPort;
  final bool passwordAuth;
  final bool rootLogin;
  final bool allowTcpForwarding;
  final String sftpLogLevel;
  final List<String> bindIface;

  factory SshConfigDto.fromJson(Map<String, dynamic> json) {
    final rawBind = json['bindiface'];
    return SshConfigDto(
      tcpPort: (json['tcpport'] as num?)?.toInt() ?? 22,
      passwordAuth: json['passwordauth'] as bool? ?? false,
      rootLogin: json['rootlogin'] as bool? ?? false,
      allowTcpForwarding: json['tcpfwd'] as bool? ?? false,
      sftpLogLevel: json['sftp_log_level']?.toString() ?? 'ERROR',
      bindIface: rawBind is List
          ? rawBind.map((e) => e.toString()).toList(growable: false)
          : const [],
    );
  }
}

/// Global SMB service configuration (`smb.config`).
class SmbGlobalConfigDto {
  const SmbGlobalConfigDto({
    this.netbiosName = 'truenas',
    this.workgroup = 'WORKGROUP',
    this.description = 'TrueNAS Server',
    this.enableSmb1 = false,
    this.minimumProtocol = 'SMB2',
    this.usesMinimumProtocol = false,
    this.appleExtensions = true,
    this.multichannel = false,
    this.localMaster = true,
  });

  final String netbiosName;
  final String workgroup;
  final String description;
  final bool enableSmb1;

  /// TrueNAS 27.0+ `minimum_protocol` (`SMB1` | `SMB2` | `SMB3`), derived
  /// seamlessly from `enable_smb1` on TrueNAS 25.x.
  final String minimumProtocol;
  final bool usesMinimumProtocol;
  final bool appleExtensions;
  final bool multichannel;
  final bool localMaster;

  factory SmbGlobalConfigDto.fromJson(Map<String, dynamic> json) {
    final rawMinProto = json['minimum_protocol']?.toString().trim().toUpperCase();
    final hasMinProto = rawMinProto != null &&
        const {'SMB1', 'SMB2', 'SMB3'}.contains(rawMinProto);
    final enableSmb1 = hasMinProto
        ? rawMinProto == 'SMB1'
        : (json['enable_smb1'] as bool? ?? false);
    final resolvedMinProto = hasMinProto
        ? rawMinProto
        : (enableSmb1 ? 'SMB1' : 'SMB2');
    return SmbGlobalConfigDto(
      netbiosName: json['netbiosname']?.toString() ?? 'truenas',
      workgroup: json['workgroup']?.toString() ?? 'WORKGROUP',
      description: json['description']?.toString() ?? '',
      enableSmb1: enableSmb1,
      minimumProtocol: resolvedMinProto,
      usesMinimumProtocol: hasMinProto,
      appleExtensions: json['aapl_extensions'] as bool? ?? true,
      multichannel: json['multichannel'] as bool? ?? false,
      localMaster: json['localmaster'] as bool? ?? true,
    );
  }
}

/// Global NFS service configuration (`nfs.config`).
class NfsGlobalConfigDto {
  const NfsGlobalConfigDto({
    this.protocols = const ['NFSV3', 'NFSV4'],
    this.allowNonRoot = false,
    this.v4Krb = false,
    this.mountdPort,
    this.bindIp = const [],
  });

  final List<String> protocols;
  final bool allowNonRoot;
  final bool v4Krb;
  final int? mountdPort;
  final List<String> bindIp;

  bool get nfsV4Enabled =>
      protocols.any((p) => p.toUpperCase().contains('4'));

  factory NfsGlobalConfigDto.fromJson(Map<String, dynamic> json) {
    final rawProtos = json['protocols'];
    final rawBind = json['bindip'];
    return NfsGlobalConfigDto(
      protocols: rawProtos is List
          ? rawProtos.map((e) => e.toString().toUpperCase()).toList()
          : const ['NFSV3', 'NFSV4'],
      allowNonRoot: json['allow_nonroot'] as bool? ?? false,
      v4Krb: json['v4_krb'] as bool? ?? false,
      mountdPort: (json['mountd_port'] as num?)?.toInt(),
      bindIp: rawBind is List
          ? rawBind.map((e) => e.toString()).toList(growable: false)
          : const [],
    );
  }
}

/// Global FTP service configuration (`ftp.config`).
class FtpGlobalConfigDto {
  const FtpGlobalConfigDto({
    this.port = 21,
    this.clients = 32,
    this.ipConnections = 0,
    this.timeout = 600,
    this.tls = false,
    this.sslTlsCertificateId,
    this.onlyAnonymous = false,
    this.onlyLocal = true,
  });

  final int port;
  final int clients;
  final int ipConnections;
  final int timeout;
  final bool tls;
  final int? sslTlsCertificateId;
  final bool onlyAnonymous;
  final bool onlyLocal;

  factory FtpGlobalConfigDto.fromJson(Map<String, dynamic> json) {
    final rawCert = json['ssltls_certificate'];
    final certId = rawCert is Map
        ? (rawCert['id'] is num ? (rawCert['id'] as num).toInt() : null)
        : (rawCert is num ? rawCert.toInt() : null);
    return FtpGlobalConfigDto(
      port: (json['port'] as num?)?.toInt() ?? 21,
      clients: (json['clients'] as num?)?.toInt() ?? 32,
      ipConnections: (json['ipconnections'] as num?)?.toInt() ?? 0,
      timeout: (json['timeout'] as num?)?.toInt() ?? 600,
      tls: json['tls'] as bool? ?? false,
      sslTlsCertificateId: certId,
      onlyAnonymous: json['onlyanonymous'] as bool? ?? false,
      onlyLocal: json['onlylocal'] as bool? ?? true,
    );
  }
}

/// Global TrueNAS Two-Factor Auth configuration (`auth.twofactor.config`).
class TwoFactorConfigDto {
  const TwoFactorConfigDto({
    this.enabled = false,
    this.window = 1,
    this.sshEnabled = false,
  });

  final bool enabled;
  final int window;
  final bool sshEnabled;

  factory TwoFactorConfigDto.fromJson(Map<String, dynamic> json) {
    final services = json['services'];
    final ssh = services is Map ? (services['ssh'] as bool? ?? false) : false;
    return TwoFactorConfigDto(
      enabled: json['enabled'] as bool? ?? false,
      window: (json['window'] as num?)?.toInt() ?? 1,
      sshEnabled: ssh,
    );
  }
}

/// Returned by `user.renew_2fa_secret` when provisioning/rotating TOTP for a user.
class TwoFactorSecretDto {
  const TwoFactorSecretDto({
    required this.secret,
    required this.provisioningUri,
    this.intervalSeconds = 30,
    this.otpDigits = 6,
  });

  final String secret;
  final String provisioningUri;
  final int intervalSeconds;
  final int otpDigits;

  factory TwoFactorSecretDto.fromJson(
    Map<String, dynamic> json, {
    required String username,
    required String hostname,
  }) {
    final rawSecret = (json['secret'] ?? '').toString().trim();
    final rawUri = (json['provisioning_uri'] ?? json['uri'] ?? '').toString().trim();
    final interval = (json['interval'] as num?)?.toInt() ?? 30;
    final digits = (json['otp_digits'] as num?)?.toInt() ?? 6;
    return TwoFactorSecretDto(
      secret: rawSecret,
      provisioningUri: rawUri,
      intervalSeconds: interval,
      otpDigits: digits,
    );
  }
}

