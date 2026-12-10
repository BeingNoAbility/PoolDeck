import 'package:pooldeck/domain/models/execution_plan.dart';
import 'package:pooldeck/domain/guardrails/dataset_write_policy.dart';
import 'package:yaml/yaml.dart';

/// Severity tier for Docker Compose security inspection findings.
enum ComposeRiskSeverity {
  /// High-risk privilege/host-escape setting — requires explicit checkbox
  /// acknowledgement in Dry-Run Preview before deployment.
  high,

  /// Moderate-risk best-practice advisory — shown clearly without blocking.
  medium,
}

/// Typed risk codes so EN/ZH UI copy is 100% structured and leak-tested.
enum ComposeRiskCode {
  privilegedContainer,
  dangerousCapabilities,
  hostNamespaceSharing,
  unconfinedSecurityOpt,
  rawHostDevicePassthrough,
  dockerSocketMount,
  rootOrEtcHostMount,
  hostNetworkMode,
  floatingLatestTag,
  explicitRootUser,
  weakDefaultPassword,
  reservedTrueNasPort,
}

/// Strategy for adapting a non-`/mnt/` host bind mount onto TrueNAS.
enum ComposeVolumeStrategy {
  /// Convert host path (e.g. `/DATA/AppData/$AppID/config`) into a managed
  /// Docker named volume under TrueNAS's `ix-apps` pool.
  namedVolume,

  /// Bind directly to a PoolDeck-managed ZFS Shared Space (`/mnt/<pool>/<ds>`).
  managedSpace,

  /// Keep the original host path unchanged (power-user override; must start with `/mnt/`).
  keepOriginal,
}

/// A single finding emitted by the Compose Security Linter (Rule 4).
class ComposeRiskFinding {
  const ComposeRiskFinding({
    required this.code,
    required this.severity,
    required this.serviceName,
    this.detail = '',
  });

  final ComposeRiskCode code;
  final ComposeRiskSeverity severity;
  final String serviceName;
  final String detail;

  bool get isHigh => severity == ComposeRiskSeverity.high;

  String localizedTitle({required bool isZh}) {
    if (isZh) {
      return switch (code) {
        ComposeRiskCode.privilegedContainer => '高危：容器开启特权模式 (privileged)',
        ComposeRiskCode.dangerousCapabilities => '高危：容器请求危险内核权限 (cap_add)',
        ComposeRiskCode.hostNamespaceSharing => '高危：共享宿主机命名空间 (pid/ipc/uts: host)',
        ComposeRiskCode.unconfinedSecurityOpt => '高危：关闭内核安全隔离 (seccomp/apparmor: unconfined)',
        ComposeRiskCode.rawHostDevicePassthrough => '高危：直接透传宿主机敏感设备 (devices)',
        ComposeRiskCode.dockerSocketMount => '高危：挂载宿主机 Docker 套接字',
        ComposeRiskCode.rootOrEtcHostMount => '高危：挂载宿主机敏感系统目录',
        ComposeRiskCode.hostNetworkMode => '提示：使用宿主机网络 (network_mode: host)',
        ComposeRiskCode.floatingLatestTag => '提示：镜像使用浮动标签 (:latest)',
        ComposeRiskCode.explicitRootUser => '提示：容器以 root (UID 0) 运行',
        ComposeRiskCode.weakDefaultPassword => '提示：环境变量包含常见弱默认密码',
        ComposeRiskCode.reservedTrueNasPort => '提示：端口为特权端口 (<1024) 或 TrueNAS 保留端口',
      };
    }
    return switch (code) {
      ComposeRiskCode.privilegedContainer => 'High Risk: Privileged container mode',
      ComposeRiskCode.dangerousCapabilities => 'High Risk: Dangerous Linux capabilities (cap_add)',
      ComposeRiskCode.hostNamespaceSharing => 'High Risk: Shared host namespace (pid/ipc/uts: host)',
      ComposeRiskCode.unconfinedSecurityOpt => 'High Risk: Security confinement disabled (security_opt)',
      ComposeRiskCode.rawHostDevicePassthrough => 'High Risk: Sensitive host device passthrough (devices)',
      ComposeRiskCode.dockerSocketMount => 'High Risk: Host docker.sock mounted',
      ComposeRiskCode.rootOrEtcHostMount => 'High Risk: Sensitive host OS directory mounted',
      ComposeRiskCode.hostNetworkMode => 'Notice: Uses host networking (network_mode: host)',
      ComposeRiskCode.floatingLatestTag => 'Notice: Image uses floating :latest tag',
      ComposeRiskCode.explicitRootUser => 'Notice: Container runs explicitly as root (UID 0)',
      ComposeRiskCode.weakDefaultPassword => 'Notice: Weak default password detected in environment',
      ComposeRiskCode.reservedTrueNasPort => 'Notice: Host port is privileged (<1024) or reserved by TrueNAS',
    };
  }

  String localizedDescription({required bool isZh}) {
    final target = detail.isNotEmpty ? ' ($detail)' : '';
    if (isZh) {
      return switch (code) {
        ComposeRiskCode.privilegedContainer =>
          '服务「$serviceName」请求特权容器权限，等同于近乎完整的宿主机内核权限，仅对完全信任的工具勾选确认。',
        ComposeRiskCode.dangerousCapabilities =>
          '服务「$serviceName」申请了高危 Linux 内核能力$target，可能实现容器逃逸或绕过宿主机文件权限。',
        ComposeRiskCode.hostNamespaceSharing =>
          '服务「$serviceName」共享宿主机命名空间$target，容器进程可直接窥探或干预宿主机进程与共享内存。',
        ComposeRiskCode.unconfinedSecurityOpt =>
          '服务「$serviceName」禁用了安全隔离策略$target，显著放大内核漏洞利用与容器逃逸风险。',
        ComposeRiskCode.rawHostDevicePassthrough =>
          '服务「$serviceName」直接透传了宿主机底层硬件/磁盘设备$target，可能绕过 ZFS 直接读写物理介质或内存。',
        ComposeRiskCode.dockerSocketMount =>
          '服务「$serviceName」挂载了 /var/run/docker.sock，容器内进程可接管全部 Docker 容器与宿主机，请确认来源可信。',
        ComposeRiskCode.rootOrEtcHostMount =>
          '服务「$serviceName」挂载了宿主机系统路径$target，可能意外读取或篡改 TrueNAS 系统文件。',
        ComposeRiskCode.hostNetworkMode =>
          '服务「$serviceName」共享 NAS 宿主机网络栈，直接监听宿主机端口。',
        ComposeRiskCode.floatingLatestTag =>
          '服务「$serviceName」使用未锁定版本的镜像$target，重新拉取时可能发生跨版本行为变化。',
        ComposeRiskCode.explicitRootUser =>
          '服务「$serviceName」显式声明以 root 身份运行$target，若挂载共享空间建议改用 TrueNAS apps (568:568)。',
        ComposeRiskCode.weakDefaultPassword =>
          '服务「$serviceName」的环境变量$target 使用了常见弱默认密码，部署后请立即修改。',
        ComposeRiskCode.reservedTrueNasPort =>
          '服务「$serviceName」映射了低位特权端口 (<1024) 或 TrueNAS 系统保留端口$target（可能与 WebUI / SSH / SMB 冲突或受限），已为你自动建议高位避让端口。',
      };
    }
    return switch (code) {
      ComposeRiskCode.privilegedContainer =>
        'Service "$serviceName" enables privileged mode (near-root host access). Only deploy if you fully trust this image.',
      ComposeRiskCode.dangerousCapabilities =>
        'Service "$serviceName" requests dangerous Linux capabilities$target, enabling container escape or host ACL bypass.',
      ComposeRiskCode.hostNamespaceSharing =>
        'Service "$serviceName" shares host namespace$target, exposing host processes or IPC memory to the container.',
      ComposeRiskCode.unconfinedSecurityOpt =>
        'Service "$serviceName" disables kernel confinement$target, increasing host escape exposure.',
      ComposeRiskCode.rawHostDevicePassthrough =>
        'Service "$serviceName" passes through sensitive raw host device$target, bypassing ZFS or exposing host memory.',
      ComposeRiskCode.dockerSocketMount =>
        'Service "$serviceName" mounts /var/run/docker.sock, giving the container full control over Docker on TrueNAS.',
      ComposeRiskCode.rootOrEtcHostMount =>
        'Service "$serviceName" mounts sensitive host OS path$target, which could expose or alter TrueNAS host files.',
      ComposeRiskCode.hostNetworkMode =>
        'Service "$serviceName" uses host networking and binds directly to NAS host ports.',
      ComposeRiskCode.floatingLatestTag =>
        'Service "$serviceName" uses an unpinned image tag$target; future pulls may introduce breaking changes.',
      ComposeRiskCode.explicitRootUser =>
        'Service "$serviceName" explicitly runs as root$target; consider switching to TrueNAS apps (568:568) when mounting Shared Spaces.',
      ComposeRiskCode.weakDefaultPassword =>
        'Service "$serviceName" defines a weak default password$target. Change it right after launch.',
      ComposeRiskCode.reservedTrueNasPort =>
        'Service "$serviceName" maps a privileged (<1024) or TrueNAS host-reserved port$target (WebUI/SSH/SMB). An unprivileged free port has been suggested.',
    };
  }
}

/// Detected non-`/mnt/` volume binding candidate (Rule 1).
class ComposeVolumeCandidate {
  const ComposeVolumeCandidate({
    required this.id,
    required this.serviceName,
    required this.volumeIndex,
    required this.originalSource,
    required this.resolvedSource,
    required this.containerTarget,
    required this.readOnly,
    required this.suggestedNamedVolume,
    required this.recommendedStrategy,
    required this.isAlreadyMntPath,
  });

  final String id;
  final String serviceName;
  final int volumeIndex;
  final String originalSource;
  final String resolvedSource;
  final String containerTarget;
  final bool readOnly;
  final String suggestedNamedVolume;
  final ComposeVolumeStrategy recommendedStrategy;
  final bool isAlreadyMntPath;
}

/// User decision for a single volume candidate.
class ComposeVolumeChoice {
  const ComposeVolumeChoice({
    required this.strategy,
    this.managedSpacePath,
  });

  final ComposeVolumeStrategy strategy;
  final String? managedSpacePath;
}

/// Detected published host port entry (Rule 2).
class ComposePortCandidate {
  const ComposePortCandidate({
    required this.id,
    required this.serviceName,
    required this.portIndex,
    required this.hostPort,
    required this.containerPort,
    this.protocol,
    required this.hasConflict,
    required this.suggestedPort,
  });

  final String id;
  final String serviceName;
  final int portIndex;
  final int hostPort;
  final String containerPort;
  final String? protocol;
  final bool hasConflict;
  final int suggestedPort;
}

/// Optional `x-casaos` application metadata extracted from a Compose file.
class CasaOsAppMetadata {
  const CasaOsAppMetadata({
    this.titleEn = '',
    this.titleZh = '',
    this.taglineEn = '',
    this.taglineZh = '',
    this.descriptionEn = '',
    this.descriptionZh = '',
    this.category = '',
    this.iconUrl = '',
    this.author = '',
    this.portMap = '',
    this.mainService = '',
  });

  final String titleEn;
  final String titleZh;
  final String taglineEn;
  final String taglineZh;
  final String descriptionEn;
  final String descriptionZh;
  final String category;
  final String iconUrl;
  final String author;
  final String portMap;
  final String mainService;

  String displayTitle({required bool isZh, String fallback = ''}) {
    if (isZh && titleZh.isNotEmpty) return titleZh;
    if (titleEn.isNotEmpty) return titleEn;
    if (titleZh.isNotEmpty) return titleZh;
    return fallback;
  }

  String displayTagline({required bool isZh}) {
    if (isZh && taglineZh.isNotEmpty) return taglineZh;
    if (taglineEn.isNotEmpty) return taglineEn;
    if (taglineZh.isNotEmpty) return taglineZh;
    if (isZh && descriptionZh.isNotEmpty) return descriptionZh;
    return descriptionEn;
  }
}

/// Full analysis result from running the 4-rule TrueNAS Compose Adapter + Linter.
class ComposeAnalysisResult {
  const ComposeAnalysisResult({
    required this.isValidYaml,
    this.parseError,
    this.suggestedAppName = '',
    this.serviceNames = const [],
    this.includedPaths = const [],
    this.volumeCandidates = const [],
    this.portCandidates = const [],
    this.hasNon568PermissionHint = false,
    this.detectedNon568Details = const [],
    this.unresolvedEnvPlaceholders = const [],
    this.risks = const [],
    this.casaOsMeta,
  });

  final bool isValidYaml;
  final String? parseError;
  final String suggestedAppName;
  final List<String> serviceNames;
  final List<String> includedPaths;
  final List<ComposeVolumeCandidate> volumeCandidates;
  final List<ComposePortCandidate> portCandidates;
  final bool hasNon568PermissionHint;
  final List<String> detectedNon568Details;
  final List<String> unresolvedEnvPlaceholders;
  final List<ComposeRiskFinding> risks;
  final CasaOsAppMetadata? casaOsMeta;

  bool get usesInclude => includedPaths.isNotEmpty;
  bool get hasHighRisk => risks.any((r) => r.isHigh);
  bool get hasMediumRisk =>
      risks.any((r) => r.severity == ComposeRiskSeverity.medium);
  bool get hasPortConflicts => portCandidates.any((p) => p.hasConflict);
  bool get hasNonMntVolumes =>
      volumeCandidates.any((v) => !v.isAlreadyMntPath);
}

/// Adapted TrueNAS-ready Docker Compose output + ACL mount list + Dry-Run plan.
class AdaptedComposeResult {
  const AdaptedComposeResult({
    required this.isValid,
    this.errorReason,
    this.sanitizedAppName = '',
    this.adaptedYaml = '',
    this.grantAclMountPaths = const [],
    this.unresolvedEnvPlaceholders = const [],
    this.risks = const [],
    this.primaryWebPort,
  });

  final bool isValid;
  final String? errorReason;
  final String sanitizedAppName;
  final String adaptedYaml;
  final List<String> grantAclMountPaths;
  final List<String> unresolvedEnvPlaceholders;
  final List<ComposeRiskFinding> risks;
  final int? primaryWebPort;

  bool get hasHighRisk => risks.any((r) => r.isHigh);
}

/// Universal 4-rule TrueNAS Docker Compose Adapter & Red/Yellow Security Linter.
///
/// Handles arbitrary standard `docker-compose.yml` AND `x-casaos` community
/// Compose manifests with zero per-app hardcoding:
///   1. Non-`/mnt/` host bind paths (incl. `$AppID`) -> Docker named volumes or PoolDeck `/mnt/` spaces
///   2. Host port collision check against `app.used_ports` with auto-suggested free ports
///   3. Optional `PUID`/`PGID` / `user` -> TrueNAS `apps (568:568)` + non-destructive NFSv4 ACL grant
///   4. Red/Yellow Security Linter (privileged, docker.sock, `/` or `/etc`, host network, `:latest`, root, weak passwords)
class ComposeAdapterAndLinter {
  const ComposeAdapterAndLinter();

  static final RegExp _validAppNameRegex =
      RegExp(r'^[a-z][a-z0-9-]{0,38}[a-z0-9]$|^[a-z]$');

  /// Matches either an escaped `$$` literal sequence (preserved verbatim for
  /// container runtime shell expansion) or a Compose variable interpolation
  /// (`${VAR}`, `${VAR:-default}`, `${VAR:?err}`, or `$VAR`).
  static final RegExp _composeVarRegex = RegExp(
    r'\$\$|\$\{([A-Za-z_][A-Za-z0-9_]*)(?:(:?[-+?])([^}]*))?\}|\$([A-Za-z_][A-Za-z0-9_]*)',
  );

  static const Set<String> _builtinComposeVars = {
    'AppID',
    'APP_ID',
    'TZ',
    'PUID',
    'PGID',
  };

  static const Set<String> _weakPasswords = {
    'admin',
    'password',
    '123456',
    '12345678',
    'changeme',
    'root',
    'qwerty',
    'casaos',
    'pass',
  };

  static const List<String> _userDataKeywords = [
    '/media',
    '/downloads',
    '/download',
    '/photos',
    '/pictures',
    '/movies',
    '/tv',
    '/music',
    '/books',
    '/library',
    '/files',
    '/data/media',
    '/data/downloads',
    '/data/gallery',
  ];

  /// Extracts optional `x-casaos` metadata from any Compose YAML map.
  static CasaOsAppMetadata? extractCasaOsMetadata(Map<String, dynamic> root) {
    final raw = root['x-casaos'];
    if (raw is! Map) return null;
    final meta = _toPlainMap(raw);
    String pickLang(dynamic field, List<String> keys) {
      if (field is String) return field.trim();
      if (field is Map) {
        for (final k in keys) {
          for (final e in field.entries) {
            if (e.key.toString().toLowerCase() == k.toLowerCase()) {
              final s = e.value?.toString().trim() ?? '';
              if (s.isNotEmpty) return s;
            }
          }
        }
        for (final v in field.values) {
          final s = v?.toString().trim() ?? '';
          if (s.isNotEmpty) return s;
        }
      }
      return '';
    }

    return CasaOsAppMetadata(
      titleEn: pickLang(meta['title'], ['en_us', 'en']),
      titleZh: pickLang(meta['title'], ['zh_cn', 'zh_hans', 'zh']),
      taglineEn: pickLang(meta['tagline'], ['en_us', 'en']),
      taglineZh: pickLang(meta['tagline'], ['zh_cn', 'zh_hans', 'zh']),
      descriptionEn: pickLang(meta['description'], ['en_us', 'en']),
      descriptionZh: pickLang(meta['description'], ['zh_cn', 'zh_hans', 'zh']),
      category: meta['category']?.toString().trim() ?? '',
      iconUrl: meta['icon']?.toString().trim() ?? '',
      author: meta['author']?.toString().trim() ?? '',
      portMap: meta['port_map']?.toString().trim() ?? '',
      mainService: meta['main']?.toString().trim() ?? '',
    );
  }

  /// Sanitizes an arbitrary store/folder name into a valid TrueNAS app name.
  static String sanitizeAppName(String raw) {
    var s = raw.trim().toLowerCase().replaceAll(RegExp(r'[^a-z0-9-]+'), '-');
    s = s.replaceAll(RegExp(r'-+'), '-').replaceAll(RegExp(r'^-+|-+$'), '');
    if (s.isEmpty) return 'custom-app';
    if (!RegExp(r'^[a-z]').hasMatch(s)) {
      s = 'app-$s';
    }
    if (s.length > 38) {
      s = s.substring(0, 38).replaceAll(RegExp(r'-+$'), '');
    }
    return s;
  }

  /// Analyzes arbitrary standard or `x-casaos` Docker Compose YAML against all 4 rules.
  ComposeAnalysisResult analyze(
    String rawYaml, {
    Set<int> usedPorts = const {},
    String? appNameHint,
  }) {
    final trimmed = rawYaml.trim();
    if (trimmed.isEmpty) {
      return const ComposeAnalysisResult(
        isValidYaml: false,
        parseError: 'Compose YAML cannot be empty.',
      );
    }

    dynamic decoded;
    try {
      decoded = loadYaml(trimmed);
    } catch (e) {
      return ComposeAnalysisResult(
        isValidYaml: false,
        parseError: 'Invalid YAML syntax: $e',
      );
    }
    if (decoded is! Map) {
      return const ComposeAnalysisResult(
        isValidYaml: false,
        parseError:
            'Top-level Compose YAML must be a mapping containing "services:" or "include:".',
      );
    }

    final root = _toPlainMap(decoded);
    final rawServices = root['services'];
    final hasServices = rawServices is Map && rawServices.isNotEmpty;
    final includedPaths = _extractIncludePaths(root['include']);
    final hasIncludes = includedPaths.isNotEmpty;
    if (!hasServices && !hasIncludes) {
      return const ComposeAnalysisResult(
        isValidYaml: false,
        parseError:
            'Compose YAML must declare at least one service under "services:" or at least one file under "include:".',
      );
    }
    final services = hasServices
        ? _toPlainMap(rawServices)
        : const <String, dynamic>{};
    final serviceNames = services.keys.toList();
    final casaOsMeta = extractCasaOsMetadata(root);
    final rawSuggested = appNameHint ??
        root['name']?.toString() ??
        (casaOsMeta?.mainService.isNotEmpty == true
            ? casaOsMeta!.mainService
            : serviceNames.isNotEmpty
                ? serviceNames.first
                : _inferAppNameFromIncludePaths(includedPaths));
    final suggestedName = sanitizeAppName(rawSuggested);

    final volumes = <ComposeVolumeCandidate>[];
    final ports = <ComposePortCandidate>[];
    final risks = <ComposeRiskFinding>[];
    final non568Details = <String>[];
    final unresolvedVars = <String>{};
    final reservedPorts = <int>{...usedPorts};
    final usedNamedVols = <String>{};
    final namedVolByResolvedSource = <String, String>{};

    // Security check on `include:` paths (flag sensitive OS directories or path traversal).
    for (final incPath in includedPaths) {
      final norm = incPath.replaceAll(r'\', '/').trim();
      final hasTraversal = norm.split('/').contains('..');
      if (hasTraversal || _isSensitiveHostRootPath(norm)) {
        risks.add(
          ComposeRiskFinding(
            code: ComposeRiskCode.rootOrEtcHostMount,
            severity: ComposeRiskSeverity.high,
            serviceName: 'include',
            detail: norm,
          ),
        );
      }
    }

    for (final entry in services.entries) {
      final svcName = entry.key;
      final svc = entry.value is Map ? _toPlainMap(entry.value as Map) : const <String, dynamic>{};

      // Scan service definition (excluding x-casaos metadata) for unresolved
      // custom Compose placeholders like `${OPENAI_ACCESS_TOKEN}` or `$API_KEY`.
      _collectUnresolvedPlaceholders(svc, unresolvedVars);

      // --- Rule 4 (Security: privileged, cap_add, host namespaces, security_opt, devices, network_mode, image, user, env) ---
      final rawPriv = svc['privileged'];
      final isPrivileged = rawPriv == true ||
          (rawPriv is String &&
              const {'true', 'yes', '1'}.contains(rawPriv.trim().toLowerCase()));
      if (isPrivileged) {
        risks.add(
          ComposeRiskFinding(
            code: ComposeRiskCode.privilegedContainer,
            severity: ComposeRiskSeverity.high,
            serviceName: svcName,
          ),
        );
      }

      // Dangerous Linux capabilities (`cap_add`)
      const escapeCaps = <String>{
        'ALL',
        'SYS_ADMIN',
        'SYS_PTRACE',
        'SYS_MODULE',
        'DAC_OVERRIDE',
        'DAC_READ_SEARCH',
        'SYS_RAWIO',
        'NET_ADMIN',
        'BPF',
      };
      final rawCapAdd = svc['cap_add'];
      if (rawCapAdd is List) {
        final flaggedCaps = <String>[];
        for (final c in rawCapAdd) {
          final norm = c.toString().trim().toUpperCase().replaceFirst('CAP_', '');
          if (escapeCaps.contains(norm)) flaggedCaps.add(norm);
        }
        if (flaggedCaps.isNotEmpty) {
          risks.add(
            ComposeRiskFinding(
              code: ComposeRiskCode.dangerousCapabilities,
              severity: ComposeRiskSeverity.high,
              serviceName: svcName,
              detail: flaggedCaps.join(', '),
            ),
          );
        }
      }

      // Shared host kernel namespaces (`pid: host`, `ipc: host`, `uts: host`, `userns_mode: host`)
      final hostNamespaces = <String>[];
      for (final nsKey in const ['pid', 'ipc', 'uts', 'userns_mode']) {
        final v = svc[nsKey]?.toString().trim().toLowerCase() ?? '';
        if (v == 'host') hostNamespaces.add('$nsKey: host');
      }
      if (hostNamespaces.isNotEmpty) {
        risks.add(
          ComposeRiskFinding(
            code: ComposeRiskCode.hostNamespaceSharing,
            severity: ComposeRiskSeverity.high,
            serviceName: svcName,
            detail: hostNamespaces.join(', '),
          ),
        );
      }

      // Disabled security confinement (`security_opt: [seccomp:unconfined, apparmor:unconfined]`)
      final rawSecOpt = svc['security_opt'];
      if (rawSecOpt is List) {
        final unconfined = <String>[];
        for (final opt in rawSecOpt) {
          final s = opt.toString().trim().toLowerCase();
          if (s.contains('seccomp:unconfined') ||
              s.contains('seccomp=unconfined') ||
              s.contains('apparmor:unconfined') ||
              s.contains('apparmor=unconfined') ||
              s.contains('label:disable') ||
              s.contains('label=disable')) {
            unconfined.add(opt.toString().trim());
          }
        }
        if (unconfined.isNotEmpty) {
          risks.add(
            ComposeRiskFinding(
              code: ComposeRiskCode.unconfinedSecurityOpt,
              severity: ComposeRiskSeverity.high,
              serviceName: svcName,
              detail: unconfined.join(', '),
            ),
          );
        }
      }

      // Raw sensitive host block/memory device passthrough (`devices`)
      final rawDevices = svc['devices'];
      if (rawDevices is List) {
        final riskyDevs = <String>[];
        for (final d in rawDevices) {
          final devStr = d.toString().trim();
          final hostDev = devStr.split(':').first.trim().toLowerCase();
          if (hostDev == '/dev' ||
              hostDev.startsWith('/dev/sd') ||
              hostDev.startsWith('/dev/nvme') ||
              hostDev.startsWith('/dev/hd') ||
              hostDev.startsWith('/dev/vd') ||
              hostDev == '/dev/mem' ||
              hostDev == '/dev/kmem' ||
              hostDev == '/dev/port' ||
              hostDev == '/dev/zfs') {
            riskyDevs.add(devStr);
          }
        }
        if (riskyDevs.isNotEmpty) {
          risks.add(
            ComposeRiskFinding(
              code: ComposeRiskCode.rawHostDevicePassthrough,
              severity: ComposeRiskSeverity.high,
              serviceName: svcName,
              detail: riskyDevs.join(', '),
            ),
          );
        }
      }

      final netMode = svc['network_mode']?.toString().trim().toLowerCase() ?? '';
      if (netMode == 'host') {
        risks.add(
          ComposeRiskFinding(
            code: ComposeRiskCode.hostNetworkMode,
            severity: ComposeRiskSeverity.medium,
            serviceName: svcName,
          ),
        );
      }

      final image = svc['image']?.toString().trim() ?? '';
      if (image.isNotEmpty) {
        final lastPart = image.split('/').last;
        if (!lastPart.contains(':') || lastPart.endsWith(':latest')) {
          risks.add(
            ComposeRiskFinding(
              code: ComposeRiskCode.floatingLatestTag,
              severity: ComposeRiskSeverity.medium,
              serviceName: svcName,
              detail: image,
            ),
          );
        }
      }

      // Check `user:`
      final userRaw = svc['user']?.toString().trim() ?? '';
      if (userRaw.isNotEmpty) {
        if (userRaw == '0' ||
            userRaw.startsWith('0:') ||
            userRaw.toLowerCase() == 'root' ||
            userRaw.toLowerCase().startsWith('root:')) {
          risks.add(
            ComposeRiskFinding(
              code: ComposeRiskCode.explicitRootUser,
              severity: ComposeRiskSeverity.medium,
              serviceName: svcName,
              detail: 'user: $userRaw',
            ),
          );
        }
        if (userRaw != '568' && userRaw != '568:568') {
          non568Details.add('$svcName: user=$userRaw');
        }
      }

      // Check `environment:` for PUID/PGID and weak passwords
      final envMap = _parseEnvMap(svc['environment']);
      final puid = envMap['PUID']?.trim();
      final pgid = envMap['PGID']?.trim();
      if ((puid != null && puid.isNotEmpty && puid != '568') ||
          (pgid != null && pgid.isNotEmpty && pgid != '568')) {
        non568Details.add('$svcName: PUID=${puid ?? '-'}, PGID=${pgid ?? '-'}');
      }
      for (final envEntry in envMap.entries) {
        final kUpper = envEntry.key.toUpperCase();
        final vLower = envEntry.value.trim().toLowerCase();
        if (vLower.isNotEmpty &&
            (kUpper.contains('PASS') ||
                kUpper.contains('SECRET') ||
                kUpper.contains('TOKEN')) &&
            _weakPasswords.contains(vLower)) {
          risks.add(
            ComposeRiskFinding(
              code: ComposeRiskCode.weakDefaultPassword,
              severity: ComposeRiskSeverity.medium,
              serviceName: svcName,
              detail: envEntry.key,
            ),
          );
        }
      }

      // --- Rule 1 (Volumes) + Rule 4 (docker.sock / sensitive host paths) ---
      final rawVols = svc['volumes'];
      if (rawVols is List) {
        for (var i = 0; i < rawVols.length; i++) {
          final parsed = _parseVolumeItem(rawVols[i]);
          if (parsed == null) continue;
          final resolvedSrc = _substituteAppId(parsed.source, suggestedName);

          if (_isDockerSock(resolvedSrc)) {
            risks.add(
              ComposeRiskFinding(
                code: ComposeRiskCode.dockerSocketMount,
                severity: ComposeRiskSeverity.high,
                serviceName: svcName,
                detail: resolvedSrc,
              ),
            );
            continue;
          }

          if (_isSensitiveHostRootPath(resolvedSrc)) {
            risks.add(
              ComposeRiskFinding(
                code: ComposeRiskCode.rootOrEtcHostMount,
                severity: ComposeRiskSeverity.high,
                serviceName: svcName,
                detail: resolvedSrc,
              ),
            );
            continue;
          }

          if (_isSystemSafeWhitelist(resolvedSrc) || !_isHostBindPath(resolvedSrc)) {
            continue;
          }

          final isMnt = resolvedSrc.startsWith('/mnt/');
          final baseVolName = namedVolByResolvedSource.putIfAbsent(
            resolvedSrc,
            () => _buildNamedVolumeName(
              suggestedName,
              parsed.target,
              usedNamedVols,
            ),
          );
          final lowerBoth =
              '${resolvedSrc.toLowerCase()} ${parsed.target.toLowerCase()}';
          final looksLikeUserData =
              _userDataKeywords.any((kw) => lowerBoth.contains(kw));
          final recStrategy = isMnt
              ? ComposeVolumeStrategy.keepOriginal
              : (looksLikeUserData
                  ? ComposeVolumeStrategy.managedSpace
                  : ComposeVolumeStrategy.namedVolume);

          volumes.add(
            ComposeVolumeCandidate(
              id: '$svcName:$i',
              serviceName: svcName,
              volumeIndex: i,
              originalSource: parsed.source,
              resolvedSource: resolvedSrc,
              containerTarget: parsed.target,
              readOnly: parsed.readOnly,
              suggestedNamedVolume: baseVolName,
              recommendedStrategy: recStrategy,
              isAlreadyMntPath: isMnt,
            ),
          );
        }
      }

      // --- Rule 2 (Ports) ---
      // Ports < 1024 are privileged on TrueNAS SCALE (and rejected by adapt()'s
      // 1024..65535 policy); 5353 is reserved for mDNS. Auto-remap all of them
      // to intuitive unprivileged host ports >= 1024.
      const trueNasReservedPorts = {22, 53, 80, 139, 443, 445, 5353};
      final rawPorts = svc['ports'];
      if (rawPorts is List) {
        for (var i = 0; i < rawPorts.length; i++) {
          final parsed = _parsePortItem(rawPorts[i]);
          if (parsed == null || parsed.hostPort == null) continue;
          final hp = parsed.hostPort!;
          final isPrivilegedOrReserved =
              hp < 1024 || trueNasReservedPorts.contains(hp);
          final conflict = reservedPorts.contains(hp) || isPrivilegedOrReserved;
          final rawSuggestion = isPrivilegedOrReserved
              ? (hp == 80 ? 8080 : (hp == 443 ? 8443 : hp + 8000))
              : hp;
          final baseSuggestion = rawSuggestion < 1024
              ? 8080
              : (rawSuggestion > 65535 ? 18080 : rawSuggestion);
          final suggested =
              conflict ? _nextFreePort(baseSuggestion, reservedPorts) : hp;
          if (isPrivilegedOrReserved) {
            risks.add(
              ComposeRiskFinding(
                code: ComposeRiskCode.reservedTrueNasPort,
                severity: ComposeRiskSeverity.medium,
                serviceName: svcName,
                detail: ':$hp → :$suggested',
              ),
            );
          }
          reservedPorts.add(suggested);
          ports.add(
            ComposePortCandidate(
              id: '$svcName:$i',
              serviceName: svcName,
              portIndex: i,
              hostPort: hp,
              containerPort: parsed.containerPort,
              protocol: parsed.protocol,
              hasConflict: conflict,
              suggestedPort: suggested,
            ),
          );
        }
      }
    }

    return ComposeAnalysisResult(
      isValidYaml: true,
      suggestedAppName: suggestedName,
      serviceNames: serviceNames,
      includedPaths: includedPaths,
      volumeCandidates: volumes,
      portCandidates: ports,
      hasNon568PermissionHint: non568Details.isNotEmpty,
      detectedNon568Details: non568Details,
      unresolvedEnvPlaceholders: unresolvedVars.toList(growable: false),
      risks: risks,
      casaOsMeta: casaOsMeta,
    );
  }

  /// Applies user choices for all 4 rules and emits clean TrueNAS Custom Compose YAML.
  AdaptedComposeResult adapt({
    required String rawYaml,
    required String appName,
    Set<int> usedPorts = const {},
    Map<String, ComposeVolumeChoice> volumeChoices = const {},
    Map<String, int> portOverrides = const {},
    bool convertPermissionsToApps568 = false,
    String timezone = 'Asia/Shanghai',
  }) {
    final cleanName = appName.trim().toLowerCase();
    if (cleanName.isEmpty || !_validAppNameRegex.hasMatch(cleanName)) {
      return const AdaptedComposeResult(
        isValid: false,
        errorReason:
            'App name must be lowercase letters, numbers, and hyphens starting with a letter.',
      );
    }

    final analysis = analyze(
      rawYaml,
      usedPorts: usedPorts,
      appNameHint: cleanName,
    );
    if (!analysis.isValidYaml) {
      return AdaptedComposeResult(
        isValid: false,
        errorReason: analysis.parseError ?? 'Invalid Compose YAML.',
      );
    }

    final root = _toPlainMap(loadYaml(rawYaml) as Map);
    // Drop CasaOS-only root metadata so TrueNAS middleware gets clean Compose v2.
    root.remove('x-casaos');
    root.remove('name');

    final rawServices = root['services'];
    final hasServices = rawServices is Map && rawServices.isNotEmpty;
    final services = hasServices
        ? _toPlainMap(rawServices)
        : <String, dynamic>{};
    final topVolumes = root['volumes'] is Map
        ? _toPlainMap(root['volumes'] as Map)
        : <String, dynamic>{};
    final aclPaths = <String>[];
    final volById = {for (final v in analysis.volumeCandidates) v.id: v};
    final portById = {for (final p in analysis.portCandidates) p.id: p};
    int? primaryWebPort;

    // Detect intra-stack `network_mode: container:<name>` dependencies so we can
    // safely drop standalone hardcoded `container_name:` (avoiding multi-instance
    // name collisions on TrueNAS) while scoping referenced sidecar names cleanly.
    final referencedContainerNames = <String>{};
    for (final svcVal in services.values) {
      if (svcVal is! Map) continue;
      final nm = svcVal['network_mode']?.toString().trim() ?? '';
      if (nm.toLowerCase().startsWith('container:')) {
        final target = nm.substring('container:'.length).trim();
        if (target.isNotEmpty) {
          referencedContainerNames.add(target);
        }
      }
    }
    final containerNameRemap = <String, String>{};
    for (final svcVal in services.values) {
      if (svcVal is! Map) continue;
      final rawCn = svcVal['container_name']?.toString().trim() ?? '';
      if (rawCn.isEmpty) continue;
      final resolvedCn = _substituteBuiltinVars(
        rawCn,
        appId: cleanName,
        timezone: timezone,
      );
      if (referencedContainerNames.contains(rawCn) ||
          referencedContainerNames.contains(resolvedCn)) {
        final scoped = (resolvedCn == cleanName ||
                resolvedCn.startsWith('$cleanName-'))
            ? resolvedCn
            : '$cleanName-$resolvedCn';
        containerNameRemap[rawCn] = scoped;
        containerNameRemap[resolvedCn] = scoped;
      }
    }

    // Validate & apply volume choices (Rule 1)
    for (final svcEntry in services.entries) {
      final svcName = svcEntry.key;
      final svc = _toPlainMap(svcEntry.value as Map);
      svc.remove('x-casaos');

      // Strip hardcoded `container_name:` unless another service in this stack
      // targets it via `network_mode: container:<name>`, in which case scope it
      // under `$cleanName-` to preserve sidecar wiring without collisions.
      if (svc.containsKey('container_name')) {
        final rawCn = svc['container_name']?.toString().trim() ?? '';
        final resolvedCn = _substituteBuiltinVars(
          rawCn,
          appId: cleanName,
          timezone: timezone,
        );
        final remapped =
            containerNameRemap[rawCn] ?? containerNameRemap[resolvedCn];
        if (remapped != null) {
          svc['container_name'] = remapped;
        } else {
          svc.remove('container_name');
        }
      }
      if (svc['network_mode'] is String) {
        final nm = (svc['network_mode'] as String).trim();
        if (nm.toLowerCase().startsWith('container:')) {
          final target = nm.substring('container:'.length).trim();
          final remapped = containerNameRemap[target];
          if (remapped != null) {
            svc['network_mode'] = 'container:$remapped';
          }
        }
      }

      final rawVols = svc['volumes'];
      if (rawVols is List) {
        final newVols = <dynamic>[];
        for (var i = 0; i < rawVols.length; i++) {
          final id = '$svcName:$i';
          final cand = volById[id];
          if (cand == null) {
            newVols.add(
              _substituteInVolumeRaw(rawVols[i], cleanName, timezone),
            );
            continue;
          }
          final choice = volumeChoices[id] ??
              ComposeVolumeChoice(
                strategy: cand.isAlreadyMntPath
                    ? ComposeVolumeStrategy.keepOriginal
                    : ComposeVolumeStrategy.namedVolume,
              );

          String finalSource;
          switch (choice.strategy) {
            case ComposeVolumeStrategy.namedVolume:
              final volName = cand.suggestedNamedVolume;
              finalSource = volName;
              topVolumes.putIfAbsent(volName, () => null);
            case ComposeVolumeStrategy.managedSpace:
              final mp = (choice.managedSpacePath ?? '').trim();
              if (!DatasetWritePolicy.isSafeMntPath(mp)) {
                return AdaptedComposeResult(
                  isValid: false,
                  errorReason:
                      'Mount path for "${cand.containerTarget}" must start with /mnt/ and cannot contain "..".',
                );
              }
              finalSource = mp;
              if (!aclPaths.contains(mp)) aclPaths.add(mp);
            case ComposeVolumeStrategy.keepOriginal:
              final orig = _substituteAppId(cand.originalSource, cleanName);
              if (orig.startsWith('/mnt/') && !aclPaths.contains(orig)) {
                aclPaths.add(orig);
              }
              finalSource = orig;
          }

          final suffix = cand.readOnly ? ':ro' : '';
          newVols.add('$finalSource:${cand.containerTarget}$suffix');
        }
        svc['volumes'] = newVols;
      }

      // Validate & apply port overrides (Rule 2)
      final rawPorts = svc['ports'];
      if (rawPorts is List) {
        final newPorts = <dynamic>[];
        for (var i = 0; i < rawPorts.length; i++) {
          final id = '$svcName:$i';
          final cand = portById[id];
          if (cand == null) {
            newPorts.add(rawPorts[i]);
            continue;
          }
          final targetHostPort = portOverrides[id] ?? cand.suggestedPort;
          if (targetHostPort < 1024 || targetHostPort > 65535) {
            return const AdaptedComposeResult(
              isValid: false,
              errorReason: 'Host port must be between 1024 and 65535.',
            );
          }
          if (usedPorts.contains(targetHostPort)) {
            return AdaptedComposeResult(
              isValid: false,
              errorReason:
                  'Port $targetHostPort is already used by another TrueNAS app.',
            );
          }
          primaryWebPort ??= targetHostPort;
          final protoSuffix =
              (cand.protocol != null && cand.protocol!.isNotEmpty)
                  ? '/${cand.protocol}'
                  : '';
          newPorts.add('$targetHostPort:${cand.containerPort}$protoSuffix');
        }
        svc['ports'] = newPorts;
      }

      // Always resolve built-in placeholders (`$AppID`, `$TZ`, `$PUID`, `$PGID`)
      // while preserving escaped `$$` runtime shell variables, and optionally
      // override explicit non-568 numeric UID/GID to TrueNAS apps (568:568) (Rule 3).
      final rawEnv = svc['environment'];
      if (rawEnv is List) {
        final updatedEnv = <String>[];
        for (final item in rawEnv) {
          var line = _substituteBuiltinVars(
            item.toString(),
            appId: cleanName,
            timezone: timezone,
          );
          if (convertPermissionsToApps568) {
            if (line.startsWith('PUID=')) line = 'PUID=568';
            if (line.startsWith('PGID=')) line = 'PGID=568';
          }
          updatedEnv.add(line);
        }
        svc['environment'] = updatedEnv;
      } else if (rawEnv is Map) {
        final envMap = _toPlainMap(rawEnv);
        for (final k in envMap.keys.toList()) {
          if (envMap[k] is String) {
            envMap[k] = _substituteBuiltinVars(
              envMap[k] as String,
              appId: cleanName,
              timezone: timezone,
            );
          }
        }
        if (convertPermissionsToApps568) {
          if (envMap.containsKey('PUID')) envMap['PUID'] = '568';
          if (envMap.containsKey('PGID')) envMap['PGID'] = '568';
        }
        svc['environment'] = envMap;
      }

      if (svc.containsKey('user')) {
        if (convertPermissionsToApps568) {
          svc['user'] = '568:568';
        } else if (svc['user'] is String) {
          svc['user'] = _substituteBuiltinVars(
            svc['user'] as String,
            appId: cleanName,
            timezone: timezone,
          );
        }
      }

      for (final field in const [
        'command',
        'entrypoint',
        'labels',
        'hostname',
        'working_dir',
      ]) {
        if (svc.containsKey(field)) {
          svc[field] = _substituteBuiltinVarsInValue(
            svc[field],
            appId: cleanName,
            timezone: timezone,
          );
        }
      }

      services[svcName] = svc;
    }

    if (hasServices) {
      root['services'] = services;
    } else {
      root.remove('services');
    }
    if (topVolumes.isNotEmpty) {
      root['volumes'] = topVolumes;
    }

    final rendered = _emitYamlDocument(root);
    // Re-run security linter on final adapted YAML so warnings stay accurate!
    final finalAnalysis = analyze(rendered, usedPorts: usedPorts, appNameHint: cleanName);

    return AdaptedComposeResult(
      isValid: true,
      sanitizedAppName: cleanName,
      adaptedYaml: rendered,
      grantAclMountPaths: convertPermissionsToApps568 ? aclPaths : const [],
      unresolvedEnvPlaceholders: finalAnalysis.unresolvedEnvPlaceholders,
      risks: finalAnalysis.risks,
      primaryWebPort: primaryWebPort,
    );
  }

  /// Builds a transparent Dry-Run ExecutionPlan for deploying the adapted Compose.
  ExecutionPlan buildDeployPlan({
    required AdaptedComposeResult adapted,
    String? displayTitle,
  }) {
    final label = (displayTitle != null && displayTitle.trim().isNotEmpty)
        ? displayTitle.trim()
        : adapted.sanitizedAppName;
    final steps = <ExecutionStep>[
      for (final p in adapted.grantAclMountPaths)
        ExecutionStep(
          plainTitle: 'Grant app service account (UID 568) access to $p',
          rpcMethod: 'filesystem.setacl',
          rpcParamsPreview: [
            {'path': p, 'uid': 568, 'perms': 'MODIFY'},
          ],
        ),
      ExecutionStep(
        plainTitle: 'Deploy adapted Custom Compose app "${adapted.sanitizedAppName}"',
        rpcMethod: 'app.create',
        rpcParamsPreview: [
          {
            'app_name': adapted.sanitizedAppName,
            'custom_app': true,
            'custom_compose_config_string': adapted.adaptedYaml,
          },
        ],
        isDestructive: adapted.hasHighRisk,
      ),
    ];

    final warnings = <String>[
      for (final r in adapted.risks)
        '${r.localizedTitle(isZh: false)}: ${r.localizedDescription(isZh: false)}',
    ];

    return ExecutionPlan(
      title: 'Deploy Custom Compose "$label"',
      summary:
          'Deploys your TrueNAS-adapted Docker Compose stack "${adapted.sanitizedAppName}" via official TrueNAS middleware.',
      steps: steps,
      warnings: warnings,
    );
  }

  // --- Internal Parsing & Clean YAML Emitter Helpers ---

  static Map<String, dynamic> _toPlainMap(Map raw) {
    final out = <String, dynamic>{};
    // Apply explicit keys first so they take precedence over YAML 1.1 merge
    // keys (`<<: *anchor` or `<<: [*a, *b]`), matching Docker Compose semantics.
    for (final entry in raw.entries) {
      final key = entry.key.toString();
      if (key == '<<') continue;
      out[key] = _toPlainValue(entry.value);
    }
    if (raw.containsKey('<<')) {
      final mergeVal = raw['<<'];
      void mergeMap(Map m) {
        final plain = _toPlainMap(m);
        for (final e in plain.entries) {
          out.putIfAbsent(e.key, () => e.value);
        }
      }

      if (mergeVal is Map) {
        mergeMap(mergeVal);
      } else if (mergeVal is List) {
        for (final item in mergeVal) {
          if (item is Map) mergeMap(item);
        }
      }
    }
    return out;
  }

  static dynamic _toPlainValue(dynamic value) {
    if (value is Map) return _toPlainMap(value);
    if (value is List) return value.map(_toPlainValue).toList();
    return value;
  }

  static Map<String, String> _parseEnvMap(dynamic rawEnv) {
    final out = <String, String>{};
    if (rawEnv is List) {
      for (final item in rawEnv) {
        final s = item.toString();
        final idx = s.indexOf('=');
        if (idx > 0) {
          out[s.substring(0, idx).trim()] = s.substring(idx + 1).trim();
        }
      }
    } else if (rawEnv is Map) {
      for (final e in rawEnv.entries) {
        out[e.key.toString().trim()] = e.value?.toString().trim() ?? '';
      }
    }
    return out;
  }

  static ({String source, String target, bool readOnly})? _parseVolumeItem(
    dynamic item,
  ) {
    if (item is String) {
      final parts = item.split(':');
      if (parts.length < 2) return null;
      final source = parts[0].trim();
      final target = parts[1].trim();
      final mode = parts.length >= 3 ? parts[2].trim().toLowerCase() : '';
      return (
        source: source,
        target: target,
        readOnly: mode.split(',').contains('ro'),
      );
    }
    if (item is Map) {
      final type = item['type']?.toString().toLowerCase() ?? 'bind';
      final src = item['source']?.toString().trim() ?? '';
      final dst = item['target']?.toString().trim() ?? '';
      if (src.isEmpty || dst.isEmpty) return null;
      if (type != 'bind' && !_isHostBindPath(src)) return null;
      return (
        source: src,
        target: dst,
        readOnly: item['read_only'] == true,
      );
    }
    return null;
  }

  static dynamic _substituteInVolumeRaw(
    dynamic item,
    String appId,
    String timezone,
  ) {
    if (item is String) {
      return _substituteBuiltinVars(item, appId: appId, timezone: timezone);
    }
    if (item is Map) {
      final m = _toPlainMap(item);
      if (m['source'] is String) {
        m['source'] = _substituteBuiltinVars(
          m['source'] as String,
          appId: appId,
          timezone: timezone,
        );
      }
      return m;
    }
    return item;
  }

  static ({int? hostPort, String containerPort, String? protocol})?
      _parsePortItem(dynamic item) {
    if (item is String || item is num) {
      var raw = item.toString().trim();
      String? proto;
      final slashIdx = raw.lastIndexOf('/');
      if (slashIdx > 0) {
        proto = raw.substring(slashIdx + 1).trim();
        raw = raw.substring(0, slashIdx);
      }
      final parts = raw.split(':');
      if (parts.length == 2) {
        final hp = int.tryParse(parts[0].trim());
        return (hostPort: hp, containerPort: parts[1].trim(), protocol: proto);
      }
      if (parts.length == 3) {
        final hp = int.tryParse(parts[1].trim());
        return (hostPort: hp, containerPort: parts[2].trim(), protocol: proto);
      }
      return null;
    }
    if (item is Map) {
      final pub = item['published'];
      final target = item['target']?.toString().trim() ?? '';
      if (target.isEmpty) return null;
      final hp = pub is num ? pub.toInt() : int.tryParse(pub?.toString() ?? '');
      return (
        hostPort: hp,
        containerPort: target,
        protocol: item['protocol']?.toString().trim(),
      );
    }
    return null;
  }

  static String _substituteAppId(String input, String appId) {
    if (!input.contains(r'$')) return input;
    return input.replaceAllMapped(_composeVarRegex, (m) {
      final full = m.group(0)!;
      if (full == r'$$') return r'$$';
      final name = m.group(1) ?? m.group(4);
      if (name == 'AppID' || name == 'APP_ID') return appId;
      return full;
    });
  }

  static String _substituteBuiltinVars(
    String input, {
    required String appId,
    required String timezone,
  }) {
    if (!input.contains(r'$')) return input;
    return input.replaceAllMapped(_composeVarRegex, (m) {
      final full = m.group(0)!;
      if (full == r'$$') return r'$$';
      final name = m.group(1) ?? m.group(4);
      if (name == null) return full;
      return switch (name) {
        'AppID' || 'APP_ID' => appId,
        'TZ' => timezone,
        'PUID' || 'PGID' => '568',
        _ => full,
      };
    });
  }

  static dynamic _substituteBuiltinVarsInValue(
    dynamic value, {
    required String appId,
    required String timezone,
  }) {
    if (value is String) {
      return _substituteBuiltinVars(value, appId: appId, timezone: timezone);
    }
    if (value is List) {
      return value
          .map(
            (e) => _substituteBuiltinVarsInValue(
              e,
              appId: appId,
              timezone: timezone,
            ),
          )
          .toList();
    }
    if (value is Map) {
      final out = <String, dynamic>{};
      for (final e in value.entries) {
        out[e.key.toString()] = _substituteBuiltinVarsInValue(
          e.value,
          appId: appId,
          timezone: timezone,
        );
      }
      return out;
    }
    return value;
  }

  static void _collectUnresolvedPlaceholders(
    dynamic value,
    Set<String> out,
  ) {
    if (value is String) {
      if (!value.contains(r'$')) return;
      for (final m in _composeVarRegex.allMatches(value)) {
        if (m.group(0) == r'$$') continue;
        final name = m.group(1) ?? m.group(4);
        if (name == null || _builtinComposeVars.contains(name)) continue;
        final op = m.group(2);
        // Docker Compose `${VAR:-default}` / `${VAR-default}` already has a
        // fallback value and will not silently expand to an unexpected empty string.
        if (op == ':-' || op == '-') continue;
        out.add(name);
      }
      return;
    }
    if (value is List) {
      for (final item in value) {
        _collectUnresolvedPlaceholders(item, out);
      }
      return;
    }
    if (value is Map) {
      for (final entry in value.entries) {
        final key = entry.key.toString();
        if (key == 'x-casaos') continue;
        _collectUnresolvedPlaceholders(entry.value, out);
      }
    }
  }

  static bool _isHostBindPath(String source) =>
      source.startsWith('/') || source.startsWith('./') || source.startsWith('~/');

  static bool _isDockerSock(String path) =>
      path == '/var/run/docker.sock' || path.endsWith('/docker.sock');

  static bool _isSensitiveHostRootPath(String path) {
    final norm = path.endsWith('/') && path.length > 1
        ? path.substring(0, path.length - 1)
        : path;
    if (norm == '/' || norm == '/etc' || norm == '/boot' || norm == '/root') {
      return true;
    }
    if (norm.startsWith('/etc/') &&
        norm != '/etc/localtime' &&
        norm != '/etc/timezone') {
      return true;
    }
    return false;
  }

  static bool _isSystemSafeWhitelist(String path) {
    return path == '/etc/localtime' ||
        path == '/etc/timezone' ||
        path.startsWith('/dev/') ||
        path == '/dev' ||
        path.startsWith('/sys/') ||
        path.startsWith('/proc/') ||
        path.startsWith('/run/');
  }

  static String _buildNamedVolumeName(
    String appName,
    String containerTarget,
    Set<String> usedNames,
  ) {
    final segs = containerTarget
        .split('/')
        .map((s) => s.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'), ''))
        .where((s) => s.isNotEmpty)
        .toList();
    final suffix = segs.isNotEmpty ? segs.last : 'data';
    var base = '${appName}_$suffix';
    var cand = base;
    var n = 2;
    while (!usedNames.add(cand)) {
      cand = '${base}_$n';
      n++;
    }
    return cand;
  }

  static int _nextFreePort(int preferred, Set<int> reserved) {
    var cand = preferred;
    while (reserved.contains(cand) && cand < 65000) {
      cand++;
    }
    return cand;
  }

  /// Renders any Dart Map structure into clean, deterministic Compose YAML.
  static String renderYamlMap(Map<String, dynamic> root) {
    final buf = StringBuffer();
    _writeMap(buf, root, 0);
    return buf.toString();
  }

  /// Builds a transparent Dry-Run preview for updating an existing Custom
  /// Compose app via official TrueNAS `app.update`.
  ExecutionPlan buildUpdateCustomComposePlan({
    required String appName,
    required String composeYaml,
    List<ComposeRiskFinding> risks = const [],
  }) {
    final warnings = <String>[
      for (final r in risks) '${r.localizedTitle(isZh: false)}: ${r.detail}',
      'Updating "$appName" will recreate its containers using the new Compose YAML (persistent volumes stay intact).',
    ];
    return ExecutionPlan(
      title: 'Update Custom Compose: $appName',
      summary: 'Apply edited Compose YAML to "$appName" via official TrueNAS app.update',
      steps: [
        ExecutionStep(
          plainTitle: 'Update Docker Compose configuration and redeploy "$appName"',
          rpcMethod: 'app.update',
          rpcParamsPreview: [
            appName,
            {'custom_compose_config_string': composeYaml},
          ],
          isDestructive: risks.any((r) => r.isHigh),
        ),
      ],
      warnings: warnings,
    );
  }

  static String _emitYamlDocument(Map<String, dynamic> root) {
    final buf = StringBuffer('# adapted-by: pooldeck (TrueNAS Compose Adapter)\n');
    _writeMap(buf, root, 0);
    return buf.toString();
  }

  static void _writeMap(StringBuffer buf, Map<String, dynamic> map, int indent) {
    final pad = '  ' * indent;
    for (final entry in map.entries) {
      final k = entry.key;
      final v = entry.value;
      if (v == null) {
        buf.writeln('$pad$k:');
      } else if (v is Map) {
        final plain = _toPlainMap(v);
        if (plain.isEmpty) {
          buf.writeln('$pad$k: {}');
        } else {
          buf.writeln('$pad$k:');
          _writeMap(buf, plain, indent + 1);
        }
      } else if (v is List) {
        if (v.isEmpty) {
          buf.writeln('$pad$k: []');
        } else {
          buf.writeln('$pad$k:');
          _writeList(buf, v, indent + 1);
        }
      } else {
        buf.writeln('$pad$k: ${_formatScalar(v)}');
      }
    }
  }

  static void _writeList(StringBuffer buf, List<dynamic> list, int indent) {
    final pad = '  ' * indent;
    for (final item in list) {
      if (item is Map) {
        final plain = _toPlainMap(item);
        if (plain.isEmpty) {
          buf.writeln('$pad- {}');
        } else {
          final entries = plain.entries.toList();
          final first = entries.first;
          if (first.value is Map || first.value is List) {
            buf.writeln('$pad- ${first.key}:');
            if (first.value is Map) {
              _writeMap(buf, _toPlainMap(first.value as Map), indent + 2);
            } else {
              _writeList(buf, first.value as List, indent + 2);
            }
          } else {
            buf.writeln('$pad- ${first.key}: ${_formatScalar(first.value)}');
          }
          if (entries.length > 1) {
            final rest = Map<String, dynamic>.fromEntries(entries.skip(1));
            _writeMap(buf, rest, indent + 1);
          }
        }
      } else if (item is List) {
        buf.writeln('$pad- [${item.map(_formatScalar).join(', ')}]');
      } else {
        buf.writeln('$pad- ${_formatScalar(item)}');
      }
    }
  }

  static List<String> _extractIncludePaths(dynamic rawInclude) {
    if (rawInclude is! List) return const [];
    final paths = <String>[];
    for (final item in rawInclude) {
      if (item is String) {
        final s = item.trim();
        if (s.isNotEmpty) paths.add(s);
      } else if (item is Map) {
        final rawPath = item['path'];
        if (rawPath is String) {
          final s = rawPath.trim();
          if (s.isNotEmpty) paths.add(s);
        } else if (rawPath is List) {
          for (final p in rawPath) {
            final s = p?.toString().trim() ?? '';
            if (s.isNotEmpty) paths.add(s);
          }
        }
      }
    }
    return paths;
  }

  static String _inferAppNameFromIncludePaths(List<String> includedPaths) {
    if (includedPaths.isEmpty) return 'custom-stack';
    final segs = includedPaths.first
        .replaceAll(r'\', '/')
        .split('/')
        .where((s) => s.isNotEmpty)
        .toList();
    if (segs.isEmpty) return 'custom-stack';
    final file = segs.last.toLowerCase();
    final stem = file.replaceFirst(RegExp(r'\.(ya?ml)$'), '');
    if (stem != 'docker-compose' && stem != 'compose' && stem.isNotEmpty) {
      return stem;
    }
    if (segs.length >= 2) {
      return segs[segs.length - 2];
    }
    return 'custom-stack';
  }

  static String _formatScalar(dynamic value) {
    if (value == null) return 'null';
    if (value is bool || value is num) return value.toString();
    final s = value.toString();
    if (s.isEmpty) return '""';
    final needsQuote = s.contains(':') ||
        s.contains('#') ||
        s.contains('"') ||
        s.contains("'") ||
        s.contains('\n') ||
        s.startsWith(' ') ||
        s.endsWith(' ') ||
        s.startsWith('{') ||
        s.startsWith('[') ||
        s.startsWith('*') ||
        s.startsWith('&') ||
        s.startsWith('!') ||
        s == 'true' ||
        s == 'false' ||
        s == 'null' ||
        num.tryParse(s) != null;
    if (!needsQuote) return s;
    final escaped = s
        .replaceAll(r'\', r'\\')
        .replaceAll('"', r'\"')
        .replaceAll('\n', r'\n');
    return '"$escaped"';
  }
}
