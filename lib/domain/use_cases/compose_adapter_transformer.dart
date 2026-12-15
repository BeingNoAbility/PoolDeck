part of 'compose_adapter_and_linter.dart';

extension _ComposeAdapterTransformer on ComposeAdapterAndLinter {
  AdaptedComposeResult _adaptImpl({
    required String rawYaml,
    required String appName,
    required Set<int> usedPorts,
    required Map<String, ComposeVolumeChoice> volumeChoices,
    required Map<String, int> portOverrides,
    required bool convertPermissionsToApps568,
    required String timezone,
  }) {
    final cleanName = appName.trim().toLowerCase();
    if (cleanName.isEmpty || !ComposeAdapterAndLinter._validAppNameRegex.hasMatch(cleanName)) {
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

    final root = ComposeAdapterAndLinter._toPlainMap(loadYaml(rawYaml) as Map);
    // Drop CasaOS-only root metadata so TrueNAS middleware gets clean Compose v2.
    root.remove('x-casaos');
    root.remove('name');

    final rawServices = root['services'];
    final hasServices = rawServices is Map && rawServices.isNotEmpty;
    final services = hasServices
        ? ComposeAdapterAndLinter._toPlainMap(rawServices)
        : <String, dynamic>{};
    final topVolumes = root['volumes'] is Map
        ? ComposeAdapterAndLinter._toPlainMap(root['volumes'] as Map)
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
      final resolvedCn = ComposeAdapterAndLinter._substituteBuiltinVars(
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
      final svc = ComposeAdapterAndLinter._toPlainMap(svcEntry.value as Map);
      svc.remove('x-casaos');

      // Strip hardcoded `container_name:` unless another service in this stack
      // targets it via `network_mode: container:<name>`, in which case scope it
      // under `$cleanName-` to preserve sidecar wiring without collisions.
      if (svc.containsKey('container_name')) {
        final rawCn = svc['container_name']?.toString().trim() ?? '';
        final resolvedCn = ComposeAdapterAndLinter._substituteBuiltinVars(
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
              ComposeAdapterAndLinter._substituteInVolumeRaw(rawVols[i], cleanName, timezone),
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
              final orig = ComposeAdapterAndLinter._substituteAppId(cand.originalSource, cleanName);
              if (DatasetWritePolicy.isSafeMntPath(orig)) {
                final normalized = HostPathSecurityPolicy.normalizePosixPath(orig);
                if (!aclPaths.contains(normalized)) {
                  aclPaths.add(normalized);
                }
                finalSource = normalized;
              } else {
                return AdaptedComposeResult(
                  isValid: false,
                  errorReason:
                      'Keep-original host mount for "${cand.containerTarget}" must be a safe /mnt/<pool>/... path without "..".',
                );
              }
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
          var line = ComposeAdapterAndLinter._substituteBuiltinVars(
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
        final envMap = ComposeAdapterAndLinter._toPlainMap(rawEnv);
        for (final k in envMap.keys.toList()) {
          if (envMap[k] is String) {
            envMap[k] = ComposeAdapterAndLinter._substituteBuiltinVars(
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
          svc['user'] = ComposeAdapterAndLinter._substituteBuiltinVars(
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
          svc[field] = ComposeAdapterAndLinter._substituteBuiltinVarsInValue(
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

    final rendered = ComposeAdapterAndLinter._emitYamlDocument(root);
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
}
