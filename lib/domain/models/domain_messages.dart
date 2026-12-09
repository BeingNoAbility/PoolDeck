/// Single-source-of-truth domain naming markers, typed failure codes, and
/// exhaustive bilingual localizers (Root Cause #2 immunity).
///
/// Using sealed classes and enums with exhaustive Dart 3 `switch` expressions
/// ensures that adding any new guardrail reason, auth failure, or validation
/// failure without a Chinese translation is a COMPILE-TIME error instead of a
/// silent English leak in production.
library;

/// Marker embedded in dataset/SMB comments to identify PoolDeck-managed spaces.
const String kPoolDeckManagedMarker = '[PoolDeck]';

/// Canonical suffix marker used by Time Machine Safe Clone Recovery datasets,
/// e.g. `tank/photos-restore-20261209-141022`.
const String kPoolDeckRestoreCloneMarker = '-restore-';

/// Legacy marker accepted for backwards-compatible cleanup of older clones.
const String kLegacyPoolDeckRecoverMarker = '-recover-';

/// Single authoritative check deciding whether [datasetName] is a PoolDeck
/// Time Machine temporary recovery clone.
bool isPoolDeckRestoreCloneDatasetName(String datasetName) =>
    datasetName.contains(kPoolDeckRestoreCloneMarker) ||
    datasetName.contains(kLegacyPoolDeckRecoverMarker);

/// Single authoritative check deciding whether [datasetName] belongs to
/// TrueNAS internal system/apps datasets (`ix-apps`, `.system`, `boot-pool`,
/// `ix-applications`). These are always read-only protected and isolated into
/// the bottom collapsible System Internal Datasets group in All-Datasets views.
bool isSystemInternalDatasetName(String datasetName) {
  final lower = datasetName.toLowerCase();
  return lower.contains('/ix-apps') ||
      lower.endsWith('ix-apps') ||
      lower.contains('/ix-applications') ||
      lower.contains('/.system') ||
      lower.startsWith('ix-') ||
      lower.startsWith('boot-pool');
}

/// Typed authentication and connection failure reasons rendered via exhaustive
/// `switch` rather than ad-hoc English substring guessing.
enum AuthFailureCode {
  invalidCredentials,
  apiKeyRejected,
  unsupportedTrueNasVersion,
  permissionDenied,
  connectionRefused,
  networkTimeout,
  hostLookupFailed,
  tlsHandshakeFailed,
  noSavedApiKey,
  unknown,
}

/// Typed validation failure codes emitted by wizard use cases.
enum ValidationFailureCode {
  poolNameEmpty,
  poolNameInvalid,
  poolDisksInsufficient,
  spaceNameEmpty,
  spaceNameInvalid,
  spaceNameDuplicate,
  appNameEmpty,
  appNameInvalid,
  hostPortInvalid,
  hostPortInUse,
  mountPathInvalid,
  tailscaleKeyInvalid,
  zerotierIdInvalid,
  usernameInvalid,
  passwordTooShort,
  passwordMismatch,
  invalidUrl,
}

/// Exhaustive sealed hierarchy of Read-Only Safety Guardrail reasons so UI
/// cards render crisp localized explanations without regex-matching English.
sealed class GuardrailReasonCode {
  const GuardrailReasonCode();

  String toLocalized({required bool isZh}) {
    return switch (this) {
      SpecialVdevReason() => isZh
          ? '包含 ZFS SPECIAL 专用元数据盘（高关键度拓扑，需在原生 TrueNAS 管理）'
          : 'Contains ZFS SPECIAL metadata vdev',
      DedupVdevReason() => isZh
          ? '包含 ZFS DEDUP 去重元数据盘（高关键度拓扑，需在原生 TrueNAS 管理）'
          : 'Contains ZFS DEDUP vdev',
      DraidTopologyReason(:final vdevType) => isZh
          ? '使用高阶 dRAID 拓扑（$vdevType），请前往原生 TrueNAS 界面管理'
          : 'Uses advanced dRAID topology ($vdevType)',
      MixedDataVdevTypesReason(:final types) => isZh
          ? '包含混合数据阵列类型（${types.join('、')}），已启用只读保护'
          : 'Mixed data vdev types detected (${types.join(', ')})',
      BlockZvolReason() => isZh
          ? '块存储卷（ZVOL），请在存储或虚拟机设置中管理'
          : 'Block storage volume (ZVOL) — manage in Storage or VM settings',
      SystemInternalDatasetReason() => isZh
          ? 'TrueNAS 系统内部数据集（如 ix-apps / .system），只读保护以防误操作破坏应用引擎'
          : 'TrueNAS internal system dataset (e.g. ix-apps / .system) — read-only protected',
      EncryptedLockedReason() => isZh
          ? '加密数据集当前处于锁定状态，请先在原生 TrueNAS 解锁'
          : 'Encrypted dataset is currently locked',
      PosixAclReason() => isZh
          ? '使用 POSIX/Linux 权限模式（常用于系统或应用数据），请在原生 TrueNAS 界面管理'
          : 'Uses POSIX/Linux permissions (commonly app or system data) — manage in native TrueNAS WebUI',
      ComplexAceCountReason(:final count) => isZh
          ? '包含 $count 条自定义 ACL 规则（超出简化权限矩阵），已锁定防误覆盖'
          : 'Contains $count custom ACL entries (exceeds simplified matrix)',
      DenyAceReason() => isZh
          ? '包含显式拒绝（DENY）权限规则，已启用只读保护防误删'
          : 'Contains explicit DENY ACL rule',
      CustomInheritanceFlagsReason() => isZh
          ? '包含自定义 NFSv4 权限继承标记，已启用只读保护'
          : 'Contains custom NFSv4 inheritance flags',
      ExternalDirectoryIdentityReason(:final principal) => isZh
          ? '引用外部 AD/LDAP 域账号（$principal），请在原生 TrueNAS 管理'
          : 'References external AD/LDAP identity ($principal)',
      DirectoryServiceUidReason(:final id) => isZh
          ? '引用域目录服务 UID/GID（$id），已锁定防误覆盖'
          : 'References directory-service UID/GID ($id)',
      ExternalServiceGroupReason(:final gid, :final isApps) => isZh
          ? '包含自定义/应用服务组权限（${isApps ? 'apps (GID 568)' : 'GID $gid'}），已锁定防误破坏应用或共享'
          : 'Contains custom/service group ACL (${isApps ? 'apps (GID 568)' : 'GID $gid'}) — protected to avoid breaking apps or shares',
      ExternalServiceUserReason(:final uid, :final isApps) => isZh
          ? '包含服务或非家庭成员账号权限（${isApps ? 'apps (UID 568)' : 'UID $uid'}），已锁定防误破坏应用'
          : 'Contains service or non-family user ACL (${isApps ? 'apps (UID 568)' : 'UID $uid'}) — protected to avoid breaking apps',
    };
  }

  String toEnglish() => toLocalized(isZh: false);
}

final class SpecialVdevReason extends GuardrailReasonCode {
  const SpecialVdevReason();
  @override
  bool operator ==(Object other) => other is SpecialVdevReason;
  @override
  int get hashCode => runtimeType.hashCode;
}

final class DedupVdevReason extends GuardrailReasonCode {
  const DedupVdevReason();
  @override
  bool operator ==(Object other) => other is DedupVdevReason;
  @override
  int get hashCode => runtimeType.hashCode;
}

final class DraidTopologyReason extends GuardrailReasonCode {
  const DraidTopologyReason(this.vdevType);
  final String vdevType;
  @override
  bool operator ==(Object other) =>
      other is DraidTopologyReason && other.vdevType == vdevType;
  @override
  int get hashCode => Object.hash(runtimeType, vdevType);
}

final class MixedDataVdevTypesReason extends GuardrailReasonCode {
  const MixedDataVdevTypesReason(this.types);
  final List<String> types;
  @override
  bool operator ==(Object other) =>
      other is MixedDataVdevTypesReason &&
      other.types.join(',') == types.join(',');
  @override
  int get hashCode => Object.hash(runtimeType, types.join(','));
}

final class BlockZvolReason extends GuardrailReasonCode {
  const BlockZvolReason();
  @override
  bool operator ==(Object other) => other is BlockZvolReason;
  @override
  int get hashCode => runtimeType.hashCode;
}

final class SystemInternalDatasetReason extends GuardrailReasonCode {
  const SystemInternalDatasetReason();
  @override
  bool operator ==(Object other) => other is SystemInternalDatasetReason;
  @override
  int get hashCode => runtimeType.hashCode;
}

final class EncryptedLockedReason extends GuardrailReasonCode {
  const EncryptedLockedReason();
  @override
  bool operator ==(Object other) => other is EncryptedLockedReason;
  @override
  int get hashCode => runtimeType.hashCode;
}

final class PosixAclReason extends GuardrailReasonCode {
  const PosixAclReason();
  @override
  bool operator ==(Object other) => other is PosixAclReason;
  @override
  int get hashCode => runtimeType.hashCode;
}

final class ComplexAceCountReason extends GuardrailReasonCode {
  const ComplexAceCountReason(this.count);
  final int count;
  @override
  bool operator ==(Object other) =>
      other is ComplexAceCountReason && other.count == count;
  @override
  int get hashCode => Object.hash(runtimeType, count);
}

final class DenyAceReason extends GuardrailReasonCode {
  const DenyAceReason();
  @override
  bool operator ==(Object other) => other is DenyAceReason;
  @override
  int get hashCode => runtimeType.hashCode;
}

final class CustomInheritanceFlagsReason extends GuardrailReasonCode {
  const CustomInheritanceFlagsReason();
  @override
  bool operator ==(Object other) => other is CustomInheritanceFlagsReason;
  @override
  int get hashCode => runtimeType.hashCode;
}

final class ExternalDirectoryIdentityReason extends GuardrailReasonCode {
  const ExternalDirectoryIdentityReason(this.principal);
  final String principal;
  @override
  bool operator ==(Object other) =>
      other is ExternalDirectoryIdentityReason && other.principal == principal;
  @override
  int get hashCode => Object.hash(runtimeType, principal);
}

final class DirectoryServiceUidReason extends GuardrailReasonCode {
  const DirectoryServiceUidReason(this.id);
  final int id;
  @override
  bool operator ==(Object other) =>
      other is DirectoryServiceUidReason && other.id == id;
  @override
  int get hashCode => Object.hash(runtimeType, id);
}

final class ExternalServiceGroupReason extends GuardrailReasonCode {
  const ExternalServiceGroupReason(this.gid, {required this.isApps});
  final int gid;
  final bool isApps;
  @override
  bool operator ==(Object other) =>
      other is ExternalServiceGroupReason &&
      other.gid == gid &&
      other.isApps == isApps;
  @override
  int get hashCode => Object.hash(runtimeType, gid, isApps);
}

final class ExternalServiceUserReason extends GuardrailReasonCode {
  const ExternalServiceUserReason(this.uid, {required this.isApps});
  final int uid;
  final bool isApps;
  @override
  bool operator ==(Object other) =>
      other is ExternalServiceUserReason &&
      other.uid == uid &&
      other.isApps == isApps;
  @override
  int get hashCode => Object.hash(runtimeType, uid, isApps);
}

/// Exhaustive localized rendering for typed auth/validation failures and
/// TrueNAS schedule strings.
class DomainMessageLocalizer {
  const DomainMessageLocalizer._();

  static String formatAuthFailure(
    AuthFailureCode code, {
    required bool isZh,
    String? version,
    String? fallbackRaw,
  }) {
    if (!isZh) {
      return switch (code) {
        AuthFailureCode.invalidCredentials =>
          'Incorrect username or password. Please check your credentials and try again.',
        AuthFailureCode.apiKeyRejected =>
          'API key was rejected by TrueNAS. Verify the key is active and valid.',
        AuthFailureCode.unsupportedTrueNasVersion => version != null &&
                version.isNotEmpty
            ? 'TrueNAS $version is older than 25.04. PoolDeck requires TrueNAS 25.04+ (JSON-RPC 2.0 WebSocket API).'
            : 'TrueNAS server version is older than 25.04 (or missing /api/current). Upgrade to TrueNAS 25.04+ to use PoolDeck.',
        AuthFailureCode.permissionDenied =>
          'Permission denied by TrueNAS for this account.',
        AuthFailureCode.connectionRefused =>
          'Could not connect to TrueNAS (connection refused). Check IP, port, and TLS setting.',
        AuthFailureCode.networkTimeout =>
          'Connection to TrueNAS timed out. Check your LAN or remote tunnel.',
        AuthFailureCode.hostLookupFailed =>
          'Could not resolve hostname. Try entering the LAN IP address directly.',
        AuthFailureCode.tlsHandshakeFailed =>
          'TLS handshake failed. If this port does not use HTTPS, turn off TLS (WSS).',
        AuthFailureCode.noSavedApiKey =>
          'No saved API key for this server (e.g. Read-Only password session). Enter your password below to reconnect.',
        AuthFailureCode.unknown => fallbackRaw ?? 'Connection failed.',
      };
    }

    return switch (code) {
      AuthFailureCode.invalidCredentials =>
        '账号或密码不正确，请检查管理员用户名与密码后重试。',
      AuthFailureCode.apiKeyRejected =>
        'API Key 认证被 TrueNAS 拒绝，请确认密钥未吊销且复制完整。',
      AuthFailureCode.unsupportedTrueNasVersion => version != null &&
              version.isNotEmpty
          ? '检测到 TrueNAS 版本 $version 低于 25.04。PoolDeck 仅支持 TrueNAS 25.04+ 的 JSON-RPC 2.0 WebSocket 接口，建议先在原版后台升级系统。'
          : '检测到当前 TrueNAS 版本过旧（未开放 /api/current 接口，可能为 24.10 及更早版本）。PoolDeck 需要 TrueNAS 25.04+，请先升级后连接。',
      AuthFailureCode.permissionDenied => '当前账号权限不足，操作被 TrueNAS 拒绝。',
      AuthFailureCode.connectionRefused =>
        '无法连接到 TrueNAS（端口拒绝连接），请确认 IP、端口及是否开启 HTTPS。',
      AuthFailureCode.networkTimeout =>
        '连接 TrueNAS 超时，请检查设备是否在同一局域网或远程通道是否已连通。',
      AuthFailureCode.hostLookupFailed =>
        '无法解析主机名，请改用 NAS 的局域网 IP 地址或检查 DNS 设置。',
      AuthFailureCode.tlsHandshakeFailed =>
        'TLS 加密握手失败：如果该端口未开启 HTTPS，请尝试关闭「使用加密连接 (HTTPS / WSS)」。',
      AuthFailureCode.noSavedApiKey =>
        '该服务器未保存持久密钥（例如只读巡检密码会话），请在下方重新输入密码连接。',
      AuthFailureCode.unknown => fallbackRaw ?? '连接失败，请检查网络或凭据后重试。',
    };
  }

  static String formatValidationFailure(
    ValidationFailureCode code, {
    required bool isZh,
    String? detail,
  }) {
    if (!isZh) {
      return switch (code) {
        ValidationFailureCode.poolNameEmpty => 'Pool name cannot be empty.',
        ValidationFailureCode.poolNameInvalid =>
          'Pool name must start with a letter and contain only letters, digits, "_", "-", or ".".',
        ValidationFailureCode.poolDisksInsufficient =>
          detail ?? 'Select more drives for the chosen redundancy level.',
        ValidationFailureCode.spaceNameEmpty => 'Space name cannot be empty.',
        ValidationFailureCode.spaceNameInvalid =>
          'Use English letters, numbers, spaces, "-", "_", or "." (start with a letter or number).',
        ValidationFailureCode.spaceNameDuplicate =>
          'A shared space named "${detail ?? ''}" already exists.',
        ValidationFailureCode.appNameEmpty => 'App name cannot be empty.',
        ValidationFailureCode.appNameInvalid =>
          'App name must use lowercase letters, numbers, and hyphens, starting with a letter.',
        ValidationFailureCode.hostPortInvalid =>
          'Host port must be between 1024 and 65535.',
        ValidationFailureCode.hostPortInUse =>
          'Port ${detail ?? ''} is already used by another TrueNAS app.',
        ValidationFailureCode.mountPathInvalid =>
          'Storage path must start with /mnt/.',
        ValidationFailureCode.tailscaleKeyInvalid =>
          'Paste a valid Tailscale Auth Key starting with tskey-auth-.',
        ValidationFailureCode.zerotierIdInvalid =>
          'Enter a 16-character hexadecimal ZeroTier Network ID.',
        ValidationFailureCode.usernameInvalid =>
          'Username must be lowercase English letters, digits, "_" or "-".',
        ValidationFailureCode.passwordTooShort =>
          'Password must be at least 8 characters.',
        ValidationFailureCode.passwordMismatch => 'Passwords do not match.',
        ValidationFailureCode.invalidUrl =>
          'URL must start with http:// or https://.',
      };
    }

    return switch (code) {
      ValidationFailureCode.poolNameEmpty => '存储池名称不能为空。',
      ValidationFailureCode.poolNameInvalid =>
        '存储池名称须以英文字母开头，仅支持英文字母、数字、下划线（_）、短横线（-）或点号（.）（暂不支持中文）。',
      ValidationFailureCode.poolDisksInsufficient => detail != null && detail.isNotEmpty
          ? '当前保护模式需要选择更多硬盘（$detail）。'
          : '当前保护模式需要选择更多硬盘。',
      ValidationFailureCode.spaceNameEmpty => '共享空间名称不能为空。',
      ValidationFailureCode.spaceNameInvalid =>
        '共享空间名称仅支持英文字母、数字、空格、短横线（-）、下划线（_）或点号（.），且需以字母或数字开头（暂不支持中文）。',
      ValidationFailureCode.spaceNameDuplicate =>
        '名为「${detail ?? ''}」的共享空间已存在，请换一个名称。',
      ValidationFailureCode.appNameEmpty => '应用实例名称不能为空。',
      ValidationFailureCode.appNameInvalid =>
        '应用名称只能包含小写英文字母、数字和短横线（-），且必须以小写字母开头（暂不支持中文）。',
      ValidationFailureCode.hostPortInvalid => '宿主机端口必须在 1024 到 65535 之间。',
      ValidationFailureCode.hostPortInUse =>
        '端口 ${detail ?? ''} 已被其他 TrueNAS 应用占用，请更换端口。',
      ValidationFailureCode.mountPathInvalid =>
        '存储路径必须位于 TrueNAS 有效挂载点 /mnt/ 目录下。',
      ValidationFailureCode.tailscaleKeyInvalid =>
        '请粘贴有效的 Tailscale Auth Key（以 tskey-auth- 开头）。',
      ValidationFailureCode.zerotierIdInvalid =>
        '请输入 16 位十六进制 ZeroTier Network ID。',
      ValidationFailureCode.usernameInvalid =>
        '登录用户名仅支持小写英文字母、数字、下划线（_）或短横线（-）（真实姓名可填中文）。',
      ValidationFailureCode.passwordTooShort => '密码长度至少需要 8 位。',
      ValidationFailureCode.passwordMismatch => '两次输入的密码不一致。',
      ValidationFailureCode.invalidUrl => '网址必须以 http:// 或 https:// 开头。',
    };
  }

  /// Formats TrueNAS scrub schedule summaries such as `Day 15 at 02:00` or
  /// `Weekday 7 at 00:00` cleanly in Chinese when [isZh] is true.
  static String formatScrubSchedule(String raw, {required bool isZh}) {
    if (!isZh) return raw;
    final trimmed = raw.trim();
    final dayMatch = RegExp(r'^Day\s+(\d+)\s+at\s+([0-9:]+)$', caseSensitive: false)
        .firstMatch(trimmed);
    if (dayMatch != null) {
      return '每月 ${dayMatch[1]} 日 ${dayMatch[2]}';
    }
    final weekdayMatch =
        RegExp(r'^Weekday\s+(\d+)\s+at\s+([0-9:]+)$', caseSensitive: false)
            .firstMatch(trimmed);
    if (weekdayMatch != null) {
      final d = int.tryParse(weekdayMatch[1] ?? '') ?? 7;
      const names = {
        0: '周日',
        1: '周一',
        2: '周二',
        3: '周三',
        4: '周四',
        5: '周五',
        6: '周六',
        7: '周日',
      };
      return '每${names[d] ?? '周日'} ${weekdayMatch[2]}';
    }
    final dailyMatch = RegExp(r'^Daily\s+at\s+([0-9:]+)$', caseSensitive: false)
        .firstMatch(trimmed);
    if (dailyMatch != null) {
      return '每天 ${dailyMatch[1]}';
    }
    return trimmed
        .replaceAll('Weekday 7', '每周日')
        .replaceAll('Weekday 1', '每周一')
        .replaceAll('Weekday 2', '每周二')
        .replaceAll('Weekday 3', '每周三')
        .replaceAll('Weekday 4', '每周四')
        .replaceAll('Weekday 5', '每周五')
        .replaceAll('Weekday 6', '每周六')
        .replaceAll(' at ', ' ');
  }

  /// Classifies raw connection/auth error strings into a typed [AuthFailureCode].
  static ({AuthFailureCode code, String? detectedVersion}) classifyErrorString(
    String raw,
  ) {
    final lower = raw.toLowerCase();
    final verMatch = RegExp(
      r'truenas version\s+([^\s]+)\s+is older than',
      caseSensitive: false,
    ).firstMatch(raw);
    if (verMatch != null ||
        lower.contains('older than minimum supported') ||
        (lower.contains('/api/current') &&
            (lower.contains('404') || lower.contains('not upgraded')))) {
      return (
        code: AuthFailureCode.unsupportedTrueNasVersion,
        detectedVersion: verMatch?.group(1),
      );
    }
    if (lower.contains('api key authentication rejected')) {
      return (code: AuthFailureCode.apiKeyRejected, detectedVersion: null);
    }
    if (lower.contains('invalid administrator credentials') ||
        lower.contains('invalid username or password') ||
        lower.contains('authentication failed') ||
        lower.contains('invalid_credentials') ||
        lower.contains('enotauthenticated') ||
        lower.contains('login failed')) {
      return (code: AuthFailureCode.invalidCredentials, detectedVersion: null);
    }
    if (lower.contains('connection refused')) {
      return (code: AuthFailureCode.connectionRefused, detectedVersion: null);
    }
    if (lower.contains('timed out') || lower.contains('timeoutexception')) {
      return (code: AuthFailureCode.networkTimeout, detectedVersion: null);
    }
    if (lower.contains('failed host lookup') || lower.contains('nodename')) {
      return (code: AuthFailureCode.hostLookupFailed, detectedVersion: null);
    }
    if (lower.contains('no saved api key')) {
      return (code: AuthFailureCode.noSavedApiKey, detectedVersion: null);
    }
    if (lower.contains('wrong version number') ||
        lower.contains('handshakeexception')) {
      return (code: AuthFailureCode.tlsHandshakeFailed, detectedVersion: null);
    }
    return (code: AuthFailureCode.unknown, detectedVersion: null);
  }
}
