/// Strongly-typed DTOs & update specifications for PoolDeck v0.8.0 Daily
/// Maintenance, Notifications, Services, Storage Tuning, 2FA & General System Ops.
library;

/// Common SMTP presets for plain-language email setup.
class MailProviderPreset {
  const MailProviderPreset({
    required this.id,
    required this.labelEn,
    required this.labelZh,
    required this.server,
    required this.port,
    required this.security,
    required this.hintEn,
    required this.hintZh,
  });

  final String id;
  final String labelEn;
  final String labelZh;
  final String server;
  final int port;
  final String security; // PLAIN, SSL, TLS
  final String hintEn;
  final String hintZh;

  static const List<MailProviderPreset> presets = [
    MailProviderPreset(
      id: 'qq',
      labelEn: 'QQ Mail',
      labelZh: 'QQ 邮箱',
      server: 'smtp.qq.com',
      port: 465,
      security: 'SSL',
      hintEn: 'Use your QQ Mail SMTP authorization code (not your QQ password).',
      hintZh: '请填写 QQ 邮箱「设置 → 账号 → POP3/SMTP」生成的 16 位授权码（非 QQ 登录密码）。',
    ),
    MailProviderPreset(
      id: '163',
      labelEn: 'NetEase 163 Mail',
      labelZh: '网易 163 邮箱',
      server: 'smtp.163.com',
      port: 465,
      security: 'SSL',
      hintEn: 'Use your 163 Mail client authorization code.',
      hintZh: '请填写网易邮箱开启 SMTP 服务后生成的客户端授权码。',
    ),
    MailProviderPreset(
      id: 'gmail',
      labelEn: 'Gmail (App Password)',
      labelZh: 'Gmail（应用专用密码）',
      server: 'smtp.gmail.com',
      port: 587,
      security: 'TLS',
      hintEn: 'Requires a Google 2FA App Password (16 characters).',
      hintZh: '请使用 Google 账号安全中心生成的 16 位「应用专用密码」。',
    ),
    MailProviderPreset(
      id: 'outlook',
      labelEn: 'Outlook / Microsoft 365',
      labelZh: 'Outlook / Microsoft 365',
      server: 'smtp.office365.com',
      port: 587,
      security: 'TLS',
      hintEn: 'STARTTLS on port 587 with SMTP AUTH enabled.',
      hintZh: '使用 587 端口 STARTTLS 加密与 SMTP 认证。',
    ),
    MailProviderPreset(
      id: 'custom',
      labelEn: 'Custom SMTP',
      labelZh: '自定义 SMTP 服务器',
      server: '',
      port: 587,
      security: 'TLS',
      hintEn: 'Enter your mail server hostname, port, and security mode.',
      hintZh: '手动填写发信服务器域名、端口与加密方式（推荐 SSL/465 或 TLS/587）。',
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
    // `attributes['type']`; older fixtures / 25.04 may also emit top-level `type`.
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

/// System General Settings (`system.general.config`).
class SystemGeneralConfigDto {
  const SystemGeneralConfigDto({
    this.timezone = 'UTC',
    this.language = 'en',
    this.kbdmap = 'us',
    this.uiPort = 80,
    this.uiHttpsPort = 443,
    this.uiHttpsRedirect = false,
    this.uiCertificateId,
    this.uiCertificateName = '',
    this.crashReporting,
  });

  final String timezone;
  final String language;
  final String kbdmap;
  final int uiPort;
  final int uiHttpsPort;
  final bool uiHttpsRedirect;
  final int? uiCertificateId;
  final String uiCertificateName;
  final bool? crashReporting;

  factory SystemGeneralConfigDto.fromJson(Map<String, dynamic> json) {
    final cert = json['ui_certificate'];
    // TrueNAS 25.10 redacts `ui_certificate` to `"********"` for READONLY_ADMIN
    // accounts; guard strictly against non-num/non-Map values so RO never crashes.
    final int? certId;
    if (cert is Map && cert['id'] is num) {
      certId = (cert['id'] as num).toInt();
    } else if (cert is num) {
      certId = cert.toInt();
    } else {
      certId = null;
    }
    final certName = cert is Map ? (cert['name']?.toString() ?? '') : '';
    return SystemGeneralConfigDto(
      timezone: json['timezone']?.toString() ?? 'UTC',
      language: json['language']?.toString() ?? 'en',
      kbdmap: json['kbdmap']?.toString() ?? 'us',
      uiPort: (json['ui_port'] is num) ? (json['ui_port'] as num).toInt() : 80,
      uiHttpsPort: (json['ui_httpsport'] is num)
          ? (json['ui_httpsport'] as num).toInt()
          : 443,
      uiHttpsRedirect: json['ui_httpsredirect'] is bool
          ? json['ui_httpsredirect'] as bool
          : false,
      uiCertificateId: certId,
      uiCertificateName: certName,
      crashReporting: json['crash_reporting'] is bool
          ? json['crash_reporting'] as bool
          : null,
    );
  }
}

/// NTP time server entry (`system.ntpserver.query`).
class NtpServerDto {
  const NtpServerDto({
    required this.id,
    required this.address,
    this.burst = false,
    this.iburst = true,
    this.prefer = false,
    this.minpoll = 6,
    this.maxpoll = 10,
  });

  final int id;
  final String address;
  final bool burst;
  final bool iburst;
  final bool prefer;
  final int minpoll;
  final int maxpoll;

  factory NtpServerDto.fromJson(Map<String, dynamic> json) {
    return NtpServerDto(
      id: (json['id'] as num?)?.toInt() ?? 0,
      address: json['address']?.toString() ?? '',
      burst: json['burst'] as bool? ?? false,
      iburst: json['iburst'] as bool? ?? true,
      prefer: json['prefer'] as bool? ?? false,
      minpoll: (json['minpoll'] as num?)?.toInt() ?? 6,
      maxpoll: (json['maxpoll'] as num?)?.toInt() ?? 10,
    );
  }
}

/// TrueNAS API Key inventory item (`api_key.query` / `api_key.my_keys`).
class ApiKeyDto {
  const ApiKeyDto({
    required this.id,
    required this.name,
    required this.username,
    this.createdAt,
    this.expiresAt,
    this.revoked = false,
    this.local = true,
  });

  final int id;
  final String name;
  final String username;
  final DateTime? createdAt;
  final DateTime? expiresAt;
  final bool revoked;
  final bool local;

  static DateTime? _parseTs(dynamic raw) {
    if (raw is Map && raw[r'$date'] is num) {
      return DateTime.fromMillisecondsSinceEpoch((raw[r'$date'] as num).toInt());
    }
    if (raw is String && raw.isNotEmpty) {
      return DateTime.tryParse(raw);
    }
    return null;
  }

  factory ApiKeyDto.fromJson(Map<String, dynamic> json) {
    return ApiKeyDto(
      id: (json['id'] as num?)?.toInt() ?? 0,
      name: json['name']?.toString() ?? 'Key #${json['id'] ?? ''}',
      username: json['username']?.toString() ?? '',
      createdAt: _parseTs(json['created_at']),
      expiresAt: _parseTs(json['expires_at']),
      revoked: json['revoked'] as bool? ?? false,
      local: json['local'] as bool? ?? true,
    );
  }
}

/// One-time secret result returned by `api_key.create`.
class CreatedApiKeyResult {
  const CreatedApiKeyResult({
    required this.id,
    required this.name,
    required this.keySecret,
  });

  final int id;
  final String name;
  final String keySecret;
}

/// Update specification for scheduled pool scrubs (`pool.scrub.create/update`).
class ScrubScheduleSpec {
  const ScrubScheduleSpec({
    required this.poolId,
    required this.poolName,
    required this.thresholdDays,
    required this.enabled,
    required this.minute,
    required this.hour,
    required this.dom,
    required this.month,
    required this.dow,
    this.description = '',
  });

  final int poolId;
  final String poolName;
  final int thresholdDays;
  final bool enabled;
  final String minute;
  final String hour;
  final String dom;
  final String month;
  final String dow;
  final String description;

  Map<String, dynamic> toPayload({required bool includePool}) => <String, dynamic>{
        if (includePool) 'pool': poolId,
        'threshold': thresholdDays,
        'description': description,
        'enabled': enabled,
        'schedule': <String, dynamic>{
          'minute': minute,
          'hour': hour,
          'dom': dom,
          'month': month,
          'dow': dow,
        },
      };
}

/// Update specification for disk standby/APM/description (`disk.update`).
class DiskUpdateSpec {
  const DiskUpdateSpec({
    required this.identifier,
    required this.diskName,
    required this.hddStandby,
    required this.advPowerMgmt,
    required this.description,
  });

  final String identifier;
  final String diskName;
  final String hddStandby; // ALWAYS ON, 5, 10, 20, 30, 60, 120, 180
  final String advPowerMgmt; // DISABLED, 1, 64, 127, 128, 192, 254
  final String description;

  Map<String, dynamic> toPayload() => <String, dynamic>{
        'hddstandby': hddStandby,
        'advpowermgmt': advPowerMgmt,
        'description': description,
      };
}

/// Update specification for ZFS dataset properties (`pool.dataset.update`).
class DatasetUpdateSpec {
  const DatasetUpdateSpec({
    required this.datasetId,
    this.comments,
    this.quotaBytes,
    this.refQuotaBytes,
    this.compression,
    this.recordSize,
    this.atime,
    this.sync,
  });

  final String datasetId;
  final String? comments;
  final int? quotaBytes;
  final int? refQuotaBytes;
  final String? compression;
  final String? recordSize;
  final String? atime;
  final String? sync;

  Map<String, dynamic> toPayload() => <String, dynamic>{
        if (comments != null) 'comments': comments,
        if (quotaBytes != null) 'quota': quotaBytes,
        if (refQuotaBytes != null) 'refquota': refQuotaBytes,
        if (compression != null && compression!.isNotEmpty)
          'compression': compression,
        if (recordSize != null && recordSize!.isNotEmpty)
          'recordsize': recordSize,
        if (atime != null && atime!.isNotEmpty) 'atime': atime,
        if (sync != null && sync!.isNotEmpty) 'sync': sync,
      };
}

/// TrueNAS TLS Certificate inventory entry (`certificate.query`).
class TlsCertificateDto {
  const TlsCertificateDto({
    required this.id,
    required this.name,
    this.issuer = '',
    this.commonName = '',
    this.sanList = const [],
    this.validFrom,
    this.validUntil,
    this.isAcme = false,
    this.keyType = 'RSA',
    this.keyLength = 2048,
    this.serverExpiredFlag,
  });

  final int id;
  final String name;
  final String issuer;
  final String commonName;
  final List<String> sanList;
  final DateTime? validFrom;
  final DateTime? validUntil;
  final bool isAcme;
  final String keyType;
  final int keyLength;
  final bool? serverExpiredFlag;

  int? get daysRemaining {
    if (validUntil == null) return null;
    return validUntil!.difference(DateTime.now()).inDays;
  }

  bool get isExpired => serverExpiredFlag ?? ((daysRemaining ?? 1) < 0);
  bool get isExpiringSoon => !isExpired && (daysRemaining ?? 999) <= 30;

  static const Map<String, int> _monthMap = {
    'jan': 1,
    'feb': 2,
    'mar': 3,
    'apr': 4,
    'may': 5,
    'jun': 6,
    'jul': 7,
    'aug': 8,
    'sep': 9,
    'oct': 10,
    'nov': 11,
    'dec': 12,
  };

  static final RegExp _ctimeRegex = RegExp(
    r'^[A-Za-z]{3}\s+([A-Za-z]{3})\s+(\d{1,2})\s+(\d{2}):(\d{2}):(\d{2})\s+(\d{4})(?:\s+GMT)?$',
  );

  static DateTime? _parseCertDate(dynamic raw) {
    if (raw == null) return null;
    if (raw is Map && raw[r'$date'] is num) {
      return DateTime.fromMillisecondsSinceEpoch((raw[r'$date'] as num).toInt());
    }
    final str = raw.toString().trim();
    if (str.isEmpty) return null;
    final iso = DateTime.tryParse(str);
    if (iso != null) return iso;
    // OpenSSL / TrueNAS 25.10 ctime format, e.g. "Sat Jan  8 21:12:58 2028"
    final m = _ctimeRegex.firstMatch(str);
    if (m != null) {
      final month = _monthMap[m.group(1)!.toLowerCase()];
      if (month != null) {
        final day = int.tryParse(m.group(2)!);
        final hour = int.tryParse(m.group(3)!);
        final min = int.tryParse(m.group(4)!);
        final sec = int.tryParse(m.group(5)!);
        final year = int.tryParse(m.group(6)!);
        if (day != null &&
            hour != null &&
            min != null &&
            sec != null &&
            year != null) {
          return DateTime.utc(year, month, day, hour, min, sec);
        }
      }
    }
    return null;
  }

  factory TlsCertificateDto.fromJson(Map<String, dynamic> json) {
    // TrueNAS 25.10 returns lowercase `san`; keep fallback to `SAN` for older builds.
    final rawSan = json['san'] ?? json['SAN'];
    final sans = rawSan is List
        ? rawSan
            .map((e) => e.toString())
            .where((s) => s.isNotEmpty)
            .toList(growable: false)
        : const <String>[];
    final rawIssuerObj = json['issuer'];
    String rawIssuer = '';
    if (rawIssuerObj is Map) {
      rawIssuer = (rawIssuerObj['organization'] ??
              rawIssuerObj['common'] ??
              rawIssuerObj['DN'] ??
              '')
          .toString()
          .trim();
    } else if (rawIssuerObj != null) {
      rawIssuer = rawIssuerObj.toString().trim();
    }
    final fallbackIssuer = rawIssuer.isNotEmpty
        ? rawIssuer
        : (json['organization']?.toString().trim().isNotEmpty == true
            ? json['organization'].toString().trim()
            : (json['DN']?.toString().trim() ?? ''));
    return TlsCertificateDto(
      id: (json['id'] is num) ? (json['id'] as num).toInt() : 0,
      name: json['name']?.toString() ?? 'cert-${json['id'] ?? ''}',
      issuer: fallbackIssuer,
      commonName: json['common']?.toString() ?? '',
      sanList: sans,
      validFrom: _parseCertDate(json['from']),
      validUntil: _parseCertDate(json['until']),
      isAcme: json['acme'] != null,
      keyType: json['key_type']?.toString() ?? 'RSA',
      keyLength: (json['key_length'] is num)
          ? (json['key_length'] as num).toInt()
          : 2048,
      serverExpiredFlag: json['expired'] is bool ? json['expired'] as bool : null,
    );
  }
}

/// TrueNAS ACME DNS Authenticator entry (`acme.dns.authenticator.query`).
class AcmeDnsAuthenticatorDto {
  const AcmeDnsAuthenticatorDto({
    required this.id,
    required this.name,
    required this.authenticator,
    this.attributes = const {},
  });

  final int id;
  final String name;
  final String authenticator; // cloudflare, route53, OVH, digitalocean, shell
  final Map<String, dynamic> attributes;

  factory AcmeDnsAuthenticatorDto.fromJson(Map<String, dynamic> json) {
    final attrsMap = json['attributes'] is Map
        ? Map<String, dynamic>.from(json['attributes'] as Map)
        : const <String, dynamic>{};
    // TrueNAS 25.10 stores the discriminator inside `attributes['authenticator']`.
    final resolvedAuth =
        attrsMap['authenticator']?.toString().trim().isNotEmpty == true
            ? attrsMap['authenticator'].toString().trim()
            : (json['authenticator']?.toString().trim().isNotEmpty == true
                ? json['authenticator'].toString().trim()
                : 'cloudflare');
    return AcmeDnsAuthenticatorDto(
      id: (json['id'] is num) ? (json['id'] as num).toInt() : 0,
      name: json['name']?.toString() ?? '',
      authenticator: resolvedAuth,
      attributes: attrsMap,
    );
  }
}
