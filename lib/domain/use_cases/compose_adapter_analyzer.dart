part of 'compose_adapter_and_linter.dart';

extension _ComposeAdapterAnalyzer on ComposeAdapterAndLinter {
  ComposeAnalysisResult _analyzeImpl(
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

    final root = ComposeAdapterAndLinter._toPlainMap(decoded);
    final rawServices = root['services'];
    final hasServices = rawServices is Map && rawServices.isNotEmpty;
    final includedPaths = ComposeAdapterAndLinter._extractIncludePaths(root['include']);
    final hasIncludes = includedPaths.isNotEmpty;
    if (!hasServices && !hasIncludes) {
      return const ComposeAnalysisResult(
        isValidYaml: false,
        parseError:
            'Compose YAML must declare at least one service under "services:" or at least one file under "include:".',
      );
    }
    final services = hasServices
        ? ComposeAdapterAndLinter._toPlainMap(rawServices)
        : const <String, dynamic>{};
    final serviceNames = services.keys.toList();
    final casaOsMeta = ComposeAdapterAndLinter.extractCasaOsMetadata(root);
    final rawSuggested = appNameHint ??
        root['name']?.toString() ??
        (casaOsMeta?.mainService.isNotEmpty == true
            ? casaOsMeta!.mainService
            : serviceNames.isNotEmpty
                ? serviceNames.first
                : ComposeAdapterAndLinter._inferAppNameFromIncludePaths(includedPaths));
    final suggestedName = ComposeAdapterAndLinter.sanitizeAppName(rawSuggested);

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
      if (hasTraversal || ComposeAdapterAndLinter._isSensitiveHostRootPath(norm)) {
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
      final svc = entry.value is Map ? ComposeAdapterAndLinter._toPlainMap(entry.value as Map) : const <String, dynamic>{};

      // Scan service definition (excluding x-casaos metadata) for unresolved
      // custom Compose placeholders like `${OPENAI_ACCESS_TOKEN}` or `$API_KEY`.
      ComposeAdapterAndLinter._collectUnresolvedPlaceholders(svc, unresolvedVars);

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
          final colonIdx = devStr.indexOf(':');
          final rawHostDev =
              (colonIdx >= 0 ? devStr.substring(0, colonIdx) : devStr).trim();
          final hostDev = HostPathSecurityPolicy.normalizePosixPath(
            rawHostDev,
          ).toLowerCase();
          if (HostPathSecurityPolicy.isDangerousHostDevicePath(hostDev)) {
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
      final envMap = ComposeAdapterAndLinter._parseEnvMap(svc['environment']);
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
            ComposeAdapterAndLinter._weakPasswords.contains(vLower)) {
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
          final parsed = ComposeAdapterAndLinter._parseVolumeItem(rawVols[i]);
          if (parsed == null) continue;
          final resolvedSrc = ComposeAdapterAndLinter._substituteAppId(parsed.source, suggestedName);
          final normalizedSrc = resolvedSrc.startsWith('/')
              ? HostPathSecurityPolicy.normalizePosixPath(resolvedSrc)
              : resolvedSrc;

          if (ComposeAdapterAndLinter._isDockerSock(normalizedSrc)) {
            risks.add(
              ComposeRiskFinding(
                code: ComposeRiskCode.dockerSocketMount,
                severity: ComposeRiskSeverity.high,
                serviceName: svcName,
                detail: normalizedSrc,
              ),
            );
            continue;
          }

          if (HostPathSecurityPolicy.isDangerousHostDevicePath(normalizedSrc)) {
            risks.add(
              ComposeRiskFinding(
                code: ComposeRiskCode.rawHostDevicePassthrough,
                severity: ComposeRiskSeverity.high,
                serviceName: svcName,
                detail: normalizedSrc,
              ),
            );
            continue;
          }

          if (ComposeAdapterAndLinter._isSensitiveHostRootPath(normalizedSrc)) {
            risks.add(
              ComposeRiskFinding(
                code: ComposeRiskCode.rootOrEtcHostMount,
                severity: ComposeRiskSeverity.high,
                serviceName: svcName,
                detail: normalizedSrc,
              ),
            );
            continue;
          }

          if (ComposeAdapterAndLinter._isSystemSafeWhitelist(normalizedSrc) ||
              !ComposeAdapterAndLinter._isHostBindPath(resolvedSrc)) {
            continue;
          }

          final isMnt = DatasetWritePolicy.isSafeMntPath(resolvedSrc);
          final baseVolName = namedVolByResolvedSource.putIfAbsent(
            resolvedSrc,
            () => ComposeAdapterAndLinter._buildNamedVolumeName(
              suggestedName,
              parsed.target,
              usedNamedVols,
            ),
          );
          final lowerBoth =
              '${resolvedSrc.toLowerCase()} ${parsed.target.toLowerCase()}';
          final looksLikeUserData =
              ComposeAdapterAndLinter._userDataKeywords.any((kw) => lowerBoth.contains(kw));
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
          final parsed = ComposeAdapterAndLinter._parsePortItem(rawPorts[i]);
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
              conflict ? ComposeAdapterAndLinter._nextFreePort(baseSuggestion, reservedPorts) : hp;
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
}
