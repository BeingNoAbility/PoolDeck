import 'package:pooldeck/domain/guardrails/dataset_write_policy.dart';
import 'package:pooldeck/domain/guardrails/host_path_security_policy.dart';
import 'package:pooldeck/domain/use_cases/compose_adapter_and_linter.dart';
import 'package:yaml/yaml.dart';

extension ComposeAdapterTransformer on ComposeAdapterAndLinter {
  AdaptedComposeResult adaptComposeYaml({
    required String rawYaml,
    required String appName,
    required Set<int> usedPorts,
    required Map<String, ComposeVolumeChoice> volumeChoices,
    required Map<String, int> portOverrides,
    required bool convertPermissionsToApps568,
    required String timezone,
  }) {
    final cleanName = appName.trim().toLowerCase();
    if (cleanName.isEmpty ||
        !ComposeAdapterAndLinter.validAppNameRegex.hasMatch(cleanName)) {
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

    final root = ComposeAdapterAndLinter.toPlainMap(loadYaml(rawYaml) as Map);
    root.remove('x-casaos');
    root.remove('name');

    final rawServices = root['services'];
    final hasServices = rawServices is Map && rawServices.isNotEmpty;
    final services = hasServices
        ? ComposeAdapterAndLinter.toPlainMap(rawServices)
        : <String, dynamic>{};
    final topVolumes = root['volumes'] is Map
        ? ComposeAdapterAndLinter.toPlainMap(root['volumes'] as Map)
        : <String, dynamic>{};
    final aclPaths = <String>[];
    final volById = {for (final v in analysis.volumeCandidates) v.id: v};
    final portById = {for (final p in analysis.portCandidates) p.id: p};
    int? primaryWebPort;

    final containerNameRemap =
        _buildSidecarContainerRemap(services, cleanName, timezone);

    for (final svcEntry in services.entries) {
      final svcName = svcEntry.key;
      final svc = ComposeAdapterAndLinter.toPlainMap(svcEntry.value as Map);
      svc.remove('x-casaos');
      _rewriteSidecarNames(svc, containerNameRemap, cleanName, timezone);

      final volErr = _applyServiceVolumes(
        svcName: svcName,
        svc: svc,
        cleanName: cleanName,
        timezone: timezone,
        volById: volById,
        volumeChoices: volumeChoices,
        topVolumes: topVolumes,
        aclPaths: aclPaths,
      );
      if (volErr != null) return volErr;

      final portOutcome = _applyServicePorts(
        svcName: svcName,
        svc: svc,
        portById: portById,
        portOverrides: portOverrides,
        usedPorts: usedPorts,
        currentPrimaryPort: primaryWebPort,
      );
      if (portOutcome.error != null) return portOutcome.error!;
      primaryWebPort = portOutcome.primaryPort;

      _applyServiceEnvAndFields(
        svc: svc,
        cleanName: cleanName,
        timezone: timezone,
        convertPermissionsToApps568: convertPermissionsToApps568,
      );
      services[svcName] = svc;
    }

    if (hasServices) {
      root['services'] = services;
    } else {
      root.remove('services');
    }
    if (topVolumes.isNotEmpty) root['volumes'] = topVolumes;

    final rendered = ComposeAdapterAndLinter.emitYamlDocument(root);
    final finalAnalysis =
        analyze(rendered, usedPorts: usedPorts, appNameHint: cleanName);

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

  Map<String, String> _buildSidecarContainerRemap(
    Map<String, dynamic> services,
    String cleanName,
    String timezone,
  ) {
    final referenced = <String>{};
    for (final svcVal in services.values) {
      if (svcVal is! Map) continue;
      final nm = svcVal['network_mode']?.toString().trim() ?? '';
      if (nm.toLowerCase().startsWith('container:')) {
        final target = nm.substring('container:'.length).trim();
        if (target.isNotEmpty) referenced.add(target);
      }
    }
    final remap = <String, String>{};
    for (final svcVal in services.values) {
      if (svcVal is! Map) continue;
      final rawCn = svcVal['container_name']?.toString().trim() ?? '';
      if (rawCn.isEmpty) continue;
      final resolvedCn = ComposeAdapterAndLinter.substituteBuiltinVars(
        rawCn,
        appId: cleanName,
        timezone: timezone,
      );
      if (referenced.contains(rawCn) || referenced.contains(resolvedCn)) {
        final scoped = (resolvedCn == cleanName ||
                resolvedCn.startsWith('$cleanName-'))
            ? resolvedCn
            : '$cleanName-$resolvedCn';
        remap[rawCn] = scoped;
        remap[resolvedCn] = scoped;
      }
    }
    return remap;
  }

  void _rewriteSidecarNames(
    Map<String, dynamic> svc,
    Map<String, String> containerNameRemap,
    String cleanName,
    String timezone,
  ) {
    if (svc.containsKey('container_name')) {
      final rawCn = svc['container_name']?.toString().trim() ?? '';
      final resolvedCn = ComposeAdapterAndLinter.substituteBuiltinVars(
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
        if (remapped != null) svc['network_mode'] = 'container:$remapped';
      }
    }
  }

  AdaptedComposeResult? _applyServiceVolumes({
    required String svcName,
    required Map<String, dynamic> svc,
    required String cleanName,
    required String timezone,
    required Map<String, ComposeVolumeCandidate> volById,
    required Map<String, ComposeVolumeChoice> volumeChoices,
    required Map<String, dynamic> topVolumes,
    required List<String> aclPaths,
  }) {
    final rawVols = svc['volumes'];
    if (rawVols is! List) return null;
    final newVols = <dynamic>[];
    for (var i = 0; i < rawVols.length; i++) {
      final id = '$svcName:$i';
      final cand = volById[id];
      if (cand == null) {
        newVols.add(
          ComposeAdapterAndLinter.substituteInVolumeRaw(
            rawVols[i],
            cleanName,
            timezone,
          ),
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
          finalSource = cand.suggestedNamedVolume;
          topVolumes.putIfAbsent(finalSource, () => null);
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
          final orig = ComposeAdapterAndLinter.substituteAppId(
            cand.originalSource,
            cleanName,
          );
          if (!DatasetWritePolicy.isSafeMntPath(orig)) {
            return AdaptedComposeResult(
              isValid: false,
              errorReason:
                  'Keep-original host mount for "${cand.containerTarget}" must be a safe /mnt/<pool>/... path without "..".',
            );
          }
          final normalized = HostPathSecurityPolicy.normalizePosixPath(orig);
          if (!aclPaths.contains(normalized)) aclPaths.add(normalized);
          finalSource = normalized;
      }
      final suffix = cand.readOnly ? ':ro' : '';
      newVols.add('$finalSource:${cand.containerTarget}$suffix');
    }
    svc['volumes'] = newVols;
    return null;
  }

  ({AdaptedComposeResult? error, int? primaryPort}) _applyServicePorts({
    required String svcName,
    required Map<String, dynamic> svc,
    required Map<String, ComposePortCandidate> portById,
    required Map<String, int> portOverrides,
    required Set<int> usedPorts,
    required int? currentPrimaryPort,
  }) {
    var primary = currentPrimaryPort;
    final rawPorts = svc['ports'];
    if (rawPorts is! List) return (error: null, primaryPort: primary);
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
        return (
          error: const AdaptedComposeResult(
            isValid: false,
            errorReason: 'Host port must be between 1024 and 65535.',
          ),
          primaryPort: primary,
        );
      }
      if (usedPorts.contains(targetHostPort)) {
        return (
          error: AdaptedComposeResult(
            isValid: false,
            errorReason:
                'Port $targetHostPort is already used by another TrueNAS app.',
          ),
          primaryPort: primary,
        );
      }
      primary ??= targetHostPort;
      final protoSuffix =
          (cand.protocol != null && cand.protocol!.isNotEmpty)
              ? '/${cand.protocol}'
              : '';
      newPorts.add('$targetHostPort:${cand.containerPort}$protoSuffix');
    }
    svc['ports'] = newPorts;
    return (error: null, primaryPort: primary);
  }

  void _applyServiceEnvAndFields({
    required Map<String, dynamic> svc,
    required String cleanName,
    required String timezone,
    required bool convertPermissionsToApps568,
  }) {
    final rawEnv = svc['environment'];
    if (rawEnv is List) {
      final updatedEnv = <String>[];
      for (final item in rawEnv) {
        var line = ComposeAdapterAndLinter.substituteBuiltinVars(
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
      final envMap = ComposeAdapterAndLinter.toPlainMap(rawEnv);
      for (final k in envMap.keys.toList()) {
        if (envMap[k] is String) {
          envMap[k] = ComposeAdapterAndLinter.substituteBuiltinVars(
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
        svc['user'] = ComposeAdapterAndLinter.substituteBuiltinVars(
          svc['user'] as String,
          appId: cleanName,
          timezone: timezone,
        );
      }
    }

    for (final field in const [
      'command', 'entrypoint', 'labels', 'hostname', 'working_dir',
    ]) {
      if (svc.containsKey(field)) {
        svc[field] = ComposeAdapterAndLinter.substituteBuiltinVarsInValue(
          svc[field],
          appId: cleanName,
          timezone: timezone,
        );
      }
    }
  }
}
