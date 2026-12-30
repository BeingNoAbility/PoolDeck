import 'package:pooldeck/domain/guardrails/dataset_write_policy.dart';
import 'package:pooldeck/domain/guardrails/host_path_security_policy.dart';
import 'package:pooldeck/domain/use_cases/compose_adapter_and_linter.dart';
import 'package:yaml/yaml.dart';

extension ComposeAdapterAnalyzer on ComposeAdapterAndLinter {
  ComposeAnalysisResult analyzeComposeYaml(
    String rawYaml, {
    required Set<int> usedPorts,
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

    final Map<String, dynamic> root;
    try {
      root = ComposeAdapterAndLinter.toPlainMap(decoded);
    } on YamlBudgetExceededException catch (e) {
      return ComposeAnalysisResult(isValidYaml: false, parseError: e.message);
    }
    final rawServices = root['services'];
    final hasServices = rawServices is Map && rawServices.isNotEmpty;
    final includedPaths =
        ComposeAdapterAndLinter.extractIncludePaths(root['include']);
    if (!hasServices && includedPaths.isEmpty) {
      return const ComposeAnalysisResult(
        isValidYaml: false,
        parseError:
            'Compose YAML must declare at least one service under "services:" or at least one file under "include:".',
      );
    }
    final services = hasServices
        ? ComposeAdapterAndLinter.toPlainMap(rawServices)
        : const <String, dynamic>{};
    final serviceNames = services.keys.toList();
    final casaOsMeta = ComposeAdapterAndLinter.extractCasaOsMetadata(root);
    final rawSuggested = appNameHint ??
        root['name']?.toString() ??
        (casaOsMeta?.mainService.isNotEmpty == true
            ? casaOsMeta!.mainService
            : serviceNames.isNotEmpty
                ? serviceNames.first
                : ComposeAdapterAndLinter.inferAppNameFromIncludePaths(
                    includedPaths,
                  ));
    final suggestedName = ComposeAdapterAndLinter.sanitizeAppName(rawSuggested);

    final volumes = <ComposeVolumeCandidate>[];
    final ports = <ComposePortCandidate>[];
    final risks = <ComposeRiskFinding>[];
    final non568Details = <String>[];
    final unresolvedVars = <String>{};
    final reservedPorts = <int>{...usedPorts};
    final usedNamedVols = <String>{};
    final namedVolByResolvedSource = <String, String>{};

    _auditTopLevelResources(root, includedPaths, risks);

    for (final entry in services.entries) {
      final svcName = entry.key;
      final svc = entry.value is Map
          ? ComposeAdapterAndLinter.toPlainMap(entry.value as Map)
          : const <String, dynamic>{};
      ComposeAdapterAndLinter.collectUnresolvedPlaceholders(svc, unresolvedVars);
      _auditServiceSecurity(svcName, svc, risks);
      _auditServiceEnvAndUser(svcName, svc, risks, non568Details);
      _auditServiceVolumes(
        svcName: svcName,
        svc: svc,
        suggestedName: suggestedName,
        risks: risks,
        volumes: volumes,
        usedNamedVols: usedNamedVols,
        namedVolByResolvedSource: namedVolByResolvedSource,
      );
      _auditServicePorts(
        svcName: svcName,
        svc: svc,
        reservedPorts: reservedPorts,
        risks: risks,
        ports: ports,
      );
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

  void _auditHostFileRef({
    required String owner,
    required String rawPath,
    required bool flagAllNonMnt,
    required List<ComposeRiskFinding> risks,
  }) {
    final trimmedPath = rawPath.trim();
    if (trimmedPath.isEmpty) return;
    final expanded =
        ComposeAdapterAndLinter.expandVarDefaultsForAudit(trimmedPath);
    final norm = expanded.replaceAll(r'\', '/');
    final posixNorm = norm.startsWith('/')
        ? HostPathSecurityPolicy.normalizePosixPath(norm)
        : norm;
    final hasVar =
        ComposeAdapterAndLinter.containsNonBuiltinComposeVar(trimmedPath);
    if (ComposeAdapterAndLinter.isDockerSock(posixNorm)) {
      risks.add(ComposeRiskFinding(
        code: ComposeRiskCode.dockerSocketMount,
        severity: ComposeRiskSeverity.high,
        serviceName: owner,
        detail: trimmedPath,
      ));
    } else if (HostPathSecurityPolicy.isDangerousHostDevicePath(posixNorm)) {
      risks.add(ComposeRiskFinding(
        code: ComposeRiskCode.rawHostDevicePassthrough,
        severity: ComposeRiskSeverity.high,
        serviceName: owner,
        detail: trimmedPath,
      ));
    } else if (ComposeAdapterAndLinter.isSensitiveHostRootPath(posixNorm) ||
        ComposeAdapterAndLinter.isRelativeOrTraversalBindPath(trimmedPath) ||
        hasVar ||
        (flagAllNonMnt && !DatasetWritePolicy.isSafeMntPath(posixNorm))) {
      risks.add(ComposeRiskFinding(
        code: ComposeRiskCode.rootOrEtcHostMount,
        severity: ComposeRiskSeverity.high,
        serviceName: owner,
        detail: trimmedPath,
      ));
    }
  }

  void _auditTopLevelResources(
    Map<String, dynamic> root,
    List<String> includedPaths,
    List<ComposeRiskFinding> risks,
  ) {
    for (final incPath in includedPaths) {
      final norm = incPath.replaceAll(r'\', '/').trim();
      final expanded = ComposeAdapterAndLinter.expandVarDefaultsForAudit(norm);
      final posixNorm = expanded.startsWith('/')
          ? HostPathSecurityPolicy.normalizePosixPath(expanded)
          : expanded;
      final hasTraversal = norm.split('/').contains('..');
      if (hasTraversal ||
          ComposeAdapterAndLinter.isSensitiveHostRootPath(posixNorm) ||
          ComposeAdapterAndLinter.containsNonBuiltinComposeVar(norm)) {
        risks.add(ComposeRiskFinding(
          code: ComposeRiskCode.rootOrEtcHostMount,
          severity: ComposeRiskSeverity.high,
          serviceName: 'include',
          detail: norm,
        ));
      }
    }
    final rawTopVolumes = root['volumes'];
    if (rawTopVolumes is Map) {
      for (final volEntry in rawTopVolumes.entries) {
        final volSpec = volEntry.value;
        if (volSpec is Map && volSpec['driver_opts'] is Map) {
          final device =
              (volSpec['driver_opts'] as Map)['device']?.toString().trim() ??
                  '';
          if (device.isNotEmpty) {
            _auditHostFileRef(
              owner: 'volumes.${volEntry.key}',
              rawPath: device,
              flagAllNonMnt: true,
              risks: risks,
            );
          }
        }
      }
    }
    for (final sectionName in const ['secrets', 'configs']) {
      final rawSection = root[sectionName];
      if (rawSection is Map) {
        for (final secEntry in rawSection.entries) {
          if (secEntry.value is Map) {
            final filePath =
                (secEntry.value as Map)['file']?.toString().trim() ?? '';
            if (filePath.isNotEmpty) {
              _auditHostFileRef(
                owner: '$sectionName.${secEntry.key}',
                rawPath: filePath,
                flagAllNonMnt: true,
                risks: risks,
              );
            }
          }
        }
      }
    }
  }

  void _auditServiceSecurity(
    String svcName,
    Map<String, dynamic> svc,
    List<ComposeRiskFinding> risks,
  ) {
    final rawPriv = svc['privileged'];
    final isPrivileged = rawPriv == true ||
        (rawPriv is String &&
            const {'true', 'yes', '1'}.contains(rawPriv.trim().toLowerCase()));
    if (isPrivileged) {
      risks.add(ComposeRiskFinding(
        code: ComposeRiskCode.privilegedContainer,
        severity: ComposeRiskSeverity.high,
        serviceName: svcName,
      ));
    }

    const escapeCaps = <String>{
      'ALL', 'SYS_ADMIN', 'SYS_PTRACE', 'SYS_MODULE',
      'DAC_OVERRIDE', 'DAC_READ_SEARCH', 'SYS_RAWIO', 'NET_ADMIN', 'BPF',
    };
    final rawCapAdd = svc['cap_add'];
    if (rawCapAdd is List) {
      final flaggedCaps = <String>[];
      for (final c in rawCapAdd) {
        final norm = c.toString().trim().toUpperCase().replaceFirst('CAP_', '');
        if (escapeCaps.contains(norm)) flaggedCaps.add(norm);
      }
      if (flaggedCaps.isNotEmpty) {
        risks.add(ComposeRiskFinding(
          code: ComposeRiskCode.dangerousCapabilities,
          severity: ComposeRiskSeverity.high,
          serviceName: svcName,
          detail: flaggedCaps.join(', '),
        ));
      }
    }

    final hostNamespaces = <String>[];
    for (final nsKey in const ['pid', 'ipc', 'uts', 'userns_mode', 'cgroup']) {
      final v = svc[nsKey]?.toString().trim().toLowerCase() ?? '';
      if (v == 'host') hostNamespaces.add('$nsKey: host');
    }
    if (hostNamespaces.isNotEmpty) {
      risks.add(ComposeRiskFinding(
        code: ComposeRiskCode.hostNamespaceSharing,
        severity: ComposeRiskSeverity.high,
        serviceName: svcName,
        detail: hostNamespaces.join(', '),
      ));
    }

    final rawSecOpt = svc['security_opt'];
    if (rawSecOpt is List) {
      final unconfined = <String>[];
      for (final opt in rawSecOpt) {
        final s = opt.toString().trim().toLowerCase();
        if (s.contains('seccomp:unconfined') ||
            s.contains('seccomp=unconfined') ||
            s.contains('apparmor:unconfined') ||
            s.contains('apparmor=unconfined') ||
            s.contains('systempaths:unconfined') ||
            s.contains('systempaths=unconfined') ||
            s.contains('label:disable') ||
            s.contains('label=disable')) {
          unconfined.add(opt.toString().trim());
        }
      }
      if (unconfined.isNotEmpty) {
        risks.add(ComposeRiskFinding(
          code: ComposeRiskCode.unconfinedSecurityOpt,
          severity: ComposeRiskSeverity.high,
          serviceName: svcName,
          detail: unconfined.join(', '),
        ));
      }
    }
    _auditServiceBuildAndExtends(svcName, svc, risks);
    _auditServiceDevicesAndEnvFiles(svcName, svc, risks);
  }

  void _auditServiceBuildAndExtends(
    String svcName,
    Map<String, dynamic> svc,
    List<ComposeRiskFinding> risks,
  ) {
    final rawBuild = svc['build'];
    if (rawBuild != null && rawBuild != false) {
      final String detail;
      if (rawBuild is String) {
        detail = rawBuild.trim();
      } else if (rawBuild is Map) {
        final ctx = rawBuild['context']?.toString().trim() ?? '';
        final df = rawBuild['dockerfile']?.toString().trim() ?? '';
        detail = ctx.isNotEmpty ? ctx : df;
      } else {
        detail = rawBuild.toString().trim();
      }
      if (detail.isNotEmpty || rawBuild is Map) {
        risks.add(ComposeRiskFinding(
          code: ComposeRiskCode.buildDirective,
          severity: ComposeRiskSeverity.high,
          serviceName: svcName,
          detail: detail,
        ));
      }
    }

    final rawExtends = svc['extends'];
    if (rawExtends != null && rawExtends != false) {
      final String detail;
      if (rawExtends is String) {
        detail = rawExtends.trim();
      } else if (rawExtends is Map) {
        final file = rawExtends['file']?.toString().trim() ?? '';
        final targetSvc = rawExtends['service']?.toString().trim() ?? '';
        detail = (file.isNotEmpty && targetSvc.isNotEmpty)
            ? '$file#$targetSvc'
            : (file.isNotEmpty ? file : targetSvc);
      } else {
        detail = rawExtends.toString().trim();
      }
      if (detail.isNotEmpty || rawExtends is Map) {
        risks.add(ComposeRiskFinding(
          code: ComposeRiskCode.extendsDirective,
          severity: ComposeRiskSeverity.high,
          serviceName: svcName,
          detail: detail,
        ));
      }
    }
  }

  void _auditServiceDevicesAndEnvFiles(
    String svcName,
    Map<String, dynamic> svc,
    List<ComposeRiskFinding> risks,
  ) {
    final riskyDevs = <String>[];
    final rawDevices = svc['devices'];
    if (rawDevices is List) {
      for (final d in rawDevices) {
        final String rawHostDev;
        final String label;
        if (d is Map) {
          rawHostDev = d['source']?.toString().trim() ?? '';
          label = rawHostDev.isNotEmpty ? rawHostDev : d.toString().trim();
        } else {
          final devStr = d.toString().trim();
          rawHostDev =
              ComposeAdapterAndLinter.splitColonOutsideBraces(devStr).first.trim();
          label = devStr;
        }
        if (rawHostDev.isEmpty) continue;
        final expandedDev =
            ComposeAdapterAndLinter.expandVarDefaultsForAudit(rawHostDev);
        final hostDev =
            HostPathSecurityPolicy.normalizePosixPath(expandedDev).toLowerCase();
        final hasVar =
            ComposeAdapterAndLinter.containsNonBuiltinComposeVar(rawHostDev);
        if (HostPathSecurityPolicy.isDangerousHostDevicePath(hostDev) ||
            hasVar ||
            ComposeAdapterAndLinter.isRelativeOrTraversalBindPath(rawHostDev)) {
          riskyDevs.add(label);
        }
      }
    }
    final rawCgroupRules = svc['device_cgroup_rules'];
    if (rawCgroupRules is List && rawCgroupRules.isNotEmpty) {
      riskyDevs.add(
        'device_cgroup_rules: ${rawCgroupRules.map((e) => e.toString().trim()).join(', ')}',
      );
    } else if (rawCgroupRules is String && rawCgroupRules.trim().isNotEmpty) {
      riskyDevs.add('device_cgroup_rules: ${rawCgroupRules.trim()}');
    }
    if (riskyDevs.isNotEmpty) {
      risks.add(ComposeRiskFinding(
        code: ComposeRiskCode.rawHostDevicePassthrough,
        severity: ComposeRiskSeverity.high,
        serviceName: svcName,
        detail: riskyDevs.join(', '),
      ));
    }

    final rawEnvFile = svc['env_file'];
    final envFiles = <String>[];
    if (rawEnvFile is String) {
      envFiles.add(rawEnvFile);
    } else if (rawEnvFile is List) {
      for (final ef in rawEnvFile) {
        if (ef is String) {
          envFiles.add(ef);
        } else if (ef is Map && ef['path'] != null) {
          envFiles.add(ef['path'].toString());
        }
      }
    }
    for (final efPath in envFiles) {
      _auditHostFileRef(
        owner: '$svcName (env_file)',
        rawPath: efPath,
        flagAllNonMnt: true,
        risks: risks,
      );
    }

    final netMode = svc['network_mode']?.toString().trim().toLowerCase() ?? '';
    if (netMode == 'host') {
      risks.add(ComposeRiskFinding(
        code: ComposeRiskCode.hostNetworkMode,
        severity: ComposeRiskSeverity.medium,
        serviceName: svcName,
      ));
    }
  }

  void _auditServiceEnvAndUser(
    String svcName,
    Map<String, dynamic> svc,
    List<ComposeRiskFinding> risks,
    List<String> non568Details,
  ) {
    final image = svc['image']?.toString().trim() ?? '';
    if (image.isNotEmpty) {
      final lastPart = image.split('/').last;
      if (!lastPart.contains(':') || lastPart.endsWith(':latest')) {
        risks.add(ComposeRiskFinding(
          code: ComposeRiskCode.floatingLatestTag,
          severity: ComposeRiskSeverity.medium,
          serviceName: svcName,
          detail: image,
        ));
      }
    }
    final userRaw = svc['user']?.toString().trim() ?? '';
    if (userRaw.isNotEmpty) {
      if (userRaw == '0' ||
          userRaw.startsWith('0:') ||
          userRaw.toLowerCase() == 'root' ||
          userRaw.toLowerCase().startsWith('root:')) {
        risks.add(ComposeRiskFinding(
          code: ComposeRiskCode.explicitRootUser,
          severity: ComposeRiskSeverity.medium,
          serviceName: svcName,
          detail: 'user: $userRaw',
        ));
      }
      if (userRaw != '568' && userRaw != '568:568') {
        non568Details.add('$svcName: user=$userRaw');
      }
    }
    final envMap = ComposeAdapterAndLinter.parseEnvMap(svc['environment']);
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
          ComposeAdapterAndLinter.weakPasswords.contains(vLower)) {
        risks.add(ComposeRiskFinding(
          code: ComposeRiskCode.weakDefaultPassword,
          severity: ComposeRiskSeverity.medium,
          serviceName: svcName,
          detail: envEntry.key,
        ));
      }
    }
  }

  void _auditServiceVolumes({
    required String svcName,
    required Map<String, dynamic> svc,
    required String suggestedName,
    required List<ComposeRiskFinding> risks,
    required List<ComposeVolumeCandidate> volumes,
    required Set<String> usedNamedVols,
    required Map<String, String> namedVolByResolvedSource,
  }) {
    final rawVols = svc['volumes'];
    if (rawVols is! List) return;
    for (var i = 0; i < rawVols.length; i++) {
      final parsed = ComposeAdapterAndLinter.parseVolumeItem(rawVols[i]);
      if (parsed == null) continue;
      final resolvedSrc =
          ComposeAdapterAndLinter.substituteAppId(parsed.source, suggestedName);
      final auditSrc =
          ComposeAdapterAndLinter.expandVarDefaultsForAudit(resolvedSrc);
      final normalizedSrc = auditSrc.startsWith('/')
          ? HostPathSecurityPolicy.normalizePosixPath(auditSrc)
          : auditSrc;
      final hasUnresolvedHostVar =
          ComposeAdapterAndLinter.containsNonBuiltinComposeVar(resolvedSrc);

      if (ComposeAdapterAndLinter.isDockerSock(normalizedSrc)) {
        risks.add(ComposeRiskFinding(
          code: ComposeRiskCode.dockerSocketMount,
          severity: ComposeRiskSeverity.high,
          serviceName: svcName,
          detail: resolvedSrc,
        ));
        continue;
      }
      if (HostPathSecurityPolicy.isDangerousHostDevicePath(normalizedSrc)) {
        risks.add(ComposeRiskFinding(
          code: ComposeRiskCode.rawHostDevicePassthrough,
          severity: ComposeRiskSeverity.high,
          serviceName: svcName,
          detail: resolvedSrc,
        ));
        continue;
      }
      if (ComposeAdapterAndLinter.isSensitiveHostRootPath(normalizedSrc) ||
          ComposeAdapterAndLinter.isRelativeOrTraversalBindPath(resolvedSrc) ||
          hasUnresolvedHostVar) {
        risks.add(ComposeRiskFinding(
          code: ComposeRiskCode.rootOrEtcHostMount,
          severity: ComposeRiskSeverity.high,
          serviceName: svcName,
          detail: resolvedSrc,
        ));
        continue;
      }
      if (HostPathSecurityPolicy.isWritableVarLogPath(
        normalizedSrc,
        isReadOnly: parsed.readOnly,
      )) {
        risks.add(ComposeRiskFinding(
          code: ComposeRiskCode.writableVarLogMount,
          severity: ComposeRiskSeverity.high,
          serviceName: svcName,
          detail: resolvedSrc,
        ));
        continue;
      }
      if (HostPathSecurityPolicy.isVarLogPath(normalizedSrc) &&
          parsed.readOnly) {
        // Preserve read-only /var/log:ro host mounts verbatim without rewriting
        // them into empty Docker named volumes.
        continue;
      }
      if (ComposeAdapterAndLinter.isSystemSafeWhitelist(normalizedSrc) ||
          !ComposeAdapterAndLinter.isHostBindPath(resolvedSrc)) {
        continue;
      }

      final isMnt = DatasetWritePolicy.isSafeMntPath(resolvedSrc);
      final baseVolName = namedVolByResolvedSource.putIfAbsent(
        resolvedSrc,
        () => ComposeAdapterAndLinter.buildNamedVolumeName(
          suggestedName,
          parsed.target,
          usedNamedVols,
        ),
      );
      final lowerBoth =
          '${resolvedSrc.toLowerCase()} ${parsed.target.toLowerCase()}';
      final looksLikeUserData = ComposeAdapterAndLinter.userDataKeywords
          .any((kw) => lowerBoth.contains(kw));
      final recStrategy = isMnt
          ? ComposeVolumeStrategy.keepOriginal
          : (looksLikeUserData
              ? ComposeVolumeStrategy.managedSpace
              : ComposeVolumeStrategy.namedVolume);

      volumes.add(ComposeVolumeCandidate(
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
      ));
    }
  }

  void _auditServicePorts({
    required String svcName,
    required Map<String, dynamic> svc,
    required Set<int> reservedPorts,
    required List<ComposeRiskFinding> risks,
    required List<ComposePortCandidate> ports,
  }) {
    const trueNasReservedPorts = {22, 53, 80, 139, 443, 445, 5353};
    final rawPorts = svc['ports'];
    if (rawPorts is! List) return;
    for (var i = 0; i < rawPorts.length; i++) {
      final parsed = ComposeAdapterAndLinter.parsePortItem(rawPorts[i]);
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
      final suggested = conflict
          ? ComposeAdapterAndLinter.nextFreePort(baseSuggestion, reservedPorts)
          : hp;
      if (isPrivilegedOrReserved) {
        risks.add(ComposeRiskFinding(
          code: ComposeRiskCode.reservedTrueNasPort,
          severity: ComposeRiskSeverity.medium,
          serviceName: svcName,
          detail: ':$hp → :$suggested',
        ));
      }
      reservedPorts.add(suggested);
      ports.add(ComposePortCandidate(
        id: '$svcName:$i',
        serviceName: svcName,
        portIndex: i,
        hostPort: hp,
        containerPort: parsed.containerPort,
        protocol: parsed.protocol,
        hasConflict: conflict,
        suggestedPort: suggested,
      ));
    }
  }
}
