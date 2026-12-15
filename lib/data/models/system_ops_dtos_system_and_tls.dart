part of 'system_ops_dtos.dart';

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
    // Accepts both lowercase `san` and uppercase `SAN` keys.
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
